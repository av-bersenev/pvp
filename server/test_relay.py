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


class RelayTest(unittest.TestCase):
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
