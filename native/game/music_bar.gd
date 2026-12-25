extends PanelContainer
# The little music player: previous, play, next, the song's name, volume, and your own music files.

const Hud = preload("res://game/hud.gd")

var g
var _play: Button
var _name: Label
var _volume: HSlider

# focusable: in menus the controller can reach the buttons; on the game screen it must not.
static func make(game: Node, focusable: bool) -> PanelContainer:
	var bar: PanelContainer = load("res://game/music_bar.gd").new()
	bar.g = game
	bar._build(focusable)
	return bar

func _key(text: String, focusable: bool, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(26, 26)
	b.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE
	b.add_theme_font_override("font", Hud.font(700))
	b.add_theme_font_size_override("font_size", 13)
	for s in ["normal", "pressed"]:
		b.add_theme_stylebox_override(s, Hud.box(Color.TRANSPARENT, 13, Color.TRANSPARENT, 2, 0))
	b.add_theme_stylebox_override("hover", Hud.box(Color(1, 1, 1, 0.13), 13, Color.TRANSPARENT, 2, 0))
	b.add_theme_stylebox_override("focus", Hud.box(Color.TRANSPARENT, 13, Color.WHITE, 2, 0))
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(s, Color("#eaf7ff"))
	b.pressed.connect(action)
	return b

func _remember() -> void:
	g.settings.music = 1 if g.sound.playing else 0
	g.settings.track = g.sound.track
	g.settings.volume = g.sound.volume
	g.save()

func _build(focusable: bool) -> void:
	add_theme_stylebox_override("panel", Hud.box(Hud.GLASS, 18, Hud.EDGE, 8, 3))
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var back := _key("⏮", focusable, func() -> void:
		g.sound.step(-1)
		_remember())
	_play = _key("▶", focusable, func() -> void:
		g.sound.toggle()
		_remember())
	_play.add_theme_stylebox_override("normal", Hud.box(Color("#1d7f78"), 13, Color.TRANSPARENT, 2, 0))
	var on := _key("⏭", focusable, func() -> void:
		g.sound.step(1)
		_remember())
	_name = Hud.label("", 11, Color("#bfe9ff"), 700)
	_name.custom_minimum_size.x = 92
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.custom_minimum_size = Vector2(54, 16)
	_volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_volume.focus_mode = Control.FOCUS_ALL if focusable else Control.FOCUS_NONE
	_volume.add_theme_stylebox_override("slider", Hud.box(Color("#3a4f66"), 3, Color.TRANSPARENT, 0, 2))
	for s in ["grabber_area", "grabber_area_highlight"]:
		_volume.add_theme_stylebox_override(s, Hud.box(Color("#57f3e1"), 3, Color.TRANSPARENT, 0, 2))
	_volume.value_changed.connect(func(v: float) -> void:
		g.sound.set_volume(v)
		_remember())
	var add := _key("+", focusable, _add_files)
	add.tooltip_text = "Add your own music"
	add_child(Hud.row([back, _play, on, _name, _volume, add], 3))

func _add_files() -> void:
	var pick := FileDialog.new()
	pick.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	pick.access = FileDialog.ACCESS_FILESYSTEM
	pick.use_native_dialog = true
	pick.filters = PackedStringArray(["*.mp3, *.ogg, *.wav ; Music files"])
	pick.files_selected.connect(func(paths: PackedStringArray) -> void:
		for p in paths:
			g.sound.add_file(p)
		_remember()
		pick.queue_free())
	pick.canceled.connect(pick.queue_free)
	add_child(pick)
	pick.popup_centered(Vector2i(720, 480))

func _process(_dt: float) -> void:
	if g == null or g.sound == null or not is_visible_in_tree():
		return
	_play.text = "⏸" if g.sound.playing else "▶"
	var song: String = g.sound.track_name()
	if _name.text != song:
		_name.text = song
		_name.tooltip_text = song
	if absf(_volume.value - g.sound.volume) > 0.001:
		_volume.set_value_no_signal(g.sound.volume)
