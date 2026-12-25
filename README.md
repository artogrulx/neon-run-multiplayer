# NEON RUN multiplayer

A small server that lets people in the same room see each other's cars in the
game **NEON RUN 3D**. It has no outside packages (Python 3.9 or newer) and keeps
everything in memory: nothing is saved, and a player vanishes about 6 seconds
after the game stops sending updates.

Multiplayer is optional in the game. It starts **off** every time. The player
switches it on from the start or pause screen (**🌐 Online**), types this
server's address, a name and a room code. While it is off, the game sends nothing.

## Put it online (free)

1. Push this repository to GitHub (keep it private if you like).
2. On <https://dashboard.render.com> choose **New +**, then **Blueprint**, and pick this repository.
3. Press **Apply**. When it is live, copy the address, for example `https://neon-run-multiplayer-xxxx.onrender.com`.
4. In the game: **🌐 Online**, paste the address, tick **Play online**.
   To prefill the address for everyone, put it in `MP_DEFAULT_SERVER` near the top of the online-play code in the game file.

The free plan sleeps after 15 minutes without visitors. The first join after that
can take about a minute, and the game shows "Joining…" while it waits.

## Try it on your own computer

```bash
python3 server.py
```

Then use `http://127.0.0.1:8000` as the server address in the game. The game also
accepts plain `http://` for `localhost` and home-network addresses (192.168.x.x,
10.x.x.x), so friends on the same Wi-Fi can play. Any other address must be `https://`.
For a home network start it with `PORT=8000 python3 server.py` so it listens on all addresses.

## How it works

The game sends its position about 10 times a second and gets the other players
back in the same reply. It draws them with smoothing, plus a name tag, a dot on
the minimap and a small score list.

| Route | Body | Answer |
| --- | --- | --- |
| `GET /healthz` | | `{"ok": true, "players": 2, "rooms": 1}` |
| `POST /api/join` | `{"room", "name", "color"}` | `{"id", "token", "room", "players"}` |
| `POST /api/state` | `{"id", "token", "x", "y", "z", "h", "speed", "foot", "points", "air"}` | `{"players": [...], "count": 3}` |
| `POST /api/leave` | `{"id", "token"}` | `{"ok": true}` |
| `POST /api/suggest` | `{"id", "name", "text"}` | `{"ok": true}` (ideas from players, 6 a minute per address, 400 characters) |
| `GET /api/suggestions` | header `Authorization: Bearer <owner token>` | the ideas, newest last (owner only) |
| `POST /api/suggestions/done` | `{"ids": [...]}` + the same header | marks ideas as handled |

Errors look like `{"error": "text"}`. The `token` is secret and only belongs to
one player; other players never receive it.

## Ideas box

Players send ideas from the game (💡 Ideas). Only the SHA-256 of the owner's token is in `server.py`; the token itself stays on the
owner's computer. Ideas are saved to `data/suggestions.json`, but a free Render server forgets its files when it restarts, so the game
re-sends the player's last ideas now and then (the same id is never stored twice). For permanent storage, add a Render disk and set `SUGGEST_FILE` to a path on it.

## Rules the server enforces

- Room codes: 1-20 characters of `a-z`, `0-9`, `-` or `_` (default `lobby`). Anyone who knows a code can join that room, so use a long code for private games.
- Up to 12 players per room and 60 rooms in total.
- 20 joins per minute per address. Updates faster than 25 per second are ignored.
- Names are cleaned (control characters removed, 20 characters). Numbers are limited to the world size.
- No accounts and no personal data. The server only holds the name, car colour, position and score a player sends.

## The website

The server's front page shows the intro video with two buttons: **Play the demo**
(the game in the browser) and **Download the game** (one HTML file), plus a link to
the auto-updating launcher. The page is `site/index.html`.

## Hosting the game (auto-update)

The server also hands out the newest game. The launcher (`city-run-launcher.html`
in the game folder) asks `/game/version.json`, downloads `/game/latest.html` when
it has changed, keeps a copy for offline play and runs it. `/play` opens the game
straight from the server.

Publish a new version from the game folder:

```bash
python3 publish.py
```

It copies the game into `game/latest.html`, commits, pushes and waits for Render to
redeploy. **The published game can be downloaded by anyone who knows the address**,
so never put passwords or secret keys in it. Whoever can push to this repository
controls the code every launcher runs, so keep the repository private.

## Tests

```bash
python3 -m unittest discover -s tests -v
```

GitHub runs them on every push (`.github/workflows/test.yml`).

## Privacy

Players see each other's name and score. Traffic is unencrypted only on a home
network address; the deployed server uses HTTPS. Do not put real names or
private information in the name field.

## Windows app

`native/` is the game as an installed program (built with Godot, no web engine). The server offers the installer at
`/download/windows` and updates at `/native/`. To publish a new one: raise the number in `native/version.json` and
`native/export_presets.cfg`, run `native/installer/build.sh`, then `native/installer/release.sh`, and commit `native-dist/`.
Steam: see `native/steam/STEAM.md`.
