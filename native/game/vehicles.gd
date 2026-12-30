extends Node3D
# Airplanes, helicopters, the flying car and the speedboat a car turns into on water.

const L = preload("res://game/lib.gd")

var g
var fleet: Array = []  # aircraft that were flown, or are parked for keeps: {type, model, keep}
var on := false
var type := ""
var model: Node3D = null
var entry: Dictionary = {}
var saved: Dictionary = {}
var throttle := 0.0
var pitch := 0.0
var roll := 0.0
var vy := 0.0
var assist := false
var boosting := false
var hud_text := ""

var boating := false
var boat_slip := 0.0
var boat_cool := 0.0
var _boat_told := false
var _wake_t := 0.0
var _wakes: Array = []
var _wake_next := 0
var boat_hull: Node3D
var thrusters: Node3D
var shadow: MeshInstance3D
var head_light: SpotLight3D
var _beam: Node3D
var _pool: MeshInstance3D
var _glow: MeshInstance3D

func setup() -> void:
	boat_hull = make_boat_hull(g.car.get_meta("paint"))
	boat_hull.visible = false
	g.car.add_child(boat_hull)
	thrusters = Node3D.new()
	for x in [-1.94, 1.94]:
		for z in [-2.22, 2.22]:
			thrusters.add_child(L.node(L.cyl(0.7, 0.9, 0.2, 14), L.basic("#43ffe6"), Vector3(x, 0.35, z)))
	thrusters.visible = false
	g.car.add_child(thrusters)
	shadow = L.node(L.circle(1, 20), L.basic(Color.BLACK, 0.3), Vector3.ZERO)
	shadow.material_override = shadow.material_override.duplicate()
	shadow.rotation.x = -PI / 2
	shadow.visible = false
	add_child(shadow)
	for i in 40:
		var m := L.node(L.circle(1, 16), L.basic(Color.WHITE, 0.0).duplicate())
		m.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.rotation.x = -PI / 2
		m.visible = false
		add_child(m)
		_wakes.append({"node": m, "life": 0.0, "max": 1.0, "size": 1.0})
	head_light = SpotLight3D.new()
	head_light.light_color = Color("#fff1cc")
	head_light.light_energy = 45
	head_light.spot_range = 45
	head_light.spot_angle = 36
	head_light.spot_attenuation = 1.5
	head_light.position = Vector3(0, 1.65, -3.2)
	head_light.rotation.x = atan2(-1.15, 13.8)
	g.car.add_child(head_light)
	_make_beam()
	# a helicopter waiting in the open plaza near the start
	add_child(_helipad(60, -60))
	park_heli()

func park_heli() -> void:
	var hm := make_heli("#d62828")
	hm.position = Vector3(60, 0, -60)
	hm.rotation.y = PI
	add_child(hm)
	fleet.append({"type": "heli", "model": hm, "keep": true})

func make_boat_hull(paint: Material) -> Node3D:
	var hull := Node3D.new()
	var white := L.mat("#e9f2f7", 0.3, 0.35)
	var add := func(x: float, y: float, z: float, w: float, h: float, d: float, m: Material, ry := 0.0) -> void:
		var me := L.box(w, h, d, m, x, y, z)
		me.rotation.y = ry
		hull.add_child(me)
	add.call(0, 0.34, 0.4, 3.9, 0.8, 8, white)
	add.call(0, 0.3, -4.1, 2.75, 0.8, 2.75, white, PI / 4)
	add.call(0, 0.55, 0.4, 4, 0.2, 8.1, paint)
	add.call(0, 0.5, 4.1, 0.6, 1.3, 0.6, g.world.M.dark)
	add.call(0, 1.1, -4.9, 0.08, 0.9, 0.08, g.world.M.dark)
	return hull

# ---------------------------------------------------------------- water
func _spawn_wake(x: float, z: float, size: float, life: float) -> void:
	var w: Dictionary = _wakes[_wake_next]
	_wake_next = (_wake_next + 1) % _wakes.size()
	w.life = life
	w.max = life
	w.size = size
	w.node.position = Vector3(x, -0.3, z)
	w.node.visible = true

func set_boating(v: bool) -> void:
	if v == boating:
		return
	boating = v
	boat_cool = 0.6
	g.cars_wheels_visible(not v)
	boat_hull.visible = v
	if v:
		g.fun.burst(g.car_pos.x, 0.6, g.car_pos.z, "#cfefff", 36, 9)
		g.sfx("splash")
		g.rumble(120, 0.22)
		g.toast("🚤 Speedboat mode" if _boat_told else "🚤 Splash! Your car turned into a speedboat. Drive back to a beach to get out.")
		_boat_told = true
	else:
		boat_slip = 0
		g.car.rotation.z = 0
		g.toast("🚗 Back on land")

func update_water(dt: float) -> void:
	for w in _wakes:
		if w.life <= 0:
			continue
		w.life -= dt
		var k: float = 1 - w.life / w.max
		if w.life <= 0:
			w.node.visible = false
			continue
		w.node.scale = Vector3.ONE * w.size * (1 + k * 2.6)
		w.node.material_override.albedo_color.a = 0.5 * (1 - k)

func boat_wake(dt: float) -> void:
	_wake_t -= dt
	var sp: float = absf(g.speed)
	if sp > 4 and _wake_t <= 0:
		_wake_t = maxf(0.05, 0.5 / sp * 6)
		_spawn_wake(g.car_pos.x + sin(g.heading) * 3.9, g.car_pos.z + cos(g.heading) * 3.9, 1.6 + sp * 0.03, 1.5)
		if sp > 18:
			g.fun.burst(g.car_pos.x - sin(g.heading) * 4.6, 0.5, g.car_pos.z - cos(g.heading) * 4.6, "#dff6ff", 3, 5)

func swim_wake(dt: float) -> void:
	_wake_t -= dt
	if _wake_t <= 0:
		_wake_t = 0.35
		_spawn_wake(g.foot_pos.x, g.foot_pos.z, 0.8, 1.1)

# ---------------------------------------------------------------- the aircraft themselves
func _detail(n: Node3D, kind: String) -> void:
	var seat := L.mat("#2b3544", 0.3, 0.8)
	var panel := L.mat("#10151d", 0.3, 0.6)
	var skin := L.mat("#d9a584", 0.4, 0.7)
	var shirt := L.mat("#2f6fb5", 0.5, 0.5)
	var pl := kind == "plane"
	var sy := 3.35 if pl else 1.85
	var sz := -1.0 if pl else -3.1
	var xs := 0.45 if pl else 0.65
	for sx in [-1.0, 1.0]:
		n.add_child(L.box(0.7, 0.3, 0.7, seat, sx * xs, sy, sz))
		n.add_child(L.box(0.7, 0.85, 0.14, seat, sx * xs, sy + 0.5, sz + 0.4))
	n.add_child(L.box(1.8 if pl else 2.4, 0.45, 0.5, panel, 0, 3.4 if pl else 2.05, -2.5 if pl else -3.95))
	var scr := Node3D.new()
	scr.position = Vector3(0, 3.66 if pl else 2.32, -2.2 if pl else -3.66)
	scr.rotation.x = -0.45
	scr.add_child(L.node(L.quad(0.9, 0.34), L.basic("#06242c")))
	var text := Label3D.new()
	text.font_size = 40
	text.pixel_size = 0.0022
	text.modulate = Color("#43ffe6")
	text.outline_size = 0
	text.position.z = 0.005
	scr.add_child(text)
	n.add_child(scr)
	n.set_meta("screen", text)
	n.set_meta("screen_t", 0.0)
	if pl:
		for sx in [-1.0, 1.0]:
			var column := L.node(L.cyl(0.03, 0.03, 0.5, 6), panel, Vector3(sx * xs, 3.3, -1.85))
			column.rotation.x = 0.9
			n.add_child(column)
			n.add_child(L.box(0.38, 0.05, 0.05, panel, sx * xs, 3.52, -1.68))
	var pilot := Node3D.new()
	pilot.position = Vector3(-xs, sy, sz)
	pilot.add_child(L.box(0.42, 0.55, 0.26, shirt, 0, 0.42, 0.06))
	pilot.add_child(L.node(L.sphere(0.17, 10, 8), skin, Vector3(0, 0.86, 0.02)))
	pilot.add_child(L.box(0.36, 0.08, 0.3, L.mat("#1b1b22", 0.6, 0.4), 0, 0.98, 0.02))
	n.add_child(pilot)
	n.set_meta("pilot", pilot)
	var jets := []
	var flame := L.basic("#ffae3a")
	var core := L.basic("#fff2b8")
	var spots: Array = [[0, 2.1, 5.6, 3.6]] if pl else [[0, 2.8, 8.8, 2.8], [-1.0, 2.3, 2.5, 2.2], [1.0, 2.3, 2.5, 2.2]]
	for s in spots:
		var o := Node3D.new()
		o.add_child(L.node(L.cone(0.5, s[3], 8), flame))
		o.add_child(L.node(L.cone(0.26, s[3] * 0.7, 8), core))
		o.rotation.x = PI / 2
		o.position = Vector3(s[0], s[1], s[2] + s[3] / 2)
		o.visible = false
		n.add_child(o)
		jets.append(o)
	n.set_meta("jets", jets)
	var nav := {"l": L.basic("#ff2a2a").duplicate(), "r": L.basic("#25ff6a").duplicate(), "w": L.basic("#ffffff"), "b": L.basic("#ff3030").duplicate(), "land": L.basic("#fff2b8").duplicate()}
	n.set_meta("nav", nav)
	if pl:
		for s in [[0.45, 0.3, 0.5, "l", -10.6, 2.25, -0.5], [0.45, 0.3, 0.5, "r", 10.6, 2.25, -0.5], [0.3, 0.3, 0.3, "w", 0, 5.95, 5.1], [0.34, 0.26, 0.34, "b", 0, 3.3, 3.2], [0.5, 0.3, 0.3, "land", -3, 2.0, -2.3], [0.5, 0.3, 0.3, "land", 3, 2.0, -2.3]]:
			n.add_child(L.box(s[0], s[1], s[2], nav[s[3]], s[4], s[5], s[6]))
	else:
		for s in [[0.3, 0.3, 0.4, "l", -1.6, 2.3, -0.3], [0.3, 0.3, 0.4, "r", 1.6, 2.3, -0.3], [0.3, 0.3, 0.3, "w", 0, 5.1, 8.6], [0.34, 0.26, 0.34, "b", 0, 4.35, -0.2], [0.6, 0.3, 0.3, "land", 0, 1.1, -4.2]]:
			n.add_child(L.box(s[0], s[1], s[2], nav[s[3]], s[4], s[5], s[6]))

func _glass() -> StandardMaterial3D:
	var m := L.own("#9ad8f0", 0.3, 0.15)
	m.albedo_color.a = 0.34
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func make_plane(hex: String) -> Node3D:
	var n := Node3D.new()
	var c := L.mat(hex, 0.1, 0.5)
	var dark := L.mat("#1a2230", 0.3, 0.6)
	var white := L.mat("#f4f6f8", 0.1, 0.5)
	var add := func(w: float, h: float, d: float, m: Material, x: float, y: float, z: float) -> void:
		n.add_child(L.box(w, h, d, m, x, y, z))
	add.call(2.2, 2.2, 10.6, white, 0, 2.1, 0.2)
	add.call(1.9, 1.9, 1.7, c, 0, 2.1, -5.6)
	add.call(1.9, 1.5, 2.6, _glass(), 0, 3.65, -1.5)
	add.call(21, 0.36, 3.4, white, 0, 2.1, -0.5)
	add.call(1.4, 0.4, 3.4, c, -10, 2.1, -0.5)
	add.call(1.4, 0.4, 3.4, c, 10, 2.1, -0.5)
	add.call(0.32, 3.2, 2.4, c, 0, 4.2, 4.8)
	add.call(7.4, 0.3, 2, white, 0, 2.6, 5.1)
	add.call(2.3, 0.3, 10.2, c, 0, 2.1, 0.2)
	for x in [-1.7, 1.7]:
		add.call(0.18, 1.2, 0.18, dark, x, 1.0, -0.7)
		var w := L.node(L.cyl(0.55, 0.55, 0.35, 12), dark, Vector3(x, 0.55, -0.7))
		w.rotation.z = PI / 2
		n.add_child(w)
	add.call(0.16, 1.1, 0.16, dark, 0, 1.0, -4)
	var nose := L.node(L.cyl(0.45, 0.45, 0.3, 12), dark, Vector3(0, 0.5, -4))
	nose.rotation.z = PI / 2
	n.add_child(nose)
	var prop := Node3D.new()
	prop.position = Vector3(0, 2.1, -6.55)
	prop.add_child(L.box(0.28, 5.4, 0.3, dark))
	prop.add_child(L.box(0.5, 0.5, 0.5, c))
	n.add_child(prop)
	n.set_meta("prop", prop)
	_detail(n, "plane")
	return n

func make_heli(hex: String) -> Node3D:
	var n := Node3D.new()
	var c := L.mat(hex, 0.2, 0.45)
	var dark := L.mat("#1a2230", 0.3, 0.6)
	var add := func(w: float, h: float, d: float, m: Material, x: float, y: float, z: float) -> void:
		n.add_child(L.box(w, h, d, m, x, y, z))
	add.call(3.1, 2.7, 5.2, c, 0, 2.2, -0.2)
	add.call(2.8, 2, 2.3, _glass(), 0, 2.4, -3)
	add.call(0.9, 0.9, 6.6, c, 0, 2.8, 5.4)
	add.call(0.25, 2.4, 1.5, dark, 0, 3.8, 8.4)
	add.call(0.4, 1, 0.4, dark, 0, 4.0, -0.2)
	for x in [-1.4, 1.4]:
		add.call(0.2, 0.2, 5.8, dark, x, 0.35, -0.3)
		add.call(0.2, 0.9, 0.2, dark, x, 0.85, -1.7)
		add.call(0.2, 0.9, 0.2, dark, x, 0.85, 1.4)
	var rotor := Node3D.new()
	rotor.position = Vector3(0, 4.6, -0.2)
	rotor.add_child(L.box(15.5, 0.12, 0.6, dark))
	rotor.add_child(L.box(0.6, 0.12, 15.5, dark))
	n.add_child(rotor)
	n.set_meta("rotor", rotor)
	var tail := Node3D.new()
	tail.position = Vector3(0.7, 3.8, 8.4)
	tail.add_child(L.box(0.12, 2.4, 0.3, dark))
	tail.add_child(L.box(0.12, 0.3, 2.4, dark))
	n.add_child(tail)
	n.set_meta("tail", tail)
	_detail(n, "heli")
	return n

func _helipad(x: float, z: float) -> Node3D:
	var n := Node3D.new()
	var pad := L.node(L.circle(10, 28), L.mat("#38444f", 0, 0.9), Vector3(0, 0.05, 0))
	pad.rotation.x = -PI / 2
	n.add_child(pad)
	var r := L.node(L.ring(8.2, 9.1, 32), L.basic("#ffd34d"), Vector3(0, 0.07, 0))
	r.rotation.x = -PI / 2
	n.add_child(r)
	var white := L.basic("#ffffff")
	for s in [[0.9, 6.0, -2.0], [0.9, 6.0, 2.0], [4.0, 0.9, 0.0]]:
		n.add_child(L.box(s[0], 0.06, s[1], white, s[2], 0.08, 0))
	n.position = Vector3(x, 0, z)
	return n

func helipad(x: float, z: float) -> Node3D:
	return _helipad(x, z)

# ---------------------------------------------------------------- getting in and out
func _all() -> Array:
	var out := fleet.duplicate()
	out.append_array(g.world.parked_aircraft())
	return out

func nearest(x: float, z: float, maxd := 11.0) -> Dictionary:
	var best := {}
	var bd := maxd
	for a in _all():
		if is_same(a, entry):
			continue
		var d := Vector2(a.model.position.x - x, a.model.position.z - z).length()
		if d < bd:
			bd = d
			best = a
	return best

func board(a: Dictionary) -> void:
	if a.has("chunk"):
		g.world.take_aircraft(a)
		a.model.reparent(self)
		a.erase("chunk")
	if not a in fleet:
		fleet.append(a)
	while fleet.size() > 8:
		var old = null
		for f in fleet:
			if not is_same(f, a) and not f.get("keep", false):
				old = f
				break
		if old == null:
			break
		old.model.queue_free()
		fleet.erase(old)
	on = true
	type = a.type
	model = a.model
	entry = a
	model.rotation_order = EULER_ORDER_YXZ
	saved = {"x": g.car_pos.x, "z": g.car_pos.z, "h": g.heading, "vis": g.car.visible}
	g.car.visible = false
	g.avatar.visible = false
	g.car_pos = Vector3(model.position.x, 0, model.position.z)
	g.heading = model.rotation.y
	g.car_y = 0.0
	g.car_vy = 0.0
	g.on_ground = true
	g.speed = 0.0
	g.cam_orbit = 0.0
	throttle = 0
	pitch = 0
	roll = 0
	vy = 0
	assist = false
	shadow.visible = true
	g.toast("✈ Plane: W/S throttle · A/D turn · Space nose up · Shift nose down. Take off at speed! B or R1 = boost" if type == "plane" else "🚁 Helicopter: Space up · Shift down · W/S fly · A/D turn · B or R1 = boost")

func _restore_car() -> void:
	if saved.is_empty():
		return
	g.car_pos = Vector3(saved.x, 0, saved.z)
	g.heading = saved.h
	g.car.visible = saved.vis
	g.car_y = 0.0
	g.car_vy = 0.0
	g.on_ground = true
	g.speed = 0.0
	g.car.position = Vector3(saved.x, 0.02, saved.z)
	g.car.rotation = Vector3(0, saved.h, 0)
	saved = {}

func _end_flight() -> void:
	on = false
	model = null
	entry = {}
	assist = false
	shadow.visible = false

func _foot_out(x: float, z: float) -> void:
	g.avatar.visible = true
	g.foot_pos = Vector3(x, 0, z)
	g.foot_heading = g.heading
	g.walk_yaw = g.heading
	g.cam_orbit = 0.0
	g.foot_jump = 0.0
	g.foot_vy = 0.0
	g.avatar.position = Vector3(x, 0, z)
	g.avatar.rotation.y = g.heading

func leave() -> void:
	if g.car_y > 1.2:
		g.toast("Land first!")
		return
	if absf(g.speed) > 14:
		g.toast("Slow down first")
		return
	var side := 8.0 if type == "plane" else 5.0
	model.position = Vector3(g.car_pos.x, 0, g.car_pos.z)
	model.rotation = Vector3(0, g.heading, 0)
	var x: float = g.car_pos.x + cos(g.heading) * side
	var z: float = g.car_pos.z - sin(g.heading) * side
	if g.hit_obstacle(x, z, 0.5):
		x = g.car_pos.x
		z = g.car_pos.z
	_foot_out(x, z)
	var nm := "plane" if type == "plane" else "helicopter"
	_restore_car()
	_end_flight()
	g.toast("You left the %s. It will wait here." % nm)

func start_flycar() -> void:
	on = true
	type = "flycar"
	model = g.car
	entry = {}
	saved = {}
	pitch = 0
	roll = 0
	vy = 7
	assist = false
	g.car_y = 0.3
	g.on_ground = false
	g.car_vy = 0.0
	g.cars_wheels_visible(false)
	thrusters.visible = true
	shadow.visible = true
	g.sfx("launch")
	g.fun.burst(g.car_pos.x, 0.5, g.car_pos.z, "#43ffe6", 30, 8)
	g.rumble(120, 0.25)
	g.toast("🛸 Flying! Space up · Shift down · B or R1 boost · F or □ to land")

func stop_flycar() -> void:
	on = false
	model = null
	assist = false
	thrusters.visible = false
	g.cars_wheels_visible(not boating)
	g.car_y = 0.0
	g.car_vy = 0.0
	g.on_ground = true
	g.car.rotation.x = 0
	g.car.rotation.z = 0
	shadow.visible = false

func crash(msg := "💥 CRASH!") -> void:
	g.fun.burst(g.car_pos.x, g.car_y + 1.5, g.car_pos.z, "#ff8a2a", 70, 14)
	g.fun.burst(g.car_pos.x, g.car_y + 1.5, g.car_pos.z, "#ffd34d", 40, 10)
	g.sfx("boom")
	g.rumble(300, 0.6)
	g.flash_light(Color8(255, 90, 0), 500)
	g.toast(msg)
	if type == "flycar":
		stop_flycar()
		g.speed = 0.0
		return
	var m := model
	fleet.erase(entry)
	m.queue_free()
	var q: Vector2 = g.free_spot(g.car_pos.x, g.car_pos.z, 1, 0.0)
	_foot_out(q.x, q.y)
	_restore_car()
	_end_flight()

func fly(dt: float, turn: float, forward: float, backward: float, thr_up: float, thr_down: float, climb: float) -> void:
	var alt: float = g.car_y
	var speed: float = g.speed
	if type == "plane":
		var bo := boosting
		var max_v := 96.0 * (1.6 if bo else 1.0)
		var stall := 32.0
		var grounded := alt <= 0.02
		throttle = clampf(throttle + (thr_up - thr_down) * dt * 0.5, 0, 1)
		var target := (maxf(throttle, 0.8) if bo else throttle) * max_v
		if not grounded:
			target *= 1 - maxf(0, pitch) * 0.5 + maxf(0, -pitch) * 0.35
		speed += (target - speed) * minf(1, dt * ((0.45 if bo else 0.12) if target > speed else 0.3))
		if grounded and thr_down > 0.5:
			speed = maxf(0, speed - 26 * dt)
		var pin := clampf(climb, -1, 1)
		pitch += (((0.2 if speed > stall and pin > 0.2 else 0.0) if grounded else pin * 0.5) - pitch) * minf(1, dt * (3.0 if grounded else 1.8))
		if grounded:
			g.heading -= turn * dt * minf(1, speed / 9) * 0.8
			roll += (0 - roll) * minf(1, dt * 6)
			if speed > stall and pin > 0.2:
				vy = 7
				alt = 0.2
				g.sfx("launch")
				g.toast("🛫 Takeoff!")
			else:
				speed *= maxf(0, 1 - dt * 0.04)
		if alt > 0.02 or vy > 0:
			var vy_to := sin(pitch) * speed * 0.62 - maxf(0, stall - speed) * 0.3
			vy += (vy_to - vy) * minf(1, dt * 2.5)
			roll += (turn * 0.9 - roll) * minf(1, dt * 3)
			g.heading -= roll * dt * (1.0 if speed > 12 else speed / 12) * 0.75
			alt += vy * dt
			if alt <= 0:
				var wet: bool = g.world.water_at(g.car_pos.x, g.car_pos.z)
				if wet or vy < -17 or absf(roll) > 0.55 or pitch < -0.4:
					crash("🌊 Splash! The plane sank." if wet else "💥 Crash landing!")
					return
				alt = 0
				vy = 0
				roll = 0
				g.toast("🛬 Landed")
				g.sfx("land")
				g.fun.burst(g.car_pos.x, 0.3, g.car_pos.z, "#d8c79b", 14, 6)
		alt = minf(alt, 3000)
	else:  # helicopter and flying car
		var fc := type == "flycar"
		var bo := boosting
		var top: float = (g.car_stats.boost if bo else g.car_stats.top) * 0.9 if fc else (85.0 if bo else 52.0)
		var helping := fc and assist
		var cl := -1.0 if helping else climb
		var fwd := maxf(forward, 0.9) if bo else forward
		vy += (cl * (15 if fc else 13) - vy) * minf(1, dt * 2.2)
		alt += vy * dt
		var target := fwd * top - backward * (18 if fc else 16)
		speed += (target - speed) * minf(1, dt * (1.4 if fc else 1.1) * (2.4 if bo else 1.0))
		g.heading -= turn * dt * (1.5 if fc else 1.35) * (1.0 if alt > 0.3 else minf(1, absf(speed) / 8))
		pitch += ((-speed / top * 0.35) - pitch) * minf(1, dt * 3)
		roll += (turn * 0.3 * minf(1, absf(speed) / 20 + 0.3) - roll) * minf(1, dt * 3)
		if alt <= 0:
			if vy < -16:
				crash("💥 Hard landing!" if fc else "💥 The helicopter crashed!")
				return
			alt = 0
			if vy < 0:
				vy = 0
			speed *= maxf(0, 1 - dt * (0.25 if fc else 2.2))
			if helping:
				g.car_y = 0.0
				g.speed = speed
				g.toast("Landed")
				stop_flycar()
				return
		alt = minf(alt, 1500 if fc else 2000)
	g.car_y = alt
	g.on_ground = alt <= 0.03
	var off: Vector2 = g.world.slide_off_mountains(g.car_pos.x, g.car_pos.z, 3.4 if type == "plane" else 2.4, alt)
	if off != Vector2(g.car_pos.x, g.car_pos.z):
		g.car_pos.x = off.x
		g.car_pos.z = off.y
		if vy < -16 or (type == "plane" and absf(speed) > 16):
			crash("💥 You hit a mountain!")
			return
	var step := speed * dt * cos(pitch)
	var nx: float = g.car_pos.x - sin(g.heading) * step
	var nz: float = g.car_pos.z - cos(g.heading) * step
	g.speed = speed
	if g.hit_obstacle(nx, nz, 3.4 if type == "plane" else 2.4, alt):
		if (type == "plane" and (alt > 0.5 or absf(speed) > 16)) or (type == "heli" and absf(speed) > 12):
			crash("💥 You hit something!")
			return
		g.speed = speed * -0.25
		g.sfx("bump")
	else:
		g.car_pos.x = nx
		g.car_pos.z = nz
	g.traveled += absf(g.speed) * dt
	if type == "flycar":
		g.car.position = Vector3(g.car_pos.x, alt + 0.02, g.car_pos.z)
		g.car.rotation = Vector3(pitch, g.heading, -roll)
	else:
		model.position = Vector3(g.car_pos.x, alt, g.car_pos.z)
		model.rotation = Vector3(pitch, g.heading, -roll)
	shadow.position = Vector3(g.car_pos.x, 0.07, g.car_pos.z)
	shadow.scale = Vector3.ONE * (8.0 if type == "plane" else 5.0) * (1 + alt * 0.012)
	shadow.material_override.albedo_color.a = maxf(0.05, 0.24 - alt * 0.003)

# ---------------------------------------------------------------- the headlight beam of an aircraft
func _make_beam() -> void:
	var glass := L.basic("#fff2c4", 0.17, true, true, false, false)
	_beam = Node3D.new()
	var cone := L.node(L.cone(1, 1, 20, true), glass, Vector3(0, 0, -0.5))
	cone.rotation.x = PI / 2
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.add_child(cone)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0, 0.55, 1])
	gradient.colors = PackedColorArray([Color.WHITE, Color("#b9b08c"), Color.BLACK])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1, 0.5)
	tex.width = 128
	tex.height = 128
	var pool := L.basic("#fff2c4", 0.95, true, true, false, false).duplicate()
	pool.albedo_texture = tex
	_pool = L.node(L.circle(1, 36), pool)
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow = L.node(L.sphere(0.45, 12, 8), L.basic("#fff2c4", 0.95, true, true, false, false))
	_beam.visible = false
	_pool.visible = false
	_glow.visible = false
	add_child(_beam)
	add_child(_pool)
	add_child(_glow)

func _update_beam() -> void:
	var lit: bool = on and type != "flycar" and g.headlights
	_beam.visible = lit
	_glow.visible = lit
	_pool.visible = lit and g.car_y < 260
	if not lit:
		return
	var fx: float = -sin(g.heading)
	var fz: float = -cos(g.heading)
	var pl := type == "plane"
	var nose := 6.8 if pl else 4.4
	var ly: float = g.car_y + (2.0 if pl else 1.1)
	var lx: float = g.car_pos.x + fx * nose
	var lz: float = g.car_pos.z + fz * nose
	var far: float = 24 + minf(g.car_y, 240) * 0.6
	var gx := lx + fx * far
	var gz := lz + fz * far
	var to := Vector3(gx - lx, 0.2 - ly, gz - lz)
	var length := minf(280, to.length())
	var r := 3 + length * 0.16
	_glow.position = Vector3(lx, ly, lz)
	_beam.transform = Transform3D(Basis.looking_at(to.normalized()) * Basis.from_scale(Vector3(r, r, length)), Vector3(lx, ly, lz))
	_pool.transform = Transform3D(Basis.from_euler(Vector3(-PI / 2, g.heading, 0)) * Basis.from_scale(Vector3(r * 1.15, r * 1.6, 1)), Vector3(gx, 0.2, gz))

func _spin(a: Dictionary, dt: float) -> void:
	var m: Node3D = a.model
	var flown := on and is_same(a, entry)
	if m.has_meta("nav"):
		var nav: Dictionary = m.get_meta("nav")
		var t := Time.get_ticks_msec() / 1000.0
		var flash := fmod(t, 1.5) < 0.11 or fmod(t + 0.3, 1.5) < 0.08
		nav.b.albedo_color = Color("#ff3030") if flash else Color("#3a0808")
		var lc := Color("#ff2a2a")
		var rc := Color("#25ff6a")
		if flown:
			var blink := int(t * 2.6) % 2 == 0
			if roll > 0.14:
				rc = Color("#ffb020") if blink else Color("#2a1a00")
			elif roll < -0.14:
				lc = Color("#ffb020") if blink else Color("#2a1a00")
		nav.l.albedo_color = lc
		nav.r.albedo_color = rc
		nav.land.albedo_color = Color("#fff2b8") if flown else Color("#6b6650")
		m.get_meta("pilot").visible = not (flown and g.cam_mode >= 2)
		var burn := flown and boosting
		for j in m.get_meta("jets"):
			j.visible = burn
			if burn:
				j.scale = Vector3(1, 0.8 + randf() * 0.6, 1)
		if flown:
			var st: float = m.get_meta("screen_t") - dt
			if st <= 0:
				st = 0.25
				m.get_meta("screen").text = "ALT %d m\nSPD %d mph\n%s" % [roundi(g.car_y), roundi(absf(g.speed) * 2.24), "BOOST!" if boosting else ("THR %d%%" % roundi(throttle * 100) if type == "plane" else "HOVER")]
			m.set_meta("screen_t", st)
	if m.has_meta("prop"):
		m.get_meta("prop").rotation.z += dt * (8 + throttle * 60 if flown else 1.2)
	if m.has_meta("rotor"):
		m.get_meta("rotor").rotation.y += dt * (26.0 if flown else 1.4)
		m.get_meta("tail").rotation.x += dt * (30.0 if flown else 1.4)

func update(dt: float) -> void:
	_update_beam()
	for a in _all():
		_spin(a, dt)
	if on:
		var name := "✈ PLANE" if type == "plane" else ("🚁 HELICOPTER" if type == "heli" else "🛸 SKY HOVER")
		hud_text = "%s  ·  ALT %d m" % [name, roundi(g.car_y)] + ("  ·  THROTTLE %d%%" % roundi(throttle * 100) if type == "plane" else "") + ("  ·  🔥 BOOST" if boosting else "")
	else:
		hud_text = ""
