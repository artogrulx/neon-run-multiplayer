extends Node3D
# The PIN-locked Danger Zone (cartoon fights with guns) and the Violence button for the open city.
# Same numbers as the web game. Stylised: people fall over, there is no blood.

const L = preload("res://game/lib.gd")
const Hud = preload("res://game/hud.gd")
const People = preload("res://game/people.gd")
const Interiors = preload("res://game/interiors.gd")

const PIN_CODE := "74636"
const WEAPONS := [
	{"n": "Pistol", "kind": "pistol", "cd": 0.26, "dmg": 26.0, "pel": 1, "spread": 0.015, "range": 60.0, "col": "#ffe27a", "mag": 12, "res": 84, "rel": 1.5},
	{"n": "SMG", "kind": "smg", "cd": 0.085, "dmg": 11.0, "pel": 1, "spread": 0.06, "range": 48.0, "col": "#ffb347", "mag": 30, "res": 180, "rel": 1.9, "auto": true},
	{"n": "Shotgun", "kind": "shotgun", "cd": 0.85, "dmg": 17.0, "pel": 6, "spread": 0.18, "range": 26.0, "col": "#ff7a4a", "mag": 6, "res": 36, "rel": 2.4},
	{"n": "Rifle", "kind": "rifle", "cd": 0.11, "dmg": 20.0, "pel": 1, "spread": 0.022, "range": 90.0, "col": "#fff1a8", "mag": 30, "res": 150, "rel": 2.1, "auto": true},
	{"n": "Grenade", "kind": "grenade", "cd": 1.0, "dmg": 0.0, "pel": 0, "spread": 0.0, "range": 0.0, "col": "#ff9a3c", "mag": 1, "res": 5, "rel": 1.2, "thrown": true},
	{"n": "Fists", "kind": "fists", "cd": 0.4, "dmg": 16.0, "pel": 0, "spread": 0.0, "range": 3.4, "col": "#ffffff", "mag": 0, "res": 0, "rel": 0.0, "melee": true, "auto": true},
]
const POSE := {
	"pistol": {"rs": 1.5, "re": 0.06, "ls": 1.42, "lz": 0.52, "le": 0.5}, "smg": {"rs": 1.42, "re": 0.28, "ls": 1.52, "lz": 0.16, "le": 0.12},
	"shotgun": {"rs": 1.4, "re": 0.3, "ls": 1.56, "lz": 0.14, "le": 0.05}, "rifle": {"rs": 1.42, "re": 0.3, "ls": 1.56, "lz": 0.17, "le": 0.05},
	"grenade": {"rs": 0.45, "re": 0.95, "ls": 0.15, "lz": -0.1, "le": 0.3}, "fists": {"rs": 0.9, "re": 1.75, "ls": 0.9, "lz": 0.35, "le": 1.75},
}

var g
var on := false        # in the arena
var violence := false  # the Violence button: off until you press it, every time
var unlocked := false  # the PIN was typed since the game started
var pin_open := false

var hp := 100.0
var wave := 0
var kills := 0
var vio_kills := 0
var weapon := 0
var reload := 0.0

var _cool := 0.0
var _to_spawn := 0
var _brutes := 0
var _spawn_t := 0.0
var _break_t := 0.0
var _hurt := 0.0
var _regen_t := 0.0
var _reload_max := 1.0
var _reload_i := 0
var _kick := 0.0
var _punch := 0.0
var _punch_max := 0.22
var _punch_side := 1
var _flash_t := 0.0
var _heat := 0.0
var _invul := 0.0
var _hit := 0.0
var _click_t := 0.0
var _ammo: Array = []

var _thugs: Array = []
var _tracers: Array = []
var _tracer_next := 0
var _guns := {}
var _muzzles := {}
var _flash_quad: MeshInstance3D
var _shells: Array = []
var _shell_next := 0
var _nades: Array = []
var _blast: MeshInstance3D
var _blast_t := 9.0
var _cash: Array = []
var _cash_next := 0
var _corpses: Array = []
var _reticle: MeshInstance3D
var _white: StandardMaterial3D

var _pin := ""
var _pin_wrong := 0
var _pin_lock := 0
var _want_violence := false
var _ui: CanvasLayer
var _pin_layer: CanvasLayer
var _pin_dots: Label
var _pin_msg: Label
var _pin_first: Button
var _bar: PanelContainer
var _bar_text: Label
var _bar_hp: ProgressBar
var _red: TextureRect

# ---------------------------------------------------------------- setting up
func setup() -> void:
	_refill()
	_white = L.basic(Color.WHITE, 0.65, true)
	_build_guns()
	for i in 10:
		var t := L.node(L.box_mesh(1, 1, 1), L.basic("#ffe27a").duplicate())
		t.visible = false
		t.set_meta("life", 0.0)
		add_child(t)
		_tracers.append(t)
	_flash_quad = L.node(L.quad(1, 1), _sprite(_glow(), "#ffd27a", true, false))
	_flash_quad.visible = false
	add_child(_flash_quad)
	var brass := L.mat("#d9b24a", 0.9, 0.3)
	for i in 10:
		var m := L.node(L.box_mesh(0.06, 0.06, 0.17), brass)
		m.visible = false
		add_child(m)
		_shells.append({"m": m, "v": Vector3.ZERO, "t": 0.0, "on": false})
	for i in 3:
		var n := Node3D.new()
		n.add_child(L.node(L.sphere(0.34, 10, 8), L.mat("#3d5a34", 0.2, 0.55)))
		n.add_child(L.box(0.08, 0.3, 0.12, L.mat("#5a616a", 0.9, 0.3), 0, 0.3, 0))
		n.visible = false
		add_child(n)
		_nades.append({"n": n, "on": false, "p": Vector3.ZERO, "v": Vector3.ZERO, "t": 0.0})
	_blast = L.node(L.sphere(1, 14, 10), L.basic("#ffb347", 0.5, true).duplicate())
	_blast.visible = false
	add_child(_blast)
	_reticle = L.node(L.quad(1, 1), _sprite(_cross(), "#7dffb0", false, true))
	_reticle.visible = false
	add_child(_reticle)
	_build_hud()
	_build_pin()

func _sprite(tex: Texture2D, color: String, additive: bool, on_top: bool) -> StandardMaterial3D:
	var m := L.basic(color, 0.95, additive, true, on_top, false).duplicate()
	m.albedo_texture = tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	return m

func _glow() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.set_color(0, Color.WHITE)
	grad.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex

# The aiming marker: the camera looks at you, so the cross-hair lives out in the world.
func _cross() -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for x in 64:
		for y in 64:
			var p := Vector2(x + 0.5 - 32, y + 0.5 - 32)
			var ring := absf(p.length() - 17) < 2.5
			var tick := (absf(p.x) < 2 and absf(p.y) > 17 and absf(p.y) < 29) or (absf(p.y) < 2 and absf(p.x) > 17 and absf(p.x) < 29)
			if ring or tick:
				img.set_pixel(x, y, Color.WHITE)
	return ImageTexture.create_from_image(img)

func _cyl_z(node: Node3D, r: float, length: float, m: Material, x: float, y: float, z: float, seg := 10) -> void:
	var o := L.node(L.cyl(r, r, length, seg), m, Vector3(x, y, z))
	o.rotation.x = PI / 2
	node.add_child(o)

# Gun models in metres, grip at the origin, barrel along -Z. They sit in the walker's right hand.
func _build_guns() -> void:
	var steel := L.mat("#5a616a", 0.9, 0.3)
	var dark := L.mat("#20242a", 0.75, 0.38)
	var poly := L.mat("#16181c", 0.15, 0.62)
	var wood := L.mat("#7a4a28", 0.05, 0.55)
	var brass := L.mat("#d9b24a", 0.9, 0.3)
	var green := L.mat("#3d5a34", 0.2, 0.55)
	var lens := L.basic("#45e8ff")
	var rig: Dictionary = g.avatar.rig
	var hand: Node3D = rig.arms[1].elbow
	for wp in WEAPONS:
		var kind: String = wp.kind
		var n := Node3D.new()
		var muzzle := Vector3(0, 0.03, -0.15)
		var add := func(w: float, h: float, d: float, m: Material, x: float, y: float, z: float, rx := 0.0) -> void:
			var b := L.box(w, h, d, m, x, y, z)
			b.rotation.x = rx
			n.add_child(b)
		match kind:
			"pistol":
				add.call(0.034, 0.036, 0.19, steel, 0, 0.03, -0.045)
				add.call(0.03, 0.03, 0.17, dark, 0, -0.002, -0.04)
				add.call(0.014, 0.014, 0.012, dark, 0, 0.054, -0.12)
				add.call(0.02, 0.012, 0.01, dark, 0, 0.054, 0.03)
				add.call(0.01, 0.008, 0.075, dark, 0, -0.024, -0.075)
				add.call(0.032, 0.118, 0.052, poly, 0, -0.062, 0.032, 0.17)
				add.call(0.034, 0.012, 0.055, dark, 0, -0.12, 0.045)
				_cyl_z(n, 0.007, 0.03, dark, 0, 0.03, -0.14, 8)
			"smg":
				add.call(0.046, 0.062, 0.28, steel, 0, 0.012, -0.1)
				add.call(0.022, 0.012, 0.26, dark, 0, 0.05, -0.1)
				_cyl_z(n, 0.019, 0.17, dark, 0, 0.025, -0.31, 12)
				add.call(0.028, 0.17, 0.044, dark, 0, -0.1, -0.065)
				add.call(0.03, 0.09, 0.04, poly, 0, -0.06, 0.045)
				add.call(0.03, 0.07, 0.034, poly, 0, -0.045, -0.2)
				add.call(0.012, 0.012, 0.15, steel, 0, 0.012, 0.21)
				add.call(0.03, 0.075, 0.016, poly, 0, 0.012, 0.29)
				muzzle = Vector3(0, 0.025, -0.4)
			"shotgun":
				add.call(0.05, 0.072, 0.21, steel, 0, 0, -0.02)
				_cyl_z(n, 0.013, 0.56, steel, 0, 0.022, -0.4, 12)
				_cyl_z(n, 0.011, 0.44, dark, 0, -0.022, -0.34)
				add.call(0.052, 0.046, 0.17, wood, 0, -0.026, -0.3)
				add.call(0.032, 0.1, 0.04, wood, 0, -0.065, 0.05)
				add.call(0.046, 0.09, 0.3, wood, 0, -0.025, 0.27)
				add.call(0.012, 0.014, 0.012, brass, 0, 0.045, -0.68)
				muzzle = Vector3(0, 0.022, -0.69)
			"rifle":
				add.call(0.052, 0.074, 0.27, dark, 0, 0, -0.02)
				add.call(0.062, 0.062, 0.3, poly, 0, 0, -0.3)
				add.call(0.028, 0.02, 0.28, steel, 0, 0.052, -0.3)
				_cyl_z(n, 0.009, 0.3, steel, 0, 0.012, -0.62, 8)
				_cyl_z(n, 0.014, 0.07, dark, 0, 0.012, -0.8)
				_cyl_z(n, 0.023, 0.11, dark, 0, 0.095, -0.02, 12)
				_cyl_z(n, 0.019, 0.004, lens, 0, 0.095, -0.078, 12)
				add.call(0.034, 0.09, 0.044, poly, 0, -0.06, 0.05)
				add.call(0.042, 0.085, 0.28, poly, 0, -0.012, 0.285)
				add.call(0.03, 0.15, 0.058, dark, 0, -0.1, -0.06, 0.28)
				muzzle = Vector3(0, 0.012, -0.84)
			"grenade":
				n.add_child(L.node(L.sphere(0.045, 12, 9), green))
				n.add_child(L.node(L.cyl(0.016, 0.016, 0.03, 8), steel, Vector3(0, 0.05, 0)))
				add.call(0.012, 0.075, 0.022, steel, 0.034, 0.012, 0)
				muzzle = Vector3.ZERO
		n.rotation.x = -PI / 2
		n.position = Vector3(0, -0.3, 0)
		n.visible = false
		hand.add_child(n)
		var tip := Node3D.new()
		tip.position = muzzle
		n.add_child(tip)
		_guns[kind] = n
		_muzzles[kind] = tip

func _build_hud() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 2
	_ui.visible = false
	add_child(_ui)
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 0.08, 0.16, 0))
	grad.set_color(1, Color(1, 0.08, 0.16, 0.55))
	grad.set_offset(0, 0.4)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.85)
	_red = TextureRect.new()
	_red.texture = tex
	_red.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_red.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_red.modulate.a = 0
	_ui.add_child(_red)
	_bar_text = Hud.label("", 13, Color("#ffd9dd"), 700)
	_bar_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_hp = ProgressBar.new()
	_bar_hp.show_percentage = false
	_bar_hp.custom_minimum_size = Vector2(260, 10)
	_bar_hp.add_theme_stylebox_override("background", Hud.box(Color(0, 0, 0, 0.4), 6, Color.TRANSPARENT, 0, 0))
	_bar_hp.add_theme_stylebox_override("fill", Hud.box(Color("#ff6a52"), 6, Color.TRANSPARENT, 0, 0))
	_bar = Hud.panel(Hud.box(Color("#2a0a10e8"), 12, Color("#ff5d6a"), 14, 8), Hud.column([_bar_text, _bar_hp], 6))
	_bar.visible = false
	_ui.add_child(Hud.place(_bar, 0.5, 1, 0, -136))

func _pin_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(88, 46)
	b.add_theme_font_override("font", Hud.font(700))
	b.add_theme_font_size_override("font_size", 18)
	var focus := Hud.box(Color.TRANSPARENT, 10, Color.WHITE, 8, 8)
	focus.set_border_width_all(2)
	for s in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, Hud.box(Color("#4a1a26"), 10, Color("#ff8a95"), 8, 8))
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(action)
	return b

func _build_pin() -> void:
	_pin_layer = CanvasLayer.new()
	_pin_layer.layer = 5
	_pin_layer.visible = false
	add_child(_pin_layer)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pin_layer.add_child(shade)
	var head := Hud.label("🔒 Danger Zone", 17, Color("#ffe3e6"), 800)
	var about := Hud.label("Cartoon fighting with guns, and the Violence button that lets you shoot or run over people in the city. Not for little kids. Enter the 5 digit PIN to unlock it.", 13, Color("#ffe3e6"), 500)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size.x = 288
	_pin_dots = Hud.label("", 26, Color("#ffe3e6"), 700)
	_pin_msg = Hud.label("", 13, Color("#ffb4bb"), 600)
	_pin_msg.custom_minimum_size.y = 20
	for l in [head, about, _pin_dots, _pin_msg]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var pad := GridContainer.new()
	pad.columns = 3
	pad.add_theme_constant_override("h_separation", 8)
	pad.add_theme_constant_override("v_separation", 8)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "⌫"]:
		var b := _pin_button(k, func() -> void: _pin_key("<" if k == "⌫" else k))
		if k == "1":
			_pin_first = b
		pad.add_child(b)
	var close := _pin_button("Close", close_pin)
	var sheet := Hud.panel(Hud.box(Color("#240c14fa"), 16, Color("#ff6b78"), 16, 16), Hud.column([head, about, _pin_dots, pad, _pin_msg, close], 8))
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_pin_layer.add_child(Hud.place(sheet, 0.5, 0.5, 0, 0))

# ---------------------------------------------------------------- the PIN and the two buttons
func open_pin() -> void:
	if unlocked and not _want_violence:
		_go_arena()
		return
	_pin = ""
	_pin_msg.text = ""
	_draw_pin()
	pin_open = true
	_pin_layer.visible = true
	g.keys.clear()
	_pin_first.grab_focus.call_deferred()

func close_pin() -> void:
	pin_open = false
	_pin_layer.visible = false
	_want_violence = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	g.panel_closed()

func _draw_pin() -> void:
	_pin_dots.text = "●".repeat(_pin.length()) + "○".repeat(5 - _pin.length())

# A key typed on the keyboard while the PIN pad is open.
func typed(key: String) -> void:
	var k := key.trim_prefix("kp ")
	if k.length() == 1 and k >= "0" and k <= "9":
		_pin_key(k)
	elif k == "backspace":
		_pin_key("<")

func _pin_key(k: String) -> void:
	if Time.get_ticks_msec() < _pin_lock:
		_pin_msg.text = "Too many tries. Wait a little."
		return
	if k == "C":
		_pin = ""
	elif k == "<":
		_pin = _pin.left(-1)
	elif _pin.length() < 5:
		_pin += k
	_draw_pin()
	if _pin.length() < 5:
		return
	if _pin != PIN_CODE:
		_pin_wrong += 1
		_pin = ""
		_draw_pin()
		_pin_msg.text = "Wrong PIN"
		g.sfx("bump")
		if _pin_wrong >= 3:
			_pin_lock = Time.get_ticks_msec() + 30000
			_pin_wrong = 0
			_pin_msg.text = "Wrong PIN. Locked for 30 seconds."
		return
	unlocked = true
	var want := _want_violence
	close_pin()
	if want:
		set_violence(true)
	else:
		_go_arena()
		g.toast("💥 Violence button unlocked (pause menu and start screen)")
	g.menus.refresh()

func press_violence() -> void:
	if violence:
		set_violence(false)
	elif unlocked:
		set_violence(true)
	else:
		_want_violence = true
		open_pin()

func set_violence(v: bool) -> void:
	violence = v
	if v:
		_refill()
	g.toast("💥 Violence ON · F / R2 fire · R reload · 1-6 or G weapons · drive over people" if v else "Violence OFF")
	g.menus.refresh()

func _go_arena() -> void:
	var was: bool = g.started
	if not was:
		g.start_game(true)
	await get_tree().create_timer(0.06 if was else 0.9).timeout
	if g.paused:
		g.toggle_pause()
	enter()

# ---------------------------------------------------------------- the arena room
func enter() -> void:
	var it = g.interiors
	if it.active or not g.started or g.air.on:
		return
	if not g.on_foot():
		g.switch_mode()
	if not g.on_foot() or not g._tube.is_empty() or g.gliding() or g.air.boating:
		g.toast("Park somewhere safe and get out of the car first (E / △)")
		return
	it.rw = 64.0
	it.rd = 56.0
	_build_room(it)
	on = true
	hp = 100
	wave = 0
	kills = 0
	weapon = 0
	_cool = 0
	_to_spawn = 0
	_break_t = 3
	_hurt = 0
	_regen_t = 0
	while _thugs.size() < 8:
		_thugs.append(_make_thug())
	for e in _thugs:
		e.state = "gone"
		e.m.visible = false
	_refill()
	it.active = true
	it._cool = 0.8
	it.building = {"name": "DANGER ZONE", "type": "arena", "nx": 0.0, "nz": 1.0, "door": Vector2(g.foot_pos.x, g.foot_pos.z), "npc": {"name": ""}, "seed": 0, "chunk": false}
	it._ret = {"x": g.foot_pos.x, "z": g.foot_pos.z, "h": g.walk_yaw}
	g.foot_pos = Vector3(Interiors.IX, 0, Interiors.IZ + it.rd / 2 - 9)
	g.foot_heading = 0.0
	g.walk_yaw = 0.0
	g.cam_orbit = 0.0
	g.cam_pitch = 0.0
	g.foot_jump = 0.0
	g.foot_vy = 0.0
	g.camera.position = Vector3(Interiors.IX, 5, Interiors.IZ + it.rd / 2 + 1)
	g.avatar.position = g.foot_pos
	g.avatar.rotation.y = 0.0
	it.close_talk()
	it._flash()
	g.show_stunt("DANGER ZONE", "F / R2 shoot · R reload · E / △ or 1-4 weapon · green door = leave", 3.2)
	g.sfx("siren")

func _build_room(it) -> void:
	var room := Node3D.new()
	room.position = Vector3(Interiors.IX, 0, Interiors.IZ)
	it.add_child(room)
	it._room = room
	var w: float = it.rw
	var d: float = it.rd
	var floor_m := L.mat("#2b2f3a", 0.1, 0.85)
	var wall := L.mat("#1a1d27", 0.1, 0.9)
	var neon := L.basic("#ff3b4e")
	var crate := L.mat("#7a6446", 0.05, 0.9)
	var pillar := L.mat("#3b4252", 0.2, 0.7)
	var add := func(sx: float, sy: float, sz: float, m: Material, x: float, y: float, z: float) -> void:
		room.add_child(L.box(sx, sy, sz, m, x, y, z))
	var floor_quad := L.node(L.quad(w, d), floor_m, Vector3(0, 0.02, 0))
	floor_quad.rotation.x = -PI / 2
	room.add_child(floor_quad)
	var ring := L.node(L.ring(9, 9.6, 40), neon, Vector3(0, 0.04, -4))
	ring.rotation.x = -PI / 2
	room.add_child(ring)
	add.call(w + 2, 9, 1, wall, 0, 4.5, -d / 2 - 0.5)
	add.call(1, 9, d + 2, wall, -w / 2 - 0.5, 4.5, 0)
	add.call(1, 9, d + 2, wall, w / 2 + 0.5, 4.5, 0)
	add.call(w / 2 - 2.5, 9, 1, wall, -(2.5 + (w / 2 - 2.5) / 2), 4.5, d / 2 + 0.5)
	add.call(w / 2 - 2.5, 9, 1, wall, 2.5 + (w / 2 - 2.5) / 2, 4.5, d / 2 + 0.5)
	add.call(5, 5.5, 1, wall, 0, 6.25, d / 2 + 0.5)
	add.call(w + 2, 0.5, d + 2, L.mat("#10131a", 0, 0.9), 0, 9.25, 0)
	add.call(w, 0.3, 0.2, neon, 0, 6, -d / 2 + 0.15)
	add.call(0.2, 0.3, d, neon, -w / 2 + 0.15, 6, 0)
	add.call(0.2, 0.3, d, neon, w / 2 - 0.15, 6, 0)
	add.call(5, 0.05, 2.2, L.mat("#1f6b3a", 0, 0.8), 0, 0.05, d / 2 - 1.2)
	it._sign("EXIT", "walk through the door", 5, 1.3, 0, 4.4, d / 2 - 0.6)
	it._sign("DANGER ZONE", "cartoon fights, no mercy", 10, 2.4, 0, 6.8, -d / 2 + 0.8)
	var solids := []
	for c in [[-14, -8], [12, -12], [-6, 6], [18, 4], [-22, 10], [4, -2], [-24, -14], [24, -16]]:
		add.call(3.2, 3.2, 3.2, crate, c[0], 1.6, c[1])
		solids.append([float(c[0]), float(c[1]), 1.6, 1.6])
	for c in [[-10, -16], [10, 2], [-16, -2], [22, -4]]:
		add.call(2, 8, 2, pillar, c[0], 4, c[1])
		add.call(2.2, 0.3, 2.2, neon, c[0], 0.2, c[1])
		solids.append([float(c[0]), float(c[1]), 1.0, 1.0])
	for x in [-16.0, 16.0]:
		for z in [-14.0, 14.0]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x, 8, z)
			lamp.light_color = Color("#ffd9d0")
			lamp.light_energy = 75.0 / PI
			lamp.omni_range = 40
			lamp.omni_attenuation = 1.3
			room.add_child(lamp)
	it._solids = solids
	it._podiums = []
	it._person = null

# Called by the rooms when the player walks out (or is carried out).
func end() -> void:
	on = false
	g.interiors.rw = 40.0
	g.interiors.rd = 34.0
	for e in _thugs:
		e.state = "gone"
		e.m.visible = false
	for t in _tracers:
		t.visible = false
	_red.modulate.a = 0
	_bar.visible = false

func _make_thug() -> Dictionary:
	var shirt: String = ["#8b1e2d", "#2d2d33", "#6b2d8b", "#1d5c3a", "#a35a1a"].pick_random()
	var m := People.build_folk({"shirt": shirt, "pants": "#1c1f2a", "hair": "#15151a", "skin": People.SKINS.pick_random()})
	m.visible = false
	add_child(m)
	return {"m": m, "parts": m.find_children("*", "GeometryInstance3D", true, false), "state": "gone", "hp": 0.0, "x": 0.0, "z": 0.0, "t": 0.0, "ph": 0.0, "flash": 0.0,
		"atk": 0.0, "shot_t": 0.0, "strafe": 1.0, "type": "brawler", "speed": 5.0, "dmg": 8.0, "reward": 25, "r": 1.0, "sc": 1.0}

# ---------------------------------------------------------------- weapons
func _refill() -> void:
	_ammo = WEAPONS.map(func(w: Dictionary) -> Dictionary: return {"mag": w.mag, "res": w.res})
	reload = 0

func set_weapon(i: int) -> void:
	weapon = posmod(i, 4 if on else WEAPONS.size())
	reload = 0
	g.toast("🔫 " + WEAPONS[weapon].n)
	g.sfx("boing")

func _tone(f0: float, f1: float, dur: float, type: String, vol: float, delay := 0.0) -> void:
	if g.settings.sound == 1 and not g.testing():
		g.sound.tone(f0, f1, dur, type, vol, delay)

func _noise(dur: float, vol: float, freq: float) -> void:
	if g.settings.sound == 1 and not g.testing():
		g.sound.noise(dur, vol, freq)

func _start_reload() -> void:
	var wp: Dictionary = WEAPONS[weapon]
	var a: Dictionary = _ammo[weapon]
	if reload > 0 or wp.get("melee", false) or a.mag >= wp.mag or a.res <= 0:
		return
	reload = wp.rel
	_reload_max = wp.rel
	_reload_i = weapon
	_tone(600, 380, 0.05, "square", 0.12)
	_tone(420, 260, 0.06, "square", 0.12, wp.rel * 0.5)
	_tone(900, 700, 0.05, "square", 0.14, maxf(0, wp.rel - 0.12))

func _update_reload(dt: float) -> void:
	_click_t -= dt
	if reload <= 0:
		return
	reload -= dt
	if reload <= 0:
		var a: Dictionary = _ammo[_reload_i]
		var need := mini(WEAPONS[_reload_i].mag - a.mag, a.res)
		a.mag += need
		a.res -= need
		reload = 0

# Uses up a round, or says why the weapon will not fire.
func _use(wp: Dictionary) -> bool:
	if reload > 0:
		return false
	if wp.get("melee", false):
		return true
	var a: Dictionary = _ammo[weapon]
	if a.mag <= 0:
		if a.res > 0:
			_start_reload()
		elif _click_t <= 0:
			_tone(1500, 1200, 0.02, "square", 0.08)
			_click_t = 0.45
			g.toast("🔫 Out of ammo")
		return false
	a.mag -= 1
	return true

func _trigger(wp: Dictionary) -> bool:
	if wp.get("auto", false):
		return g.keys.get("f", false) or g.buttons[7] > 0.5
	return g.pressed.has("f") or g.button_pressed.has(7)

func _muzzle() -> Vector3:
	var kind: String = WEAPONS[weapon].kind
	if not _guns[kind].visible:
		return Vector3(g.foot_pos.x, 2, g.foot_pos.z)
	return _muzzles[kind].global_position

func _tracer(from: Vector3, x1: float, z1: float, color: String) -> void:
	var t: MeshInstance3D = _tracers[_tracer_next]
	_tracer_next = (_tracer_next + 1) % _tracers.size()
	var dx := x1 - from.x
	var dz := z1 - from.z
	var length := maxf(0.1, Vector2(dx, dz).length())
	t.position = Vector3((from.x + x1) / 2, from.y, (from.z + z1) / 2)
	t.rotation.y = atan2(-dx, -dz)
	t.scale = Vector3(0.07, 0.07, length)
	t.material_override.albedo_color = Color(color)
	t.visible = true
	t.set_meta("life", 0.07)

func _update_tracers(dt: float) -> void:
	for t in _tracers:
		if t.visible:
			var life: float = t.get_meta("life") - dt
			t.set_meta("life", life)
			if life <= 0:
				t.visible = false

func _gun_fx(wp: Dictionary) -> void:
	var kind: String = wp.kind
	_flash_quad.position = _muzzle()
	_flash_quad.scale = Vector3.ONE * (3.4 if kind == "shotgun" else (1.9 if kind == "pistol" else 2.4))
	_flash_quad.visible = true
	_flash_t = 0.05
	match kind:
		"shotgun":
			_noise(0.32, 0.75, 800)
			_tone(110, 32, 0.28, "saw", 0.4)
		"rifle":
			_noise(0.12, 0.55, 1900)
			_tone(150, 45, 0.15, "square", 0.3)
		"smg":
			_noise(0.07, 0.42, 2600)
			_tone(230, 70, 0.07, "square", 0.2)
		_:
			_noise(0.1, 0.5, 2400)
			_tone(190, 50, 0.12, "square", 0.26)
	g.rumble(90 if kind == "shotgun" else 45, 0.38 if kind == "shotgun" else 0.15)
	_kick = 1
	if _guns[kind].visible:
		var s: Dictionary = _shells[_shell_next]
		_shell_next = (_shell_next + 1) % _shells.size()
		var right := Vector3(cos(g.foot_heading), 0, -sin(g.foot_heading))
		s.m.position = _muzzle()
		s.v = right * (2.2 + randf() * 1.5) + Vector3(0, 3 + randf() * 2.2, 0)
		s.t = 0.0
		s.on = true
		s.m.visible = true

func _update_bits(dt: float) -> void:
	if _flash_t > 0:
		_flash_t -= dt
		if _flash_t <= 0:
			_flash_quad.visible = false
		else:
			_flash_quad.position = _muzzle()
	for s in _shells:
		if not s.on:
			continue
		s.t += dt
		s.v.y -= 22 * dt
		var p: Vector3 = s.m.position + s.v * dt
		if p.y < 0.05:
			p.y = 0.05
			s.v = Vector3(s.v.x * 0.5, -s.v.y * 0.35, s.v.z * 0.5) if absf(s.v.y) > 1.5 else Vector3.ZERO
		else:
			s.m.rotation.x += dt * 14
		s.m.position = p
		if s.t > 2.2:
			s.on = false
			s.m.visible = false

func _pose(dt: float) -> void:
	var hold: bool = g.on_foot() and shooting()
	var kind: String = WEAPONS[weapon].kind
	for k in _guns:
		_guns[k].visible = hold and k == kind and k != "fists"
	if not hold:
		return
	_kick = maxf(0, _kick - dt * 8)
	_punch = maxf(0, _punch - dt)
	var rig: Dictionary = g.avatar.rig
	var right: Dictionary = rig.arms[1]
	var left: Dictionary = rig.arms[0]
	var p: Dictionary = POSE[kind]
	var rl := sin(minf(1, 1 - reload / _reload_max) * PI) if reload > 0 else 0.0
	var pu := sin((1 - _punch / _punch_max) * PI) if _punch > 0 else 0.0
	var rs: float = p.rs + _kick * 0.11 - rl * 0.5
	var re: float = p.re + rl * 0.9 + _kick * 0.1
	var ls: float = p.ls - rl * 0.55
	var le: float = p.le + rl * 0.4
	if kind == "fists":
		if _punch_side > 0:
			rs += pu * 0.7
			re -= pu * 1.55
		else:
			ls += pu * 0.7
			le -= pu * 1.55
	elif kind == "grenade":
		rs += pu * 1.7
	right.shoulder.rotation.x = rs
	right.shoulder.rotation.z = -0.12
	right.elbow.rotation.x = re
	left.shoulder.rotation.x = ls
	left.shoulder.rotation.z = p.lz
	left.elbow.rotation.x = le
	_guns[kind].position.y = -0.3 + _kick * 0.035 + rl * 0.02
	_guns[kind].rotation.z = rl * 0.5

# Is a gun (or a fist) in play right now? Then R, F and E belong to it.
func shooting() -> bool:
	return on or (violence and g.on_foot() and not g.indoors() and g._tube.is_empty() and not g.gliding() and not g.air.boating)

# ---------------------------------------------------------------- the arena fight
func _alive() -> Array:
	return _thugs.filter(func(e: Dictionary) -> bool: return e.state == "alive")

func _room_clear(x0: float, z0: float, x1: float, z1: float) -> bool:
	var n := ceili(Vector2(x1 - x0, z1 - z0).length())
	for i in range(1, n):
		var t := float(i) / n
		if g.interiors.blocked(x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, 0.1):
			return false
	return true

func _hurt_player(n: float) -> void:
	if _invul > 0:
		return
	hp -= n
	_hurt = 1
	_regen_t = 5
	g.rumble(130, 0.32)
	_tone(140, 70, 0.12, "square", 0.2)

func _hit_thug(e: Dictionary, dmg: float) -> void:
	e.hp -= dmg
	e.flash = 0.1
	e.x += (e.x - g.foot_pos.x) * 0.02
	g.fun.burst(e.x, 2.3, e.z, "#ffffff", 6, 5)
	_tone(220, 120, 0.05, "square", 0.1)
	if e.hp <= 0:
		e.state = "dying"
		e.t = 0.0
		kills += 1
		g.points += e.reward
		g.save_points()
		g.fun.burst(e.x, 2.8, e.z, "#ffe27a", 18, 7)
		g.sfx("combo")

# Aim at whoever is closest to where you look, if there is a clear line.
func _pick(targets: Array, reach: float, cone: float, clear: Callable) -> Dictionary:
	var best := {}
	var bs := 1e9
	for e in targets:
		var dx: float = e.x - g.foot_pos.x
		var dz: float = e.z - g.foot_pos.z
		var d := Vector2(dx, dz).length()
		if d > reach:
			continue
		var b := atan2(-dx, -dz)
		var df := absf(angle_difference(g.walk_yaw, b))
		if df < cone:
			var score := df * 14 + d * 0.1
			if score < bs and clear.call(g.foot_pos.x, g.foot_pos.z, e.x, e.z):
				bs = score
				best = {"e": e, "b": b}
	return best

func _shoot(wp: Dictionary, targets: Array, clear: Callable, blocked: Callable, step: float, hit_it: Callable) -> void:
	_cool = wp.cd
	var pick := _pick(targets, wp.range, 0.5 if on else 0.3, clear)
	var yaw: float = pick.b if not pick.is_empty() else g.walk_yaw
	g.foot_heading = yaw
	g.avatar.rotation.y = yaw
	var muzzle := _muzzle()
	var ox: float = g.foot_pos.x
	var oz: float = g.foot_pos.z
	for p in int(wp.pel):
		var a: float = yaw + (randf() - 0.5) * 2 * wp.spread
		var dx := -sin(a)
		var dz := -cos(a)
		var max_t: float = wp.range
		var t := step
		while t < wp.range:
			if blocked.call(ox + dx * t, oz + dz * t):
				max_t = t
				break
			t += step
		var hit := {}
		var ht := max_t
		for e in targets:
			var rx: float = e.x - ox
			var rz: float = e.z - oz
			var along := rx * dx + rz * dz
			if along < 0 or along > ht:
				continue
			if absf(rx * dz - rz * dx) < e.r:
				hit = e
				ht = along
		_tracer(muzzle, ox + dx * ht, oz + dz * ht, wp.col)
		if not hit.is_empty():
			hit_it.call(hit, wp.dmg, dx, dz)
		elif max_t < wp.range and not on:
			g.fun.burst(ox + dx * ht, 1.6, oz + dz * ht, "#ffd9a0", 2, 3)
	_gun_fx(wp)

func _spawn_thug() -> bool:
	var found := _thugs.filter(func(x: Dictionary) -> bool: return x.state == "gone")
	if found.is_empty():
		return false
	var e: Dictionary = found[0]
	var it = g.interiors
	var x := 0.0
	var z := 0.0
	for t in 12:
		x = randf_range(-it.rw / 2 + 4, it.rw / 2 - 4) + Interiors.IX
		z = Interiors.IZ + randf_range(-it.rd / 2 + 3, -it.rd / 2 + 9)
		if not it.blocked(x, z, 1.2):
			break
	var brute := _brutes > 0
	if brute:
		_brutes -= 1
	var gunner := not brute and randf() < minf(0.5, 0.1 + wave * 0.08)
	e.type = "brute" if brute else ("gunner" if gunner else "brawler")
	e.hp = 260.0 if brute else (45.0 if gunner else 60.0)
	e.speed = 4.0 if brute else (4.6 if gunner else minf(7.5, 5 + wave * 0.15))
	e.dmg = 18.0 if brute else 8.0
	e.reward = 150 if brute else (40 if gunner else 25)
	e.sc = 1.4 if brute else 0.95
	e.r = 1.6 if brute else 1.0
	e.merge({"x": x, "z": z, "state": "alive", "t": 0.0, "atk": 0.6, "shot_t": 1 + randf(), "strafe": -1.0 if randf() < 0.5 else 1.0, "flash": 0.0}, true)
	e.m.scale = Vector3.ONE * e.sc
	e.m.rotation = Vector3.ZERO
	e.m.position = Vector3(x, 0, z)
	e.m.visible = true
	for part in e.parts:
		part.material_overlay = null
	g.fun.burst(x, 2, z, "#ff3b4e", 10, 5)
	return true

func _start_wave() -> void:
	wave += 1
	_refill()
	_to_spawn = mini(18, 3 + wave * 2)
	_brutes = 1 if wave % 5 == 0 else 0
	_to_spawn += _brutes
	_spawn_t = 0.4
	g.show_stunt("WAVE %d" % wave, "A big one is coming" if _brutes else "", 2)
	g.sfx("siren")
	if wave - 1 > g.settings.arena_best:
		g.settings.arena_best = wave - 1
		g.save()

func _number_keys(count: int) -> void:
	for k in count:
		if g.pressed.has(str(k + 1)):
			set_weapon(k)

func _update_arena(dt: float) -> void:
	var px: float = g.foot_pos.x
	var pz: float = g.foot_pos.z
	_cool -= dt
	_hurt = maxf(0, _hurt - dt * 1.6)
	_regen_t -= dt
	if _regen_t <= 0 and hp < 100:
		hp = minf(100, hp + 4 * dt)
	if _break_t > 0:
		_break_t -= dt
		if _break_t <= 0:
			_start_wave()
	else:
		var alive := _alive().size()
		if _to_spawn > 0:
			_spawn_t -= dt
			if _spawn_t <= 0 and alive < mini(6, 3 + wave):
				if _spawn_thug():
					_to_spawn -= 1
				_spawn_t = 1.1
		elif alive == 0:
			var bonus := 100 * wave
			g.points += bonus
			g.save_points()
			g.show_stunt("WAVE CLEARED", "+$%d" % bonus, 2)
			g.sfx("ring")
			_break_t = 4
	_number_keys(4)
	var wp: Dictionary = WEAPONS[weapon]
	if g.pressed.has("r") or g.button_pressed.has(2):
		_start_reload()
	if _trigger(wp) and _cool <= 0 and _use(wp):
		var blocked := func(x: float, z: float) -> bool: return g.interiors.blocked(x, z, 0.1)
		_shoot(wp, _alive(), _room_clear, blocked, 1.0, func(e: Dictionary, dmg: float, _dx: float, _dz: float) -> void: _hit_thug(e, dmg))
	var live := _alive()
	for e in _thugs:
		if e.state == "gone":
			continue
		if e.flash > 0:
			e.flash -= dt
			for part in e.parts:
				part.material_overlay = _white if e.flash > 0 else null
		if e.state == "dying":
			e.t += dt
			e.m.rotation.x = -PI / 2 * minf(1, e.t * 3.5)
			e.m.position.y = minf(0, -(e.t - 0.6) * 0.4)
			if e.t > 1.3:
				e.state = "gone"
				e.m.visible = false
			continue
		var dx: float = px - e.x
		var dz: float = pz - e.z
		var d := maxf(0.001, Vector2(dx, dz).length())
		var mx := 0.0
		var mz := 0.0
		if e.type == "gunner":
			if d > 15:
				mx = dx / d
				mz = dz / d
			elif d < 9:
				mx = -dx / d
				mz = -dz / d
			else:
				mx = -dz / d * e.strafe
				mz = dx / d * e.strafe
		elif d > 1.9 * e.sc:
			mx = dx / d
			mz = dz / d
		for o in live:
			if not is_same(o, e):
				var od := Vector2(e.x - o.x, e.z - o.z).length()
				if od < 1.8 and od > 0.01:
					mx += (e.x - o.x) / od * 0.9
					mz += (e.z - o.z) / od * 0.9
		var step: float = e.speed * dt
		var nx: float = e.x + mx * step
		var nz: float = e.z + mz * step
		if not g.interiors.blocked(nx, nz, 0.9):
			e.x = nx
			e.z = nz
		elif not g.interiors.blocked(nx, e.z, 0.9):
			e.x = nx
		elif not g.interiors.blocked(e.x, nz, 0.9):
			e.z = nz
		else:
			e.strafe = -e.strafe
		e.ph += step * 0.85
		People.swing(e.m, e.ph, 0.9)
		e.m.position = Vector3(e.x, 0, e.z)
		e.m.rotation.y = atan2(-dx, -dz)
		if e.type == "gunner":
			e.shot_t -= dt
			if e.shot_t <= 0 and d < 30 and _room_clear(e.x, e.z, px, pz):
				e.shot_t = 1.6 + randf() * 0.8
				_tracer(Vector3(e.x, 2.3, e.z), px, pz, "#ff6a6a")
				if randf() < 0.55:
					_hurt_player(6)
				_noise(0.06, 0.2, 1800)
		elif d < 2.4 * e.sc:
			e.atk -= dt
			if e.atk <= 0:
				_hurt_player(e.dmg)
				e.atk = 0.9
	if hp <= 0:
		var fine := mini(300, int(g.points * 0.1))
		g.points -= fine
		g.save()
		g.show_stunt("WASTED", "Wave %d · fine $%d" % [wave, fine], 3)
		g.sfx("boom")
		g.interiors.leave()
		return
	var a: Dictionary = _ammo[weapon]
	_status("%s %d/%d%s · WAVE %d · KILLS %d · BEST %d" % [wp.n, a.mag, a.res, " ⟳" if reload > 0 else "", wave, kills, g.settings.arena_best])
	_red.modulate.a = _hurt

func _status(text: String) -> void:
	_bar.visible = true
	_bar_hp.value = maxf(0, hp)
	if _bar_text.text != text:
		_bar_text.text = text
		_bar.reset_size()

# ---------------------------------------------------------------- violence in the open city
func _panic(x: float, z: float, r: float) -> void:
	for w in g.atmosphere.walkers:
		if w.ok and w.dead == null and Vector2(w.x - x, w.z - z).length() < r:
			w.panic = 4 + randf() * 4

func _drop_cash(x: float, z: float, amount: int) -> void:
	if _cash.size() < 12:
		var n := Node3D.new()
		n.add_child(L.node(L.box_mesh(1.1, 0.22, 0.65), L.basic("#5be37a")))
		n.add_child(L.box(0.28, 0.24, 0.67, L.basic("#f4f1d8")))
		add_child(n)
		_cash.append({"n": n, "t": 0.0, "wait": 0.0, "amount": 0})
	var c: Dictionary = _cash[_cash_next % _cash.size()]
	_cash_next = (_cash_next + 1) % 12
	c.n.position = Vector3(x + randf_range(-1.5, 1.5), 0.8, z + randf_range(-1.5, 1.5))
	c.n.visible = true
	c.amount = amount
	c.t = 30.0
	c.wait = 0.6

func _update_cash(dt: float) -> void:
	var p: Vector3 = g.player_pos()
	var low: bool = g.on_foot() or g.car_y < 3
	for c in _cash:
		if not c.n.visible:
			continue
		c.t -= dt
		c.wait -= dt
		c.n.rotation.y += dt * 3
		c.n.position.y = 0.9 + sin(c.t * 5) * 0.2
		if c.wait <= 0 and low and not g.indoors() and Vector2(p.x - c.n.position.x, p.z - c.n.position.z).length() < (2.6 if g.on_foot() else 4.5):
			c.n.visible = false
			g.points += c.amount
			g.save_points()
			g.sfx("orb")
			g.toast("💵 You grabbed $%d" % c.amount)
		elif c.t <= 0:
			c.n.visible = false

# A knocked-down person slides, lands and lies flat.
func _rag(d: Dictionary, pos: Dictionary, m: Node3D, dt: float) -> void:
	d.t += dt
	if d.y > 0 or d.vy > 0:
		d.vy -= 24 * dt
		d.y += d.vy * dt
		if d.y <= 0:
			d.y = 0.0
			d.vy = 0.0
			d.vx *= 0.4
			d.vz *= 0.4
	var f := maxf(0, 1 - dt * (0.25 if d.y > 0 else 3.2))
	d.vx *= f
	d.vz *= f
	var nx: float = pos.x + d.vx * dt
	var nz: float = pos.z + d.vz * dt
	if not g.world.hit_obstacle(nx, nz, 0.5) and not g.world.water_at(nx, nz):
		pos.x = nx
		pos.z = nz
	else:
		d.vx = 0.0
		d.vz = 0.0
	m.position = Vector3(pos.x, d.y + (0.0 if d.y > 0 else 0.3), pos.z)
	var lean := -0.9 if d.y > 0 else -1.45
	m.rotation.x += (lean - m.rotation.x) * minf(1, dt * (6 if d.y > 0 else 10))

func _down_ped(w: Dictionary, vx: float, vz: float, vy: float, how: String) -> void:
	if w.dead != null:
		return
	w.dead = {"t": 0.0, "vx": vx, "vz": vz, "vy": vy, "y": 0.01}
	People.swing(w.m, randf() * 6, 0.85)
	g.points += randi_range(15, 60)
	g.save_points()
	vio_kills += 1
	_drop_cash(w.x, w.z, randi_range(50, 250))
	g.fun.burst(w.x, 2.6, w.z, "#ffe27a", 5, 5)
	_panic(w.x, w.z, 45)
	if _heat <= 0:
		_heat = 4
		g.story.add_wanted(1, "Hit and run!" if how == "car" else ("Explosion!" if how == "boom" else "Murder!"))

func _hit_ped(w: Dictionary, dmg: float) -> bool:
	w.hp -= dmg
	_tone(260, 140, 0.05, "square", 0.08)
	_hit = 0.2
	w.panic = 7.0
	return w.hp <= 0

func _down_cop(c: Dictionary, o: Dictionary, vx: float, vz: float, vy: float) -> void:
	People.swing(o.m, 2, 0.8)
	_corpses.append({"m": o.m, "x": o.x, "z": o.z, "vx": vx, "vz": vz, "vy": vy, "y": 0.01, "t": 0.0})
	c.officer = null
	c.down += 1
	c.next_deploy = Time.get_ticks_msec() + 9000
	g.points += 120
	g.save_points()
	vio_kills += 1
	_drop_cash(o.x, o.z, randi_range(150, 400))
	g.fun.burst(o.x, 2.6, o.z, "#ffe27a", 6, 5)
	g.story.add_wanted(1, "Cop down!")
	g.toast("🚓 Officer down")

func _hit_cop(c: Dictionary, o: Dictionary, dmg: float, dx: float, dz: float) -> void:
	o.hp = o.get("hp", 70.0) - dmg
	o.angry = true
	_tone(260, 140, 0.05, "square", 0.08)
	_hit = 0.2
	if g.story.wanted == 0:
		g.story.add_wanted(1, "Shooting at police!")
	if o.hp <= 0:
		_down_cop(c, o, dx * 8, dz * 8, 5)

func _targets() -> Array:
	var t := []
	for w in g.atmosphere.walkers:
		if w.ok and w.dead == null and w.m.visible:
			t.append({"k": "ped", "w": w, "x": w.x, "z": w.z, "r": 1.05})
	for c in g.story.cops:
		if c.officer != null:
			t.append({"k": "cop", "c": c, "o": c.officer, "x": c.officer.x, "z": c.officer.z, "r": 1.2})
	return t

func _world_clear(x0: float, z0: float, x1: float, z1: float) -> bool:
	var n := ceili(Vector2(x1 - x0, z1 - z0).length() / 1.5)
	for i in range(1, n):
		var t := float(i) / n
		if g.world.hit_obstacle(x0 + (x1 - x0) * t, z0 + (z1 - z0) * t, 0.1):
			return false
	return true

func _hit_target(e: Dictionary, dmg: float, dx: float, dz: float) -> void:
	if e.k == "ped":
		if _hit_ped(e.w, dmg):
			_down_ped(e.w, dx * 10, dz * 10, 5.5, "shot")
	elif e.c.officer != null:
		_hit_cop(e.c, e.o, dmg, dx, dz)

func _melee(wp: Dictionary) -> void:
	_cool = wp.cd
	_punch = 0.22
	_punch_max = 0.22
	_punch_side = -_punch_side
	var best := {}
	var bd := 1e9
	for e in _targets():
		var dx: float = e.x - g.foot_pos.x
		var dz: float = e.z - g.foot_pos.z
		var d := Vector2(dx, dz).length()
		if d > wp.range + e.r:
			continue
		if absf(angle_difference(g.walk_yaw, atan2(-dx, -dz))) < 1 and d < bd:
			bd = d
			best = e
	_noise(0.05, 0.25, 700)
	_tone(120, 60, 0.07, "square", 0.18)
	if not best.is_empty():
		var dx: float = best.x - g.foot_pos.x
		var dz: float = best.z - g.foot_pos.z
		var l := maxf(0.001, Vector2(dx, dz).length())
		g.foot_heading = atan2(-dx, -dz)
		_hit_target(best, wp.dmg, dx / l * 0.4, dz / l * 0.4)
		g.rumble(70, 0.25)
	_panic(g.foot_pos.x, g.foot_pos.z, 14)

func _throw(wp: Dictionary) -> void:
	var free := _nades.filter(func(x: Dictionary) -> bool: return not x.on)
	if free.is_empty():
		return
	var n: Dictionary = free[0]
	_cool = wp.cd
	_punch = 0.32
	_punch_max = 0.32
	var dx := -sin(g.walk_yaw)
	var dz := -cos(g.walk_yaw)
	g.foot_heading = g.walk_yaw
	g.avatar.rotation.y = g.walk_yaw
	n.p = Vector3(g.foot_pos.x + dx * 1.5, 2.6, g.foot_pos.z + dz * 1.5)
	n.v = Vector3(dx * 26, 10, dz * 26)
	n.t = 0.0
	n.on = true
	n.n.visible = true
	_tone(300, 500, 0.06, "square", 0.1)

func _explode(x: float, z: float) -> void:
	var reach := 13.0
	g.fun.burst(x, 1.6, z, "#ff9a3c", 30, 14)
	g.fun.burst(x, 2.6, z, "#5a5a60", 14, 8)
	g.fun.burst(x, 1, z, "#fff2a8", 8, 10)
	_blast.position = Vector3(x, 1.5, z)
	_blast_t = 0
	_blast.visible = true
	g.sfx("boom")
	g.rumble(350, 0.7)
	_panic(x, z, 80)
	for w in g.atmosphere.walkers:
		if not w.ok or w.dead != null:
			continue
		var d := Vector2(w.x - x, w.z - z).length()
		if d >= reach:
			continue
		var k := 1 - d / reach
		var l := maxf(0.001, d)
		w.hp -= 140 * k
		if w.hp <= 0:
			_down_ped(w, (w.x - x) / l * 18 * k + 2, (w.z - z) / l * 18 * k, 8 + 9 * k, "boom")
	for c in g.story.cops:
		if c.officer == null:
			continue
		var o: Dictionary = c.officer
		var d := Vector2(o.x - x, o.z - z).length()
		if d >= reach:
			continue
		var k := 1 - d / reach
		var l := maxf(0.001, d)
		o.hp = o.get("hp", 70.0) - 140 * k
		o.angry = true
		if o.hp <= 0:
			_down_cop(c, o, (o.x - x) / l * 16 * k, (o.z - z) / l * 16 * k, 8 + 8 * k)
	var pd := Vector2(g.foot_pos.x - x, g.foot_pos.z - z).length()
	if g.on_foot() and pd < reach:
		_hurt_player(roundi(75 * (1 - pd / reach)))
	if g.story.wanted == 0:
		g.story.add_wanted(1, "Explosion!")

func _update_nades(dt: float) -> void:
	for n in _nades:
		if not n.on:
			continue
		n.t += dt
		n.v.y -= 24 * dt
		var nx: float = n.p.x + n.v.x * dt
		var nz: float = n.p.z + n.v.z * dt
		if g.world.hit_obstacle(nx, nz, 0.3):
			n.v.x *= -0.35
			n.v.z *= -0.35
			nx = n.p.x
			nz = n.p.z
		n.p = Vector3(nx, n.p.y + n.v.y * dt, nz)
		if n.p.y < 0.35:
			n.p.y = 0.35
			if absf(n.v.y) > 2.5:
				n.v = Vector3(n.v.x * 0.7, -n.v.y * 0.4, n.v.z * 0.7)
			else:
				var f := maxf(0, 1 - dt * 3)
				n.v = Vector3(n.v.x * f, 0, n.v.z * f)
		n.n.position = n.p
		n.n.rotation.x += dt * 9
		if n.t > 1.8:
			n.on = false
			n.n.visible = false
			_explode(n.p.x, n.p.z)
	if _blast.visible:
		_blast_t += dt
		if _blast_t > 0.45:
			_blast.visible = false
		else:
			_blast.scale = Vector3.ONE * (2 + _blast_t * 34)
			_blast.material_override.albedo_color.a = 0.55 * (1 - _blast_t / 0.45)

func _run_over() -> void:
	var flying: bool = g.air.on and g.air.type != "flycar"
	if g.on_foot() or g.indoors():
		return
	if (g.car_y > 3.5) if flying else (g.air.on or absf(g.speed) < 6 or g.car_y > 1.6):
		return
	var fx := -sin(g.heading)
	var fz := -cos(g.heading)
	var sx := cos(g.heading)
	var sz := -sin(g.heading)
	var sgn := 1.0 if g.speed > 0 else -1.0
	var s := absf(g.speed)
	var long := 6.5 if flying else 3.9
	var wide := (11.0 if g.air.type == "plane" else 6.5) if flying else 2.7  # wings and rotor reach further than a car
	var zone := func(x: float, z: float) -> bool:
		return absf((x - g.car_pos.x) * fx + (z - g.car_pos.z) * fz) < long and absf((x - g.car_pos.x) * sx + (z - g.car_pos.z) * sz) < wide
	var side := func(x: float, z: float) -> float:
		return 1.0 if (x - g.car_pos.x) * sx + (z - g.car_pos.z) * sz > 0 else -1.0
	for w in g.atmosphere.walkers:
		if not w.ok or w.dead != null or not w.m.visible or not zone.call(w.x, w.z):
			continue
		var sd: float = side.call(w.x, w.z)
		_down_ped(w, fx * sgn * s * 0.6 + sx * sd * 4, fz * sgn * s * 0.6 + sz * sd * 4, minf(12, 4.5 + s * 0.2), "car")
		g.speed *= 0.96
		g.rumble(130, 0.35)
		g.sfx("bump")
	for c in g.story.cops:
		if c.officer == null or not zone.call(c.officer.x, c.officer.z):
			continue
		var o: Dictionary = c.officer
		var sd: float = side.call(o.x, o.z)
		_down_cop(c, o, fx * sgn * s * 0.6 + sx * sd * 4, fz * sgn * s * 0.6 + sz * sd * 4, minf(12, 4.5 + s * 0.2))
		g.speed *= 0.95
		g.rumble(160, 0.4)
		g.sfx("bump")

# Police shoot back.
func officer_shoot(o: Dictionary, p: Vector3, dt: float) -> void:
	if not violence or not (g.story.wanted >= 2 or o.angry) or _invul > 0 or g.indoors():
		return
	o.cool -= dt
	if o.cool > 0:
		return
	var d := Vector2(p.x - o.x, p.z - o.z).length()
	if d > 34 or d < 2 or not _world_clear(o.x, o.z, p.x, p.z):
		o.cool = 0.4
		return
	o.cool = 1.1 + randf() * 0.9
	_tracer(Vector3(o.x, 2.4, o.z), p.x, p.z, "#9ad0ff")
	_noise(0.08, 0.3, 2200)
	_tone(200, 60, 0.09, "square", 0.12)
	if randf() < (0.32 if g.on_foot() else 0.2):
		_hurt_player(7 if g.on_foot() else 4)

# ---------------------------------------------------------------- every frame
func update(dt: float) -> void:
	_ui.visible = g.started and not g.paused
	_heat = maxf(0, _heat - dt)
	_invul = maxf(0, _invul - dt)
	_hit = maxf(0, _hit - dt)
	_update_reload(dt)
	_update_bits(dt)
	_update_nades(dt)
	_update_cash(dt)
	for w in g.atmosphere.walkers:
		if w.dead == null:
			continue
		_rag(w.dead, w, w.m, dt)
		if w.dead.t > 6:
			w.m.scale = w.base * maxf(0.01, 7 - w.dead.t)
		if w.dead.t > 7:
			w.dead = null
			w.m.rotation = Vector3.ZERO
			w.m.scale = w.base
			w.hp = 40.0
			w.ok = false
			w.m.visible = false
			w.wait = 1.0
	for i in range(_corpses.size() - 1, -1, -1):
		var d: Dictionary = _corpses[i]
		_rag(d, d, d.m, dt)
		if d.t > 5:
			d.m.scale = Vector3.ONE * maxf(0.01, 0.95 * (6 - d.t))
		if d.t > 6:
			d.m.queue_free()
			_corpses.remove_at(i)
	_pose(dt)
	_update_tracers(dt)
	if on:
		_update_arena(dt)
	var active: bool = violence and not on and not g.indoors()
	var foot: bool = active and shooting()
	var wp: Dictionary = WEAPONS[weapon]
	if not on:
		if foot:
			var a: Dictionary = _ammo[weapon]
			_status("%s%s%s · KILLS %d" % [wp.n, " %d/%d" % [a.mag, a.res] if wp.mag else "", " · RELOADING" if reload > 0 else "", vio_kills])
		else:
			_bar.visible = false
		_red.modulate.a = _hurt if active else 0.0
	_reticle.visible = (foot or on) and g.on_foot() and not wp.get("melee", false)
	if _reticle.visible:
		var pick := {} if on else _pick(_targets(), 25.0 if wp.get("thrown", false) else wp.range, 0.3, _world_clear)
		var color := Color("#ff5d6a") if _hit > 0 else Color("#7dffb0")
		if not pick.is_empty():
			_reticle.position = Vector3(pick.e.x, 2, pick.e.z)
			color = Color("#ff5d6a")
		else:
			var dist := 24.0 if wp.get("thrown", false) else 30.0
			_reticle.position = Vector3(g.foot_pos.x - sin(g.walk_yaw) * dist, 2, g.foot_pos.z - cos(g.walk_yaw) * dist)
		_reticle.material_override.albedo_color = color
		_reticle.scale = Vector3.ONE * (3.0 if _hit > 0 else 2.4)
	if not active:
		return
	_cool -= dt
	_hurt = maxf(0, _hurt - dt * 1.6)
	_regen_t -= dt
	if _regen_t <= 0 and hp < 100:
		hp = minf(100, hp + 5 * dt)
	if foot:
		_number_keys(6)
		if g.pressed.has("g") or g.button_pressed.has(5):
			set_weapon(weapon + 1)
		if g.pressed.has("r") or g.button_pressed.has(2):
			_start_reload()
		if _trigger(wp) and _cool <= 0 and not g.interiors.talking:
			if wp.get("melee", false):
				_melee(wp)
			elif wp.get("thrown", false):
				if _use(wp):
					_throw(wp)
			elif _use(wp):
				var blocked := func(x: float, z: float) -> bool: return g.world.hit_obstacle(x, z, 0.1)
				_shoot(wp, _targets(), _world_clear, blocked, 1.5, _hit_target)
				_panic(g.foot_pos.x, g.foot_pos.z, 55)
	else:
		_run_over()
	if hp <= 0:  # the medics patch you up, and the police take you in
		hp = 100
		_hurt = 0
		_invul = 4
		_refill()
		g.story._busted()
		g.show_stunt("WASTED", "The medics patched you up", 3)
