extends Node
# The Controller panel: vibration, light bar, sound, magnet, graphics and which speaker to use.

const Hud = preload("res://game/hud.gd")

var g
var _sheet: Control
var _detect: Label
var _status: Label
var _color: ColorPickerButton
var _lists := {}  # setting name -> [OptionButton, values]
var _speaker: OptionButton
var _refresh := 0.0

func setup() -> void:
	_detect = g.social._text("", 12, "#bfe9ff", 600)
	_status = g.social._text("", 12, "#7dff9e", 600)
	var rumble_test: Button = g.social._button("Test", "#294e63", "#789bac", _test_rumble)
	_color = ColorPickerButton.new()
	_color.custom_minimum_size = Vector2(44, 30)
	_color.edit_alpha = false
	_color.color = Color(str(g.settings.color))
	_color.color_changed.connect(func(c: Color) -> void:
		g.settings.color = "#" + c.to_html(false))
	_color.popup_closed.connect(g.save)
	var rows := [
		Hud.label("🎮 Controller", 17, Color("#ecf5fa"), 800), _detect,
		_row("Vibration", "vibration", [["Off", 0], ["Low", 0.55], ["Normal", 1], ["Strong", 1.5]], rumble_test),
		_row("Light bar", "light", [["Changes with the game", "auto"], ["My colour", "fixed"], ["Off", "off"]], _color),
		_row("Sound effects", "sound", [["On", 1], ["Off", 0]]),
		_row("Magnet field", "magnet", [["On: pulls orbs to you", 1], ["Off", 0]]),
		_row("Graphics", "gfx", [["Auto", ""], ["Ultra: sharpest (strong PCs)", "ultra"], ["High: shadows, night, people", "high"], ["Medium: night and people", "mid"], ["Low: fastest", "low"]]),
		_speaker_row(),
		g.social._text("Pick the controller under Speaker to hear the game from it (plug it in with a USB cable). Touchpad click opens the map. Adaptive triggers are only in the web game for now.", 11, "#a9bdc9"),
		g.social._button("Close", "#294e63", "#789bac", g.social.close), _status]
	_sheet = g.social._sheet(rows)
	var saved := str(g.settings.get("speaker", "Default"))
	if not g.testing() and saved in AudioServer.get_output_device_list():
		AudioServer.output_device = saved

func _line(title: String, parts: Array) -> Control:
	var name_ := Hud.label(title, 13, Color("#ecf5fa"), 700)
	name_.custom_minimum_size.x = 100
	return Hud.row([name_] + parts, 8)

func _option() -> OptionButton:
	var o := OptionButton.new()
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.fit_to_longest_item = false
	o.clip_text = true
	o.custom_minimum_size.x = 180
	o.add_theme_font_override("font", Hud.font(600))
	o.add_theme_font_size_override("font_size", 13)
	o.add_theme_stylebox_override("normal", Hud.box(Color("#294e63"), 7, Color("#789bac"), 10, 5))
	o.add_theme_stylebox_override("hover", Hud.box(Color("#36647e"), 7, Color("#789bac"), 10, 5))
	o.add_theme_stylebox_override("pressed", Hud.box(Color("#294e63"), 7, Color("#789bac"), 10, 5))
	o.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 7, Color.WHITE, 10, 5))
	return o

func _row(title: String, key: String, choices: Array, extra: Control = null) -> Control:
	var o := _option()
	for c in choices:
		o.add_item(c[0])
	var values := choices.map(func(c: Array) -> Variant: return c[1])
	o.item_selected.connect(func(i: int) -> void: choose(key, values[i]))
	_lists[key] = [o, values]
	return _line(title, [o] if extra == null else [o, extra])

func _speaker_row() -> Control:
	_speaker = _option()
	_speaker.item_selected.connect(func(i: int) -> void:
		var device := _speaker.get_item_text(i)
		AudioServer.output_device = device
		g.settings.speaker = device
		g.save()
		_status.text = "Sound now comes out of: " + device)
	return _line("Speaker", [_speaker])

func choose(key: String, value: Variant) -> void:
	g.settings[key] = value
	match key:
		"magnet":
			g.magnet_on = value == 1
		"gfx":
			g.atmosphere.auto_level = ""
			g.toast("Graphics: " + (value if value != "" else "auto"))
		"vibration":
			_test_rumble()
	g.save()

func _test_rumble() -> void:
	g.rumble(250, 0.35)
	_status.text = "Buzzing the controller." if g.pad >= 0 and g.settings.vibration > 0 else ("Vibration is off." if g.pad >= 0 else "No controller connected.")

func _describe() -> String:
	if g.pad < 0 or not g.pad in Input.get_connected_joypads():
		return "No controller found. Plug one in or pair it, then press any button."
	var pad_name := Input.get_joy_name(g.pad)
	var light := Input.has_joy_light(g.pad)
	return "Connected: %s\nLight bar: %s" % [pad_name, "yes" if light else "not available on this controller"]

func show_panel() -> void:
	g.keys.clear()
	g.social.panel = "pad"
	for other in _sheet.get_parent().get_children():
		other.visible = other == _sheet
	_status.text = ""
	for key in _lists:
		var values: Array = _lists[key][1]
		var at := 0
		for i in values.size():
			if typeof(values[i]) == TYPE_STRING and str(g.settings.get(key, "")) == values[i]:
				at = i
			elif typeof(values[i]) != TYPE_STRING and is_equal_approx(float(g.settings.get(key, 0)), float(values[i])):
				at = i
		_lists[key][0].select(at)
	_speaker.clear()
	var devices := AudioServer.get_output_device_list()
	for d in devices:
		_speaker.add_item(d)
	_speaker.select(maxi(0, devices.find(AudioServer.output_device)))
	_refresh = 0.0
	_lists.vibration[0].grab_focus.call_deferred()

func _process(dt: float) -> void:
	if g == null or _sheet == null or not _sheet.visible:
		return
	_refresh -= dt
	if _refresh <= 0:
		_refresh = 0.5
		_detect.text = _describe()
