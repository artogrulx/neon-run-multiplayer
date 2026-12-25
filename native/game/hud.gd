extends CanvasLayer
# The screen on top of the game: the same boxes, colours and places as the web game's HUD.

const Maps = preload("res://game/maps.gd")
const Logo = preload("res://game/logo.gd")
const MusicBar = preload("res://game/music_bar.gd")

const INK := Color("#eaf7ff")
const MUTED := Color("#8facbd")
const AQUA := Color("#57f3e1")
const PINK := Color("#ff70b2")
const GLASS := Color(0.039, 0.075, 0.216, 0.74)
const EDGE := Color(0.627, 0.925, 1.0, 0.19)

var g
var maps: Maps
var map_open := false
var map_zoom := 32.0
var map_mid := Vector2.ZERO
var root: Control
var _game: Control
var _loading: Control
var _orbs: Label
var _points: Label
var _clock: Label
var _online: PanelContainer
var _online_count: Label
var _friends: PanelContainer
var _friend_rows: VBoxContainer
var _story: PanelContainer
var _story_label: Label
var _wanted: PanelContainer
var _wanted_label: Label
var _money: Label
var _mission: PanelContainer
var _mission_label: Label
var _pad_status: Label
var _speed: Label
var _unit: Label
var _boost: ProgressBar
var _boost_num: Label
var _rocket_num: Label
var _toast: PanelContainer
var _toast_label: Label
var _toast_time := 0.0
var _stunt: VBoxContainer
var _stunt_big: Label
var _stunt_small: Label
var _stunt_time := 0.0
var _banner: VBoxContainer
var _banner_name: Label
var _banner_tag: Label
var _banner_time := 0.0
var _banner_at := -99999
var _on_foot: PanelContainer
var _on_foot_label: Label
var _pin: PanelContainer
var _pin_label: Label
var _mini: Control
var _map_label: Label
var _mini_t := 0.0
var _signal_buttons: Array[Button] = []
var _map_overlay: Control
var _big: Control
var _drag := {}
var _map_font: SystemFont  # kept: a font freed after drawing leaves solid blocks

static func font(weight := 700, italic := false) -> SystemFont:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Inter", "Segoe UI", "Ubuntu", "sans-serif"])
	f.font_weight = weight
	f.font_italic = italic
	return f

static func box(bg: Color, radius: int, border := Color.TRANSPARENT, pad_x := 11.0, pad_y := 7.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(1)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.anti_aliasing = true
	return s

static func label(text: String, size: int, color := INK, weight := 700, shadow := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
		l.add_theme_constant_override("shadow_offset_y", 2)
		l.add_theme_constant_override("shadow_outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

# Letters coloured pink → gold → aqua across the line, like the web game's titles.
static func rainbow(l: Label) -> void:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float width = 300.0;
varying float px;
void vertex() { px = VERTEX.x; }
void fragment() {
	float t = clamp(px / width, 0.0, 1.0);
	vec3 pink = vec3(1.0, 0.44, 0.70), gold = vec3(1.0, 0.82, 0.43), aqua = vec3(0.34, 0.95, 0.88);
	COLOR.rgb = t < 0.5 ? mix(pink, gold, t * 2.0) : mix(gold, aqua, t * 2.0 - 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = shader
	l.material = m
	l.resized.connect(func() -> void: m.set_shader_parameter("width", maxf(1.0, l.size.x)))

static func panel(style: StyleBox, child: Control = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if child:
		p.add_child(child)
	return p

static func row(parts: Array, gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p in parts:
		h.add_child(p)
	return h

static func column(parts: Array, gap := 0) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p in parts:
		v.add_child(p)
	return v

# Pins a control to a corner or edge of the screen. (ax, ay): 0 left/top, 0.5 middle, 1 right/bottom.
static func place(c: Control, ax: float, ay: float, x: float, y: float) -> Control:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH if ax == 0.5 else (Control.GROW_DIRECTION_BEGIN if ax == 1.0 else Control.GROW_DIRECTION_END)
	c.grow_vertical = Control.GROW_DIRECTION_BOTH if ay == 0.5 else (Control.GROW_DIRECTION_BEGIN if ay == 1.0 else Control.GROW_DIRECTION_END)
	c.offset_left = x
	c.offset_right = x
	c.offset_top = y
	c.offset_bottom = y
	return c

func _ready() -> void:
	layer = 2
	var window := get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size_changed.connect(_fit)
	_fit()
	maps = Maps.new(g)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_game = Control.new()
	_game.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_game.visible = false
	root.add_child(_game)
	_make_top()
	_make_middle()
	_make_bottom()
	_make_map()

# Sizes are the web game's CSS pixels, scaled like a browser does on sharp screens.
func _fit() -> void:
	var window := get_window()
	var dpi := DisplayServer.screen_get_dpi(window.current_screen) / 96.0
	window.content_scale_factor = clampf(minf(maxf(dpi, 1.0), window.size.y / 720.0), 0.75, 3.0)

func _make_top() -> void:
	var logo: Control = Logo.make(150)
	var music: PanelContainer = MusicBar.make(g, false)
	var badge := panel(box(Color(0.07, 0.17, 0.235, 0.91), 9, Color(0.55, 0.65, 0.71, 0.4), 9, 5), label("v" + g.GAME_VERSION, 12, Color("#dcecf2"), 800))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_game.add_child(place(row([logo, music, badge], 9), 0, 0, 20, 18))

	_orbs = label("0 / 30", 11, AQUA, 800)
	_points = label("0", 11, AQUA, 800)
	_clock = label("09:30", 11, AQUA, 800)
	var pills := []
	for part in [["✦ ORBS", _orbs], ["★ POINTS", _points], ["🕘", _clock]]:
		var name := label(part[0], 11, INK, 800)
		if part[1] == _points:
			_money = name
		pills.append(panel(box(GLASS, 16, EDGE), row([name, part[1]], 5)))
	_online_count = label("", 11, AQUA, 800)
	_online = panel(box(GLASS, 16, EDGE), row([label("🌐 ONLINE", 11, INK, 800), _online_count], 5))
	_online.mouse_filter = Control.MOUSE_FILTER_STOP
	_online.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_online.tooltip_text = "Online play. Click for settings."
	_online.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			g.open_online())
	_online.visible = false
	pills.append(_online)
	_friend_rows = column([], 1)
	_friends = panel(box(GLASS, 12, EDGE, 10, 6), _friend_rows)
	_friends.visible = false
	_game.add_child(place(_friends, 0, 0, 20, 112))
	_mission_label = label("", 11, INK, 800)
	_mission = panel(box(GLASS, 16, Color("#ffd16d66")), _mission_label)
	_mission.visible = false
	pills.append(_mission)
	_game.add_child(place(row(pills, 8), 1, 0, -20, 18))
	# what the story wants and how badly the police want you, under the other pills
	_story_label = label("", 11, INK, 800)
	_story = panel(box(GLASS, 16, Color("#5dff9a88")), _story_label)
	_story.visible = false
	_wanted_label = label("", 11, Color("#ffb4bb"), 800)
	_wanted = panel(box(GLASS, 16, Color("#ff5d6a")), _wanted_label)
	_wanted.visible = false
	_game.add_child(place(row([_wanted, _story], 8), 1, 0, -20, 232))
	_pad_status = label("⌨ KEYBOARD READY", 10, Color("#9cb8c9"), 800, true)
	_game.add_child(place(_pad_status, 1, 0, -20, 51))

	_mini = Control.new()
	_mini.custom_minimum_size = Vector2(144, 144)
	_mini.draw.connect(_draw_minimap)
	var clip := Panel.new()
	clip.add_theme_stylebox_override("panel", box(Color("#0e2636"), 15))
	clip.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	clip.custom_minimum_size = Vector2(144, 144)
	clip.mouse_filter = Control.MOUSE_FILTER_STOP
	clip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and g.started and not g.paused:
			toggle_map(true))
	_mini.size = Vector2(144, 144)
	_mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(_mini)
	_map_label = label("CITY MAP", 10, INK, 900, true)
	_map_label.position = Vector2(10, 6)
	_map_label.size = Vector2(126, 14)
	_map_label.clip_text = true
	clip.add_child(_map_label)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", box(Color.TRANSPARENT, 15, Color(0.776, 0.925, 1.0, 0.23)))
	frame.size = Vector2(144, 144)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(frame)
	clip.size = Vector2(144, 144)
	_game.add_child(place(clip, 1, 0, -164, 80))
	clip.offset_right = -20
	clip.offset_bottom = 224

	var signal_row := row([], 8)
	for part in [["◀", func() -> void: g.toggle_signal(-1)], ["▲", func() -> void: g.set_signal(0 if g.signal_side == 2 else 2)], ["▶", func() -> void: g.toggle_signal(1)], ["💡", func() -> void: g.toggle_headlights()]]:
		var b := Button.new()
		b.text = part[0]
		b.custom_minimum_size = Vector2(38, 32)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(part[1])
		_signal_buttons.append(b)
		signal_row.add_child(b)
	_game.add_child(place(signal_row, 0.5, 0, 0, 44))
	signals(false, false, false, true)

func _make_middle() -> void:
	_toast_label = label("", 13, INK, 800)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.custom_minimum_size.x = 184
	_toast = panel(box(Color(0.039, 0.082, 0.149, 0.85), 12, Color(0.34, 0.95, 0.88, 0.47), 18, 12), _toast_label)
	_toast.modulate.a = 0
	_game.add_child(place(_toast, 0.5, 0, 0, 90))

	_pin_label = label("", 14, Color("#bfe3ff"), 700)
	_pin = panel(box(Color(0.043, 0.165, 0.29, 0.8), 16, Color("#3da2ff"), 14, 5), _pin_label)
	_pin.visible = false
	_game.add_child(place(_pin, 0.5, 0, 0, 132))

	_stunt_big = label("", 46, Color.WHITE, 900, true)
	_stunt_small = label("", 20, Color("#ffd16d"), 900, true)
	for l in [_stunt_big, _stunt_small]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stunt = column([_stunt_big, _stunt_small], 4)
	_stunt.modulate.a = 0
	_game.add_child(place(_stunt, 0.5, 0.3, 0, 0))

	var small := label("NOW ENTERING", 12, Color("#9fe9ff"), 900, true)
	_banner_name = label("", 50, Color.WHITE, 900)
	_banner_name.add_theme_font_override("font", font(900, true))
	rainbow(_banner_name)
	_banner_tag = label("", 11, Color("#d3e6f0"), 800, true)
	for l in [small, _banner_name, _banner_tag]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner = column([small, _banner_name, _banner_tag], 4)
	_banner.modulate.a = 0
	_game.add_child(place(_banner, 0.5, 0.22, 0, 40))

func _make_bottom() -> void:
	_speed = label("0", 53, INK, 900)
	_unit = label("MPH", 11, MUTED, 900)
	_unit.size_flags_vertical = Control.SIZE_SHRINK_END
	_boost_num = label("100%", 10, Color("#c9e3ef"), 900)
	_boost_num.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_boost = ProgressBar.new()
	_boost.show_percentage = false
	_boost.custom_minimum_size = Vector2(186, 7)
	_boost.add_theme_stylebox_override("background", box(Color("#304458"), 4, Color.TRANSPARENT, 0, 0))
	_boost.add_theme_stylebox_override("fill", box(Color("#52dfe2"), 4, Color.TRANSPARENT, 0, 0))
	var bar_label := row([label("⚡ BOOST", 10, Color("#c9e3ef"), 900), _boost_num])
	_rocket_num = label("READY · V", 10, Color("#c9e3ef"), 900)
	_rocket_num.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	var rocket_label := row([label("🚀 ROCKETS", 10, Color("#c9e3ef"), 900), _rocket_num])
	var speed_box := panel(box(GLASS, 18, Color(0.776, 0.925, 1.0, 0.14), 18, 15), column([row([_speed, _unit], 7), bar_label, _boost, rocket_label], 5))
	speed_box.custom_minimum_size.x = 220
	_game.add_child(place(speed_box, 0, 1, 20, -18))

	var help := RichTextLabel.new()
	help.bbcode_enabled = true
	help.fit_content = true
	help.autowrap_mode = TextServer.AUTOWRAP_OFF
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.add_theme_font_override("normal_font", font(500))
	help.add_theme_font_override("bold_font", font(900))
	help.add_theme_font_size_override("normal_font_size", 11)
	help.add_theme_font_size_override("bold_font_size", 11)
	help.add_theme_color_override("default_color", Color("#bdd3e2"))
	help.add_theme_constant_override("line_separation", 5)
	var w := "[color=white][b]%s[/b][/color]"
	help.text = "[right]%s WASD / left stick + R2 / L2\n%s Shift / ○ · %s V / tap ○ twice · %s Space / ✕\n%s Q / Create · %s R / □ · %s E / △\n%s Z X H / L1 R1 · %s L / L3 · %s Mouse drag + wheel, right stick, C / R3 · %s P / Options[/right]" % [
		w % "DRIVE", w % "BOOST", w % "ROCKETS", w % "JUMP", w % "MAP", w % "BUILD RAMP", w % "EXIT CAR", w % "SIGNALS", w % "LIGHTS", w % "CAMERA", w % "PAUSE"]
	var help_box := panel(box(GLASS, 14, Color(0.776, 0.925, 1.0, 0.12), 14, 12), help)
	_game.add_child(place(help_box, 1, 1, -20, -20))

	_on_foot_label = label("ON FOOT · Press E / △ to enter the car", 12, INK, 700)
	_on_foot = panel(box(GLASS, 16, Color.TRANSPARENT, 14, 8), _on_foot_label)
	_on_foot.visible = false
	_game.add_child(place(_on_foot, 0.5, 1, 0, -30))

# ---------------------------------------------------------------- what the game calls
func show_loading(text: String) -> void:
	_loading = ColorRect.new()
	_loading.color = Color("#070d1c")
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	var title := label("CITY RUN 3D", 54, Color.WHITE, 900)
	title.add_theme_font_override("font", font(900, true))
	rainbow(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info := label("Building the city…\n\n" + text, 13, MUTED, 600)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.add_child(place(column([title, info], 14), 0.5, 0.5, 0, 0))
	root.add_child(_loading)

func hide_loading() -> void:
	if _loading:
		_loading.queue_free()
		_loading = null

func show_game(v: bool) -> void:
	_game.visible = v

func toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_time = 3.2
	_toast.reset_size()

func stunt(big: String, small := "", secs := 1.6) -> void:
	_stunt_big.text = big
	_stunt_small.text = small
	_stunt_small.visible = small != ""
	_stunt_time = secs
	_stunt.reset_size()

# The pill at the top and the list of players in your room.
func online(pill: String, room_name: String, count: int, rows: Array) -> void:
	_online.visible = pill != ""
	_online_count.text = pill
	_friends.visible = not rows.is_empty()
	for child in _friend_rows.get_children():
		_friend_rows.remove_child(child)
		child.queue_free()
	if rows.is_empty():
		return
	_friend_rows.add_child(label("Room %s · %d online" % [room_name, count], 10, Color("#9fb8c6"), 700))
	for r in rows:
		var text := "● %s %s%s" % [str(r.name).left(14), g.commas(int(r.points)), " · " + r.what if r.has("what") else ""]
		var line := label(text, 11, Color("#ffd16d") if r.get("me", false) else INK, 700)
		line.custom_minimum_size.x = 120
		_friend_rows.add_child(line)
	_friends.reset_size()

func mission(text: String) -> void:
	_mission.visible = text != ""
	if _mission_label.text != text:
		_mission_label.text = text

func story(text: String) -> void:
	_story.visible = text != ""
	if _story_label.text != text:
		_story_label.text = text

func wanted(text: String) -> void:
	_wanted.visible = text != ""
	if _wanted_label.text != text:
		_wanted_label.text = text

func set_clock(text: String) -> void:
	_clock.text = text

func signals(left: bool, right: bool, hazard: bool, lights: bool) -> void:
	var lit := [left, hazard, right, lights]
	for i in _signal_buttons.size():
		var b := _signal_buttons[i]
		if b.has_meta("lit") and b.get_meta("lit") == lit[i]:
			continue
		b.set_meta("lit", lit[i])
		var style := box(Color("#ffa200") if lit[i] else Color(0.031, 0.153, 0.239, 0.66), 9, Color("#ffd37a") if lit[i] else Color(0.71, 0.94, 1.0, 0.33), 0, 0)
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, style)
		for s in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(s, Color("#231300") if lit[i] else Color("#6d8797"))

func pin(text: String) -> void:
	_pin.visible = text != ""
	_pin_label.text = text
	_pin.reset_size()

func _show_banner(spot: Dictionary) -> void:
	var now := Time.get_ticks_msec()
	if not g.started or now - _banner_at < 5000:
		return
	_banner_at = now
	_banner_name.text = spot.name
	_banner_tag.text = spot.tag
	_banner_time = 3.8
	_banner.reset_size()

func update(dt: float) -> void:
	_speed.text = "WALK" if g.on_foot() else str(roundi(absf(g.speed) * 2.23694))
	_boost.value = g.boost_energy
	_boost_num.text = "%d%%" % roundi(g.boost_energy)
	_rocket_num.text = g.rockets.gauge()
	_orbs.text = "%d / %d" % [g.orbs_got, g.fun.pickups.size()]
	_points.text = g.commas(g.points)
	_money.text = "💵 CASH" if g.story.in_story() else "★ POINTS"
	_on_foot.visible = g.on_foot() and not g.indoors() and g.has_car()
	if not g.indoors():
		var p: Vector3 = g.player_pos()
		var spot: Dictionary = g.world.city_at(p.x, p.z)
		if g.place.is_empty() or spot.name != g.place.name:
			g.place = spot
			_map_label.text = str(spot.name).to_upper()
			_show_banner(spot)
	_mini_t -= dt
	if _mini_t <= 0:
		_mini_t = 0.05
		_mini.queue_redraw()

func _process(dt: float) -> void:
	if g == null or _toast == null:
		return
	_toast_time -= dt
	_stunt_time -= dt
	_banner_time -= dt
	_toast.modulate.a = move_toward(_toast.modulate.a, 1.0 if _toast_time > 0 else 0.0, dt * 5)
	_stunt.modulate.a = move_toward(_stunt.modulate.a, 1.0 if _stunt_time > 0 else 0.0, dt * 5.5)
	_banner.modulate.a = move_toward(_banner.modulate.a, 1.0 if _banner_time > 0 else 0.0, dt * 1.7)
	var pads := Input.get_connected_joypads()
	var text := "⌨ KEYBOARD READY"
	if not pads.is_empty():
		var n := Input.get_joy_name(maxi(0, g.pad)).to_lower()
		var model := "PS5 DUALSENSE" if "dualsense" in n or "ps5" in n else ("PS4 DUALSHOCK 4" if "ps4" in n or "dualshock 4" in n else ("PS3 CONTROLLER" if "ps3" in n else "GAMEPAD"))
		text = "🎮 %s CONNECTED" % model
	if _pad_status.text != text:
		_pad_status.text = text

# ---------------------------------------------------------------- the little map
func _draw_minimap() -> void:
	var s := 144.0
	var unit := s / 220.0
	var p: Vector3 = g.player_pos()
	var mid := Vector2(p.x, p.z)
	var half := Vector2(s, s) / 2
	var to := func(x: float, z: float) -> Vector2: return half + (Vector2(x, z) - mid) * unit
	if g.indoors():  # the little map shows where you are
		_mini.draw_rect(Rect2(0, 0, s, s), Color("#2a3445"))
		if _map_font == null:
			_map_font = font(900)
		_mini.draw_string(_map_font, Vector2(0, s * 0.2), str(g.interiors.building.name), HORIZONTAL_ALIGNMENT_CENTER, s, 10, Color.WHITE)
	else:
		maps.paint_world(_mini, Vector2(s, s), mid, unit)
		maps.paint_things(_mini, Vector2(s, s), mid, unit)
		for b in g.world.buildings:
			if b.type != "cars" and b.type != "missions":
				continue
			var q: Vector2 = to.call(b.x, b.z)
			if q.x > -3 and q.x < s + 3 and q.y > -3 and q.y < s + 3:
				var diamond := PackedVector2Array([q + Vector2(0, -2.5), q + Vector2(2.5, 0), q + Vector2(0, 2.5), q + Vector2(-2.5, 0)])
				_mini.draw_colored_polygon(diamond, Color("#ffb35a") if b.type == "cars" else Color("#ffd34d"))
	if not g.indoors():
		for f in g.online.remote.values():
			var q: Vector2 = to.call(f.cur.x, f.cur.z)
			if q.x > -6 and q.x < s + 6 and q.y > -6 and q.y < s + 6:
				_mini.draw_circle(q, 4, Color(f.color))
				_mini.draw_circle(q, 4, Color.WHITE, false, 1.5)
	if g.story.mark != null and not g.indoors():
		var m: Vector2 = to.call(g.story.mark.x, g.story.mark.y).clamp(Vector2(5, 5), Vector2(s - 5, s - 5))
		_mini.draw_circle(m, 6, Color("#5dff9a"), false, 3.0)
	if g.nav_pin != null:
		var u: Vector2 = to.call(g.nav_pin.x, g.nav_pin.y)
		var k := minf(1, (s / 2 - 3.5) / maxf(1, u.distance_to(half)))
		var q := half + (u - half) * k
		_mini.draw_dashed_line(half, q, Color("#3da2ff"), 1.3, 3.5)
		_mini.draw_circle(q, 2.8, Color("#ff3b4e"))
		_mini.draw_circle(q, 2.8, Color.WHITE, false, 1.0)
	_mini.draw_set_transform(half, -(g.foot_heading if g.on_foot() else g.heading))
	var arrow := PackedVector2Array([Vector2(0, -6.5), Vector2(4.5, 4.5), Vector2(0, 2.5), Vector2(-4.5, 4.5)])
	_mini.draw_colored_polygon(arrow, Color("#ffdf4f"))
	arrow.append(arrow[0])
	_mini.draw_polyline(arrow, Color("#102333"), 1.0, true)
	_mini.draw_set_transform(Vector2.ZERO)

# ---------------------------------------------------------------- the big island map
func _make_map() -> void:
	_map_overlay = ColorRect.new()
	_map_overlay.color = Color(0.027, 0.078, 0.129, 0.93)
	_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_overlay.visible = false
	root.add_child(_map_overlay)
	var title := label("🗺 ISLAND EXPLORER MAP", 14, Color("#e7f1fa"), 900)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := row([title], 8)
	for part in [["📍 Clear pin", func() -> void: _clear()], ["−", func() -> void: _zoom(1 / 1.6)], ["+", func() -> void: _zoom(1.6)], ["CLOSE ✕", func() -> void: toggle_map(false)]]:
		var b := Button.new()
		b.text = part[0]
		b.focus_mode = Control.FOCUS_NONE
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, box(Color("#253d52") if s == "normal" else Color("#32506b"), 9, Color("#718fa3"), 14, 9))
		b.pressed.connect(part[1])
		head.add_child(b)
	_big = Control.new()
	_big.custom_minimum_size = Vector2(814, 468)
	_big.clip_contents = true
	_big.draw.connect(_draw_big)
	_big.gui_input.connect(_map_input)
	var help := label("Q or controller Create/Share: open or close · Click the map to drop a 📍 pin and a blue line shows the way · Drag to pan · Mouse wheel or +/− to zoom · Yellow arrow = you · Coloured dots with names = friends in your room", 12, Color("#b7cad8"), 500)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 814
	var sheet := panel(box(Color("#142536"), 18, Color("#7f9bb4"), 18, 18), column([head, _big, help], 12))
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_overlay.add_child(place(sheet, 0.5, 0.5, 0, 0))

func toggle_map(force: Variant = null) -> void:
	map_open = bool(force) if force != null else not map_open
	_map_overlay.visible = map_open
	_drag = {}
	if map_open:
		var p: Vector3 = g.player_pos()
		map_mid = Vector2(p.x, p.z)
		map_zoom = 32.0
		_big.queue_redraw()

func _clear() -> void:
	g.clear_pin()
	_big.queue_redraw()

func _zoom(k: float) -> void:
	map_zoom = clampf(map_zoom * k, 1, 80)
	_big.queue_redraw()

func _map_input(event: InputEvent) -> void:
	var scale := _big.size.x / (24000.0 / map_zoom)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoom(1.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoom(1 / 1.2)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag = {"from": event.position, "mid": map_mid, "moved": false}
			elif not _drag.is_empty():
				if not _drag.moved:
					var at: Vector2 = map_mid + (event.position - _big.size / 2) / scale
					g.set_pin(at.x, at.y)
				_drag = {}
				_big.queue_redraw()
	elif event is InputEventMouseMotion and not _drag.is_empty():
		if event.position.distance_to(_drag.from) > 5:
			_drag.moved = true
		map_mid = _drag.mid - (event.position - _drag.from) / scale
		_big.queue_redraw()

func _draw_big() -> void:
	var size := _big.size
	var span := 24000.0 / map_zoom
	var scale := size.x / span
	var half := size / 2
	var to := func(x: float, z: float) -> Vector2: return half + (Vector2(x, z) - map_mid) * scale
	maps.paint_world(_big, size, map_mid, scale)
	if span < 5000:
		maps.paint_things(_big, size, map_mid, scale)
	if _map_font == null:
		_map_font = font(800)
	var bold := _map_font
	var text := func(at: Vector2, words: String, px: int, col: Color) -> void:
		var w := bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		_big.draw_string_outline(bold, at - Vector2(w / 2, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0.043, 0.102, 0.169, 0.8))
		_big.draw_string(bold, at - Vector2(w / 2, 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	var marks := [[0, -100, "ROCKET RAMP", "#ffb35a"], [-40, 120, "MEGA RAMP", "#ff7ab6"], [120, 80, "KICKERS", "#ffd16d"], [-40, 15, "CRATE ZONE", "#d9a46a"], [0, 0, "SKY TUBES", "#e7a9cb"], [260, -180, "RAINBOW TUBES", "#e7a9cb"]]
	if span < 3000:
		for b in g.world.buildings:
			if b.type == "cars" or b.type == "missions":
				marks.append([b.x, b.z, "CAR STORE" if b.type == "cars" else "MISSIONS", "#ffb35a" if b.type == "cars" else "#ffd34d"])
	for m in marks:
		var q: Vector2 = to.call(m[0], m[1])
		if Rect2(Vector2.ZERO, size).has_point(q):
			_big.draw_circle(q, 6, Color(m[3]))
			text.call(q + Vector2(0, -11), m[2], 13, Color(m[3]))
	if scale * 560 > 22:  # the name of every city in view
		var lo := (map_mid - half / scale) / 560.0
		var hi := (map_mid + half / scale) / 560.0
		if (hi.x - lo.x + 1) * (hi.y - lo.y + 1) <= 400:
			for rx in range(ceili(lo.x), floori(hi.x) + 1):
				for rz in range(ceili(lo.y), floori(hi.y) + 1):
					var info: Dictionary = g.world.region_info(rx, rz)
					var city: bool = info.kind == "city" or info.kind == "central"
					text.call(to.call(rx * 560, rz * 560 - (36 if info.kind == "city" else 0)), info.name, roundi(clampf(scale * 560 * 0.06, 11, 20)), Color.WHITE if city else Color("#ffe9a8"))
	var p: Vector3 = g.player_pos()
	var me: Vector2 = to.call(p.x, p.z)
	for f in g.online.remote.values():
		var q: Vector2 = to.call(f.cur.x, f.cur.z)
		_big.draw_circle(q, 7, Color(f.color))
		_big.draw_circle(q, 7, Color.WHITE, false, 2.0)
		if _map_font:
			_big.draw_string_outline(_map_font, q + Vector2(-60, -12), str(f.name), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 4, Color("#102333"))
			_big.draw_string(_map_font, q + Vector2(-60, -12), str(f.name), HORIZONTAL_ALIGNMENT_CENTER, 120, 12, Color.WHITE)
	if g.nav_pin != null:
		var q: Vector2 = to.call(g.nav_pin.x, g.nav_pin.y)
		_big.draw_dashed_line(me, q, Color("#3da2ff"), 3.5, 12)
		_big.draw_circle(q + Vector2(0, -12), 9, Color("#ff3b4e"))
		_big.draw_circle(q + Vector2(0, -12), 9, Color.WHITE, false, 2.5)
		_big.draw_colored_polygon(PackedVector2Array([q + Vector2(-5, -7), q + Vector2(0, 2), q + Vector2(5, -7)]), Color("#ff3b4e"))
	var goal: Dictionary = g.goal_spot()
	if not goal.is_empty():
		var at: Vector2 = to.call(goal.x, goal.z)
		var held := at.clamp(Vector2(22, 22), size - Vector2(22, 22))
		var off := not held.is_equal_approx(at)
		_big.draw_circle(held, 11.0 if off else 15.0, Color("#1fbf62") if goal.label == "STORY" else Color("#f0a500"))
		_big.draw_circle(held, 11.0 if off else 15.0, Color.WHITE, false, 3.0)
		_big.draw_string(_map_font, held + Vector2(-20, 6), "★", HORIZONTAL_ALIGNMENT_CENTER, 40, 18, Color.WHITE)
		text.call(held + Vector2(0, 30 if held.y < size.y / 2 else -20), str(goal.label), 13, Color.WHITE)
	_big.draw_set_transform(me, -(g.foot_heading if g.on_foot() else g.heading))
	var arrow := PackedVector2Array([Vector2(0, -12), Vector2(8, 9), Vector2(-8, 9)])
	_big.draw_colored_polygon(arrow, Color("#ffde57"))
	arrow.append(arrow[0])
	_big.draw_polyline(arrow, Color("#172331"), 2.5, true)
	_big.draw_set_transform(Vector2.ZERO)
