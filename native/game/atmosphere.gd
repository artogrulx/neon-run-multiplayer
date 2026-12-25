extends Node3D
# The sky, sun, fog, day and night, street lamps and the people walking the sidewalks. Same numbers as the web game.

const L = preload("res://game/lib.gd")
const People = preload("res://game/people.gd")

var g
var tod := 9.5  # the time of day, 60 seconds = 1 hour
var night := 0.0
var walkers: Array = []  # {m, base, x, z, dx, dz, v, ph, flee, panic, ok, wait, dead, hp}
var sun: DirectionalLight3D
var env: Environment
var auto_level := ""
var _sky: ShaderMaterial
var _lamps: Array = []
var _glow_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D
var _slow := 0.0
var _frames := 0
var _frame_time := 0.0
var _applied := ""

const LEVELS := {
	"ultra": {"shadows": true, "cycle": true, "walkers": 28, "lamps": true, "ultra": true},
	"high": {"shadows": true, "cycle": true, "walkers": 18, "lamps": true, "ultra": false},
	"mid": {"shadows": false, "cycle": true, "walkers": 10, "lamps": true, "ultra": false},
	"low": {"shadows": false, "cycle": false, "walkers": 0, "lamps": false, "ultra": false},
}

const SKY := """
shader_type sky;
uniform vec3 top_c; uniform vec3 hor_c; uniform vec3 sun_c; uniform vec3 cloud_c;
uniform vec3 sun_dir; uniform float night; uniform float exposure;
uniform vec3 hemi_sky; uniform vec3 hemi_ground; uniform float hemi_power;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
// The web game shows the sky exactly; Godot tone maps it, so hand over the colour that comes out right.
vec3 untone(vec3 lin) {
	mat3 rrt = transpose(mat3(vec3(0.59719, 0.35458, 0.04823), vec3(0.07600, 0.90834, 0.01566), vec3(0.02840, 0.13383, 0.83777)));
	mat3 odt = transpose(mat3(vec3(1.60475, -0.53108, -0.07367), vec3(-0.10208, 1.10813, -0.00605), vec3(-0.00327, -0.07276, 1.07602)));
	vec3 v = clamp(inverse(odt) * lin, vec3(0.0), vec3(0.99));
	vec3 a = v * 0.983729 - 1.0, b = v * 0.432951 - 0.0245786, k = v * 0.238081 + 0.000090537;
	vec3 x = (-b - sqrt(max(vec3(0.0), b * b - 4.0 * a * k))) / (2.0 * a);
	return max(inverse(rrt) * x, vec3(0.0)) / (1.8 * exposure);
}
void sky() {
	vec3 d = EYEDIR;
	if (AT_CUBEMAP_PASS) {
		// what lights the world: the web game's hemisphere light
		COLOR = max(vec3(0.0), mix(hemi_ground, hemi_sky, 0.75 * d.y + 0.5)) * hemi_power / PI;
	} else {
		float e = max(d.y, 0.0);
		vec3 c = mix(hor_c, top_c, pow(e, 0.55));
		float sd = max(dot(d, sun_dir), 0.0), md = max(dot(d, -sun_dir), 0.0);
		c += sun_c * (pow(sd, 1200.0) * 4.0 + pow(sd, 14.0) * 0.3 + pow(sd, 3.0) * 0.16 * (1.0 - night));
		c += vec3(0.85, 0.9, 1.0) * pow(md, 2500.0) * 2.2 * night;
		if (d.y > 0.015) {
			vec2 p = d.xz / (d.y + 0.28) * 2.4 + vec2(TIME * 0.006, TIME * 0.002);
			float n = vn(p) * 0.55 + vn(p * 2.3) * 0.3 + vn(p * 5.1) * 0.15;
			float cl = smoothstep(0.5, 0.82, n) * smoothstep(0.0, 0.22, d.y);
			c = mix(c, cloud_c, cl * 0.85);
			vec2 sp = floor(d.xz / (d.y + 0.3) * 110.0);
			float st = step(0.9935, h(sp));
			c += vec3(st) * night * smoothstep(0.12, 0.45, d.y) * (1.0 - cl);
		}
		COLOR = untone(clamp(c, 0.0, 1.0));
	}
}
"""

func setup() -> void:
	_sky = ShaderMaterial.new()
	_sky.shader = Shader.new()
	_sky.shader.code = SKY
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 16.0
	env.tonemap_exposure = L.EXPOSURE
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 0.0
	env.fog_depth_curve = 1.6
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	var turquoise := OmniLight3D.new()
	turquoise.light_color = Color("#57ffe5")
	turquoise.light_energy = 20.0 / PI
	turquoise.omni_range = 55.0
	turquoise.omni_attenuation = 2.0
	turquoise.position = Vector3(0, 6, -5)
	add_child(turquoise)
	_make_lamps()
	update(0.0)

func level_name() -> String:
	var wanted: String = g.settings.get("gfx", "") if g else ""
	if LEVELS.has(wanted):
		return wanted
	return auto_level if auto_level != "" else "high"

func level() -> Dictionary:
	return LEVELS[level_name()]

func _apply_level() -> void:
	var name := level_name()
	if name == _applied:
		return
	_applied = name
	var lv: Dictionary = LEVELS[name]
	sun.shadow_enabled = lv.shadows
	RenderingServer.directional_shadow_atlas_set_size(4096 if lv.ultra else 2048, true)
	if is_inside_tree():
		get_viewport().msaa_3d = Viewport.MSAA_4X if lv.ultra else (Viewport.MSAA_2X if name == "high" else Viewport.MSAA_DISABLED)

static func _sstep(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)

func update(dt: float) -> void:
	var lv := level()
	var live: bool = g != null and g.started and not g.paused
	if live and lv.cycle:
		tod = fmod(tod + dt / 60.0, 24.0)
	elif not lv.cycle:
		tod = 11.0
	if live:  # slow machines step the graphics down by themselves
		_frame_time += dt
		_frames += 1
		if _frames >= 90:
			if g.settings.get("gfx", "") == "" and _frame_time / _frames > 0.042:
				auto_level = "mid" if level_name() == "high" else "low"
				if auto_level != "low":
					g.toast("Graphics lowered to keep the game smooth (Controller panel → Graphics)")
			_frames = 0
			_frame_time = 0.0
	_apply_level()
	var indoors: bool = g != null and g.indoors()
	var ang := (tod - 6.0) / 12.0 * PI
	var sd := Vector3(cos(ang) * 0.75, sin(ang), -0.4).normalized()
	var e := sd.y
	var t1 := _sstep(-0.25, 0.02, e)
	var t2 := _sstep(0.0, 0.35, e)
	var k := 1.0 if indoors else _sstep(-0.12, 0.28, e)
	night = 1.0 - k
	var lin := func(c: String) -> Color: return Color(c).srgb_to_linear()
	var top: Color = lin.call("#040816").lerp(lin.call("#2b3a78"), t1).lerp(lin.call("#4d8fd0"), t2)
	var hor: Color = lin.call("#0b1226").lerp(lin.call("#ff8a5a"), t1).lerp(lin.call("#a4c8d7"), t2)
	var exposure := (1.22 + 0.23 * k) * 0.926
	var vec := func(c: Color) -> Vector3: return Vector3(c.r, c.g, c.b)
	_sky.set_shader_parameter("top_c", vec.call(top))
	_sky.set_shader_parameter("hor_c", vec.call(hor))
	_sky.set_shader_parameter("sun_c", vec.call(lin.call("#ff9a5c").lerp(lin.call("#fff0d7"), t2)))
	_sky.set_shader_parameter("cloud_c", vec.call(hor.lerp(Color.WHITE, t2 * 0.9)))
	_sky.set_shader_parameter("sun_dir", sd)
	_sky.set_shader_parameter("night", 1.0 - _sstep(-0.12, 0.28, e))
	_sky.set_shader_parameter("exposure", exposure)
	_sky.set_shader_parameter("hemi_sky", vec.call(lin.call("#33478f").lerp(lin.call("#e1f8ff"), k)))
	_sky.set_shader_parameter("hemi_ground", vec.call(lin.call("#111b30").lerp(lin.call("#43677d"), k)))
	_sky.set_shader_parameter("hemi_power", 0.95 + 1.1 * k)
	env.tonemap_exposure = exposure
	env.fog_light_color = L.untone(hor.linear_to_srgb(), exposure)
	var density := (0.00105 + 0.0007 * night) * (0.55 if lv.ultra else 1.0)
	env.fog_depth_end = 1.365 / density
	var day := e > 0 or indoors
	var sun_colour: Color = lin.call("#ff9a5c").lerp(lin.call("#fff0d7"), t2) if day else lin.call("#a8bfff")
	sun.light_color = sun_colour.linear_to_srgb()
	var strength := 2.1 if indoors else (2.1 * _sstep(0.0, 0.3, e) if day else 0.6 * _sstep(0.0, 0.25, -e))
	sun.light_energy = strength / PI
	var dir := sd if day else -sd
	if dir.y < 0.22:
		dir.y = 0.22
		dir = dir.normalized()
	sun.basis = Basis.looking_at(-dir, Vector3.FORWARD if absf(dir.y) > 0.98 else Vector3.UP)
	RenderingServer.global_shader_parameter_set("night", night)
	_slow -= dt
	if _slow <= 0 and g != null:
		_slow = 0.45
		_place_lamps(g.player_pos())
		if g.hud:
			g.hud.set_clock("%02d:%02d" % [int(tod), int(fmod(tod, 1.0) * 60)])
	_glow_mat.albedo_color.a = minf(1.0, night * 1.4)
	var head := Color("#ffe9b0").srgb_to_linear() * (0.6 + 0.4 * night)
	head.a = 1
	_head_mat.albedo_color = head.linear_to_srgb()

# ---------------------------------------------------------------- street lamps: a small pool that follows you
func _make_lamps() -> void:
	var post := L.mat("#2b3442", 0.5, 0.55)
	_head_mat = L.basic("#ffe9b0").duplicate()
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	gradient.colors = PackedColorArray([Color(1, 0.925, 0.706, 1), Color(1, 0.839, 0.549, 0.45), Color(1, 0.784, 0.471, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_glow_mat = L.basic("#ffd89a", 1.0, true, true, false, false).duplicate()
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.albedo_texture = tex
	_glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	for i in 25:
		var lamp := Node3D.new()
		lamp.add_child(L.box(0.35, 9, 0.35, post, 0, 4.5, 0))
		lamp.add_child(L.box(2.4, 0.25, 0.3, post, -1, 9, 0))
		lamp.add_child(L.box(0.9, 0.3, 0.7, _head_mat, -2, 8.85, 0))
		var glow := L.node(L.quad(11, 11), _glow_mat, Vector3(-2, 8.6, 0))
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(glow)
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)

func _place_lamps(p: Vector3) -> void:
	var gx := roundi(p.x / 40)
	var gz := roundi(p.z / 40)
	var n := 0
	if level().lamps and not g.indoors():
		for i in range(-2, 3):
			for j in range(-2, 3):
				var x := (gx + i) * 40 + 10.5
				var z := (gz + j) * 40 + 10.5
				var kind: String = g.world.city_at(x, z).kind
				if (kind == "city" or kind == "central") and not g.world.hit_obstacle(x, z, 1.3):
					_lamps[n].position = Vector3(x, 0, z)
					_lamps[n].visible = true
					n += 1
	while n < _lamps.size():
		_lamps[n].visible = false
		n += 1

# ---------------------------------------------------------------- pedestrians
func _place_walker(w: Dictionary, p: Vector3, far: bool) -> void:
	for t in 10:
		var side := -1.0 if randf() < 0.5 else 1.0
		var dir := -1.0 if randf() < 0.5 else 1.0
		var along_z := randf() < 0.5
		var road := roundf(((p.x if along_z else p.z) + randf_range(-100, 100)) / 40) * 40
		var off := randf_range(-125, 125)
		var x := road + side * 10.5 if along_z else p.x + off
		var z := p.z + off if along_z else road + side * 10.5
		var kind: String = g.world.city_at(x, z).kind
		if kind != "city" and kind != "central":
			continue
		if far and Vector2(x - p.x, z - p.z).length() < 35:
			continue
		if g.world.hit_obstacle(x, z, 1.1):
			continue
		w.merge({"x": x, "z": z, "dx": 0.0 if along_z else dir, "dz": dir if along_z else 0.0, "v": randf_range(2.6, 4.4), "ph": randf() * 6, "flee": false, "dead": null, "hp": 40.0, "panic": 0.0, "ok": true}, true)
		w.m.rotation = Vector3.ZERO
		w.m.scale = w.base
		w.m.visible = true
		return
	w.ok = false
	w.m.visible = false

func update_walkers(dt: float) -> void:
	var want: int = roundi(level().walkers * (1.4 if g.violence_on() else 1.0)) if g.started and not g.indoors() else 0
	var p: Vector3 = g.player_pos()
	while walkers.size() < want:
		var m := People.build_folk({"shirt": People.SHIRTS.pick_random(), "pants": ["#27324d", "#3a3f4a", "#5a4a3a", "#2d4a5e"].pick_random(), "hair": People.HAIRS.pick_random(), "skin": People.SKINS.pick_random()})
		var hs := 0.89 + randf() * 0.1
		var ws := 0.94 + randf() * 0.14
		var w := {"m": m, "base": Vector3(hs * ws, hs, hs * ws), "x": 0.0, "z": 0.0, "dx": 0.0, "dz": 1.0, "v": 3.0, "ph": 0.0, "flee": false, "ok": false, "wait": 0.0, "dead": null, "hp": 40.0, "panic": 0.0}
		add_child(m)
		walkers.append(w)
		_place_walker(w, p, false)
	while walkers.size() > want:
		walkers.pop_back().m.queue_free()
	var car_fast: bool = not g.on_foot() and absf(g.speed) > 6
	for w in walkers:
		if w.dead != null:
			continue
		if not w.ok:
			w.wait -= dt
			if w.wait <= 0:
				w.wait = 1.5
				_place_walker(w, p, true)
			continue
		if Vector2(w.x - p.x, w.z - p.z).length() > 150:
			_place_walker(w, p, true)
			continue
		var vx: float = w.dx * w.v
		var vz: float = w.dz * w.v
		var run := false
		var cx: float = w.x - g.car_pos.x
		var cz: float = w.z - g.car_pos.z
		var cd := Vector2(cx, cz).length()
		if car_fast and cd < (4 if g.violence_on() else 10):
			var l := cd if cd > 0 else 1.0
			vx = cx / l * 7.5
			vz = cz / l * 7.5
			run = true
			w.flee = true
		elif w.panic > 0:
			w.panic -= dt
			var qx: float = w.x - p.x
			var qz: float = w.z - p.z
			var l := Vector2(qx, qz).length()
			if l == 0:
				l = 1
			vx = qx / l * 8.5
			vz = qz / l * 8.5
			run = true
		var nx: float = w.x + vx * dt
		var nz: float = w.z + vz * dt
		if not g.world.hit_obstacle(nx, nz, 1.1) and not g.world.water_at(nx, nz):
			w.x = nx
			w.z = nz
		else:
			w.dx = -w.dx
			w.dz = -w.dz
		w.ph += dt * (12.0 if run else w.v * 2.4)
		People.swing(w.m, w.ph, 0.95 if run else 0.55)
		w.m.position = Vector3(w.x, 0, w.z)
		if vx != 0 or vz != 0:
			w.m.rotation.y = atan2(-vx, -vz)
