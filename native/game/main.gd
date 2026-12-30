extends Node3D
# City Run 3D, native. Everything here follows the web game (same numbers, same keys), so both play alike.

const L = preload("res://game/lib.gd")
const Cars = preload("res://game/cars.gd")
const People = preload("res://game/people.gd")
const World = preload("res://game/world.gd")
const Vehicles = preload("res://game/vehicles.gd")
const Fun = preload("res://game/fun.gd")
const Atmosphere = preload("res://game/atmosphere.gd")
const Sound = preload("res://game/sound.gd")
const Hud = preload("res://game/hud.gd")
const Menus = preload("res://game/menus.gd")
const Updater = preload("res://game/updater.gd")
const Boot = preload("res://boot.gd")
const Interiors = preload("res://game/interiors.gd")
const Garage = preload("res://game/garage.gd")
const Online = preload("res://game/online.gd")
const Story = preload("res://game/story.gd")
const Arena = preload("res://game/arena.gd")
const Social = preload("res://game/social.gd")
const Controller = preload("res://game/controller.gd")
const Rockets = preload("res://game/rockets.gd")

const GAME_VERSION := "2.5.1"  # the web game this matches
const SAVE := "user://save.json"
const PAD_BUTTONS := {JOY_BUTTON_A: 0, JOY_BUTTON_B: 1, JOY_BUTTON_X: 2, JOY_BUTTON_Y: 3, JOY_BUTTON_LEFT_SHOULDER: 4, JOY_BUTTON_RIGHT_SHOULDER: 5,
	JOY_BUTTON_BACK: 8, JOY_BUTTON_START: 9, JOY_BUTTON_LEFT_STICK: 10, JOY_BUTTON_RIGHT_STICK: 11, JOY_BUTTON_DPAD_UP: 12, JOY_BUTTON_DPAD_DOWN: 13,
	JOY_BUTTON_DPAD_LEFT: 14, JOY_BUTTON_DPAD_RIGHT: 15, JOY_BUTTON_GUIDE: 16, JOY_BUTTON_TOUCHPAD: 17}
const KEY_NAMES := {"up": "arrowup", "down": "arrowdown", "left": "arrowleft", "right": "arrowright"}

var version := "0.5.0"
var world: World
var air: Vehicles  # planes, helicopters, the flying car and the speedboat
var fun: Fun
var atmosphere: Atmosphere
var sound: Sound
var hud: Hud
var menus: Menus
var updater: Updater
var interiors: Interiors
var garage: Garage
var online: Online
var story: Story
var arena: Arena
var social: Social
var controller: Controller
var rockets: Rockets
var _free := {"points": 0, "owned": ["starter"], "current": "starter"}  # free roam's own progress
var _goal_key := ""
var camera: Camera3D

# ---- the save and the settings
var points := 0
var owned: Array = ["starter"]
var current := "starter"
var settings := {"vibration": 1, "light": "auto", "color": "#00c8ff", "sound": 1, "magnet": 1, "gfx": "", "fullscreen": true, "vsync": true, "music": 0, "track": 0, "volume": 0.6, "arena_best": 0, "online": {}}

# ---- the player
var car: Node3D
var car_stats: Dictionary
var car_pos := Vector3(0, 0, 26)
var car_y := 0.0
var car_vy := 0.0
var heading := 0.0
var speed := 0.0
var on_ground := true
var on_ramp = null
var airtime := 0.0
var air_spin := 0.0
var avatar: People.Walker
var foot_pos := Vector3.ZERO
var foot_heading := 0.0
var walk_yaw := 0.0
var foot_jump := 0.0
var foot_vy := 0.0
var boosting := false
var boost_energy := 100.0
var traveled := 0.0
var orbs_got := 0
var magnet_on := true
var magnet_near := false
var headlights := true

# ---- the camera
var cam_mode := 0
var cam_orbit := 0.0
var cam_pitch := 0.0
var cam_zoom := 1.0
var look_idle := 9.0

# ---- the game
var started := false
var paused := false
var time := 0.0
var keys := {}      # held, by the web game's key names
var pressed := {}   # went down this frame
var buttons := PackedFloat32Array()
var button_pressed := {}
var pad := -1
var place: Dictionary = {}
var nav_pin = null
var signal_side := 0  # -1 left, 1 right, 2 hazards
var _signal_before := 0
var _signal_clock := 0.0
var _signal_turned := 0.0
var _signal_heading := 0.0
var _boost_pulse := 0.0
var _ramp_cooldown := 0.0
var _jump_cooldown := 0.0
var _tube: Dictionary = {}
var _gliding: Dictionary = {}
var _was_swim := false
var _magnet_t := 0.0
var _world_refresh := 0.0
var _quiet_frames := 0
var _last_buttons: Array = []
var _mouse_look := false
var _flash := Color.BLACK
var _flash_end := 0
var _light := Color(-1, 0, 0)
var _rumble_end := 0
var _rumble_peak := 0.0
var _prev_heading := 0.0
var _steer := 0.0
var _screen_t := 0.0
var _nav_group: Node3D
var _nav_ribbon: MeshInstance3D
var _nav_beam: MeshInstance3D
var _mag_ring: MeshInstance3D
var _nav_hud_t := 0.0

func arg(flag: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + flag + "="):
			return a.get_slice("=", 1)
		if a == "--" + flag:
			return "1"
	return ""

func testing() -> bool:
	return arg("smoke") != "" or arg("shots") != ""

# ------------------------------------------------------------------ start up
func _ready() -> void:
	buttons.resize(18)
	_last_buttons.resize(18)
	_last_buttons.fill(false)
	story = Story.new()
	story.g = self
	if testing():
		story.mode = "free"  # the driving tests start in a car
	else:
		_load_save()
	_apply_mode()
	magnet_on = settings.magnet == 1
	hud = Hud.new()
	hud.g = self
	add_child(hud)
	hud.show_loading(hardware())
	await get_tree().process_frame
	await get_tree().process_frame
	_build()
	menus = Menus.new()
	menus.g = self
	add_child(menus)
	garage = Garage.new()
	garage.g = self
	add_child(garage)
	online = Online.new()
	online.g = self
	add_child(online)
	online.setup()
	_pad_in_menus()
	hud.hide_loading()
	if not Boot.steam():  # Steam keeps its own copy up to date
		updater = Updater.new()
		updater.current = version
		if arg("updateserver").begins_with("http://127.0.0.1:"):  # rehearsing an update; only this computer is accepted
			updater.server = arg("updateserver")
		add_child(updater)
		updater.ready_to_restart.connect(menus.offer_update)
	_apply_window()
	menus.show_title()
	if testing():
		_run_test()
	else:
		if updater:
			updater.check()
		await get_tree().create_timer(4.0).timeout
		DirAccess.remove_absolute("user://update/starting")

func hardware() -> String:
	var ram: int = OS.get_memory_info().get("physical", 0)
	return "GPU %s\nCPU %s (%d threads)  ·  RAM %d GB" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), OS.get_processor_count(), roundi(ram / 1073741824.0)]

func _build() -> void:
	camera = Camera3D.new()
	camera.fov = 67
	camera.near = 0.1
	camera.far = 1250
	add_child(camera)
	camera.make_current()
	sound = Sound.new()
	add_child(sound)
	sound.track = int(settings.track)
	sound.set_volume(float(settings.volume))
	air = Vehicles.new()
	air.g = self
	add_child(air)
	world = World.new()
	world.g = self
	add_child(world)
	world.setup()
	car_stats = Cars.find(current)
	car = Cars.make_car(car_stats.color, true, 2)
	add_child(car)
	rockets = Rockets.new()
	rockets.g = self
	add_child(rockets)
	rockets.setup(car)
	Cars.add_lights(car)
	Cars.dress(car, car_stats)
	air.setup()
	fun = Fun.new()
	fun.g = self
	add_child(fun)
	fun.setup()
	avatar = People.Walker.new()
	avatar.visible = false
	add_child(avatar)
	atmosphere = Atmosphere.new()
	atmosphere.g = self
	add_child(atmosphere)
	atmosphere.setup()
	interiors = Interiors.new()
	interiors.g = self
	add_child(interiors)
	interiors.setup()
	interiors.show_ui(false)
	add_child(story)
	story.setup()
	arena = Arena.new()
	arena.g = self
	add_child(arena)
	arena.setup()
	social = Social.new()
	social.g = self
	add_child(social)
	social.setup()
	controller = Controller.new()
	controller.g = self
	add_child(controller)
	controller.setup()
	_make_nav()
	car.position = Vector3(car_pos.x, 0.02, car_pos.z)
	_update_car_lights(false, false)
	if settings.music == 1:
		sound.play()

# The controller presses buttons in menus with ✕ and backs out with ○.
func _pad_in_menus() -> void:
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.button_index = pair[1]
		e.device = -1
		if not InputMap.action_has_event(pair[0], e):
			InputMap.action_add_event(pair[0], e)

func open_garage() -> void:
	keys.clear()
	_mouse_look = false
	garage.show_garage()

func open_online() -> void:
	keys.clear()
	_mouse_look = false
	online.show_panel()

func open_controller() -> void:
	keys.clear()
	_mouse_look = false
	controller.show_panel()

func open_chat() -> void:
	keys.clear()
	_mouse_look = false
	social.show_chat()

func open_ideas() -> void:
	keys.clear()
	_mouse_look = false
	social.show_ideas()

func gliding() -> bool:
	return not _gliding.is_empty()

# The Garage, Online, chat, ideas or PIN panel was closed.
func panel_closed() -> void:
	_quiet_frames = 2
	keys.clear()
	if not started:
		menus.show_title()
	elif paused:
		menus.show_pause()

func apply_car(c: Dictionary) -> void:
	if air.on and air.type == "flycar" and not c.get("fly", false):
		air.stop_flycar()
	car_stats = c
	Cars.dress(car, c)
	cars_wheels_visible(not air.boating)
	_update_car_lights(false, false)

# ------------------------------------------------------------------ what the other modules ask for
func on_foot() -> bool:
	return avatar != null and avatar.visible

func indoors() -> bool:
	return interiors != null and interiors.active

func violence_on() -> bool:
	return arena != null and arena.violence

func officer_shoot(officer: Dictionary, at: Vector3, dt: float) -> void:
	arena.officer_shoot(officer, at, dt)

func player_pos() -> Vector3:
	return foot_pos if on_foot() else car_pos

func toast(msg: String) -> void:
	hud.toast(msg)

func show_stunt(big: String, small := "", secs := 1.6) -> void:
	hud.stunt(big, small, secs)

func sfx(n: String) -> void:
	if settings.sound == 1 and not testing():
		sound.sfx(n)

func rumble(ms: float, strength: float) -> void:
	var level := minf(1.0, strength * 3.2 * settings.vibration)
	var now := Time.get_ticks_msec()
	if level <= 0 or pad < 0 or (now < _rumble_end and level < _rumble_peak):
		return
	_rumble_end = now + int(ms)
	_rumble_peak = level
	Input.start_joy_vibration(pad, level, level * 0.8, ms * 1.6 / 1000.0)

func flash_light(color: Color, ms: int) -> void:
	_flash = color
	_flash_end = Time.get_ticks_msec() + ms

func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out

func save_points() -> void:
	save()

func cars_wheels_visible(v: bool) -> void:
	for w in car.get_meta("wheels"):
		w.steer.visible = v

func hit_obstacle(x: float, z: float, r: float, y: Variant = null) -> bool:
	if indoors():
		return interiors.blocked(x, z, r)
	return world.hit_obstacle(x, z, r, y)

# The nearest clear spot, for anything that ends up inside something solid.
func free_spot(x: float, z: float, r: float, y: Variant = null) -> Vector2:
	if not world.hit_obstacle(x, z, r, y):
		return Vector2(x, z)
	for d in range(1, 131):
		for k in 16:
			var a := k / 16.0 * TAU
			var nx := x + cos(a) * d
			var nz := z + sin(a) * d
			if not world.hit_obstacle(nx, nz, r, y):
				return Vector2(nx, nz)
	return Vector2(x, z)

func has_car() -> bool:
	return story.has_car()

# What a car costs here: in story mode even the Roadster has a price.
func price_of(c: Dictionary) -> int:
	return int(c.price) if int(c.price) > 0 else (500 if story.in_story() else 0)

# Story mode keeps its own cash and cars, so free-roam progress is never touched.
func _apply_mode() -> void:
	var from: Dictionary = {"points": story.data.cash, "owned": story.data.owned, "current": story.data.current} if story.in_story() else _free
	points = int(from.points)
	owned = (from.owned as Array).filter(func(id: Variant) -> bool: return not Cars.find(str(id)).is_empty() and Cars.find(str(id)).id == str(id))
	current = str(from.current)
	if Cars.find(current).is_empty() or Cars.find(current).id != current:
		current = "starter"
	if not story.in_story():
		if "starter" not in owned:
			owned.append("starter")
		if current not in owned:
			current = "starter"

func _keep_mode() -> void:
	if story.in_story():
		story.data.cash = points
		story.data.owned = owned
		story.data.current = current
	else:
		_free = {"points": points, "owned": owned, "current": current}

# Change between story and free roam (or start the story again) and go back to the start screen.
func set_game_mode(mode: String, restart := false) -> void:
	_keep_mode()
	if air.on:
		if air.type == "flycar":
			air.stop_flycar()
		else:
			air._restore_car()
			air._end_flight()
	if interiors.active:
		interiors.leave()
	interiors.mission = {}
	interiors._hide_beacon()
	story.reset()
	if restart:
		story.data = Story.fresh()
	story.mode = mode
	story.refresh_mode()
	_apply_mode()
	apply_car(Cars.find(current))
	_tube = {}
	_gliding = {}
	_goal_key = ""
	if nav_pin != null:
		clear_pin(false, true)
	avatar.visible = false
	car.visible = true
	car_pos = Vector3(0, 0, 26)
	car_y = 0
	car_vy = 0
	on_ground = true
	on_ramp = null
	heading = 0
	speed = 0
	car.position = Vector3(0, 0.02, 26)
	car.rotation = Vector3.ZERO
	cam_orbit = 0
	started = false
	paused = false
	hud.show_game(false)
	interiors.show_ui(false)
	save()
	menus.show_title()

# Where the story or a mission wants you to go. A new goal sets the route once.
func goal_spot() -> Dictionary:
	var t: Variant = interiors.mission.get("target")
	if t != null:
		return {"x": t.door.x + t.nx * 1.5, "z": t.door.y + t.nz * 1.5, "label": "MISSION", "key": "m"}
	if story.mark != null:
		return {"x": story.mark.x, "z": story.mark.y, "label": "STORY", "key": "s%d" % story.data.chapter}
	return {}

func _auto_route() -> void:
	if not started or indoors():
		return
	var goal := goal_spot()
	var key := "%s:%d,%d" % [goal.key, roundi(goal.x), roundi(goal.z)] if not goal.is_empty() else ""
	if key == _goal_key:
		return
	var had := _goal_key
	_goal_key = key
	if not goal.is_empty():
		set_pin(goal.x, goal.z, true)
		if story.race == null:
			toast("📍 Route set to your %s goal" % str(goal.label).to_lower())
	elif had != "" and nav_pin != null:
		clear_pin(false, true)

# ------------------------------------------------------------------ settings, save, window
func _load_save() -> void:
	if not FileAccess.file_exists(SAVE):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if not data is Dictionary:
		return
	_free = {"points": int(data.get("points", 0)), "owned": data.get("owned", ["starter"]), "current": str(data.get("current", "starter"))}
	story.mode = "free" if data.get("mode", "story") == "free" else "story"
	story.load_data(data.get("story"))
	var saved = data.get("settings", {})
	if saved is Dictionary:
		for k in settings:
			if saved.has(k):
				settings[k] = int(saved[k]) if typeof(settings[k]) == TYPE_INT else saved[k]

func save() -> void:
	if testing():
		return
	_keep_mode()
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"points": _free.points, "owned": _free.owned, "current": _free.current, "mode": story.mode, "story": story.data, "settings": settings}))

func _apply_window() -> void:
	if testing():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)

func toggle_fullscreen() -> void:
	settings.fullscreen = not settings.fullscreen
	_apply_window()
	save()

func quit_game() -> void:
	online.leave_now()
	save()
	DirAccess.remove_absolute("user://update/starting")
	get_tree().quit()

func restart_game() -> void:
	online.leave_now()
	save()
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if online:
			online.leave_now()
		save()
		DirAccess.remove_absolute("user://update/starting")
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		keys.clear()
		_mouse_look = false

func start_game(skip_story := false) -> void:
	started = true
	paused = false
	_quiet_frames = 2
	menus.close()
	hud.show_game(true)
	interiors.show_ui(true)
	toast("Hit a boost pad, launch off a ramp and fly through the rings! 🚀")
	story.start(skip_story)

func toggle_pause() -> void:
	if not started:
		return
	paused = not paused
	_quiet_frames = 2
	interiors.show_ui(not paused)
	if paused:
		save()
		menus.show_pause()
	else:
		menus.close()

# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var n := OS.get_keycode_string(event.keycode).to_lower()
		n = KEY_NAMES.get(n, n)
		var typing := get_viewport().gui_get_focus_owner() is LineEdit or get_viewport().gui_get_focus_owner() is TextEdit
		if event.pressed:
			if typing:
				return
			if not keys.get(n, false) and not event.echo:
				pressed[n] = true
			keys[n] = true
			if n == "f11":
				toggle_fullscreen()
		else:
			keys[n] = false

func _unhandled_input(event: InputEvent) -> void:
	if not started or paused or hud.map_open or garage.open or online.open or arena.pin_open or social.busy():
		_mouse_look = false
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_look = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_zoom = maxf(0.55, cam_zoom * exp(-0.12))
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_zoom = minf(2.4, cam_zoom * exp(0.12))
	elif event is InputEventMouseMotion and _mouse_look:
		cam_orbit -= event.relative.x * 0.006
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.004, -0.8, 1.0)
		look_idle = 0.0

func _poll_pad() -> void:
	var list: Array = [] if testing() else Array(Input.get_connected_joypads())  # tests never take a real controller's input
	if list.is_empty():
		pad = -1
		buttons.fill(0)
		_last_buttons.fill(false)
		return
	# follow whichever controller is being pressed, otherwise keep the current one
	if pad not in list:
		pad = list[0]
	for d in list:
		if d == pad:
			continue
		for b in [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START]:
			if Input.is_joy_button_pressed(d, b):
				pad = d
	for b in PAD_BUTTONS:
		buttons[PAD_BUTTONS[b]] = 1.0 if Input.is_joy_button_pressed(pad, b) else 0.0
	buttons[6] = clampf(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT), 0, 1)
	buttons[7] = clampf(Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT), 0, 1)
	for i in 18:
		var now := buttons[i] > 0.12
		if now and not _last_buttons[i]:
			button_pressed[i] = true
		_last_buttons[i] = now

func axis(i: int) -> float:
	if pad < 0:
		return 0.0
	var v := Input.get_joy_axis(pad, [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y][i])
	return v if absf(v) >= 0.14 else 0.0

func _key(a: String, b := "") -> float:
	return 1.0 if keys.get(a, false) or (b != "" and keys.get(b, false)) else 0.0

func _first(a: String, b := "") -> bool:
	return pressed.has(a) or (b != "" and pressed.has(b))

func _gp(i: int) -> bool:
	return button_pressed.has(i)

static func turn_toward(from: float, to: float) -> float:
	return atan2(sin(to - from), cos(to - from))

# ------------------------------------------------------------------ the frame
func _process(dt: float) -> void:
	if menus == null:
		return
	dt = minf(dt, 0.05)
	_poll_pad()
	if _quiet_frames > 0:  # the press that closed a menu is not also a jump
		_quiet_frames -= 1
		pressed.clear()
		button_pressed.clear()
	if story.intro_open:
		if pressed.has("escape") or pressed.has("enter") or pressed.has("space") or _gp(0) or _gp(1):
			story.close_intro()
		pressed.clear()
		button_pressed.clear()
		keys.clear()
		return
	if started and not paused and (_first("q") or _gp(8) or _gp(17)):
		hud.toggle_map()
	_update_light()
	if arena.pin_open:  # typing the PIN
		if pressed.has("escape") or _gp(1):
			arena.close_pin()
		else:
			for k in pressed.keys():
				arena.typed(k)
		pressed.clear()
		button_pressed.clear()
		keys.clear()
		return
	if garage.open:  # the city waits while you shop
		if _first("escape") or _gp(1):
			garage.hide_garage()
		pressed.clear()
		button_pressed.clear()
		return
	if online.open:  # typing a name must not also drive the car
		if pressed.has("escape") or _gp(1):
			online.hide_panel()
		pressed.clear()
		button_pressed.clear()
		keys.clear()
		return
	if social.panel != "":  # typing a name or an idea must not also drive the car
		if pressed.has("escape") or _gp(1):
			social.close()
		pressed.clear()
		button_pressed.clear()
		keys.clear()
		return
	if social.open:  # the city keeps moving while you chat, but the keys are for typing
		if pressed.has("escape") or _gp(1) or pressed.has("t"):
			social.close()
		pressed.clear()
		button_pressed.clear()
		keys.clear()
	if started and not paused and not hud.map_open and social.state == "ready" and _first("t"):
		social.open_window()
	if hud.map_open:
		if _first("escape") or _gp(1):
			hud.toggle_map(false)
		pressed.clear()
		button_pressed.clear()
		return
	if not started:
		camera.position = Vector3(18, 19, 42)
		camera.look_at(Vector3(0, 2, 0))
	elif not paused:
		time += dt
		interiors.talk_input()
		_physics(dt)
		if not paused:
			air.update_water(dt)
			air.update(dt)
			_update_camera(dt)
			_update_nav(dt)
			interiors.update(dt)
			story.update(dt)
			_auto_route()
			atmosphere.update_walkers(dt)
			arena.update(dt)
			_update_car_visuals(dt)
			hud.update(dt)
			world.update(time, player_pos())
			if time - _world_refresh > 0.65 and not indoors():
				world.stream_world(player_pos().x, player_pos().z)
				_world_refresh = time
	elif _first("p", "escape") or _gp(9):
		toggle_pause()
	pressed.clear()
	button_pressed.clear()
	atmosphere.update(dt)

func _physics(dt: float) -> void:
	var turn := clampf(_key("d", "arrowright") - _key("a", "arrowleft") + axis(0), -1, 1)
	# 2.5.0: the left stick only steers; gas and brake are on the triggers (stick up/down stays for pads we can't read)
	var stick_y := 0.0 if pad < 0 or Input.is_joy_known(pad) else axis(1)
	var forward := maxf(maxf(_key("w", "arrowup"), buttons[7]), maxf(0, -stick_y) * 0.65)
	var backward := maxf(maxf(_key("s", "arrowdown"), buttons[6]), maxf(0, stick_y) * 0.65)
	var boost_held: bool = (_key("b") > 0 or buttons[5] > 0.4) if air.on else (_key("shift") > 0 or buttons[1] > 0.4)
	var use_boost: bool = not on_foot() and boost_held and boost_energy > 1
	if _first("p", "escape") or _gp(9):
		toggle_pause()
		return
	if _first("e") or _gp(3):
		if arena.on:
			arena.set_weapon(arena.weapon + 1)
		elif interiors.active or interiors.talking:
			interiors.interact()
		else:
			switch_mode()
	if _first("c") or _gp(11):
		cam_mode = (cam_mode + 1) % (3 if on_foot() or (air.on and air.type != "flycar") else 4)
	if not interiors.talking:  # d-pad: up horn, down magnet, left/right change the song
		if _gp(12):
			honk()
		if _gp(14):
			change_song(-1)
		if _gp(15):
			change_song(1)
	if _first("k") or (_gp(13) and not interiors.talking):
		magnet_on = not magnet_on
		settings.magnet = 1 if magnet_on else 0
		save()
		toast("🧲 Magnet field on" if magnet_on else "🧲 Magnet field off")
	if _first("n") and nav_pin != null:
		clear_pin()
	if _first("m"):
		settings.sound = 0 if settings.sound == 1 else 1
		save()
		toast("🔊 Sound on" if settings.sound == 1 else "🔇 Sound off")
	_update_signals(dt, turn)
	if _first("l") or (_gp(10) and not on_foot()):
		toggle_headlights()
	if not arena.shooting() and (_first("r") or _gp(2)):
		_ramp_or_fly(false)
	if not arena.shooting() and _first("f"):
		_ramp_or_fly(true)
	if _first("space") or _gp(0):
		if on_foot() and foot_jump <= 0.001:
			foot_vy = 8.5
			foot_jump = 0.01
			rumble(50, 0.09)
		elif not on_foot() and not air.on:
			if not _tube.is_empty() and car_y > 4:
				_take_off({})
			else:
				_car_jump()
	rockets.step(dt)
	boost_energy = minf(100, boost_energy + ((-11.0 if air.on else -23.0) if use_boost else 11.0) * dt)
	boosting = use_boost
	air.boosting = boosting and air.on
	_boost_pulse -= dt
	if boosting and absf(speed) > 2 and _boost_pulse <= 0:
		rumble(110, 0.08)
		_boost_pulse = 0.15
	if on_foot():
		_walk(dt)
	elif air.on:
		var climb := (1.0 if _key("space") > 0 or buttons[0] > 0.4 else 0.0) - (1.0 if _key("shift") > 0 or buttons[1] > 0.4 else 0.0)
		air.fly(dt, turn, forward, backward, maxf(_key("w", "arrowup"), buttons[7]), maxf(_key("s", "arrowdown"), buttons[6]), climb)
	else:
		_drive(dt, turn, forward, backward, use_boost)
	fun.update(dt)
	fun.update_traffic(dt)
	_ramp_cooldown -= dt
	_jump_cooldown -= dt
	fun.update_ramps(dt)
	fun.update_orbs(dt)

func _drive(dt: float, turn: float, forward: float, backward: float, use_boost: bool) -> void:
	air.boat_cool -= dt
	var wet: bool = on_ground and _gliding.is_empty() and _tube.is_empty() and car_y < 1 and world.water_at(car_pos.x, car_pos.z)
	if wet != air.boating and air.boat_cool <= 0:
		air.set_boating(wet)
	var boating: bool = air.boating
	var rk := rockets.firing()
	var top: float = (minf(130.0, car_stats.boost * 1.35) if rk else (car_stats.boost if use_boost else car_stats.top)) * (0.84 if boating else 1.0)
	var accel: float = forward * car_stats.accel * (0.85 if boating else 1.0) - backward * (20.0 if boating else 32.0)
	if speed < 0 and forward > 0:
		accel += 10
	if speed > 0 and backward > 0:
		accel -= 9
	speed += accel * dt
	if rk and backward == 0:
		speed = maxf(speed, 0) + 70 * dt
	elif forward == 0 and backward == 0:
		speed *= maxf(0, 1 - dt * (0.5 if boating else 1.35))
	speed = maxf(-14, minf(top, speed))
	if use_boost and forward > 0 and not rk:
		speed = minf(car_stats.boost, speed + 20 * dt)
	if absf(speed) < 0.07:
		speed = 0
	if not _gliding.is_empty():
		_glide_steer(dt, turn, forward, backward)
	var slip := turn * 0.34 * minf(1, absf(speed) / 28) * (1.0 if speed >= 0 else -1.0) if boating else 0.0
	air.boat_slip += (slip - air.boat_slip) * minf(1, dt * 2.4)  # boats drift sideways in turns
	if on_ground:
		heading -= turn * dt * (0.7 + minf(1, absf(speed) / 12) * 1.1) * (1.0 if speed >= 0 else -0.75) * car_stats.turn * (0.8 if boating else 1.0)
	elif _gliding.is_empty():
		air_spin -= turn * dt * 8  # trick spin: the car turns in the air but keeps its flight path
	var dx: float = -sin(heading + air.boat_slip) * speed * dt
	var dz: float = -cos(heading + air.boat_slip) * speed * dt
	var prev := car_pos
	var moved := _try_move(car_pos, dx, dz, 2.0, car_y)
	car_pos = moved[0]
	var good: bool = moved[1]
	if (world.entrance_blocked(car_pos.x, car_pos.z, car_y) and not world.entrance_blocked(prev.x, prev.z, car_y)) or fun.traffic_hit(prev.x, prev.z):
		car_pos = prev
		good = false
	var rc := fun.ramp_contact(car_pos.x, car_pos.z, car_y, on_ground, car_vy)
	if rc.blocked:
		if fun.ramp_contact(prev.x, prev.z, car_y, on_ground, car_vy).blocked:  # already inside a ramp: climb out
			rc = {"h": rc.lift, "ramp": rc.lift_ramp, "blocked": false}
		else:  # ramp sides and back are solid
			car_pos = prev
			good = false
	if not good:
		if absf(speed) > 16:
			points += roundi(absf(speed))
			toast("BUMP! + crash points")
		speed *= -0.16
		if absf(speed) > 0.5:
			rumble(160, 0.31)
			flash_light(Color.RED, 350)
			sfx("bump")
	traveled += absf(speed) * dt
	if not _tube.is_empty():
		_tube_ride(dt, turn)
	var surface: Variant = null if not _gliding.is_empty() else world.sky_track_height(car_pos.x, car_pos.z, car_y)
	var using = null
	if _tube.is_empty() and _gliding.is_empty() and surface != null and not world.track_hit.is_empty() and (not world.track_hit.track.get("slide", false) or surface > 1.5):
		_tube = {"track": world.track_hit.track, "i": world.track_hit.i, "wall": 7.0}
		toast("🌈 RAINBOW %s! Up high, press ✕ / Space to fly anywhere" % ("SLIDE" if _tube.track.get("slide", false) else "RAMP"))
	elif not _tube.is_empty() and ((surface == null and car_y < 1) or (_tube.track.get("slide", false) and car_y < 0.6)):
		_tube = {}
	if rc.h != null and (surface == null or rc.h >= surface):
		surface = rc.h
		using = rc.ramp
	if on_ramp != null and using == null and on_ground and car_y > 0.5:
		for r in fun.ramps:
			if is_same(r, on_ramp):
				fun.launch_from_ramp(on_ramp)  # drove off the high end
				break
	on_ramp = using
	var was_air := not on_ground
	if surface != null and (on_ground or car_vy <= 0):
		car_y = surface
		car_vy = 0
		on_ground = true
	elif car_y > 0 and on_ground:
		on_ground = false
	if not on_ground:
		if _gliding.is_empty():
			car_vy -= (9.0 if rk else 22.0) * dt  # rockets make jumps float
		car_y += car_vy * dt
		airtime += dt
		if car_y <= 0:
			car_y = 0
			car_vy = 0
			on_ground = true
	if not _gliding.is_empty() and on_ground:
		_end_glide()
	if was_air and on_ground:
		fun.land_car()
	_update_car_lights(backward > 0.1 and speed > -0.3, speed < -0.3)
	var off := world.slide_off_mountains(car_pos.x, car_pos.z, 1.8, car_y)
	car_pos.x = off.x
	car_pos.z = off.y
	if on_ground and world.hit_obstacle(car_pos.x, car_pos.z, 1.8, car_y):  # never stay stuck inside something
		var q := free_spot(car_pos.x, car_pos.z, 2, car_y)
		car_pos.x = q.x
		car_pos.z = q.y
	car.position = Vector3(car_pos.x, car_y + 0.02 + ((-0.16 + sin(time * 2.1) * 0.07) if boating else 0.0), car_pos.z)
	car.rotation.y = heading + (0.0 if on_ground else air_spin)
	if boating:
		air.boat_wake(dt)
	fun.glider.visible = not _gliding.is_empty()
	if not _gliding.is_empty():
		fun.glider.position = car.position
		fun.glider.rotation.y = heading
	var tilt := clampf(-turn * speed * 0.0025, -0.08, 0.08) * (2.2 if boating else 1.0) + (sin(time * 1.6) * 0.025 if boating else 0.0)
	car.rotation.z = lerpf(car.rotation.z, tilt, 0.12)
	var pitch_goal := 0.0
	if not on_ground:
		pitch_goal = clampf(atan2(car_vy, maxf(14, absf(speed))) * 1.1, -0.75, 0.75)
	elif using != null:
		pitch_goal = atan(using.slope) * cos(heading - using.yaw)
	car.rotation.x = lerpf(car.rotation.x, pitch_goal, minf(1, dt * 9))
	for p in fun.pads:
		if Vector2(car_pos.x - p.x, car_pos.z - p.z).length() < 7 and time - p.last > 3:
			speed = maxf(34, speed + 20)
			p.last = time
			toast("⚡ SPEED PAD ACTIVATED")
			rumble(60, 0.12)

# Moves and slides along walls. Returns [new position, whether nothing was in the way].
func _try_move(p: Vector3, dx: float, dz: float, r: float, y: Variant = null) -> Array:
	if not hit_obstacle(p.x + dx, p.z + dz, r, y):
		return [Vector3(p.x + dx, p.y, p.z + dz), true]
	if not hit_obstacle(p.x + dx, p.z, r, y):
		p.x += dx
	if not hit_obstacle(p.x, p.z + dz, r, y):
		p.z += dz
	return [p, false]

# Inside a tube the walls keep you on the road and carry you round the bend.
func _tube_ride(dt: float, turn: float) -> void:
	var pts: PackedVector3Array = _tube.track.points
	var bi := -1
	var bd := 14.0
	var bt := 0.0
	var raw := 0.0
	for i in range(maxi(0, _tube.i - 8), mini(pts.size() - 2, _tube.i + 8) + 1):
		var a := pts[i]
		var b := pts[i + 1]
		var vx := b.x - a.x
		var vz := b.z - a.z
		var len2 := vx * vx + vz * vz
		var u := ((car_pos.x - a.x) * vx + (car_pos.z - a.z) * vz) / (len2 if len2 != 0 else 1.0)
		var t := clampf(u, 0, 1)
		var d := Vector2(car_pos.x - a.x - vx * t, car_pos.z - a.z - vz * t).length()
		if d < bd and absf(a.y + (b.y - a.y) * t - car_y) < 14:
			bd = d
			bi = i
			bt = t
			raw = u
	if bi < 0:
		_tube = {}
		return
	_tube.i = bi
	if bi == pts.size() - 2 and raw > 1:
		_sky_dive()
		return
	if bi == 0 and raw < 0:
		_tube = {}
		return
	var a := pts[bi]
	var b := pts[bi + 1]
	var mx := a.x + (b.x - a.x) * bt
	var mz := a.z + (b.z - a.z) * bt
	var off := Vector2(car_pos.x - mx, car_pos.z - mz).length()
	_tube.wall = maxf(3.4, _tube.wall - dt * 6)  # a little room as you come off the ramp, then the walls close in
	if off > _tube.wall:
		car_pos.x = mx + (car_pos.x - mx) * _tube.wall / off
		car_pos.z = mz + (car_pos.z - mz) * _tube.wall / off
	var want := atan2(-(b.x - a.x), -(b.z - a.z))
	if cos(heading - want) < 0:
		want += PI
	var lean := turn_toward(want, heading)  # how far the nose points away from the road
	if absf(lean) > 0.4:
		heading = want + signf(lean) * 0.4
	heading += turn_toward(heading, want) * minf(1, dt * (6.0 if off >= _tube.wall - 0.3 else (0.6 if absf(turn) > 0.2 else 3.5)))

func _sky_dive() -> void:
	var found := {}
	for f in fun.finales:
		if is_same(f.track, _tube.track):
			found = f
	_tube = {}
	if found.is_empty():
		return
	heading = PI
	_take_off(found)
	show_stunt("SKY DIVE!", "Follow the rings, or steer and fly anywhere", 3)
	fun.stunt_event = 3

# 2.5.0: off a rainbow ramp you can fly anywhere. f is a tube's ring course, followed until you take over.
func _take_off(f: Dictionary) -> void:
	_tube = {}
	_gliding = {"f": f, "v": maxf(speed, 40), "free": f.is_empty()}
	car_vy = 12
	on_ground = false
	airtime = 0
	air_spin = 0
	boost_energy = 100
	fun.burst(car_pos.x, car_y + 3, car_pos.z, "confetti", 60, 14)
	sfx("launch")
	rumble(300, 0.5)
	flash_light(Color8(67, 255, 230), 700)
	if f.is_empty():
		toast("🪽 FLY ANYWHERE! ✕ / Space up · L2 / S down")

func honk() -> void:
	sfx("horn")
	rumble(120, 0.2)
	toast("📯 BEEP BEEP!")

func change_song(d: int) -> void:
	if testing():
		return
	sound.step(d)
	if not sound.playing:
		sound.play()
	settings.music = 1
	settings.track = sound.track
	save()
	toast(("⏭ " if d > 0 else "⏮ ") + sound.track_name())

# Gliding: hands off, a ring course flies itself. Steer or press ✕ and you fly anywhere: ✕ climbs, brake comes down.
func _glide_steer(dt: float, turn: float, forward: float, backward: float) -> void:
	var f: Dictionary = _gliding.f
	var climb := _key("space") > 0 or buttons[0] > 0.4
	if not _gliding.free and (absf(turn) > 0.2 or climb):
		_gliding.free = true
	_gliding.v += ((92.0 if boosting else (54.0 if forward > 0.3 else (24.0 if backward > 0.3 else 38.0))) - _gliding.v) * minf(1, dt * 2)
	speed = _gliding.v
	if absf(turn) > 0.2:
		heading -= turn * dt * 1.5
	elif not _gliding.free:
		var ahead: Dictionary = fun.finale_at(f, car_pos.z - f.z0 + 32)
		heading += turn_toward(heading, atan2(-(ahead.x - car_pos.x), -32)) * minf(1, dt * 1.8)
	var vy := 18.0 if climb else (-18.0 if backward > 0.3 else -3.0)
	if not _gliding.free:
		var u: float = car_pos.z - f.z0
		var sink: float = (fun.finale_at(f, u + 25).y - car_y) / (25.0 / maxf(20, _gliding.v)) if u < f.length - 20 else -16.0
		vy = maxf(-30, minf(-4, sink))
	elif car_y > 6 and world.hit_obstacle(car_pos.x, car_pos.z, 3, car_y - 3):
		vy = 18.0  # lift over roofs rather than sink into them
	if car_y > 600:
		vy = minf(vy, 0)
	car_vy += (vy - car_vy) * minf(1, dt * (3.0 if _gliding.free else 2.0))

func _end_glide() -> void:
	var f: Dictionary = _gliding.f
	var d := INF if f.is_empty() else Vector2(car_pos.x - f.x, car_pos.z - f.z).length()
	_gliding = {}
	airtime = 0
	speed = minf(speed, 26)
	fun.burst(car_pos.x, 1, car_pos.z, "confetti", 90, 15)
	sfx("boom")
	if d < 16:
		fun.add_stunt(1000, "BULLSEYE!")
		flash_light(Color8(60, 255, 40), 900)
	elif d < 45:
		fun.add_stunt(400, "CLOSE ONE!")
	else:
		toast("Touchdown!")

func _walk(dt: float) -> void:
	var move_forward := _key("w", "arrowup") - _key("s", "arrowdown") - axis(1)
	var move_right := _key("d", "arrowright") - _key("a", "arrowleft") + axis(0)
	var length := Vector2(move_forward, move_right).length()
	var running := _key("shift") > 0 or buttons[1] > 0.4
	var start := foot_pos
	if length > 0.1:
		var f := move_forward / maxf(1, length)
		var r := move_right / maxf(1, length)
		var dx := -sin(walk_yaw) * f + cos(walk_yaw) * r
		var dz := -cos(walk_yaw) * f - sin(walk_yaw) * r
		foot_heading += turn_toward(foot_heading, atan2(-dx, -dz)) * minf(1, dt * 12)
		var pace := (16.0 if running else 9.0) * (0.5 if world.water_at(foot_pos.x, foot_pos.z) else 1.0)
		foot_pos = _try_move(foot_pos, dx * pace * dt, dz * pace * dt, 0.7)[0]
		if f > 0.2 and axis(2) == 0 and not _mouse_look:  # the camera eases in behind the walker
			walk_yaw += turn_toward(walk_yaw, foot_heading) * minf(1, dt * 1.5 * f)
	if foot_jump > 0 or foot_vy != 0:
		foot_vy -= 19 * dt
		foot_jump += foot_vy * dt
		if foot_jump < 0:
			foot_jump = 0
			foot_vy = 0
	var swim: bool = not indoors() and world.water_at(foot_pos.x, foot_pos.z)
	if swim != _was_swim:
		_was_swim = swim
		fun.burst(foot_pos.x, 0.4, foot_pos.z, "#cfefff", 22, 6)
		sfx("splash")
		toast("🏊 Swimming! Head for the beach." if swim else "Back on the sand")
	if swim and length > 0.1:
		air.swim_wake(dt)
	avatar.position = Vector3(foot_pos.x, foot_jump - ((1.15 - sin(time * 3) * 0.07) if swim else 0.0), foot_pos.z)
	avatar.rotation.y = foot_heading
	avatar.animate(dt, Vector2(foot_pos.x - start.x, foot_pos.z - start.z).length(), running, foot_jump)

# E / △: get out of the car (or the aircraft), or back in.
func switch_mode() -> void:
	if air.on:
		if air.type == "flycar":
			if car_y > 1.2:
				toast("Land first: press F or □")
				return
			air.stop_flycar()
		else:
			air.leave()
			return
	if not on_foot() and (not _gliding.is_empty() or car_y > 1.5):
		toast("You can't get out up here!")
		return
	if not on_foot() and air.boating:
		toast("You are on the water. Steer to the beach first.")
		return
	if not on_foot():
		avatar.visible = true
		foot_pos = Vector3(car_pos.x + cos(heading) * 4, 0, car_pos.z - sin(heading) * 4)
		if world.hit_obstacle(foot_pos.x, foot_pos.z, 0.5):
			foot_pos = car_pos
		foot_heading = heading
		walk_yaw = heading
		cam_orbit = 0
		speed = 0
		foot_jump = 0
		foot_vy = 0
		cam_mode = cam_mode % 3
		avatar.animate(1, 0, false, 0)
		_update_car_lights(false, false)
		avatar.position = Vector3(foot_pos.x, 0, foot_pos.z)
		avatar.rotation.y = foot_heading
		toast("Exploration mode · walk around your car")
		return
	var craft := air.nearest(foot_pos.x, foot_pos.z)
	if not craft.is_empty():
		var to_craft := Vector2(craft.model.position.x - foot_pos.x, craft.model.position.z - foot_pos.z).length()
		if not has_car() or foot_pos.distance_to(car_pos) > 7 or to_craft < foot_pos.distance_to(car_pos):
			air.board(craft)
			return
	var nearby := fun.traffic_near(5.5)
	if not nearby.is_empty() and (not has_car() or foot_pos.distance_to(car_pos) > 10):
		story.take_car(nearby)
		return
	if not has_car():
		toast("No car yet. Buy one at a Car Store... or take one off the street (the police will not like it).")
		return
	if foot_pos.distance_to(car_pos) > 10:  # your car is brought over
		var ok := false
		for a in [0.0, 1.6, 3.1, 4.7]:
			var x: float = foot_pos.x + cos(foot_heading + a) * 5
			var z: float = foot_pos.z - sin(foot_heading + a) * 5
			if not world.hit_obstacle(x, z, 2.2):
				car_pos = Vector3(x, 0, z)
				ok = true
				break
		if not ok:
			car_pos = foot_pos
		car_y = 0
		car_vy = 0
		on_ground = true
		speed = 0
		heading = foot_heading
		car.position = Vector3(car_pos.x, 0.02, car_pos.z)
		car.rotation = Vector3(0, heading, 0)
		toast("🚗 Your car drove over to you")
	avatar.visible = false
	cam_orbit = 0
	toast("Back behind the wheel!")

func _car_jump() -> void:
	if on_ground and _jump_cooldown <= 0:
		car_vy = car_stats.jump
		on_ground = false
		_jump_cooldown = 0.4
		air_spin = 0
		airtime = 0
		toast("AIRBORNE!")
		rumble(80, 0.14)

func _ramp_or_fly(via_f: bool) -> void:
	if air.on:
		if air.type == "flycar":
			air.assist = not air.assist
			toast("Landing…" if air.assist else "Hover mode")
		return
	if not on_foot() and car_stats.get("fly", false) and _tube.is_empty() and _gliding.is_empty() and not air.boating and on_ground:
		air.start_flycar()
		return
	if not via_f:
		_deploy_ramp()

func _deploy_ramp() -> void:
	if _ramp_cooldown > 0:
		toast("Ramp recharging…")
		return
	if not _tube.is_empty() or not _gliding.is_empty() or car_y > 1 or not on_ground:
		toast("Ramps can only be built on the ground")
		return
	if on_foot():
		toast("Enter your car to deploy a ramp")
		return
	var x := car_pos.x - sin(heading) * 24
	var z := car_pos.z - cos(heading) * 24
	if world.hit_obstacle(x, z, 5):
		toast("Need a clear road for a ramp")
		return
	fun.add_ramp(x, z, heading, {"temporary": true, "len": 16.0, "width": 9.0, "height": 3.0})
	_ramp_cooldown = 5
	toast("🛠 Stunt ramp built!")

# ------------------------------------------------------------------ lights and signals
func toggle_headlights() -> void:
	headlights = not headlights
	_update_car_lights(false, false)
	toast("💡 Headlights on" if headlights else "Headlights off")

func _update_car_lights(braking: bool, reversing: bool) -> void:
	Cars.update_lights(car, car_stats, headlights, braking, reversing)
	if air.head_light:
		air.head_light.visible = headlights

func blink_on() -> bool:
	return signal_side != 0 and fmod(_signal_clock, 0.7) < 0.38

func set_signal(next: int) -> void:
	signal_side = next
	_signal_clock = 0
	_signal_turned = 0
	_signal_heading = heading
	_draw_signals()

func toggle_signal(side: int) -> void:
	_signal_before = signal_side
	set_signal(0 if signal_side == side else side)

func _draw_signals() -> void:
	var on := blink_on()
	var left := on and (signal_side == -1 or signal_side == 2)
	var right := on and (signal_side == 1 or signal_side == 2)
	var lights: Dictionary = car.get_meta("lights")
	for m in lights.left:
		m.visible = left
	for m in lights.right:
		m.visible = right
	hud.signals(left, right, on and signal_side == 2, headlights)

func _update_signals(dt: float, turn: float) -> void:
	var l := _gp(4)
	var r := _gp(5)
	if _first("h"):
		set_signal(0 if signal_side == 2 else 2)
	elif (l and buttons[5] > 0.5) or (r and buttons[4] > 0.5):  # L1 + R1 together: hazard lights
		if not (l and r):
			signal_side = _signal_before
		set_signal(0 if signal_side == 2 else 2)
	elif not on_foot():
		if l or _first("z"):
			toggle_signal(-1)
		if (r and not air.on) or _first("x"):
			toggle_signal(1)
	if signal_side != 0:
		_signal_clock += dt
		# cancel by itself once the turn is finished and the wheel is straight again
		if absi(signal_side) == 1:
			_signal_turned += (heading - _signal_heading) * (1.0 if signal_side == -1 else -1.0)
			_signal_heading = heading
			if _signal_turned > 1.1 and absf(turn) < 0.2:
				set_signal(0)
				return
	_draw_signals()

# The controller's light bar.
func _update_light() -> void:
	if pad < 0 or not Input.has_joy_light(pad):
		return
	var c := Color.BLACK
	var ticks := Time.get_ticks_msec()
	if settings.light == "off":
		c = Color.BLACK
	elif ticks < _flash_end:
		c = _flash
	elif signal_side != 0 and started and not paused:
		c = Color8(255, 110, 0) if blink_on() else Color8(12, 5, 0)
	elif settings.light == "fixed":
		c = Color(settings.color)
	elif not started:
		c = [Color8(255, 0, 0), Color8(255, 110, 0), Color8(0, 255, 0), Color8(180, 0, 255), Color8(0, 80, 255)][int(ticks / 900.0) % 5]
	elif paused:
		c = Color8(40, 32, 0)
	elif boosting:
		c = Color8(255, 60, 0)
	elif not on_foot() and not on_ground:
		c = Color.WHITE
	elif on_foot():
		c = Color8(200, 0, 255)
	elif speed < 0:
		c = Color.RED
	else:  # driving: green when slow, turning yellow as speed builds
		var fast := roundf(minf(1, speed / 42) * 10) / 10
		c = Color8(int(255 * fast), int(255 - 95 * fast), 0)
	if not c.is_equal_approx(_light):
		_light = c
		Input.set_joy_light(pad, c)

# Wheels spin and steer, and the steering wheel and speed screen inside follow.
func _update_car_visuals(dt: float) -> void:
	if not car.visible or dt <= 0:
		return
	var dh := turn_toward(_prev_heading, heading)
	_prev_heading = heading
	_steer += (clampf(dh / dt * 0.2, -0.5, 0.5) - _steer) * minf(1, dt * 10)
	for w in car.get_meta("wheels"):
		if w.front:
			w.steer.rotation.y = _steer
		w.spin.rotation.x += (-1.0 if w.side > 0 else 1.0) * speed * dt / w.rad
	if car.has_meta("inside"):
		var ins: Node3D = car.get_meta("inside")
		if ins.visible:
			car.get_meta("swheel").rotation.z = -_steer * 3.2
			_screen_t -= dt
			if _screen_t <= 0:
				_screen_t = 0.12
				car.get_meta("screen").text = "%d MPH" % roundi(absf(speed) * 2.23694)

# ------------------------------------------------------------------ camera
# If a building is between you and the camera, bring the camera in front of it.
func _clear_view(p: Vector3, eye: Vector3, ty: float) -> Vector3:
	var s := 0.15
	while s <= 1.001:
		var x := p.x + (eye.x - p.x) * s
		var z := p.z + (eye.z - p.z) * s
		var y := ty + (eye.y - ty) * s
		if world.view_blocked(x, z, y):
			var k := maxf(0.12, s - 0.1)
			eye.x = p.x + (eye.x - p.x) * k
			eye.z = p.z + (eye.z - p.z) * k
			return eye
		s += 0.085
	return eye

func _update_camera(dt: float) -> void:
	var foot := on_foot()
	var p := foot_pos if foot else car_pos
	var room := indoors()
	var distances: Array = [7.0, 16.0, 4.0] if room else ([7.5, 26.0, 4.6] if foot else [14.0, 32.0, 1.25])
	var heights: Array = [4.6, 12.0, 3.2] if room else ([4.2, 22.0, 2.9] if foot else [7.1, 26.0, 2.2])
	var look_x := axis(2)
	var look_y := axis(3)
	if look_x != 0 or look_y != 0:
		cam_orbit -= look_x * dt * 2.8
		cam_pitch = clampf(cam_pitch + look_y * dt * 1.6, -0.8, 1.0)
		look_idle = 0
	elif _mouse_look:
		look_idle = 0
	else:
		look_idle += dt
	# swing back behind the player a moment after letting go, but only while moving
	var moving: bool = (Vector2(axis(0), axis(1)).length() > 0.1 or _key("w", "a") > 0 or _key("s", "d") > 0) if foot else absf(speed) > 3
	cam_orbit = atan2(sin(cam_orbit), cos(cam_orbit))
	if foot:
		walk_yaw += cam_orbit
		cam_orbit = 0
	var angle := walk_yaw if foot else heading
	if look_idle > 1.6 and moving:
		var keep := maxf(0, 1 - 2.2 * dt)
		cam_orbit *= keep
		cam_pitch *= keep
	var inside: bool = cam_mode == 3 and not foot and not air.on and not indoors() and car.visible and car.has_meta("inside")
	if car.has_meta("inside"):
		car.get_meta("inside").visible = inside
	if inside:  # from the driver's seat
		var cab: Node3D = car.get_meta("inside").get_parent()
		var eye_local := Vector3(-0.5, 0.17, 0.25)
		var yaw := cam_orbit * 1.4
		var target := Vector3(-sin(yaw) * 30, -1 - cam_pitch * 22, -cos(yaw) * 30) + eye_local
		camera.position = cab.global_transform * eye_local
		camera.look_at(cab.global_transform * target)
		return
	var mode := mini(cam_mode, 2)
	var big: bool = air.on and air.type != "flycar"
	var back: float = distances[mode] * cam_zoom * (1.8 if big else 1.0)
	var height: float = maxf(1.6, heights[mode] * cam_zoom * (1 + cam_pitch * 0.75) * (1.6 if big else 1.0))
	var a := angle + cam_orbit
	var lift := foot_jump if foot else car_y
	var eye := Vector3(p.x + sin(a) * back, p.y + height + lift, p.z + cos(a) * back)
	if cam_mode == 2 and not foot:
		eye = Vector3(p.x - sin(a) * 3, car_y + 2.4 + cam_pitch * 1.3, p.z - cos(a) * 3)
	if cam_mode >= 2 and big and air.model:  # from the pilot's seat
		var pl: bool = air.type == "plane"
		var seat := Vector3(-0.45 if pl else -0.65, (3.35 if pl else 1.85) + 0.95, (-1.0 if pl else -3.1) - 0.05)
		camera.position = air.model.global_transform * seat
		camera.look_at(air.model.global_transform * Vector3(0, 3.0, -80))
		return
	eye = interiors.inside(eye) if room else _clear_view(p, eye, (foot_jump if foot else car_y) + 2)
	camera.position = camera.position.lerp(eye, minf(1, dt * 6))
	var aim := Vector3(p.x, p.y + 2.0 + lift, p.z)
	if camera.position.distance_to(aim) > 0.1:
		camera.look_at(aim)

# ------------------------------------------------------------------ map pin, route and magnet field
func _make_nav() -> void:
	var img := Image.create(64, 128, true, Image.FORMAT_RGBA8)
	var chevron := PackedVector2Array([Vector2(32, 8), Vector2(60, 64), Vector2(46, 64), Vector2(32, 36), Vector2(18, 64), Vector2(4, 64)])
	for x in 64:
		for y in 128:
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), chevron):
				img.set_pixel(x, y, Color8(70, 170, 255, 242))
	img.generate_mipmaps()
	var mat := L.basic(Color.WHITE, 0.92, false, true, false, false)
	mat.albedo_texture = ImageTexture.create_from_image(img)
	_nav_group = Node3D.new()
	_nav_ribbon = L.node(L.quad(5, 1), mat)
	_nav_ribbon.rotation.x = -PI / 2
	_nav_group.add_child(_nav_ribbon)
	_nav_group.visible = false
	add_child(_nav_group)
	_nav_beam = L.node(L.cyl(2.6, 2.6, 500, 12, true), L.basic("#3da2ff", 0.28, true, true, false, false))
	_nav_beam.visible = false
	add_child(_nav_beam)
	_mag_ring = L.node(L.ring(0.96, 1, 64), L.basic("#43ffe6", 0.25, true, true, false, false))
	_mag_ring.rotation.x = -PI / 2
	_mag_ring.visible = false
	add_child(_mag_ring)
	for n in [_nav_ribbon, _nav_beam, _mag_ring]:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func set_pin(x: float, z: float, quiet := false) -> void:
	nav_pin = Vector2(roundf(x), roundf(z))
	_nav_beam.position = Vector3(nav_pin.x, 250, nav_pin.y)
	if not quiet:
		toast("📍 Pin dropped: follow the blue line")
	_nav_hud_t = 0

func clear_pin(arrived := false, quiet := false) -> void:
	nav_pin = null
	_nav_group.visible = false
	_nav_beam.visible = false
	hud.pin("")
	if arrived:
		sfx("ring")
		toast("📍 You arrived!")
	elif not quiet:
		toast("📍 Pin removed")

func _update_nav(dt: float) -> void:
	var p := player_pos()
	var reach := 32.0 if on_foot() else 58.0
	if magnet_on and not indoors():
		_mag_ring.visible = true
		_mag_ring.position = Vector3(p.x, 0.3, p.z)
		_mag_ring.scale = Vector3.ONE * reach * (1 + 0.03 * sin(time * 5))
		_mag_ring.material_override.albedo_color.a = 0.55 if magnet_near else 0.2
		if magnet_near:
			_magnet_t -= dt
			if _magnet_t <= 0:
				_magnet_t = 0.3
				rumble(40, 0.09)
	else:
		_mag_ring.visible = false
	magnet_near = false
	if indoors():  # no route arrows indoors
		_nav_group.visible = false
		_nav_beam.visible = false
		hud.pin("")
		_nav_hud_t = 0
		return
	if nav_pin == null:
		return
	var dx: float = nav_pin.x - p.x
	var dz: float = nav_pin.y - p.z
	var dist := Vector2(dx, dz).length()
	if dist < 16:
		clear_pin(true)
		return
	var length := minf(dist - 8, 700)
	_nav_group.visible = length > 6
	_nav_beam.visible = true
	_nav_group.position = Vector3(p.x, 0.4, p.z)
	_nav_group.rotation.y = atan2(-dx, -dz)
	_nav_ribbon.scale.y = maxf(1, length)
	_nav_ribbon.position.z = -length / 2
	var mat: StandardMaterial3D = _nav_ribbon.material_override
	mat.uv1_scale.y = length / 16
	mat.uv1_offset.y = fmod(mat.uv1_offset.y + dt * 0.9, 1.0)
	_nav_hud_t -= dt
	if _nav_hud_t <= 0:
		_nav_hud_t = 0.25
		hud.pin("📍 " + ("%d m" % roundi(dist) if dist < 1000 else "%.1f km" % (dist / 1000)))

# ------------------------------------------------------------------ automatic tests
func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(arg("shots").path_join(shot_name + ".png"))

func _tap(key: String) -> void:
	pressed[key] = true
	await get_tree().process_frame
	await get_tree().process_frame

func _run_test() -> void:
	var shots := arg("shots") != ""
	var report := {"version": version, "cars": Cars.CARS.size(), "gpu": RenderingServer.get_video_adapter_name(), "buildings": world.buildings.size()}
	await _wait(2.0)
	if shots:
		await _shot("1-title")
	start_game()
	await _wait(0.5)
	var start := car_pos
	keys.w = true
	await _wait(2.0)
	report.drove = snappedf(start.distance_to(car_pos), 0.1)
	if shots:
		await _shot("2-drive")
		report.fps = Engine.get_frames_per_second()
	keys.w = false
	await _wait(1.0)
	await _tap("space")
	await _wait(0.2)
	report.jumped = car_y > 0.3
	await _wait(1.2)
	car_pos = Vector3(0, 0, 26)  # back on clear road: coasting may end up on a ramp
	car_y = 0
	car_vy = 0
	on_ground = true
	on_ramp = null
	heading = 0
	speed = 0
	await _wait(0.3)
	await _tap("r")
	report.ramps = fun.ramps.size()
	await _tap("e")
	report.walking = on_foot()
	var from := foot_pos
	keys.s = true
	await _wait(1.0)
	keys.s = false
	report.walked = snappedf(from.distance_to(foot_pos), 0.1)
	if shots:
		await _shot("3-walk")
	await _tap("e")
	report.back_in_car = not on_foot()
	cam_mode = 3
	await _wait(0.6)
	if shots:
		await _shot("4-inside")
	cam_mode = 0
	await _tap("p")
	report.paused = paused
	if shots:
		await _shot("5-pause")
	toggle_pause()
	await _wait(0.3)
	if shots:
		atmosphere.tod = 21.5
		await _wait(2.5)
		await _shot("6-night")
		atmosphere.tod = 18.2
		await _wait(2.0)
		await _shot("7-sunset")
		atmosphere.tod = 11.0
		hud.toggle_map(true)
		await _wait(0.6)
		await _shot("8-map")
		hud.toggle_map(false)
	await _test_rooms(report, shots)
	if arg("server") != "":
		await _test_online(report, shots)
	# a flight in the parked helicopter
	await _tap("e")
	foot_pos = Vector3(57, 0, -60)
	await _wait(0.3)
	await _tap("e")
	report.boarded = air.on and air.type == "heli"
	keys.space = true
	await _wait(2.5)
	keys.space = false
	report.flew = snappedf(car_y, 0.1)
	if shots:
		await _shot("9-heli")
	for c in Cars.CARS:  # every car must build
		apply_car(c)
		await get_tree().process_frame
	report.chunks = world.chunks.size()
	await _test_story(report, shots)
	await _test_arena(report, shots)
	await _test_social(report, shots)
	await _test_extras(report, shots)
	await _test_rockets(report, shots)
	report.steam = Boot.steam()
	report.updater = updater != null
	report.ok = report.rockets and report.extras and report.get("online", true) and report.get("social", true) and report.arena and report.story and report.rooms and report.drove > 5 and report.jumped and report.walking and report.walked > 2 and report.back_in_car and report.paused and report.boarded and report.flew > 5 and report.cars == 25 and report.chunks > 0
	var out := arg("smoke") if arg("smoke") != "" else arg("shots").path_join("report.json")
	FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	get_tree().quit(0 if report.ok else 1)

# Walk into the car store and the Mission Office, talk, shop and come back out.
func _test_rooms(report: Dictionary, shots: bool) -> void:
	await _tap("e")
	for kind in ["cars", "missions"]:
		var b: Dictionary = world.buildings.filter(func(x: Dictionary) -> bool: return x.type == kind)[0]
		foot_pos = Vector3(b.door.x + b.nx * 1.2, 0, b.door.y + b.nz * 1.2)
		await _wait(1.5)
		report[kind + "_inside"] = interiors.active
		if shots:
			await _shot("10-" + kind)
		foot_pos = Vector3(Interiors.IX, 0, Interiors.IZ - 0.8)  # up to the counter
		await _wait(0.4)
		await _tap("e")
		report[kind + "_talk"] = interiors.talking
		if shots:
			await _shot("11-" + kind + "-talk")
		await _tap("1")
		if kind == "cars":
			report.garage = garage.open
			var before := points
			points = 100000
			var leaf := Cars.find("leaf")
			garage._buy_pressed(leaf)
			garage._buy_pressed(leaf)
			report.bought = current == "leaf" and points == 100000 - int(leaf.price)
			await _wait(0.4)
			if shots:
				await _shot("12-garage")
			garage._sell_pressed(leaf)
			garage._sell_pressed(leaf)
			report.sold = current == "starter" and "leaf" not in owned
			points = before
			garage.hide_garage()
			await _wait(0.2)
		else:
			report.mission = not interiors.mission.is_empty()
			interiors.close_talk()
		foot_pos = Vector3(Interiors.IX, 0, Interiors.IZ + interiors.rd / 2 - 1.0)  # out through the door
		await _wait(1.2)
		report[kind + "_left"] = not interiors.active
	await _tap("e")
	report.rooms = report.cars_inside and report.cars_talk and report.garage and report.bought and report.sold and report.cars_left and report.missions_inside and report.missions_talk and report.mission and report.missions_left

# Stand at the counter of the story building of this kind and pick the first line.
func _visit(kind: String, shots := "") -> void:
	var b: Dictionary = story._nearest_of(kind)
	foot_pos = Vector3(b.door.x + b.nx * 1.2, 0, b.door.y + b.nz * 1.2)
	await _wait(1.3)
	foot_pos = Vector3(Interiors.IX, 0, Interiors.IZ - 0.8)
	await _wait(0.3)
	await _tap("e")
	if shots != "":
		await _wait(0.3)
		await _shot(shots)
	await _tap("1")

func _walk_out() -> void:
	interiors.close_talk()
	foot_pos = Vector3(Interiors.IX, 0, Interiors.IZ + interiors.rd / 2 - 1.0)
	await _wait(1.2)

# Play the opening of the story: on foot, the first talks, buying a car, the police and a race.
func _test_story(report: Dictionary, shots: bool) -> void:
	set_game_mode("story", true)
	await _wait(0.5)
	if shots:
		await _shot("20-story-title")
	start_game()
	await _wait(1.5)
	var steps := {"start": on_foot() and not car.visible and points == 0}
	if shots:
		await _shot("21-story-start")
	await _visit("cafe", "22-story-talk" if shots else "")
	steps.cafe = story.data.chapter == 2 and points >= 500
	await _walk_out()
	await _visit("missions")
	steps.missions = story.data.chapter == 3
	await _walk_out()
	var radio: Dictionary = story._nearest_of("radio")
	foot_pos = Vector3(radio.door.x + radio.nx * 1.2, 0, radio.door.y + radio.nz * 1.2)
	await _wait(1.3)
	steps.radio = story.data.chapter == 4 and points >= 2000
	report.cash_after_radio = [story.data.chapter, points]
	await _walk_out()
	await _visit("cars")
	var cash := points
	garage._buy_pressed(Cars.find("starter"))
	garage._buy_pressed(Cars.find("starter"))
	garage.hide_garage()
	await _wait(0.5)
	steps.bought = story.data.hasCar and car.visible and points == cash - 500 and story.data.chapter == 5
	await _walk_out()
	await _tap("e")
	await _wait(0.3)
	steps.drive = not on_foot()
	story.air(1.2, 0)
	await _wait(3.6)
	steps.wanted = story.data.chapter == 6 and story.wanted == 2 and story.cops.size() == 2
	for i in 60:  # sit still: the police arrive and get out
		await _wait(0.1)
		if story.cops.any(func(c: Dictionary) -> bool: return c.officer != null):
			break
	steps.officer = story.cops.any(func(c: Dictionary) -> bool: return c.officer != null)
	if shots:
		await _shot("23-story-police")
	for i in 120:
		await _wait(0.1)
		if story.wanted == 0:
			break
	steps.busted = story.wanted == 0 and story.cops.is_empty()
	story.data.chapter = 10
	car_pos = Vector3(0, 0, 40)
	car.visible = true
	if on_foot():
		avatar.visible = false
	await _wait(1.0)
	steps.countdown = story.race != null
	await _wait(3.0)
	steps.race = story.race != null and story.race.state == "run" and story.race.vp >= 1 and story.race.vz < 30
	if shots:
		await _shot("24-story-race")
	await _tap("e")  # getting out loses the race
	await _wait(0.3)
	steps.forfeit = story.race == null
	foot_pos = fun.npcs[0].node.position + Vector3(2, 0, 0)
	car_pos = Vector3(500, 0, 500)
	await _tap("e")
	steps.took_car = not on_foot() and story.wanted == 2
	set_game_mode("free")
	await _wait(0.3)
	steps.free = not started and story.cops.is_empty() and owned == ["starter"]
	report.story_steps = steps
	report.story = not steps.values().has(false)

# The PIN lock, a fight in the Danger Zone, then violence out in the street.
func _test_arena(report: Dictionary, shots: bool) -> void:
	start_game()
	await _wait(0.3)
	var steps := {}
	arena.open_pin()
	for k in "11111":
		arena.typed(k)
	steps.wrong_pin = arena.pin_open and not arena.unlocked and not arena.violence
	if shots:
		await _wait(0.2)
		await _shot("30-pin")
	for k in "74636":
		arena.typed(k)
	await _wait(0.6)
	steps.entered = arena.unlocked and arena.on and interiors.active
	await _wait(5.0)
	steps.wave = arena.wave == 1 and arena._alive().size() > 0
	arena.set_weapon(1)
	arena.hp = 100000
	keys.f = true
	for i in 100:
		await _wait(0.1)
		if arena.kills > 0:
			break
		var e: Array = arena._alive()
		if not e.is_empty():
			walk_yaw = atan2(-(e[0].x - foot_pos.x), -(e[0].z - foot_pos.z))
	if shots:
		await _shot("31-arena")
	keys.f = false
	steps.kill = arena.kills > 0 and arena._ammo[1].mag < 30
	arena.hp = 100
	walk_yaw = 0
	foot_pos = Vector3(Interiors.IX, 0, Interiors.IZ + interiors.rd / 2 - 1.0)
	await _wait(1.3)
	steps.left = not arena.on and not interiors.active and interiors.rw == 40.0
	arena.set_violence(true)
	arena.hp = 100000
	foot_pos = Vector3(0, 0, 30)
	walk_yaw = 0
	avatar.visible = true
	car_pos = Vector3(8, 0, 30)
	car.position = Vector3(8, 0.02, 30)
	await _wait(0.5)
	steps.walkers = atmosphere.walkers.size() > 0
	var w: Dictionary = atmosphere.walkers[0]
	w.merge({"x": 0.0, "z": 20.0, "ok": true, "v": 0.0, "dead": null, "hp": 40.0}, true)
	w.m.visible = true
	w.m.position = Vector3(0, 0, 20)
	arena.set_weapon(0)
	await _wait(0.1)
	await _tap("f")
	await _wait(0.4)
	await _tap("f")
	steps.shot = w.dead != null and story.wanted >= 1
	if shots:
		await _wait(0.2)
		await _shot("32-violence")
	await _wait(0.4)
	arena.set_weapon(4)
	await _tap("f")
	await _wait(2.3)
	steps.grenade = arena._ammo[4].mag == 0 or arena.reload > 0
	story.clear_cops()
	story.wanted = 0
	await _tap("e")
	var v: Dictionary = atmosphere.walkers[1]
	car_pos = Vector3(0, 0, 40)
	car_y = 0
	heading = 0
	speed = 30
	v.merge({"x": 0.0, "z": 30.0, "ok": true, "v": 0.0, "dead": null, "hp": 40.0}, true)
	v.m.visible = true
	keys.w = true
	await _wait(0.8)
	keys.w = false
	steps.run_over = v.dead != null
	arena.hp = 100
	arena.set_violence(false)
	story.clear_cops()
	story.wanted = 0
	report.arena_steps = steps
	report.arena = not steps.values().has(false)

# Rocket boosters: V, the recharge, and tapping boost twice.
func _test_rockets(report: Dictionary, shots: bool) -> void:
	start_game(true)
	await _wait(0.3)
	if on_foot():
		switch_mode()
	if on_foot():
		car_pos = foot_pos
		switch_mode()
	car_pos = Vector3(0, 0, 60)
	car_y = 0
	heading = 0
	speed = 0
	rockets.cool = 0
	var steps := {}
	keys.w = true
	await _wait(0.3)
	await _tap("v")
	await _wait(0.8)
	steps.fired = rockets.firing() and rockets._flames[0].visible and speed > car_stats.boost
	if shots:
		await _shot("39-rockets")
	keys.w = false
	await _wait(2.2)
	steps.burnt_out = not rockets.firing() and not rockets._flames[0].visible and rockets.cool > 0
	await _tap("v")
	await _wait(0.1)
	steps.recharging = not rockets.firing()
	rockets.cool = 0
	await _tap("shift")
	await _wait(0.6)
	steps.single_tap = not rockets.firing()
	await _tap("shift")
	await _wait(0.1)
	await _tap("shift")
	await _wait(0.1)
	steps.double_tap = rockets.firing()
	rockets.stop()
	speed = 0
	report.rockets_steps = steps
	report.rockets = not steps.values().has(false)

# The Controller panel and the intro video.
func _test_extras(report: Dictionary, shots: bool) -> void:
	var steps := {}
	var before: Dictionary = settings.duplicate()
	open_controller()
	await _wait(0.6)
	steps.panel = social.panel == "pad" and controller._lists.size() == 5 and controller._speaker.item_count > 0
	controller.choose("gfx", "low")
	await _wait(0.5)
	steps.low = atmosphere.level_name() == "low"
	controller.choose("magnet", 0)
	steps.magnet = not magnet_on
	if shots:
		await _shot("37-controller")
	social.close()
	steps.closed = not social.busy()
	settings.merge(before, true)
	magnet_on = settings.magnet == 1
	story.play_intro()
	await _wait(3.0)
	steps.video = story.intro_open and story.intro_position() > 1.0
	if shots:
		await _shot("38-intro")
	story.close_intro()
	await _wait(0.3)
	steps.video_closed = not story.intro_open
	report.extras_steps = steps
	report.extras = not steps.values().has(false)

# Chat and the ideas box, against stand-in servers on this computer.
func _test_social(report: Dictionary, shots: bool) -> void:
	if arg("chat") == "":
		return
	var steps := {}
	open_chat()
	social.sign_in("tester", "wrong-on-purpose", false)
	await _wait(1.5)
	steps.refused = social.state == "out" and social.token == ""
	social.sign_in("tester", "local-test-only", false)
	await _wait(2.5)
	steps.signed_in = social.state == "ready" and social.messages.size() == 2 and social._pass_in.text == ""
	if shots:
		await _shot("33-chat-signin")
	social.close()
	steps.closed = not social.busy()
	await _wait(0.3)
	await _tap("t")
	await _wait(0.3)
	steps.window = social.open
	social._say_in.text = "vroom"
	social.send_message()
	await _wait(1.0)
	steps.sent = social.messages.size() == 3 and social._say_in.text == ""
	if shots:
		await _shot("34-chat")
	social.close()
	await _wait(9.0)
	steps.feed = social.messages.size() == 4 and social._feed.get_child_count() > 0
	if shots:
		await _shot("35-chat-feed")
	open_chat()
	social.sign_out()
	steps.signed_out = social.state == "out" and social.token == "" and social.messages.is_empty()
	social.close()
	if arg("server") != "":
		open_ideas()
		await _wait(0.2)
		social._idea_text.text = "a test   idea\nfrom the exe"
		social.send_idea()
		await _wait(2.0)
		steps.idea = social.ideas.size() == 1 and social.ideas[0].sent and social._idea_msg.text.begins_with("✔")
		if shots:
			await _shot("36-idea")
		social.close()
	report.social_steps = steps
	report.social = not steps.values().has(false)

# Join a server on this computer, check the other player there appears, then switch off.
func _test_online(report: Dictionary, shots: bool) -> void:
	car_pos = Vector3(0, 0, 26)
	heading = 0
	online.set_on(true)
	for i in 100:
		await _wait(0.1)
		if not online.remote.is_empty():
			break
	await _wait(1.0)
	report.joined = online.token != ""
	report.friends = online.remote.size()
	report.seen = online.remote.values().map(func(p: Dictionary) -> String: return "%s %s %s" % [p.name, Online.what(p.tg), p.mesh != null])
	if shots:
		await _shot("13-online")
		open_online()
		await _wait(0.4)
		await _shot("14-online-panel")
		online.hide_panel()
	online.set_on(false)
	await _wait(0.5)
	report.online = report.joined and report.friends > 0 and online.token == "" and online.remote.is_empty()
