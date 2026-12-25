extends Node3D
# Buildings you can walk into: the rooms, the people in them, talking and the Mission Office jobs.
# Rooms are built far out at sea on the map (as in the web game), so friends see you in the same spot.

const L = preload("res://game/lib.gd")
const Cars = preload("res://game/cars.gd")
const People = preload("res://game/people.gd")
const World = preload("res://game/world.gd")
const Hud = preload("res://game/hud.gd")

const IX := 30000.0
const IZ := 30000.0
const TALK_RANGE := 5.8  # the counter keeps you about 4.5 m from the person, so this has to reach over it
const TIPS := ["Hit the boost pad, then the big ramp, and fly through the golden rings.", "Steer in the air for spin bonuses. Chain stunts for a bigger combo.", "Smash barrels for extra points. Knock down all the bowling pins for a strike.", "The pink pads are bouncy. They shoot you straight up.", "Press L1 or R1 for turn signals. Hazards need both.", "Better cars are fast, but you have to earn the points first.", "Walk into any door to meet whoever is inside.", "The right stick moves the camera. Click it to change the view."]
const HELLOS := ["Hi there! Nice to see a new face.", "Hello! Busy day out there?", "Hey! Watch out for the ramps.", "Welcome! Make yourself at home.", "Oh, hello! Come in, come in."]
const KINDS := ["orbs", "smash", "air", "spin", "rings", "drive"]

var g
var active := false
var building: Dictionary = {}
var talking := false
var mission: Dictionary = {}
var rw := 40.0
var rd := 34.0

var _room: Node3D
var _person: Node3D
var _solids: Array = []   # [x, z, half width, half depth], relative to the room
var _podiums: Array = []  # {x, z, car}
var _cool := 0.0
var _ret := {}
var _drink_at := -100000.0
var _door_near = null
var _talk_text := ""
var _talk_opts: Array = []  # [text, Callable]
var _talk_sel := 0
var _talk_count := 0
var _beacon: MeshInstance3D

var _layer: CanvasLayer
var _hint: Button
var _box: PanelContainer
var _who: Label
var _says: Label
var _choices: VBoxContainer
var _fade: ColorRect

func setup() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 2
	add_child(_layer)
	_hint = Button.new()
	_hint.focus_mode = Control.FOCUS_NONE
	_hint.add_theme_font_override("font", Hud.font(700))
	_hint.add_theme_font_size_override("font_size", 13)
	var pill := Hud.box(Hud.GLASS, 18, Color(1, 1, 1, 0.2), 14, 8)
	for s in ["normal", "hover", "pressed", "disabled"]:
		_hint.add_theme_stylebox_override(s, pill)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		_hint.add_theme_color_override(s, Color.WHITE)
	_hint.pressed.connect(func() -> void:
		if active and not talking:
			interact())
	_hint.visible = false
	_layer.add_child(Hud.place(_hint, 0.5, 1, 0, -78))
	_who = Hud.label("", 14, Color("#7ff0e0"), 800)
	_says = Hud.label("", 14, Color("#ecf5fa"), 500)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.custom_minimum_size = Vector2(510, 42)
	_choices = Hud.column([], 6)
	var note := Hud.label("Click, or press 1-4. Esc to leave. Controller: D-pad and ✕, ○ to leave.", 11, Color("#9fb8c6"), 500)
	_box = Hud.panel(Hud.box(Color("#0b1b29f2"), 16, Color("#7ff0e0"), 14, 12), Hud.column([_who, _says, _choices, note], 6))
	_box.mouse_filter = Control.MOUSE_FILTER_STOP
	_box.visible = false
	_layer.add_child(Hud.place(_box, 0.5, 1, 0, -110))
	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0
	_layer.add_child(_fade)

# The layer keeps the same size in pixels as the rest of the screen, and hides with the menus.
func show_ui(v: bool) -> void:
	_layer.visible = v

# ---------------------------------------------------------------- the room
func _add(node: Node3D, x: float, y: float, z: float) -> Node3D:
	node.position = Vector3(x, y, z)
	_room.add_child(node)
	return node

func _block(w: float, h: float, d: float, material: Material, x: float, y: float, z: float) -> void:
	_room.add_child(L.box(w, h, d, material, x, y, z))

func _round(top: float, bottom: float, h: float, seg: int, material: Material, x: float, y: float, z: float) -> void:
	_add(L.node(L.cyl(top, bottom, h, seg), material), x, y, z)

# A floating name card. Card and lettering are one picture, so a nearer card covers a farther one.
func _sign(title: String, sub: String, w: float, h: float, x: float, y: float, z: float) -> void:
	var picture := SubViewport.new()
	picture.size = Vector2i(320, 80)
	picture.transparent_bg = true
	picture.disable_3d = true
	picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	var card := Panel.new()
	var style := Hud.box(Color(8 / 255.0, 18 / 255.0, 32 / 255.0, 0.95), 14, Color("#7ff0e0"))
	style.set_border_width_all(3)
	card.add_theme_stylebox_override("panel", style)
	card.position = Vector2(2, 2)
	card.size = Vector2(316, 76)
	picture.add_child(card)
	for line in [[title, 28, Color.WHITE, 6.0], [sub, 22, Color("#ffd16d"), 40.0]]:
		var t := Hud.label(line[0], line[1], line[2], 800)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.clip_text = true
		t.position = Vector2(0, line[3] if sub != "" else 20.0)
		t.size = Vector2(320, 34)
		picture.add_child(t)
	_room.add_child(picture)
	var face := L.basic(Color.WHITE, 0.99, false, false, true, false)
	face.albedo_texture = picture.get_texture()
	face.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var quad := L.node(L.quad(w, h), face)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(quad, x, y, z)

func _build(b: Dictionary) -> void:
	_clear_room()
	var car_cols := [-8.5, 8.5, -14.5, 14.5, -20.5, 20.5]
	var car_rows := maxi(5, ceili(Cars.CARS.size() / float(car_cols.size())))
	rw = 48.0 if b.type == "cars" else 40.0
	rd = maxf(34.0, car_rows * 6.0 + 4.0) if b.type == "cars" else 34.0
	var T: Dictionary = World.BTYPES[b.type]
	_room = Node3D.new()
	_room.position = Vector3(IX, 0, IZ)
	add_child(_room)
	var wall := L.mat(T.wall, 0, 0.9)
	var dark := L.mat("#2a2f3d", 0.1, 0.8)
	var wood := L.mat("#7a5a3a", 0.05, 0.8)
	_solids = []
	_podiums = []
	var ground := _add(L.node(L.quad(rw, rd), L.mat(T.floor, 0, 0.9)), 0, 0.02, 0)
	ground.rotation.x = -PI / 2
	_block(rw + 2, 9, 1, wall, 0, 4.5, -rd / 2 - 0.5)
	_block(1, 9, rd + 2, wall, -rw / 2 - 0.5, 4.5, 0)
	_block(1, 9, rd + 2, wall, rw / 2 + 0.5, 4.5, 0)
	_block(rw / 2 - 2.5, 9, 1, wall, -(2.5 + (rw / 2 - 2.5) / 2), 4.5, rd / 2 + 0.5)
	_block(rw / 2 - 2.5, 9, 1, wall, 2.5 + (rw / 2 - 2.5) / 2, 4.5, rd / 2 + 0.5)
	_block(5, 5.5, 1, wall, 0, 6.25, rd / 2 + 0.5)
	_block(rw + 2, 0.5, rd + 2, L.mat("#e9eef2", 0, 0.9), 0, 9.25, 0)
	_block(5, 0.05, 2.2, L.mat("#2d4a3a", 0, 0.9), 0, 0.05, rd / 2 - 1.2)
	_sign("EXIT", "walk through the door", 5, 1.3, 0, 4.4, rd / 2 - 0.6)
	for lamp in [[90.0, 60.0, 0.0], [60.0, 50.0, -6.0]]:
		var light := OmniLight3D.new()
		light.light_color = Color8(0xff, 0xe2, 0xb8)
		light.light_energy = lamp[0] / PI
		light.omni_range = lamp[1]
		light.omni_attenuation = 1.6
		_add(light, 0, 7.5, lamp[2])
	_block(9, 1.2, 1.7, wood, 0, 0.6, -3)  # the counter
	_solids.append([0.0, -3.0, 4.6, 1.1])
	_block(9.2, 0.12, 1.9, L.mat("#d9cdbb", 0.1, 0.5), 0, 1.26, -3)
	_person = People.build_folk({"skin": b.npc.skin, "shirt": b.npc.shirt, "hair": b.npc.hair, "pants": "#27324d", "detail": 2})
	_add(_person, 0, 0, -5.4)
	_person.rotation.y = PI
	_solids.append([0.0, -5.4, 1.0, 1.0])
	for side in [-1.0, 1.0]:  # pot plants in the back corners
		var x: float = side * (rw / 2 - 1.8)
		var z := -rd / 2 + 1.8
		_block(1.1, 0.9, 1.1, L.mat("#8a5a2b"), x, 0.45, z)
		_add(L.node(L.icosahedron(1.1), L.mat("#438e79")), x, 1.7, z)
		_solids.append([x, z, 0.7, 0.7])
	var shelf := ["#e26d5c", "#5c9ee2", "#e2c35c", "#7fcf8a", "#b07fd6", "#ef8fb3"]
	for i in 6:
		_block(1.6, 0.9, 0.5, L.mat(shelf[i]), -9 + i * 3.6, 3.3 + (i % 2) * 1.4, -rd / 2 + 0.3)
	match b.type:
		"cafe":
			for t in [[-8.0, 3.0], [8.0, 3.0], [-8.0, -6.0]]:
				_round(1.2, 1.2, 0.15, 16, wood, t[0], 1.2, t[1])
				_round(0.18, 0.25, 1.2, 10, dark, t[0], 0.6, t[1])
				_solids.append([t[0], t[1], 1.5, 1.5])
				for dx in [-1.9, 1.9]:
					_block(0.9, 0.8, 0.9, L.mat("#c9473f"), t[0] + dx, 0.4, t[1])
			_block(1.6, 1.4, 1, dark, -3, 1.9, -3.2)
			_block(0.4, 0.3, 0.1, L.mat("#ff5d5d"), -3, 2.2, -2.7)
		"missions":
			_block(11, 5.2, 0.3, L.mat("#6a4a2a"), 0, 4.8, -rd / 2 + 0.2)
			for i in 9:
				_block(1.7, 1.2, 0.1, L.mat(["#fff2a8", "#bfe9ff", "#ffc9d9"][i % 3]), -4.4 + (i % 3) * 4.4, 3.2 + (i / 3) * 1.5, -rd / 2 + 0.4)
			_block(6, 0.9, 2.6, wood, -8, 0.45, 3)
			_solids.append([-8.0, 3.0, 3.2, 1.5])
			_block(5.4, 0.05, 2, L.mat("#a8c7a0"), -8, 0.95, 3)
		"radio":
			_block(6, 1, 2, dark, -8, 0.5, -6)
			_solids.append([-8.0, -6.0, 3.2, 1.2])
			_block(1.8, 3.6, 1.6, L.mat("#1b1b22"), -11, 1.8, -3)
			_block(1.8, 3.6, 1.6, L.mat("#1b1b22"), 11, 1.8, -3)
			_block(2.6, 0.9, 0.12, L.mat("#ff3b4e"), 0, 6.4, -rd / 2 + 0.2)
			_sign("ON AIR", "", 3.6, 0.9, 0, 6.4, -rd / 2 + 0.4)
			_solids.append([-11.0, -3.0, 1.1, 1.0])
			_solids.append([11.0, -3.0, 1.1, 1.0])
		"home":
			_block(6, 1.1, 2.2, L.mat("#5c7fa8"), -7, 0.55, 4)
			_block(6, 1.5, 0.6, L.mat("#5c7fa8"), -7, 1.4, 5.0)
			_solids.append([-7.0, 4.2, 3.2, 1.4])
			_block(4.4, 2.4, 0.25, dark, 7.5, 2.2, -rd / 2 + 0.4)
			_block(5, 0.04, 4, L.mat("#b86b6b"), 0, 0.05, 4)
			_block(3.6, 4, 0.6, wood, -rw / 2 + 1, 2, -3)
			_solids.append([-rw / 2 + 1, -3.0, 1.9, 0.7])
		"cars":
			var spots := []
			for col in car_cols:
				for r in car_rows:
					spots.append([col, (r - (car_rows - 1) / 2.0) * 6.0])
			for i in Cars.CARS.size():
				var c: Dictionary = Cars.CARS[i]
				var x: float = spots[i][0]
				var z: float = spots[i][1]
				_round(2.6, 2.8, 0.4, 24, L.mat("#2a2f3d", 0.2, 0.6), x, 0.2, z)
				var model := Cars.build(c, false, 1)
				model.scale *= 0.62
				_add(model, x, 0.42, z)
				model.rotation.y = i * 1.1
				_sign(c.name, "★ " + g.commas(int(c.price)) if c.price else "Free", 5.4, 1.35, x, 4.6, z)
				_podiums.append({"x": x, "z": z, "car": model})
				_solids.append([x, z, 2.7, 2.7])

func _clear_room() -> void:
	if _room:
		_room.queue_free()
		_room = null
	_person = null
	_podiums = []
	_solids = []

func _flash() -> void:
	_fade.modulate.a = 1.0
	create_tween().tween_property(_fade, "modulate:a", 0.0, 0.6)

func enter(b: Dictionary) -> void:
	if active:
		return
	_build(b)
	active = true
	building = b
	_cool = 0.8
	_ret = {"x": b.door.x + b.nx * 2.6, "z": b.door.y + b.nz * 2.6, "h": atan2(-b.nx, -b.nz)}
	g.foot_pos = Vector3(IX, 0, IZ + rd / 2 - 3.2)
	g.foot_heading = 0.0
	g.walk_yaw = 0.0
	g.cam_orbit = 0.0
	g.cam_pitch = 0.0
	g.foot_jump = 0.0
	g.foot_vy = 0.0
	g.camera.position = Vector3(IX, 5, IZ + rd / 2 + 1)
	g.avatar.position = g.foot_pos
	g.avatar.rotation.y = 0.0
	close_talk()
	_flash()
	g.toast("🚪 " + str(b.name))
	g.sfx("boing")
	if mission.get("kind", "") == "drive" and is_same(mission.target, b):
		_mission_done()
	g.story.arrive(b)

func leave() -> void:
	if not active:
		return
	close_talk()
	if g.arena.on:
		g.arena.end()
	active = false
	_cool = 1.0
	_clear_room()
	g.foot_pos = Vector3(_ret.x, 0, _ret.z)
	g.foot_heading = _ret.h
	g.walk_yaw = _ret.h
	g.cam_orbit = 0.0
	g.avatar.position = g.foot_pos
	g.avatar.rotation.y = _ret.h
	g.camera.position = Vector3(_ret.x, 6, _ret.z)
	g.world.stream_world(_ret.x, _ret.z)
	_flash()

func blocked(x: float, z: float, r: float) -> bool:
	var lx := x - IX
	var lz := z - IZ
	if absf(lx) > rw / 2 - 1 - r * 0.3 or lz < -rd / 2 + 1 + r * 0.3 or lz > rd / 2 - 0.15:
		return true
	for o in _solids:
		if absf(lx - o[0]) < o[2] + r and absf(lz - o[1]) < o[3] + r:
			return true
	return false

# Keeps the camera inside the walls.
func inside(eye: Vector3) -> Vector3:
	return Vector3(clampf(eye.x, IX - rw / 2 + 1.5, IX + rw / 2 - 1.5), minf(eye.y, 8), clampf(eye.z, IZ - rd / 2 + 1.5, IZ + rd / 2 - 1.2))

func forget(b: Dictionary) -> void:
	if _door_near != null and is_same(_door_near, b):
		_door_near = null

func _check_doors(dt: float) -> void:
	if _cool > 0:
		_cool -= dt
	if active:
		if _cool <= 0 and g.foot_pos.z - IZ > rd / 2 - 1.7 and absf(g.foot_pos.x - IX) < 2.5:
			leave()
		return
	var best = null
	var bd := 36.0
	for b in g.world.buildings:
		var dx: float = g.foot_pos.x - b.door.x
		var dz: float = g.foot_pos.z - b.door.y
		var d := dx * dx + dz * dz
		if d < bd:
			bd = d
			best = b
	_door_near = best
	if best != null and bd < 3.6 and _cool <= 0 and not g.hud.map_open:
		enter(best)

# ---------------------------------------------------------------- talking
func _options(b: Dictionary) -> Array:
	var o := []
	var star: Array = g.story.option(b)
	if not star.is_empty():
		o.append(star)
	if b.type == "missions":
		o.append(["Mission status" if not mission.is_empty() else "Give me a mission", func() -> void: _mission_talk()])
		if not mission.is_empty():
			o.append(["Cancel my mission", func() -> void:
				mission = {}
				_hide_beacon()
				_say("No problem. Come back when you want another one.")])
	if b.type == "cafe":
		o.append(["A free energy drink", func() -> void:
			if g.boost_energy >= 99:
				_say("You look fully charged already!")
			elif g.time - _drink_at < 45:
				_say("One a minute, friend. Come back soon!")
			else:
				_drink_at = g.time
				g.boost_energy = 100
				g.sfx("ring")
				_say("Here you go, on the house. Boost refilled!")])
	if b.type == "cars":
		o.append(["Show me the cars", func() -> void:
			close_talk()
			g.open_garage()])
	if b.type == "radio":
		o.append(["Play the next song", func() -> void:
			g.sound.step(1)
			_say("Spinning the next track for you!")])
	o.append(["Say hello", func() -> void: _say(_line(HELLOS))])
	o.append(["Any tips?", func() -> void: _say(_line(TIPS))])
	o.append(["Bye!", func() -> void: close_talk()])
	return o

func _line(lines: Array) -> String:
	_talk_count += 1
	return lines[(int(building.seed) + _talk_count) % lines.size()]

# After a story line: the choices change, and the person says what comes next.
func reopen(text: String) -> void:
	_talk_opts = _options(building)
	_talk_sel = 0
	_say(text)

func _say(text: String) -> void:
	_talk_text = text
	_draw_talk()

func _open_talk() -> void:
	talking = true
	_talk_sel = 0
	_talk_opts = _options(building)
	var b := building
	_say({"cafe": "Welcome to %s! I'm %s." % [b.name, b.npc.name], "missions": "I'm %s. I hand out missions around the city. Interested?" % b.npc.name,
		"radio": "%s! I'm %s. What can I do for you?" % [b.name, b.npc.name], "cars": "Welcome to %s! I'm %s. Take a look at the cars on the floor." % [b.name, b.npc.name],
		"home": "Oh! Hi, I'm %s. This is my place. Nice to meet you!" % b.npc.name}[b.type])
	_box.visible = true

func _draw_talk() -> void:
	if not talking:
		return
	_who.text = "%s · %s" % [building.npc.name, building.name]
	_says.text = _talk_text
	for child in _choices.get_children():
		child.queue_free()
	for i in _talk_opts.size():
		var b := Button.new()
		b.text = "%d. %s" % [i + 1, _talk_opts[i][0]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", Hud.font(500))
		b.add_theme_font_size_override("font_size", 14)
		var look := Hud.box(Color("#2a4a5e") if i == _talk_sel else Color("#16303f"), 9, Color("#ffd16d") if i == _talk_sel else Color("#4a6b7e"), 10, 7)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, look)
		b.pressed.connect(func() -> void:
			_talk_sel = i
			_choose())
		_choices.add_child(b)
	_box.reset_size()

func _choose() -> void:
	if _talk_sel < _talk_opts.size():
		_talk_opts[_talk_sel][1].call()
	if talking:
		_draw_talk()

func close_talk() -> void:
	talking = false
	_box.visible = false

# Keys and pad buttons pressed during a conversation belong to the conversation, not to the walker.
func talk_input() -> void:
	if not talking:
		return
	var n := _talk_opts.size()
	for i in n:
		if g.pressed.has(str(i + 1)):
			_talk_sel = i
			_choose()
			return
	var step := 0
	if g.pressed.has("arrowdown") or g.button_pressed.has(13):
		step = 1
	elif g.pressed.has("arrowup") or g.button_pressed.has(12):
		step = -1
	if step:
		_talk_sel = posmod(_talk_sel + step, n)
		_draw_talk()
	var choose: bool = g.pressed.has("enter") or g.pressed.has("space") or g.pressed.has("e") or g.button_pressed.has(0) or g.button_pressed.has(3)
	var close: bool = g.pressed.has("escape") or g.button_pressed.has(1)
	for k in ["arrowup", "arrowdown", "enter", "space", "e", "escape"]:
		g.pressed.erase(k)
		g.keys.erase(k)
	for k in [0, 1, 3, 12, 13]:
		g.button_pressed.erase(k)
	if close:
		close_talk()
	elif choose:
		_choose()

func interact() -> void:
	if talking:
		_choose()
		return
	if not active or building.type == "arena":
		return
	var p := Vector2(g.foot_pos.x - IX, g.foot_pos.z - IZ)
	if _at_podium(p):
		g.open_garage()
		return
	if p.distance_to(Vector2(0, -5.4)) < TALK_RANGE:
		_open_talk()

func _at_podium(p: Vector2) -> bool:
	if building.get("type", "") != "cars":
		return false
	for m in _podiums:
		if p.distance_to(Vector2(m.x, m.z)) < 4:
			return true
	return false

# ---------------------------------------------------------------- missions from the Mission Office
func _hide_beacon() -> void:
	if _beacon:
		_beacon.visible = false

func _mission_talk() -> void:
	if not mission.is_empty():
		_say("You are on a mission already: %s (%s)." % [mission.text, _progress()])
		return
	var left := 0
	for p in g.fun.pickups:
		if not p.collected:
			left += 1
	var kinds := KINDS.filter(func(k: String) -> bool: return k != "orbs" or left >= 6)
	match kinds.pick_random():
		"orbs":
			mission = {"kind": "orbs", "text": "Collect 6 energy orbs", "goal": 6, "base": g.orbs_got, "reward": 3000}
		"smash":
			mission = {"kind": "smash", "text": "Smash 25 cones, crates, barrels or pins", "goal": 25, "base": g.fun.smash_total, "reward": 3500}
		"air":
			mission = {"kind": "air", "text": "Land a jump of 2.2 seconds or more", "goal": 1, "reward": 4000}
		"spin":
			mission = {"kind": "spin", "text": "Land a full 360° spin", "goal": 1, "reward": 4500}
		"rings":
			mission = {"kind": "rings", "text": "Fly or drive through 8 golden rings", "goal": 8, "base": g.fun.ring_total, "reward": 5000}
		"drive":
			var others: Array = g.world.buildings.filter(func(x: Dictionary) -> bool: return not is_same(x, building) and x.type != "home" and not x.chunk)
			var t: Dictionary = others.pick_random()
			mission = {"kind": "drive", "text": "Deliver a package to %s (walk in through its door)" % t.name, "goal": 1, "reward": 6000, "target": t, "deadline": g.time + 100}
			if _beacon == null:
				_beacon = L.node(L.cyl(0.7, 0.7, 70, 12, true), L.basic("#ffd34d", 0.35, false, true, false, false))
				_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(_beacon)
			_beacon.position = Vector3(t.door.x + t.nx * 1.5, 35, t.door.y + t.nz * 1.5)
			_beacon.visible = true
	_say("Your mission: %s. Reward: ★ %s.%s" % [mission.text, g.commas(mission.reward), " You have 100 seconds." if mission.has("deadline") else ""])
	g.toast("🎯 New mission!")

func _have() -> int:
	match mission.kind:
		"orbs":
			return g.orbs_got
		"smash":
			return g.fun.smash_total
		"rings":
			return g.fun.ring_total
	return -1

func _progress() -> String:
	var v := _have()
	return "in progress" if v < 0 else "%d/%d" % [mini(v - mission.base, mission.goal), mission.goal]

func _mission_done() -> void:
	if mission.is_empty():
		return
	var reward: int = mission.reward
	mission = {}
	_hide_beacon()
	g.fun.add_stunt(reward, "MISSION COMPLETE")
	g.fun.burst(g.foot_pos.x, 3, g.foot_pos.z, "confetti", 60, 12)
	g.sfx("combo")
	g.rumble(150, 0.25)
	g.toast("🎯 Mission complete!")

func mission_event(kind: String, air: float, spins: int) -> void:
	if mission.get("kind", "") != kind:
		return
	if (kind == "air" and air >= 2.2) or (kind == "spin" and spins >= 1):
		_mission_done()

func _update_mission() -> void:
	if mission.is_empty():
		g.hud.mission("")
		return
	if mission.has("deadline") and g.time > mission.deadline:
		mission = {}
		_hide_beacon()
		g.toast("⏱ Mission failed: time ran out")
		return
	if _have() >= 0 and _have() - mission.base >= mission.goal:
		_mission_done()
		return
	var text: String = mission.text
	if text.length() > 34:
		text = text.left(32) + "…"
	var clock := ""
	if mission.has("deadline"):
		var left := maxi(0, ceili(mission.deadline - g.time))
		clock = " · %d:%02d" % [left / 60, left % 60]
	g.hud.mission("🎯 %s %s%s" % [text, _progress(), clock])
	if _beacon and _beacon.visible:
		_beacon.rotation.y += 0.02

# ---------------------------------------------------------------- every frame
func update(dt: float) -> void:
	if g.on_foot():
		_check_doors(dt)
	elif _cool > 0:
		_cool -= dt
	_update_mission()
	var text := ""
	var can_tap := false
	if active:
		var p := Vector2(g.foot_pos.x - IX, g.foot_pos.z - IZ)
		if _person:
			var rig: Dictionary = _person.get_meta("rig")
			_person.rotation.y = atan2(p.x, p.y + 5.4) + PI
			rig.body.position.y = sin(g.time * 2) * 0.02
			rig.arms[1].shoulder.rotation.z = -0.5 + sin(g.time * 5) * 0.25 if talking else 0.0
			rig.head.rotation.z = sin(g.time * 1.3) * 0.04
		for m in _podiums:
			m.car.rotation.y += dt * 0.5
		if not talking and building.type != "arena":
			if _at_podium(p):
				text = "E / △  Browse the cars"
			elif p.distance_to(Vector2(0, -5.4)) < TALK_RANGE:
				text = "E / △  Talk to " + str(building.npc.name)
		can_tap = text != ""
	else:
		if talking:
			close_talk()
		if g.on_foot() and _door_near != null and Vector2(g.foot_pos.x - _door_near.door.x, g.foot_pos.z - _door_near.door.y).length() < 6:
			text = "🚪 %s: walk into the door" % _door_near.name
		elif g.on_foot():
			var craft: Dictionary = g.air.nearest(g.foot_pos.x, g.foot_pos.z)
			if not craft.is_empty():
				text = "✈ E / △  Fly the " + ("plane" if craft.type == "plane" else "helicopter")
	_hint.visible = text != ""
	_hint.disabled = not can_tap
	if _hint.text != text:
		_hint.text = text
		_hint.reset_size()
