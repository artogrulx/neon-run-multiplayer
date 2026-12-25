extends Node3D
# Online play, on the same server and rooms as the web game. Off means no network traffic at all.
# Others appear as what they are in (car, plane, helicopter, boat, on foot) with a name card above.

const L = preload("res://game/lib.gd")
const Cars = preload("res://game/cars.gd")
const Hud = preload("res://game/hud.gd")
const Net = preload("res://game/net.gd")

const SERVER := "https://neon-run-multiplayer.onrender.com"

var g
var on := false
var open := false  # the settings panel
var name_ := ""
var room := "lobby"
var server := SERVER
var id := 0
var token := ""
var count := 1
var joined_room := ""
var status := "Online play is off."
var bad := false
var remote := {}  # id -> {name, color, cur, tg, points, mesh, key}

var _net: Net
var _gen := 0
var _busy := false
var _next := 0
var _fails := 0
var _retry := 0.0
var _paint := 0.0

var _layer: CanvasLayer
var _sheet: PanelContainer
var _check: CheckButton
var _name_in: LineEdit
var _room_in: LineEdit
var _server_in: LineEdit
var _status: Label
var _players: Label
var _close: Button

func setup() -> void:
	var saved: Dictionary = g.settings.get("online", {})
	name_ = str(saved.get("name", ""))
	room = str(saved.get("room", "lobby"))
	server = str(saved.get("server", SERVER))
	if name_ == "":
		name_ = "Player%d" % (100 + randi() % 900)
	if g.testing():
		server = g.arg("server")  # tests only ever talk to a server on this computer
		name_ = "TestDriver"
		room = "test"
	_net = Net.new()
	add_child(_net)
	_make_panel()

# ---------------------------------------------------------------- talking to the server
func _say(text: String, is_bad := false) -> void:
	status = text
	bad = is_bad
	_status.text = text
	_status.add_theme_color_override("font_color", Color("#ffb4b4") if is_bad else Color("#bfe9ff"))

func set_on(value: bool) -> void:
	on = value
	_check.set_pressed_no_signal(value)
	connect_now()

func leave() -> void:
	if token != "":
		_net.send("/api/leave", {"id": id, "token": token}, 4, Callable())
	_gen += 1
	id = 0
	token = ""
	_busy = false

# Used when the game is closing: say goodbye before the program ends.
func leave_now() -> void:
	if token == "":
		return
	_net.clear()
	leave()
	var until := Time.get_ticks_msec() + 1200
	while Time.get_ticks_msec() < until and (_net._job != null or not _net._queue.is_empty()):
		_net.step()
		OS.delay_msec(10)

func _clear() -> void:
	for p in remote.values():
		_drop(p)
	remote.clear()
	count = 1

func connect_now() -> void:
	leave()
	var gen := _gen
	_clear()
	_retry = 0.0
	if not on:
		_say("Online play is off.")
		return
	if not Net.address_ok(server):
		_say("Type the server address above. It must start with https://", true)
		return
	_say("Joining… a free server can take up to a minute to wake up.")
	_net.set_base(server)
	_net.send("/api/join", {"name": name_, "room": room, "color": g.car_stats.color}, 70, func(code: int, data: Variant) -> void:
		if gen != _gen:
			return
		if code == 200 and data is Dictionary and data.has("token"):
			id = int(data.id)
			token = str(data.token)
			joined_room = str(data.room)
			_fails = 0
			_next = 0
			_say("Online in room \"%s\"." % joined_room)
		else:
			_say(_error(code, data), true)
			if code == 0 or code >= 500:
				_retry = 8.0)

static func _error(code: int, data: Variant) -> String:
	if data is Dictionary and data.has("error"):
		return str(data.error)
	return "Cannot reach the server." if code == 0 else "Server error (%d)" % code

func _mode() -> String:
	if g.on_foot():
		return "foot"
	if g.air.on:
		return g.air.type
	if g.gliding():
		return "dive"
	return "boat" if g.air.boating else "car"

func _send_state() -> void:
	var foot: bool = g.on_foot()
	var p: Vector3 = g.foot_pos if foot else g.car_pos
	var body := {"id": id, "token": token, "x": snappedf(p.x, 0.01), "y": snappedf(g.foot_jump if foot else g.car_y, 0.01), "z": snappedf(p.z, 0.01),
		"h": snappedf(g.foot_heading if foot else g.heading, 0.001), "speed": snappedf(g.speed, 0.1), "foot": foot, "points": g.points,
		"air": not foot and not g.on_ground, "m": _mode(), "v": g.car_stats.id}
	var gen := _gen
	_busy = true
	_next = Time.get_ticks_msec() + 100
	_net.send("/api/state", body, 6, func(code: int, data: Variant) -> void:
		if gen != _gen:
			return
		_busy = false
		if code == 200 and data is Dictionary:
			_fails = 0
			if bad:
				_say("Online in room \"%s\"." % joined_room)
			_apply(data)
		elif code == 401:
			token = ""
			connect_now()
		else:
			_fails += 1
			_say(_error(code, data) + " Retrying…", true)
			_next = Time.get_ticks_msec() + mini(5000, 500 * _fails))

# ---------------------------------------------------------------- the others
static func _key(q: Dictionary) -> String:
	var m := str(q.get("m", ""))
	if m == "":
		m = "foot" if q.get("foot", false) else "car"
	return m + ":" + str(q.get("v", ""))

static func what(q: Dictionary) -> String:
	var m := _key(q).get_slice(":", 0)
	var car: String = Cars.find(str(q.get("v", ""))).name
	match m:
		"foot":
			return "🚶 On foot"
		"plane":
			return "✈ Plane"
		"heli":
			return "🚁 Helicopter"
		"boat":
			return "🚤 Boat (%s)" % car
		"flycar":
			return "🛸 Flying " + car
		"dive":
			return "🪂 Sky diving"
	return "🚗 " + car

func _apply(res: Dictionary) -> void:
	var seen := {}
	count = int(res.get("count", count))
	for q in res.get("players", []):
		var pid := int(q.id)
		seen[pid] = true
		var color := str(q.color) if Color.html_is_valid(str(q.color)) else "#ff64aa"
		if not remote.has(pid):
			remote[pid] = {"name": str(q.name), "color": color, "cur": {"x": float(q.x), "y": float(q.y), "z": float(q.z), "h": float(q.h)}, "tg": q, "mesh": null, "key": ""}
		var p: Dictionary = remote[pid]
		p.tg = q
		p.points = int(q.points)
		if p.mesh != null and p.key != _key(q) + what(q):
			_drop(p)
		if p.name != str(q.name) or p.color != color:
			p.name = str(q.name)
			p.color = color
			_drop(p)
	for pid in remote.keys():
		if not seen.has(pid):
			_drop(remote[pid])
			remote.erase(pid)

# The name card above somebody.
func _card(who: String, color: Color, doing: String) -> Node3D:
	var holder := Node3D.new()
	var picture := SubViewport.new()
	picture.size = Vector2i(256, 96)
	picture.transparent_bg = true
	picture.disable_3d = true
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	var plate := Panel.new()
	var style := Hud.box(Color(8 / 255.0, 18 / 255.0, 32 / 255.0, 0.85), 16, color)
	style.set_border_width_all(3)
	plate.add_theme_stylebox_override("panel", style)
	plate.position = Vector2(4, 4)
	plate.size = Vector2(248, 88)
	picture.add_child(plate)
	for line in [[who.left(16), 30, Color.WHITE, 10.0], [doing, 21, Color("#8ff7e8"), 52.0]]:
		var t := Hud.label(line[0], line[1], line[2], 800)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.clip_text = true
		t.position = Vector2(8, line[3])
		t.size = Vector2(240, 36)
		picture.add_child(t)
	holder.add_child(picture)
	var face := L.basic(Color.WHITE, 0.99, false, false, true, false)
	face.albedo_texture = picture.get_texture()
	face.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := L.node(L.quad(11, 4.125), face)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(quad)
	return holder

func _make_mesh(p: Dictionary) -> Node3D:
	var q: Dictionary = p.tg
	var mode := _key(q).get_slice(":", 0)
	var holder := Node3D.new()
	var model: Node3D
	if mode == "foot":
		model = Node3D.new()
		model.add_child(L.node(L.capsule(0.55, 1.5), L.mat(p.color), Vector3(0, 1.3, 0)))
		model.add_child(L.node(L.sphere(0.5, 12, 8), L.mat("#e3ad8c"), Vector3(0, 2.9, 0)))
	elif mode == "plane" or mode == "heli":
		model = g.air.make_plane(p.color) if mode == "plane" else g.air.make_heli(p.color)
		if model.has_meta("jets"):
			for jet in model.get_meta("jets"):
				jet.visible = false
	else:
		var car: Dictionary = Cars.find(str(q.get("v", "")))
		model = Cars.make_car(p.color, false, 1)
		Cars.dress(model, car)
		if mode == "flycar" or mode == "boat":
			for w in model.get_meta("wheels"):
				w.steer.visible = false
		if mode == "boat":
			model.add_child(L.box(3.9, 0.8, 8, L.mat("#f4f6f8", 0.1, 0.45), 0, 0.34, 0.4))
	var card := _card(p.name, Color(p.color), what(q))
	card.position.y = 9.0 if mode == "plane" or mode == "heli" else 7.0
	holder.add_child(model)
	holder.add_child(card)
	holder.set_meta("model", model)
	p.key = _key(q) + what(q)
	add_child(holder)
	return holder

func _drop(p: Dictionary) -> void:
	if p.mesh != null:
		p.mesh.queue_free()
		p.mesh = null

func _move_others(dt: float) -> void:
	var k := 1.0 - exp(-dt * 9)
	var here: Vector3 = g.player_pos()
	for p in remote.values():
		var t: Dictionary = p.tg
		var c: Dictionary = p.cur
		c.x += (float(t.x) - c.x) * k
		c.y += (float(t.y) - c.y) * k
		c.z += (float(t.z) - c.z) * k
		c.h += atan2(sin(float(t.h) - c.h), cos(float(t.h) - c.h)) * k
		if Vector2(c.x - here.x, c.z - here.z).length() > 900:
			if p.mesh != null:
				p.mesh.visible = false
			continue
		if p.mesh == null:
			p.mesh = _make_mesh(p)
		var m: Node3D = p.mesh
		m.visible = true
		m.position = Vector3(c.x, c.y + 0.02, c.z)
		var model: Node3D = m.get_meta("model")
		model.rotation.y = c.h
		if model.has_meta("rotor"):
			model.get_meta("rotor").rotation.y += dt * 26
			model.get_meta("tail").rotation.x += dt * 30
		if model.has_meta("prop"):
			model.get_meta("prop").rotation.z += dt * 40

# The list at the side: the six with most points.
func _rows() -> Array:
	var rows := [{"name": name_, "color": g.car_stats.color, "points": g.points, "me": true}]
	for p in remote.values():
		rows.append({"name": p.name, "color": p.color, "points": p.get("points", 0), "what": what(p.tg)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.points > b.points)
	return rows.slice(0, 6)

func _process(dt: float) -> void:
	if g == null or _net == null or g.car_stats.is_empty():
		return
	if _retry > 0:
		_retry -= dt
		if _retry <= 0 and on and token == "":
			connect_now()
	if on and token != "" and not _busy and Time.get_ticks_msec() >= _next:
		_send_state()
	if not remote.is_empty():
		_move_others(minf(dt, 0.05))
	_paint -= dt
	if _paint <= 0:
		_paint = 0.5
		var live := on and token != ""
		g.hud.online("" if not on else (str(count) if live else "…"), joined_room, count, _rows() if live else [])
		if open:
			var names := []
			for p in remote.values():
				names.append("%s (%s)" % [p.name, what(p.tg)])
			_players.text = ", ".join(names)

# ---------------------------------------------------------------- the settings panel
func _field(title: String, note: String, value: String, max_len: int) -> Array:
	var head := Hud.label(title, 13, Color("#ecf5fa"), 700)
	var small := Hud.label(note, 11, Color("#a9bdc9"), 500)
	var box := LineEdit.new()
	box.text = value
	box.max_length = max_len
	box.custom_minimum_size.x = 368
	box.add_theme_font_override("font", Hud.font(500))
	box.add_theme_font_size_override("font_size", 15)
	box.add_theme_stylebox_override("normal", Hud.box(Color("#0b1b29"), 8, Color("#6e91a3"), 10, 8))
	box.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 8, Color.WHITE, 10, 8))
	box.text_submitted.connect(func(_t: String) -> void: box.release_focus())
	box.focus_exited.connect(_fields)
	var parts: Array = [head, box] if note == "" else [head, small, box]
	return [box, Hud.column(parts, 3)]

func _fields() -> void:
	var new_name := _name_in.text.strip_edges()
	if new_name == "":
		new_name = name_
	var new_room := _room_in.text.strip_edges().to_lower()
	if new_room == "":
		new_room = "lobby"
	var new_server := _server_in.text.strip_edges()
	var changed := new_name != name_ or new_room != room or new_server != server
	name_ = new_name
	room = new_room
	server = new_server
	_name_in.text = name_
	_room_in.text = room
	if changed:
		g.settings.online = {"name": name_, "room": room, "server": server}
		g.save()
		if on:
			connect_now()

func _make_panel() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 4
	_layer.visible = false
	add_child(_layer)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(shade)
	var head := Hud.label("🌐 Online play", 17, Color("#ecf5fa"), 800)
	var about := Hud.label("See other players in your room. It starts switched off each time, and while it is off the game sends nothing.", 13, Color("#ecf5fa"), 500)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size.x = 368
	_check = CheckButton.new()
	_check.text = "Play online"
	_check.add_theme_font_override("font", Hud.font(800))
	_check.add_theme_font_size_override("font_size", 16)
	_check.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 8, Color.WHITE, 6, 4))
	_check.toggled.connect(func(v: bool) -> void:
		_fields()
		set_on(v))
	var a := _field("Your name", "", name_, 20)
	var b := _field("Room code", "Friends who use the same code meet in the same room.", room, 20)
	var c := _field("Server address", "The multiplayer server you deployed. It starts with https://", server, 200)
	_name_in = a[0]
	_room_in = b[0]
	_server_in = c[0]
	_close = Button.new()
	_close.text = "Close"
	_close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close.add_theme_font_override("font", Hud.font(700))
	_close.add_theme_stylebox_override("normal", Hud.box(Color("#294e63"), 7, Color("#789bac"), 14, 8))
	_close.add_theme_stylebox_override("hover", Hud.box(Color("#36647e"), 7, Color("#789bac"), 14, 8))
	_close.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 7, Color.WHITE, 14, 8))
	_close.pressed.connect(hide_panel)
	_status = Hud.label(status, 13, Color("#bfe9ff"), 600)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 368
	_players = Hud.label("", 12, Color("#d6f2ff"), 500)
	_players.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_players.custom_minimum_size.x = 368
	var note := Hud.label("Everyone in the room sees your name, where your car is and your score. Nothing else is sent. Orbs, rings and smashables stay your own.", 11, Color("#a9bdc9"), 500)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 368
	_sheet = Hud.panel(Hud.box(Color("#122331fa"), 16, Color("#7995a5"), 16, 16), Hud.column([head, about, _check, a[1], b[1], c[1], _close, _status, _players, note], 8))
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_layer.add_child(Hud.place(_sheet, 0.5, 0.5, 0, 0))

func show_panel() -> void:
	open = true
	_layer.visible = true
	_paint = 0.0
	_check.grab_focus.call_deferred()

func hide_panel() -> void:
	_fields()
	open = false
	_layer.visible = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	g.panel_closed()
