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

    def create(self, body):
        build, seed = body.get("build"), body.get("seed")
        if not isinstance(build, str) or not isinstance(seed, int):
            raise Refused(400, "bad_request")
        wanted = str(body.get("code", "")).upper()
        if wanted and not CODE_PATTERN.match(wanted):
            raise Refused(400, "bad_code")
        options = clean_options(body.get("options"))
        with self.lock:
            now = time.time()
            for code in [c for c, r in self.rooms.items() if now - r["seen"] > ROOM_TTL]:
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
            self.rooms[code] = {"build": build, "seed": seed, "options": options, "tokens": [token],
                                "entries": [], "seen": now}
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
            self.log("в комнату %s вошёл второй игрок" % code)
            return {"code": code, "token": token, "player": 1, "seed": room["seed"], "options": room["options"]}

    def close(self, code, token):
        """Создатель передумал ждать: код освобождается. После входа соперника комнату не трогаем."""
        with self.lock:
            room = self._member_room(code, token)
            if len(room["tokens"]) > 1:
                raise Refused(409, "room_busy")
            del self.rooms[code]
            self.log("комната %s закрыта создателем" % code)
            return {}

    def read(self, code, token, start):
        with self.lock:
            room = self._member_room(code, token)
            return {"joined": len(room["tokens"]) > 1, "entries": room["entries"][start:]}

    def append(self, code, token, body):
        start, entries = body.get("from"), body.get("entries")
        if not isinstance(start, int) or not isinstance(entries, list) or start < 0 \
                or not all(isinstance(e, dict) for e in entries):
            raise Refused(400, "bad_request")
        with self.lock:
            room = self._member_room(code, token)
            stored = room["entries"]
            if start > len(stored):
                raise Refused(409, "gap")
            # повтор запроса после потерянного ответа не должен задваивать записи
            known = min(len(entries), len(stored) - start)
            if entries[:known] != stored[start:start + known]:
                raise Refused(409, "conflict")
            if len(stored) + len(entries) - known > MAX_ENTRIES:
                raise Refused(413, "too_long")
            stored.extend(entries[known:])
            return {"length": len(stored)}

    def _room(self, code):
        room = self.rooms.get(code)
        if room is None:
            raise Refused(404, "no_room")
        room["seen"] = time.time()
        return room

    def _member_room(self, code, token):
        room = self._room(code)
        if not any(secrets.compare_digest(token, t) for t in room["tokens"]):
            raise Refused(403, "bad_token")
        return room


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
            return self.server.rooms.read(parts[1].upper(), self._token(), int(start))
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


def make_server(host, port, static=None):
    server = ThreadingHTTPServer((host, port), Handler)
    server.daemon_threads = True
    server.rooms = Rooms()
    server.static = os.path.realpath(static) if static else None
    return server


def main():
    parser = argparse.ArgumentParser(description="Ретранслятор онлайна «ПвП»")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--static", help="папка с веб-сборкой игры, которую тоже отдавать")
    args = parser.parse_args()
    if args.static and not os.path.isdir(args.static):
        parser.error("нет папки " + args.static)
    server = make_server(args.host, args.port, args.static)
    server.rooms.log = lambda text: print(text, flush=True)
    print("relay: http://%s:%d" % (args.host, server.server_address[1]), flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
