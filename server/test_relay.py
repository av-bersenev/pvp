#!/usr/bin/env python3
"""Проверка ретранслятора: python3 server/test_relay.py"""

import json
import os
import tempfile
import threading
import unittest
import urllib.error
import urllib.request

import relay


class RelayBase(unittest.TestCase):
    def setUp(self):
        self.server = relay.make_server("127.0.0.1", 0)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.url = "http://127.0.0.1:%d" % self.server.server_address[1]

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()

    def call(self, path, body=None, token=None):
        data = None if body is None else json.dumps(body).encode()
        request = urllib.request.Request(self.url + path, data=data, headers={"X-Token": token or ""})
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status, json.load(response)
        except urllib.error.HTTPError as error:
            return error.code, json.load(error)

    def room(self):
        host = self.call("/rooms", {"build": "b1", "seed": 7, "code": "test"})[1]
        guest = self.call("/rooms/TEST/join", {"build": "b1"})[1]
        return host, guest



class RelayTest(RelayBase):
    def test_join(self):
        status, host = self.call("/rooms", {"build": "b1", "seed": 7})
        self.assertEqual((status, host["player"], len(host["code"])), (200, 0, relay.CODE_LENGTH))
        path = "/rooms/" + host["code"]
        self.assertFalse(self.call(path + "?from=0", token=host["token"])[1]["joined"])
        self.assertEqual(self.call(path + "/join", {"build": "b2"}), (409, {"error": "other_build"}))
        status, guest = self.call(path + "/join", {"build": "b1"})
        self.assertEqual((status, guest["player"], guest["seed"]), (200, 1, 7))
        self.assertEqual(self.call(path + "/join", {"build": "b1"}), (409, {"error": "room_full"}))
        self.assertTrue(self.call(path + "?from=0", token=host["token"])[1]["joined"])

    def test_entries(self):
        host, guest = self.room()
        first, second = {"c": "turn"}, {"a": "reaction", "p": 1, "v": "__pass__"}
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 0, "entries": [first]}, host["token"]), (200, {"length": 1}))
        # повтор того же запроса ничего не задваивает
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 0, "entries": [first]}, host["token"]), (200, {"length": 1}))
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 1, "entries": [second]}, guest["token"]), (200, {"length": 2}))
        self.assertEqual(self.call("/rooms/TEST?from=1", token=host["token"])[1]["entries"], [second])
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 0, "entries": [second]}, guest["token"])[0], 409)
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 5, "entries": [second]}, guest["token"])[0], 409)

    def test_strangers(self):
        self.room()
        self.assertEqual(self.call("/rooms/TEST?from=0", token="x" * 32)[0], 403)
        self.assertEqual(self.call("/rooms/TEST?from=0", token="é" * 32)[0], 403)  # не-ASCII ключ — отказ, а не сбой сервера
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 0, "entries": []})[0], 403)
        self.assertEqual(self.call("/rooms/NONE?from=0")[0], 404)
        self.assertEqual(self.call("/rooms", {"build": "b1", "seed": 1, "code": "TEST"})[0], 409)
        self.assertEqual(self.call("/rooms", {"build": "b1", "seed": "1"})[0], 400)
        self.assertEqual(self.call("/rooms", {"build": "b" * relay.MAX_BODY, "seed": 1})[0], 413)

    def test_options(self):
        # настройки комнаты создателя получает и соперник; без настроек — пустой словарь
        status, host = self.call("/rooms", {"build": "b1", "seed": 1, "code": "OPTS", "options": {"turn": 30}})
        self.assertEqual((status, host["options"]), (200, {"turn": 30}))
        self.assertEqual(self.call("/rooms/OPTS/join", {"build": "b1"})[1]["options"], {"turn": 30})
        self.assertEqual(self.call("/rooms", {"build": "b1", "seed": 1})[1]["options"], {})
        for bad in ({"turn": "30"}, {"turn": -1}, {"turn": True}, {"turn": 99999}, [1], {"": 1},
                    {"k%d" % i: 1 for i in range(relay.MAX_OPTIONS + 1)}):
            self.assertEqual(self.call("/rooms", {"build": "b1", "seed": 1, "options": bad})[0], 400, bad)

    def test_close(self):
        host = self.call("/rooms", {"build": "b1", "seed": 1, "code": "GONE"})[1]
        self.assertEqual(self.call("/rooms/GONE/close", {}, "x" * 32)[0], 403)  # чужой ключ
        self.assertEqual(self.call("/rooms/GONE/close", {}, host["token"]), (200, {}))
        self.assertEqual(self.call("/rooms/GONE/join", {"build": "b1"})[0], 404)
        self.assertEqual(self.call("/rooms", {"build": "b1", "seed": 1, "code": "GONE"})[0], 200)  # код свободен
        host, _ = self.room()  # после входа соперника закрыть нельзя
        self.assertEqual(self.call("/rooms/TEST/close", {}, host["token"])[0], 409)


class PresenceTest(RelayBase):
    """Кто на связи, победа по неявке, сдача, конец партии. Время подставное: минуты не ждём."""

    def setUp(self):
        super().setUp()
        self.now = [1000.0]
        self.server.rooms.clock = lambda: self.now[0]

    def tick(self, seconds):
        self.now[0] += seconds

    def look(self, who, start=0):
        return self.call("/rooms/TEST?from=%d" % start, token=who["token"])

    def test_silence_counts_from_last_contact(self):
        host, guest = self.room()
        self.assertIsNone(self.call("/rooms", {"build": "b1", "seed": 1, "code": "ALONE"})[1].get("silent"))
        self.tick(5)
        self.assertEqual(self.look(host)[1]["silent"], 5)  # гость обращался при входе 5 секунд назад
        self.look(guest)
        for _ in range(3):  # хозяин обращается как настоящая игра (чаще, чем раз в PRESENCE_GAP)
            self.tick(10)
            data = self.look(host)[1]
        self.assertEqual((data["silent"], data["forfeit_after"], data["finished"]), (30, relay.FORFEIT_AFTER, False))
        self.assertEqual(self.look(guest)[1]["silent"], 0)  # хозяин только что обращался

    def test_no_silence_before_guest_joined(self):
        host = self.call("/rooms", {"build": "b1", "seed": 1, "code": "TEST"})[1]
        self.tick(relay.FORFEIT_AFTER * 5)
        data = self.look(host)[1]
        self.assertEqual((data["silent"], data["joined"], data["finished"]), (None, False, False))

    def test_forfeit_by_silence(self):
        host, guest = self.room()
        step = {"c": "turn", "h": "x"}
        self.call("/rooms/TEST/entries", {"from": 0, "entries": [step]}, host["token"])
        for _ in range(relay.FORFEIT_AFTER // 10 - 1):  # хозяин на связи, гость пропал
            self.tick(10)
            self.assertFalse(self.look(host)[1]["finished"])
        self.tick(10)
        data = self.look(host)[1]
        self.assertTrue(data["finished"])
        self.assertEqual(data["entries"], [step, {"c": "forfeit", "p": 1, "why": "silence"}])
        # решения после этого не принимаются, повтор уже принятого — принимается
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 1, "entries": [{"c": "end"}]}, host["token"]), (409, {"error": "finished"}))
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 0, "entries": [step]}, host["token"])[0], 200)
        # проигравший вернулся: видит ту же запись и конец партии
        back = self.look(guest)[1]
        self.assertEqual((back["finished"], back["entries"][-1]), (True, {"c": "forfeit", "p": 1, "why": "silence"}))
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 1, "entries": [{"c": "end"}]}, guest["token"])[0], 409)

    def test_heartbeat_prevents_forfeit(self):
        host, guest = self.room()
        for _ in range(relay.FORFEIT_AFTER // 3 * 3):  # оба обращаются каждые 3 секунды, дольше порога
            self.tick(3)
            self.look(host)
            self.look(guest)
        self.assertFalse(self.look(host)[1]["finished"])

    def test_returning_player_gets_a_full_wait(self):
        host, guest = self.room()
        self.tick(relay.FORFEIT_AFTER * 4)  # пропали оба
        data = self.look(host)[1]  # хозяин вернулся первым: ему не засчитывают победу сразу
        self.assertEqual((data["silent"], data["finished"]), (0, False))
        for _ in range(relay.FORFEIT_AFTER // 10 - 1):  # хозяин ждёт, обращаясь как настоящая игра
            self.tick(10)
            self.assertFalse(self.look(host)[1]["finished"])
        self.tick(10)
        self.assertEqual(self.look(host)[1]["entries"], [{"c": "forfeit", "p": 1, "why": "silence"}])

    def test_guest_back_in_time_cancels_forfeit(self):
        host, guest = self.room()
        self.tick(relay.FORFEIT_AFTER - 5)
        self.look(host)
        self.look(guest)  # гость вернулся с запасом в пять секунд
        self.tick(relay.FORFEIT_AFTER - 5)
        self.assertFalse(self.look(host)[1]["finished"])

    def test_leave_is_immediate(self):
        host, guest = self.room()
        self.call("/rooms/TEST/entries", {"from": 0, "entries": [{"c": "turn"}]}, host["token"])
        self.assertEqual(self.call("/rooms/TEST/leave", {}, guest["token"]), (200, {"length": 2}))
        self.assertEqual(self.call("/rooms/TEST/leave", {}, guest["token"]), (200, {"length": 2}))  # повтор ничего не задваивает
        data = self.look(host)[1]
        self.assertEqual((data["finished"], data["entries"][-1]), (True, {"c": "forfeit", "p": 1, "why": "left"}))
        self.assertEqual(self.call("/rooms/TEST/leave", {}, "x" * 32)[0], 403)

    def test_leave_needs_opponent(self):
        host = self.call("/rooms", {"build": "b1", "seed": 1, "code": "TEST"})[1]
        self.assertEqual(self.call("/rooms/TEST/leave", {}, host["token"]), (409, {"error": "no_opponent"}))

    def test_clients_cannot_write_forfeit(self):
        host, guest = self.room()
        fake = {"c": "forfeit", "p": 0, "why": "left"}
        self.assertEqual(self.call("/rooms/TEST/entries", {"from": 0, "entries": [fake]}, guest["token"]), (400, {"error": "reserved"}))
        self.assertEqual(self.look(host)[1]["entries"], [])

    def test_done_stops_forfeits(self):
        host, guest = self.room()
        self.assertEqual(self.call("/rooms/TEST/done", {}, host["token"]), (200, {}))
        self.tick(relay.FORFEIT_AFTER * 3)
        data = self.look(host)[1]
        self.assertEqual((data["finished"], data["entries"]), (True, []))
        self.assertEqual(self.call("/rooms/TEST/leave", {}, guest["token"])[0], 200)
        self.assertEqual(self.look(guest)[1]["entries"], [])  # сдача после конца партии уже ничего не пишет

    def test_build_check_on_return(self):
        host, _ = self.room()
        self.assertEqual(self.call("/rooms/TEST?from=0&build=b1", token=host["token"])[0], 200)
        self.assertEqual(self.call("/rooms/TEST?from=0&build=b2", token=host["token"]), (409, {"error": "other_build"}))

    def test_finished_room_is_cleaned_sooner(self):
        host, _ = self.room()
        self.call("/rooms/TEST/done", {}, host["token"])
        self.tick(relay.FINISHED_TTL + 1)
        self.call("/rooms", {"build": "b1", "seed": 1, "code": "NEXT"})  # создание комнаты убирает устаревшие
        self.assertEqual(self.look(host)[0], 404)
        other = self.call("/rooms", {"build": "b1", "seed": 1, "code": "LIVE"})[1]
        self.tick(relay.FINISHED_TTL + 1)  # обычная комната живёт дольше
        self.call("/rooms", {"build": "b1", "seed": 1, "code": "NEXT2"})
        self.assertEqual(self.call("/rooms/LIVE?from=0", token=other["token"])[0], 200)


class StaticTest(unittest.TestCase):
    """Файлы игры с того же адреса, что и комнаты."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        root = os.path.join(self.dir.name, "web")
        os.makedirs(os.path.join(root, "sub"))
        for name, data in (("index.html", b"<html>game</html>"), ("game.wasm", b"\0asm"), ("game.pck", b"pck"),
                           ("sub/index.html", b"sub")):
            with open(os.path.join(root, name), "wb") as f:
                f.write(data)
        with open(os.path.join(self.dir.name, "secret.txt"), "wb") as f:  # рядом с папкой, но вне её
            f.write(b"secret")
        self.server = relay.make_server("127.0.0.1", 0, root)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.port = self.server.server_address[1]

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.dir.cleanup()

    def get(self, path, headers=None, method="GET"):
        request = urllib.request.Request("http://127.0.0.1:%d%s" % (self.port, path), headers=headers or {}, method=method)
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status, response.headers, response.read()
        except urllib.error.HTTPError as error:
            return error.code, error.headers, error.read()

    def test_files(self):
        status, headers, body = self.get("/")
        self.assertEqual((status, body), (200, b"<html>game</html>"))
        self.assertTrue(headers["Content-Type"].startswith("text/html"))
        self.assertEqual(self.get("/game.wasm")[1]["Content-Type"], "application/wasm")
        self.assertEqual(self.get("/game.pck")[1]["Content-Type"], "application/octet-stream")
        self.assertEqual(self.get("/sub/")[2], b"sub")
        self.assertEqual(self.get("/nope.js")[0], 404)
        status, headers, body = self.get("/game.pck", method="HEAD")
        self.assertEqual((status, body, headers["Content-Length"]), (200, b"", "3"))

    def test_cache(self):
        modified = self.get("/game.pck")[1]["Last-Modified"]
        self.assertEqual(self.get("/game.pck", {"If-Modified-Since": modified})[0], 304)
        self.assertEqual(self.get("/game.pck", {"If-Modified-Since": "Mon, 01 Jan 2001 00:00:00 GMT"})[0], 200)

    def test_no_escape(self):
        for path in ("/../secret.txt", "/%2e%2e/secret.txt", "/sub/../../secret.txt", "/..%2fsecret.txt",
                     "//etc/passwd", "/%2e%2e%2f%2e%2e%2fetc/passwd"):
            status, _, body = self.get(path)
            self.assertNotEqual(body, b"secret", path)
            self.assertNotIn(b"root:", body, path)
        # ссылка наружу из папки игры тоже не работает
        os.symlink(os.path.join(self.dir.name, "secret.txt"), os.path.join(self.dir.name, "web", "link.txt"))
        self.assertEqual(self.get("/link.txt")[0], 404)

    def test_rooms_still_work(self):
        request = urllib.request.Request("http://127.0.0.1:%d/rooms" % self.port, method="POST",
                                         data=json.dumps({"build": "b", "seed": 1}).encode())
        with urllib.request.urlopen(request, timeout=5) as response:
            self.assertEqual(json.load(response)["player"], 0)


if __name__ == "__main__":
    unittest.main()
