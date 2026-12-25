import gzip
import hashlib
import json
import os
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import server  # noqa: E402


class FakeClock:
    def __init__(self):
        self.t = 100.0

    def __call__(self):
        return self.t


class LobbyTests(unittest.TestCase):
    def setUp(self):
        self.clock = FakeClock()
        self.lobby = server.Lobby(clock=self.clock)

    def join(self, name="Sam", room="lobby", address="1.1.1.1", **extra):
        return self.lobby.join(dict(name=name, room=room, **extra), address)

    def test_join_returns_credentials_and_defaults(self):
        me = self.join(room="")
        self.assertEqual(me["room"], "lobby")
        self.assertTrue(me["token"])
        self.assertEqual(me["players"], [])

    def test_state_requires_the_right_token(self):
        me = self.join()
        with self.assertRaises(server.ApiError) as bad:
            self.lobby.state({"id": me["id"], "token": "wrong", "x": 1, "z": 1})
        self.assertEqual(bad.exception.status, 401)
        with self.assertRaises(server.ApiError):
            self.lobby.state({"id": "1", "token": me["token"]})

    def test_players_see_each_other_but_not_tokens(self):
        a, b = self.join("Ann"), self.join("Bob")
        self.clock.t += 1
        self.lobby.state({"id": a["id"], "token": a["token"], "x": 5, "y": 1, "z": 7, "h": 0.5, "speed": 20, "points": 99})
        seen = self.lobby.state({"id": b["id"], "token": b["token"], "x": 0, "z": 0})["players"]
        self.assertEqual(len(seen), 1)
        self.assertEqual(seen[0]["name"], "Ann")
        self.assertEqual((seen[0]["x"], seen[0]["z"], seen[0]["points"]), (5.0, 7.0, 99))
        self.assertNotIn("token", seen[0])

    def test_rooms_are_separate(self):
        a, b = self.join("Ann", room="red"), self.join("Bob", room="blue")
        self.assertEqual(self.lobby.state({"id": a["id"], "token": a["token"]})["players"], [])
        self.assertEqual(self.lobby.state({"id": b["id"], "token": b["token"]})["players"], [])

    def test_idle_players_disappear(self):
        a, b = self.join("Ann"), self.join("Bob")
        self.clock.t += 4
        self.lobby.state({"id": b["id"], "token": b["token"]})
        self.clock.t += 4
        self.lobby.state({"id": b["id"], "token": b["token"]})
        with self.assertRaises(server.ApiError):
            self.lobby.state({"id": a["id"], "token": a["token"]})
        self.assertEqual(self.lobby.stats(), {"rooms": 1, "players": 1})

    def test_leave_removes_player_and_empty_room(self):
        a = self.join()
        self.assertEqual(self.lobby.leave({"id": a["id"], "token": a["token"]}), {"ok": True})
        self.assertEqual(self.lobby.stats(), {"rooms": 0, "players": 0})
        self.assertEqual(self.lobby.leave({"id": a["id"], "token": "nope"}), {"ok": True})

    def test_room_capacity(self):
        for i in range(server.MAX_PLAYERS_PER_ROOM):
            self.join(f"P{i}", address=f"10.0.0.{i}")
        with self.assertRaises(server.ApiError) as full:
            self.join("Late", address="10.0.1.1")
        self.assertEqual(full.exception.status, 409)

    def test_room_limit(self):
        for i in range(server.MAX_ROOMS):
            self.join("P", room=f"r{i}", address=f"10.1.{i}.1")
        with self.assertRaises(server.ApiError) as busy:
            self.join("P", room="extra", address="10.2.0.1")
        self.assertEqual(busy.exception.status, 503)

    def test_join_rate_limit_per_address(self):
        for i in range(server.JOINS_PER_MINUTE):
            self.join(f"P{i}", room=f"r{i}")
        with self.assertRaises(server.ApiError) as many:
            self.join("More", room="more")
        self.assertEqual(many.exception.status, 429)
        self.clock.t += 61
        self.join("Again", room="again")

    def test_bad_input_is_rejected_or_cleaned(self):
        for bad in ("Bad Room!", "x" * 21, "../etc"):
            with self.assertRaises(server.ApiError):
                self.join(room=bad)
        me = self.join(name="  <b>Evil\x00</b>\n  name  ", color="red")
        self.assertEqual(me["name"], "<b>Evil</b> name")
        self.assertEqual(self.join(name=123)["name"], "Player")
        a = self.join()
        for bad in ({"x": "5"}, {"x": float("inf")}, {"x": True}, {"speed": None}):
            with self.assertRaises(server.ApiError):
                self.lobby.state(dict(id=a["id"], token=a["token"], **bad))

    def test_numbers_are_clamped(self):
        a = self.join()
        self.clock.t += 1
        self.lobby.state({"id": a["id"], "token": a["token"], "x": 10**9, "z": -10**9, "points": -5})
        b = self.join("Bob")
        seen = self.lobby.state({"id": b["id"], "token": b["token"]})["players"][0]
        self.assertEqual(seen["x"], server.WORLD_LIMIT)
        self.assertEqual(seen["z"], -server.WORLD_LIMIT)
        self.assertEqual(seen["points"], 0)

    def test_too_fast_updates_are_ignored_but_answered(self):
        a = self.join()
        self.clock.t += 1
        self.lobby.state({"id": a["id"], "token": a["token"], "x": 1})
        self.lobby.state({"id": a["id"], "token": a["token"], "x": 2})
        b = self.join("Bob")
        self.assertEqual(self.lobby.state({"id": b["id"], "token": b["token"]})["players"][0]["x"], 1.0)


class HttpTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.httpd, cls.lobby = server.build_server("127.0.0.1", 0)
        cls.url = f"http://127.0.0.1:{cls.httpd.server_address[1]}"
        threading.Thread(target=cls.httpd.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.httpd.shutdown()
        cls.httpd.server_close()

    def call(self, path, body=None, method="POST", headers=None, raw=None):
        data = raw if raw is not None else (json.dumps(body).encode() if body is not None else b"")
        request = urllib.request.Request(self.url + path, data=data if method == "POST" else None, method=method,
                                         headers=headers if headers is not None else {"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status, json.loads(response.read() or b"{}"), response.headers
        except urllib.error.HTTPError as error:
            return error.code, json.loads(error.read() or b"{}"), error.headers

    def test_health_and_cors(self):
        status, body, headers = self.call("/healthz", method="GET")
        self.assertEqual((status, body["ok"]), (200, True))
        self.assertEqual(headers["Access-Control-Allow-Origin"], "*")
        request = urllib.request.Request(self.url + "/api/join", method="OPTIONS")
        with urllib.request.urlopen(request, timeout=5) as response:
            self.assertEqual(response.status, 204)
            self.assertIn("Content-Type", response.headers["Access-Control-Allow-Headers"])

    def test_full_round_trip(self):
        status, me, _ = self.call("/api/join", {"name": "Web", "room": "http-test", "color": "#112233"})
        self.assertEqual(status, 200)
        status, body, _ = self.call("/api/state", {"id": me["id"], "token": me["token"], "x": 3, "z": 4})
        self.assertEqual((status, body["players"]), (200, []))
        self.assertEqual(self.call("/api/leave", {"id": me["id"], "token": me["token"]})[0], 200)
        self.assertEqual(self.call("/api/state", {"id": me["id"], "token": me["token"]})[0], 401)

    def test_bad_requests(self):
        self.assertEqual(self.call("/api/nope", {})[0], 404)
        self.assertEqual(self.call("/api/join", None, headers={"Content-Type": "text/plain"}, raw=b"{}")[0], 415)
        self.assertEqual(self.call("/api/join", None, raw=b"not json")[0], 400)
        self.assertEqual(self.call("/api/join", None, raw=b"[1]")[0], 400)
        self.assertEqual(self.call("/api/join", None, raw=b"{" + b" " * 3000 + b"}")[0], 413)


class GameHostingTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.folder.name, "latest.html")
        self.httpd, _ = server.build_server("127.0.0.1", 0, game_file=self.path)
        self.url = f"http://127.0.0.1:{self.httpd.server_address[1]}"
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.folder.cleanup()

    def get(self, path, headers=None):
        try:
            with urllib.request.urlopen(urllib.request.Request(self.url + path, headers=headers or {}), timeout=5) as r:
                return r.status, r.read(), r.headers
        except urllib.error.HTTPError as error:
            return error.code, error.read(), error.headers

    def write(self, text):
        with open(self.path, "w", encoding="utf-8") as handle:
            handle.write(text)

    def test_nothing_published(self):
        self.assertEqual(self.get("/game/version.json")[0], 404)
        self.assertEqual(self.get("/game/latest.html")[0], 404)

    def test_version_matches_served_game_and_updates(self):
        self.write("<title>CITY RUN 3D v1.2.3 - x</title>hello")
        status, body, headers = self.get("/game/version.json")
        info = json.loads(body)
        self.assertEqual((status, info["version"]), (200, "1.2.3"))
        self.assertEqual(headers["Access-Control-Allow-Origin"], "*")
        status, game, headers = self.get("/game/latest.html")
        self.assertEqual(headers["Content-Type"], "text/html; charset=utf-8")
        self.assertEqual(hashlib.sha256(game).hexdigest(), info["sha256"])
        self.write("<title>CITY RUN 3D v1.3.0 - x</title>a newer and longer game")
        self.assertEqual(json.loads(self.get("/game/version.json")[1])["version"], "1.3.0")

    def test_website_and_downloads(self):
        self.write("<title>CITY RUN 3D v2.0.1</title>game body")
        status, page, headers = self.get("/")
        self.assertEqual((status, headers["Content-Type"]), (200, "text/html; charset=utf-8"))
        for needed in (b"Version 2.0.1", b'href="/play"', b'href="/download"', b'href="/download/launcher"'):
            self.assertIn(needed, page)
        self.assertNotIn(b"{{", page)
        status, body, headers = self.get("/download")
        self.assertEqual(status, 200)
        self.assertEqual(headers["Content-Disposition"], 'attachment; filename="city-run-3d-v2.0.1.html"')
        self.assertIn(b"game body", body)
        status, body, headers = self.get("/download/launcher")
        self.assertIn("city-run-launcher.html", headers["Content-Disposition"])
        status, body, headers = self.get("/intro.webm")
        self.assertEqual((status, headers["Content-Type"]), (200, "video/webm"))

    def test_website_without_a_game_and_unknown_paths(self):
        self.assertIn(b"coming soon", self.get("/")[1])
        self.assertEqual(self.get("/download")[0], 404)
        for path in ("/site/index.html", "/../server.py", "/download/../server.py", "/server.py"):
            self.assertEqual(self.get(path)[0], 404, path)

    def test_gzip_and_play_alias(self):
        self.write("<title>CITY RUN 3D v9.9.9</title>" + "abc" * 500)
        status, body, headers = self.get("/play", {"Accept-Encoding": "gzip"})
        self.assertEqual((status, headers["Content-Encoding"]), (200, "gzip"))
        self.assertIn(b"v9.9.9", gzip.decompress(body))


class NativeUpdateTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.httpd, _ = server.build_server("127.0.0.1", 0, native_dir=self.folder.name)
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()
        self.base = "http://127.0.0.1:%d" % self.httpd.server_address[1]

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        self.folder.cleanup()

    def put(self, pck, version):
        with open(os.path.join(self.folder.name, "game.pck"), "wb") as handle:
            handle.write(pck)
        with open(os.path.join(self.folder.name, "version.json"), "w") as handle:
            json.dump({"version": version}, handle)

    def get(self, path):
        with urllib.request.urlopen(self.base + path, timeout=5) as response:
            return response.read()

    def missing(self, path):
        with self.assertRaises(urllib.error.HTTPError) as error:
            self.get(path)
        self.assertEqual(error.exception.code, 404)

    def test_nothing_published(self):
        self.missing("/native/version.json")
        self.missing("/native/game.pck")

    def test_serves_the_update_with_its_checksum(self):
        pck = bytes(range(256)) * 100
        self.put(pck, "0.4.0")
        info = json.loads(self.get("/native/version.json"))
        self.assertEqual(info, {"version": "0.4.0", "sha256": hashlib.sha256(pck).hexdigest(), "size": len(pck)})
        self.assertEqual(self.get("/native/game.pck"), pck)

    def test_windows_installer_download_and_button(self):
        self.missing("/download/windows")
        self.assertNotIn(b"/download/windows", self.get("/"))
        setup = b"MZ" + bytes(range(256)) * 2000
        with open(os.path.join(self.folder.name, "CityRun3D-Setup.exe"), "wb") as handle:
            handle.write(setup)
        self.put(b"data", "0.4.0")
        with urllib.request.urlopen(self.base + "/download/windows", timeout=5) as response:
            self.assertIn('filename="CityRun3D-Setup-0.4.0.exe"', response.headers["Content-Disposition"])
            self.assertEqual(response.read(), setup)
        page = self.get("/")
        self.assertIn(b'href="/download/windows"', page)
        self.assertNotIn(b"{{WINDOWS}}", page)

    def test_a_broken_version_file_is_not_offered(self):
        self.put(b"data", "../../x")
        self.missing("/native/version.json")


class SuggestionTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.path = os.path.join(self.dir, "s.json")
        self.box = server.Suggestions(self.path)

    def idea(self, sid="abcdefgh1", text="Add a helicopter please", address="1.1.1.1"):
        return self.box.add({"id": sid, "name": "Sam", "text": text}, address)

    def test_stores_cleans_and_ignores_repeats(self):
        self.idea(text="  Add   a\n helicopter\x00 ")
        self.idea()  # same id again: not stored twice
        items = self.box.listing()["suggestions"]
        self.assertEqual(len(items), 1)
        self.assertEqual(items[0]["text"], "Add a helicopter")

    def test_rejects_empty_and_bad_ids_and_floods(self):
        with self.assertRaises(server.ApiError):
            self.idea(text="hi")
        with self.assertRaises(server.ApiError):
            self.idea(sid="no")
        for k in range(server.SUGGEST_PER_MINUTE):
            self.idea(sid=f"flood-{k:04d}xx")
        with self.assertRaises(server.ApiError) as flood:
            self.idea(sid="flood-overxx")
        self.assertEqual(flood.exception.status, 429)

    def test_text_is_limited_and_survives_a_restart(self):
        self.idea(text="x" * 5000)
        self.assertEqual(len(self.box.listing()["suggestions"][0]["text"]), server.SUGGEST_MAX_TEXT)
        again = server.Suggestions(self.path)
        self.assertEqual(len(again.listing()["suggestions"]), 1)

    def test_done_items_are_hidden_until_asked_for(self):
        self.idea()
        self.assertEqual(self.box.mark_done(["abcdefgh1"])["marked"], 1)
        self.assertEqual(self.box.listing()["suggestions"], [])
        self.assertEqual(len(self.box.listing(True)["suggestions"]), 1)


class SuggestionHttpTests(unittest.TestCase):
    def setUp(self):
        self.token = "test-owner-token"
        self.original = server.ADMIN_TOKEN_SHA256
        server.ADMIN_TOKEN_SHA256 = hashlib.sha256(self.token.encode()).hexdigest()
        box = server.Suggestions(os.path.join(tempfile.mkdtemp(), "s.json"))
        self.httpd, _ = server.build_server("127.0.0.1", 0, suggestions=box)
        self.port = self.httpd.server_address[1]
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def tearDown(self):
        self.httpd.shutdown()
        self.httpd.server_close()
        server.ADMIN_TOKEN_SHA256 = self.original

    def call(self, method, path, body=None, token=None):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(f"http://127.0.0.1:{self.port}{path}", data=data, method=method)
        if data is not None:
            req.add_header("Content-Type", "application/json")
        if token:
            req.add_header("Authorization", f"Bearer {token}")
        try:
            with urllib.request.urlopen(req) as res:
                return res.status, json.loads(res.read())
        except urllib.error.HTTPError as error:
            return error.code, json.loads(error.read())

    def test_anyone_can_send_but_only_the_owner_can_read(self):
        self.assertEqual(self.call("POST", "/api/suggest", {"id": "idea-0001", "name": "Kim", "text": "More bridges"})[0], 200)
        self.assertEqual(self.call("GET", "/api/suggestions")[0], 401)
        self.assertEqual(self.call("GET", "/api/suggestions", token="wrong")[0], 401)
        status, body = self.call("GET", "/api/suggestions", token=self.token)
        self.assertEqual(status, 200)
        self.assertEqual(body["suggestions"][0]["text"], "More bridges")
        self.assertEqual(self.call("POST", "/api/suggestions/done", {"ids": ["idea-0001"]})[0], 401)
        self.assertEqual(self.call("POST", "/api/suggestions/done", {"ids": ["idea-0001"]}, self.token)[1]["marked"], 1)
        self.assertEqual(self.call("GET", "/api/suggestions", token=self.token)[1]["suggestions"], [])


if __name__ == "__main__":
    unittest.main()
