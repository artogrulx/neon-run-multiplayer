extends RefCounted
# People: real proportions, face, hair, clothes and jointed limbs. The same shapes and walk as the web game.
# A person is built in metres (1.78 m) and scaled up to the game's world. Faces -Z.

const L = preload("res://game/lib.gd")

const SHIRTS := ["#e26d5c", "#5c9ee2", "#e2c35c", "#7fcf8a", "#b07fd6", "#ef8fb3", "#4fb8c9", "#d98c3f"]
const HAIRS := ["#2b1b12", "#5a3a22", "#c9a24a", "#1b1b1b", "#8a3a2a", "#d6d6d6"]
const SKINS := ["#f1c6a0", "#e3ad8c", "#c68863", "#8d5a3b", "#f5d5b8"]
const NAMES := ["Mia", "Leo", "Zoe", "Max", "Ava", "Sam", "Ivy", "Kai", "Nia", "Rex", "Lia", "Tom", "Eva", "Ben", "Joy", "Dan", "Uma", "Ray", "Pia", "Gus", "Ola", "Hal", "Fay", "Ned"]

static func _fab(c: String, keep: bool) -> Color:
	if keep:
		return Color(c)
	var a := Color(c).srgb_to_linear().lerp(Color("#7d7d7a").srgb_to_linear(), 0.4)
	return Color(a.r * 0.88, a.g * 0.88, a.b * 0.88).linear_to_srgb()

static func _cap(r: float, sg: int, sh: int, theta: float) -> ArrayMesh:
	var key := "cap%.3f|%d|%.3f" % [r, sg, theta]
	if not L._cache.has(key):
		var pos := PackedVector3Array()
		var idx := PackedInt32Array()
		for j in sh + 1:
			var t := theta * j / sh
			for i in sg + 1:
				var p := TAU * i / sg
				pos.append(Vector3(-r * cos(p) * sin(t), r * cos(t), r * sin(p) * sin(t)))
		for j in sh:
			for i in sg:
				var a := j * (sg + 1) + i + 1
				var b := j * (sg + 1) + i
				var c := (j + 1) * (sg + 1) + i
				var d := (j + 1) * (sg + 1) + i + 1
				idx.append_array([a, b, d, b, c, d])
		L._cache[key] = L.tris(pos, idx)
	return L._cache[key]

static func build_human(o: Dictionary) -> Dictionary:
	var detail: int = o.get("detail", 2)
	var sg: int = [8, 12, 18][detail]
	var sh: int = maxi(5, roundi(sg * 0.7))
	var f: int = 1 if o.get("female", false) else 0
	var keep: bool = o.get("cop", false) or o.get("raw", false)
	var skin: String = o.skin
	var skin_m := L.mat(skin, 0, 0.7)
	var shirt_m := L.mat(_fab(o.shirt, keep), 0.02, 0.9)
	var pants_m := L.mat(_fab(o.pants, keep), 0.02, 0.92)
	var hair_m := L.mat(o.hair, 0.1, 0.5)
	var shoe_m := L.mat(o.get("shoe", "#2b2b30"), 0.05, 0.6)
	var sole_m := L.mat(o.get("sole", "#e6e9ec"), 0, 0.8)
	var black := L.mat("#0e1118", 0.1, 0.7)
	var white := L.mat("#f4f4f4", 0, 0.4)
	var iris := L.mat(["#3b2a1a", "#2d4a6b", "#3f5d3a", "#4a3b2a"][randi() % 4], 0, 0.3)
	var lip := L.mat("#a8584f", 0, 0.6)
	var root := Node3D.new()
	var S := func(parent: Node3D, r: float, m: Material, sx: float, sy: float, sz: float, x: float, y: float, z: float) -> MeshInstance3D:
		var a := L.node(L.sphere(r, sg, sh), m, Vector3(x, y, z))
		a.scale = Vector3(sx, sy, sz)
		parent.add_child(a)
		return a
	var Sf := func(parent: Node3D, r: float, m: Material, sx: float, sy: float, sz: float, x: float, y: float, z: float) -> void:
		var a := L.node(L.sphere(r, 10, 6), m, Vector3(x, y, z))
		a.scale = Vector3(sx, sy, sz)
		parent.add_child(a)
	var C := func(parent: Node3D, r: float, length: float, m: Material, x: float, y: float, z: float, sx := 1.0, sz := 1.0) -> MeshInstance3D:
		var a := L.node(L.capsule(r, length, sg, maxi(2, sg >> 2)), m, Vector3(x, y, z))
		a.scale = Vector3(sx, 1, sz)
		parent.add_child(a)
		return a
	var J := func(parent: Node3D, x: float, y: float, z: float) -> Node3D:
		var j := Node3D.new()
		j.position = Vector3(x, y, z)
		j.rotation_order = EULER_ORDER_XYZ
		parent.add_child(j)
		return j
	var B := func(parent: Node3D, w: float, h: float, d: float, m: Material, x: float, y: float, z: float) -> MeshInstance3D:
		var a := L.box(w, h, d, m, x, y, z)
		parent.add_child(a)
		return a
	var body: Node3D = J.call(root, 0, 0, 0)
	S.call(body, 0.16, pants_m, 1.1 + f * 0.14, 0.78, 0.74, 0, 0.97, 0)
	B.call(body, 0.34, 0.035, 0.2, black, 0, 1.03, 0)
	var chest: Node3D = J.call(body, 0, 1.04, 0)
	C.call(chest, 0.16, 0.26, shirt_m, 0, 0.27, 0, 1.2 - f * 0.1, 0.72)
	S.call(chest, 0.062, shirt_m, 1, 1, 1, -0.19 + f * 0.02, 0.5, 0)
	S.call(chest, 0.062, shirt_m, 1, 1, 1, 0.19 - f * 0.02, 0.5, 0)
	C.call(chest, 0.052, 0.07, skin_m, 0, 0.5, 0)
	B.call(chest, 0.12, 0.03, 0.07, shirt_m, 0, 0.52, -0.035)
	if o.has("trim"):
		B.call(chest, 0.02, 0.46, 0.012, L.mat(o.trim, 0.1, 0.45, 1.1), 0, 0.3, -0.115)
	if o.has("pack"):
		B.call(chest, 0.3, 0.34, 0.14, L.mat(o.pack, 0, 0.7), 0, 0.3, 0.17)
		B.call(chest, 0.2, 0.05, 0.02, L.mat("#43ffe6", 0.2, 0.5, 1), 0, 0.4, 0.245)
	if o.get("cop", false):
		B.call(chest, 0.34, 0.4, 0.24, L.mat("#0f1c44", 0.1, 0.7), 0, 0.28, 0)
		B.call(chest, 0.05, 0.07, 0.012, L.mat("#e8c55a", 0.5, 0.4, 0.3), 0.1, 0.4, -0.126)
		B.call(chest, 0.06, 0.1, 0.04, black, -0.12, 0.12, -0.13)
	var head: Node3D = J.call(chest, 0, 0.56, 0)
	S.call(head, 0.105, skin_m, 0.9, 1.12, 1.0, 0, 0.12, 0)
	S.call(head, 0.075, skin_m, 1, 0.8, 0.95, 0, 0.035, -0.02)
	S.call(head, 0.022, skin_m, 0.5, 1, 0.8, -0.095, 0.12, 0)
	S.call(head, 0.022, skin_m, 0.5, 1, 0.8, 0.095, 0.12, 0)
	var style: String = o.get("hair_style", "short")
	if o.get("face", detail >= 2):
		var dark := L.mat("#2a1a16", 0, 0.5)
		var mouth_m := L.mat("#5e2a27", 0, 0.6)
		var sk := Color(skin).srgb_to_linear()
		var lip_to := Color("#b0524f" if f else "#8f4a43").srgb_to_linear()
		var lip_m := L.mat(sk.lerp(lip_to, 0.45).linear_to_srgb(), 0, 0.6)
		var pupil := L.mat("#0a0a0c", 0, 0.3)
		var socket := L.mat(Color(sk.r * 0.8, sk.g * 0.8, sk.b * 0.8).linear_to_srgb(), 0, 0.8)
		Sf.call(head, 0.015, skin_m, 0.85, 2.3, 1.2, 0, 0.112, -0.103)
		Sf.call(head, 0.0185, skin_m, 1, 0.9, 1.1, 0, 0.088, -0.113)
		Sf.call(head, 0.012, skin_m, 1, 0.85, 0.9, -0.0135, 0.089, -0.104)
		Sf.call(head, 0.012, skin_m, 1, 0.85, 0.9, 0.0135, 0.089, -0.104)
		Sf.call(head, 0.0045, dark, 1.2, 0.7, 0.5, -0.0085, 0.081, -0.12)
		Sf.call(head, 0.0045, dark, 1.2, 0.7, 0.5, 0.0085, 0.081, -0.12)
		Sf.call(head, 0.0135, lip_m, 2.0, 0.4, 0.5, 0, 0.0665, -0.0895)
		Sf.call(head, 0.0135, lip_m, 1.8, 0.46, 0.55, 0, 0.0555, -0.0885)
		B.call(head, 0.032, 0.0035, 0.004, mouth_m, 0, 0.0605, -0.0965)
		Sf.call(head, 0.02, skin_m, 1.1, 0.7, 0.8, 0, 0.012, -0.078)
		for sx in [-1.0, 1.0]:
			Sf.call(head, 0.022, socket, 1.35, 0.9, 0.5, sx * 0.041, 0.14, -0.091)
			Sf.call(head, 0.0155, white, 1.25, 0.9, 0.85, sx * 0.041, 0.14, -0.092)
			Sf.call(head, 0.0085, iris, 1, 1, 0.45, sx * 0.041, 0.14, -0.1035)
			Sf.call(head, 0.0042, pupil, 1, 1, 0.4, sx * 0.041, 0.14, -0.1065)
			Sf.call(head, 0.0165, skin_m, 1.3, 0.38, 0.9, sx * 0.041, 0.1555, -0.0925)
			Sf.call(head, 0.02, skin_m, 1, 0.6, 0.45, sx * 0.063, 0.103, -0.083)
			var br: MeshInstance3D = B.call(head, 0.04, 0.0085, 0.012, hair_m, sx * 0.044, 0.172, -0.0865)
			br.rotation = Vector3(0, -sx * 0.35, -sx * 0.12)
			C.call(head, 0.011, 0.045, hair_m, sx * 0.0975, 0.1, -0.02)
			if style == "long":
				C.call(head, 0.02, 0.18, hair_m, sx * 0.1, 0.0, 0.01)
	else:
		S.call(head, 0.02, skin_m, 0.9, 1.1, 1.4, 0, 0.105, -0.105)
		B.call(head, 0.046, 0.007, 0.01, lip, 0, 0.062, -0.097)
		B.call(head, 0.026, 0.006, 0.01, L.mat("#7a3d38", 0, 0.6), 0, 0.052, -0.095)
		for sx in [-1.0, 1.0]:
			S.call(head, 0.017, white, 1.2, 0.75, 0.5, sx * 0.04, 0.14, -0.092)
			S.call(head, 0.0085, iris, 1, 1, 0.5, sx * 0.04, 0.14, -0.099)
			B.call(head, 0.042, 0.008, 0.01, hair_m, sx * 0.042, 0.168, -0.098)
	if o.get("cop", false):
		var cap := L.node(_cap(0.112, sg, sh, PI * 0.5), L.mat("#16275e", 0.05, 0.75), Vector3(0, 0.17, 0))
		head.add_child(cap)
		B.call(head, 0.2, 0.012, 0.09, black, 0, 0.165, -0.1)
		B.call(head, 0.03, 0.03, 0.01, L.mat("#e8c55a", 0.5, 0.4, 0.3), 0, 0.2, -0.11)
	elif style != "bald":
		var cap := L.node(_cap(0.113, sg, sh, PI * (0.42 if style == "buzz" else 0.5)), hair_m, Vector3(0, 0.145, 0.012))
		cap.scale = Vector3(0.94, 1.05, 1.04)
		cap.rotation.x = 0.22
		head.add_child(cap)
		if style == "long":
			C.call(head, 0.075, 0.16, hair_m, 0, 0.02, 0.07, 1.25, 0.75)
		if style == "short":
			B.call(head, 0.2, 0.03, 0.08, hair_m, 0, 0.2, -0.075)
	var arms := []
	var legs := []
	var long_sleeve: bool = o.get("cop", false) or o.get("jacket", false) or o.get("long", false)
	for side in [-1.0, 1.0]:
		var shoulder: Node3D = J.call(chest, side * (0.19 - f * 0.02), 0.5, 0)
		C.call(shoulder, 0.048, 0.2, shirt_m, 0, -0.15, 0)
		var elbow: Node3D = J.call(shoulder, 0, -0.3, 0)
		C.call(elbow, 0.04, 0.17, shirt_m if long_sleeve else skin_m, 0, -0.14, 0)
		S.call(elbow, 0.037, skin_m, 1, 1.25, 0.62, 0, -0.335, 0)
		B.call(elbow, 0.017, 0.05, 0.024, skin_m, side * -0.034, -0.325, -0.016)
		B.call(elbow, 0.06, 0.04, 0.032, skin_m, 0, -0.385, -0.006)
		arms.append({"side": side, "shoulder": shoulder, "elbow": elbow})
		var hip: Node3D = J.call(body, side * 0.09, 0.93, 0)
		C.call(hip, 0.076, 0.3, pants_m, 0, -0.22, 0)
		var knee: Node3D = J.call(hip, 0, -0.45, 0)
		C.call(knee, 0.062, 0.28, pants_m, 0, -0.2, 0)
		B.call(knee, 0.1, 0.07, 0.25, shoe_m, 0, -0.43, -0.05)
		S.call(knee, 0.052, shoe_m, 1, 0.7, 1.1, 0, -0.42, -0.15)
		B.call(knee, 0.106, 0.02, 0.27, sole_m, 0, -0.47, -0.045)
		legs.append({"side": side, "hip": hip, "knee": knee})
	root.scale = Vector3.ONE * 1.75
	return {"root": root, "body": body, "chest": chest, "head": head, "legs": legs, "arms": arms}

# Pedestrians, police, shop keepers and thugs.
static func build_folk(o: Dictionary) -> Node3D:
	var female: bool = o.female if o.has("female") else randf() < 0.45
	var cop: bool = o.get("cop", false)
	var style := "short"
	if not cop:
		if female:
			style = "long" if randf() < 0.7 else "short"
		elif randf() < 0.1:
			style = "bald"
		elif randf() < 0.2:
			style = "buzz"
	var all := {"detail": 1, "face": true, "female": female, "long": randf() < 0.5, "hair_style": style,
		"shoe": ["#2b2b30", "#e8e8e8", "#6b4a2a", "#1c2b4a"][randi() % 4]}
	all.merge(o, true)
	var rig := build_human(all)
	var g := Node3D.new()
	g.add_child(rig.root)
	g.set_meta("rig", rig)
	return g

static func swing(g: Node3D, phase: float, amp: float) -> void:
	var rig: Dictionary = g.get_meta("rig")
	var s := sin(phase) * amp
	var c := cos(phase)
	rig.legs[0].hip.rotation.x = s * 0.62
	rig.legs[1].hip.rotation.x = -s * 0.62
	rig.arms[0].shoulder.rotation.x = -s * 0.5
	rig.arms[1].shoulder.rotation.x = s * 0.5
	rig.legs[0].knee.rotation.x = -maxf(0, c) * amp * 0.8
	rig.legs[1].knee.rotation.x = -maxf(0, -c) * amp * 0.8
	rig.arms[0].elbow.rotation.x = 0.18 + amp * 0.35
	rig.arms[1].elbow.rotation.x = 0.18 + amp * 0.35
	rig.body.position.y = absf(c) * 0.025 * amp

# The character you walk around as.
class Walker extends Node3D:
	var rig: Dictionary
	var shadow: MeshInstance3D
	var phase := 0.0
	var stride := 0.0
	var run := 0.0
	var air := 0.0
	var clock := 0.0

	func _init() -> void:
		var People = load("res://game/people.gd")
		var Lib = load("res://game/lib.gd")
		rig = People.build_human({"face": true, "raw": true, "skin": "#d9a584", "shirt": "#2c4660", "pants": "#3a5683", "hair": "#2e1d14",
			"shoe": "#eceef0", "sole": "#bfc3c8", "pack": "#2b2e34", "jacket": true, "detail": 2, "hair_style": "short"})
		add_child(rig.root)
		shadow = Lib.node(Lib.circle(0.85, 24), Lib.basic(Color.BLACK, 0.28), Vector3(0, 0.06, 0))
		shadow.rotation.x = -PI / 2
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)

	func animate(dt: float, distance: float, running: bool, height: float) -> void:
		var ease := minf(1, dt * 10)
		var speed := distance / dt if dt > 0 else 0.0
		stride += (minf(1, speed / 7) - stride) * ease
		run += ((1.0 if running and speed > 10 else 0.0) - run) * ease
		air += ((1.0 if height > 0.05 else 0.0) - air) * minf(1, dt * 14)
		phase += distance * (1.15 - 0.35 * run)
		clock += dt
		var swing := sin(phase)
		var reach := (0.4 + 0.36 * run) * stride
		var breathe := sin(clock * 2.2) * (1 - stride)
		for leg in rig.legs:
			var side: float = leg.side
			var lift := maxf(0, cos(phase) * side)
			leg.hip.rotation.x = (swing * side * reach) * (1 - air) + (0.85 if side < 0 else 0.25) * air
			leg.knee.rotation.x = -(0.04 + lift * (0.9 + 0.7 * run) * stride) * (1 - air) - (1.3 if side < 0 else 0.7) * air
		for arm in rig.arms:
			var side: float = arm.side
			arm.shoulder.rotation.x = -swing * side * reach * 0.7 * (1 - air) + 0.35 * air
			arm.shoulder.rotation.z = side * (0.1 + 0.025 * breathe + 0.95 * air)
			arm.elbow.rotation.x = (0.12 + 0.25 * stride + 0.85 * run) * (1 - air) + 0.5 * air
		rig.body.position.y = absf(cos(phase)) * (0.07 + 0.09 * run) * stride * (1 - air)
		rig.chest.rotation.x = -(0.05 * stride + 0.22 * run)
		rig.chest.rotation.y = swing * 0.1 * stride
		rig.chest.scale.y = 1 + 0.012 * breathe
		rig.head.rotation.x = 0.04 * stride + 0.18 * run
		rig.head.rotation.y = sin(clock * 0.7) * 0.25 * (1 - stride)
		shadow.position.y = 0.06 - height
		shadow.scale = Vector3.ONE * maxf(0.45, 1 - height * 0.18)
