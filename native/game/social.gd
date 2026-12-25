extends Node
# The CARs gamer group chat and the ideas box, talking to the same servers as the web game.
# Chat stays off until you sign in. The password goes to the chat server once and is never saved.

const Hud = preload("res://game/hud.gd")
const Net = preload("res://game/net.gd")
const Online = preload("res://game/online.gd")

const CHAT_SERVER := "https://messaging-app-cby7.onrender.com"
const CHAT_GROUP := "CARs gamer"
const WIDTH := 368

var g
var panel := ""      # "chat" or "ideas" while that sheet is open
var open := false    # the chat window in the game
var state := "out"   # out, signing, nogroup, ready
var token := ""
var me := {}
var messages: Array = []
var unread := 0
var ideas: Array = []

var _chat: Net
var _ideas: Net
var _chat_server := CHAT_SERVER
var _ideas_server := Online.SERVER
var _chat_file := "user://chat.json"
var _ideas_file := "user://ideas.json"
var _user := ""
var _gen := 0
var _group := -1
var _members := 0
var _cursor = null
var _last_id := 0
var _read_sent := 0
var _seen := {}
var _poll_in := -1.0
var _backoff := 0.0
var _warmed := false
var _sending := false
var _resend_in := 20.0

var _sheets: CanvasLayer
var _chat_sheet: Control
var _idea_sheet: Control
var _screen: CanvasLayer
var _window: PanelContainer
var _feed: VBoxContainer
var _log: RichTextLabel
var _meta: Label
var _err: Label
var _say_in: LineEdit
var _user_in: LineEdit
var _pass_in: LineEdit
var _keep: CheckBox
var _status: Label
var _sign_in: Button
var _sign_out: Button
var _chat_close: Button
var _bubble: Button
var _idea_name: LineEdit
var _idea_text: TextEdit
var _idea_count: Label
var _idea_msg: Label
var _idea_send: Button

func setup() -> void:
	if g.testing():  # tests only ever talk to servers on this computer, and keep their own files
		_chat_server = g.arg("chat")
		_ideas_server = g.arg("server")
		_chat_file = "user://test_chat.json"
		_ideas_file = "user://test_ideas.json"
		DirAccess.remove_absolute(_chat_file)
		DirAccess.remove_absolute(_ideas_file)
	_chat = Net.new()
	_ideas = Net.new()
	add_child(_chat)
	add_child(_ideas)
	if Net.address_ok(_chat_server):
		_chat.set_base(_chat_server)
	if Net.address_ok(_ideas_server):
		_ideas.set_base(_ideas_server)
	_build_chat_sheet()
	_build_idea_sheet()
	_build_window()
	var saved = _read(_chat_file)
	if saved is Dictionary:
		_user = str(saved.get("user", ""))
		token = str(saved.get("token", ""))
	_user_in.text = _user
	var kept = _read(_ideas_file)
	if kept is Array:
		ideas = kept.filter(func(i) -> bool: return i is Dictionary and i.has("id") and i.has("text"))
	if token != "" and _chat.base != "":
		_warm()
		_start()
	else:
		token = ""
		_set_state("out", "Chat is off. Sign in to turn it on.")

static func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

static func _write(path: String, value: Variant) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(value))

# Typing or reading the chat: the game must not drive meanwhile.
func busy() -> bool:
	return open or panel != ""

func close() -> void:
	if panel != "":
		panel = ""
		for sheet in _sheets.get_children():
			sheet.visible = false
		_drop_focus()
		g.panel_closed()
	elif open:
		close_window()

func _drop_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()

# ---------------------------------------------------------------- the chat server
func _api(route: String, body: Dictionary, seconds: float, done: Callable) -> void:
	var head := PackedStringArray()
	if token != "":
		head.append("Authorization: Bearer " + token)
	var gen := _gen
	_chat.send(route, body, seconds, func(code: int, data: Variant) -> void:
		if gen == _gen and done.is_valid():
			done.call(code, data if data is Dictionary else {}), head)

static func _problem(code: int, data: Dictionary) -> String:
	if data.has("error"):
		return str(data.error)
	return "Cannot reach the chat server." if code == 0 else "The chat server had a problem (%d)." % code

# The free server sleeps: a first knock wakes it.
func _warm() -> void:
	if _warmed or _chat.base == "":
		return
	_warmed = true
	_chat.send("/healthz", null, 80, Callable())

func _set_state(s: String, text: String, is_bad := false) -> void:
	state = s
	_status.text = text
	_status.add_theme_color_override("font_color", Color("#ffb4b4") if is_bad else Color("#bfe9ff"))
	_paint()

func _paint() -> void:
	_sign_in.disabled = state == "signing"
	_sign_out.visible = token != ""
	_bubble.visible = state == "ready"
	_bubble.text = "💬" if open or unread <= 0 else "💬 %s" % ("9+" if unread > 9 else str(unread))
	_meta.text = " %d member%s" % [_members, "" if _members == 1 else "s"] if state == "ready" else ""

func _reset() -> void:
	_gen += 1
	_chat.clear()
	_poll_in = -1.0
	_cursor = null
	_group = -1
	_members = 0
	_last_id = 0
	_read_sent = 0
	_sending = false
	unread = 0
	_seen.clear()
	messages.clear()
	_draw_log()
	for c in _feed.get_children():
		c.queue_free()

func _start() -> void:
	_reset()
	_set_state("signing", "Connecting to the chat…")
	_sync()

func _sign_out_here(text: String, is_bad: bool) -> void:
	_reset()
	token = ""
	me = {}
	_write(_chat_file, {"user": _user})
	close_window()
	_set_state("out", text, is_bad)

func sign_in(user: String, password: String, keep: bool) -> void:
	var u := user.strip_edges().to_lower()
	if u == "" or password == "":
		_set_state(state, "Type your username and password first.", true)
		return
	if _chat.base == "":
		_set_state("out", "Cannot reach the chat server.", true)
		return
	_reset()
	token = ""
	_warm()
	_set_state("signing", "Signing in… the free server can take up to a minute to wake up.")
	_api("/api/login", {"username": u, "password": password, "remember": keep}, 80, func(code: int, data: Dictionary) -> void:
		if code != 200 or not data.has("token"):
			if code != 0:
				_pass_in.text = ""
			_set_state("out", _problem(code, data), true)
			return
		_pass_in.text = ""
		token = str(data.token)
		me = data.get("me", {}) if data.get("me") is Dictionary else {}
		_user = u
		_write(_chat_file, {"user": u, "token": token} if keep else {"user": u})
		_start())

func sign_out() -> void:
	if token != "":
		var head := PackedStringArray(["Authorization: Bearer " + token])
		_reset()
		_chat.send("/api/logout", {}, 10, Callable(), head)
		token = ""
		me = {}
		_write(_chat_file, {"user": _user})
		close_window()
		_set_state("out", "Signed out. Chat is off.")
	_pass_in.text = ""

func _name() -> String:
	return str(me.get("display_name", "you"))

func _mine(m: Dictionary) -> bool:
	return me.has("id") and int(m.get("sender_id", -1)) == int(me.id)

func _sync() -> void:
	_poll_in = -1.0
	var body := {} if _cursor == null else {"after": _cursor}
	_api("/api/sync", body, 75.0 if state != "ready" else 25.0, func(code: int, data: Dictionary) -> void:
		if code == 401:
			_sign_out_here("Your sign-in ran out. Please sign in again.", true)
			return
		if code != 200:
			_backoff = minf(30.0, (_backoff if _backoff > 0 else 3.0) * 2)
			_poll_in = _backoff
			if state == "ready":
				_set_state("ready", "⚠️ Chat is offline. Trying again…", true)
			elif state == "signing":
				_set_state("signing", _problem(code, data) + " Trying again…", true)
			return
		_backoff = 0.0
		if data.get("cursor") != null:
			_cursor = int(data.cursor) if data.cursor is float else data.cursor
		if data.get("me") is Dictionary:
			me = data.me
		var group := {}
		for c in data.get("conversations", []):
			if c is Dictionary and str(c.get("kind", "")) == "group" and str(c.get("name", "")).to_lower() == CHAT_GROUP.to_lower():
				group = c
				break
		if group.is_empty():
			if _group != -1 or state != "nogroup":
				_group = -1
				messages.clear()
				_seen.clear()
				_draw_log()
				_set_state("nogroup", "Signed in as %s, but you're not in \"%s\" yet. Ask the owner to add you in the dashboard. The game checks again every 20 seconds." % [_name(), CHAT_GROUP])
			_poll_in = 20.0
			return
		if _group != int(group.id) or (state != "ready" and state != "history"):
			_history(group)
			return
		if _status.text.begins_with("⚠️"):
			_ready_state()
		_members = int(group.get("members", _members))
		unread = 0 if open else int(group.get("unread", 0))
		for m in data.get("messages", []):
			if m is Dictionary and int(m.get("conv", -1)) == _group:
				_incoming(m, true)
		_mark_read()
		_paint()
		_poll_in = 3.0 if open else 6.0)

func _history(group: Dictionary) -> void:
	_group = int(group.id)
	_members = int(group.get("members", 0))
	_seen.clear()
	messages.clear()
	_last_id = 0
	_api("/api/history", {"conv": _group}, 25, func(code: int, data: Dictionary) -> void:
		if code != 200:
			_group = -1
			_poll_in = 6.0
			return
		for m in data.get("messages", []):
			if m is Dictionary:
				_incoming(m, false)
		_draw_log()
		_ready_state()
		_poll_in = 3.0)

func _ready_state() -> void:
	_set_state("ready", "✅ Signed in as %s. You're in \"%s\". Press T in the game to chat." % [_name(), CHAT_GROUP])

static func body_text(body: String) -> String:
	if body.begins_with("https://media") and body.get_slice("/", 2).ends_with(".giphy.com"):
		return "[GIF]"
	return body

func _incoming(m: Dictionary, live: bool) -> void:
	var id := int(m.get("id", 0))
	if _seen.has(id):
		return
	_seen[id] = true
	messages.append(m)
	while messages.size() > 200:
		messages.pop_front()
	_last_id = maxi(_last_id, id)
	_draw_log()
	if live and not _mine(m) and not open:
		_show_in_feed(m)
		g.sfx("chat")

func _mark_read() -> void:
	if not open or _group < 0 or _last_id <= _read_sent:
		return
	_read_sent = _last_id
	_api("/api/read", {"conv": _group, "last_id": _last_id}, 15, Callable())

static func _clock(at: float) -> String:
	var t := Time.get_time_dict_from_unix_time(int(at) + int(Time.get_time_zone_from_system().bias) * 60)
	return "%02d:%02d" % [t.hour, t.minute]

# Other people's words are added as plain text, never as formatting.
func _draw_log() -> void:
	if _log == null:
		return
	_log.clear()
	for m in messages:
		_log.push_color(Color("#7f98a8"))
		_log.add_text(_clock(float(m.get("at", 0))) + " ")
		_log.pop()
		_log.push_font(Hud.font(800))
		_log.push_color(Color("#ffd16d") if _mine(m) else Color("#7ff0e0"))
		_log.add_text(str(m.get("sender_name", "")))
		_log.pop()
		_log.pop()
		_log.add_text(": " + body_text(str(m.get("body", ""))) + "\n")

func _show_in_feed(m: Dictionary) -> void:
	var text := Hud.label("💬 %s: %s" % [str(m.get("sender_name", "")), body_text(str(m.get("body", ""))).left(90)], 13, Color("#ecf5fa"), 500)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 320
	var card := Hud.panel(Hud.box(Color("#0b1b29dd"), 10, Color("#5f8aa1"), 10, 6), text)
	_feed.add_child(card)
	while _feed.get_child_count() > 3:
		var first := _feed.get_child(0)
		_feed.remove_child(first)
		first.queue_free()
	get_tree().create_timer(9.0).timeout.connect(card.queue_free)  # dropped by itself if the card is already gone

func open_window() -> void:
	if state != "ready":
		return
	open = true
	unread = 0
	_window.visible = true
	for c in _feed.get_children():
		c.queue_free()
	g.keys.clear()
	_err.text = ""
	_say_in.grab_focus.call_deferred()
	_mark_read()
	_paint()
	_poll_in = minf(_poll_in, 3.0) if _poll_in > 0 else _poll_in

func close_window() -> void:
	if not open:
		return
	open = false
	_window.visible = false
	_drop_focus()
	g.keys.clear()
	_paint()

func send_message() -> void:
	var text := _say_in.text.strip_edges()
	if text == "" or _sending or state != "ready":
		return
	_sending = true
	_err.text = ""
	_api("/api/send", {"conv": _group, "body": text}, 20, func(code: int, data: Dictionary) -> void:
		_sending = false
		if code == 401:
			_sign_out_here("Your sign-in ran out. Please sign in again.", true)
		elif code != 200:
			_err.text = _problem(code, data)
		else:
			_say_in.text = ""
			if data.get("message") is Dictionary:
				if me.is_empty():
					me = {"id": data.message.get("sender_id", -1)}
				_incoming(data.message, false))

# ---------------------------------------------------------------- ideas
# Returns "ok", "busy", "bad" or "offline" to done.
func _post(item: Dictionary, done: Callable) -> void:
	if _ideas.base == "":
		done.call("offline")
		return
	var body := {"id": item.id, "name": item.name, "text": item.text, "version": (g.version + " exe").left(12)}
	_ideas.send("/api/suggest", body, 75, func(code: int, _data: Variant) -> void:
		if code == 200:
			item.sent = true
			_save_ideas()
			done.call("ok")
		else:
			done.call("offline" if code == 0 else ("busy" if code == 429 else "bad")))

func _save_ideas() -> void:
	_write(_ideas_file, ideas.slice(-20))

func send_idea() -> void:
	var clean := RegEx.create_from_string("\\s+").sub(_idea_text.text, " ", true).strip_edges()
	if clean.length() < 3:
		_idea_say("Write a few words about your idea first.", true)
		return
	var who := _idea_name.text.strip_edges().left(20)
	var item := {"id": "i%x%07x" % [int(Time.get_unix_time_from_system() * 1000), randi() % 0xfffffff], "name": who if who != "" else "Player",
		"text": clean.left(2000), "time": Time.get_unix_time_from_system(), "sent": false}
	ideas.append(item)
	_save_ideas()
	_idea_send.disabled = true
	_idea_say("Sending… the free server can take up to a minute to wake up.", false)
	_post(item, func(result: String) -> void:
		_idea_send.disabled = false
		if result == "ok":
			_idea_say("✔ Sent! Thank you. Art will read it.", false)
			_idea_text.text = ""
			_count_idea()
			g.toast("💡 Idea sent")
		else:
			_idea_say("Too many ideas at once. Saved, it will be sent later." if result == "busy" else "Could not reach the server. Your idea is saved and will be sent next time you play online.", true))

# Send what did not get through earlier, and the last few days again in case the free server lost it.
func _resend(left: Array) -> void:
	if left.is_empty():
		return
	var item: Dictionary = left.pop_front()
	_post(item, func(result: String) -> void:
		if result != "offline":
			_resend(left))

func _idea_say(text: String, is_bad: bool) -> void:
	_idea_msg.text = text
	_idea_msg.add_theme_color_override("font_color", Color("#ffb08a") if is_bad else Color("#8ff0c0"))

func _count_idea() -> void:
	if _idea_text.text.length() > 2000:
		var line := _idea_text.get_caret_line()
		var column := _idea_text.get_caret_column()
		_idea_text.text = _idea_text.text.left(2000)
		_idea_text.set_caret_line(line)
		_idea_text.set_caret_column(column)
	_idea_count.text = "%d / 2000" % _idea_text.text.length()

# ---------------------------------------------------------------- every frame
func _process(dt: float) -> void:
	if g == null or _screen == null:
		return
	_screen.visible = g.started and not g.paused
	if _poll_in > 0:
		_poll_in -= dt
		if _poll_in <= 0:
			_sync()
	if _resend_in > 0 and not g.testing():
		_resend_in -= dt
		if _resend_in <= 0:
			var week := Time.get_unix_time_from_system() - 7 * 86400
			_resend(ideas.filter(func(i: Dictionary) -> bool: return not i.get("sent", false) or float(i.get("time", 0)) > week).slice(0, 4))

# ---------------------------------------------------------------- the panels
func _text(text: String, size: int, color: String, weight := 500) -> Label:
	var l := Hud.label(text, size, Color(color), weight)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	return l

func _button(text: String, fill: String, edge: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", Hud.font(800))
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("normal", Hud.box(Color(fill), 7, Color(edge), 14, 8))
	b.add_theme_stylebox_override("hover", Hud.box(Color(fill).lightened(0.12), 7, Color(edge), 14, 8))
	b.add_theme_stylebox_override("pressed", Hud.box(Color(fill), 7, Color(edge), 14, 8))
	b.add_theme_stylebox_override("disabled", Hud.box(Color(fill, 0.5), 7, Color(edge, 0.5), 14, 8))
	b.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 7, Color.WHITE, 14, 8))
	b.pressed.connect(action)
	return b

func _escape(c: Control) -> void:
	c.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			c.accept_event()
			close())

func _line(value: String, max_len: int, secret := false) -> LineEdit:
	var box := LineEdit.new()
	box.text = value
	box.max_length = max_len
	box.secret = secret
	box.custom_minimum_size.x = WIDTH
	box.add_theme_font_override("font", Hud.font(500))
	box.add_theme_font_size_override("font_size", 15)
	box.add_theme_stylebox_override("normal", Hud.box(Color("#0b1b29"), 8, Color("#6e91a3"), 10, 8))
	box.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 8, Color.WHITE, 10, 8))
	_escape(box)
	return box

func _sheet(parts: Array) -> Control:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_child(shade)
	var sheet := Hud.panel(Hud.box(Color("#122331fa"), 16, Color("#7995a5"), 16, 16), Hud.column(parts, 8))
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.add_child(Hud.place(sheet, 0.5, 0.5, 0, 0))
	if _sheets == null:
		_sheets = CanvasLayer.new()
		_sheets.layer = 4
		add_child(_sheets)
	_sheets.add_child(holder)
	return holder

func _build_chat_sheet() -> void:
	_user_in = _line("", 64)
	_pass_in = _line("", 128, true)
	_keep = CheckBox.new()
	_keep.text = "Keep me signed in on this computer"
	_keep.add_theme_font_override("font", Hud.font(500))
	_keep.add_theme_font_size_override("font_size", 13)
	var submit := func() -> void: sign_in(_user_in.text, _pass_in.text, _keep.button_pressed)
	_user_in.text_submitted.connect(func(_t: String) -> void: _pass_in.grab_focus())
	_pass_in.text_submitted.connect(func(_t: String) -> void: submit.call())
	_sign_in = _button("Sign in", "#1d7f78", "#6fe6dc", submit)
	_sign_out = _button("Sign out", "#294e63", "#789bac", sign_out)
	_chat_close = _button("Close", "#294e63", "#789bac", close)
	_status = _text("", 13, "#bfe9ff", 600)
	_chat_sheet = _sheet([
		Hud.label("💬 CARs gamer chat", 17, Color("#ecf5fa"), 800),
		_text("Chat stays off until you sign in with the username and password the owner made for you.", 13, "#ecf5fa"),
		Hud.label("Username", 13, Color("#ecf5fa"), 700), _user_in,
		Hud.label("Password", 13, Color("#ecf5fa"), 700), _pass_in,
		_keep, Hud.row([_sign_in, _sign_out, _chat_close]), _status,
		_text("Your password goes only to the chat server, once, and is never saved. The game keeps just a sign-in token, and only if you tick the box. Everything you write in the group is stored as plain text on the server. Press T in the game to open the chat.", 11, "#a9bdc9")])

func _build_idea_sheet() -> void:
	_idea_name = _line("", 20)
	_idea_name.placeholder_text = "Player"
	_idea_text = TextEdit.new()
	_idea_text.custom_minimum_size = Vector2(WIDTH, 120)
	_idea_text.placeholder_text = "I want a ..."
	_idea_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_idea_text.add_theme_font_override("font", Hud.font(500))
	_idea_text.add_theme_font_size_override("font_size", 14)
	_idea_text.add_theme_stylebox_override("normal", Hud.box(Color("#0b1b29"), 8, Color("#4a6b7e"), 8, 8))
	_idea_text.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 8, Color.WHITE, 8, 8))
	_idea_text.text_changed.connect(_count_idea)
	_escape(_idea_text)
	_idea_count = Hud.label("0 / 2000", 11, Color("#8fa9b8"), 500)
	_idea_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_idea_send = _button("Send idea", "#1d7f78", "#6fe6dc", send_idea)
	var shut := _button("Close", "#294e63", "#789bac", close)
	_idea_send.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shut.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_idea_msg = _text("", 13, "#8ff0c0", 600)
	_idea_sheet = _sheet([
		Hud.label("💡 Ideas for the game", 17, Color("#ecf5fa"), 800),
		_text("Write what you want added: cars, places, vehicles, anything. Art reads every idea and adds the good ones.", 13, "#a9bdc9"),
		Hud.label("Your name", 13, Color("#ecf5fa"), 700), _idea_name,
		Hud.label("Your idea", 13, Color("#ecf5fa"), 700), _idea_text, _idea_count,
		Hud.row([_idea_send, shut]), _idea_msg])

func show_chat() -> void:
	g.keys.clear()
	panel = "chat"
	for sheet in _sheets.get_children():
		sheet.visible = sheet == _chat_sheet
	_warm()
	var first: Control = _chat_close if token != "" else (_pass_in if _user_in.text != "" else _user_in)
	first.grab_focus.call_deferred()

func show_ideas() -> void:
	g.keys.clear()
	panel = "ideas"
	for sheet in _sheets.get_children():
		sheet.visible = sheet == _idea_sheet
	if _idea_name.text == "":
		_idea_name.text = str(g.settings.get("online", {}).get("name", ""))
	_idea_msg.text = ""
	_idea_text.grab_focus.call_deferred()

func _build_window() -> void:
	_screen = CanvasLayer.new()
	_screen.layer = 3
	_screen.visible = false
	add_child(_screen)
	_feed = VBoxContainer.new()
	_feed.add_theme_constant_override("separation", 6)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(Hud.place(_feed, 0, 1, 20, -150))
	_meta = Hud.label("", 11, Color("#9fb8c6"), 500)
	var x := _button("✕", "#294e63", "#789bac", close_window)
	var title := Hud.row([Hud.label("💬 " + CHAT_GROUP, 13, Color("#ecf5fa"), 800), _meta], 2)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log = RichTextLabel.new()
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.focus_mode = Control.FOCUS_NONE
	_log.custom_minimum_size = Vector2(318, 196)
	_log.add_theme_font_override("normal_font", Hud.font(500))
	_log.add_theme_font_size_override("normal_font_size", 13)
	_log.add_theme_color_override("default_color", Color("#ecf5fa"))
	_err = Hud.label("", 12, Color("#ffb4b4"), 500)
	_err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say_in = _line("", 400)
	_say_in.custom_minimum_size.x = 240
	_say_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_say_in.placeholder_text = "Message the group…"
	_say_in.keep_editing_on_text_submit = true
	_say_in.text_submitted.connect(func(_t: String) -> void: send_message())
	var go := _button("Send", "#1d7f78", "#6fe6dc", send_message)
	_window = Hud.panel(Hud.box(Color("#0b1b29ec"), 14, Color("#5f8aa1"), 10, 8), Hud.column([Hud.row([title, x]), _log, _err, Hud.row([_say_in, go], 6)], 6))
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	_window.visible = false
	_screen.add_child(Hud.place(_window, 1, 1, -16, -150))
	_bubble = Button.new()
	_bubble.visible = false
	_bubble.focus_mode = Control.FOCUS_NONE
	_bubble.custom_minimum_size = Vector2(40, 34)
	_bubble.add_theme_stylebox_override("normal", Hud.box(Color(0.031, 0.153, 0.239, 0.66), 9, Color(0.71, 0.94, 1.0, 0.33), 4, 0))
	_bubble.pressed.connect(func() -> void:
		if open:
			close_window()
		else:
			open_window())
	g.hud._signal_buttons[0].get_parent().add_child(_bubble)
