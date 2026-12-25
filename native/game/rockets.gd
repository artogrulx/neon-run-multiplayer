extends Node3D
# Rocket boosters: press V, or tap boost twice. 2.5 seconds of thrust, then they recharge. Same as the web game.

const L = preload("res://game/lib.gd")

const BURN := 2.5
const RECHARGE := 10.0

var g
var on := 0.0    # seconds of thrust left
var cool := 0.0  # seconds until they are ready again
var _tap := -9.0
var _flames: Array[Node3D] = []

# Two flames on the back of your car.
func setup(car: Node3D) -> void:
	for x in [-0.8, 0.8]:
		var nozzle := Node3D.new()
		for f in [[0.34, 2.6, "#ff7a2a"], [0.17, 1.5, "#fff2a8"]]:
			var cone := L.node(L.cyl(0.0, f[0], f[1], 10), L.basic(f[2], 0.85, true), Vector3(0, 0, f[1] / 2.0))
			cone.rotation.x = PI / 2
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nozzle.add_child(cone)
		nozzle.position = Vector3(x, 0.8, 3.7)
		nozzle.visible = false
		car.add_child(nozzle)
		_flames.append(nozzle)

func firing() -> bool:
	return on > 0

func gauge() -> String:
	if on > 0:
		return "FIRING"
	return "%ds" % ceili(cool) if cool > 0 else "READY · V"

func stop() -> void:
	on = 0.0
	for f in _flames:
		f.visible = false

func step(dt: float) -> void:
	var fire: bool = g.pressed.has("v")
	if g.pressed.has("shift") or g.button_pressed.has(1):  # fresh presses: tap boost twice
		var now := Time.get_ticks_msec() / 1000.0
		if now - _tap < 0.35:
			fire = true
		_tap = now
	var can: bool = not g.on_foot() and not g.air.on and g._tube.is_empty() and not g.gliding()
	if fire and can:
		if cool <= 0:
			on = BURN
			cool = BURN + RECHARGE
			g.sfx("launch")
			g.rumble(350, 0.5)
			g.flash_light(Color8(255, 120, 0), 600)
			g.toast("🚀 ROCKETS!")
		elif on <= 0:
			g.toast("🚀 Rockets recharging: %ds" % ceili(cool))
	cool = maxf(0, cool - dt)
	on = maxf(0, on - dt) if can else 0.0
	for f in _flames:
		f.visible = on > 0
		if on > 0:
			f.scale = Vector3(1, 1, 0.75 + randf() * 0.6)
