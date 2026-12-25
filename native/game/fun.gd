extends Node3D
# Energy orbs, stunt ramps, speed pads, golden rings, bouncy pads, things to smash, sparks, stunts,
# sky dives and the cars that cruise the streets.

const L = preload("res://game/lib.gd")
const Cars = preload("res://game/cars.gd")

var g  # the game (main.gd)

var pickups: Array = []   # {x, z, node, collected}
var ramps: Array = []     # {x, z, yaw, hl, hw, height, slope, node, temporary, life, last}
var pads: Array = []      # {x, z, yaw, last}
var rings: Array = []     # {x, y, z, r, node, cool, yaw}
var bouncers: Array = []
var props: Array = []
var npcs: Array = []      # traffic: {axis, dir, road, along, speed, node, color, y}
var finales: Array = []
var glider: Node3D
var flames: Array = []
var smash_total := 0
var ring_total := 0
var smash_streak := 0
var smash_timer := 0.0
var pin_streak := 0
var combo := 0
var combo_time := 0.0
var stunt_event := 0.0

const FX_MAX := 480
var _fx_pos := PackedVector3Array()
var _fx_vel := PackedVector3Array()
var _fx_col := PackedColorArray()
var _fx_life := PackedFloat32Array()
var _fx_next := 0
var _fx_mm: MultiMesh
const CONFETTI := ["#ff64aa", "#43ffe6", "#ffd34d", "#a38bff", "#7dff6a"]

func setup() -> void:
	_make_fx()
	_make_orbs()
	_make_course()
	_make_traffic()
	var flame := L.basic("#ffa030", 0.85, true)
	for fx in [-0.9, 0.9]:
		var m := L.node(L.cone(0.42, 3.4, 10), flame, Vector3(fx, 1.1, 5.5))
		m.rotation.x = PI / 2
		m.visible = false
		g.car.add_child(m)
		flames.append(m)

# ---------------------------------------------------------------- orbs
func _orb(x: float, z: float) -> void:
	var group := Node3D.new()
	group.position = Vector3(x, 2.1, z)
	var ring := L.node(L.torus(1.08, 0.27, 7, 14), g.world.M.orange)
	ring.rotation.y = 0.5
	group.add_child(ring)
	group.add_child(L.node(L.icosahedron(0.58), g.world.M.cyan))
	add_child(group)
	pickups.append({"x": x, "z": z, "node": group, "collected": false})

func _make_orbs() -> void:
	for s in [[-20, 0], [20, -40], [0, -80], [80, -40], [-80, 40], [40, 100], [-120, -80], [120, 120], [-40, -140], [160, 0], [-160, 80], [0, 160], [40, -160], [-80, -120], [120, -80]]:
		_orb(s[0], s[1])
	var roads: Array = g.world.roads
	var rng = g.world.rng
	for i in 15:
		var road: float = roads[int(rng.next() * roads.size())]
		var pos: float = roads[int(rng.next() * roads.size())]
		pos += 17.0 if rng.next() > 0.5 else -17.0
		if rng.next() > 0.5:
			_orb(road, pos)
		else:
			_orb(pos, road)

# ---------------------------------------------------------------- ramps, pads
func add_ramp(x: float, z: float, yaw: float, opts := {}) -> Dictionary:
	var temporary: bool = opts.get("temporary", false)
	var length: float = opts.get("len", 18.0)
	var width: float = opts.get("width", 10.0)
	var height: float = opts.get("height", 3.4)
	var hl := length / 2
	var hw := width / 2
	var node := Node3D.new()
	node.position = Vector3(x, 0, z)
	node.rotation.y = yaw
	var body := L.mat("#4fb8c9", 0.15, 0.6) if temporary else L.mat("#e99c5a", 0.18, 0.58)
	node.add_child(L.node(_wedge(hw, hl, height), body))
	var th := atan2(height, length)
	var span := Vector2(length, height).length()
	var surface := func(lz: float) -> float: return height * (hl - lz) / (2 * hl)
	var edge := L.mat("#2e7f8f", 0.1, 0.6) if temporary else L.mat("#d9584f", 0.1, 0.6)
	for sx in [-1.0, 1.0]:
		var rail := L.box(0.45, 0.35, span, edge, sx * (hw - 0.25), height / 2 + 0.16 * cos(th), 0.16 * sin(th))
		rail.rotation.x = th
		node.add_child(rail)
	var lz := hl - 2.4
	while lz > -hl + 1.5:
		var c := L.box(width - 1.6, 0.05, 0.8, L.mat("#fff2a8", 0, 0.6), 0, surface.call(lz) + 0.05 * cos(th), lz)
		c.rotation.x = th
		node.add_child(c)
		lz -= 3.2
	node.add_child(L.box(width, 0.35, 0.4, L.mat("#f2f2f2", 0.1, 0.6), 0, height + 0.05, -hl + 0.1))
	add_child(node)
	var ramp := {"x": x, "z": z, "yaw": yaw, "hl": hl, "hw": hw, "height": height, "slope": height / length, "node": node,
		"temporary": temporary, "life": 8.0 if temporary else 9999.0, "last": -100.0}
	ramps.append(ramp)
	return ramp

func _wedge(hw: float, hl: float, h: float) -> ArrayMesh:
	var A := Vector3(-hw, 0, hl)
	var B := Vector3(hw, 0, hl)
	var C := Vector3(-hw, h, -hl)
	var D := Vector3(hw, h, -hl)
	var E := Vector3(-hw, 0, -hl)
	var F := Vector3(hw, 0, -hl)
	var pos := PackedVector3Array()
	var idx := PackedInt32Array()
	for f in [[A, B, D], [A, D, C], [C, D, F], [C, F, E], [A, C, E], [B, F, D], [A, E, F], [A, F, B]]:
		for v in f:
			idx.append(pos.size())
			pos.append(v)
	return L.tris(pos, idx)

# Where a car is on a ramp: the height under it, or a solid side it ran into.
func ramp_contact(x: float, z: float, y: float, grounded: bool, vy: float) -> Dictionary:
	var out := {"h": null, "ramp": null, "blocked": false, "lift": null, "lift_ramp": null}
	for r in ramps:
		var dx: float = x - r.x
		var dz: float = z - r.z
		var c := cos(r.yaw)
		var s := sin(r.yaw)
		var lx := dx * c - dz * s
		var lz := dx * s + dz * c
		var ax := absf(lx)
		if ax > r.hw + 1.3 or lz > r.hl + 1.2 or lz < -r.hl - 1.3:
			continue
		var on_slope: bool = ax <= r.hw and lz <= r.hl and lz >= -r.hl
		var h: float = minf(r.height, maxf(0, r.height * (r.hl - lz) / (2 * r.hl)))
		if on_slope:
			if grounded and y < h - 1.1:
				out.blocked = true
				out.lift = h
				out.lift_ramp = r
			elif (y <= h + 1.4) if grounded else (vy <= 0 and y > h - 2.5 and y <= h + 1.4):
				if out.h == null or h > out.h:
					out.h = h
					out.ramp = r
		elif grounded and y < h - 1.1:
			out.blocked = true
			out.lift = h
			out.lift_ramp = r
	return out

# How high the ground is under a street car, so traffic drives over ramps instead of through them.
func ramp_height_at(x: float, z: float) -> float:
	var h := 0.0
	for r in ramps:
		var dx: float = x - r.x
		var dz: float = z - r.z
		var c := cos(r.yaw)
		var n := sin(r.yaw)
		var lx := dx * c - dz * n
		var lz := dx * n + dz * c
		if absf(lx) <= r.hw and absf(lz) <= r.hl:
			h = maxf(h, r.height * (r.hl - lz) / (2 * r.hl))
	for t in g.world.sky_tracks:
		var e: Dictionary = t.entrance
		if absf(x - e.x) < e.width and z >= e.z0 and z <= e.z1:
			h = maxf(h, e.height * (z - e.z0) / (e.z1 - e.z0))
	return h

func add_pad(x: float, z: float, yaw: float) -> void:
	var node := Node3D.new()
	node.position = Vector3(x, 0.055, z)
	node.rotation.y = yaw
	node.add_child(L.box(8, 0.07, 12, g.world.M.cyan))
	for i in [-1, 0, 1]:
		node.add_child(L.box(0.6, 0.1, 5, g.world.M.white, i * 2.0, 0, 0))
	add_child(node)
	pads.append({"x": x, "z": z, "yaw": yaw, "last": -100.0})

# ---------------------------------------------------------------- rings, bouncers, things to smash
func add_ring(x: float, y: float, z: float, yaw: float, r := 5.5) -> void:
	var node := Node3D.new()
	node.position = Vector3(x, y, z)
	node.rotation_order = EULER_ORDER_XYZ
	node.rotation.y = yaw
	node.add_child(L.node(L.torus(r, 0.5, 8, 32), L.mat("#ffd34d", 0.2, 0.35, 1.6)))
	node.add_child(L.node(L.torus(r * 0.78, 0.12, 6, 32), g.world.M.cyan))
	add_child(node)
	rings.append({"x": x, "y": y, "z": z, "r": r, "node": node, "cool": 0.0, "yaw": yaw})

func _rings_after(ramp: Dictionary, distances: Array, y: float, r: float) -> void:
	for d in distances:
		var length: float = ramp.hl + d
		add_ring(ramp.x - length * sin(ramp.yaw), y, ramp.z - length * cos(ramp.yaw), ramp.yaw, r)

func add_bouncer(x: float, z: float) -> void:
	var node := Node3D.new()
	node.position = Vector3(x, 0, z)
	node.add_child(L.node(L.cyl(5.5, 5.7, 0.5, 28), g.world.M.dark, Vector3(0, 0.25, 0)))
	var top := L.node(L.cyl(4.7, 4.7, 0.5, 28), g.world.M.magenta, Vector3(0, 0.72, 0))
	var ring := L.node(L.torus(3.1, 0.22, 6, 28), g.world.M.cyan, Vector3(0, 1.02, 0))
	ring.rotation.x = PI / 2
	node.add_child(top)
	node.add_child(ring)
	add_child(node)
	bouncers.append({"x": x, "z": z, "top": top, "ring": ring, "cool": 0.0, "squash": 0.0})

func _make_prop(kind: String) -> Dictionary:
	var n := Node3D.new()
	var dark = g.world.M.dark
	match kind:
		"cone":
			n.add_child(L.box(1.5, 0.12, 1.5, dark, 0, 0.06, 0))
			n.add_child(L.node(L.cone(0.6, 1.5, 12), L.mat("#ff7a2e", 0.05, 0.6, 0.35), Vector3(0, 0.87, 0)))
			n.add_child(L.node(L.cyl(0.36, 0.42, 0.2, 12), L.mat("#ffffff", 0, 0.6, 0.5), Vector3(0, 0.8, 0)))
			return {"node": n, "r": 0.9, "h": 1.6, "lie": 0.5, "pts": 25, "push": 1.2, "color": "#ff7a2e"}
		"crate":
			var crate := L.mat("#c98d4c", 0.05, 0.85, 0.05)
			var band := L.mat("#8a5a2b", 0.05, 0.9)
			n.add_child(L.box(1.9, 1.9, 1.9, crate, 0, 0.95, 0))
			n.add_child(L.box(2, 0.22, 2, band, 0, 0.4, 0))
			n.add_child(L.box(2, 0.22, 2, band, 0, 1.5, 0))
			return {"node": n, "r": 1.4, "h": 1.9, "lie": 0.95, "pts": 40, "push": 0.8, "color": "#c98d4c"}
		"pin":
			var profile := []
			for p in [[0, 0], [0.5, 0], [0.62, 0.5], [0.5, 1.1], [0.28, 1.55], [0.3, 1.8], [0.4, 2.2], [0.38, 2.6], [0.2, 3.0], [0, 3.05]]:
				profile.append([p[0], p[1] * 1.1])
			n.add_child(L.node(L.lathe(profile, 14), L.mat("#f4f7fa", 0.2, 0.3, 0.25)))
			var s := L.node(L.torus(0.42, 0.07, 6, 14), L.mat("#ff3b4e", 0.1, 0.5, 0.6), Vector3(0, 2.55, 0))
			s.rotation.x = PI / 2
			n.add_child(s)
			return {"node": n, "r": 0.9, "h": 3.4, "lie": 0.6, "pts": 60, "push": 1.1, "color": "#ffffff"}
	n.add_child(L.node(L.cyl(0.85, 0.85, 1.8, 16), L.mat("#e8423c", 0.25, 0.45, 0.3), Vector3(0, 0.9, 0)))
	for y in [0.45, 1.35]:
		var t := L.node(L.torus(0.86, 0.07, 6, 16), L.mat("#aab7c4", 0.7, 0.3), Vector3(0, y, 0))
		t.rotation.x = PI / 2
		n.add_child(t)
	return {"node": n, "r": 1.1, "h": 1.8, "lie": 0.85, "pts": 80, "push": 0.9, "color": "#ff6a2e"}

func add_prop(kind: String, x: float, z: float, y := 0.0) -> void:
	var p := _make_prop(kind)
	p.node.position = Vector3(x, y, z)
	p.node.rotation_order = EULER_ORDER_XYZ
	p.node.rotation.y = randf() * TAU
	add_child(p.node)
	p.merge({"kind": kind, "x": x, "y": y, "z": z, "x0": x, "y0": y, "z0": z, "v": Vector3.ZERO, "s": Vector3.ZERO, "awake": false, "down": false, "rot_y": p.node.rotation.y})
	props.append(p)

func _reset_prop(p: Dictionary) -> void:
	p.x = p.x0
	p.y = p.y0
	p.z = p.z0
	p.v = Vector3.ZERO
	p.awake = false
	p.down = false
	p.node.position = Vector3(p.x, p.y, p.z)
	p.node.rotation = Vector3(0, p.rot_y, 0)

func _hit_prop(p: Dictionary, dx: float, dz: float, ts: float, fx: float, fz: float, foot: bool) -> void:
	var d := Vector2(dx, dz).length()
	if d == 0:
		d = 1
	var nx := dx / d
	var nz := dz / d
	var s: float = maxf(5 if foot else 9, ts) * p.push
	p.v = Vector3((nx * 0.5 + fx * 0.75) * s, 4 + s * 0.2 + randf() * 3, (nz * 0.5 + fz * 0.75) * s)
	p.s = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 16
	p.awake = true
	for q in props:
		if not is_same(q, p) and not q.awake and q.y > p.y + 0.5 and absf(q.x - p.x) < 1.7 and absf(q.z - p.z) < 1.7:
			q.awake = true
			q.down = true
			q.v = Vector3.ZERO
	if p.down:
		return
	p.down = true
	smash_total += 1
	smash_streak += 1
	smash_timer = 0.8
	add_stunt(p.pts, "SMASH", true)
	burst(p.x, p.y + p.h * 0.5, p.z, p.color, 44 if p.kind == "barrel" else 14, 12 if p.kind == "barrel" else 7)
	g.sfx("boom" if p.kind == "barrel" else "smash")
	g.rumble(150 if p.kind == "barrel" else 70, 0.3 if p.kind == "barrel" else 0.14)
	if p.kind == "pin":
		pin_streak += 1
		if pin_streak == 7:
			add_stunt(500, "STRIKE!")
			burst(p.x, p.y + 4, p.z, "confetti", 60, 12)
			g.sfx("combo")
	elif smash_streak == 4:
		g.show_stunt("SMASH!", "+%d each" % p.pts, 1.1)
		stunt_event = 0.8
	elif smash_streak == 9:
		add_stunt(300, "DEMOLITION!")
		burst(p.x, p.y + 3, p.z, "confetti", 50, 12)
		g.sfx("combo")

func _update_props(dt: float) -> void:
	var foot: bool = g.on_foot()
	var at: Vector3 = g.foot_pos if foot else g.car_pos
	var ty: float = g.foot_jump if foot else g.car_y
	var ts: float = 6.0 if foot else absf(g.speed)
	var dir: float = 1.0 if foot else (1.0 if g.speed >= 0 else -1.0)
	var a: float = g.foot_heading if foot else g.heading
	var fx := -sin(a) * dir
	var fz := -cos(a) * dir
	smash_timer -= dt
	if smash_timer <= 0:
		smash_streak = 0
		pin_streak = 0
	for p in props:
		if p.awake:
			var v: Vector3 = p.v
			var s: Vector3 = p.s
			v.y -= 28 * dt
			p.x += v.x * dt
			p.z += v.z * dt
			p.y += v.y * dt
			p.node.rotation += s * dt
			if p.y <= 0:
				p.y = 0.0
				v.y = -v.y * 0.38 if v.y < -3 else 0.0
				v.x *= 0.82
				v.z *= 0.82
				s *= 0.7
				if Vector2(v.x, v.z).length() < 0.6 and v.y == 0:
					p.awake = false
					v.x = 0
					v.z = 0
					if p.kind == "crate" and randf() < 0.5:
						p.node.rotation = Vector3(0, p.rot_y, 0)
					else:
						p.node.rotation = Vector3(0, p.rot_y, PI / 2)
						p.y = p.lie
			p.v = v
			p.s = s
			p.node.position = Vector3(p.x, p.y, p.z)
		else:
			var dx: float = p.x - at.x
			var dz: float = p.z - at.z
			var reach: float = (0.8 if foot else 2.3) + p.r
			var d2 := dx * dx + dz * dz
			if d2 < reach * reach and ty < p.y + p.h and ts > (6.0 if p.down else 2.5):
				_hit_prop(p, dx, dz, ts, fx, fz, foot)
			elif p.down and d2 > 140 * 140:
				_reset_prop(p)

func _make_course() -> void:
	add_pad(0, -47, 0)
	add_pad(80, 85, 0)
	add_pad(-80, -90, 0)
	for s in [[0, -93, 0], [80, 35, PI], [-80, 83, PI / 2], [-120, -37, -PI / 2], [120, -115, 0.3]]:
		var r := add_ramp(s[0], s[1], s[2], {"len": 18.0, "height": 3.4})
		_rings_after(r, [24, 44], 8.5, 5.5)
	var mega := add_ramp(-40, 120, 0, {"len": 26.0, "width": 9.0, "height": 8.4})
	_rings_after(mega, [35, 60], 19, 6.8)
	add_pad(-40, 163, 0)
	# Sky dives: each tube ends in a glowing gate, a trail of rings and a landing target.
	for track in g.world.sky_tracks:
		var end: Vector3 = track.points[-1]
		var length := end.y / 13 * 38
		var road: float = roundf(end.x / 280.0) * 280.0
		var f := {"track": track, "end_x": end.x, "z0": end.z, "y0": end.y, "length": length, "road": road, "x": road, "z": end.z + length}
		finales.append(f)
		var u := 45.0
		while u < length - 40:
			var q := finale_at(f, u)
			var r := finale_at(f, u + 10)
			add_ring(q.x, q.y + 1.4, end.z + u, atan2(r.x - q.x, 10), 8)
			u += 62
		for spec in [[8.6, 0.8, "#43ffe6"], [10.2, 0.35, "#ff64aa"]]:
			add_child(L.node(L.torus(spec[0], spec[1], 8, 40), L.basic(spec[2]), Vector3(end.x, end.y + 6.7, end.z)))
		var k := 0
		for spec in [[15.0, "#e5484d"], [10.0, "#f4f6fb"], [5.0, "#e5484d"]]:
			var disc := L.node(L.circle(spec[0], 36), L.basic(spec[1]), Vector3(f.x, 0.09 + k * 0.02, f.z))
			disc.rotation.x = -PI / 2
			add_child(disc)
			k += 1
	glider = Node3D.new()
	for spec in [["#ff64aa", -4.2], ["#ffd34d", 0.0], ["#43ffe6", 4.2]]:
		var x: float = spec[1]
		var wing := L.box(4.1, 0.22, 2.8, L.mat(spec[0], 0.1, 0.6), x, 4.4 - absf(x) * 0.1, 0.4)
		wing.rotation.z = -signf(x) * 0.14
		glider.add_child(wing)
	for x in [-1.4, 1.4]:
		var strut := L.box(0.14, 2.8, 0.14, g.world.M.dark, x, 3, 0.4)
		strut.rotation.z = -x * 0.3
		glider.add_child(strut)
	glider.visible = false
	add_child(glider)
	for z in [150, 80, 10]:
		var k := add_ramp(120, z, 0, {"len": 15.0, "width": 9.0, "height": 2.8})
		_rings_after(k, [22], 7, 5)
	add_pad(120, 184, 0)
	for p in [[60, 40], [-40, -80], [-120, 120], [160, -40], [-80, 160]]:
		add_bouncer(p[0], p[1])
	for i in 8:
		add_prop("cone", 2.4 if i % 2 else -2.4, -8 - i * 4.5)  # slalom out of the start
	for i in 10:
		add_prop("cone", -60 + i * 13, -120 + (2.4 if i % 2 else -2.4))
	for row in 4:
		for k in row + 1:
			add_prop("pin", (k - row / 2.0) * 2.1, -159 - row * 2.2)  # strike zone below the first ramp
	for pair in [[3, 0.0], [2, 1.9], [1, 3.8]]:
		for k in pair[0]:
			add_prop("crate", -40 + (k - (pair[0] - 1) / 2.0) * 2, 15, pair[1])
	for p in [[-42.6, 27], [-37.4, 27], [-42.6, 3], [-37.4, 3]]:
		add_prop("barrel", p[0], p[1])
	for i in 6:
		add_prop("barrel", 120 + (2.4 if i % 2 else -2.4), -30 - i * 5)
	for i in 5:
		add_prop("crate", 80 + (2 if i % 2 else -2), 100 + i * 6)

func finale_at(f: Dictionary, u: float) -> Dictionary:
	var k := clampf(u / (f.length * 0.45), 0, 1)
	var e := k * k * (3 - 2 * k)
	return {"x": f.end_x + (f.road - f.end_x) * e, "y": f.y0 * maxf(0, 1 - u / f.length)}

# ---------------------------------------------------------------- traffic
func _make_traffic() -> void:
	var rng = g.world.rng
	var roads: Array = g.world.roads
	for i in 11:
		var axis := i % 2
		var dir := 1 if i % 4 < 2 else -1
		var road: float = roads[int(rng.next() * roads.size())]
		var color: String = ["#3ed4df", "#eac96d", "#93db7f", "#bb92e9"][i % 4]
		var model := Cars.build_plain(color, 0)
		model.scale = Vector3.ONE * 0.82
		var t := {"axis": axis, "dir": dir, "road": road, "along": rng.rnd(-170, 170), "speed": rng.rnd(10, 17), "node": model, "color": color, "y": 0.0}
		add_child(model)
		npcs.append(t)
	# no street traffic through a sky tube's entrance ramp: those cars take the next road over
	for n in npcs:
		for k in 8:
			var lane: float = n.road + n.dir * 4.5 if n.axis == 0 else n.road - n.dir * 4.5
			var crosses := false
			for t in g.world.sky_tracks:
				var e: Dictionary = t.entrance
				if (absf(lane - e.x) < e.width + 3) if n.axis == 0 else (lane > e.z0 - 3 and lane < e.z1 + 3 and absf(e.x) < 188):
					crosses = true
			if not crosses:
				break
			n.road -= 40
			if n.road < -160:
				n.road += 320
		_place_npc(n)

func _place_npc(n: Dictionary) -> void:
	var m: Node3D = n.node
	if n.axis == 0:
		m.position = Vector3(n.road + n.dir * 4.5, 0.05 + n.y, n.along)
		m.rotation.y = PI if n.dir == 1 else 0.0
	else:
		m.position = Vector3(n.along, 0.05 + n.y, n.road - n.dir * 4.5)
		m.rotation.y = -PI / 2 if n.dir == 1 else PI / 2

func update_traffic(dt: float) -> void:
	for n in npcs:
		var lane: float = n.road + n.dir * 4.5 if n.axis == 0 else n.road - n.dir * 4.5
		var ahead: float = ((g.car_pos.z if n.axis == 0 else g.car_pos.x) - n.along) * n.dir
		var in_way: bool = not g.on_foot() and g.car_y < 2.5 and ahead > 0 and ahead < 12 and absf((g.car_pos.x if n.axis == 0 else g.car_pos.z) - lane) < 4
		var m: Node3D = n.node
		if not in_way and not (g.on_foot() and not g.indoors() and Vector2(m.position.x - g.foot_pos.x, m.position.z - g.foot_pos.z).length() < 9):
			n.along += n.dir * n.speed * dt  # traffic stops for you
		if n.along > 188:
			n.along = -188.0
		if n.along < -188:
			n.along = 188.0
		n.y += clampf(ramp_height_at(m.position.x, m.position.z) - n.y, -14 * dt, 14 * dt)
		_place_npc(n)

# You cannot drive through the other cars.
func traffic_hit(px: float, pz: float) -> bool:
	if g.car_y > 2.2:
		return false
	for n in npcs:
		var q: Vector3 = n.node.position
		var ax: bool = n.axis == 0
		if absf((g.car_pos.x if ax else g.car_pos.z) - (q.x if ax else q.z)) < 3.6 and absf((g.car_pos.z if ax else g.car_pos.x) - (q.z if ax else q.x)) < 6.4:
			if Vector2(g.car_pos.x - q.x, g.car_pos.z - q.z).length() < Vector2(px - q.x, pz - q.z).length():
				return true
	return false

func traffic_near(r: float) -> Dictionary:
	for n in npcs:
		if Vector2(n.node.position.x - g.foot_pos.x, n.node.position.z - g.foot_pos.z).length() < r:
			return n
	return {}

# ---------------------------------------------------------------- sparks and confetti
func _make_fx() -> void:
	_fx_pos.resize(FX_MAX)
	_fx_vel.resize(FX_MAX)
	_fx_col.resize(FX_MAX)
	_fx_life.resize(FX_MAX)
	var mat := L.basic(Color.WHITE, 1.0, true)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # none filling the screen right at the camera
	mat.distance_fade_min_distance = 1.0
	mat.distance_fade_max_distance = 4.0
	_fx_mm = MultiMesh.new()
	_fx_mm.transform_format = MultiMesh.TRANSFORM_3D
	_fx_mm.use_colors = true
	_fx_mm.mesh = L.quad(0.8, 0.8)
	_fx_mm.instance_count = FX_MAX
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -999, 0))
	for i in FX_MAX:
		_fx_mm.set_instance_transform(i, hidden)
	var n := MultiMeshInstance3D.new()
	n.multimesh = _fx_mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-20000, -100, -20000), Vector3(40000, 3200, 40000))
	add_child(n)

func burst(x: float, y: float, z: float, color: String, n := 28, speed := 9.0) -> void:
	for i in n:
		var k := _fx_next
		_fx_next = (_fx_next + 1) % FX_MAX
		var c := Color(CONFETTI[i % CONFETTI.size()] if color == "confetti" else color)
		var a := randf() * TAU
		var u := randf() * 2 - 0.4
		var sp := speed * (0.35 + randf() * 0.75)
		_fx_pos[k] = Vector3(x, y, z)
		_fx_vel[k] = Vector3(cos(a) * sp * (1 - absf(u) * 0.3), maxf(0.2, u) * sp * 0.9 + 2, sin(a) * sp * (1 - absf(u) * 0.3))
		_fx_col[k] = c
		_fx_life[k] = 0.8 + randf() * 0.7

func update_fx(dt: float) -> void:
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -999, 0))
	for k in FX_MAX:
		if _fx_life[k] <= 0:
			continue
		_fx_life[k] -= dt
		if _fx_life[k] <= 0:
			_fx_mm.set_instance_transform(k, hidden)
			continue
		var v := _fx_vel[k]
		v.y -= 16 * dt
		_fx_vel[k] = v
		_fx_pos[k] += v * dt
		var f := maxf(0, 1 - dt * 1.1)
		_fx_col[k] = Color(_fx_col[k].r * f, _fx_col[k].g * f, _fx_col[k].b * f)
		_fx_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, _fx_pos[k]))
		_fx_mm.set_instance_color(k, _fx_col[k])

# ---------------------------------------------------------------- stunts
# Each one within 4.5 seconds of the last raises the multiplier.
func add_stunt(base: float, label: String, quiet := false) -> int:
	combo = combo + 1 if combo_time > 0 else 1
	combo_time = 4.5
	var mult := 1 + mini(combo - 1, 8) * 0.25
	var pts := roundi(base * mult)
	g.points += pts
	g.save_points()
	if not quiet:
		g.show_stunt("%s +%s" % [label, g.commas(pts)], "COMBO ×%s" % str(mult) if combo > 1 else "", 1.6)
		stunt_event = 1.2
	return pts

func launch_from_ramp(r: Dictionary) -> void:
	var kick := minf(26, absf(g.speed) * r.slope * 1.2 + 4.5)
	g.car_vy = kick
	g.on_ground = false
	g.airtime = 0.0
	g.air_spin = 0.0
	r.last = g.time
	g.speed = minf(g.car_stats.boost - 2, g.speed * 1.04)
	g.toast("🚀 MEGA LAUNCH!" if r.height > 6 else "🚀 RAMP LAUNCH!")
	g.rumble(120, 0.22)
	g.sfx("launch")
	burst(g.car_pos.x, g.car_y + 1, g.car_pos.z, "#ffd16d", 22, 8)

func land_car() -> void:
	var air: float = g.airtime
	var spins := int(absf(g.air_spin) / TAU + 0.12)
	g.airtime = 0.0
	g.air_spin = 0.0
	g.interiors.mission_event("air", air, spins)
	g.interiors.mission_event("spin", air, spins)
	g.story.air(air, spins)
	if air > 0.55:
		var base := int(air * 155)
		var label := "MEGA AIR" if air > 2 else "STUNT LANDING"
		if spins > 0:
			base += spins * 500
			label = "%d° SPIN" % (spins * 360)
		add_stunt(base, label)
		var big := spins > 0 or air > 1.4
		burst(g.car_pos.x, g.car_y + 0.5, g.car_pos.z, "confetti" if big else "#ffd16d", 46 if big else 20, 10)
		g.rumble(120, 0.26)
		g.sfx("land")
		if combo > 1:
			g.sfx("combo")
	elif air > 0.2:
		g.sfx("land")

func update(dt: float) -> void:
	combo_time = maxf(0, combo_time - dt)
	if combo_time <= 0:
		combo = 0
	var in_car: bool = not g.on_foot()
	for b in bouncers:
		b.cool -= dt
		b.squash = maxf(0, b.squash - dt * 3.2)
		b.top.scale.y = 1 - 0.55 * sin(b.squash * PI)
		b.ring.position.y = 1.02 - 0.3 * sin(b.squash * PI)
		if in_car and g.on_ground and b.cool <= 0 and g.car_y < 1.5 and Vector2(g.car_pos.x - b.x, g.car_pos.z - b.z).length() < 5.2:
			g.car_vy = 21.0
			g.on_ground = false
			g.airtime = 0.0
			g.air_spin = 0.0
			g.on_ramp = null
			b.cool = 1.0
			b.squash = 1.0
			g.toast("🌀 BOING!")
			g.rumble(140, 0.26)
			g.sfx("boing")
			burst(b.x, 1, b.z, "#ff64aa", 26, 9)
	for r in rings:
		r.node.rotation.z += dt * 0.5
		if r.cool > 0:
			r.cool -= dt
			if r.cool <= 0:
				r.node.visible = true
			continue
		if in_car and Vector3(g.car_pos.x - r.x, g.car_y + 1.4 - r.y, g.car_pos.z - r.z).length() < r.r * 0.85:
			r.cool = 4.0
			ring_total += 1
			r.node.visible = false
			g.boost_energy = minf(100, g.boost_energy + 25)
			if not g.on_ground:
				g.speed = minf(g.car_stats.boost, g.speed + 4)
			add_stunt(250, "RING!")
			burst(r.x, r.y, r.z, "confetti", 54, 12)
			g.rumble(90, 0.2)
			g.sfx("ring")
			g.flash_light(Color8(255, 210, 40), 300)
	for m in flames:
		m.visible = g.boosting
		if g.boosting:
			m.scale = Vector3(1, 0.8 + randf() * 0.5, 1)
	if stunt_event > 0:
		stunt_event -= dt
	if in_car and not g.on_ground and g.airtime > 0.45 and stunt_event <= 0:
		var deg := roundi(absf(g.air_spin) * 57.296 / 10) * 10
		g.show_stunt("AIR %.1fs" % g.airtime, "SPIN %d°" % deg if deg >= 90 else "", 0.25)
	_update_props(dt)
	update_fx(dt)

func update_ramps(dt: float) -> void:
	for i in range(ramps.size() - 1, -1, -1):
		var r: Dictionary = ramps[i]
		if r.temporary:
			r.life -= dt
			if r.life <= 0:
				r.node.queue_free()
				ramps.remove_at(i)
			elif r.life < 1:
				r.node.visible = int(g.time * 9) % 2 == 0

func update_orbs(dt: float) -> void:
	var target: Vector3 = g.foot_pos if g.on_foot() else g.car_pos
	for p in pickups:
		if p.collected:
			continue
		p.node.rotation.y += dt * 0.9
		p.node.position.y = 2.1 + sin(g.time * 2 + p.x) * 0.36
		if g.magnet_on and (g.on_foot() or g.car_y < 30):
			var dx: float = target.x - p.x
			var dz: float = target.z - p.z
			var dm := Vector2(dx, dz).length()
			var R := 32.0 if g.on_foot() else 58.0
			if dm < R and dm > 0.5:
				var k := minf(1, (10 + (1 - dm / R) * 46) * dt / dm)
				p.x += dx * k
				p.z += dz * k
				p.node.position.x = p.x
				p.node.position.z = p.z
				g.magnet_near = true
		if Vector2(target.x - p.x, target.z - p.z).length() < (2.6 if g.on_foot() else 4.2):
			p.collected = true
			p.node.visible = false
			g.orbs_got += 1
			g.points += 100
			g.rumble(70, 0.12)
			g.sfx("orb")
			burst(p.x, 2.2, p.z, "#43ffe6", 18, 7)
			g.flash_light(Color8(60, 255, 40), 350)
			g.toast("✦ ENERGY ORB %d/%d · +100" % [g.orbs_got, pickups.size()])
			if g.orbs_got == pickups.size():
				g.toast("🏆 ALL ORBS FOUND! CITY EXPLORER!")
			g.save_points()
