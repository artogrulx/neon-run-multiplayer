extends Node3D
# Story mode (the same 22 chapters as the web game), taking cars off the street, the police and the races.

const L = preload("res://game/lib.gd")
const Cars = preload("res://game/cars.gd")
const People = preload("res://game/people.gd")

const CAST := {"cafe": ["Bean Cafe", "Ben"], "missions": ["Mission Office", "Marla"], "radio": ["Radio City", "Rio"], "cars": ["Apex Car Store", "Uma"]}
const RACE_PATH := [[0, 40], [0, -80], [40, -80], [40, 80], [-80, 80], [-80, -80], [0, -80]]
const CHAPTERS := [
	{"title": "Fresh in town", "goal": "Walk to Bean Cafe and talk to Ben", "kind": "talk", "type": "cafe", "option": "I'm new in town", "line": "Welcome! You look like you slept on that bus. Here's $500. Go see Marla at the Mission Office. Marla always has work.", "reward": 500},
	{"title": "Odd jobs", "goal": "Find Marla at the Mission Office", "kind": "talk", "type": "missions", "option": "Ben sent me. Got work?", "line": "Sure. Take this package to Rio at Radio City. On foot: you don't own wheels yet.", "reward": 0},
	{"title": "Special delivery", "goal": "Carry the package to Radio City", "kind": "arrive", "type": "radio", "reward": 1500},
	{"title": "Get wheels", "goal": "Buy a car at Apex Car Store (or take one off the street)", "kind": "wheels", "type": "cars", "reward": 0},
	{"title": "Show off", "goal": "Stay in the air for 1 second off a ramp", "kind": "air", "secs": 1.0, "reward": 2000},
	{"title": "Heat", "goal": "Vex called the police on you. Lose them!", "kind": "heat", "stars": 2, "reward": 3000},
	{"title": "Bigger work", "goal": "Go back to Marla at the Mission Office", "kind": "talk", "type": "missions", "option": "The cops are gone. What now?", "line": "Vex owns this town and still has your Comet. To get near it you need money and a name. Start with the night mail.", "reward": 500},
	{"title": "Night mail", "goal": "Reach all 5 mail drops before the time runs out", "kind": "run", "time": 150, "pts": [[560, 0], [560, 560], [0, 840], [-560, 560], [-560, 0]], "reward": 5000},
	{"title": "Street cleaner", "goal": "Smash 40 cones, crates, barrels or pins", "kind": "smash", "n": 40, "reward": 4000},
	{"title": "Race: Dex", "goal": "Drive to the start line and beat Dex", "kind": "race", "speed": 35, "rival": "Dex", "path": [[0, 40], [0, -280], [280, -280], [280, 280], [-280, 280], [-280, -280], [0, -280], [0, 40]], "reward": 6000},
	{"title": "A tip from Rio", "goal": "Talk to Rio at Radio City", "kind": "talk", "type": "radio", "option": "Heard anything about Vex?", "line": "Vex's crew watches the golden rings. Fly through ten of them and they will know you are not scared.", "reward": 500},
	{"title": "Ring leader", "goal": "Fly or drive through 10 golden rings", "kind": "rings", "n": 10, "reward": 6000},
	{"title": "Three stars", "goal": "The whole police force is after you. Lose them!", "kind": "heat", "stars": 3, "reward": 8000},
	{"title": "The long haul", "goal": "Drive the big loop around the cities before the time runs out", "kind": "run", "time": 230, "pts": [[1120, 0], [1120, 1120], [0, 1680], [-1120, 1120], [-1120, 0], [0, 0]], "reward": 9000},
	{"title": "Old friend", "goal": "Visit Ben at Bean Cafe", "kind": "talk", "type": "cafe", "option": "I need a way over this city", "line": "There is a red helicopter on the pad in the big plaza. Borrow it. A friend waits far to the north-east.", "reward": 500},
	{"title": "Up and away", "goal": "Fly the helicopter to the green beam and land", "kind": "land", "at": [1400, -1400], "reward": 9000},
	{"title": "Air courier", "goal": "Fly through all 4 sky drops before the time runs out", "kind": "run", "time": 220, "pts": [[-1120, -1120], [-2240, 0], [-1120, 1120], [0, 0]], "reward": 10000},
	{"title": "Big air", "goal": "Stay in the air for 2 seconds off a ramp", "kind": "air", "secs": 2.0, "reward": 7000},
	{"title": "Spin doctor", "goal": "Land 3 jumps with a full 360° spin", "kind": "spin", "n": 3, "reward": 9000},
	{"title": "Race: Nova", "goal": "Drive to the start line and beat Nova", "kind": "race", "speed": 40, "rival": "Nova", "path": [[0, 40], [0, -280], [560, -280], [560, 560], [-560, 560], [-560, -280], [0, -280], [0, 40]], "reward": 12000},
	{"title": "The getaway", "goal": "Grab the papers at all 4 spots with the police on your tail", "kind": "run", "stars": 3, "time": 200, "pts": [[280, -280], [840, 280], [-280, 840], [-560, -280]], "reward": 12000},
	{"title": "The big race", "goal": "Drive to the start line and beat Vex for your Comet", "kind": "race", "speed": 45, "rival": "Vex", "prize": true, "path": [[0, 40], [0, -280], [560, -280], [560, 840], [-560, 840], [-560, -280], [280, -280], [280, 280], [-280, 280], [-280, -280], [0, -280], [0, 40]], "reward": 25000},
]

var g
var mode := "story"  # or "free"
var data := fresh()

var wanted := 0
var evade := 0.0
var bust_time := 0.0
var crash_cool := 0.0
var cops: Array = []
var mark = null  # Vector2: where the story wants you
var race = null  # the race in progress
var race_cool := 0.0
var heat_timer := 3.0
var heat_active := false
var intro_open := false

var _chase := {"ch": 0, "i": 0, "left": 0.0, "smash": 0, "rings": 0, "spins": 0}
var _siren_at := 0
var _deploy_toast_at := 0
var _beacon: MeshInstance3D
var _bus: Node3D
var _layer: CanvasLayer
var _video: VideoStreamPlayer
var _later: Array = []  # [seconds left, Callable]

static func fresh() -> Dictionary:
	return {"chapter": 1, "hasCar": false, "borrowed": false, "seenIntro": false, "done": false, "cash": 0, "owned": [], "current": "starter"}

func load_data(saved: Variant) -> void:
	data = fresh()
	if saved is Dictionary:
		for k in data:
			if saved.has(k):
				data[k] = saved[k]
	data.chapter = clampi(int(data.chapter), 1, CHAPTERS.size())
	data.cash = int(data.cash)

func setup() -> void:
	for type in CAST:  # the nearest building of each kind belongs to the story
		var b := _nearest_of(type)
		if not b.is_empty():
			b.name = CAST[type][0]
			b.npc.name = CAST[type][1]
	_bus = Node3D.new()
	var yellow := L.mat("#f0be3c", 0, 0.8)
	_bus.add_child(L.box(3.8, 3, 11, yellow, 0, 2.3, 0))
	_bus.add_child(L.box(3.9, 1.1, 9, L.mat("#7dd0ec", 0.2, 0.2), 0, 2.9, 0))
	for x in [-1.9, 1.9]:
		for z in [-3.6, 3.6]:
			_bus.add_child(L.box(0.5, 1.4, 1.4, L.mat("#142132", 0, 1.0), x, 0.75, z))
	_bus.position = Vector3(6.6, 0, 42)
	add_child(_bus)
	_beacon = L.node(L.cyl(0.9, 0.9, 60, 12, true), L.basic("#5dff9a", 0.32, false, true, false))
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon.visible = false
	add_child(_beacon)
	refresh_mode()

func refresh_mode() -> void:
	_bus.visible = in_story()

func in_story() -> bool:
	return mode == "story"

func has_car() -> bool:
	return not in_story() or data.hasCar

func chapter() -> Dictionary:
	return CHAPTERS[data.chapter - 1]

func _nearest_of(type: String) -> Dictionary:
	var best := {}
	var bd := 1e18
	for b in g.world.buildings:
		if b.type != type or b.chunk:
			continue
		var d := Vector2(b.door.x, b.door.y).length_squared()
		if d < bd:
			bd = d
			best = b
	return best

func _after(seconds: float, what: Callable) -> void:
	_later.append([seconds, what])

# Where the player is out in the city (the front door when indoors).
func _player() -> Vector3:
	if g.indoors():
		return Vector3(g.interiors._ret.x, 0, g.interiors._ret.z)
	return g.player_pos()

# ---------------------------------------------------------------- chapters
func target() -> Dictionary:
	if not in_story() or data.done:
		return {}
	var c := chapter()
	return _nearest_of(c.type) if c.has("type") else {}

func announce() -> void:
	if not in_story() or data.done or not g.started:
		return
	var c := chapter()
	g.show_stunt("CHAPTER %d: %s" % [data.chapter, str(c.title).to_upper()], c.goal, 4.5)
	g.fun.stunt_event = 4.0

func _progress() -> String:
	if data.done:
		return ""
	var c := chapter()
	match c.kind:
		"smash":
			return "%d/%d" % [clampi(g.fun.smash_total - _chase.smash, 0, c.n), c.n]
		"rings":
			return "%d/%d" % [clampi(g.fun.ring_total - _chase.rings, 0, c.n), c.n]
		"spin":
			return "%d/%d" % [mini(c.n, _chase.spins), c.n]
		"run":
			return "%d/%d" % [_chase.i, c.pts.size()] + (" · %ds" % ceili(_chase.left) if _chase.i else "")
	return ""

func complete() -> void:
	if data.done:
		return
	var c := chapter()
	if c.reward:
		g.points += int(c.reward)
	var p := _player()
	g.fun.burst(p.x, 3, p.z, "confetti", 60, 12)
	g.sfx("combo")
	g.rumble(150, 0.25)
	if data.chapter >= CHAPTERS.size():
		data.done = true
		g.save()
		g.show_stunt("YOU WON!", "The Comet (Apex X) is yours again. The city is open.", 7)
		g.fun.stunt_event = 7.0
		return
	data.chapter += 1
	heat_timer = 3.0
	heat_active = false
	g.save()
	g.show_stunt("CHAPTER COMPLETE", "+ $%s" % g.commas(int(c.reward)) if c.reward else "", 2.2)
	g.fun.stunt_event = 2.2
	_after(2.4, announce)

# The line with a star that a story character offers: [text, Callable] or empty.
func option(b: Dictionary) -> Array:
	if not in_story() or data.done:
		return []
	var c := chapter()
	if not c.has("option") or not is_same(b, target()):
		return []
	var line: String = c.line
	return ["★ " + c.option, func() -> void:
		complete()
		g.interiors.reopen(line)]

func arrive(b: Dictionary) -> void:
	if in_story() and not data.done and chapter().kind == "arrive" and is_same(b, target()):
		complete()

func air(air_time: float, spins: int) -> void:
	if not in_story() or data.done:
		return
	var c := chapter()
	if c.kind == "air" and air_time >= c.secs:
		complete()
	elif c.kind == "spin" and spins >= 1 and _chase.ch == data.chapter:
		_chase.spins += 1
		if _chase.spins >= c.n:
			complete()
		else:
			g.toast("🌀 %d/%d spins" % [_chase.spins, c.n])

# ---------------------------------------------------------------- cars: buying, taking, losing
func _place_car() -> void:
	g.car_y = 0.0
	g.car_vy = 0.0
	g.on_ground = true
	g.speed = 0.0
	g.car.position = Vector3(g.car_pos.x, 0.02, g.car_pos.z)
	g.car.rotation = Vector3(0, g.heading, 0)

func give_car() -> void:
	data.hasCar = true
	data.borrowed = false
	g.car.visible = true
	if g.indoors():
		var r: Dictionary = g.interiors._ret
		var b: Dictionary = g.interiors.building
		g.car_pos = Vector3(r.x + b.nx * 6, 0, r.z + b.nz * 6)
		g.heading = r.h
	elif g.on_foot():
		g.car_pos = Vector3(g.foot_pos.x + 4, 0, g.foot_pos.z)
		g.heading = g.foot_heading
	_place_car()
	g.save()
	g.toast("🚗 Your new car is waiting outside.")

# After "Get wheels" you can never be left without a car: the free Roadster comes back.
func _give_roadster_back() -> void:
	if "starter" not in g.owned:
		g.owned.append("starter")
	g.current = "starter"
	g.apply_car(Cars.find("starter"))
	data.hasCar = true
	data.borrowed = false
	g.car.visible = true
	g.save()

func lose_car() -> void:
	g.speed = 0.0
	if not g.on_foot():
		g.foot_pos = Vector3(g.car.position.x, 0, g.car.position.z)
		g.avatar.visible = true
		g.avatar.position = g.foot_pos
	g.car.visible = false
	g.car_pos = Vector3(0, 0, 3000)
	g.car.position = Vector3(0, 0, 3000)

func take_car(n: Dictionary) -> void:
	var model: Node3D = n.node
	g.car_pos = Vector3(model.position.x, 0, model.position.z)
	g.heading = model.rotation.y
	var stats: Dictionary = Cars.find("starter").duplicate()
	stats.color = n.color
	g.apply_car(stats)
	g.car.visible = true
	_place_car()
	n.along += -170.0 if n.along > 0 else 170.0
	g.avatar.visible = false
	g.cam_orbit = 0.0
	if in_story() and not data.hasCar:
		data.hasCar = true
		data.borrowed = true
		g.save()
	add_wanted(2, "You took someone's car!")

# ---------------------------------------------------------------- police
func _drop_cop(c: Dictionary) -> void:
	c.model.queue_free()
	if c.officer != null:
		c.officer.m.queue_free()
		c.officer = null

func clear_cops() -> void:
	for c in cops:
		_drop_cop(c)
	cops = []

func _spawn_cop() -> void:
	var p := _player()
	var spots := []
	for x in g.world.roads:
		for z in g.world.roads:
			var d := Vector2(x - p.x, z - p.z).length()
			if d > 60 and d < 140:
				spots.append(Vector2(x, z))
	var at: Vector2 = spots[randi() % spots.size()] if not spots.is_empty() else Vector2(p.x + 80, p.z)
	var model := Cars.build_plain("#f2f4f8", 0)
	var red := L.box(1, 0.4, 0.7, L.basic("#ff2a3c"), -0.55, 2.45, 0.4)
	var blue := L.box(1, 0.4, 0.7, L.basic("#2a5cff"), 0.55, 2.45, 0.4)
	model.add_child(L.box(3.75, 0.22, 6.2, L.mat("#1d3b8f", 0, 0.8), 0, 1.15, 0))
	model.add_child(red)
	model.add_child(blue)
	model.position = Vector3(at.x, 0.02, at.y)
	add_child(model)
	cops.append({"officer": null, "model": model, "red": red, "blue": blue, "x": at.x, "z": at.y, "y": 0.0, "wx": null, "wz": 0.0,
		"on": "ground", "s": 0.0, "vy": 0.0, "track": null, "stuck": 0.0, "yaw": 0.0, "next_deploy": 0, "down": 0})

func add_wanted(n: int, why: String) -> void:
	if race != null:
		return
	var before := wanted
	wanted = mini(3, wanted + n)
	evade = 0.0
	while cops.size() < wanted:
		_spawn_cop()
	if wanted > before:
		g.show_stunt("WANTED " + "★".repeat(wanted), why, 2.4)
		g.fun.stunt_event = 2.4
		g.sfx("siren")

func _busted() -> void:
	var fine := mini(500, int(g.points * 0.1))
	g.points -= fine
	wanted = 0
	bust_time = 0.0
	clear_cops()
	g.speed = 0.0
	if data.borrowed and in_story():
		data.borrowed = false
		if not g.owned.is_empty():
			g.apply_car(Cars.find(g.current))
		elif data.chapter > 4:
			_give_roadster_back()
			_after(2.6, func() -> void: g.toast("🚗 Ben got you a Roadster back. Press E near the road to bring it over."))
		else:
			data.hasCar = false
			lose_car()
	heat_active = false
	heat_timer = 6.0
	g.save()
	g.interiors._flash()
	g.show_stunt("BUSTED", "Fine: $%d" % fine if fine else "They let you off this time", 3)
	g.fun.stunt_event = 3.0
	g.sfx("boom")

# Where the player is on a sky tube, if at all (its entrance ramp counts as the start of it).
func _player_tube() -> Dictionary:
	if g.on_foot() or g.gliding():
		return {}
	if not g._tube.is_empty() and not g._tube.track.get("slide", false):
		return {"track": g._tube.track, "i": g._tube.i}
	if g.car_y > 0.6:
		for t in g.world.sky_tracks:
			var e: Dictionary = t.entrance
			if absf(g.car_pos.x - e.x) < 8 and g.car_pos.z >= e.z0 and g.car_pos.z <= e.z1 + 1:
				return {"track": t, "i": 0}
	return {}

# One police car: drives the streets, climbs the entrance ramp, chases along the tube and leaps off after you.
func _cop_move(c: Dictionary, p: Vector3, pt: Dictionary, py: float, pace: float, dt: float) -> void:
	var same: bool = not pt.is_empty() and c.track != null and is_same(pt.track, c.track)
	if c.on == "ramp":
		var e: Dictionary = c.track.entrance
		var dir := 1.0 if same else -1.0
		c.x = e.x
		c.z += dir * pace * 1.2 * dt
		c.yaw = PI if dir > 0 else 0.0
		c.y = e.height * clampf((c.z - e.z0) / (e.z1 - e.z0), 0, 1)
		if dir > 0 and c.z >= e.z1:
			c.on = "tube"
			c.s = 0.0
		elif dir < 0 and c.z <= e.z0:
			c.on = "ground"
			c.z = e.z0 - 1
			c.y = 0.0
			c.track = null
		return
	if c.on == "tube":
		if not same and c.y - py > 7:
			c.on = "drop"
			c.vy = 9.0
			return
		var pts: PackedVector3Array = c.track.points
		var goal: float = pt.i if same else 0
		var i := int(c.s)
		var a := pts[i]
		var b := pts[i + 1]
		var length := maxf(0.001, Vector2(b.x - a.x, b.z - a.z).length())
		var gap: float = goal - c.s
		var v := pace * 1.25 * (1.8 if absf(gap) * length > 150 else 1.0)
		c.s = clampf(c.s + signf(gap) * minf(absf(gap), v * dt / length), 0, pts.size() - 1.001)
		var j := int(c.s)
		var q := pts[j]
		var r := pts[j + 1]
		var t: float = c.s - j
		c.x = q.x + (r.x - q.x) * t
		c.y = q.y + (r.y - q.y) * t
		c.z = q.z + (r.z - q.z) * t
		var way := -1.0 if gap < 0 else 1.0
		c.yaw = atan2(-(r.x - q.x) * way, -(r.z - q.z) * way)
		if not same and c.s <= 0:
			c.on = "ramp"
			c.z = c.track.entrance.z1
		return
	if c.on == "drop":
		c.vy -= 22 * dt
		c.y += c.vy * dt
		var ex: float = p.x - c.x
		var ez: float = p.z - c.z
		var el := maxf(0.001, Vector2(ex, ez).length())
		var step := minf(pace * 1.2 * dt, el)
		c.x += ex / el * step
		c.z += ez / el * step
		c.yaw = atan2(-ex, -ez)
		if c.y <= 0:
			c.y = 0.0
			c.on = "ground"
			c.track = null
			var free: Vector2 = g.free_spot(c.x, c.z, 1.6, 0.0)
			c.x = free.x
			c.z = free.y
			g.fun.burst(c.x, 1, c.z, "#3b7bff", 26, 9)
		return
	# on the street: head for you, or for the foot of the tube you are on
	var gx := p.x
	var gz := p.z
	if not pt.is_empty():
		var e: Dictionary = pt.track.entrance
		gx = e.x
		gz = e.z0 - 3
		if absf(c.x - e.x) < 5 and c.z > e.z0 - 9 and c.z < e.z0 + 3:
			c.on = "ramp"
			c.track = pt.track
			c.x = e.x
			c.z = e.z0
			return
		if c.z > e.z0 - 3 and absf(c.x - e.x) < 16:  # go round the side of the ramp
			gx = e.x + (-14.0 if c.x < e.x else 14.0)
			gz = e.z0 - 12
	var d := Vector2(gx - c.x, gz - c.z).length()
	var tx := gx
	var tz := gz
	if d > 34 and absf(c.x) <= 165 and absf(c.z) <= 165 and absf(gx) <= 165 and absf(gz) <= 165:  # follow the road grid
		if c.wx == null:
			c.wx = roundf(c.x / 40.0) * 40
			c.wz = roundf(c.z / 40.0) * 40
		if Vector2(c.wx - c.x, c.wz - c.z).length() < 1.5:
			if absf(gx - c.wx) > absf(gz - c.wz):
				c.wx += signf(gx - c.wx) * 40
			else:
				c.wz += signf(gz - c.wz) * 40
		tx = c.wx
		tz = c.wz
	else:
		c.wx = null
	var ex2: float = tx - c.x
	var ez2: float = tz - c.z
	var el2 := maxf(0.001, Vector2(ex2, ez2).length())
	var step2 := minf(pace * dt, el2)
	var nx: float = c.x + ex2 / el2 * step2
	var nz: float = c.z + ez2 / el2 * step2
	var ox: float = c.x
	var oz: float = c.z
	if not g.world.hit_obstacle(nx, nz, 1.6):
		c.x = nx
		c.z = nz
	elif not g.world.hit_obstacle(nx, c.z, 1.6):
		c.x = nx
	elif not g.world.hit_obstacle(c.x, nz, 1.6):
		c.z = nz
	else:
		c.wx = null
	c.stuck = c.stuck + dt if Vector2(c.x - ox, c.z - oz).length() < step2 * 0.3 else 0.0
	if c.stuck > 2.5 and not pt.is_empty():
		c.x = pt.track.entrance.x
		c.z = pt.track.entrance.z0 - 5
		c.stuck = 0.0
	c.yaw = atan2(-ex2, -ez2)

# Police officers step out of the car and chase you on foot.
func _deploy_officer(c: Dictionary) -> void:
	var m := People.build_folk({"shirt": "#1b2f6b", "pants": "#10193a", "hair": "#2a1d14", "skin": People.SKINS[randi() % People.SKINS.size()], "cop": true})
	m.scale = Vector3.ONE * 0.95
	var rig: Dictionary = m.get_meta("rig")
	rig.arms[1].elbow.add_child(L.box(0.045, 0.2, 0.075, L.mat("#14181f", 0.5, 0.4), 0, -0.45, 0))
	var free: Vector2 = g.free_spot(c.x + cos(c.yaw) * 2.8, c.z - sin(c.yaw) * 2.8, 0.9)
	m.position = Vector3(free.x, 0, free.y)
	add_child(m)
	c.officer = {"m": m, "x": free.x, "z": free.y, "state": "run", "ph": 0.0, "stuck": 0.0, "angry": false, "cool": 1.0}
	var now := Time.get_ticks_msec()
	if now > _deploy_toast_at + 6000:
		g.toast("🚓 \"Police! Stop right there!\"")
		_deploy_toast_at = now
		g.sfx("siren")

func _update_officer(c: Dictionary, o: Dictionary, p: Vector3, pt: Dictionary, py: float, dt: float) -> void:
	var back: bool = o.state == "back"
	var tx: float = c.x if back else p.x
	var tz: float = c.z if back else p.z
	var ex: float = tx - o.x
	var ez: float = tz - o.z
	var el := maxf(0.001, Vector2(ex, ez).length())
	if not back and (not pt.is_empty() or g.indoors() or py > 4 or el > 50 or (not g.on_foot() and absf(g.speed) > 12)):
		o.state = "back"
	if o.state == "back" and el < 2.4:
		o.m.queue_free()
		c.officer = null
		return
	var hold: bool = g.violence_on() and o.state == "run" and (wanted >= 2 or o.angry) and el < 15 and el > 5
	var v := 0.0 if hold else (13.0 if o.state == "back" else 8.5 + wanted * 1.1)
	var step := minf(v * dt, el)
	var nx: float = o.x + ex / el * step
	var nz: float = o.z + ez / el * step
	var ox: float = o.x
	var oz: float = o.z
	var clear := func(x: float, z: float) -> bool: return not g.world.hit_obstacle(x, z, 0.9) and not g.world.water_at(x, z)
	if clear.call(nx, nz):
		o.x = nx
		o.z = nz
	elif clear.call(nx, o.z):
		o.x = nx
	elif clear.call(o.x, nz):
		o.z = nz
	o.stuck = o.stuck + dt if not hold and Vector2(o.x - ox, o.z - oz).length() < step * 0.3 else 0.0
	if o.stuck > 1.6:
		if o.state == "run":
			o.state = "back"
		else:
			o.m.queue_free()
			c.officer = null
			return
		o.stuck = 0.0
	o.ph += step * 0.85
	People.swing(o.m, 0.0 if hold else o.ph, 0.05 if hold else 0.95)
	if hold:
		var rig: Dictionary = o.m.get_meta("rig")
		rig.arms[1].shoulder.rotation.x = 1.45
		rig.arms[1].elbow.rotation.x = 0.08
	g.officer_shoot(o, p, dt)
	o.m.position = Vector3(o.x, 0, o.z)
	o.m.rotation.y = atan2(-ex, -ez)

func _update_police(dt: float) -> void:
	if wanted <= 0:
		g.hud.wanted("")
		return
	g.hud.wanted("🚓 WANTED " + "★".repeat(wanted) + "☆".repeat(3 - wanted))
	var p := _player()
	var pt := _player_tube()
	var py: float = g.foot_jump if g.on_foot() else g.car_y
	var pace := 22.0 + wanted * 5
	var now := Time.get_ticks_msec()
	var flash := int(now / 180.0) % 2 == 1
	var near := 1e9
	var bust_near := 1e9
	var slow: bool = g.on_foot() or absf(g.speed) < 9
	for k in cops.size():
		var c: Dictionary = cops[k]
		c.red.visible = flash
		c.blue.visible = not flash
		var d_car := Vector3(p.x - c.x, py - c.y, p.z - c.z).length()
		var stop := (12.0 if slow else 4.4) + k * 2.4
		var d_off := 1e9
		if c.officer != null:
			_update_officer(c, c.officer, p, pt, py, dt)
			if c.officer != null:
				d_off = Vector2(p.x - c.officer.x, p.z - c.officer.z).length()
		near = minf(near, minf(d_car, d_off))
		bust_near = minf(bust_near, d_off * 1.6 if c.officer != null else d_car)
		if c.officer == null and now >= c.next_deploy and c.down < 3 and not g.indoors() and c.on == "ground" and pt.is_empty() and slow and py < 3 and d_car <= stop + 1.2:
			_deploy_officer(c)
		if c.officer != null or g.indoors() or d_car <= stop:
			continue
		_cop_move(c, p, pt, py, pace - k * 1.5, dt)
		c.model.position = Vector3(c.x, c.y + 0.02, c.z)
		c.model.rotation.y = c.yaw
	if now > _siren_at and near < 60:
		g.sfx("siren")
		_siren_at = now + 1800
	if not g.indoors() and bust_near < 5.8 and (g.on_foot() or absf(g.speed) < 7):
		bust_time += dt
	else:
		bust_time = maxf(0, bust_time - dt * 2)
	if bust_time > 1.1:
		_busted()
		return
	if g.indoors() or (near > 55 and pt.is_empty()):  # hiding up a tube does not shake them off: they are climbing
		evade += dt
		if evade > 8:
			evade = 0.0
			wanted -= 1
			if not cops.is_empty():
				_drop_cop(cops.pop_back())
			if wanted <= 0:
				clear_cops()
				g.show_stunt("YOU LOST THEM", "", 2)
				g.fun.stunt_event = 2.0
				g.sfx("combo")
	else:
		evade = 0.0

# ---------------------------------------------------------------- races
func _end_race(won: bool, why := "") -> void:
	var c := chapter()
	var rival: String = c.get("rival", "Vex")
	if race != null:
		race.vex.queue_free()
	race = null
	race_cool = 5.0
	if won:
		if c.get("prize", false):
			if "apex" not in g.owned:
				g.owned.append("apex")
			g.current = "apex"
			data.hasCar = true
			data.borrowed = false
			g.apply_car(Cars.find("apex"))
		complete()
	else:
		g.show_stunt(rival.to_upper() + " WINS", why + " Drive to the start line to try again.", 4)
		g.fun.stunt_event = 4.0

func _update_race(dt: float) -> void:
	race_cool -= dt
	var rc := chapter()
	var path: Array = rc.get("path", RACE_PATH)
	var rival: String = rc.get("rival", "Vex")
	if g.on_foot() or g.indoors() or g.air.on:
		if race != null:
			_end_race(false, "You left your car.")
		return
	var sx: float = path[0][0]
	var sz: float = path[0][1]
	if race == null:
		if race_cool <= 0 and Vector2(g.car_pos.x - sx, g.car_pos.z - sz).length() < 8:
			wanted = 0
			clear_cops()
			var vex := Cars.build_plain("#c81c32", 0)
			vex.position = Vector3(sx + 5, 0.02, sz)
			add_child(vex)
			race = {"state": "count", "t": 3.0, "p": 1, "vx": sx + 5, "vz": sz, "vp": 1, "vex": vex}
		return
	if race.state == "count":
		race.t -= dt
		g.car_pos = Vector3(sx, 0, sz)
		g.heading = 0.0
		_place_car()
		g.show_stunt(str(maxi(1, ceili(race.t))), "Race %s through the checkpoints" % rival, 0.3)
		if race.t <= 0:
			race.state = "run"
			g.show_stunt("GO!", "", 1)
			g.fun.stunt_event = 1.0
			g.sfx("launch")
		return
	if Vector2(g.car_pos.x - path[race.p][0], g.car_pos.z - path[race.p][1]).length() < 14:
		race.p += 1
		g.sfx("ring")
		if race.p >= path.size():
			_end_race(true)
			return
	var dx: float = path[race.vp][0] - race.vx
	var dz: float = path[race.vp][1] - race.vz
	var d := Vector2(dx, dz).length()
	var step: float = rc.get("speed", 33) * dt
	if d <= step:
		race.vx = float(path[race.vp][0])
		race.vz = float(path[race.vp][1])
		race.vp += 1
		if race.vp >= path.size():
			_end_race(false, rival + " got there first.")
			return
	else:
		race.vx += dx / d * step
		race.vz += dz / d * step
		race.vex.rotation.y = atan2(-dx, -dz)
	race.vex.position = Vector3(race.vx, 0.02, race.vz)

# ---------------------------------------------------------------- every frame
func update(dt: float) -> void:
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] -= dt
		if _later[i][0] <= 0:
			var what: Callable = _later[i][1]
			_later.remove_at(i)
			what.call()
	_update_police(dt)
	crash_cool -= dt
	if not g.on_foot() and race == null and absf(g.speed) > 14 and crash_cool <= 0 and g.car_y < 2:
		for n in g.fun.npcs:
			if Vector2(n.node.position.x - g.car_pos.x, n.node.position.z - g.car_pos.z).length() < 4.3:
				crash_cool = 7.0
				g.speed *= -0.35
				g.rumble(200, 0.32)
				g.sfx("bump")
				add_wanted(1, "Hit and run!")
				break
	mark = null
	if in_story() and not data.done:
		_update_chapter(dt)
	else:
		g.hud.story("")
	_beacon.visible = mark != null and not g.indoors()
	if mark != null:
		_beacon.position = Vector3(mark.x, 30, mark.y)

func _update_chapter(dt: float) -> void:
	var c := chapter()
	if _chase.ch != data.chapter:
		_chase = {"ch": data.chapter, "i": 0, "left": float(c.get("time", 0)), "smash": g.fun.smash_total, "rings": g.fun.ring_total, "spins": 0}
	var progress := _progress()
	var goal: String = c.goal
	if goal.length() > 40:
		goal = goal.left(38) + "…"
	g.hud.story("📖 %d/%d %s%s" % [data.chapter, CHAPTERS.size(), goal, " · " + progress if progress != "" else ""])
	match c.kind:
		"wheels":
			if data.hasCar:
				complete()
		"smash":
			if g.fun.smash_total - _chase.smash >= c.n:
				complete()
		"rings":
			if g.fun.ring_total - _chase.rings >= c.n:
				complete()
		"heat":
			if not heat_active:
				heat_timer -= dt
				if heat_timer <= 0:
					heat_active = true
					add_wanted(c.stars, "Vex reported your car as stolen!" if data.chapter == 6 else "Vex tipped off the police!")
			elif wanted == 0:
				heat_active = false
				complete()
		"race":
			_update_race(dt)
		"run":
			var spot: Array = c.pts[_chase.i]
			var at := _player()
			if _chase.i:
				_chase.left -= dt
				if _chase.left <= 0:
					_chase.i = 0
					_chase.left = float(c.time)
					g.show_stunt("TIME UP", "Go back to the first spot and try again", 3)
					g.fun.stunt_event = 3.0
					g.sfx("bump")
			if not g.indoors() and Vector2(at.x - spot[0], at.z - spot[1]).length() < 22 and _chase.ch == data.chapter:
				_chase.i += 1
				g.sfx("ring")
				if _chase.i == 1:
					_chase.left = float(c.time)
					if c.has("stars"):
						add_wanted(c.stars, "They want those papers back!")
				if _chase.i >= c.pts.size():
					_chase.i = 0
					complete()
				else:
					g.toast("✔ %d/%d" % [_chase.i, c.pts.size()])
			var next: Array = c.pts[_chase.i % c.pts.size()]
			mark = Vector2(next[0], next[1])
		"land":
			mark = Vector2(c.at[0], c.at[1])
			if g.air.on and g.air.type == "heli" and g.car_y < 1.5 and absf(g.speed) < 12 and Vector2(g.car_pos.x - c.at[0], g.car_pos.z - c.at[1]).length() < 45:
				complete()
	if data.done:
		return
	c = chapter()
	if (c.kind == "land" or data.chapter == 17) and not g.air.on and not g.air.fleet.any(func(a: Dictionary) -> bool: return a.type == "heli"):
		g.air.park_heli()
		g.toast("🚁 A new helicopter is waiting on the pad")
	var b := target()
	if not b.is_empty() and (not data.hasCar or c.kind != "wheels"):
		mark = Vector2(b.door.x + b.nx * 1.5, b.door.y + b.nz * 1.5)
	if c.kind == "race":
		var path: Array = c.get("path", RACE_PATH)
		var q: Array = path[race.p if race != null else 0]
		mark = Vector2(q[0], q[1])

# The first moment of a game.
func start(quiet := false) -> void:
	if in_story() and not data.hasCar and (data.chapter > 4 or data.done):
		_give_roadster_back()
		_after(1.2, func() -> void: g.toast("🚗 Your car is back!"))
	if in_story() and not data.hasCar:
		g.avatar.visible = true
		g.foot_pos = Vector3(0, 0, 34)
		g.foot_heading = 0.0
		g.walk_yaw = 0.0
		g.avatar.position = g.foot_pos
		g.avatar.rotation.y = 0.0
		lose_car()
		g.camera.position = Vector3(0, 8, 46)
	else:
		g.car.visible = true
	if not in_story() or quiet or g.testing():
		return
	if not data.seenIntro:
		play_intro()
	else:
		announce()

# Back to a clean street, before changing between story and free roam.
func reset() -> void:
	clear_cops()
	wanted = 0
	bust_time = 0.0
	evade = 0.0
	if race != null:
		race.vex.queue_free()
		race = null
	heat_active = false
	heat_timer = 3.0
	mark = null
	_beacon.visible = false
	_later.clear()
	_chase = {"ch": 0, "i": 0, "left": 0.0, "smash": 0, "rings": 0, "spins": 0}
	g.hud.story("")
	g.hud.wanted("")

# ---------------------------------------------------------------- intro video
func play_intro() -> void:
	if _layer == null:
		_layer = CanvasLayer.new()
		_layer.layer = 10
		add_child(_layer)
		var back := ColorRect.new()
		back.color = Color.BLACK
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		_layer.add_child(back)
		var shape := AspectRatioContainer.new()
		shape.ratio = 854.0 / 480.0
		shape.set_anchors_preset(Control.PRESET_FULL_RECT)
		_video = VideoStreamPlayer.new()
		_video.expand = true
		_video.stream = load("res://assets/intro.ogv")
		_video.finished.connect(close_intro)
		shape.add_child(_video)
		back.add_child(shape)
		var skip := Button.new()
		skip.text = "Skip ▶▶ (Esc / ✕)"
		skip.focus_mode = Control.FOCUS_NONE
		skip.pressed.connect(close_intro)
		skip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		skip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
		skip.offset_left = -20
		skip.offset_right = -20
		skip.offset_top = -20
		skip.offset_bottom = -20
		back.add_child(skip)
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	intro_open = true
	_layer.visible = true
	g.sound.hold(true)
	_video.play()

# How far into the video we are (the test uses it to see that it really plays).
func intro_position() -> float:
	return _video.stream_position if _video else 0.0

func close_intro() -> void:
	if not intro_open:
		return
	intro_open = false
	_video.stop()
	_layer.visible = false
	g.sound.hold(false)
	g.panel_closed()
	if g.started and not g.paused:
		if not data.seenIntro:
			data.seenIntro = true
			g.save()
		announce()
