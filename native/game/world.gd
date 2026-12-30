extends Node3D
# The world: the starter city, the endless districts, the sea, the spiral landmark and the sky tubes.
# Every number here comes from the web game, so both show the same city.

const L = preload("res://game/lib.gd")
const People = preload("res://game/people.gd")

const CHUNK := 280.0
const BTYPES := {
	"cafe": {"label": "CAFE", "plate": "#8a5a2b", "floor": "#c9a679", "wall": "#e9d8b8"},
	"missions": {"label": "MISSIONS", "plate": "#b8860b", "floor": "#7d8a96", "wall": "#c8d3dc"},
	"radio": {"label": "RADIO", "plate": "#6b4bc0", "floor": "#4a4f6a", "wall": "#8d92b5"},
	"cars": {"label": "CAR STORE", "plate": "#c9473f", "floor": "#d7dde3", "wall": "#f1f4f7"},
	"home": {"label": "HOME", "plate": "#3d6f8f", "floor": "#b9a58a", "wall": "#e6dccb"},
}
const CAFE_NAMES := ["Blue Bean", "Sunrise", "Turbo", "Corner", "Golden", "Lucky", "Moon", "Maple"]
const RADIO_NAMES := ["Rio", "City", "Wave", "Pulse", "Echo"]
const STORE_NAMES := ["Apex", "Prime", "City", "Royal", "Summit"]
const CITY_FIRST := ["Maple", "Sunset", "Cedar", "Golden", "Silver", "Harbor", "Crystal", "Lucky", "Copper", "Bright", "Blue", "Pine", "Royal", "Misty", "Iron", "Coral", "Amber", "Willow", "Falcon", "Summit", "Ember", "Aurora", "Cobalt", "Juniper", "Velvet", "Rocket", "Marble", "Orchid", "Thunder", "Breeze", "Saffron", "Granite", "Meadow", "Starlight", "Rustic", "Lunar", "Cherry", "Tidal", "Prairie", "Echo"]
const CITY_LAST := {
	"mountains": ["Peaks", "Mountains", "Summit", "Ridge", "Highlands", "Crags"],
	"city": ["Heights", "Bay", "Falls", "Village", "Springs", "Junction", "Square", "Ridge", "Gardens", "Hills", "Crossing", "Town", "Terrace", "Landing", "Commons", "City"],
	"airfield": ["Airfield", "Airport", "Skyport"], "harbor": ["Harbor", "Docks", "Marina", "Port"],
	"park": ["Park", "Playground", "Green", "Meadows"], "beach": ["Beach", "Palms", "Cove", "Sands"]}
const CITY_TAG := {"mountains": "MOUNTAINS", "central": "THE BIG CITY", "airfield": "AIRFIELD", "harbor": "HARBOR", "park": "PLAYGROUNDS", "beach": "BEACH"}
const LEAF_HEX := ["#438e79", "#5fae80", "#72b992"]
const TUBE_COLORS := ["#d96868", "#e3b35e", "#6aa99c", "#6c9ecb", "#a38bb8"]
# the colours the map shows for each material
const SEEN := {"#273c54": "#254260", "#80a37a": "#afcba7", "#d8c79b": "#f2e9c2", "#468da7": "#69b2c8", "#728394": "#99adb8", "#547c67": "#74a78a", "#606a70": "#7f9093", "#b4b4aa": "#d3d5ce", "#37485c": "#3f566d", "#73949d": "#a0bfc3"}
const BED := 0.0

var g
var M := {}
var rng := L.Rng.new()
var roads: Array = []
var buildings: Array = []
var city_shapes: Array = []
var decks: Array = []
var sky_tracks: Array = []
var track_hit: Dictionary = {}
var slides: Array = []  # 2.5.0: the playground rainbow slides, built and dropped with their districts
var ring_palms: Array = []
var spiral_lines: Array = []  # [from, to] pairs for the maps
var chunks := {}  # Vector2i -> {node, obs, decks, blds, aircraft, bob}
var facade_mat: ShaderMaterial
var foam_mat: StandardMaterial3D
var ocean: MeshInstance3D
var bed: MeshInstance3D
var _grid := {}  # obstacles by 32 m cell
var _regions := {}
var _signs := {}
var _unit: BoxMesh
var _ico: ArrayMesh
var _cone7: CylinderMesh
var _leaf_cone: CylinderMesh
var _face_box: ArrayMesh
var _vc: StandardMaterial3D  # vertex coloured, like the web game's merged city blocks
var _vc_lot: StandardMaterial3D
var _vc_frame: StandardMaterial3D

static func hex_of(c: String) -> String:
	return SEEN.get(c, c)

func setup() -> void:
	M = {"road": L.mat("#273c54", 0.1, 0.93), "pavement": L.mat("#728394", 0.05, 0.92), "grass": L.mat("#4e8968"), "white": L.mat("#b7dbef"),
		"line": L.mat("#f0d98c", 0, 0.8, 0.1), "dark": L.mat("#142338", 0.15, 0.8), "cyan": L.mat("#43ffe6", 0.3, 0.4, 1.8),
		"magenta": L.mat("#ff64aa", 0.1, 0.45, 1.4), "orange": L.mat("#ffd16d", 0.2, 0.42, 1.6)}
	_unit = L.box_mesh(1, 1, 1)
	_ico = L.icosahedron(1.0)
	_cone7 = L.cone(1, 1, 7)
	_leaf_cone = L.cone(1, 1, 6)
	_vc = _vertex_mat(0.9, 0.03)
	_vc_lot = _vertex_mat(0.85, 0.05)
	_vc_frame = _vertex_mat(0.8, 0.05)
	_face_box = _make_face_box()
	_make_facades()
	_starter_city()
	_beacon()
	_sea()
	_spiral()
	_sky_tube(0, 0, 83, 240, 3)
	_sky_tube(260, -180, 47, 145, 2)
	_palm_circle()
	stream_world(0, 0, true)

func _vertex_mat(rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	m.metallic = metal
	return m

# ---------------------------------------------------------------- obstacles
func add_obstacle(o: Dictionary) -> void:
	for i in range(floori((o.x - o.w - 4) / 32.0), floori((o.x + o.w + 4) / 32.0) + 1):
		for j in range(floori((o.z - o.d - 4) / 32.0), floori((o.z + o.d + 4) / 32.0) + 1):
			var k := Vector2i(i, j)
			if not _grid.has(k):
				_grid[k] = []
			_grid[k].append(o)

func remove_obstacle(o: Dictionary) -> void:
	for i in range(floori((o.x - o.w - 4) / 32.0), floori((o.x + o.w + 4) / 32.0) + 1):
		for j in range(floori((o.z - o.d - 4) / 32.0), floori((o.z + o.d + 4) / 32.0) + 1):
			var list: Array = _grid.get(Vector2i(i, j), [])
			for n in range(list.size() - 1, -1, -1):
				if is_same(list[n], o):
					list.remove_at(n)

# A mountain is a seven-sided cone. This is how far its rock reaches from the middle, in the direction of (x, z), at height y.
func mountain_reach(o: Dictionary, x: float, z: float, y := 0.0) -> float:
	var cone: Dictionary = o.cone
	var seg := TAU / 7.0
	var a := fposmod(atan2(x - o.x, z - o.z) - cone.rot, seg)
	return cone.r * maxf(0.0, cone.h - 1 - y) / cone.h * cos(seg / 2) / cos(a - seg / 2)

# You can't sink into the rock from above either: whatever comes down on a slope is moved out to its surface.
func slide_off_mountains(x: float, z: float, r: float, y: float) -> Vector2:
	var at := Vector2(x, z)
	for turn in 4:
		var again := false
		for o in _grid.get(Vector2i(floori(at.x / 32.0), floori(at.y / 32.0)), []):
			if not o.has("cone") or y > o.top:
				continue
			var out := at - Vector2(o.x, o.z)
			var edge := mountain_reach(o, at.x, at.y, y) + r
			if out.length() >= edge:
				continue
			at = Vector2(o.x, o.z) + (out.normalized() if out != Vector2.ZERO else Vector2.RIGHT) * (edge + 0.01)
			again = true
		if not again:
			break
	return at

# Is there something solid within r of (x, z)? y: pass the height to fly over things (null = on the ground).
func hit_obstacle(x: float, z: float, r: float, y: Variant = null) -> bool:
	var reach := maxf(0.0, r - 4.0)
	for i in range(floori((x - reach) / 32.0), floori((x + reach) / 32.0) + 1):
		for j in range(floori((z - reach) / 32.0), floori((z + reach) / 32.0) + 1):
			for b in _grid.get(Vector2i(i, j), []):
				if y != null and y > b.top + 0.5:
					continue
				if absf(x - b.x) < b.w + r and absf(z - b.z) < b.d + r and (not b.has("cone") or Vector2(x - b.x, z - b.z).length() < mountain_reach(b, x, z, 0.0 if y == null else y) + r):
					return true
	var rr := Vector2(x, z).length()
	if rr > 11800:  # the open sea can be sailed; up in the air there is no edge
		if y != null and y > 25:
			return false
		return rr > 13600 or not water_at(x, z)
	return false

# A building tall enough to hide the player from the camera.
func view_blocked(x: float, z: float, y: float) -> bool:
	for b in _grid.get(Vector2i(floori(x / 32.0), floori(z / 32.0)), []):
		if b.w > 2 and y < b.top and absf(x - b.x) < b.w + 0.6 and absf(z - b.z) < b.d + 0.6 and (not b.has("cone") or Vector2(x - b.x, z - b.z).length() < mountain_reach(b, x, z, y) + 0.6):
			return true
	return false

# ---------------------------------------------------------------- places and water
func region_info(rx: int, rz: int) -> Dictionary:
	var key := Vector2i(rx, rz)
	if _regions.has(key):
		return _regions[key]
	var x := rx * 560.0
	var z := rz * 560.0
	var dist := Vector2(x, z).length()
	var p := L.seeded(rx * 5 + 3, rz * 11 + 7, 19)
	var kind := ""
	if rx == 0 and rz == 0:
		kind = "central"
	elif rx == 0 and rz == 1:
		kind = "park"  # the sky-dive from the big spiral lands here: keep it open
	elif dist < 1700:
		kind = "city" if p < 0.86 else ("park" if p < 0.93 else "mountains")
	else:
		kind = "city" if p < 0.46 else ("airfield" if p < 0.58 else ("harbor" if p < 0.7 else ("park" if p < 0.77 else ("mountains" if p < 0.84 else "beach"))))
	var sky := 0.6 + L.seeded(rx + 9, rz - 4, 23) * 0.95
	var last: Array = CITY_LAST.get(kind, CITY_LAST.city)
	var name := "Central City" if kind == "central" else "%s %s" % [CITY_FIRST[int(L.seeded(rx, rz, 31) * CITY_FIRST.size())], last[int(L.seeded(rz, rx, 47) * last.size())]]
	var tag: String = ("SKYSCRAPERS" if sky > 1.25 else ("LOW-RISE TOWN" if sky < 0.85 else "CITY")) if kind == "city" else CITY_TAG[kind]
	var r := {"rx": rx, "rz": rz, "x": x, "z": z, "kind": kind, "sky": sky, "name": name, "tag": tag}
	_regions[key] = r
	return r

func region_of_chunk(cx: int, cz: int) -> Dictionary:
	return region_info(floori((cx + 1) / 2.0), floori((cz + 1) / 2.0))

func in_starter(cx: int, cz: int) -> bool:
	return absf((cx + 0.5) * CHUNK) < CHUNK / 2 + 205 and absf((cz + 0.5) * CHUNK) < CHUNK / 2 + 205

func city_at(x: float, z: float) -> Dictionary:
	var cx := floori(x / CHUNK)
	var cz := floori(z / CHUNK)
	return region_info(0, 0) if in_starter(cx, cz) else region_of_chunk(cx, cz)

func is_water_chunk(cx: int, cz: int) -> bool:
	if in_starter(cx, cz):
		return false
	var R := region_of_chunk(cx, cz)
	if R.kind != "harbor" and R.kind != "beach":
		return false
	var lx: int = cx - (2 * R.rx - 1)
	var lz: int = cz - (2 * R.rz - 1)
	var side := int(L.seeded(R.rx, R.rz, 57) * 4)
	return (lz == 0) if side == 0 else ((lz == 1) if side == 1 else ((lx == 0) if side == 2 else (lx == 1)))

func water_at(x: float, z: float) -> bool:
	if not is_water_chunk(floori(x / CHUNK), floori(z / CHUNK)):
		return false
	for d in decks:
		if x > d.x0 and x < d.x1 and z > d.z0 and z < d.z1:
			return false
	return true

# ---------------------------------------------------------------- facades
func _make_facades() -> void:
	var atlas := Image.create(512, 256, false, Image.FORMAT_RGB8)
	for i in 4:
		var bg := Color(["#31425f", "#2a4563", "#42506d", "#273d60"][i % 4])
		atlas.fill_rect(Rect2i(i * 128, 0, 128, 256), bg)
		for y in range(10, 250, 23):
			for x in range(10, 127, 19):
				var lit := rng.next() > 0.32
				var c := Color("#1b304b")
				var a := 0.55
				if lit:
					c = Color("#a7e7f4") if rng.next() > 0.55 else Color("#ffdb9d")
					a = rng.rnd(0.4, 0.93)
				atlas.fill_rect(Rect2i(i * 128 + x, y, 11, 15), bg.lerp(c, a))
	atlas.generate_mipmaps()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
global uniform float night;
varying flat float skin;
varying vec3 tint;
void vertex() {
	int f = int(UV2.x + 0.5);
	skin = f == 1 ? INSTANCE_CUSTOM.y : (f == 2 ? INSTANCE_CUSTOM.z : (f == 3 ? INSTANCE_CUSTOM.w : INSTANCE_CUSTOM.x));
	tint = pow(COLOR.rgb, vec3(2.2));
}
void fragment() {
	vec3 t = texture(atlas, vec2((skin + clamp(UV.x, 0.004, 0.996)) / 4.0, UV.y)).rgb;
	ALBEDO = t * tint;
	ROUGHNESS = 0.88;
	METALLIC = 0.07;
	EMISSION = t * (0.04 + 0.62 * night);
}
"""
	facade_mat = ShaderMaterial.new()
	facade_mat.shader = shader
	facade_mat.set_shader_parameter("atlas", ImageTexture.create_from_image(atlas))

# A 1x1x1 box without a bottom: +X, -X, +Z, -Z and the top, each with its own picture.
func _make_face_box() -> ArrayMesh:
	var faces := [
		[Vector3(1, 0, 0), [Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)]],
		[Vector3(-1, 0, 0), [Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)]],
		[Vector3(0, 0, 1), [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3(0, 0, -1), [Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)]],
		[Vector3(0, 1, 0), [Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)]]]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for f in faces.size():
		var base := pos.size()
		for k in 4:
			pos.append(faces[f][1][k] * 0.5)
			nor.append(faces[f][0])
			uv.append(uvs[k])
			uv2.append(Vector2(f, 0))
		idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

func _facade(b: L.Batch, x: float, y: float, z: float, w: float, h: float, d: float, skins: Array, tint := 1.0) -> void:
	b.add(_face_box, facade_mat, Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z)), Color(tint, tint, tint), Color(skins[0], skins[1], skins[2], skins[3]))

# ---------------------------------------------------------------- batched pieces
func _flat(b: L.Batch, x: float, y: float, z: float, w: float, d: float, material: Material) -> void:
	b.add(L.quad(1, 1), material, Transform3D(Basis(Vector3(w, 0, 0), Vector3(0, 0, -d), Vector3(0, 1, 0)), Vector3(x, y, z)))

func _vbox(b: L.Batch, x: float, y: float, z: float, w: float, h: float, d: float, color: String, material: Material = null) -> void:
	b.add(_unit, material if material else _vc, Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z)), Color(color))

func _cbox(b: L.Batch, x: float, y: float, z: float, w: float, h: float, d: float, material: Material, ry := 0.0) -> void:
	b.add(_unit, material, Transform3D(Basis.from_euler(Vector3(0, ry, 0)) * Basis.from_scale(Vector3(w, h, d)), Vector3(x, y, z)))

# ---------------------------------------------------------------- the starter city
func _starter_city() -> void:
	var b := L.Batch.new()
	var ground := L.node(L.quad(550, 550), M.grass, Vector3(0, -0.08, 0))
	ground.rotation.x = -PI / 2
	add_child(ground)
	for i in range(-4, 5):
		var p := i * 40.0
		roads.append(p)
		_shape_flat(p, 0, 18, 392, 0.015, "#273c54")
		_flat(b, p, 0.015, 0, 18, 392, M.road)
		_shape_flat(0, p, 392, 18, 0.015, "#273c54")
		_flat(b, 0, 0.0155, p, 392, 18, M.road)
		for k in range(-19, 20):
			var z := k * 10
			if absi(z % 40) < 8:
				continue
			_flat(b, p, 0.033, z, 0.28, 4.2, M.line)
			_shape_flat(p, z, 0.28, 4.2, 0.033, "#f0d98c")
			_flat(b, z, 0.034, p, 4.2, 0.28, M.line)
			_shape_flat(z, p, 4.2, 0.28, 0.034, "#f0d98c")
	# every street continues to a ring road 280 m out, which joins the roads of the districts
	for i in range(-4, 5):
		var p := i * 40.0
		for sg in [-1.0, 1.0]:
			_shape_flat(p, sg * 238, 18, 84, 0.016, "#273c54")
			_flat(b, p, 0.016, sg * 238, 18, 84, M.road)
			_shape_flat(sg * 238, p, 84, 18, 0.016, "#273c54")
			_flat(b, sg * 238, 0.0165, p, 84, 18, M.road)
			for k in 8:
				var at: float = -37.0 + k * 10.0
				_flat(b, p, 0.036, sg * 238 + at, 0.28, 5, M.line)
				_shape_flat(p, sg * 238 + at, 0.28, 5, 0.036, "#f0d98c")
				_flat(b, sg * 238 + at, 0.036, p, 5, 0.28, M.line)
				_shape_flat(sg * 238 + at, p, 5, 0.28, 0.036, "#f0d98c")
	for sg in [-1.0, 1.0]:
		_shape_flat(sg * 280, 0, 18, 578, 0.016, "#273c54")
		_flat(b, sg * 280, 0.016, 0, 18, 578, M.road)
		_shape_flat(0, sg * 280, 578, 18, 0.016, "#273c54")
		_flat(b, 0, 0.0165, sg * 280, 578, 18, M.road)
		for k in 56:
			var at: float = -277.0 + k * 10.0
			_flat(b, sg * 280, 0.036, at, 0.28, 5, M.line)
			_shape_flat(sg * 280, at, 0.28, 5, 0.036, "#f0d98c")
			_flat(b, at, 0.036, sg * 280, 5, 0.28, M.line)
			_shape_flat(at, sg * 280, 5, 0.28, 0.036, "#f0d98c")
	var planter := L.mat("#547c67")
	var roof := L.mat("#37485c", 0.15, 0.75)
	for i in range(-4, 4):
		for j in range(-4, 4):
			var cx := (i + 0.5) * 40
			var cz := (j + 0.5) * 40
			# the middle of the city is an open plaza, so the sky tubes and the spiral stand clear of the towers
			var plaza := Vector2(cx, cz).length() < 105
			var park := plaza or (i == -2 and j == 1) or (i == 2 and j == -2) or (i == -1 and j == -3)
			_shape_flat(cx, cz, 23, 23, 0.03, "#547c67" if park else "#728394")
			_flat(b, cx, 0.03, cz, 23, 23, planter if park else M.pavement)
			if park:
				_shape_flat(cx, cz, 3, 21, 0.04, "#728394")
				_shape_flat(cx, cz, 21, 3, 0.045, "#728394")
				_flat(b, cx, 0.04, cz, 3, 21, M.pavement)
				_flat(b, cx, 0.045, cz, 21, 3, M.pavement)
				for k in (3 if plaza else 12):
					var x := cx + rng.rnd(-9.5, 9.5)
					var z := cz + rng.rnd(-9.5, 9.5)
					if absf(x - cx) < 2.5 or absf(z - cz) < 2.5:
						continue
					var s := rng.rnd(0.6, 0.9)
					_starter_tree(b, x, z, s)
			else:
				var lot_slot := ((i * 3 + j * 5 + 16) & 3) if posmod(i + j + 8, 2) == 0 else -1
				var first := buildings.size()
				var slot := -1
				for dx in [-1.0, 1.0]:
					for dz in [-1.0, 1.0]:
						slot += 1
						var px: float = cx + dx * 4.8
						var pz: float = cz + dz * 4.8
						if slot == lot_slot:
							for o in _lot(b, px, pz, 0.0 if dz > 0 else PI, 9.6, 9.6, false, city_shapes, false):
								add_obstacle(o)
							continue
						if rng.next() < 0.13:
							_starter_tree(b, px, pz, 0.68)
							continue
						var w := rng.rnd(6.8, 9)
						var d := rng.rnd(6.8, 9)
						var h := rng.rnd(11, 52) * (1.3 if absf(cx) < 65 and absf(cz) < 65 else 0.85)
						_tower(b, px, pz, w, d, h, roof)
				if lot_slot >= 0:
					for q in range(first, buildings.size()):
						buildings[q].lot_block = true
	_finish_buildings()
	b.commit(self)
	_door_meshes(buildings, self)

func _shape_flat(x: float, z: float, w: float, d: float, y: float, c: String) -> void:
	city_shapes.append({"x": x, "z": z, "w": w, "d": d, "y": y, "c": hex_of(c)})

func _starter_tree(b: L.Batch, x: float, z: float, s: float) -> void:
	city_shapes.append({"x": x, "z": z, "r": 2.7 * s, "y": 5 * s, "round": true, "c": "#8ccaa4"})
	_cbox(b, x, 1.9 * s, z, 0.7 * s, 3.8 * s, 0.7 * s, L.mat("#664b3a"))
	add_obstacle({"x": x, "z": z, "w": 0.5 * s, "d": 0.5 * s, "top": 6 * s})
	var leaf := L.mat(LEAF_HEX[int(rng.next() * 3)])
	b.add(_ico, leaf, Transform3D(Basis.from_scale(Vector3.ONE * 2.7 * s), Vector3(x, 5 * s, z)))

# How tall a building may be here without the sky tubes or the spiral running through it (0 = leave the lot empty).
func sky_clear(x: float, z: float, w: float, d: float, h: float) -> float:
	for i in 38:
		var a := i * TAU / 38
		if absf(cos(a) * 58 - x) < w / 2 + 10 and absf(sin(a) * 58 - z) < d / 2 + 10:
			h = minf(h, 11 + i * 0.83 - 11)
	for t in [[0.0, 0.0, 83.0, 240.0, 3], [260.0, -180.0, 47.0, 145.0, 2]]:
		var cx: float = t[0]
		var cz: float = t[1]
		var r: float = t[2]
		var reach := r + 8.5 + maxf(w, d) / 2
		if absf(x - cx) > reach + 60 or absf(z - cz) > reach + 60:
			continue
		var n: int = t[4] * 96
		for i in n + 1:
			var k := float(i) / n
			var a: float = k * t[4] * TAU
			if absf(cx + cos(a) * r - x) < w / 2 + 8.5 and absf(cz + sin(a) * r - z) < d / 2 + 8.5:
				h = minf(h, 13 + k * t[3] - 10)
		for q in range(1, 6):
			var a: float = q / 6.0 * t[4] * TAU
			if absf(cx + cos(a) * (r - 8) - x) < w / 2 + 1.5 and absf(cz + sin(a) * (r - 8) - z) < d / 2 + 1.5:
				return 0.0  # a support pillar stands here
		if absf(x - (cx + r)) < w / 2 + 7.5 and z + d / 2 > cz - 49 and z - d / 2 < cz + 1:
			return 0.0  # the ramp up into the tube
	return 0.0 if h < 7 else h

func _tower(b: L.Batch, x: float, z: float, w: float, d: float, h: float, roof: Material) -> void:
	var skins := []
	for i in 4:
		skins.append(int(rng.next() * 4))
	h = sky_clear(x, z, w, d, h)
	if h == 0:
		rng.next()
		return
	city_shapes.append({"x": x, "z": z, "w": w + 0.2, "d": d + 0.2, "y": h, "c": "#3f566d", "edge": true})
	_facade(b, x, h / 2, z, w, h, d, skins)
	_cbox(b, x, h + 0.3, z, w + 0.2, 0.6, d + 0.2, roof)
	if rng.next() > 0.66:
		_cbox(b, x, h + 1.4, z, w * 0.5, 2, d * 0.4, M.dark)
		city_shapes.append({"x": x, "z": z, "w": w * 0.5, "d": d * 0.4, "y": h + 2.4, "c": "#1d283e"})
	add_obstacle({"x": x, "z": z, "w": w / 2, "d": d / 2, "top": h + 2})
	var n := _street_side(x, z)
	buildings.append({"x": x, "z": z, "w": w, "d": d, "h": h, "nx": n.x, "nz": n.y, "door": Vector2(x + n.x * w / 2, z + n.y * d / 2), "type": "home", "name": "", "npc": {}, "lot_block": false, "chunk": false, "order": buildings.size()})

func _street_side(x: float, z: float) -> Vector2:
	var use_x := (floori(x * 7 + z * 13 + 0.5) & 1) == 0
	if use_x:
		var s := signf(floorf(x / 40 + 0.5) * 40 - x)
		return Vector2(s if s != 0 else 1.0, 0)
	var s := signf(floorf(z / 40 + 0.5) * 40 - z)
	return Vector2(0, s if s != 0 else 1.0)

func _finish_buildings() -> void:
	var r := L.Mulberry.new(0x9e3779b9)
	var pick := func(list: Array) -> Variant: return list[int(r.next() * list.size())]
	buildings.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:  # nearest to the start first
		var a := Vector2(p.x, p.z - 26).length()
		var c := Vector2(q.x, q.z - 26).length()
		return a < c if a != c else p.order < q.order)
	var cand := 0
	var fixed := {0: "cars", 1: "missions", 2: "cafe", 3: "radio", 12: "cars", 30: "cars", 48: "cars", 8: "missions", 18: "missions", 28: "missions", 40: "missions"}
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var ci := -1
		if b.lot_block:  # shops only stand where there is a parking lot
			ci = cand
			cand += 1
		var roll := r.next()
		b.type = fixed.get(ci, "cafe" if roll < 0.34 else ("radio" if roll < 0.46 else "home")) if ci >= 0 else "home"
		b.id = i
		b.seed = int(r.next() * 1e6)
		var first: String = pick.call(People.NAMES)
		var shirt: String = pick.call(People.SHIRTS)
		var hair: String = pick.call(People.HAIRS)
		var skin: String = pick.call(People.SKINS)
		b.npc = {"name": first, "shirt": shirt, "hair": hair, "skin": skin}
		match b.type:
			"cafe":
				b.name = pick.call(CAFE_NAMES) + " Cafe"
			"missions":
				b.name = "Mission Office"
			"radio":
				b.name = "Radio " + pick.call(RADIO_NAMES)
			"cars":
				b.name = pick.call(STORE_NAMES) + " Car Store"
			_:
				b.name = first + "'s Home"

# ---------------------------------------------------------------- doors and signs
func _plate_mesh(w: float, h: float, r: float) -> ArrayMesh:
	var pos := PackedVector3Array([Vector3.ZERO])
	var idx := PackedInt32Array()
	for corner in [[w / 2 - r, h / 2 - r, 0.0], [-w / 2 + r, h / 2 - r, PI / 2], [-w / 2 + r, -h / 2 + r, PI], [w / 2 - r, -h / 2 + r, PI * 1.5]]:
		for k in 7:
			var a: float = corner[2] + k / 6.0 * PI / 2
			pos.append(Vector3(corner[0] + cos(a) * r, corner[1] + sin(a) * r, 0))
	for i in range(1, pos.size()):
		idx.append_array([0, i, 1 if i == pos.size() - 1 else i + 1])
	return L.tris(pos, idx)

func _sign_parts() -> Dictionary:
	if _signs.has("types"):
		return _signs.types
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["system-ui", "Segoe UI", "sans-serif"])
	font.font_weight = 700
	var border := _plate_mesh(5.14, 1.39, 0.29)
	var types := {}
	for t in BTYPES:
		var text := TextMesh.new()
		text.text = BTYPES[t].label
		text.font = font
		text.font_size = 34
		text.pixel_size = 1.46 / 72.0
		text.depth = 0.0
		types[t] = {"border": border, "plate": _plate_mesh(5.02, 1.27, 0.24), "text": text}
	_signs["types"] = types
	return types

func _door_meshes(list: Array, parent: Node3D) -> void:
	if list.is_empty():
		return
	var b := L.Batch.new()
	var leaf := L.mat("#4a3426", 0.05, 0.7)
	var frame_base := Color("#d9d2c3").srgb_to_linear()
	var parts := _sign_parts()
	var white := L.basic("#ffffff")
	for o in list:
		var basis := Basis.from_euler(Vector3(0, atan2(o.nx, o.nz), 0))
		var door: Vector2 = o.door
		var at := func(off: float, y: float) -> Vector3: return Vector3(door.x + o.nx * off, y, door.y + o.nz * off)
		b.add(_unit, leaf, Transform3D(basis * Basis.from_scale(Vector3(2.4, 3.3, 0.3)), at.call(0.14, 1.65)))
		var plate := Color(BTYPES[o.type].plate).srgb_to_linear()
		var tinted := Color(frame_base.r * plate.r, frame_base.g * plate.g, frame_base.b * plate.b).linear_to_srgb()
		b.add(_unit, _vc_frame, Transform3D(basis * Basis.from_scale(Vector3(3.1, 3.8, 0.2)), at.call(0.05, 1.9)), tinted)
		var p: Dictionary = parts[o.type]
		b.add(p.border, white, Transform3D(basis, at.call(0.12, 4.9)))
		b.add(p.plate, L.basic(BTYPES[o.type].plate), Transform3D(basis, at.call(0.135, 4.9)))
		b.add(p.text, white, Transform3D(basis, at.call(0.15, 4.88)))
	b.commit(parent)

# ---------------------------------------------------------------- parking lots
# A lot in local form: x across, z away from the building. Returns what is solid on it (nothing: they are left empty).
func _lot(b: L.Batch, ox: float, oz: float, yaw: float, W: float, D: float, walk: bool, rec: Variant, dry: bool) -> Array:
	var cs := cos(yaw)
	var sn := sin(yaw)
	var boxes := []
	var add := func(x: float, y: float, z: float, w: float, h: float, d: float, c: String) -> void:
		boxes.append([x, y, z, w, h, d, c])
	add.call(0, 0.04, 0, W, 0.04, D, "#3c4650")
	add.call(0, 0.04, D / 2 + 1.1, W, 0.04, 2.4, "#3c4650")  # asphalt, plus a curb cut out to the street
	var row_z := -D / 2 + 3.4
	for lx in ([-7.0, -3.8, -0.6, 0.6, 3.8, 7.0] if walk else [-4.8, -1.6, 1.6, 4.8]):
		add.call(lx, 0.075, row_z, 0.16, 0.02, 6.4, "#f2f2f2")
	add.call(0, 0.075, row_z - 3.2, W - 1, 0.02, 0.16, "#f2f2f2")
	var sx := W / 2 - 0.5
	var sz := D / 2 + 0.4
	add.call(sx, 1.25, sz, 0.18, 2.5, 0.18, "#8a8f98")
	add.call(sx, 2.7, sz, 1.5, 1.5, 0.12, "#2f6fd6")
	add.call(sx - 0.25, 2.65, sz + 0.08, 0.22, 0.95, 0.1, "#ffffff")
	add.call(sx + 0.05, 3.0, sz + 0.08, 0.62, 0.4, 0.1, "#ffffff")
	add.call(sx + 0.05, 2.55, sz + 0.08, 0.62, 0.3, 0.1, "#ffffff")
	var along_z := absf(cs) > 0.5
	if rec != null:
		for q in boxes:
			rec.append({"x": ox + q[0] * cs + q[2] * sn, "z": oz - q[0] * sn + q[2] * cs, "w": q[3] if along_z else q[5], "d": q[5] if along_z else q[3], "y": q[1], "c": "#475660" if q[6] == "#3c4650" else q[6]})
		if dry:
			return []
	var turn := Basis.from_euler(Vector3(0, yaw, 0))
	for q in boxes:
		var pos := Vector3(ox + q[0] * cs + q[2] * sn, q[1], oz - q[0] * sn + q[2] * cs)
		b.add(_unit, _vc_lot, Transform3D(turn * Basis.from_scale(Vector3(q[3], q[4], q[5])), pos), Color(q[6]))
	return []

# a lot in front of a shop door in the streamed districts
func _door_lot(c: Dictionary, b: L.Batch, o: Dictionary, rec: Variant) -> void:
	var clash := func(d: float) -> bool:
		var mx: float = o.door.x + o.nx * (1.2 + d / 2)
		var mz: float = o.door.y + o.nz * (1.2 + d / 2)
		var hw: float = d / 2 if o.nx != 0 else 7.0
		var hd: float = 7.0 if o.nx != 0 else d / 2
		for q in c.blds:
			if not is_same(q, o) and absf(mx - q.x) < q.w / 2 + hw - 0.05 and absf(mz - q.z) < q.d / 2 + hd - 0.05:
				return true
		return false
	var D := 9.0
	while D >= 7 and clash.call(D):
		D -= 0.5
	if D < 7:
		return
	var yaw := atan2(o.nx, o.nz)
	_lot(b, o.door.x + o.nx * (1.2 + D / 2), o.door.y + o.nz * (1.2 + D / 2), yaw, 14, D, true, rec, rec != null)

# ---------------------------------------------------------------- landmarks and sea
func _beacon() -> void:
	add_obstacle({"x": -228, "z": -228, "w": 4.5, "d": 4.5, "top": 75})
	add_child(L.box(9, 65, 9, L.mat("#677a90", 0.35, 0.45), -228, 32.5, -228))
	add_child(L.node(L.sphere(5.2, 14, 10), M.cyan, Vector3(-228, 69, -228)))

func _sea() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform vec4 color : source_color;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz;
	float a1 = p.x * .21 + TIME * 1.1, a2 = p.y * .17 - TIME * .9, a3 = (p.x + p.y) * .43 + TIME * 1.7, a4 = (p.x - p.y) * .9 - TIME * 2.3;
	vec3 rip = vec3(cos(a1) * .21 + cos(a3) * .26 + cos(a4) * .31, 0.0, cos(a2) * .17 + cos(a3) * .26 - cos(a4) * .31);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(rip, 0.0)).xyz * .33);
	ALBEDO = color.rgb * (1.0 + (sin(a1) + sin(a2) + sin(a3) * .6) * .035);
	METALLIC = .12;
	ROUGHNESS = .2;
	ALPHA = color.a;
}
"""
	var water := ShaderMaterial.new()
	water.shader = shader
	water.set_shader_parameter("color", Color(Color("#2a8fb5"), 0.86))
	var plane := PlaneMesh.new()
	plane.size = Vector2(28000, 28000)
	ocean = L.node(plane, water, Vector3(0, -0.35, 0))
	ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ocean)
	bed = L.node(plane, L.mat("#1a5870"), Vector3(0, -6, 0))
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bed)
	foam_mat = L.basic("#ffffff", 0.45).duplicate()

func _spiral() -> void:
	var tube := L.mat("#668e9e", 0.25, 0.42)
	var b := L.Batch.new()
	var ring := L.torus(9, 0.75, 7, 16)
	var prev := Vector3.ZERO
	for i in 38:
		var a := i * TAU / 38
		var p := Vector3(cos(a) * 58, 11 + i * 0.83, sin(a) * 58)
		var basis := Basis.from_euler(Vector3(0.18, -a, 0), EULER_ORDER_XYZ)
		b.add(ring, tube, Transform3D(basis, p))
		for k in 16:
			var u0 := k / 16.0 * TAU
			var u1 := (k + 1) / 16.0 * TAU
			spiral_lines.append([basis * Vector3(cos(u0) * 9, sin(u0) * 9, 0) + p, basis * Vector3(cos(u1) * 9, sin(u1) * 9, 0) + p])
		if i > 0:
			var dir := p - prev
			b.add(L.cyl(0.65, 0.65, 1, 6), tube, Transform3D(Basis(Quaternion(Vector3.UP, dir.normalized())) * Basis.from_scale(Vector3(1, dir.length(), 1)), (p + prev) / 2))
			spiral_lines.append([prev, p])
		prev = p
	b.commit(self)

func _lines(vertices: PackedVector3Array, material: Material, primitive := Mesh.PRIMITIVE_LINES) -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(primitive, a)
	var n := L.node(mesh, material)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n

# A woven tunnel that climbs in a helix, with a road along its floor and a ramp up into it.
func _sky_tube(cx: float, cz: float, radius: float, height: float, loops: int) -> void:
	var segments := loops * 96
	var sides := 12
	var width := 8.0
	var points := PackedVector3Array()
	var tangents := PackedVector2Array()
	var paths := []
	for i in segments + 1:
		var t := float(i) / segments
		var a := t * loops * TAU
		var pos := Vector3(cos(a) * radius, 13 + t * height, sin(a) * radius)
		var tangent := Vector3(-sin(a) * radius * loops * TAU, height, cos(a) * radius * loops * TAU).normalized()
		points.append(Vector3(cx + pos.x, pos.y - 6.7, cz + pos.z))
		tangents.append(Vector2(tangent.x, tangent.z))
		var right := Vector3.UP.cross(tangent).normalized()
		var vertical := tangent.cross(right).normalized()
		var ring := PackedVector3Array()
		for j in sides:
			var ang := j * TAU / sides
			ring.append(pos + right * cos(ang) * width + vertical * sin(ang) * width)
		paths.append(ring)
	var group := Node3D.new()
	group.position = Vector3(cx, 0, cz)
	add_child(group)
	for band in 5:
		var v := PackedVector3Array()
		for i in segments:
			if int(float(i) / segments * 5) != band:
				continue
			for j in sides:  # two opposing diagonals make a diamond knit, plus a few cross ribs
				var a: Vector3 = paths[i][j]
				v.append_array([a, paths[i + 1][(j + 1) % sides], a, paths[i + 1][(j + sides - 1) % sides]])
				if i % 9 == 0:
					v.append_array([a, paths[i][(j + 1) % sides]])
		group.add_child(_lines(v, L.basic(TUBE_COLORS[band], 0.9)))
	var floor_pos := PackedVector3Array()
	var floor_idx := PackedInt32Array()
	var rails := [PackedVector3Array(), PackedVector3Array()]
	for i in segments + 1:
		var q := points[i]
		var n := tangents[i].length()
		if n == 0:
			n = 1
		var rx := tangents[i].y / n * 5.2
		var rz := -tangents[i].x / n * 5.2
		var x := q.x - cx
		var z := q.z - cz
		var y := q.y - 0.12
		floor_pos.append_array([Vector3(x - rx, y, z - rz), Vector3(x + rx, y, z + rz)])
		rails[0].append(Vector3(x - rx, y + 1.1, z - rz))
		rails[1].append(Vector3(x + rx, y + 1.1, z + rz))
		if i < segments:
			var k := i * 2
			floor_idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	var road := L.own("#788e99", 0, 0.8)
	road.cull_mode = BaseMaterial3D.CULL_DISABLED
	group.add_child(L.node(L.tris(floor_pos, floor_idx), road))
	for rail in rails:
		group.add_child(_lines(rail, L.basic("#7ff7ff"), Mesh.PRIMITIVE_LINE_STRIP))
	var entry := points[0]
	var slope := L.own("#697e8a", 0, 0.85)
	slope.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_child(L.node(L.tris(PackedVector3Array([Vector3(-7, 0, -48), Vector3(7, 0, -48), Vector3(-7, entry.y, 0), Vector3(7, entry.y, 0)]), PackedInt32Array([0, 1, 2, 1, 3, 2])), slope, Vector3(entry.x, 0, entry.z)))
	for side in [-1.0, 1.0]:
		add_child(L.box(0.5, 0.65, 49, L.mat("#b3bdc4"), entry.x + side * 7, entry.y * 0.5 + 0.5, entry.z - 24))
	sky_tracks.append({"points": points, "tan": tangents, "width": 9.0, "cx": cx, "cz": cz, "r": radius,
		"entrance": {"x": entry.x, "z0": entry.z - 48, "z1": entry.z, "height": entry.y, "width": 7.0}})
	for k in range(1, 6):
		var i := int(segments * k / 6.0)
		var v: Vector3 = paths[i][6]
		group.add_child(L.box(2.2, v.y, 2.2, L.mat("#83929a"), v.x, v.y / 2, v.z))
		add_obstacle({"x": cx + v.x, "z": cz + v.z, "w": 1.1, "d": 1.1, "top": v.y - 8})

# The height of a tube road or entrance ramp under the wheels, or null. Sets track_hit.
func sky_track_height(x: float, z: float, current: float) -> Variant:
	var best: Variant = null
	var score := INF
	track_hit = {}
	for track in sky_tracks:
		var e: Dictionary = track.entrance
		if absf(x - e.x) < e.width and z >= e.z0 and z <= e.z1:
			var h: float = e.height * (z - e.z0) / (e.z1 - e.z0)
			if h - current <= 1.6 and current - h <= 2.6 and absf(h - current) < score:
				score = absf(h - current)
				best = h
				track_hit = {}
		if absf(Vector2(x - track.cx, z - track.cz).length() - track.r) > track.width + 2:
			continue
		var pts: PackedVector3Array = track.points
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var vx := b.x - a.x
			var vz := b.z - a.z
			var len2 := vx * vx + vz * vz
			var t := clampf(((x - a.x) * vx + (z - a.z) * vz) / (len2 if len2 != 0 else 1.0), 0, 1)
			var d := Vector2(x - a.x - vx * t, z - a.z - vz * t).length()
			var h := a.y + (b.y - a.y) * t
			if d < track.width and h - current <= 1.6 and current - h <= 2.6:
				var v := d + absf(h - current) * 0.6
				if v < score:
					score = v
					best = h
					track_hit = {"track": track, "i": i}
	for track in slides:
		var pts: PackedVector3Array = track.points
		if absf(z - pts[0].z) >= track.width or x < pts[0].x - track.width or x > pts[pts.size() - 1].x + track.width:
			continue
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var t := clampf((x - a.x) / (b.x - a.x), 0, 1)
			var d := Vector2(x - a.x - (b.x - a.x) * t, z - a.z).length()
			var h := a.y + (b.y - a.y) * t
			if d < track.width and h - current <= 1.6 and current - h <= 2.6:
				var v := d + absf(h - current) * 0.6
				if v < score:
					score = v
					best = h
					track_hit = {"track": track, "i": i}
	return best

# ---- 2.5.0: a drivable rainbow slide in every playground district: up, over the top, and down two bumps.
const RAINBOW := ["#ff4d4d", "#ff9f1c", "#ffe14d", "#4cd964", "#2ec4ff", "#5b6cff", "#b45cff"]
const SLIDE_LEN := 180.0
const SLIDE_H := 30.0
var _slide_mat: StandardMaterial3D

static func _slide_y(t: float) -> float:
	if t < 0.4:
		var up := t / 0.4
		return SLIDE_H * up * up * (3 - 2 * up)
	if t < 0.5:
		return SLIDE_H
	var s := (t - 0.5) / 0.5
	return SLIDE_H * (1 - s * s * (3 - 2 * s)) + 3 * pow(sin(s * PI * 3), 2) * (1 - s)

func _rainbow_slide(c: Dictionary, b: L.Batch, x0: float, z: float, rec: Variant) -> void:
	if rec != null:
		for k in 14:
			rec.append({"x": x0 + SLIDE_LEN * (k + 0.5) / 14, "z": z, "w": SLIDE_LEN / 14, "d": 10.8, "y": _slide_y((k + 0.5) / 14) + 0.1, "c": RAINBOW[k % 7]})
		return
	var n := 60
	var points := PackedVector3Array()
	for i in n + 1:
		points.append(Vector3(x0 + SLIDE_LEN * i / n, _slide_y(float(i) / n), z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(p: Vector3, q: Vector3, r: Vector3, s: Vector3, hex: String) -> void:
		for v in [p, q, r, q, s, r]:
			st.set_color(Color(hex))
			st.add_vertex(v)
	for i in n:
		var p := points[i]
		var q := points[i + 1]
		for k in 7:
			var a := Vector3(0, 0.04, -5.25 + k * 1.5)
			var w := Vector3(0, 0, 1.5)
			quad.call(p + a, q + a, p + a + w, q + a + w, RAINBOW[k])
		for side in [-5.4, 5.4]:
			var a := Vector3(0, 0, side)
			var up := Vector3(0, 1.2, 0)
			quad.call(p + a, q + a, p + a + up, q + a + up, "#ffffff" if i % 2 else "#ff70b2")
	if _slide_mat == null:
		_slide_mat = StandardMaterial3D.new()
		_slide_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_slide_mat.vertex_color_use_as_albedo = true
		_slide_mat.vertex_color_is_srgb = true
		_slide_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	c.node.add_child(L.node(st.commit(), _slide_mat))
	for k in 3:
		var t := 0.42 + k * 0.04
		var hoop := L.node(L.torus(7.5, 0.4, 6, 24), L.basic(RAINBOW[k * 2]), Vector3(x0 + SLIDE_LEN * t, _slide_y(t) + 2, z))
		hoop.rotation.y = PI / 2
		c.node.add_child(hoop)
	for i in range(12, 49, 6):
		var p := points[i]
		if p.y < 8:
			continue
		_cbox(b, p.x, (p.y - 1) / 2, z, 0.9, p.y - 1, 0.9, L.mat("#eef2f7"))
		_chunk_obs(c, {"x": p.x, "z": z, "w": 0.45, "d": 0.45, "top": p.y - 5})  # well under the road
	var track := {"points": points, "width": 7.0, "slide": true}
	slides.append(track)
	c.get_or_add("tracks", []).append(track)

# The sides and the tall end of an entrance ramp are solid.
func entrance_blocked(x: float, z: float, y: float) -> bool:
	for t in sky_tracks:
		var e: Dictionary = t.entrance
		if absf(x - e.x) < e.width + 1.2 and z >= e.z0 - 0.5 and z <= e.z1 + 0.5 and e.height * clampf((z - e.z0) / (e.z1 - e.z0), 0, 1) - y > 1.6:
			return true
	return false

# Palms round the starter district, kept off the roads.
func _palm_circle() -> void:
	var b := L.Batch.new()
	var off := func(v: float) -> float:
		var k := floorf(v / CHUNK + 0.5) * CHUNK
		return k + 16 if absf(v - k) < 14 else v
	for i in 24:
		var a := i / 24.0 * TAU
		var r := 440.0 + i % 4 * 18
		var x: float = off.call(cos(a) * r)
		var z: float = off.call(sin(a) * r)
		ring_palms.append(Vector2(x, z))
		add_obstacle(_palm(b, x, z, 0.9))
	b.commit(self)

func _palm(b: L.Batch, x: float, z: float, k := 1.0) -> Dictionary:
	_cbox(b, x, 3 * k, z, 0.45 * k, 6 * k, 0.45 * k, L.mat("#664b3a"))
	b.add(_leaf_cone, L.mat("#5fae80"), Transform3D(Basis.from_scale(Vector3(4.5 * k, 3 * k, 4.5 * k)), Vector3(x, 7 * k, z)))
	return {"x": x, "z": z, "w": 0.35 * k, "d": 0.35 * k, "top": 8 * k}

# ---------------------------------------------------------------- districts
func _chunk_obs(c: Dictionary, o: Dictionary) -> void:
	add_obstacle(o)
	c.obs.append(o)

# Buildings in the streamed districts: solid, with a door and a person. Always the same, and removed when the district unloads.
func _district_building(c: Dictionary, cx: int, cz: int, i: int, x: float, z: float, w: float, d: float, h: float, tag: int, dry: bool, grid: bool, shop: bool) -> Dictionary:
	if not dry:
		_chunk_obs(c, {"x": x, "z": z, "w": w / 2, "d": d / 2, "top": h})
	var n := Vector2.ZERO
	if grid:  # a tower in a city grid: its door faces the nearest street, like the main city
		n = _street_side(x, z)
	else:
		var west := x - w / 2 - cx * CHUNK
		var east := (cx + 1) * CHUNK - x - w / 2
		var north := z - d / 2 - cz * CHUNK
		var south := (cz + 1) * CHUNK - z - d / 2
		var m := minf(minf(west, east), minf(north, south))
		if m == west:
			n = Vector2(-1, 0)
		elif m == east:
			n = Vector2(1, 0)
		elif m == north:
			n = Vector2(0, -1)
		else:
			n = Vector2(0, 1)
	var rr := func(k: int) -> float: return L.seeded(cx * 13 + i * 7 + k, cz * 29 + i * 3 + k, tag)
	var pick := func(list: Array, k: int) -> Variant: return list[int(rr.call(k) * list.size())]
	var roll: float = rr.call(1)
	var type := "home" if grid and not shop else ("cafe" if roll < 0.2 else ("radio" if roll < 0.28 else ("missions" if roll < 0.33 else ("cars" if roll < 0.36 else "home"))))
	var first: String = pick.call(People.NAMES, 2)
	var o := {"x": x, "z": z, "w": w, "d": d, "h": h, "nx": n.x, "nz": n.y, "door": Vector2(x + n.x * w / 2, z + n.y * d / 2), "type": type,
		"seed": int(rr.call(6) * 1e6), "chunk": true, "no_lot": false, "lot_block": false,
		"npc": {"name": first, "shirt": pick.call(People.SHIRTS, 3), "hair": pick.call(People.HAIRS, 4), "skin": pick.call(People.SKINS, 5)}, "name": ""}
	match type:
		"cafe":
			o.name = pick.call(CAFE_NAMES, 7) + " Cafe"
		"missions":
			o.name = "Mission Office"
		"radio":
			o.name = "Radio " + pick.call(RADIO_NAMES, 8)
		"cars":
			o.name = pick.call(STORE_NAMES, 9) + " Car Store"
		_:
			o.name = first + "'s Home"
	if not dry:
		buildings.append(o)
	c.blds.append(o)
	return o

# The welcome sign's lettering, coloured from pink over yellow to aqua.
func _gradient_mat(width: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float width = 16.0;
varying float u;
void vertex() { u = clamp(VERTEX.x / width + 0.5, 0.0, 1.0); }
void fragment() {
	vec3 a = vec3(1.0, 0.439, 0.698), b = vec3(1.0, 0.82, 0.427), c = vec3(0.341, 0.953, 0.882);
	vec3 col = u < 0.5 ? mix(a, b, u * 2.0) : mix(b, c, u * 2.0 - 1.0);
	ALBEDO = pow(col, vec3(2.2));
}
"""
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("width", width)
	return m

func _welcome_sign(name: String) -> Node3D:
	var n := Node3D.new()
	n.add_child(L.node(L.quad(16, 5), L.basic("#0b1a2b")))
	var grad := _gradient_mat(16)
	for s in [[15.63, 0.25, 0.0, 2.28], [15.63, 0.25, 0.0, -2.28], [0.25, 4.8, -7.69, 0.0], [0.25, 4.8, 7.69, 0.0]]:
		n.add_child(L.node(L.quad(s[0], s[1]), grad, Vector3(s[2], s[3], 0.01)))
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["system-ui", "Segoe UI", "sans-serif"])
	bold.font_weight = 700
	var px := 5.0 / 160.0
	var welcome := TextMesh.new()
	welcome.text = "W E L C O M E   T O"
	welcome.font = bold
	welcome.font_size = 24
	welcome.pixel_size = px
	welcome.depth = 0
	n.add_child(L.node(welcome, L.basic("#9fe9ff"), Vector3(0, 1.3, 0.02)))
	var italic := bold.duplicate()
	italic.font_italic = true
	var label := TextMesh.new()
	label.text = name.to_upper()
	label.font = italic
	var size := 66
	while italic.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 460 and size > 22:
		size -= 4
	label.font_size = size
	label.pixel_size = px
	label.depth = 0
	n.add_child(L.node(label, grad, Vector3(0, -0.9, 0.02)))
	return n

# One 280 m district of a city: streets every 40 m like the main city, sidewalks, towers with doors, parks and lots.
func _city_chunk(c: Dictionary, b: L.Batch, cx: int, cz: int, rec: Variant, R: Dictionary) -> void:
	var x0 := cx * CHUNK
	var z0 := cz * CHUNK
	var road_hex := hex_of("#273c54")
	var pave_hex := hex_of("#728394")
	var plant_hex := hex_of("#547c67")
	var dry: bool = rec != null
	var tree := func(x: float, z: float, s: float) -> void:
		if sky_clear(x, z, 3, 3, 200) == 0.0:  # the foot of a rainbow tube stays clear
			return
		if dry:
			rec.append({"x": x, "z": z, "r": 2.7 * s, "y": 5 * s, "round": true, "c": "#8ccaa4"})
			return
		_vbox(b, x, 1.9 * s, z, 0.7 * s, 3.8 * s, 0.7 * s, "#664b3a")
		b.add(_ico, _vc, Transform3D(Basis.from_scale(Vector3.ONE * 2.7 * s), Vector3(x, 5 * s, z)), Color(LEAF_HEX[int(L.seeded(x, z, 5) * 3)]))
		_chunk_obs(c, {"x": x, "z": z, "w": 0.5 * s, "d": 0.5 * s, "top": 6 * s})
	for k in 7:  # streets
		var sx := x0 + k * 40
		var sz := z0 + k * 40
		if dry:
			rec.append({"x": sx, "z": z0 + CHUNK / 2, "w": 18.0, "d": CHUNK, "y": 0.015, "c": road_hex})
			rec.append({"x": x0 + CHUNK / 2, "z": sz, "w": CHUNK, "d": 18.0, "y": 0.015, "c": road_hex})
			continue
		_flat(b, sx, 0.02, z0 + CHUNK / 2, 18, CHUNK, M.road)
		_flat(b, x0 + CHUNK / 2, 0.021, sz, CHUNK, 18, M.road)
		for t in 28:
			var gz := z0 + t * 10.0
			var gx := x0 + t * 10.0
			if absf(fmod(gz, 40.0)) >= 8:
				_flat(b, sx, 0.04, gz, 0.28, 4.2, M.line)
			if absf(fmod(gx, 40.0)) >= 8:
				_flat(b, gx, 0.041, sz, 4.2, 0.28, M.line)
	var shop_block := false
	for bi in 7:
		for bj in 7:
			var bx := x0 + 20 + bi * 40
			var bz := z0 + 20 + bj * 40
			var gi := floori(bx / 40)
			var gj := floori(bz / 40)
			var dr := Vector2(bx - R.x, bz - R.z).length()
			var clear := absf(bx) < 60 and bz > 470 and bz < 790  # the sky-dive landing corridor stays open
			var plaza := dr < 100
			var park := plaza or clear or L.seeded(gi, gj, 41) < 0.07
			if dry:
				rec.append({"x": bx, "z": bz, "w": 23.0, "d": 23.0, "y": 0.03, "c": plant_hex if park else pave_hex})
			else:
				_flat(b, bx, 0.03, bz, 23, 23, L.mat("#547c67") if park else M.pavement)
			if park:
				if dry:
					rec.append({"x": bx, "z": bz, "w": 3.0, "d": 21.0, "y": 0.04, "c": pave_hex})
					rec.append({"x": bx, "z": bz, "w": 21.0, "d": 3.0, "y": 0.045, "c": pave_hex})
				else:
					_flat(b, bx, 0.04, bz, 3, 21, M.pavement)
					_flat(b, bx, 0.045, bz, 21, 3, M.pavement)
				for k in (0 if clear else (3 if plaza else 8)):
					var tx := bx + L.seeded(gi * 7 + k, gj, 43) * 19 - 9.5
					var tz := bz + L.seeded(gj * 5 + k, gi, 44) * 19 - 9.5
					if absf(tx - bx) < 2.5 or absf(tz - bz) < 2.5:
						continue
					tree.call(tx, tz, 0.6 + L.seeded(gi + k, gj, 45) * 0.3)
				continue
			var lot_slot := ((gi * 3 + gj * 5 + 16) & 3) if ((gi + gj) & 1) == 0 else -1
			shop_block = lot_slot >= 0
			var slot := -1
			for dx in [-1.0, 1.0]:
				for dz in [-1.0, 1.0]:
					slot += 1
					var px: float = bx + dx * 4.8
					var pz: float = bz + dz * 4.8
					var bk := (bi * 7 + bj) * 4 + slot
					if slot == lot_slot:
						if sky_clear(px, pz, 9.6, 9.6, 200) != 0.0:
							_lot(b, px, pz, 0.0 if dz > 0 else PI, 9.6, 9.6, false, rec, dry)
						continue
					if L.seeded(gi, gj, 50 + slot) < 0.13:
						tree.call(px, pz, 0.68)
						continue
					var w := 6.8 + L.seeded(gi, gj, 60 + slot) * 2.2
					var d := 6.8 + L.seeded(gi, gj, 70 + slot) * 2.2
					var h: float = (11 + L.seeded(gi, gj, 80 + slot) * 41) * R.sky * (1.3 if Vector2(px - R.x, pz - R.z).length() < 130 else 0.85)
					h = sky_clear(px, pz, w, d, clampf(h, 9, 95))
					if h == 0:
						continue
					var roof2 := L.seeded(gi, gj, 100 + slot) > 0.66
					if dry:
						rec.append({"x": px, "z": pz, "w": w + 0.2, "d": d + 0.2, "y": h, "c": "#3f566d", "edge": true})
						if roof2:
							rec.append({"x": px, "z": pz, "w": w * 0.5, "d": d * 0.4, "y": h + 2.4, "c": "#1d283e"})
					else:
						var v := roundf((0.72 + L.seeded(gi, gj, 90 + slot) * 0.28) * 255) / 255.0
						var skin := posmod(gi + gj + slot, 4)
						_facade(b, px, h / 2, pz, w, h, d, [skin, skin, skin, skin], v)
						_vbox(b, px, h + 0.3, pz, w + 0.2, 0.6, d + 0.2, "#37485c")
						if roof2:
							_vbox(b, px, h + 1.4, pz, w * 0.5, 2, d * 0.4, "#142338")
					var o := _district_building(c, cx, cz, bk, px, pz, w, d, h, 7, dry, true, shop_block)
					o.no_lot = true
	# roundabout, monument and welcome sign in the middle of the city
	if R.kind == "city" and R.x == x0 and R.z == z0:
		if dry:
			rec.append({"x": x0, "z": z0, "r": 14.0, "y": 0.06, "round": true, "c": plant_hex})
			rec.append({"x": x0, "z": z0, "w": 8.0, "d": 8.0, "y": 1.6, "c": "#b9c8d4"})
			rec.append({"x": x0, "z": z0, "w": 3.4, "d": 3.4, "y": 48.0, "c": "#e3edf4", "edge": true})
			rec.append({"x": x0, "z": z0, "r": 2.6, "y": 50.0, "round": true, "c": "#e6f9f6"})
		else:
			var disc := L.node(L.circle(14, 32), L.mat("#547c67", 0, 0.92), Vector3(x0, 0.06, z0))
			disc.rotation.x = -PI / 2
			c.node.add_child(disc)
			_cbox(b, x0, 0.8, z0, 8, 1.6, 8, L.mat("#9fb0bf", 0.3, 0.6))
			_cbox(b, x0, 24, z0, 3.4, 48, 3.4, L.mat("#d7e4ee", 0.25, 0.5))
			c.node.add_child(L.node(L.sphere(2.6, 14, 10), L.basic("#43ffe6"), Vector3(x0, 50, z0)))
			for s in [[0.0, 1.9, 0.0], [0.0, -1.9, PI], [1.9, 0.0, PI / 2], [-1.9, 0.0, -PI / 2]]:
				var sign := _welcome_sign(R.name)
				sign.position = Vector3(x0 + s[0], 38, z0 + s[1])
				sign.rotation.y = s[2]
				c.node.add_child(sign)
			_chunk_obs(c, {"x": x0, "z": z0, "w": 4.0, "d": 4.0, "top": 50.0})

func _add_boat(c: Dictionary, x: float, z: float, along_x: bool, hex: String, sail: bool) -> void:
	var grp := Node3D.new()
	grp.position = Vector3(x, -0.25, z)
	grp.rotation.y = PI / 2 if along_x else 0.0
	var col := L.mat(hex, 0.1, 0.5)
	var hull := L.mat("#f4f6f8", 0.1, 0.45)
	var part := func(bx: float, by: float, bz: float, sw: float, sh: float, sd: float, m: Material, ry := 0.0) -> void:
		var me := L.node(_unit, m, Vector3(bx, by, bz))
		me.scale = Vector3(sw, sh, sd)
		me.rotation.y = ry
		grp.add_child(me)
	part.call(0, 0.55, 0.4, 3.2, 1.3, 8, hull)
	part.call(0, 0.5, -4.2, 2.3, 1.3, 2.3, hull, PI / 4)
	part.call(0, 0.98, 0.4, 3.3, 0.28, 8.1, col)
	if sail:
		part.call(0, 6, -0.2, 0.14, 10, 0.14, hull)
		part.call(0.15, 6.4, 1.1, 0.1, 8.4, 4.6, L.mat("#fff6de", 0, 0.9))
	else:
		part.call(0, 1.9, 1.1, 2.2, 1.2, 3.2, hull)
		part.call(0, 2.2, 0.3, 2.25, 0.7, 1.2, L.mat("#79d0ec", 0.3, 0.1))
		part.call(0, 2.7, 1.2, 2.5, 0.14, 3.4, col)
	c.node.add_child(grp)
	c.bob.append({"o": grp, "y": -0.25, "p": L.seeded(x, z, 5) * 6.28})
	var w := 9.4 if along_x else 3.4
	var d := 3.4 if along_x else 9.4
	_chunk_obs(c, {"x": x, "z": z, "w": w / 2, "d": d / 2, "top": 4.0})

func _water_life(c: Dictionary, cx: int, cz: int) -> void:
	for i in 2:
		var x := cx * CHUNK + 55 + L.seeded(cx, cz, i + 81) * 170
		var z := cz * CHUNK + 55 + L.seeded(cz, cx, i + 91) * 170
		var sail := L.seeded(cx, cz, i + 71) < 0.55
		_add_boat(c, x, z, L.seeded(cx, i, cz) < 0.5, ["#ff5c7a", "#ffd34d", "#43b0ff", "#5fd84a", "#ff8a2a"][int(L.seeded(cz, i, cx) * 5)], sail)
	for i in 4:
		var buoy := L.node(L.sphere(0.8, 8, 6), L.mat("#ff6a00", 0, 0.5, 0.35), Vector3(cx * CHUNK + 30 + L.seeded(cx, i, 3) * 220, -0.2, cz * CHUNK + 30 + L.seeded(cz, i, 4) * 220))
		c.node.add_child(buoy)
		c.bob.append({"o": buoy, "y": -0.2, "p": float(i)})

# The side of a district that meets the sea.
func _shore_side(c: Dictionary, b: L.Batch, cx: int, cz: int, ox: int, oz: int, R: Dictionary, is_city: bool, rec: Variant) -> void:
	var x0 := cx * CHUNK
	var z0 := cz * CHUNK
	var ex := (x0 + CHUNK if ox > 0 else x0) if ox != 0 else x0 + CHUNK / 2
	var ez := (z0 + CHUNK if oz > 0 else z0) if oz != 0 else z0 + CHUNK / 2
	var tx := 1.0 if oz != 0 else 0.0
	var tz := 1.0 if ox != 0 else 0.0
	var P := func(d: float, u: float) -> Vector2: return Vector2(ex + ox * d + tx * u, ez + oz * d + tz * u)
	var H := CHUNK / 2 + 0.5
	var sand := L.mat("#d8c79b")
	if not is_city:
		var s: Vector2 = P.call(-13, 0)
		var w := 26.0 if ox != 0 else CHUNK
		var d := CHUNK if ox != 0 else 26.0
		if rec != null:
			rec.append({"x": s.x, "z": s.y, "w": w, "d": d, "y": 0.02, "c": hex_of("#d8c79b")})
		else:
			_flat(b, s.x, 0.02, s.y, w, d, sand)
	if rec != null:
		return
	var reach := 46.0  # sand slope that dips under the water
	var a: Vector2 = P.call(0, -H)
	var bb: Vector2 = P.call(0, H)
	var cc: Vector2 = P.call(reach, H)
	var dd: Vector2 = P.call(reach, -H)
	var slope := L.own("#d8c79b")
	slope.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pos := PackedVector3Array([Vector3(a.x, -0.04, a.y), Vector3(bb.x, -0.04, bb.y), Vector3(cc.x, -3.6, cc.y), Vector3(dd.x, -3.6, dd.y)])
	var idx := PackedInt32Array([0, 1, 2, 0, 2, 3])
	if (pos[1] - pos[0]).cross(pos[2] - pos[0]).y < 0:  # always face the sky
		idx = PackedInt32Array([0, 2, 1, 0, 3, 2])
	c.node.add_child(L.node(L.tris(pos, idx), slope))
	var f: Vector2 = P.call(3.2, 0)
	_flat(b, f.x, -0.3, f.y, 3.0 if ox != 0 else CHUNK, CHUNK if ox != 0 else 3.0, foam_mat)
	if is_city:
		return
	var deck := L.mat("#8d6a46", 0, 0.9)
	var hull := L.mat("#f4f6f8", 0.1, 0.45)
	var umbrellas := ["#ff5c7a", "#ffd34d", "#43d6ff", "#7dff6a"]
	if R.kind == "beach":
		for i in 7:
			var u: Vector2 = P.call(-8 - (i % 2) * 7, -105 + i * 35 + L.seeded(cx, cz, i) * 8)
			_cbox(b, u.x, 1.35, u.y, 0.15, 2.7, 0.15, L.mat(umbrellas[0], 0, 0.8))
			b.add(L.cone(2.1, 0.9, 8), L.mat(umbrellas[i % 4], 0, 0.8), Transform3D(Basis.IDENTITY, Vector3(u.x, 2.9, u.y)))
			_cbox(b, u.x + (2.4 if oz != 0 else 0.0), 0.25, u.y + (2.4 if ox != 0 else 0.0), 1.0 if ox != 0 else 2.2, 0.4, 2.2 if ox != 0 else 1.0, hull)
		var l: Vector2 = P.call(-14, 60)
		_cbox(b, l.x, 1.6, l.y, 0.5, 3.2, 0.5, deck)
		_cbox(b, l.x, 3.6, l.y, 2.6, 2, 2.6, L.mat(umbrellas[0], 0, 0.8))
		_cbox(b, l.x, 4.9, l.y, 3.2, 0.4, 3.2, hull)
		_chunk_obs(c, {"x": l.x, "z": l.y, "w": 1.5, "d": 1.5, "top": 6.0})
	elif R.kind == "harbor":
		for i in 4:
			var u := -100.0 + i * 66
			var p: Vector2 = P.call(26, u)
			var w := 104.0 if ox != 0 else 6.0
			var d := 6.0 if ox != 0 else 104.0
			_cbox(b, p.x, 0, p.y, w, 0.16, d, deck)
			var k := {"x0": p.x - w / 2, "x1": p.x + w / 2, "z0": p.y - d / 2, "z1": p.y + d / 2}
			decks.append(k)
			c.decks.append(k)
			var q: Vector2 = P.call(48, u + (8 if i % 2 else -8))
			_add_boat(c, q.x, q.y, ox != 0, umbrellas[i].replace("#43d6ff", "#43b0ff").replace("#7dff6a", "#5fd84a"), i % 3 == 0)
			var crate: Vector2 = P.call(-4, u + 10)
			_cbox(b, crate.x, 1.1, crate.y, 2.2, 2.2, 2.2, L.mat("#b5502a", 0, 0.8))
			_chunk_obs(c, {"x": crate.x, "z": crate.y, "w": 1.1, "d": 1.1, "top": 2.4})

func _mountains(c: Dictionary, b: L.Batch, cx: int, cz: int, rec: Variant) -> void:
	var x0 := cx * CHUNK
	var z0 := cz * CHUNK
	var peaks := []
	for i in 3 + int(L.seeded(cx, cz, 91) * 3):
		var x := x0 + 75 + L.seeded(cx, cz, i * 7 + 1) * 130
		var z := z0 + 75 + L.seeded(cz, cx, i * 7 + 2) * 130
		var r := 36 + L.seeded(cx, cz, i * 7 + 3) * 24
		var h := 70 + L.seeded(cz, cx, i * 7 + 4) * 95
		peaks.append([x, z, r])
		if rec != null:
			rec.append({"x": x, "z": z, "r": r, "y": h, "round": true, "c": "#8a95a0"})
			rec.append({"x": x, "z": z, "r": r * 0.36, "y": h, "round": true, "c": "#f2f6fb"})
			continue
		var turn := Basis.from_euler(Vector3(0, L.seeded(cx, i, cz) * 3, 0))
		b.add(_cone7, L.mat("#7d8791" if i % 2 else "#5f6872", 0, 0.95), Transform3D(turn * Basis.from_scale(Vector3(r, h, r)), Vector3(x, h / 2 - 1, z)))
		b.add(_cone7, L.mat("#f2f6fb", 0, 0.85), Transform3D(turn * Basis.from_scale(Vector3(r * 0.385, h * 0.36, r * 0.385)), Vector3(x, h * 0.82 - 1, z)))
		_chunk_obs(c, {"x": x, "z": z, "w": r, "d": r, "top": h - 1, "cone": {"r": r, "h": h, "rot": L.seeded(cx, i, cz) * 3}})
	for i in 14:
		var x := x0 + 28 + L.seeded(cx, cz, i * 5 + 40) * 224
		var z := z0 + 28 + L.seeded(cz, cx, i * 5 + 41) * 224
		var k := 0.8 + L.seeded(cx, i, cz + 9) * 0.7
		if peaks.any(func(p: Array) -> bool: return Vector2(p[0] - x, p[1] - z).length() < p[2] + 8):
			continue
		if rec != null:
			rec.append({"x": x, "z": z, "r": 3.4 * k, "y": 7 * k, "round": true, "c": "#5f9b78"})
			continue
		_cbox(b, x, 1.6 * k, z, 0.5 * k, 3.2 * k, 0.5 * k, L.mat("#5a4331", 0, 0.9))
		b.add(_leaf_cone, L.mat("#2f6b4a", 0, 0.9), Transform3D(Basis.from_scale(Vector3(3.4 * k, 8 * k, 3.4 * k)), Vector3(x, 6 * k, z)))
		_chunk_obs(c, {"x": x, "z": z, "w": 0.5 * k, "d": 0.5 * k, "top": 10 * k})

func _parked(c: Dictionary, key: Vector2i, type: String, x: float, z: float, hex: String) -> void:
	if g == null or g.air == null:
		return
	var m: Node3D = g.air.make_plane(hex) if type == "plane" else g.air.make_heli(hex)
	m.position = Vector3(x, 0, z)
	m.rotation.y = PI / 2
	c.node.add_child(m)
	c.aircraft.append({"type": type, "model": m, "chunk": key})

func parked_aircraft() -> Array:
	var out := []
	for c in chunks.values():
		out.append_array(c.aircraft)
	return out

func take_aircraft(a: Dictionary) -> void:
	var c: Variant = chunks.get(a.chunk)
	if c:
		c.aircraft.erase(a)

# With rec nothing is built: the same code only lists what would be there, which is what the maps draw.
func make_district(cx: int, cz: int, rec: Variant = null) -> Dictionary:
	var c := {"node": null, "obs": [], "decks": [], "blds": [], "aircraft": [], "bob": []}
	var center_x := (cx + 0.5) * CHUNK
	var center_z := (cz + 0.5) * CHUNK
	var dry: bool = rec != null
	if not dry:
		c.node = Node3D.new()
		add_child(c.node)
	if is_water_chunk(cx, cz):  # sea chunk: just the sea bed and a few boats
		if dry:
			return c
		var floor_node := L.node(L.quad(CHUNK + 1, CHUNK + 1), L.mat("#1a5870"), Vector3(center_x, -3.7, center_z))
		floor_node.rotation.x = -PI / 2
		c.node.add_child(floor_node)
		_water_life(c, cx, cz)
		return c
	var b := L.Batch.new()
	var flat := func(w: float, d: float, color: String, material: Material, x: float, y: float, z: float) -> void:
		if dry:
			rec.append({"x": x, "z": z, "w": w, "d": d, "y": y, "c": hex_of(color)})
		else:
			_flat(b, x, y, z, w, d, material)
	var box := func(x: float, y: float, z: float, w: float, h: float, d: float, color: String, material: Material) -> void:
		if dry:
			rec.append({"x": x, "z": z, "w": w, "d": d, "y": y + h / 2, "c": hex_of(color), "edge": h > 2})
		else:
			_cbox(b, x, y, z, w, h, d, material)
	var palm := func(x: float, z: float, k: float) -> void:
		if dry:
			rec.append({"x": x, "z": z, "r": 4.5 * k, "y": 7 * k, "round": true, "c": "#92cda8"})
		else:
			_chunk_obs(c, _palm(b, x, z, k))
	flat.call(CHUNK + 1, CHUNK + 1, "#80a37a", L.mat("#80a37a"), center_x, -0.045, center_z)
	if absf(center_x) < CHUNK / 2 + 205 and absf(center_z) < CHUNK / 2 + 205:  # the starter city has its own roads, towers and trees
		if not dry:
			b.commit(c.node)
		return c
	var R := region_of_chunk(cx, cz)
	var is_city: bool = R.kind == "city"
	if not is_city:
		flat.call(18, CHUNK, "#273c54", M.road, cx * CHUNK + 0.1, 0.015, center_z)
		flat.call(CHUNK, 18, "#273c54", M.road, center_x, 0.017, cz * CHUNK + 0.1)
		if not dry:
			for k in 28:
				var at := k * 10.0 + 2.5
				_flat(b, cx * CHUNK + 0.1, 0.03, cz * CHUNK + at, 0.35, 5, M.line)
				_flat(b, cx * CHUNK + at, 0.032, cz * CHUNK + 0.1, 5, 0.35, M.line)
	match R.kind:
		"city":
			_city_chunk(c, b, cx, cz, rec, R)
		"park":
			# playgrounds with hoops, towers and platforms
			var play := L.mat("#73949d")
			var support := L.mat("#b7a981")
			for i in 4:
				var x := cx * CHUNK + 48 + i * 50.0
				var z := cz * CHUNK + 70 + (i % 2) * 65.0
				box.call(x, 7, z, 3, 14, 3, "#b7a981", support)
				box.call(x, 14, z, 17, 1, 12, "#73949d", play)
				if dry:
					rec.append({"x": x + 12, "z": z, "w": 2.0, "d": 20.0, "y": 21.0, "c": hex_of("#73949d")})
				else:
					b.add(L.torus(9, 1, 6, 16), play, Transform3D(Basis.from_euler(Vector3(0, PI / 2, 0)), Vector3(x + 12, 12, z)))
			_rainbow_slide(c, b, cx * CHUNK + 50.0, cz * CHUNK + 215.0, rec)
		"mountains":
			_mountains(c, b, cx, cz, rec)
		"airfield":
			box.call(center_x, 0.04, center_z, 180, 0.08, 34, "#606a70", L.mat("#606a70"))
			if not dry:
				var key := Vector2i(cx, cz)
				_parked(c, key, "plane", center_x + 78, center_z, ["#e63946", "#ffb703", "#3a86ff", "#2a9d8f"][int(L.seeded(cx, cz, 61) * 4)])
				_parked(c, key, "plane", center_x + 30, center_z + 44, ["#ff6a00", "#8338ec", "#06d6a0", "#ef476f"][int(L.seeded(cz, cx, 62) * 4)])
				if g != null and g.air != null:
					c.node.add_child(g.air.helipad(center_x - 70, center_z + 42))
				_parked(c, key, "heli", center_x - 70, center_z + 42, ["#d62828", "#1d8cf8", "#f9a620"][int(L.seeded(cx, cz, 63) * 3)])
			for i in 3:
				var x := cx * CHUNK + 48 + i * 70.0
				var z := cz * CHUNK + 220
				box.call(x, 12, z, 48, 24, 38, "#37485c", L.mat("#37485c", 0.15, 0.75))
				_district_building(c, cx, cz, i, x, z, 48, 38, 24, 2, dry, false, false)
		"harbor":
			for i in 5:
				box.call(cx * CHUNK + 40 + i * 45.0, 0.6, center_z, 17, 1.2, 115, "#b4b4aa", L.mat("#b4b4aa"))
			for i in 7:
				var x := cx * CHUNK + 28 + i * 33.0
				var z := cz * CHUNK + 58
				if dry:
					rec.append({"x": x, "z": z, "w": 24.0, "d": 13.0, "y": 6.0, "c": "#51688c", "edge": true})
				else:
					_facade(b, x, 3, z, 24, 6, 13, [2, 2, 2, 2])
				_district_building(c, cx, cz, i, x, z, 24, 13, 6, 3, dry, false, false)
		_:
			for i in 20:
				palm.call(cx * CHUNK + 20 + L.seeded(cx, i, cz) * 240, cz * CHUNK + 20 + L.seeded(cz, i, cx) * 240, 0.7)
			box.call(center_x, 0.2, center_z, 130, 0.4, 110, "#b4b4aa", L.mat("#b4b4aa"))
	for s in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		if is_water_chunk(cx + s[0], cz + s[1]):
			_shore_side(c, b, cx, cz, s[0], s[1], R, is_city, rec)
	for o in c.blds:
		if o.type != "home" and not o.no_lot:
			_door_lot(c, b, o, rec)
		if dry:
			rec.append({"x": o.door.x + o.nx * 0.5, "z": o.door.y + o.nz * 0.5, "w": 1.4 if o.nx != 0 else 3.1, "d": 3.1 if o.nx != 0 else 1.4, "y": o.h + 1, "c": BTYPES[o.type].plate})
	if not dry:
		b.commit(c.node)
		_door_meshes(c.blds, c.node)
	return c

# Build the 5x5 districts around (x, z), a couple per call, and drop the ones left behind.
func stream_world(x: float, z: float, all := false) -> void:
	var cx := floori(x / CHUNK)
	var cz := floori(z / CHUNK)
	var order := []
	for i in range(-2, 3):
		for j in range(-2, 3):
			order.append(Vector2i(i, j))
	order.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.length_squared() < q.length_squared())
	var wanted := {}
	var made := 0
	for o in order:
		var key: Vector2i = Vector2i(cx, cz) + o
		wanted[key] = true
		if not chunks.has(key) and (all or made < 2):
			made += 1
			chunks[key] = make_district(key.x, key.y)
	for key in chunks.keys():
		if wanted.has(key):
			continue
		var c: Dictionary = chunks[key]
		c.node.queue_free()
		for o in c.obs:
			remove_obstacle(o)
		for t in c.get("tracks", []):
			for n in range(slides.size() - 1, -1, -1):
				if is_same(slides[n], t):
					slides.remove_at(n)
			if g and not g._tube.is_empty() and is_same(g._tube.track, t):
				g._tube = {}
		for d in c.decks:
			for n in range(decks.size() - 1, -1, -1):
				if is_same(decks[n], d):
					decks.remove_at(n)
		for o in c.blds:
			for n in range(buildings.size() - 1, -1, -1):
				if is_same(buildings[n], o):
					buildings.remove_at(n)
			if g and g.interiors:
				g.interiors.forget(o)
		chunks.erase(key)

func update(time: float, center: Vector3) -> void:
	foam_mat.albedo_color.a = 0.38 + 0.2 * sin(time * 1.7)
	ocean.position.x = roundf(center.x / 100) * 100
	ocean.position.z = roundf(center.z / 100) * 100
	bed.position.x = ocean.position.x
	bed.position.z = ocean.position.z
	for c in chunks.values():
		for b in c.bob:
			b.o.position.y = b.y + sin(time * 1.3 + b.p) * 0.13
			b.o.rotation.z = sin(time * 1.1 + b.p) * 0.035
