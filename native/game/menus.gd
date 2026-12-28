extends CanvasLayer
# The start screen and the pause screen.

const Hud = preload("res://game/hud.gd")
const Logo = preload("res://game/logo.gd")
const MusicBar = preload("res://game/music_bar.gd")

var g
var _title: Control
var _pause: Control
var _start: Button
var _resume: Button
var _update_button: Button
var _mode_buttons: Array[Button] = []
var _restart_buttons: Array[Button] = []
var _sure := false
var _violence_buttons: Array[Button] = []

func _ready() -> void:
	layer = 3
	_title = _overlay()
	_pause = _overlay()
	_build_title()
	_build_pause()

func _overlay() -> Control:
	var back := ColorRect.new()
	back.color = Color(0.02, 0.07, 0.14, 0.62)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.visible = false
	add_child(back)
	return back

func _sheet(owner_overlay: Control, parts: Array) -> void:
	var style := Hud.box(Color(0.05, 0.11, 0.19, 0.96), 24, Color(0.55, 0.81, 1.0, 0.28), 26, 16)
	style.shadow_color = Color(0, 0, 0, 0.55)
	style.shadow_size = 30
	var sheet := Hud.panel(style, Hud.column(parts, 6))
	sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet.custom_minimum_size.x = 560
	owner_overlay.add_child(Hud.place(sheet, 0.5, 0.5, 0, 0))

# The big button is aqua to blue, the others dark with an aqua edge, as in the web game.
func _button(text: String, main: bool, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 40 if main else 36
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", Hud.font(900))
	b.add_theme_font_size_override("font_size", 15 if main else 13)
	var fill := Color("#5de9e8") if main else Color("#173f55")
	var edge := Color.TRANSPARENT if main else Color("#6fe6dc")
	var normal := Hud.box(fill, 10, edge, 14, 8)
	var hover := Hud.box(fill.lightened(0.14), 10, edge, 14, 8)
	var focus := Hud.box(Color.TRANSPARENT, 10, Color("#ffffff"), 14, 8)
	focus.set_border_width_all(2)
	focus.set_expand_margin_all(3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", focus)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, Color("#03141e") if main else Color("#e8fbff"))
	b.pressed.connect(action)
	return b

func _middle(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c

func _centered(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _controls() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 1)
	for pair in [["WASD / arrows", "drive"], ["Left stick", "steer"], ["R2 / L2", "gas / brake"], ["✕ / Space", "jump"], ["○ / Shift", "boost"], ["□ / R", "build ramp"],
			["△ / E", "walk / drive"], ["R3 / C", "camera view (the last one is the driver's / pilot's seat)"], ["V / ○ twice", "rockets"], ["K", "magnet field"], ["D-pad", "↑ horn · ↓ magnet · ← → song"], ["✕ on a rainbow", "fly anywhere"], ["Map click", "drop a pin"],
			["L1 R1 / Z X", "signals"], ["Right stick / mouse drag", "look around"], ["L3 / L", "headlights"], ["Touchpad click", "map"], ["Create / Q", "island map"]]:
		var line := RichTextLabel.new()
		line.bbcode_enabled = true
		line.fit_content = true
		line.scroll_active = false
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.custom_minimum_size.x = 244
		line.add_theme_font_override("normal_font", Hud.font(500))
		line.add_theme_font_override("bold_font", Hud.font(800))
		for size in ["normal_font_size", "bold_font_size"]:
			line.add_theme_font_size_override(size, 11)
		line.add_theme_color_override("default_color", Color("#bcd2df"))
		line.text = "[color=#ffffff][b]%s[/b][/color] · %s" % [pair[0], pair[1]]
		grid.add_child(line)
	return grid

func _build_title() -> void:
	var made := _centered(Hud.label("M A D E   B Y", 10, Color("#9fd8e6"), 900))
	var art := Hud.label("ART.A!", 34, Color.WHITE, 900)
	art.add_theme_font_override("font", Hud.font(900, true))
	Hud.rainbow(art)
	var badge := Hud.panel(Hud.box(Color(0.07, 0.17, 0.235, 0.91), 8, Color(0.55, 0.65, 0.71, 0.4), 9, 2), Hud.label("v" + g.GAME_VERSION, 11, Color("#dcecf2"), 800))
	var eyebrow := Hud.label("W E L C O M E   T O   T H E   C I T Y", 10, Hud.AQUA, 900)
	var desc := Hud.label("Your city. Your roads. Explore a glowing 3D metropolis, collect energy orbs, launch from stunt ramps, and build stunt ramps wherever you want.", 12, Color("#b2cbdc"), 500)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 506
	_start = _button("START EXPLORING →", true, func() -> void: g.start_game())
	var shop := _shop_row()
	_update_button = _button("", false, func() -> void: g.restart_game())
	_update_button.visible = false
	var row := Hud.row([_button("⛶ Full screen (F11)", false, func() -> void: g.toggle_fullscreen()), _button("⏻ Quit", false, func() -> void: g.quit_game())])
	_sheet(_title, [_middle(Logo.make(240)), made, _centered(art), _middle(MusicBar.make(g, true)), _middle(badge), eyebrow, desc, _controls(), _start, shop, _danger_row(), _story_row(), row, _update_button])

func _build_pause() -> void:
	var eyebrow := Hud.label("TAKE A BREAK", 12, Hud.AQUA, 900)
	var head := Hud.label("PAUSED.", 62, Color.WHITE, 900)
	var desc := Hud.label("The city will be right here when you return.", 14, Color("#b2cbdc"), 500)
	_resume = _button("RESUME DRIVE →", true, func() -> void: g.toggle_pause())
	var shop := _shop_row()
	var row := Hud.row([_button("⛶ Full screen (F11)", false, func() -> void: g.toggle_fullscreen()), _button("⏻ Quit", false, func() -> void: g.quit_game())])
	var fine := Hud.label("P or the Options button pauses and resumes.", 11, Color("#809bac"), 500)
	_sheet(_pause, [eyebrow, head, desc, _middle(MusicBar.make(g, true)), _resume, shop, _danger_row(), _story_row(), row, fine])

func _shop_row() -> Control:
	return Hud.row([_button("🚗 Garage", false, func() -> void: g.open_garage()), _button("💡 Ideas", false, func() -> void: g.open_ideas()),
		_button("💬 Chat", false, func() -> void: g.open_chat()), _button("🌐 Online", false, func() -> void: g.open_online())])

func _danger_row() -> Control:
	var pads := _button("🎮 Controller", false, func() -> void: g.open_controller())
	var pin := _button("🔒 Danger Zone (PIN)", false, func() -> void: g.arena.open_pin())
	var violence := _button("", false, func() -> void: g.arena.press_violence())
	_violence_buttons.append(violence)
	return Hud.row([pads, pin, violence])

# Intro video, story or free roam, and starting the story again.
func _story_row() -> Control:
	var intro := _button("🎬 Intro video", false, func() -> void: g.story.play_intro())
	var mode := _button("", false, func() -> void: g.set_game_mode("free" if g.story.in_story() else "story"))
	var again := _button("↺ Restart story", false, func() -> void: _restart())
	_mode_buttons.append(mode)
	_restart_buttons.append(again)
	return Hud.row([intro, mode, again])

func _restart() -> void:
	if _sure:
		_sure = false
		g.set_game_mode("story", true)
		return
	_sure = true
	for b in _restart_buttons:
		b.text = "Press again to restart"
	await get_tree().create_timer(4.0).timeout
	_sure = false
	refresh()

func refresh() -> void:
	var story: bool = g.story.in_story()
	for b in _mode_buttons:
		b.text = "🌆 Free roam" if story else "📖 Story mode"
	for b in _restart_buttons:
		b.text = "↺ Restart story"
		b.visible = story
	for b in _violence_buttons:
		b.visible = g.arena.unlocked
		b.text = "💥 Violence: " + ("ON" if g.arena.violence else "OFF")
	var data: Dictionary = g.story.data
	_start.text = "START EXPLORING →" if not story else ("CONTINUE →" if data.done else ("CONTINUE: CHAPTER %d →" % data.chapter if data.seenIntro else "START THE STORY →"))

func show_title() -> void:
	refresh()
	_title.visible = true
	_pause.visible = false
	_start.grab_focus.call_deferred()

func show_pause() -> void:
	refresh()
	_pause.visible = true
	_resume.grab_focus.call_deferred()

func close() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	_title.visible = false
	_pause.visible = false

func offer_update(version: String) -> void:
	_update_button.text = "⟳  Update %s ready · click to restart" % version
	_update_button.visible = true
