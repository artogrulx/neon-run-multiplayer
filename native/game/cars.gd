extends RefCounted
# Every car from City Run, built the same way as in the web game. The nose faces -Z.

const L = preload("res://game/lib.gd")
const PINK := Color("#f75d99")

# kit: extra body parts. cabin: [width, height, length, y, z] of the glass house.
const CARS := [
	{"id": "starter", "name": "Roadster", "price": 0, "color": "#f75d99", "top": 42.0, "accel": 24.0, "turn": 1.0, "boost": 62.0, "jump": 9.4},
	{"id": "leaf", "name": "Nissan Leaf 2011", "price": 32000, "color": "#4fb4e6", "top": 33.3, "accel": 23.0, "turn": 1.15, "boost": 60.6, "jump": 9.2, "model": true, "hatch": true, "no_spoiler": true, "cabin": [1.08, 1.36, 1.55, 2.06, 0.85]},
	{"id": "prius", "name": "Toyota Prius V", "price": 9000, "color": "#f4f6f8", "top": 38.0, "accel": 21.0, "turn": 1.0, "boost": 55.0, "jump": 9.2, "kit": "prius", "shape": "priusv", "hatch": true, "no_spoiler": true, "cabin": [1.05, 1.55, 1.7, 2.15, 0.82]},
	{"id": "rav4", "name": "Toyota RAV4", "price": 15000, "color": "#8f9aa5", "top": 44.0, "accel": 26.0, "turn": 0.95, "boost": 64.0, "jump": 9.8, "scale": [1, 1.02, 1], "kit": "rav4", "shape": "suv", "hatch": true, "no_spoiler": true, "cabin": [1.12, 1.7, 1.65, 2.2, 0.72]},
	{"id": "sprint", "name": "Sprinter", "price": 2500, "color": "#ffb23e", "top": 46.0, "accel": 28.0, "turn": 1.05, "boost": 66.0, "jump": 9.8, "wing": 1, "stripe": "#ffffff"},
	{"id": "drift", "name": "Drift King", "price": 6000, "color": "#43b0ff", "top": 48.0, "accel": 28.0, "turn": 1.3, "boost": 68.0, "jump": 10.0, "wing": 1, "scale": [1.03, 1, 1], "stripe": "#10203a"},
	{"id": "thunder", "name": "Thunder GT", "price": 12000, "color": "#5fd84a", "top": 54.0, "accel": 31.0, "turn": 1.1, "boost": 72.0, "jump": 10.4, "wing": 2, "scale": [1.06, 0.97, 1.03], "stripe": "#10203a"},
	{"id": "skycar", "name": "Sky Hover (flies)", "price": 25000, "color": "#43d6ff", "top": 72.0, "accel": 42.0, "turn": 1.3, "boost": 100.0, "jump": 12.0, "scale": [1.06, 0.86, 1.08], "stripe": "#ffffff", "kit": "hover", "fly": true, "cabin": [0.95, 0.7, 1.0, 1.72, 0.2]},
	{"id": "ram", "name": "Dodge Ram 1500", "price": 15000, "color": "#b3141d", "top": 55.0, "accel": 32.0, "turn": 0.95, "boost": 76.0, "jump": 9.6, "scale": [1.15, 1.18, 1.14], "kit": "ram", "shape": "ram", "hatch": true, "no_spoiler": true, "cabin": [1.12, 1.22, 0.82, 2.44, -0.3]},
	{"id": "phantom", "name": "Phantom", "price": 25000, "color": "#2a2f3d", "top": 60.0, "accel": 34.0, "turn": 1.2, "boost": 78.0, "jump": 10.8, "wing": 2, "scale": [1.06, 0.93, 1.05], "stripe": "#a38bff"},
	{"id": "apex", "name": "Apex X", "price": 50000, "color": "#ff3b4e", "top": 66.0, "accel": 38.0, "turn": 1.35, "boost": 86.0, "jump": 11.4, "wing": 3, "scale": [1.08, 0.92, 1.08], "stripe": "#ffd34d"},
	{"id": "r34", "name": "Skyline R34", "price": 55000, "color": "#2a62d6", "top": 66.0, "accel": 37.0, "turn": 1.4, "boost": 85.0, "jump": 11.0, "scale": [1.02, 0.98, 1], "kit": "r34", "shape": "gtr", "cabin": [1.05, 1.0, 0.95, 1.82, 0.55]},
	{"id": "mustang", "name": "Ford Mustang GT", "price": 62000, "color": "#1d4fd1", "top": 68.0, "accel": 40.0, "turn": 1.15, "boost": 88.0, "jump": 11.2, "scale": [1.08, 1, 1.04], "stripe": "#f2f2f2", "kit": "mustang", "shape": "muscle", "cabin": [1.02, 0.95, 1.05, 1.82, 0.6]},
	{"id": "gtr", "name": "GT-R 2011", "price": 70000, "color": "#aab4bd", "top": 69.0, "accel": 40.0, "turn": 1.45, "boost": 90.0, "jump": 11.2, "scale": [1.06, 0.96, 1.05], "kit": "gtr", "shape": "gtr", "cabin": [1.0, 0.9, 1.0, 1.78, 0.45]},
	{"id": "m4", "name": "M4 Competition", "price": 85000, "color": "#0f8f55", "top": 70.0, "accel": 40.0, "turn": 1.4, "boost": 90.0, "jump": 11.4, "scale": [1.02, 1, 1.02], "kit": "m4", "shape": "muscle"},
	{"id": "hellcat", "name": "Hellcat", "price": 100000, "color": "#6b2ea8", "top": 74.0, "accel": 44.0, "turn": 0.95, "boost": 94.0, "jump": 11.2, "scale": [1.1, 1, 1.05], "kit": "hellcat", "shape": "muscle", "cabin": [1.05, 1.0, 1.1, 1.82, 0.55]},
	{"id": "gt3rs", "name": "GT3 RS", "price": 130000, "color": "#ffd400", "top": 72.0, "accel": 42.0, "turn": 1.55, "boost": 95.0, "jump": 11.6, "scale": [1.07, 0.93, 1.04], "kit": "gt3", "shape": "wedge", "cabin": [0.96, 0.92, 0.95, 1.79, 0.35]},
	{"id": "fordgt", "name": "Ford GT", "price": 145000, "color": "#1b4bd8", "top": 78.0, "accel": 44.0, "turn": 1.35, "boost": 100.0, "jump": 11.6, "scale": [1.07, 0.86, 1.06], "stripe": "#f2f2f2", "kit": "fordgt", "shape": "wedge", "cabin": [0.88, 0.74, 0.9, 1.72, 0.2]},
	{"id": "f40", "name": "Ferrari F40", "price": 160000, "color": "#d40000", "top": 77.0, "accel": 43.0, "turn": 1.2, "boost": 98.0, "jump": 11.6, "scale": [1.02, 0.84, 1], "kit": "f40", "shape": "wedge", "cabin": [0.9, 0.74, 0.78, 1.71, 0.1]},
	{"id": "svj", "name": "Aventador SVJ", "price": 220000, "color": "#ff6a00", "top": 80.0, "accel": 45.0, "turn": 1.4, "boost": 104.0, "jump": 11.8, "scale": [1.08, 0.82, 1.06], "kit": "svj", "shape": "wedge", "cabin": [0.9, 0.72, 0.85, 1.71, -0.3]},
	{"id": "tesla", "name": "Tesla Roadster", "price": 250000, "color": "#d9dde2", "top": 82.0, "accel": 52.0, "turn": 1.45, "boost": 108.0, "jump": 11.8, "scale": [1.04, 0.86, 1.04], "kit": "tesla", "cabin": [1.0, 0.62, 1.05, 1.7, 0.1]},
	{"id": "vision", "name": "Vision Next 100", "price": 300000, "color": "#c9d3dc", "top": 80.0, "accel": 46.0, "turn": 1.5, "boost": 105.0, "jump": 11.8, "scale": [1.02, 0.8, 1.15], "kit": "vision", "cabin": [1.0, 0.7, 1.35, 1.7, 0.1]},
	{"id": "jesko", "name": "Jesko Absolut", "price": 380000, "color": "#f4f6f8", "top": 86.0, "accel": 47.0, "turn": 1.25, "boost": 110.0, "jump": 12.0, "scale": [1.06, 0.84, 1.12], "kit": "jesko", "shape": "wedge", "cabin": [0.9, 0.72, 1.0, 1.71, 0.2]},
	{"id": "chiron", "name": "Chiron", "price": 450000, "color": "#0d2d73", "top": 84.0, "accel": 49.0, "turn": 1.2, "boost": 112.0, "jump": 12.0, "scale": [1.1, 0.88, 1.08], "kit": "chiron", "shape": "wedge", "cabin": [0.92, 0.8, 0.95, 1.74, 0.1]},
	{"id": "solus", "name": "Solus GT", "price": 600000, "color": "#ff6a00", "top": 88.0, "accel": 50.0, "turn": 1.7, "boost": 114.0, "jump": 12.2, "scale": [0.95, 0.8, 1.02], "kit": "solus", "shape": "wedge", "cabin": [0.55, 0.7, 0.8, 1.7, 0.2]},
]

const SHAPES := {
	"ram": {"top": [[0, 1.66], [0.05, 1.9], [0.57, 1.95], [0.62, 1.45], [0.97, 1.45], [1, 1.38]], "bot": [[0, 0.78], [0.1, 0.64], [0.9, 0.64], [1, 0.8]], "hw": [[0, 1.7], [0.14, 1.9], [0.86, 1.92], [1, 1.86]]},
	"suv": {"top": [[0, 1.3], [0.06, 1.62], [0.3, 1.82], [0.9, 1.88], [1, 1.78]], "bot": [[0, 0.84], [0.1, 0.72], [0.9, 0.72], [1, 0.86]], "hw": [[0, 1.7], [0.15, 1.88], [0.85, 1.9], [1, 1.84]]},
	"priusv": {"top": [[0, 1.1], [0.07, 1.36], [0.3, 1.62], [0.9, 1.74], [1, 1.62]], "bot": [[0, 0.7], [0.1, 0.56], [0.9, 0.56], [1, 0.72]], "hw": [[0, 1.46], [0.18, 1.8], [0.8, 1.86], [1, 1.74]]},
	"sport": {"top": [[0, 1.14], [0.07, 1.28], [0.4, 1.44], [0.86, 1.47], [1, 1.34]], "bot": [[0, 0.72], [0.1, 0.58], [0.9, 0.58], [1, 0.66]], "hw": [[0, 1.5], [0.2, 1.8], [0.7, 1.84], [1, 1.7]]},
	"muscle": {"top": [[0, 1.22], [0.08, 1.36], [0.4, 1.47], [0.86, 1.52], [1, 1.44]], "bot": [[0, 0.72], [0.1, 0.58], [0.9, 0.58], [1, 0.66]], "hw": [[0, 1.62], [0.2, 1.84], [0.7, 1.88], [1, 1.8]]},
	"wedge": {"top": [[0, 1.0], [0.1, 1.18], [0.45, 1.38], [0.9, 1.42], [1, 1.3]], "bot": [[0, 0.68], [0.1, 0.56], [0.9, 0.56], [1, 0.64]], "hw": [[0, 1.4], [0.2, 1.8], [0.7, 1.9], [1, 1.78]]},
	"gtr": {"top": [[0, 1.16], [0.08, 1.3], [0.42, 1.46], [0.86, 1.5], [1, 1.42]], "bot": [[0, 0.72], [0.1, 0.58], [0.9, 0.58], [1, 0.7]], "hw": [[0, 1.6], [0.2, 1.84], [0.7, 1.9], [1, 1.86]]},
}

static var _cache := {}

static func find(id: String) -> Dictionary:
	for c in CARS:
		if c.id == id:
			return c
	return CARS[0]

# ---------------------------------------------------------------- the smooth bodywork
static func plin(u: float, pts: Array) -> float:
	for i in range(1, pts.size()):
		if u <= pts[i][0]:
			var a: Array = pts[i - 1]
			var b: Array = pts[i]
			var t: float = (u - a[0]) / maxf(0.00001, b[0] - a[0])
			return a[1] + (b[1] - a[1]) * t * t * (3 - 2 * t)
	return pts[-1][1]

# A shell of rounded cross-sections along z. sec(u) returns [z, centre y, half height, half width, roof taper].
static func loft(m_count: int, ring: int, n: float, sec: Callable, roof: bool) -> ArrayMesh:
	var pos := PackedVector3Array()
	var i0: Array[int] = []
	var i1: Array[int] = []
	var ex := 2.0 / n
	for i in m_count:
		var q: Array = sec.call(float(i) / (m_count - 1))
		for k in ring:
			var a := float(k) / ring * TAU
			var c := cos(a)
			var s := sin(a)
			var px := signf(c) * pow(absf(c), ex)
			var py := signf(s) * pow(absf(s), ex)
			pos.append(Vector3(q[3] * px * (1.0 - q[4] * (py + 1.0) / 2.0), q[1] + q[2] * py, q[0]))
	for i in m_count - 1:
		for k in ring:
			var a := i * ring + k
			var b := i * ring + (k + 1) % ring
			var c := (i + 1) * ring + k
			var d := (i + 1) * ring + (k + 1) % ring
			if roof and sin((k + 0.5) / ring * TAU) > 0.8:
				i1.append_array([a, b, c, b, d, c])
			else:
				i0.append_array([a, b, c, b, d, c])
	for end in [0, m_count - 1]:
		var base := pos.size()
		var from: int = end * ring
		var q: Array = sec.call(float(end) / (m_count - 1))
		for k in ring:
			pos.append(pos[from + k])
		pos.append(Vector3(0, q[1], q[0]))
		var ci := base + ring
		for k in ring:
			var a := base + k
			var b := base + (k + 1) % ring
			if end == 0:
				i0.append_array([b, a, ci])
			else:
				i0.append_array([a, b, ci])
	var nor := PackedVector3Array()
	nor.resize(pos.size())
	for list in [i0, i1]:
		for t in range(0, list.size(), 3):
			var f: Vector3 = (pos[list[t + 1]] - pos[list[t]]).cross(pos[list[t + 2]] - pos[list[t]])
			for j in 3:
				nor[list[t + j]] += f
	for i in nor.size():
		nor[i] = nor[i].normalized()
	var mesh := ArrayMesh.new()
	for list in [i0, i1]:
		if list.is_empty():
			continue
		var idx := PackedInt32Array()
		for t in range(0, list.size(), 3):  # Godot's front faces wind the other way round from the web game
			idx.append_array([list[t], list[t + 2], list[t + 1]])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = nor
		arrays[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func body_mesh(shape: String, detail := 2) -> ArrayMesh:
	var key := "body_%s%d" % [shape, detail]
	if not _cache.has(key):
		var sh: Dictionary = SHAPES[shape]
		_cache[key] = loft([10, 18, 30][detail], [12, 20, 32][detail], 3.6, func(u: float) -> Array:
			var top := plin(u, sh.top)
			var bot := plin(u, sh.bot)
			return [-3.55 + 7.1 * u, (top + bot) / 2.0, (top - bot) / 2.0, plin(u, sh.hw), 0.0], false)
	return _cache[key]

static func cabin_mesh(hatch: bool, detail := 2) -> ArrayMesh:
	var key := "cabin_%s%d" % [hatch, detail]
	if not _cache.has(key):
		var top: Array = [[0, -0.425], [0.26, 0.27], [0.42, 0.425], [0.7, 0.42], [0.9, 0.3], [1, 0.02]] if hatch else [[0, -0.425], [0.2, 0.02], [0.45, 0.425], [0.8, 0.425], [1, 0.0]]
		var hw: Array = [[0, 1.1], [0.2, 1.4], [0.85, 1.475], [1, 1.3]]
		_cache[key] = loft([8, 14, 22][detail], [10, 16, 24][detail], 3.0, func(u: float) -> Array:
			var t := plin(u, top)
			return [-1.625 + 3.25 * u, (t - 0.425) / 2.0, (t + 0.425) / 2.0, plin(u, hw), 0.22], true)
	return _cache[key]

# ---------------------------------------------------------------- the Nissan Leaf's real model
static func leaf_meshes() -> Dictionary:
	if _cache.has("leaf"):
		return _cache.leaf
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/leaf.json"))
	var bytes := FileAccess.get_file_as_bytes("res://assets/leaf.bin")
	var read := func(list: Array, base: int) -> Dictionary:
		var out := {}
		var o := base
		for h in list:
			var v := int(h.v)
			var t := int(h.t)
			var pos := PackedVector3Array()
			var nor := PackedVector3Array()
			pos.resize(v)
			nor.resize(v)
			for i in v:
				pos[i] = Vector3(bytes.decode_s16(o + i * 6), bytes.decode_s16(o + i * 6 + 2), bytes.decode_s16(o + i * 6 + 4)) / 8192.0
			o += v * 6 + (4 - (v * 6) % 4) % 4
			for i in v:
				nor[i] = Vector3(bytes.decode_s8(o + i * 3), bytes.decode_s8(o + i * 3 + 1), bytes.decode_s8(o + i * 3 + 2)).normalized()
			o += v * 3 + (4 - (v * 3) % 4) % 4
			var idx := PackedInt32Array()
			idx.resize(t * 3)
			for i in t:
				idx[i * 3] = bytes.decode_u16(o + i * 6)
				idx[i * 3 + 1] = bytes.decode_u16(o + i * 6 + 4)
				idx[i * 3 + 2] = bytes.decode_u16(o + i * 6 + 2)
			o += t * 6 + (4 - (t * 6) % 4) % 4
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = pos
			arrays[Mesh.ARRAY_NORMAL] = nor
			arrays[Mesh.ARRAY_INDEX] = idx
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			out[h.m] = mesh
		return out
	_cache.leaf = {"meta": meta, "body": read.call(meta.body, 0), "wheel": read.call(meta.wheel, int(meta.bodyLen))}
	return _cache.leaf

# ---------------------------------------------------------------- number plates: the picture on the left, CITY RUN beside it
static func plate(scale_by := 1.0) -> Node3D:
	var n := Node3D.new()
	var add := func(node: GeometryInstance3D) -> void:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(node)
	add.call(L.node(L.quad(0.8, 0.4), L.basic("#f2f2ea")))
	var ink := L.basic("#1d2a3a")
	for q in [[0.784, 0.016, 0.0, 0.19], [0.784, 0.016, 0.0, -0.19], [0.016, 0.38, -0.39, 0.0], [0.016, 0.38, 0.39, 0.0]]:
		add.call(L.node(L.quad(q[0], q[1]), ink, Vector3(q[2], q[3], 0.002)))
	if not _cache.has("plate_pic"):
		var pm := StandardMaterial3D.new()
		pm.albedo_texture = load("res://assets/plate.jpg")
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_cache.plate_pic = pm
	add.call(L.node(L.quad(0.237, 0.344), _cache.plate_pic, Vector3(-0.25, 0, 0.004)))
	var text := Label3D.new()
	text.text = "CITY\nRUN"
	text.font_size = 64
	text.pixel_size = 0.0022
	text.outline_size = 0
	text.modulate = Color("#1d2a3a")
	text.line_spacing = -12
	text.shaded = false
	text.position = Vector3(0.13, 0, 0.005)
	add.call(text)
	n.scale = Vector3.ONE * scale_by
	return n

# ---------------------------------------------------------------- wheels
static func _rig(detail: int, side: float) -> Dictionary:
	var steer := Node3D.new()
	var mount := Node3D.new()
	var spin := Node3D.new()
	steer.add_child(mount)
	mount.add_child(spin)
	mount.rotation.y = 0.0 if side > 0 else PI
	return {"steer": steer, "mount": mount, "spin": spin, "side": side, "rad": 0.77, "front": false}

static func _part(parent: Node3D, mesh: Mesh, material: Material, x := 0.0, turn := true) -> void:
	var n := L.node(mesh, material, Vector3(x, 0, 0))
	if turn:
		n.rotation.z = PI / 2
	parent.add_child(n)

static func _stock_wheel(rig: Dictionary, detail: int) -> void:
	var seg: int = [10, 18, 28][detail]
	var rim := L.mat("#d4dce1", 1.0, 0.16)
	var key := "tyre%d" % detail
	if not _cache.has(key):
		_cache[key] = L.lathe([[0.47, -0.26], [0.68, -0.26], [0.75, -0.2], [0.77, -0.08], [0.77, 0.08], [0.75, 0.2], [0.68, 0.26], [0.47, 0.26]], seg)
	_part(rig.spin, _cache[key], L.mat("#0e1115", 0, 0.92))
	_part(rig.spin, L.cyl(0.47, 0.47, 0.5, seg, true), L.mat("#1b2127", 0.7, 0.4))
	_part(rig.spin, L.cyl(0.43, 0.43, 0.04, seg), rim, 0.2)
	_part(rig.spin, L.cyl(0.1, 0.1, 0.07, seg), rim, 0.25)
	var spokes: int = [4, 6, 9][detail]
	for i in spokes:
		var p := Node3D.new()
		p.rotation.x = float(i) / spokes * TAU
		p.add_child(L.box(0.05, 0.34, 0.1, rim, 0.23, 0.25, 0))
		rig.spin.add_child(p)
	if detail > 0:
		_part(rig.spin, L.cyl(0.36, 0.36, 0.05, seg), L.mat("#59616a", 0.8, 0.4), 0.1)
		rig.mount.add_child(L.box(0.12, 0.3, 0.22, L.mat("#c8262c", 0.2, 0.5), 0.1, 0.12, -0.3))

# ---------------------------------------------------------------- extra body parts for each model
static func _boxes(x: Node3D, list: Array) -> void:
	for q in list:
		x.add_child(L.box(q[0], q[1], q[2], q[3], q[4], q[5], q[6]))

static func _pipe(x: Node3D, radius: float, length: float, seg: int, material: Material, px: float, py: float, pz: float) -> void:
	var e := L.node(L.cyl(radius, radius, length, seg), material, Vector3(px, py, pz))
	e.rotation.x = PI / 2
	x.add_child(e)

static func _kit(x: Node3D, kit: String, paint: Material) -> void:
	var carbon := L.mat("#10151b", 0.25, 0.5)
	var black := L.mat("#0b0e12", 0.2, 0.7)
	var chrome := L.mat("#d3dce2", 0.9, 0.2)
	var white := L.mat("#f2f2f2", 0.1, 0.5)
	var red := L.basic("#ff2438")
	var cyan := L.basic("#43ffe6")
	var lamp := L.basic("#f4fbff")
	var glassroof := L.mat("#1b3a4d", 0.9, 0.08)
	var yellow := L.mat("#ffd800", 0.2, 0.4)
	var blue := L.basic("#2aa0ff")
	match kit:
		"mustang":
			_boxes(x, [[2.3, 0.4, 0.1, black, 0, 1.05, -3.64], [1.6, 0.06, 0.12, chrome, 0, 1.25, -3.65], [0.34, 0.2, 0.12, chrome, 0, 1.05, -3.67], [0.8, 0.2, 1.3, black, 0, 1.58, -1.7], [0.14, 0.2, 0.12, black, -0.28, 1.58, -1.1], [0.14, 0.2, 0.12, black, 0.28, 1.58, -1.1],
				[0.7, 0.26, 0.1, lamp, -1.35, 1.22, -3.64], [0.7, 0.26, 0.1, lamp, 1.35, 1.22, -3.64], [3.4, 0.1, 0.6, black, 0, 0.44, -3.58], [3.5, 0.1, 0.45, black, 0, 1.62, 3.3], [0.1, 0.12, 3.2, white, -1.9, 0.78, 0], [0.1, 0.12, 3.2, white, 1.9, 0.78, 0]])
			for px in [-1.35, 1.35]:
				for dz in [-0.18, 0.0, 0.18]:
					_boxes(x, [[0.5, 0.1, 0.12, red, px, 1.1 + dz, 3.64]])
			for px in [-1.1, -0.6, 0.6, 1.1]:
				_pipe(x, 0.13, 0.3, 16, chrome, px, 0.7, 3.68)
		"fordgt":
			_boxes(x, [[0.18, 0.7, 2.1, carbon, -1.25, 2.08, 2.1], [0.18, 0.7, 2.1, carbon, 1.25, 2.08, 2.1], [0.9, 0.06, 3.2, carbon, 0, 2.2, 0.5], [0.1, 0.5, 2.7, black, -1.85, 0.95, 0.4], [0.1, 0.5, 2.7, black, 1.85, 0.95, 0.4],
				[1.6, 0.5, 0.1, black, 0, 1.05, -3.62], [0.5, 0.1, 0.1, lamp, -1.15, 1.24, -3.6], [0.5, 0.1, 0.1, lamp, 1.15, 1.24, -3.6], [3.8, 0.1, 0.8, carbon, 0, 0.4, -3.58], [3.4, 0.1, 0.9, carbon, 0, 2.05, 3.1], [1.6, 0.25, 0.12, black, 0, 0.9, 3.65], [0.06, 0.2, 0.5, white, -0.7, 1.9, -0.2], [0.06, 0.2, 0.5, white, 0.7, 1.9, -0.2],
				[0.34, 0.34, 0.12, red, -1.35, 1.2, 3.64], [0.34, 0.34, 0.12, red, 1.35, 1.2, 3.64]])
			for px in [-0.3, 0.3]:
				_pipe(x, 0.14, 0.3, 16, chrome, px, 0.95, 3.68)
		"ram":  # a big pickup: open bed, crosshair grille, chrome bumpers, tow mirrors
			_boxes(x, [[2.15, 0.09, 1.7, paint, 0, 3.0, -0.12], [0.18, 0.62, 2.7, paint, -1.76, 1.72, 2.17], [0.18, 0.62, 2.7, paint, 1.76, 1.72, 2.17], [3.7, 0.62, 0.18, paint, 0, 1.72, 3.52],
				[3.3, 0.05, 2.6, black, 0, 1.47, 2.17], [0.22, 0.08, 2.74, black, -1.76, 2.06, 2.17], [0.22, 0.08, 2.74, black, 1.76, 2.06, 2.17],
				[2.3, 0.8, 0.12, black, 0, 1.34, -3.6], [2.4, 0.1, 0.14, chrome, 0, 1.34, -3.64], [0.12, 0.82, 0.14, chrome, 0, 1.34, -3.64], [2.5, 0.1, 0.14, chrome, 0, 1.78, -3.63],
				[3.75, 0.34, 0.34, chrome, 0, 0.8, -3.55], [3.75, 0.3, 0.34, chrome, 0, 0.8, 3.56], [0.3, 0.14, 3.0, black, -1.98, 0.62, 0], [0.3, 0.14, 3.0, black, 1.98, 0.62, 0]])
			for sx in [-1, 1]:
				_boxes(x, [[0.55, 0.36, 0.12, lamp, sx * 1.45, 1.5, -3.62], [0.2, 0.6, 0.12, red, sx * 1.68, 1.75, 3.63], [0.26, 0.5, 0.22, black, sx * 2.06, 2.2, -1.25], [0.3, 0.07, 0.08, black, sx * 1.85, 2.1, -1.25]])
		"rav4":
			_boxes(x, [[2.1, 0.5, 0.1, black, 0, 1.3, -3.62], [2.2, 0.07, 0.12, chrome, 0, 1.58, -3.63], [3.5, 0.32, 0.3, black, 0, 0.82, -3.5], [3.5, 0.32, 0.3, black, 0, 0.82, 3.5], [2.6, 0.3, 0.14, chrome, 0, 0.62, -3.66],
				[0.14, 0.2, 3.1, black, -1.93, 0.8, 0], [0.14, 0.2, 3.1, black, 1.93, 0.8, 0], [0.16, 0.1, 1.5, black, -1.93, 1.5, -2.22], [0.16, 0.1, 1.5, black, 1.93, 1.5, -2.22], [0.16, 0.1, 1.5, black, -1.93, 1.5, 2.22], [0.16, 0.1, 1.5, black, 1.93, 1.5, 2.22],
				[0.09, 0.1, 3.0, black, -0.98, 2.9, 0.55], [0.09, 0.1, 3.0, black, 0.98, 2.9, 0.55], [2.3, 0.12, 0.5, paint, 0, 2.86, 2.55], [1.0, 0.08, 0.12, red, 0, 2.78, 2.84]])
			for sx in [-1, 1]:
				_boxes(x, [[0.78, 0.26, 0.14, lamp, sx * 1.38, 1.62, -3.56], [0.24, 0.55, 0.14, red, sx * 1.7, 1.6, 3.55], [0.3, 0.18, 0.4, paint, sx * 2.02, 2.15, -1.4], [0.5, 0.08, 0.08, black, sx * 1.2, 1.18, -3.64]])
		"prius":
			_boxes(x, [[1.9, 0.34, 0.1, black, 0, 0.95, -3.62], [0.56, 0.34, 0.08, blue, 0, 1.45, -3.62], [3.0, 0.3, 0.2, black, 0, 0.88, 3.5], [2.8, 0.12, 0.9, paint, 0, 2.7, 2.8], [0.9, 0.08, 0.14, red, 0, 2.62, 3.22], [0.5, 0.3, 0.06, blue, 0, 1.62, 3.6],
				[2.2, 0.3, 0.1, black, 0, 1.2, 3.64]])
			for sx in [-1, 1]:
				_boxes(x, [[0.82, 0.22, 0.14, lamp, sx * 1.32, 1.52, -3.56], [0.24, 0.55, 0.14, red, sx * 1.76, 1.62, 3.55], [0.3, 0.18, 0.4, paint, sx * 1.98, 2.1, -1.3]])
		"gt3":
			_boxes(x, [[3.9, 0.1, 0.9, carbon, 0, 0.42, -3.65], [0.12, 0.14, 4.6, carbon, -1.86, 0.45, 0], [0.12, 0.14, 4.6, carbon, 1.86, 0.45, 0], [2.5, 0.05, 2.4, carbon, 0, 2.28, 0.4],
				[0.7, 0.04, 0.5, black, -0.7, 1.5, -2.5], [0.7, 0.04, 0.5, black, 0.7, 1.5, -2.5], [0.12, 0.9, 0.14, carbon, -1.1, 2.2, 3.1], [0.12, 0.9, 0.14, carbon, 1.1, 2.2, 3.1],
				[3.7, 0.12, 0.8, carbon, 0, 2.7, 3.1], [0.08, 0.4, 0.9, carbon, -1.85, 2.6, 3.1], [0.08, 0.4, 0.9, carbon, 1.85, 2.6, 3.1], [2.6, 0.15, 0.5, black, 0, 0.5, 3.6]])
		"m4":
			_boxes(x, [[0.75, 0.5, 0.1, black, -0.5, 1.12, -3.62], [0.75, 0.5, 0.1, black, 0.5, 1.12, -3.62], [1.9, 0.05, 0.1, chrome, 0, 1.4, -3.62], [2.6, 0.05, 2.6, carbon, 0, 2.28, 0.4],
				[3.1, 0.12, 0.4, carbon, 0, 1.6, 3.25], [3.7, 0.1, 0.6, carbon, 0, 0.42, -3.55], [0.3, 0.18, 0.3, carbon, -1.65, 1.75, -0.9], [0.3, 0.18, 0.3, carbon, 1.65, 1.75, -0.9]])
			for px in [-1.0, -0.55, 0.55, 1.0]:
				_boxes(x, [[0.28, 0.28, 0.3, chrome, px, 0.72, 3.62]])
		"hellcat":
			_boxes(x, [[1.1, 0.28, 1.4, black, 0, 1.62, -1.5], [0.28, 0.03, 3, white, -0.55, 1.5, -1.9], [0.28, 0.03, 3, white, 0.55, 1.5, -1.9], [3.5, 0.14, 0.5, black, 0, 1.62, 3.35],
				[2.2, 0.35, 0.1, black, 0, 1.0, -3.62], [0.55, 0.22, 0.1, lamp, -1.3, 1.25, -3.62], [0.55, 0.22, 0.1, lamp, 1.3, 1.25, -3.62], [0.12, 0.16, 4, white, -1.9, 0.85, 0], [0.12, 0.16, 4, white, 1.9, 0.85, 0]])
		"svj":
			_boxes(x, [[0.16, 0.75, 0.25, carbon, -1.2, 2.1, 3.2], [0.16, 0.75, 0.25, carbon, 1.2, 2.1, 3.2], [3.9, 0.12, 0.95, carbon, 0, 2.55, 3.1], [0.1, 0.55, 1.1, carbon, -1.95, 2.45, 3.1], [0.1, 0.55, 1.1, carbon, 1.95, 2.45, 3.1],
				[1.8, 0.08, 1.8, black, 0, 1.5, 1.9], [1.7, 0.04, 0.1, carbon, 0, 1.56, 1.4], [1.7, 0.04, 0.1, carbon, 0, 1.56, 1.9], [1.7, 0.04, 0.1, carbon, 0, 1.56, 2.4], [0.1, 0.35, 1.1, black, -1.84, 1.0, 0.6], [0.1, 0.35, 1.1, black, 1.84, 1.0, 0.6],
				[0.7, 0.08, 0.12, lamp, -1.1, 1.28, -3.6], [0.7, 0.08, 0.12, lamp, 1.1, 1.28, -3.6], [3.9, 0.1, 0.8, carbon, 0, 0.4, -3.6], [2.4, 0.25, 0.5, black, 0, 0.55, 3.6]])
		"chiron":
			_boxes(x, [[0.7, 0.04, 5, carbon, 0, 1.5, -0.8], [0.9, 0.04, 3, carbon, 0, 2.1, 0.1], [0.1, 0.4, 3.4, carbon, -1.84, 1.05, 0.6], [0.1, 0.4, 3.4, carbon, 1.84, 1.05, 0.6],
				[1, 0.6, 0.1, chrome, 0, 1.1, -3.62], [0.7, 0.4, 0.12, black, 0, 1.1, -3.63], [3.3, 0.1, 0.1, red, 0, 1.35, 3.62], [3.6, 0.1, 1, carbon, 0, 1.95, 3], [0.12, 0.45, 0.14, carbon, -1.2, 1.75, 3], [0.12, 0.45, 0.14, carbon, 1.2, 1.75, 3],
				[0.5, 0.3, 0.3, chrome, 0, 0.8, 3.65], [3.9, 0.1, 0.7, carbon, 0, 0.4, -3.55]])
		"f40":
			_boxes(x, [[0.12, 0.8, 0.14, black, -1.3, 2.1, 3.2], [0.12, 0.8, 0.14, black, 1.3, 2.1, 3.2], [3.6, 0.1, 0.85, black, 0, 2.55, 3.2], [2.3, 0.06, 1.9, black, 0, 1.52, 2.2],
				[2.3, 0.05, 0.12, black, 0, 1.58, 1.6], [2.3, 0.05, 0.12, black, 0, 1.58, 2.2], [2.3, 0.05, 0.12, black, 0, 1.58, 2.8], [0.5, 0.4, 0.05, yellow, 0, 1.1, -3.6], [0.05, 0.3, 0.9, black, -1.84, 1.0, 0.2], [0.05, 0.3, 0.9, black, 1.84, 1.0, 0.2],
				[3.6, 0.08, 0.5, black, 0, 0.42, -3.55]])
			for px in [-1.2, -0.6, 0.6, 1.2]:
				_boxes(x, [[0.3, 0.3, 0.08, red, px, 1.2, 3.62]])
		"jesko":
			_boxes(x, [[0.08, 0.5, 2.2, carbon, -1, 1.9, 2.6], [0.08, 0.5, 2.2, carbon, 1, 1.9, 2.6], [1, 0.04, 3, carbon, 0, 2.12, 0.2], [0.6, 0.03, 5, carbon, 0, 1.5, -0.8], [0.1, 0.3, 1, carbon, -1.85, 1.05, 0.4], [0.1, 0.3, 1, carbon, 1.85, 1.05, 0.4],
				[3.2, 0.08, 0.08, red, 0, 1.3, 3.62], [1, 0.06, 0.1, lamp, -1.1, 1.25, -3.6], [1, 0.06, 0.1, lamp, 1.1, 1.25, -3.6], [3.9, 0.1, 0.7, carbon, 0, 0.4, -3.6], [0.5, 0.25, 0.3, chrome, -0.4, 0.85, 3.65], [0.5, 0.25, 0.3, chrome, 0.4, 0.85, 3.65]])
		"gtr":
			_boxes(x, [[3.6, 0.1, 0.7, carbon, 0, 1.95, 3.15], [0.1, 0.55, 0.14, carbon, -1.3, 1.7, 3.1], [0.1, 0.55, 0.14, carbon, 1.3, 1.7, 3.1], [2.4, 0.4, 0.1, black, 0, 1.0, -3.62], [1.2, 0.06, 0.1, chrome, 0, 1.25, -3.62],
				[0.9, 0.04, 0.6, black, -0.6, 1.5, -2.4], [0.9, 0.04, 0.6, black, 0.6, 1.5, -2.4], [0.12, 0.14, 4.4, carbon, -1.88, 0.45, 0], [0.12, 0.14, 4.4, carbon, 1.88, 0.45, 0], [3.7, 0.1, 0.6, carbon, 0, 0.42, -3.55]])
			for px in [-1.25, -0.6, 0.6, 1.25]:
				_pipe(x, 0.19, 0.1, 22, red, px, 1.2, 3.62)
			for px in [-0.7, 0.7]:
				_pipe(x, 0.16, 0.34, 18, chrome, px, 0.72, 3.66)
		"r34":
			_boxes(x, [[0.12, 0.7, 0.18, carbon, -1.1, 2.1, 3.2], [0.12, 0.7, 0.18, carbon, 1.1, 2.1, 3.2], [3.5, 0.12, 0.9, carbon, 0, 2.5, 3.2], [1.2, 0.1, 1.2, carbon, 0, 1.52, -1.8], [2.3, 0.35, 0.1, black, 0, 1.0, -3.62],
				[0.5, 0.3, 0.1, lamp, -1.4, 1.25, -3.62], [0.5, 0.3, 0.1, lamp, 1.4, 1.25, -3.62], [3.7, 0.1, 0.55, carbon, 0, 0.42, -3.55]])
			for px in [-1.25, -0.6, 0.6, 1.25]:
				_boxes(x, [[0.34, 0.34, 0.08, red, px, 1.2, 3.62]])
		"tesla":
			_boxes(x, [[2.7, 0.05, 3.2, glassroof, 0, 2.27, 0.2], [3.4, 0.05, 0.07, white, 0, 1.28, -3.62], [3.3, 0.07, 0.08, red, 0, 1.3, 3.62], [0.9, 0.12, 0.12, cyan, 0, 0.5, -3.6], [3.9, 0.08, 0.6, carbon, 0, 0.4, -3.55], [2.2, 0.12, 0.9, carbon, 0, 1.55, 3.3]])
		"vision":
			_boxes(x, [[0.08, 0.12, 5.4, cyan, -1.86, 0.95, -0.2], [0.08, 0.12, 5.4, cyan, 1.86, 0.95, -0.2], [1, 0.5, 0.1, cyan, 0, 1.1, -3.62], [3.4, 0.08, 0.08, cyan, 0, 1.3, 3.62], [2.4, 0.05, 3.4, carbon, 0, 2.26, 0.1],
				[3.9, 0.08, 0.8, carbon, 0, 0.4, -3.55], [0.8, 0.3, 0.3, chrome, 0, 0.8, 3.65]])
		"hover":
			_boxes(x, [[0.7, 0.6, 1.4, carbon, -1.95, 0.95, 1.9], [0.7, 0.6, 1.4, carbon, 1.95, 0.95, 1.9], [0.7, 0.6, 1.4, carbon, -1.95, 0.95, -1.9], [0.7, 0.6, 1.4, carbon, 1.95, 0.95, -1.9], [3.7, 0.08, 0.12, cyan, 0, 0.5, 3.62], [0.1, 0.9, 3, carbon, 0, 2.3, 2.4], [3.4, 0.1, 0.12, cyan, 0, 0.45, -3.6]])
		"solus":
			_boxes(x, [[0.1, 0.9, 3.5, carbon, 0, 2.3, 2.2], [3.9, 0.14, 1, carbon, 0, 2.75, 3.2], [0.1, 0.5, 1.1, carbon, -1.95, 2.6, 3.2], [0.1, 0.5, 1.1, carbon, 1.95, 2.6, 3.2], [4.2, 0.1, 1, carbon, 0, 0.4, -3.5],
				[0.9, 0.45, 2.4, carbon, -1.8, 0.95, 0.3], [0.9, 0.45, 2.4, carbon, 1.8, 0.95, 0.3], [0.7, 0.06, 0.1, lamp, -0.9, 1.2, -3.6], [0.7, 0.06, 0.1, lamp, 0.9, 1.2, -3.6], [0.8, 0.35, 0.3, black, 0, 0.9, 3.65]])

# ---------------------------------------------------------------- the inside: seats, dashboard, steering wheel, pillars
# Built in the cabin's own coordinates, shown only in the driver's-seat camera.
static func _interior(car: Node3D, cabin: Node3D) -> void:
	var seat := L.mat("#1d2229", 0.7, 0.2)
	var fabric := L.mat("#7c828c", 0.9, 0.05)
	var trim := L.mat("#2b323b", 0.5, 0.4)
	var dark := L.mat("#0f1318", 0.6, 0.3)
	var ins := Node3D.new()
	ins.visible = false
	_boxes(ins, [[2.3, 0.26, 0.5, trim, 0, -0.23, -0.85], [0.3, 0.2, 1.0, trim, 0, -0.31, -0.2], [0.05, 0.16, 0.05, dark, 0, -0.14, -0.45]])
	for sx in [-0.5, 0.5]:
		_boxes(ins, [[0.7, 0.14, 0.8, seat, sx, -0.3, 0.4], [0.7, 0.6, 0.14, seat, sx, 0, 0.86], [0.3, 0.14, 0.1, seat, sx, 0.33, 0.9]])
	_boxes(ins, [[1.9, 0.14, 0.5, seat, 0, -0.3, 1.35], [1.9, 0.4, 0.1, seat, 0, -0.05, 1.6]])
	for sx in [-1, 1]:
		_boxes(ins, [[0.07, 0.3, 1.6, trim, sx * 1.32, -0.28, 0.2]])
		var pillar := L.box(0.09, 0.09, 0.93, dark, sx * 1.25, 0.21, -0.585)
		pillar.rotation.x = -0.468
		ins.add_child(pillar)
		_boxes(ins, [[0.08, 0.55, 0.1, dark, sx * 1.3, 0.12, 0.98]])
	_boxes(ins, [[2.5, 0.03, 1.15, fabric, 0, 0.405, 0.4]])
	var rear := L.box(2.2, 0.03, 0.82, fabric, 0, 0.215, 1.3)
	rear.rotation.x = 0.58
	ins.add_child(rear)
	_boxes(ins, [[0.34, 0.1, 0.05, dark, 0, 0.27, -0.3]])
	var pivot := Node3D.new()
	pivot.position = Vector3(-0.5, -0.1, -0.45)
	pivot.rotation.x = -1.0
	var wheel := Node3D.new()
	wheel.add_child(L.node(L.torus(0.29, 0.035, 8, 22), dark))
	_boxes(wheel, [[0.5, 0.04, 0.04, dark, 0, 0, 0], [0.04, 0.26, 0.04, dark, 0, -0.13, 0], [0.12, 0.12, 0.06, trim, 0, 0, 0]])
	pivot.add_child(wheel)
	ins.add_child(pivot)
	var screen := Node3D.new()
	screen.position = Vector3(-0.5, -0.02, -0.6)
	screen.rotation.x = -0.45
	screen.add_child(L.node(L.quad(0.5, 0.2), L.basic("#061a22")))
	var text := Label3D.new()
	text.text = "0 MPH"
	text.font_size = 48
	text.pixel_size = 0.0022
	text.outline_size = 0
	text.shaded = false
	text.modulate = Color("#43ffe6")
	text.position.z = 0.004
	screen.add_child(text)
	ins.add_child(screen)
	cabin.add_child(ins)
	car.set_meta("inside", ins)
	car.set_meta("swheel", wheel)
	car.set_meta("screen", text)

# ---------------------------------------------------------------- putting a car together
# An empty car: it keeps the paint, and dress() gives it a shape. Other things (boat hull, flames) can hang on it.
static func make_car(color := "#f74e8c", player := false, detail := 2) -> Node3D:
	var car := Node3D.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(color)
	paint.metallic = 0.78
	paint.roughness = 0.2
	paint.clearcoat_enabled = true
	paint.clearcoat = 1.0
	paint.clearcoat_roughness = 0.03
	paint.next_pass = _shine(paint.albedo_color)
	car.set_meta("paint", paint)
	car.set_meta("player", player)
	car.set_meta("detail", detail)
	car.set_meta("wheels", [])
	car.set_meta("wheel_parts", [])
	return car

# The sky mirrored in the paint (the web game gives its cars a reflection picture of their own).
static func _shine(tint: Color) -> ShaderMaterial:
	if not _cache.has("shine_shader"):
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
global uniform float night;
uniform vec3 tint : source_color;
void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	vec3 sky = mix(vec3(0.37, 0.58, 0.68), vec3(0.07, 0.27, 0.63), pow(clamp(world.y, 0.0, 1.0), 0.55));
	sky = mix(vec3(0.06, 0.07, 0.09), sky, smoothstep(-0.15, 0.1, world.y));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = sky * mix(tint, vec3(1.0), 0.35 + 0.65 * edge) * (0.42 + 0.5 * edge) * (1.0 - night * 0.85);
}
"""
		_cache.shine_shader = shader
	var m := ShaderMaterial.new()
	m.shader = _cache.shine_shader
	m.set_shader_parameter("tint", tint)
	return m

static func glass() -> StandardMaterial3D:
	if not _cache.has("glass"):
		var m := L.own("#0a141d", 0.25, 0.06)
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.0
		_cache.glass = m
	return _cache.glass

static func dress(car: Node3D, c: Dictionary) -> void:
	var old := car.get_node_or_null("Dress")
	if old:
		car.remove_child(old)
		old.queue_free()
	var x := Node3D.new()
	x.name = "Dress"
	car.add_child(x)
	var paint: StandardMaterial3D = car.get_meta("paint")
	var player: bool = car.get_meta("player")
	var detail: int = car.get_meta("detail")
	var model: bool = c.get("model", false)
	var plain: bool = c.get("plain", false)
	paint.albedo_color = Color(c.color)
	paint.next_pass.set_shader_parameter("tint", paint.albedo_color)
	var sc: Array = c.get("scale", [1, 1, 1])
	car.scale = Vector3.ONE if model else Vector3(sc[0], sc[1], sc[2]) * (car.scale.x if plain else 1.0)
	var cp: Array = c.get("cabin", [1, 1, 1, 1.82, 0.4])
	var cab := MeshInstance3D.new()
	cab.scale = Vector3(cp[0], cp[1], cp[2])
	cab.position = Vector3(0, cp[3], cp[4])
	x.add_child(cab)
	var rigs := []
	var parts := []
	if model:
		var data := leaf_meshes()
		var lamp_f := L.basic("#56636e").duplicate()
		var lamp_r := L.basic("#4a0710").duplicate()
		var mats := {"paint": paint, "glass": glass(), "chrome": L.mat("#cfd8de", 1.0, 0.22), "lampF": lamp_f, "lampR": lamp_r, "black": L.mat("#0d1014", 0.1, 0.7), "gum": L.mat("#14181d", 0, 0.9), "blue": L.basic("#2d6cff")}
		for part in data.body:
			if part != "plate":
				x.add_child(L.node(data.body[part], mats.get(part, mats.black)))
		var pf := plate(0.75)
		pf.position = Vector3(0, 0.6, -3.6)
		pf.rotation.y = PI
		var pr := plate(0.75)
		pr.position = Vector3(0, 0.86, 3.53)
		x.add_child(pf)
		x.add_child(pr)
		car.set_meta("leaf_lamps", [lamp_f, lamp_r])
		var rad: float = data.meta.wheelR
		var i := 0
		for key in ["fl", "rl", "fr", "rr"]:
			var p: Array = data.meta.wheelCenters[key]
			var rig := _rig(detail, -1.0 if i < 2 else 1.0)
			rig.steer.position = Vector3(p[0], rad, p[1])
			rig.rad = rad
			rig.front = i % 2 == 0
			rig.spin.add_child(L.node(data.wheel.rim, L.mat("#d4dce1", 1.0, 0.16)))
			rig.spin.add_child(L.node(data.wheel.tyre, L.mat("#0e1115", 0, 0.92)))
			x.add_child(rig.steer)
			rigs.append(rig)
			parts.append(rig.steer)
			i += 1
	else:
		if car.has_meta("leaf_lamps"):
			car.remove_meta("leaf_lamps")
		var shape: String = c.get("shape", "sport")
		x.add_child(L.node(body_mesh(shape, detail), paint))
		cab.mesh = cabin_mesh(c.get("hatch", false), detail)
		cab.set_surface_override_material(0, glass())
		if cab.mesh.get_surface_count() > 1:
			cab.set_surface_override_material(1, paint)
		var arch_mat := L.basic("#05070a", 1.0, false, true)
		var i := 0
		for sx in [-1.94, 1.94]:
			for sz in [-2.22, 2.22]:
				var rig := _rig(detail, signf(sx))
				rig.steer.position = Vector3(sx, 0.78, sz)
				rig.front = sz < 0
				_stock_wheel(rig, detail)
				x.add_child(rig.steer)
				rigs.append(rig)
				parts.append(rig.steer)
				var arch := L.node(L.circle(0.98, 18), arch_mat, Vector3(signf(sx) * 1.79, 0.8, sz))
				arch.rotation.y = PI / 2 if sx > 0 else -PI / 2
				x.add_child(arch)
				parts.append(arch)
				i += 1
		for sx in [-1.3, 1.3]:
			_boxes(x, [[0.65, 0.2, 0.15, L.mat("#f4fbff", 0, 0.2, 1.4), sx, 1.15, -3.6], [0.7, 0.19, 0.14, L.mat("#ff64aa", 0.1, 0.45, 1.4), sx, 1.12, 3.6]])
		var seam := L.mat("#07090c", 0.2, 0.8)
		if detail > 0:  # wing mirrors, door seams and handles, a grille
			var chrome := L.mat("#c7d0d6", 0.9, 0.25)
			for sx in [-1, 1]:
				_boxes(x, [[0.45, 0.2, 0.28, paint, sx * 1.62, 1.66, -0.62], [0.06, 0.14, 0.22, glass(), sx * 1.62, 1.66, -0.78],
					[0.04, 0.55, 0.04, seam, sx * 1.86, 1.0, -0.1], [0.04, 0.55, 0.04, seam, sx * 1.86, 1.0, 1.5], [0.04, 0.03, 1.6, seam, sx * 1.86, 0.7, 0.7],
					[0.06, 0.07, 0.38, chrome, sx * 1.88, 1.2, 0.2], [0.06, 0.07, 0.38, chrome, sx * 1.88, 1.2, 1.2]])
			_boxes(x, [[1.6, 0.22, 0.08, seam, 0, 0.82, -3.62]])
		var pf := plate()
		pf.position = Vector3(0, 0.74, -3.7)
		pf.rotation.y = PI
		var pr := plate()
		pr.position = Vector3(0, 0.9, 3.68)
		x.add_child(pf)
		x.add_child(pr)
		if player and not c.get("no_spoiler", false):
			var deck := L.mat("#142338", 0.15, 0.8)
			_boxes(x, [[2.65, 0.18, 0.55, deck, 0, 2.07, 2.9], [0.16, 0.5, 0.4, deck, -1.1, 1.83, 2.9], [0.16, 0.5, 0.4, deck, 1.1, 1.83, 2.9]])
		var dark := L.mat("#16202e", 0.2, 0.6)
		if c.has("stripe"):
			var stripe := L.mat(c.stripe, 0.1, 0.5)
			_boxes(x, [[0.5, 0.04, 2.2, stripe, 0, 1.5, -2.4], [0.5, 0.04, 3, stripe, 0, 2.27, 0.4]])
		var wing: int = c.get("wing", 0)
		if wing >= 1:
			_boxes(x, [[3.5, 0.2, 0.9, dark, 0, 2.35, 3.05]])
		if wing >= 2:
			_boxes(x, [[0.16, 0.4, 5.2, dark, -1.93, 0.6, 0], [0.16, 0.4, 5.2, dark, 1.93, 0.6, 0]])
		if wing >= 3:
			_boxes(x, [[1.1, 0.3, 1.6, dark, 0, 2.4, -0.2], [0.5, 0.35, 0.5, dark, -1.2, 0.55, 3.8], [0.5, 0.35, 0.5, dark, 1.2, 0.55, 3.8]])
		_kit(x, c.get("kit", ""), paint)
	if player:
		_interior(car, cab)
	car.set_meta("wheels", rigs)
	car.set_meta("wheel_parts", parts)

static func build(c: Dictionary, player := false, detail := 2) -> Node3D:
	var car := make_car(c.color, player, detail)
	dress(car, c)
	return car

# The ordinary car the traffic drives.
static func build_plain(color: String, detail := 0) -> Node3D:
	var car := make_car(color, false, detail)
	dress(car, {"color": color})
	return car

# ---------------------------------------------------------------- your car's lights
static func add_lights(car: Node3D) -> void:
	var lights := {"front": [], "rear": [], "reverse": [], "left": [], "right": [], "beams": []}
	var lamp := func(color: String, w: float, h: float, x: float, y: float, z: float) -> MeshInstance3D:
		var m := L.box(w, h, 0.1, L.basic(color).duplicate(), x, y, z)
		car.add_child(m)
		return m
	for x in [-1.3, 1.3]:
		lights.front.append(lamp.call("#ffffff", 0.66, 0.24, x, 1.17, -3.68))
		lights.rear.append(lamp.call("#5a0710", 0.72, 0.24, x, 1.12, 3.71))
	for x in [-0.7, 0.7]:
		var m: MeshInstance3D = lamp.call("#ffffff", 0.28, 0.18, x, 1.12, 3.71)
		m.visible = false
		lights.reverse.append(m)
	var amber := L.basic("#ffa200")
	for x in [-1.82, 1.82]:
		for z in [-3.64, 3.65]:
			var m := L.box(0.42, 0.3, 0.2, amber, x, 1.15, z)
			m.visible = false
			car.add_child(m)
			lights["left" if x < 0 else "right"].append(m)
	var cone := L.basic("#fff2c4", 0.09, true, true)
	var i := 0
	for width in [9.0, 6.0, 3.4]:
		var length := 15.0 - i * 3
		var mesh := L.tris(PackedVector3Array([Vector3(-1.5, 0, 0), Vector3(1.5, 0, 0), Vector3(width, 0, -length), Vector3(-width, 0, -length)]), PackedInt32Array([0, 1, 2, 0, 2, 3]))
		var m := L.node(mesh, cone, Vector3(0, 0.13 + i * 0.004, -3.7))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(m)
		lights.beams.append(m)
		i += 1
	for spec in [["brake", "#ff1020", 4.6, 2.6, 5.1, 0.4], ["back", "#ffffff", 3.4, 3.2, 5.4, 0.22]]:
		var m := L.node(L.quad(spec[2], spec[3]), L.basic(spec[1], spec[5], true), Vector3(0, 0.14, spec[4]))
		m.rotation.x = -PI / 2
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		car.add_child(m)
		lights[spec[0]] = m
	car.set_meta("lights", lights)

static func update_lights(car: Node3D, c: Dictionary, on: bool, braking: bool, reversing: bool) -> void:
	var l: Dictionary = car.get_meta("lights")
	var model: bool = c.get("model", false)
	if model and car.has_meta("leaf_lamps"):
		var leaf: Array = car.get_meta("leaf_lamps")
		leaf[0].albedo_color = Color.WHITE if on else Color("#56636e")
		leaf[1].albedo_color = Color("#ff1020") if braking else (Color("#a00c1c") if on else Color("#4a0710"))
	for m in l.front:
		m.material_override.albedo_color = Color.WHITE if on else Color("#56636e")
		m.visible = not model
	for m in l.rear:
		m.material_override.albedo_color = Color("#ff1020") if braking else (Color("#a00c1c") if on else Color("#4a0710"))
		m.visible = not model
	for m in l.reverse:
		m.visible = reversing and not model
	for m in l.beams:
		m.visible = on
	l.brake.visible = braking
	l.back.visible = reversing
