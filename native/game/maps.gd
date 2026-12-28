extends RefCounted
# Both maps are painted from the same shapes the world is built from, like the web game.

const World = preload("res://game/world.gd")

var g
var _layouts := {}  # Vector2i -> shapes of one district
var _city: Array = []

func _init(game) -> void:
	g = game

func _hex(c: String) -> Color:
	return Color(World.hex_of(c))

func _district(i: int, j: int) -> Array:
	var key := Vector2i(i, j)
	if not _layouts.has(key):
		var list := []
		g.world.make_district(i, j, list)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y < b.y)
		_layouts[key] = list
		if _layouts.size() > 900:
			_layouts.erase(_layouts.keys()[0])
	return _layouts[key]

func _city_list() -> Array:
	if _city.is_empty():
		_city = g.world.city_shapes.duplicate()
		for b in g.world.buildings:
			if not b.chunk:
				_city.append({"x": b.door.x + b.nx * 0.5, "z": b.door.y + b.nz * 0.5, "w": 1.4 if b.nx != 0 else 3.1, "d": 3.1 if b.nx != 0 else 1.4, "y": b.h + 1, "c": World.BTYPES[b.type].plate})
		_city.append({"x": -228.0, "z": -228.0, "w": 9.0, "d": 9.0, "y": 69.0, "c": "#677a90"})
		_city.append({"x": -228.0, "z": -228.0, "r": 5.0, "round": true, "y": 70.0, "c": "#e6f9f6"})
		_city.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.y < b.y)
	return _city

func _shapes(c: CanvasItem, list: Array, mid: Vector2, half: Vector2, scale: float, view: Rect2) -> void:
	for q in list:
		var hw: float = q.r if q.get("round", false) else q.w / 2.0
		var hd: float = q.r if q.get("round", false) else q.d / 2.0
		if q.x + hw < view.position.x or q.x - hw > view.end.x or q.z + hd < view.position.y or q.z - hd > view.end.y:
			continue
		var p := half + (Vector2(q.x, q.z) - mid) * scale
		var col := Color(str(q.c))
		if q.get("round", false):
			c.draw_circle(p, maxf(0.5, q.r * scale), col)
			continue
		var size := Vector2(maxf(0.6, q.w * scale), maxf(0.6, q.d * scale))
		c.draw_rect(Rect2(p - size / 2, size), col)
		if q.get("edge", false) and scale > 1:
			c.draw_rect(Rect2(p - size / 2, size), Color("#16243c"), false, 1.0)

# size: the canvas, mid: the world point in its middle, scale: canvas units per metre.
func paint_world(c: CanvasItem, size: Vector2, mid: Vector2, scale: float) -> void:
	var half := size / 2
	var view := Rect2(mid - half / scale, size / scale)
	var chunk: float = World.CHUNK
	c.draw_rect(Rect2(Vector2.ZERO, size), _hex("#468da7"))  # the sea
	var detail := scale * chunk > 90
	var road := _hex("#273c54")
	var grass := _hex("#80a37a")
	var X := func(x: float) -> float: return half.x + (x - mid.x) * scale
	var Z := func(z: float) -> float: return half.y + (z - mid.y) * scale
	for i in range(floori(view.position.x / chunk), floori(view.end.x / chunk) + 1):
		for j in range(floori(view.position.y / chunk), floori(view.end.y / chunk) + 1):
			if g.world.is_water_chunk(i, j):
				continue
			if detail:
				_shapes(c, _district(i, j), mid, half, scale, view)
				continue
			var place = null if g.world.in_starter(i, j) else g.world.region_of_chunk(i, j)
			var city: bool = place != null and place.kind == "city"
			var fill := grass
			if city:
				fill = Color("#6c8190")
			elif place != null:
				fill = Color({"airfield": "#9aa4a8", "harbor": "#7fa9b6", "park": "#93b88a", "mountains": "#8d9a86", "beach": "#e1d6a9"}.get(place.kind, grass.to_html()))
			c.draw_rect(Rect2(X.call(i * chunk), Z.call(j * chunk), chunk * scale + 1, chunk * scale + 1), fill)
			if city and scale * 40 > 7:
				var rw := maxf(1, 18 * scale)
				for k in 7:
					c.draw_rect(Rect2(X.call(i * chunk + k * 40) - rw / 2, Z.call(j * chunk), rw, chunk * scale), road)
					c.draw_rect(Rect2(X.call(i * chunk), Z.call(j * chunk + k * 40) - rw / 2, chunk * scale, rw), road)
			elif not city and scale * chunk > 9:
				var rw := maxf(1.4, 18 * scale)
				c.draw_rect(Rect2(X.call(i * chunk) - rw / 2, Z.call(j * chunk), rw, chunk * scale), road)
				c.draw_rect(Rect2(X.call(i * chunk), Z.call(j * chunk) - rw / 2, chunk * scale, rw), road)
	if scale * 400 > 6:
		_shapes(c, _city_list(), mid, half, scale, view)
	if scale <= 0.05:
		return
	# landmarks: the spiral, the palm circle and the sky tube tracks
	var to := func(x: float, z: float) -> Vector2: return half + (Vector2(x, z) - mid) * scale
	for line in g.world.spiral_lines:
		c.draw_line(to.call(line[0].x, line[0].z), to.call(line[1].x, line[1].z), Color("#7fb0bd"), maxf(1, 1.5 * scale))
	for p in g.world.ring_palms:
		c.draw_circle(to.call(p.x, p.y), maxf(1, 4 * scale), Color("#92cda8"))
	for f in g.fun.finales:
		for ring in [[15, "#e5484d"], [10, "#f4f6fb"], [5, "#e5484d"]]:
			c.draw_circle(to.call(f.x, f.z), maxf(1, ring[0] * scale), Color(ring[1]))
	for t in g.world.slides:
		var path := PackedVector2Array()
		for q in t.points:
			path.append(to.call(q.x, q.z))
		c.draw_polyline(path, Color("#ff70b2"), maxf(1, t.width * 2 * scale))
	for t in g.world.sky_tracks:
		var e: Dictionary = t.entrance
		c.draw_rect(Rect2(to.call(e.x - t.width, minf(e.z0, e.z1)), Vector2(t.width * 2, absf(e.z1 - e.z0)) * scale), Color(0.43, 0.59, 0.65, 0.9))
		var line := PackedVector2Array()
		for q in t.points:
			line.append(to.call(q.x, q.z))
		c.draw_polyline(line, Color(0.37, 0.53, 0.59, 0.55), maxf(1, t.width * 2 * scale))

# The things that move or can change, drawn at their real size and angle. k: size of the markers.
func paint_things(c: CanvasItem, size: Vector2, mid: Vector2, scale: float, base := Transform2D.IDENTITY) -> void:
	var half := size / 2
	var to := func(x: float, z: float) -> Vector2: return half + (Vector2(x, z) - mid) * scale
	var seen := func(p: Vector2) -> bool: return p.x > -40 and p.y > -40 and p.x < size.x + 40 and p.y < size.y + 40
	var block := func(x: float, z: float, yaw: float, w: float, d: float, col: Color) -> void:
		var p: Vector2 = to.call(x, z)
		if not seen.call(p):
			return
		c.draw_set_transform_matrix(base * Transform2D(-yaw, p))
		c.draw_rect(Rect2(-w * scale / 2, -d * scale / 2, maxf(1.5, w * scale), maxf(1.5, d * scale)), col)
		c.draw_set_transform_matrix(base)
	for r in g.fun.ramps:
		block.call(r.x, r.z, r.yaw, r.hw * 2, r.hl * 2, Color("#4fb8c9") if r.temporary else Color("#e99c5a"))
		var p: Vector2 = to.call(r.x, r.z)
		if seen.call(p):
			c.draw_set_transform_matrix(base * Transform2D(-r.yaw, p))
			c.draw_rect(Rect2(-r.hw * scale, -r.hl * scale, r.hw * 2 * scale, maxf(0.6, 1.2 * scale)), Color("#f2f2f2"))
			c.draw_set_transform_matrix(base)
	for q in g.fun.pads:
		block.call(q.x, q.z, q.yaw, 8, 12, Color("#43ffe6"))
	for b in g.fun.bouncers:
		var p: Vector2 = to.call(b.x, b.z)
		if seen.call(p):
			c.draw_circle(p, maxf(1.5, 5.5 * scale), Color("#ff64aa"))
	if scale > 0.35:
		for q in g.fun.props:
			var p: Vector2 = to.call(q.x, q.z)
			if seen.call(p):
				c.draw_circle(p, maxf(0.6, q.r * scale * 0.7), Color(q.color))
	for n in g.fun.npcs:
		block.call(n.node.position.x, n.node.position.z, n.node.rotation.y, 3, 5.8, Color(n.color))
	if g.car.visible:
		block.call(g.car_pos.x, g.car_pos.z, g.heading, 3.7, 7.1, g.car.get_meta("paint").albedo_color)
	for r in g.fun.rings:
		var p: Vector2 = to.call(r.x, r.z)
		if r.cool > 0 or not seen.call(p):
			continue
		var w := maxf(1.5, r.r * scale)
		var dir := Vector2.from_angle(-r.node.rotation.y)
		c.draw_line(p - dir * w, p + dir * w, Color("#ffd34d"), 1.5)
	for q in g.fun.pickups:
		var p: Vector2 = to.call(q.x, q.z)
		if not q.collected and seen.call(p):
			c.draw_circle(p, maxf(1.5, 1.4 * scale), Color("#43ffe6"))
			c.draw_circle(p, maxf(1.5, 1.4 * scale), Color("#ffb35a"), false, 0.6)
