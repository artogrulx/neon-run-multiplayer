#!/usr/bin/env python3
"""NEON RUN multiplayer service.

A small server with no outside packages. Players in the same room see each
other's cars in the game. Rooms live in memory only: nothing is saved to disk,
and a player disappears a few seconds after they stop sending updates.

Routes (all JSON, POST except /healthz):
    GET  /healthz     -> {"ok": true, ...}
    POST /api/join    {"room", "name", "color"}              -> {"id", "token", "room", "players"}
    POST /api/state   {"id", "token", "x", "y", "z", ...}    -> {"players": [...]}
    POST /api/leave   {"id", "token"}                        -> {"ok": true}
    GET  /game/version.json -> {"version", "sha256", "size"} of the published game
    GET  /native/version.json, /native/game.pck -> the update for the installed app
    GET  /download/windows   -> the Windows installer
    GET  /game/latest.html  -> the published game itself (also at /play)
    GET  /                  -> the website: intro video, play in the browser, or download
    GET  /download          -> the game as a file; /download/launcher -> the launcher
    POST /api/suggest       {"id", "name", "text"}  -> {"ok": true}        (anyone: ideas from players)
    GET  /api/suggestions   Authorization: Bearer <admin token> -> the ideas, newest last (owner only)
    POST /api/suggestions/done  {"ids": [...]} + the same header -> marks ideas as handled
"""
import base64
import gzip
import hashlib
import json
import math
import os
import re
import secrets
import shutil
import threading
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = 1
GAME_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "game", "latest.html")
NATIVE_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "native-dist")
SITE_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "site")


def site_file(name):
    """One of the fixed website files, or None. Names never come from the request."""
    try:
        with open(os.path.join(SITE_DIR, name), "rb") as handle:
            return handle.read()
    except OSError:
        return None


class GameStore:
    """The published game file, re-read only when it changes on disk."""

    def __init__(self, path):
        self.path = path
        self.lock = threading.Lock()
        self.stamp = None
        self.data = None

    def load(self):
        try:
            stat = os.stat(self.path)
        except OSError:
            return None
        with self.lock:
            stamp = (stat.st_mtime_ns, stat.st_size)
            if stamp != self.stamp:
                with open(self.path, "rb") as handle:
                    body = handle.read()
                title = re.search(rb"<title>[^<]*?v(\d+\.\d+\.\d+)", body)
                self.data = {
                    "body": body,
                    "gzip": gzip.compress(body, 6),
                    "info": {
                        "version": title.group(1).decode() if title else "unknown",
                        "sha256": hashlib.sha256(body).hexdigest(),
                        "size": len(body),
                    },
                }
                self.stamp = stamp
            return self.data
class NativeStore:
    """The published update for the installed app: native-dist/game.pck and its version.json."""

    def __init__(self, folder):
        self.folder = folder
        self.lock = threading.Lock()
        self.stamp = None
        self.data = None

    def installer(self):
        """The Windows installer: (path, size, download name), or None if none has been published."""
        path = os.path.join(self.folder, "CityRun3D-Setup.exe")
        try:
            size = os.stat(path).st_size
        except OSError:
            return None
        info = self.load()
        suffix = "-" + info["info"]["version"] if info else ""
        return path, size, f"CityRun3D-Setup{suffix}.exe"

    def load(self):
        pck = os.path.join(self.folder, "game.pck")
        meta = os.path.join(self.folder, "version.json")
        try:
            stamp = tuple((os.stat(f).st_mtime_ns, os.stat(f).st_size) for f in (pck, meta))
        except OSError:
            return None
        with self.lock:
            if stamp != self.stamp:
                try:
                    with open(pck, "rb") as handle:
                        body = handle.read()
                    with open(meta, "r", encoding="utf-8") as handle:
                        version = str(json.load(handle)["version"])
                except (OSError, ValueError, KeyError, TypeError):
                    return None
                if not re.fullmatch(r"[0-9]{1,4}(\.[0-9]{1,4}){1,3}", version):
                    return None
                self.data = {"body": body, "info": {"version": version, "sha256": hashlib.sha256(body).hexdigest(), "size": len(body)}}
                self.stamp = stamp
            return self.data


MAX_BODY = 2048
MAX_PLAYERS_PER_ROOM = 12
MAX_ROOMS = 60
IDLE_SECONDS = 6.0          # a player with no update for this long is dropped
MIN_INTERVAL = 0.04         # updates arriving faster than this are ignored (still answered)
JOINS_PER_MINUTE = 20       # per address
WORLD_LIMIT = 10_000_000.0  # the game world is endless
SUGGEST_FILE = os.environ.get("SUGGEST_FILE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "data", "suggestions.json")
SUGGEST_MAX_TEXT = 2000
SUGGEST_MAX_STORED = 1000
SUGGEST_PER_MINUTE = 6      # per address
# Only the SHA-256 of the owner's token lives here, so the token itself is never in the repository.
ADMIN_TOKEN_SHA256 = os.environ.get("ADMIN_TOKEN_SHA256") or "018b5030d3242e3b2d58077794daa99ebcaea749f61dcd0abc1f35d16c08e6ec"
ID_RE = re.compile(r"[A-Za-z0-9_-]{8,40}")
ROOM_RE = re.compile(r"[a-z0-9_-]{1,20}")
COLOR_RE = re.compile(r"#[0-9a-fA-F]{6}")
PALETTE = ["#ff64aa", "#43ffe6", "#ffd34d", "#a38bff", "#7dff6a", "#ff7a2e", "#5aa9ff", "#ff5d5d"]
DEFAULT_ROOM = "lobby"


class ApiError(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status
        self.message = message


def clean_name(value):
    text = value if isinstance(value, str) else ""
    text = "".join(ch for ch in text if ch.isprintable())
    text = re.sub(r"\s+", " ", text).strip()[:20]
    return text or "Player"


def tag(value):
    """A short id such as "heli" or "leaf"; anything else becomes empty."""
    return value if isinstance(value, str) and re.fullmatch(r"[a-z0-9_-]{1,16}", value) else ""


def number(data, key, limit, default=0.0):
    value = data.get(key, default)
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
        raise ApiError(400, f"{key} must be a number.")
    return max(-limit, min(limit, float(value)))


class Lobby:
    """All rooms and players. Every public method takes the lock."""

    def __init__(self, clock=time.monotonic):
        self.clock = clock
        self.lock = threading.Lock()
        self.rooms = {}      # room -> {player id -> player dict}
        self.joins = {}      # address -> [timestamps]
        self.next_id = 1

    # ---- helpers (call with the lock held)
    def _prune(self):
        now = self.clock()
        for room in list(self.rooms):
            players = self.rooms[room]
            for pid in [p for p, v in players.items() if now - v["seen"] > IDLE_SECONDS]:
                del players[pid]
            if not players:
                del self.rooms[room]
        for address in list(self.joins):
            self.joins[address] = [t for t in self.joins[address] if now - t < 60]
            if not self.joins[address]:
                del self.joins[address]

    @staticmethod
    def _public(player, now):
        keys = ("id", "name", "color", "x", "y", "z", "h", "speed", "foot", "points", "air", "m", "v")
        out = {k: player[k] for k in keys}
        out["age"] = round(now - player["seen"], 2)
        return out

    def _find(self, data):
        pid, token = data.get("id"), data.get("token")
        if isinstance(pid, bool) or not isinstance(pid, int) or not isinstance(token, str):
            raise ApiError(401, "Please join again.")
        for room, players in self.rooms.items():
            player = players.get(pid)
            if player and secrets.compare_digest(player["token"], token):
                return room, player
        raise ApiError(401, "Please join again.")

    # ---- routes
    def join(self, data, address):
        room = data.get("room", DEFAULT_ROOM)
        room = room.strip().lower() if isinstance(room, str) else DEFAULT_ROOM
        room = room or DEFAULT_ROOM
        if not ROOM_RE.fullmatch(room):
            raise ApiError(400, "Room code: 1-20 characters, using a-z, 0-9, dash or underscore.")
        name = clean_name(data.get("name"))
        with self.lock:
            self._prune()
            now = self.clock()
            recent = self.joins.setdefault(address, [])
            if len(recent) >= JOINS_PER_MINUTE:
                raise ApiError(429, "Too many joins. Wait a minute and try again.")
            if room not in self.rooms and len(self.rooms) >= MAX_ROOMS:
                raise ApiError(503, "The server is busy. Try again later.")
            players = self.rooms.setdefault(room, {})
            if len(players) >= MAX_PLAYERS_PER_ROOM:
                raise ApiError(409, f"That room is full ({MAX_PLAYERS_PER_ROOM} players).")
            recent.append(now)
            pid = self.next_id
            self.next_id += 1
            color = data.get("color")
            if not (isinstance(color, str) and COLOR_RE.fullmatch(color)):
                color = PALETTE[pid % len(PALETTE)]
            players[pid] = {
                "id": pid, "token": secrets.token_urlsafe(24), "name": name, "color": color.lower(),
                "x": 0.0, "y": 0.0, "z": 0.0, "h": 0.0, "speed": 0.0, "foot": False, "points": 0,
                "air": False, "m": "", "v": "", "seen": now, "updated": 0.0,
            }
            return {
                "id": pid, "token": players[pid]["token"], "room": room, "name": name,
                "players": [self._public(p, now) for p in players.values() if p["id"] != pid],
            }

    def state(self, data):
        x = number(data, "x", WORLD_LIMIT)
        y = number(data, "y", 500.0)
        z = number(data, "z", WORLD_LIMIT)
        h = number(data, "h", 100.0)
        speed = number(data, "speed", 300.0)
        points = int(number(data, "points", 10**9))
        foot, air = bool(data.get("foot")), bool(data.get("air"))
        m, v = tag(data.get("m")), tag(data.get("v"))  # what the player is in: mode and car model
        with self.lock:
            self._prune()
            room, player = self._find(data)
            now = self.clock()
            player["seen"] = now
            if now - player["updated"] >= MIN_INTERVAL:
                player.update(x=x, y=y, z=z, h=h, speed=speed, foot=foot, air=air, m=m, v=v, points=max(0, points), updated=now)
            others = [self._public(p, now) for p in self.rooms[room].values() if p["id"] != player["id"]]
            return {"players": others, "room": room, "count": len(self.rooms[room])}

    def leave(self, data):
        with self.lock:
            self._prune()
            try:
                room, player = self._find(data)
            except ApiError:
                return {"ok": True}
            del self.rooms[room][player["id"]]
            if not self.rooms[room]:
                del self.rooms[room]
            return {"ok": True}

    def stats(self):
        with self.lock:
            self._prune()
            return {"rooms": len(self.rooms), "players": sum(len(p) for p in self.rooms.values())}


class GitHubStore:
    """Keeps a copy of the ideas in a file on its own branch of a GitHub repository, so they survive a restart
    of a free server. Nothing here runs unless a token is set. The branch is not the one the server deploys from,
    so saving an idea never restarts the server. Saving happens in the background a few seconds after a change."""

    def __init__(self, token, repo, branch="ideas-data", path="ideas.json", api="https://api.github.com", wait=3.0):
        self.token, self.repo, self.branch, self.path, self.api, self.wait = token, repo, branch, path, api.rstrip("/"), wait
        self.sha = None
        self.dirty = threading.Event()
        self.snapshot = lambda: []
        self.merge = lambda items: None

    def _call(self, method, url, body=None):
        data = json.dumps(body).encode() if body is not None else None
        request = urllib.request.Request(self.api + url, data=data, method=method, headers={
            "Authorization": "Bearer " + self.token, "Accept": "application/vnd.github+json",
            "User-Agent": "city-run-server", "X-GitHub-Api-Version": "2022-11-28", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=20) as response:
                raw = response.read()
                return response.status, (json.loads(raw) if raw else None)
        except urllib.error.HTTPError as error:
            try:
                return error.code, json.loads(error.read() or b"null")
            except ValueError:
                return error.code, None

    def ensure_branch(self):
        status, _ = self._call("GET", f"/repos/{self.repo}/git/ref/heads/{self.branch}")
        if status == 200:
            return True
        if status != 404:
            return False
        status, repo = self._call("GET", f"/repos/{self.repo}")
        base = repo.get("default_branch", "main") if status == 200 and isinstance(repo, dict) else "main"
        status, ref = self._call("GET", f"/repos/{self.repo}/git/ref/heads/{base}")
        if status != 200:
            return False
        status, _ = self._call("POST", f"/repos/{self.repo}/git/refs", {"ref": "refs/heads/" + self.branch, "sha": ref["object"]["sha"]})
        return status in (200, 201)

    def fetch(self):
        """The saved ideas, or None if they could not be read. A missing file means no ideas yet."""
        status, body = self._call("GET", f"/repos/{self.repo}/contents/{self.path}?ref={self.branch}")
        if status == 404:
            self.sha = None
            return []
        if status != 200 or not isinstance(body, dict):
            return None
        self.sha = body.get("sha")
        try:
            loaded = json.loads(base64.b64decode(body.get("content", "")).decode("utf-8") or "[]")
        except ValueError:
            return None
        return loaded if isinstance(loaded, list) else None

    def push(self, items):
        for _ in range(2):
            body = {"message": "Save ideas", "branch": self.branch,
                    "content": base64.b64encode(json.dumps(items, indent=1, ensure_ascii=False).encode("utf-8")).decode()}
            if self.sha:
                body["sha"] = self.sha
            status, reply = self._call("PUT", f"/repos/{self.repo}/contents/{self.path}", body)
            if status in (200, 201) and isinstance(reply, dict):
                self.sha = (reply.get("content") or {}).get("sha", self.sha)
                return True
            if status in (409, 422):  # the file changed under us: learn its newest version and try once more
                self.fetch()
                continue
            return False
        return False

    def start(self, merge, snapshot):
        self.merge, self.snapshot = merge, snapshot
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self):
        loaded = False
        while True:
            try:
                if not loaded:
                    if self.ensure_branch():
                        found = self.fetch()
                        if found is not None:
                            self.merge(found)
                            loaded = True
                    if not loaded:
                        time.sleep(30)
                        continue
                self.dirty.wait()
                time.sleep(self.wait)
                self.dirty.clear()
                if not self.push(self.snapshot()):
                    time.sleep(20)
                    self.dirty.set()
            except Exception as error:  # never let the saver die
                print("idea saver:", type(error).__name__, flush=True)
                time.sleep(30)

    def changed(self):
        self.dirty.set()


class Suggestions:
    """Ideas from players. Kept in memory and saved to a file; the game also remembers what it sent and
    sends it again if the server forgot (a free server loses its files when it restarts)."""

    def __init__(self, path=None, wall=time.time, clock=time.monotonic, remote=None):
        self.path, self.wall, self.clock, self.remote = path, wall, clock, remote
        self.lock = threading.Lock()
        self.items = []
        self.recent = {}   # address -> [timestamps]
        self.failures = {}  # address -> [timestamps] of wrong admin tokens
        if path:
            try:
                with open(path, "r", encoding="utf-8") as handle:
                    loaded = json.load(handle)
                if isinstance(loaded, list):
                    self.items = [i for i in loaded if isinstance(i, dict) and isinstance(i.get("id"), str)][-SUGGEST_MAX_STORED:]
            except (OSError, ValueError):
                pass
        if remote:
            remote.start(self._merge_remote, self._copy)

    def _copy(self):
        with self.lock:
            return [dict(i) for i in self.items]

    def _merge_remote(self, loaded):
        """Ideas saved on GitHub come back after a restart. Ideas seen on both sides keep 'handled' if either has it."""
        with self.lock:
            have = {i["id"]: i for i in self.items}
            for item in loaded:
                if not isinstance(item, dict) or not isinstance(item.get("id"), str):
                    continue
                mine = have.get(item["id"])
                if mine:
                    mine["done"] = bool(mine.get("done") or item.get("done"))
                else:
                    self.items.append(item)
                    have[item["id"]] = item
            self.items.sort(key=lambda i: i.get("time", 0))
            del self.items[:-SUGGEST_MAX_STORED]
        self._save()

    def _save(self):
        if self.remote:
            self.remote.changed()
        if not self.path:
            return
        try:
            os.makedirs(os.path.dirname(self.path), exist_ok=True)
            tmp = self.path + ".tmp"
            with open(tmp, "w", encoding="utf-8") as handle:
                json.dump(self.items, handle)
            os.replace(tmp, self.path)
        except OSError:
            pass

    @staticmethod
    def _clean(value, limit):
        text = value if isinstance(value, str) else ""
        text = "".join(ch if ch.isprintable() else " " for ch in text)
        return re.sub(r"\s+", " ", text).strip()[:limit]

    def add(self, data, address):
        sid = data.get("id")
        if not isinstance(sid, str) or not ID_RE.fullmatch(sid):
            raise ApiError(400, "Invalid request.")
        text = self._clean(data.get("text"), SUGGEST_MAX_TEXT)
        if len(text) < 3:
            raise ApiError(400, "Write a few words about your idea.")
        name = self._clean(data.get("name"), 20) or "Player"
        version = self._clean(data.get("version"), 12)
        with self.lock:
            if any(i["id"] == sid for i in self.items):
                return {"ok": True, "stored": len(self.items), "again": True}
            now = self.clock()
            recent = [t for t in self.recent.get(address, []) if now - t < 60]
            if len(recent) >= SUGGEST_PER_MINUTE:
                self.recent[address] = recent
                raise ApiError(429, "Too many ideas at once. Wait a minute and try again.")
            recent.append(now)
            self.recent[address] = recent
            if len(self.recent) > 2000:
                self.recent = {a: v for a, v in self.recent.items() if v and now - v[-1] < 60}
            when = int(self.wall())
            self.items.append({"id": sid, "name": name, "text": text, "version": version, "time": when, "done": False})
            del self.items[:-SUGGEST_MAX_STORED]
            self._save()
            return {"ok": True, "stored": len(self.items)}

    def check_admin(self, header, address):
        now = self.clock()
        with self.lock:
            bad = [t for t in self.failures.get(address, []) if now - t < 60]
            if len(bad) >= 10:
                raise ApiError(429, "Too many tries.")
            token = header[7:].strip() if isinstance(header, str) and header.lower().startswith("bearer ") else ""
            digest = hashlib.sha256(token.encode()).hexdigest()
            if not secrets.compare_digest(digest, ADMIN_TOKEN_SHA256):
                bad.append(now)
                self.failures[address] = bad
                raise ApiError(401, "Not allowed.")

    def listing(self, show_done=False):
        with self.lock:
            return {"suggestions": [dict(i) for i in self.items if show_done or not i["done"]], "total": len(self.items)}

    def mark_done(self, ids):
        ids = {i for i in ids if isinstance(i, str)} if isinstance(ids, list) else set()
        with self.lock:
            count = 0
            for item in self.items:
                if item["id"] in ids and not item["done"]:
                    item["done"] = True
                    count += 1
            if count:
                self._save()
            return {"ok": True, "marked": count}


def make_handler(lobby, behind_proxy, game, suggestions, native):
    routes = {
        "/api/join": lambda data, ip: lobby.join(data, ip),
        "/api/state": lambda data, ip: lobby.state(data),
        "/api/leave": lambda data, ip: lobby.leave(data),
        "/api/suggest": lambda data, ip: suggestions.add(data, ip),
    }

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"
        server_version = "NeonRunMultiplayer"
        sys_version = ""
        timeout = 30

        def log_message(self, fmt, *args):
            pass

        def client_ip(self):
            if behind_proxy:
                forwarded = self.headers.get("X-Forwarded-For", "").split(",")[0].strip()
                if forwarded:
                    return forwarded[:64]
            return self.client_address[0]

        def reply(self, status, body=b""):
            self.send_response(status)
            if status != 204:
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            # No cookies are used: every request carries its own player token.
            self.send_header("Access-Control-Allow-Origin", "*")
            if self.command == "OPTIONS":
                self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
                self.send_header("Access-Control-Allow-Headers", "Content-Type")
                self.send_header("Access-Control-Max-Age", "86400")
            if self.close_connection:
                self.send_header("Connection", "close")
            self.end_headers()
            if body and self.command != "HEAD":
                self.wfile.write(body)

        def reply_json(self, status, value):
            self.reply(status, json.dumps(value).encode())

        def do_OPTIONS(self):
            self.reply(204)

        def reply_file(self, body, content_type, download_as=None):
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            if download_as:
                self.send_header("Content-Disposition", f'attachment; filename="{download_as}"')
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)

        def reply_download(self, path, size, name):
            """A big file, sent a piece at a time so it is never held in memory."""
            with open(path, "rb") as handle:
                self.send_response(200)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(size))
                self.send_header("Content-Disposition", f'attachment; filename="{name}"')
                self.send_header("Cache-Control", "no-store")
                self.send_header("X-Content-Type-Options", "nosniff")
                self.send_header("Referrer-Policy", "no-referrer")
                self.end_headers()
                if self.command == "HEAD":
                    return
                try:
                    shutil.copyfileobj(handle, self.wfile, 65536)
                except (ConnectionError, TimeoutError):
                    self.close_connection = True

        def reply_game(self, data):
            zipped = "gzip" in self.headers.get("Accept-Encoding", "")
            body = data["gzip"] if zipped else data["body"]
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            if zipped:
                self.send_header("Content-Encoding", "gzip")
            self.send_header("Vary", "Accept-Encoding")
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Referrer-Policy", "no-referrer")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)

        def do_GET(self):
            path = self.path.split("?", 1)[0]
            if path in ("/game/version.json", "/game/latest.html", "/play"):
                data = game.load()
                if not data:
                    self.reply_json(404, {"error": "No game has been published yet."})
                elif path == "/game/version.json":
                    self.reply_json(200, data["info"])
                else:
                    self.reply_game(data)
                return
            if path in ("/native/version.json", "/native/game.pck"):
                data = native.load()
                if not data:
                    self.reply_json(404, {"error": "No app update has been published yet."})
                elif path == "/native/version.json":
                    self.reply_json(200, data["info"])
                else:
                    self.reply_file(data["body"], "application/octet-stream")
                return
            if path == "/api/suggestions":
                try:
                    suggestions.check_admin(self.headers.get("Authorization", ""), self.client_ip())
                    show_done = "all=1" in self.path
                    self.reply_json(200, suggestions.listing(show_done))
                except ApiError as error:
                    self.reply_json(error.status, {"error": error.message})
                return
            if path == "/healthz":
                self.reply_json(200, dict(ok=True, version=VERSION, **lobby.stats()))
                return
            if path in ("/", "/index.html"):
                page, data = site_file("index.html"), game.load()
                if page:
                    info = data["info"] if data else {"version": "coming soon", "size": 0}
                    page = page.replace(b"{{VERSION}}", info["version"].encode())
                    page = page.replace(b"{{SIZE}}", f"{info['size'] / 1048576:.1f}".encode())
                    setup, button = native.installer(), ""
                    if setup:
                        button = (f'<a href="/download/windows">\u229e Windows app<small>Installer, {setup[1] / 1048576:.0f} MB, updates itself. '
                                  'Windows may warn because it is not signed yet.</small></a>')
                    page = page.replace(b"{{WINDOWS}}", button.encode())
                    self.reply_file(page, "text/html; charset=utf-8")
                    return
            elif path == "/download":
                data = game.load()
                if data:
                    safe = re.sub(r"[^0-9.]", "", data["info"]["version"]) or "latest"
                    self.reply_file(data["body"], "text/html; charset=utf-8", f"city-run-3d-v{safe}.html")
                    return
            elif path == "/download/windows":
                setup = native.installer()
                if setup:
                    self.reply_download(*setup)
                    return
            elif path == "/download/launcher":
                body = site_file("city-run-launcher.html")
                if body:
                    self.reply_file(body, "text/html; charset=utf-8", "city-run-launcher.html")
                    return
            elif path == "/intro.webm":
                body = site_file("intro.webm")
                if body:
                    self.reply_file(body, "video/webm")
                    return
            self.reply_json(404, {"error": "Not found."})

        do_HEAD = do_GET

        def do_POST(self):
            try:
                length = self.headers.get("Content-Length", "")
                if self.headers.get("Transfer-Encoding") or not re.fullmatch(r"[0-9]{1,9}", length):
                    self.close_connection = True
                    raise ApiError(411, "Invalid request.")
                if int(length) > MAX_BODY:
                    self.close_connection = True
                    raise ApiError(413, "Request is too large.")
                raw = self.rfile.read(int(length))
                clean_path = self.path.split("?", 1)[0]
                route = routes.get(clean_path)
                if clean_path == "/api/suggestions/done":
                    suggestions.check_admin(self.headers.get("Authorization", ""), self.client_ip())
                    route = lambda data, ip: suggestions.mark_done(data.get("ids"))
                if not route:
                    raise ApiError(404, "Not found.")
                if not self.headers.get("Content-Type", "").startswith("application/json"):
                    raise ApiError(415, "Invalid request.")
                try:
                    data = json.loads(raw)
                except (ValueError, RecursionError):
                    raise ApiError(400, "Invalid request.") from None
                if not isinstance(data, dict):
                    raise ApiError(400, "Invalid request.")
                self.reply_json(200, route(data, self.client_ip()))
            except ApiError as error:
                self.reply_json(error.status, {"error": error.message})
            except (ConnectionError, TimeoutError):
                self.close_connection = True
            except Exception as error:  # never leak details to the player
                print(f"Request failed: {type(error).__name__}: {error}", flush=True)
                self.reply_json(500, {"error": "Something went wrong on the server."})

    return Handler


class Server(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 64


def github_store():
    """Permanent saving of ideas, only when IDEAS_GITHUB_TOKEN is set on the server."""
    token = os.environ.get("IDEAS_GITHUB_TOKEN", "").strip()
    if not token:
        return None
    return GitHubStore(token, os.environ.get("IDEAS_GITHUB_REPO", "artogrulx/neon-run-multiplayer"),
                       os.environ.get("IDEAS_GITHUB_BRANCH", "ideas-data"), api=os.environ.get("IDEAS_GITHUB_API", "https://api.github.com"))


def build_server(host, port, lobby=None, behind_proxy=False, game_file=GAME_FILE, suggestions=None, native_dir=NATIVE_DIR):
    lobby = lobby or Lobby()
    suggestions = suggestions or Suggestions(SUGGEST_FILE, remote=github_store())
    handler = make_handler(lobby, behind_proxy, GameStore(game_file), suggestions, NativeStore(native_dir))
    return Server((host, port), handler), lobby


def main():
    port = int(os.environ.get("PORT", "8000"))
    host = "0.0.0.0" if os.environ.get("PORT") else "127.0.0.1"
    behind_proxy = bool(os.environ.get("RENDER"))
    server, _ = build_server(host, port, behind_proxy=behind_proxy)
    print(f"NEON RUN multiplayer on http://{host}:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
