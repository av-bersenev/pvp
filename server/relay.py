#!/usr/bin/env python3
"""Ретранслятор тестового онлайна: хранит комнаты и списки решений партий.

Правил игры не знает. Только стандартная библиотека Python, всё в памяти:
после перезапуска комнаты пропадают.

Запуск: python3 server/relay.py [--host 127.0.0.1] [--port 8765] [--static ПАПКА]

С ключом --static тот же адрес отдаёт и файлы игры (веб-сборку), поэтому браузеру
не нужны ни второй адрес, ни настройки CORS. В интернете перед ним ставят Caddy:
он даёт HTTPS и сжатие.

Протокол (JSON; ключ участника — в заголовке X-Token):
  POST /rooms                 {build, seed, code?, options?} -> {code, token, player: 0, seed, options}
  POST /rooms/<code>/join     {build}                -> {code, token, player: 1, seed, options}
  GET  /rooms/<code>?from=N                          -> {joined, entries: [...]}
  POST /rooms/<code>/entries  {from, entries: [...]} -> {length}
  POST /rooms/<code>/close                           -> {} (только пока соперник не вошёл)
  POST /rooms/<code>/leave                           -> {length} (сдаться: запись о неявке сразу)
  POST /rooms/<code>/done                            -> {} (партия сыграна до конца: неявок больше нет)
GET читает с позиции N и заодно служит сигналом «я на связи»; дополнительно можно передать
build=МЕТКА (при возврате в партию: другая версия игры — ошибка other_build). Ответ GET:
{joined, entries, silent, forfeit_after, finished}: silent — сколько секунд молчит соперник
(null, пока он не вошёл), finished — партия закончена.
Победа по неявке: если соперник молчит FORFEIT_AFTER секунд, сервер сам дописывает в конец списка
запись {"c": "forfeit", "p": <кто проиграл>, "why": "silence"|"left"} и закрывает партию для записи.
Такую запись игроки присылать не могут: только сервер, поэтому подделать её досрочно нельзя.
options — настройки комнаты, выбранные создателем (например {"turn": 45}); сервер только
хранит их и отдаёт обоим, смысла не знает.
Ошибки: {"error": "..."} с кодом 400, 403, 404, 409, 413 или 503.
"""

import argparse
import email.utils
import json
import mimetypes
import os
import re
import secrets
import shutil
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote, urlsplit

MAX_BODY = 64 * 1024
MAX_ROOMS = 200
MAX_ENTRIES = 5000
ROOM_TTL = 24 * 3600  # комната без обращений живёт сутки
FINISHED_TTL = 3600  # закончившаяся партия остаётся на час: проигравший может вернуться и увидеть итог
FORFEIT_AFTER = 180  # секунд тишины соперника до победы по неявке
PRESENCE_GAP = 20  # пауза между обращениями игрока дольше этой — он «отлучался», его отсчёт тишины начинается заново
CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # без похожих O/0 и I/1
CODE_LENGTH = 5
CODE_PATTERN = re.compile(r"^[A-Z0-9]{4,12}$")
MAX_OPTIONS = 8
MAX_OPTION_VALUE = 3600
CONTENT_TYPES = {".wasm": "application/wasm", ".js": "text/javascript", ".pck": "application/octet-stream"}


class Refused(Exception):
    def __init__(self, status, text):
        super().__init__(text)
        self.status = status
        self.text = text


def clean_options(value):
    """Настройки комнаты: небольшой словарь «имя -> целое число»."""
    if value is None:
        return {}
    if not isinstance(value, dict) or len(value) > MAX_OPTIONS:
        raise Refused(400, "bad_options")
    for key, number in value.items():
        if not isinstance(key, str) or not 0 < len(key) <= 16 or isinstance(number, bool) \
                or not isinstance(number, int) or not 0 <= number <= MAX_OPTION_VALUE:
            raise Refused(400, "bad_options")
    return dict(value)


class Rooms:
    def __init__(self):
        self.lock = threading.Lock()
        self.rooms = {}
        self.log = lambda text: None  # main() включает запись в журнал службы; в проверках она молчит
        self.clock = time.time  # проверки подставляют свои часы, чтобы не ждать минуты
        self.forfeit_after = FORFEIT_AFTER  # --forfeit-after в main(): для проверок с настоящими играми тишина короче

    def create(self, body):
        build, seed = body.get("build"), body.get("seed")
        if not isinstance(build, str) or not isinstance(seed, int):
            raise Refused(400, "bad_request")
        wanted = str(body.get("code", "")).upper()
        if wanted and not CODE_PATTERN.match(wanted):
            raise Refused(400, "bad_code")
        options = clean_options(body.get("options"))
        with self.lock:
            now = self.clock()
            for code in [c for c, r in self.rooms.items() if now - r["seen"] > (FINISHED_TTL if r["finished"] else ROOM_TTL)]:
                del self.rooms[code]
                self.log("комната %s устарела и удалена" % code)
            if len(self.rooms) >= MAX_ROOMS:
                raise Refused(503, "no_free_rooms")
            if wanted in self.rooms:
                raise Refused(409, "code_taken")
            code = wanted
            while not code or code in self.rooms:
                code = "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))
            token = secrets.token_hex(16)
            # last — когда игрок обращался в последний раз, since — с какого обращения идёт его нынешнее «присутствие»
            self.rooms[code] = {"build": build, "seed": seed, "options": options, "tokens": [token],
                                "entries": [], "seen": now, "last": [now], "since": [now], "finished": False}
        self.log("комната %s создана, настройки %s, всего комнат %d" % (code, options, len(self.rooms)))
        return {"code": code, "token": token, "player": 0, "seed": seed, "options": options}

    def join(self, code, body):
        with self.lock:
            room = self._room(code)
            if body.get("build") != room["build"]:
                raise Refused(409, "other_build")
            if len(room["tokens"]) > 1:
                raise Refused(409, "room_full")
            token = secrets.token_hex(16)
            room["tokens"].append(token)
            room["last"].append(self.clock())
            room["since"].append(self.clock())
            self.log("в комнату %s вошёл второй игрок" % code)
            return {"code": code, "token": token, "player": 1, "seed": room["seed"], "options": room["options"]}

    def close(self, code, token):
        """Создатель передумал ждать: код освобождается. После входа соперника комнату не трогаем."""
        with self.lock:
            room, _ = self._member(code, token)
            if len(room["tokens"]) > 1:
                raise Refused(409, "room_busy")
            del self.rooms[code]
            self.log("комната %s закрыта создателем" % code)
            return {}

    def read(self, code, token, start, build=None):
        with self.lock:
            room, seat = self._member(code, token)
            if build is not None and build != room["build"]:
                raise Refused(409, "other_build")
            now = self.clock()
            self._check_silence(code, room, seat, now)
            silent = self._silence(room, seat, now)
            return {"joined": len(room["tokens"]) > 1, "entries": room["entries"][start:],
                    "silent": None if silent is None else int(silent), "forfeit_after": self.forfeit_after,
                    "finished": room["finished"]}

    def append(self, code, token, body):
        start, entries = body.get("from"), body.get("entries")
        if not isinstance(start, int) or not isinstance(entries, list) or start < 0 \
                or not all(isinstance(e, dict) for e in entries):
            raise Refused(400, "bad_request")
        if any(e.get("c") == "forfeit" for e in entries):
            raise Refused(400, "reserved")  # запись о неявке пишет только сервер
        with self.lock:
            room, seat = self._member(code, token)
            self._check_silence(code, room, seat, self.clock())
            stored = room["entries"]
            if start > len(stored):
                raise Refused(409, "gap")
            # повтор запроса после потерянного ответа не должен задваивать записи
            known = min(len(entries), len(stored) - start)
            if room["finished"] and entries != stored[start:start + len(entries)]:
                raise Refused(409, "finished")  # партия закончена, новые решения не принимаются (повтор принятого — можно)
            if entries[:known] != stored[start:start + known]:
                raise Refused(409, "conflict")
            if len(stored) + len(entries) - known > MAX_ENTRIES:
                raise Refused(413, "too_long")
            stored.extend(entries[known:])
            return {"length": len(stored)}

    def leave(self, code, token):
        """Игрок сдался: проигрыш записывается сразу, без ожидания тишины."""
        with self.lock:
            room, seat = self._member(code, token)
            if len(room["tokens"]) < 2:
                raise Refused(409, "no_opponent")
            if not room["finished"]:
                self._forfeit(code, room, seat, "left")
            return {"length": len(room["entries"])}

    def done(self, code, token):
        """Партия сыграна до конца: больше никто не «пропадает», сервер ничего не присуждает."""
        with self.lock:
            room, _ = self._member(code, token)
            if not room["finished"]:
                room["finished"] = True
                self.log("комната %s: партия закончена" % code)
            return {}

    def _silence(self, room, seat, now):
        """Сколько секунд молчит соперник seat-а. После отлучки самого seat-а отсчёт идёт с его возвращения."""
        if len(room["tokens"]) < 2:
            return None
        return max(0.0, now - max(room["last"][1 - seat], room["since"][seat]))

    def _check_silence(self, code, room, seat, now):
        if room["finished"] or len(room["tokens"]) < 2:
            return
        if self._silence(room, seat, now) >= self.forfeit_after:
            self._forfeit(code, room, 1 - seat, "silence")

    def _forfeit(self, code, room, loser, why):
        room["entries"].append({"c": "forfeit", "p": loser, "why": why})
        room["finished"] = True
        self.log("комната %s: победа по неявке (%s), проиграл игрок %d" % (code, why, loser))

    def _room(self, code):
        room = self.rooms.get(code)
        if room is None:
            raise Refused(404, "no_room")
        room["seen"] = self.clock()
        return room

    def _member(self, code, token):
        """Комната и место игрока (0 или 1) по ключу; каждое обращение отмечает, что игрок на связи."""
        room = self._room(code)
        seat = None
        for i, t in enumerate(room["tokens"]):
            if secrets.compare_digest(token.encode(), t.encode()):  # байты: чужой ключ с не-ASCII знаками не должен ронять запрос
                seat = i
        if seat is None:
            raise Refused(403, "bad_token")
        now = self.clock()
        if now - room["last"][seat] > PRESENCE_GAP:
            room["since"][seat] = now
        room["last"][seat] = now
        return room, seat


class Handler(BaseHTTPRequestHandler):
    timeout = 15  # зависшее соединение не должно держать поток вечно

    def do_GET(self):
        if self.server.static is not None and not self._is_api():
            self._send_file(head=False)
        else:
            self._answer(self._get)

    def do_HEAD(self):
        if self.server.static is not None and not self._is_api():
            self._send_file(head=True)
        else:
            self.send_error(405)

    def _is_api(self):
        return urlsplit(self.path).path.startswith("/rooms")

    def do_POST(self):
        self._answer(self._post)

    def _get(self, parts, query):
        if len(parts) == 2 and parts[0] == "rooms":
            start = query.get("from", ["0"])[0]
            if not start.isdigit():
                raise Refused(400, "bad_request")
            build = query.get("build", [None])[0]
            return self.server.rooms.read(parts[1].upper(), self._token(), int(start), build)
        raise Refused(404, "no_route")

    def _post(self, parts, _query):
        rooms = self.server.rooms
        if parts == ["rooms"]:
            return rooms.create(self._body())
        if len(parts) == 3 and parts[0] == "rooms" and parts[2] == "join":
            return rooms.join(parts[1].upper(), self._body())
        if len(parts) == 3 and parts[0] == "rooms" and parts[2] == "entries":
            return rooms.append(parts[1].upper(), self._token(), self._body())
        if len(parts) == 3 and parts[0] == "rooms" and parts[2] == "close":
            return rooms.close(parts[1].upper(), self._token())
        if len(parts) == 3 and parts[0] == "rooms" and parts[2] == "leave":
            return rooms.leave(parts[1].upper(), self._token())
        if len(parts) == 3 and parts[0] == "rooms" and parts[2] == "done":
            return rooms.done(parts[1].upper(), self._token())
        raise Refused(404, "no_route")

    def _token(self):
        # заголовки приходят как latin-1; не-ASCII ключ заведомо чужой
        return self.headers.get("X-Token", "").encode("ascii", "replace").decode("ascii")

    def _body(self):
        length = self.headers.get("Content-Length", "0")
        if not length.isdigit() or int(length) > MAX_BODY:
            raise Refused(413, "too_big")
        try:
            body = json.loads(self.rfile.read(int(length)) or b"{}")
        except ValueError:
            raise Refused(400, "bad_json")
        if not isinstance(body, dict):
            raise Refused(400, "bad_request")
        return body

    def _answer(self, route):
        url = urlsplit(self.path)
        try:
            status, data = 200, route([p for p in url.path.split("/") if p], parse_qs(url.query))
        except Refused as refused:
            status, data = refused.status, {"error": refused.text}
        payload = json.dumps(data).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def _send_file(self, head):
        """Файл из папки --static. Выйти из неё нельзя: путь проверяется после разбора «..» и ссылок."""
        root = self.server.static
        name = unquote(urlsplit(self.path).path).lstrip("/") or "index.html"
        path = os.path.realpath(os.path.join(root, name))
        if os.path.isdir(path):
            path = os.path.join(path, "index.html")
        if os.path.commonpath([root, path]) != root or not os.path.isfile(path):
            self._plain(404, b"not found")
            return
        info = os.stat(path)
        modified = email.utils.formatdate(info.st_mtime, usegmt=True)
        if self.headers.get("If-Modified-Since") == modified:  # повторное открытие не качает 72 МБ заново
            self.send_response(304)
            self.send_header("Last-Modified", modified)
            self.end_headers()
            return
        kind = CONTENT_TYPES.get(os.path.splitext(path)[1]) or mimetypes.guess_type(path)[0] or "application/octet-stream"
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(info.st_size))
        self.send_header("Last-Modified", modified)
        self.send_header("Cache-Control", "no-cache")  # браузер каждый раз спрашивает, не изменился ли файл
        self.end_headers()
        if not head:
            with open(path, "rb") as source:
                shutil.copyfileobj(source, self.wfile)

    def _plain(self, status, text):
        self.send_response(status)
        self.send_header("Content-Type", "text/plain")
        self.send_header("Content-Length", str(len(text)))
        self.end_headers()
        self.wfile.write(text)

    def log_message(self, *args):
        pass  # опрос идёт постоянно, журнал запросов только мешает


def make_server(host, port, static=None, forfeit_after=FORFEIT_AFTER):
    server = ThreadingHTTPServer((host, port), Handler)
    server.daemon_threads = True
    server.rooms = Rooms()
    server.rooms.forfeit_after = forfeit_after
    server.static = os.path.realpath(static) if static else None
    return server


def main():
    parser = argparse.ArgumentParser(description="Ретранслятор онлайна «ПвП»")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--static", help="папка с веб-сборкой игры, которую тоже отдавать")
    parser.add_argument("--forfeit-after", type=int, default=FORFEIT_AFTER, metavar="СЕК",
                        help="через сколько секунд тишины соперника присуждать победу (для проверок; по умолчанию %d)" % FORFEIT_AFTER)
    args = parser.parse_args()
    if args.static and not os.path.isdir(args.static):
        parser.error("нет папки " + args.static)
    server = make_server(args.host, args.port, args.static, args.forfeit_after)
    server.rooms.log = lambda text: print(text, flush=True)
    print("relay: http://%s:%d" % (args.host, server.server_address[1]), flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
