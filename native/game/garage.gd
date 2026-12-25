extends CanvasLayer
# The Garage: every car from the worst to the best, to buy, use and sell. Same prices and rules as the web game.

const Cars = preload("res://game/cars.gd")
const Hud = preload("res://game/hud.gd")

var g
var open := false

var _cards: Array = []  # {car, panel, buy, sell}
var _balance: Label
var _sheet: PanelContainer
var _scroll: ScrollContainer
var _close: Button
var _pending := ""  # the car waiting for "Confirm"
var _selling := ""
var _ask := 0       # so an old 4 second timer does not cancel a newer question

static func spec_score(c: Dictionary) -> float:
	return c.top / 95.0 + c.accel / 52.0 + c.turn / 1.8 + c.boost / 118.0

static func by_spec() -> Array:
	var list: Array = Cars.CARS.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x := spec_score(a)
		var y := spec_score(b)
		return x < y if x != y else a.price < b.price)
	return list

func _ready() -> void:
	layer = 4
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var title := Hud.label("🚗 Garage", 17, Color("#ecf5fa"), 800)
	_balance = Hud.label("", 15, Color("#ffd16d"), 800)
	_balance.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_balance.custom_minimum_size.x = 588
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for c in by_spec():
		grid.add_child(_card(c))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.add_child(grid)
	_close = _button("Close", Color("#294e63"), Color("#789bac"))
	_close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close.pressed.connect(hide_garage)
	var note := Hud.label("Earn points with orbs, stunts, rings and smashing things. Buying a car spends the points. Better cars are faster, grip harder and jump higher.", 12, Color("#a9bdc9"), 500)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 588
	_sheet = Hud.panel(Hud.box(Color("#122331fa"), 16, Color("#7995a5"), 16, 16), Hud.column([title, _balance, _scroll, _close, note], 8))
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(Hud.place(_sheet, 0.5, 0.5, 0, 0))
	get_window().size_changed.connect(_fit)

func _button(text: String, fill: Color, edge: Color) -> Button:
	var b := Button.new()
	b.add_theme_font_override("font", Hud.font(700))
	b.add_theme_font_size_override("font_size", 12)
	b.text = text
	_paint(b, fill, edge)
	return b

func _paint(b: Button, fill: Color, edge: Color) -> void:
	var normal := Hud.box(fill, 7, edge, 12, 7)
	var focus := Hud.box(Color.TRANSPARENT, 7, Color.WHITE, 12, 7)
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", Hud.box(fill.lightened(0.14), 7, edge, 12, 7))
	b.add_theme_stylebox_override("pressed", normal)
	b.add_theme_stylebox_override("disabled", Hud.box(Color("#294e63"), 7, Color("#4a6b7e"), 12, 7))
	b.add_theme_stylebox_override("focus", focus)
	for s in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(s, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color("#9fb8c6"))

func _bar(label: String, v: float) -> Control:
	var name := Hud.label(label, 11, Color("#a9bdc9"), 600)
	name.custom_minimum_size.x = 54
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0
	bar.max_value = 1
	bar.step = 0.001
	bar.value = clampf(v, 0.06, 1.0)
	bar.custom_minimum_size = Vector2(0, 5)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", Hud.box(Color("#243b4d"), 3, Color.TRANSPARENT, 0, 0))
	bar.add_theme_stylebox_override("fill", Hud.box(Color("#57f3e1"), 3, Color.TRANSPARENT, 0, 0))
	return Hud.row([name, bar], 6)

func _card(c: Dictionary) -> Control:
	var name := Hud.label(c.name + (" ✈" if c.get("fly", false) else ""), 14, Color("#ecf5fa"), 800)
	name.clip_text = true
	name.custom_minimum_size.x = 160
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(160, 54)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void: _draw_car(icon, c))
	var buy := _button("", Color("#1d7f78"), Color("#6fe6dc"))
	var sell := _button("", Color("#1d7f78"), Color("#6fe6dc"))
	buy.pressed.connect(func() -> void: _buy_pressed(c))
	sell.pressed.connect(func() -> void: _sell_pressed(c))
	var parts := Hud.column([name, icon, _bar("Speed", c.top / 95.0), _bar("Pickup", c.accel / 52.0), _bar("Grip", c.turn / 1.8), _bar("Boost", c.boost / 118.0), buy, sell], 3)
	var panel := Hud.panel(Hud.box(Color("#0b1b29"), 12, Color("#35566b"), 8, 8), parts)
	panel.custom_minimum_size.x = 188
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards.append({"car": c, "panel": panel, "buy": buy, "sell": sell})
	return panel

# The little side view of each car.
func _draw_car(icon: Control, c: Dictionary) -> void:
	var k := minf(icon.size.x / 120.0, icon.size.y / 54.0)
	icon.draw_set_transform((icon.size - Vector2(120, 54) * k) / 2, 0, Vector2(k, k))
	var paint := Color(c.color)
	var dark := Color("#16202e")
	var glass := Color("#79d0ec")
	var rect := func(x: float, y: float, w: float, h: float, col: Color, rx := 0.0) -> void:
		if rx > 0:
			var s := StyleBoxFlat.new()
			s.bg_color = col
			s.set_corner_radius_all(int(rx))
			icon.draw_style_box(s, Rect2(x, y, w, h))
		else:
			icon.draw_rect(Rect2(x, y, w, h), col)
	var poly := func(points: Array, col: Color) -> void:
		var p := PackedVector2Array()
		for i in range(0, points.size(), 2):
			p.append(Vector2(points[i], points[i + 1]))
		icon.draw_colored_polygon(p, col)
	var kit: String = c.get("kit", "")
	var wing: int = c.get("wing", 0)
	if kit == "rav4":
		rect.call(8, 24, 104, 16, paint, 5)
		poly.call([24, 24, 36, 8, 92, 8, 106, 24], paint)
		poly.call([38, 11, 62, 11, 62, 24, 30, 24], glass)
		poly.call([66, 11, 90, 11, 100, 24, 66, 24], glass)
		rect.call(103, 19, 4, 10, Color("#ff2438"))
		rect.call(8, 34, 104, 4, Color("#0b0e12"))
	elif kit == "prius":
		rect.call(8, 27, 104, 13, paint, 6)
		poly.call([26, 27, 44, 10, 98, 10, 108, 27], paint)
		poly.call([46, 13, 66, 13, 66, 27, 36, 27], glass)
		poly.call([70, 13, 96, 13, 104, 27, 70, 27], glass)
		rect.call(104, 20, 4, 11, Color("#ff2438"))
	elif c.get("hatch", false):
		rect.call(10, 25, 100, 15, paint, 6)
		poly.call([28, 25, 46, 9, 86, 9, 106, 25], paint)
		poly.call([47, 12, 64, 12, 64, 25, 34, 25], glass)
		poly.call([68, 12, 84, 12, 97, 25, 68, 25], glass)
		rect.call(103, 20, 4, 11, Color("#ff2438"))
	else:
		rect.call(8, 26, 104, 14, paint, 6)
		poly.call([30, 26, 42, 12, 76, 12, 92, 26], paint)
		poly.call([45, 15, 61, 15, 61, 26, 37, 26], glass)
		poly.call([65, 15, 75, 15, 86, 26, 65, 26], glass)
	if wing:
		rect.call(96 if wing > 1 else 98, 8 if wing > 2 else 12, 18, 4 if wing > 1 else 3, dark)
		rect.call(104, 10 if wing > 2 else 14, 3, 16 if wing > 2 else 12, dark)
	if kit in ["gt3", "svj", "f40", "solus"]:
		rect.call(92, 10, 24, 3.5, dark)
		rect.call(98, 12, 3, 16, dark)
	if kit in ["gtr", "r34"]:
		rect.call(94, 14, 20, 3, dark)
		rect.call(100, 16, 3, 11, dark)
	match kit:
		"jesko":
			rect.call(90, 14, 3, 14, dark)
			rect.call(104, 14, 3, 14, dark)
		"chiron":
			rect.call(20, 30, 80, 2.5, dark)
			rect.call(10, 30, 8, 6, Color("#d3dce2"))
		"hover":
			rect.call(14, 38, 92, 2.5, Color("#43ffe6"))
			rect.call(22, 44, 20, 3, Color("#43ffe699"))
			rect.call(78, 44, 20, 3, Color("#43ffe699"))
		"vision":
			rect.call(14, 36, 92, 2, Color("#43ffe6"))
		"hellcat":
			rect.call(26, 25, 16, 3, dark)
			rect.call(24, 30, 3, 3, Color("#f2f2f2"))
		"m4":
			rect.call(10, 29, 4, 5, dark)
			rect.call(15, 29, 4, 5, dark)
		"f40":
			rect.call(64, 22, 22, 3, dark)
	if c.has("stripe"):
		rect.call(52, 24, 14, 3, Color(c.stripe))
	for x in [32.0, 88.0]:
		icon.draw_circle(Vector2(x, 42), 8, Color("#142132"))
		icon.draw_circle(Vector2(x, 42), 3.5, Color("#b3e4e8"))

# ---------------------------------------------------------------- buying and selling
func refresh() -> void:
	var in_story: bool = g.story.in_story()
	_balance.text = "★ %s points · %s · sorted worst → best" % [g.commas(g.points), "Story garage (Free roam keeps its own cars)" if in_story else "Free roam garage (Story keeps its own cars)"]
	for card in _cards:
		var c: Dictionary = card.car
		var price: int = g.price_of(c)
		var mine: bool = c.id in g.owned
		var in_use: bool = mine and g.current == c.id
		var buy: Button = card.buy
		var sell: Button = card.sell
		var sure := false
		buy.disabled = false
		if not g.has_car() and not g.indoors():
			buy.text = "Visit a Car Store to buy"
			buy.disabled = true
		elif in_use:
			buy.text = "✔ In use"
			buy.disabled = true
		elif mine:
			buy.text = "Use this car"
		elif price == 0:
			buy.text = "Get it · FREE"
		elif g.points < price:
			buy.text = "★ %s · need %s more" % [g.commas(price), g.commas(price - g.points)]
			buy.disabled = true
		elif _pending == c.id:
			buy.text = "Confirm: spend ★ %s" % g.commas(price)
			sure = true
		else:
			buy.text = "Buy · ★ %s" % g.commas(price)
		_paint(buy, Color("#b5502a") if sure else Color("#1d7f78"), Color("#ffb08a") if sure else Color("#6fe6dc"))
		sell.visible = mine and c.id != "starter" and price > 0 and not in_story
		var back := roundi(price * 0.6)
		var asking: bool = _selling == c.id
		sell.text = "Confirm sell: get ★ %s" % g.commas(back) if asking else "Sell · ★ %s" % g.commas(back)
		_paint(sell, Color("#b5502a") if asking else Color("#1d7f78"), Color("#ffb08a") if asking else Color("#6fe6dc"))
		card.panel.add_theme_stylebox_override("panel", Hud.box(Color("#0b1b29"), 12, Color("#5dff9a") if in_use else Color("#35566b"), 8, 8))

func _forget_question() -> void:
	_ask += 1
	var mine := _ask
	await get_tree().create_timer(4.0).timeout
	if mine == _ask:
		_pending = ""
		_selling = ""
		if open:
			refresh()

func _buy_pressed(c: Dictionary) -> void:
	if c.id in g.owned:
		g.current = c.id
		g.apply_car(c)
		g.toast("🚗 %s ready" % c.name)
	elif g.points >= g.price_of(c):
		if g.price_of(c) > 0 and _pending != c.id:  # ask once before spending points
			_pending = c.id
			_selling = ""
			_forget_question()
			refresh()
			return
		g.points -= g.price_of(c)
		g.owned.append(c.id)
		g.current = c.id
		g.apply_car(c)
		if g.story.in_story() and (not g.story.data.hasCar or g.story.data.borrowed):
			g.story.give_car()
		_pending = ""
		g.sfx("ring")
		g.toast("🚗 You bought the %s!" % c.name)
		g.rumble(120, 0.2)
	g.save()
	refresh()

func _sell_pressed(c: Dictionary) -> void:
	if c.id not in g.owned or c.id == "starter" or g.story.in_story():
		return
	if _selling != c.id:
		_selling = c.id
		_pending = ""
		_forget_question()
		refresh()
		return
	var back := roundi(c.price * 0.6)
	g.owned.erase(c.id)
	if g.current == c.id:
		g.current = "starter"
		g.apply_car(Cars.find("starter"))
	g.points += back
	g.save()
	_selling = ""
	g.sfx("ring")
	g.toast("💰 Sold the %s for ★ %s" % [c.name, g.commas(back)])
	refresh()
	for card in _cards:  # the Sell button is gone, so keep the controller on this card
		if card.car.id == c.id:
			(card.buy as Button).grab_focus()

# ---------------------------------------------------------------- open and close
func _fit() -> void:
	if not open:
		return
	var screen := get_viewport().get_visible_rect().size
	_scroll.custom_minimum_size = Vector2(598, clampf(screen.y * 0.9 - 190, 160, 1400))
	_sheet.reset_size()

func show_garage() -> void:
	open = true
	visible = true
	_pending = ""
	_selling = ""
	refresh()
	_fit()
	_scroll.scroll_vertical = 0
	for card in _cards:
		if card.car.id == g.current:
			var target: Button = card.sell if card.sell.visible else card.buy
			if target.disabled:
				target = _close
			target.grab_focus.call_deferred()

func hide_garage() -> void:
	open = false
	visible = false
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	g.panel_closed()
