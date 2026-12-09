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
    GET  /game/latest.html  -> the published game itself (also at /play)
    GET  /                  -> the website: intro video, play in the browser, or download
    GET  /download          -> the game as a file; /download/launcher -> the launcher
"""
import gzip
import hashlib
import json
import math
import os
import re
import secrets
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = 1
GAME_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "game", "latest.html")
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
MAX_BODY = 2048
MAX_PLAYERS_PER_ROOM = 12
MAX_ROOMS = 60
IDLE_SECONDS = 6.0          # a player with no update for this long is dropped
MIN_INTERVAL = 0.04         # updates arriving faster than this are ignored (still answered)
JOINS_PER_MINUTE = 20       # per address
WORLD_LIMIT = 40000.0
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
        keys = ("id", "name", "color", "x", "y", "z", "h", "speed", "foot", "points", "air")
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
                "air": False, "seen": now, "updated": 0.0,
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
        with self.lock:
            self._prune()
            room, player = self._find(data)
            now = self.clock()
            player["seen"] = now
            if now - player["updated"] >= MIN_INTERVAL:
                player.update(x=x, y=y, z=z, h=h, speed=speed, foot=foot, air=air, points=max(0, points), updated=now)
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


def make_handler(lobby, behind_proxy, game):
    routes = {
        "/api/join": lambda data, ip: lobby.join(data, ip),
        "/api/state": lambda data, ip: lobby.state(data),
        "/api/leave": lambda data, ip: lobby.leave(data),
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
            if path == "/healthz":
                self.reply_json(200, dict(ok=True, version=VERSION, **lobby.stats()))
                return
            if path in ("/", "/index.html"):
                page, data = site_file("index.html"), game.load()
                if page:
                    info = data["info"] if data else {"version": "coming soon", "size": 0}
                    page = page.replace(b"{{VERSION}}", info["version"].encode())
                    page = page.replace(b"{{SIZE}}", f"{info['size'] / 1048576:.1f}".encode())
                    self.reply_file(page, "text/html; charset=utf-8")
                    return
            elif path == "/download":
                data = game.load()
                if data:
                    safe = re.sub(r"[^0-9.]", "", data["info"]["version"]) or "latest"
                    self.reply_file(data["body"], "text/html; charset=utf-8", f"city-run-3d-v{safe}.html")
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
                route = routes.get(self.path.split("?", 1)[0])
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


def build_server(host, port, lobby=None, behind_proxy=False, game_file=GAME_FILE):
    lobby = lobby or Lobby()
    return Server((host, port), make_handler(lobby, behind_proxy, GameStore(game_file))), lobby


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
