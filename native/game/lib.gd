extends RefCounted
# Shared building blocks. They mirror the helpers of the web game (mat, box, the seeded random numbers),
# so the rest of the code can use the same numbers and end up with the same city.

static var _cache := {}

# ---------------------------------------------------------------- materials
static func col(c: Variant) -> Color:
	return c if c is Color else Color(str(c))

static func mat(c: Variant, metal := 0.0, rough := 1.0, emi := 0.0) -> StandardMaterial3D:
	var color := col(c)
	var key := "m%s|%.2f|%.2f|%.2f" % [color.to_html(), metal, rough, emi]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metal
		m.roughness = rough
		if emi > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = emi
		_cache[key] = m
	return _cache[key]

# A material of its own, for things whose colour changes (paint, lamps).
static func own(c: Variant, metal := 0.0, rough := 1.0, emi := 0.0) -> StandardMaterial3D:
	return mat(c, metal, rough, emi).duplicate()

# Like MeshBasicMaterial: flat colour, no lighting.
static func basic(c: Variant, alpha := 1.0, additive := false, two_sided := false, on_top := false, fog := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var color := col(c)
	color.a = alpha
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0 or additive or on_top:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if on_top:
		m.no_depth_test = true
		m.render_priority = 10
	m.disable_fog = not fog
	return m

# ---------------------------------------------------------------- meshes
static func box_mesh(w: float, h: float, d: float) -> BoxMesh:
	var key := "b%.3f|%.3f|%.3f" % [w, h, d]
	if not _cache.has(key):
		var b := BoxMesh.new()
		b.size = Vector3(w, h, d)
		_cache[key] = b
	return _cache[key]

static func node(mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	if material:
		n.material_override = material
	n.position = pos
	return n

static func box(w: float, h: float, d: float, material: Material, x := 0.0, y := 0.0, z := 0.0) -> MeshInstance3D:
	return node(box_mesh(w, h, d), material, Vector3(x, y, z))

static func cyl(rt: float, rb: float, h: float, seg := 16, open := false) -> CylinderMesh:
	var key := "c%.3f|%.3f|%.3f|%d|%s" % [rt, rb, h, seg, open]
	if not _cache.has(key):
		var c := CylinderMesh.new()
		c.top_radius = rt
		c.bottom_radius = rb
		c.height = h
		c.radial_segments = seg
		c.rings = 1
		if open:
			c.cap_top = false
			c.cap_bottom = false
		_cache[key] = c
	return _cache[key]

static func cone(r: float, h: float, seg := 16, open := false) -> CylinderMesh:
	return cyl(0.0, r, h, seg, open)

static func sphere(r: float, sg := 16, sh := 12) -> SphereMesh:
	var key := "s%.4f|%d|%d" % [r, sg, sh]
	if not _cache.has(key):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r * 2.0
		s.radial_segments = sg
		s.rings = sh
		_cache[key] = s
	return _cache[key]

static func capsule(r: float, length: float, seg := 12, rings := 4) -> CapsuleMesh:
	var key := "cap%.3f|%.3f|%d" % [r, length, seg]
	if not _cache.has(key):
		var c := CapsuleMesh.new()
		c.radius = r
		c.height = length + r * 2.0
		c.radial_segments = seg
		c.rings = rings
		_cache[key] = c
	return _cache[key]

static func quad(w: float, h: float) -> QuadMesh:
	var key := "q%.3f|%.3f" % [w, h]
	if not _cache.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(w, h)
		_cache[key] = q
	return _cache[key]

# A mesh from triangles listed the three.js way (counter-clockwise = front). Godot wants the other way round.
static func tris(pos: PackedVector3Array, idx: PackedInt32Array, uv := PackedVector2Array(), smooth := true) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var nor := PackedVector3Array()
	if not smooth:  # every triangle gets its own corners, so edges stay sharp
		var p2 := PackedVector3Array()
		var u2 := PackedVector2Array()
		var i2 := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			for k in 3:
				p2.append(pos[idx[t + k]])
				if not uv.is_empty():
					u2.append(uv[idx[t + k]])
				i2.append(t + k)
		pos = p2
		uv = u2
		idx = i2
	nor.resize(pos.size())
	for t in range(0, idx.size(), 3):
		var f := (pos[idx[t + 1]] - pos[idx[t]]).cross(pos[idx[t + 2]] - pos[idx[t]])
		for k in 3:
			nor[idx[t + k]] += f
	for i in nor.size():
		nor[i] = nor[i].normalized()
	var flipped := PackedInt32Array()
	flipped.resize(idx.size())
	for t in range(0, idx.size(), 3):
		flipped[t] = idx[t]
		flipped[t + 1] = idx[t + 2]
		flipped[t + 2] = idx[t + 1]
	arrays[Mesh.ARRAY_VERTEX] = pos
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_INDEX] = flipped
	if not uv.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# three.js TorusGeometry: the ring lies in the XY plane.
static func torus(radius: float, tube: float, radial := 8, tubular := 24) -> ArrayMesh:
	var key := "t%.3f|%.3f|%d|%d" % [radius, tube, radial, tubular]
	if not _cache.has(key):
		var pos := PackedVector3Array()
		var idx := PackedInt32Array()
		for j in radial + 1:
			for i in tubular + 1:
				var u := float(i) / tubular * TAU
				var v := float(j) / radial * TAU
				pos.append(Vector3((radius + tube * cos(v)) * cos(u), (radius + tube * cos(v)) * sin(u), tube * sin(v)))
		for j in range(1, radial + 1):
			for i in range(1, tubular + 1):
				var a := (tubular + 1) * j + i - 1
				var b := (tubular + 1) * (j - 1) + i - 1
				var c := (tubular + 1) * (j - 1) + i
				var d := (tubular + 1) * j + i
				idx.append_array([a, b, d, b, c, d])
		_cache[key] = tris(pos, idx)
	return _cache[key]

# CircleGeometry / RingGeometry: flat in the XY plane, facing +Z.
static func ring(inner: float, outer: float, seg := 32) -> ArrayMesh:
	var key := "r%.3f|%.3f|%d" % [inner, outer, seg]
	if not _cache.has(key):
		var pos := PackedVector3Array()
		var uv := PackedVector2Array()
		var idx := PackedInt32Array()
		for i in seg + 1:
			var a := float(i) / seg * TAU
			for r in [inner, outer]:
				pos.append(Vector3(cos(a) * r, sin(a) * r, 0))
				uv.append(Vector2(0.5 + cos(a) * r / outer / 2.0, 0.5 - sin(a) * r / outer / 2.0))
		for i in seg:
			var a := i * 2
			idx.append_array([a, a + 1, a + 3])
			if inner > 0.0:
				idx.append_array([a, a + 3, a + 2])
		_cache[key] = tris(pos, idx, uv)
	return _cache[key]

static func circle(r: float, seg := 32) -> ArrayMesh:
	return ring(0.0, r, seg)

static func icosahedron(r: float) -> ArrayMesh:
	var key := "ico%.3f" % r
	if not _cache.has(key):
		var t := (1.0 + sqrt(5.0)) / 2.0
		var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
		var pos := PackedVector3Array()
		for p in v:
			pos.append((p as Vector3).normalized() * r)
		var idx := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
			3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
		_cache[key] = tris(pos, idx, PackedVector2Array(), false)
	return _cache[key]

# LatheGeometry: a profile of [radius, height] points spun around the Y axis.
static func lathe(points: Array, seg: int) -> ArrayMesh:
	var pos := PackedVector3Array()
	var idx := PackedInt32Array()
	var n := points.size()
	for i in seg + 1:
		var a := float(i) / seg * TAU
		for p in points:
			pos.append(Vector3(p[0] * sin(a), p[1], p[0] * cos(a)))
	for i in seg:
		for j in n - 1:
			var base := j + i * n
			var a := base
			var b := base + n
			var c := base + n + 1
			var d := base + 1
			idx.append_array([a, b, d, c, d, b])
	return tris(pos, idx)

# ---------------------------------------------------------------- batches
# Thousands of boxes drawn as a handful of MultiMeshes, one per shape and material.
class Batch:
	var sets := {}

	func add(mesh: Mesh, material: Material, xform: Transform3D, color: Variant = null, custom: Variant = null) -> void:
		var key := "%d|%d" % [mesh.get_instance_id(), material.get_instance_id() if material else 0]
		if not sets.has(key):
			sets[key] = [mesh, material, [], [], []]
		var s: Array = sets[key]
		s[2].append(xform)
		if color != null:
			s[3].append(color)
		if custom != null:
			s[4].append(custom)

	func box(w: float, h: float, d: float, material: Material, x: float, y: float, z: float, ry := 0.0, rx := 0.0, rz := 0.0) -> void:
		var basis := Basis.from_euler(Vector3(rx, ry, rz)) * Basis.from_scale(Vector3(w, h, d))
		add(load("res://game/lib.gd").box_mesh(1, 1, 1), material, Transform3D(basis, Vector3(x, y, z)))

	func put(mesh: Mesh, material: Material, x: float, y: float, z: float, ry := 0.0, rx := 0.0, rz := 0.0, scale := Vector3.ONE) -> void:
		add(mesh, material, Transform3D(Basis.from_euler(Vector3(rx, ry, rz)) * Basis.from_scale(scale), Vector3(x, y, z)))

	func commit(parent: Node3D, shadows := true) -> void:
		for s in sets.values():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = not s[3].is_empty()
			mm.use_custom_data = not s[4].is_empty()
			mm.mesh = s[0]
			mm.instance_count = s[2].size()
			for i in s[2].size():
				mm.set_instance_transform(i, s[2][i])
				if mm.use_colors:
					mm.set_instance_color(i, s[3][i])
				if mm.use_custom_data:
					mm.set_instance_custom_data(i, s[4][i])
			var n := MultiMeshInstance3D.new()
			n.multimesh = mm
			if s[1]:
				n.material_override = s[1]
			var m: Material = s[1]
			var flat: bool = m is BaseMaterial3D and (m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
			if not shadows or flat:
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(n)
		sets.clear()

# ---------------------------------------------------------------- random numbers, the same as the web game
class Rng:
	var s := 79233

	func next() -> float:
		s = (1664525 * s + 1013904223) & 0xFFFFFFFF
		return s / 4294967296.0

	func rnd(a: float, b: float) -> float:
		return a + next() * (b - a)

class Mulberry:
	var a := 0

	func _init(seed_value: int) -> void:
		a = seed_value

	static func imul(x: int, y: int) -> int:
		return (x * y) & 0xFFFFFFFF

	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := imul(a ^ (a >> 15), 1 | a)
		t = ((t + imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t
		return (t ^ (t >> 14)) / 4294967296.0

static func seeded(a: float, b: float, c: float) -> float:
	var v := sin(a * 127.1 + b * 311.7 + c * 74.7) * 43758.5453
	return v - floorf(v)

# ---------------------------------------------------------------- the web game's tone mapping, undone
# The web game shows its sky and fog colours exactly. Godot tone maps them, so we feed it the colour that comes out right.
const EXPOSURE := 1.34
const RRT := [Vector3(0.59719, 0.35458, 0.04823), Vector3(0.07600, 0.90834, 0.01566), Vector3(0.02840, 0.13383, 0.83777)]
const ODT := [Vector3(1.60475, -0.53108, -0.07367), Vector3(-0.10208, 1.10813, -0.00605), Vector3(-0.00327, -0.07276, 1.07602)]

static func untone(c: Color, exposure := EXPOSURE) -> Color:
	var lin := c.srgb_to_linear()
	var y := Basis(ODT[0], ODT[1], ODT[2]).transposed().inverse() * Vector3(lin.r, lin.g, lin.b)
	var x := Vector3.ZERO
	for i in 3:
		var v := clampf(y[i], 0.0, 0.99)
		var a := v * 0.983729 - 1.0
		var b := v * 0.432951 - 0.0245786
		var k := v * 0.238081 + 0.000090537
		x[i] = (-b - sqrt(maxf(0.0, b * b - 4.0 * a * k))) / (2.0 * a)
	var out := (Basis(RRT[0], RRT[1], RRT[2]).transposed().inverse() * x) / (1.8 * exposure)
	return Color(maxf(0, out.x), maxf(0, out.y), maxf(0, out.z)).linear_to_srgb()
