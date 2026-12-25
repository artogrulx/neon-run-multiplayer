extends Control
# The City Run 3D logo, drawn like the web game's: a dark plate with a pink-violet-aqua edge and lettering.

const Hud = preload("res://game/hud.gd")

var _bold: Font = Hud.font(900, true)
var _plain: Font = Hud.font(800)

static func make(width: float) -> Control:
	var logo: Control = load("res://game/logo.gd").new()
	logo.custom_minimum_size = Vector2(width, width * 150.0 / 440.0)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return logo

static func _shade(t: float) -> Color:
	var pink := Color("#ff70b2")
	var violet := Color("#a38bff")
	var aqua := Color("#57f3e1")
	t = clampf(t, 0.0, 1.0)
	return pink.lerp(violet, t / 0.55) if t < 0.55 else violet.lerp(aqua, (t - 0.55) / 0.45)

# Text centred on x, each letter taking its own colour from left to right.
func _letters(font: Font, text: String, px: int, x: float, y: float, gap: float, tint: Variant) -> void:
	var widths: Array = []
	var total := -gap
	for ch in text:
		var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		widths.append(w)
		total += w + gap
	var at := x - total / 2
	for i in text.length():
		var color: Color = tint if tint != null else _shade((at + widths[i] / 2) / size.x)
		draw_string(font, Vector2(at, y), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
		at += widths[i] + gap

func _draw() -> void:
	var k := size.x / 440.0
	var plate := Rect2(Vector2(6, 14) * k, Vector2(428, 122) * k)
	var radius := 26.0 * k
	var fill := Hud.box(Color("#0b1b29"), int(radius))
	draw_style_box(fill, plate)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var corners := [[plate.end - Vector2(radius, radius), 0.0], [Vector2(plate.position.x + radius, plate.end.y - radius), 0.5 * PI],
		[plate.position + Vector2(radius, radius), PI], [Vector2(plate.end.x - radius, plate.position.y + radius), 1.5 * PI]]
	for corner in corners:
		for i in 9:
			var a: float = corner[1] + i / 8.0 * PI / 2
			points.append(corner[0] + Vector2(cos(a), sin(a)) * radius)
	points.append(points[0])
	for p in points:
		colors.append(_shade(p.x / size.x))
	draw_polyline_colors(points, colors, maxf(1.0, 5.0 * k), true)
	_letters(_bold, "CITY RUN", maxi(8, roundi(68 * k)), 220 * k, 84 * k, -2 * k, null)
	_letters(_plain, "3D", maxi(6, roundi(26 * k)), 220 * k, 122 * k, 12 * k, Color("#eaf7ff"))
