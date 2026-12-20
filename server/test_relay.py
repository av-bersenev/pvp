#!/usr/bin/env python3
"""Проверка ретранслятора: python3 server/test_relay.py"""

import json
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


if __name__ == "__main__":
    unittest.main()
