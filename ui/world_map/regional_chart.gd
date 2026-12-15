extends Control
## Body-fixed inset. North and scale are local to the home village, even across
## a cube seam. This uses the same fog and bounded terrain sampler as the atlas.
const Trim = preload("res://ui/design/voxel_trim.gd")
const Places = preload("res://ui/world_map/regional_places.gd")
const Raster = preload("res://ui/minimap/minimap_terrain.gd")
const Design = preload("res://ui/design/design_system.gd")
const AtlasText = preload("res://ui/world_map/atlas_presentation.gd")
const COLORS := {"home": Design.ACCENT, "outpost": Color("92dcff"), "neighbor": Design.SOCIAL}
signal picked(index: int)

var terrain := Raster.new(96)
var surface := Places.Surface.new()
var places: Array[Dictionary] = []
var selected: int = 0
var tracker: Node
var ui_scale: float = 1.0
var _bounds: Rect2
var _can_found: bool = false
var _deposits: Array[Dictionary] = []
var _visible_supplies: Dictionary = {}
var _sample_color: Callable
var _labels: Dictionary = {}
var _hovered: int = -1

func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	terrain.sample_limit = 192
	resized.connect(_fit)
	mouse_exited.connect(func() -> void: _hover(-1))
	set_process(false)

func configure(rows: Array[Dictionary], source: Node) -> void:
	places = rows
	selected = 0
	tracker = source
	terrain.reset()
	if not surface.configure(rows[0].address, source.snapshot.body_radius): return
	_can_found = rows.size() == 1 or rows[1].kind == "neighbor"
	_sample_color = source.snapshot.get("regional_sample", source.snapshot.sample)
	_deposits.clear()
	_bounds = Rect2(Vector2.ZERO, Vector2.ZERO)
	for row: Dictionary in rows:
		_bounds = _bounds.expand(surface.project(row.address))
		for deposit: Dictionary in row.get("deposits", []):
			if source.atlas.known(deposit.address): _deposits.append(deposit)
		for point: Dictionary in row.freight.get("route", []):
			_bounds = _bounds.expand(surface.project(point))
	_fit()

func clear() -> void:
	set_process(false)
	terrain.reset()
	tracker = null
	_sample_color = Callable()
	_deposits.clear()
	places = []
	_labels.clear()
	_visible_supplies.clear()
	_hover(-1)

func focus_site(index: int) -> void:
	if index < 0 or index >= places.size(): return
	var refit: bool = _can_found and index != selected
	selected = index
	# Keep the founding radius at home. Close neighbours need their own
	# framing so the trip between the two markers is visible.
	if refit: _fit()
	queue_redraw()

func _show_band() -> bool:
	return _can_found and selected == 0

func _fit() -> void:
	if places.is_empty() or size.x < 1 or size.y < 1: return
	var margin := Vector2(minf(size.x * 0.21, 92 * ui_scale), minf(size.y * 0.26, 92 * ui_scale))
	var area: Vector2 = size - margin * 2
	var span: float = maxf(size.x, size.y)
	var meters_per_pixel: float = maxf(18.0 / span, maxf(_bounds.size.x / area.x, _bounds.size.y / area.y))
	if _show_band():
		var outer: float = Places.Sites.MAX_SITE_DISTANCE
		terrain.request(Vector2.ZERO, outer * 1.14 * span / minf(size.x, size.y), _sample)
	else:
		terrain.request(_bounds.get_center(), meters_per_pixel * span * 0.5, _sample)
	set_process(true)
	queue_redraw()

func _sample(point: Vector2) -> Color:
	var address: Dictionary = surface.address_at(point)
	if not tracker.atlas.known(address): return Design.INK
	var tone: Color = _sample_color.call(address)
	# Fine, stable paper grain in chart space. Never texture unexplored cells.
	var seed_value: int = hash(Vector2i((point * 2.0).floor()))
	return tone.darkened(0.012 * float(seed_value % 5))

func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(tracker) or tracker.snapshot.is_empty(): return
	terrain.step_work()
	queue_redraw()
	if terrain.completed: set_process(false)

func _pixels_per_meter() -> float:
	return maxf(size.x, size.y) / (terrain.radius * 2.0)

func point_at(address: Dictionary) -> Vector2:
	return size * 0.5 + (surface.project(address) - terrain.center) * _pixels_per_meter()

func _scale() -> float:
	var factor: float = clampf(minf(size.y, size.x) / 370.0, 0.54, 1.22)
	# At most three sites. Preserve a clear gap even for a nearby contact
	# while keeping a larger input radius and the keyboard list available.
	for i: int in places.size():
		var a: Vector2 = point_at(places[i].address)
		for j: int in i:
			var distance: float = a.distance_to(point_at(places[j].address))
			factor = minf(factor, maxf(0.39, distance / 95.0))
	return factor

func _hit(point: Vector2) -> int:
	var hit: int = -1
	var best: float = maxf(23, 36 * _scale())
	for index: int in places.size():
		var distance: float = point.distance_to(point_at(places[index].address))
		if distance < best:
			hit = index
			best = distance
	if hit >= 0: return hit
	for index: int in _labels:
		if _labels[index].has_point(point): return index
	return -1

func _hover(index: int) -> void:
	if index == _hovered: return
	_hovered = index
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if index >= 0 else CURSOR_ARROW
	queue_redraw()

func _get_tooltip(at_position: Vector2) -> String:
	if places.is_empty(): return ""
	var hit: int = _hit(at_position)
	if hit >= 0: return Places.title(places[hit])
	for pos: Vector2 in _visible_supplies:
		if pos.distance_to(at_position) > 18: continue
		var stock: Dictionary = _visible_supplies[pos]
		return Places.Text.format_text("REGION_DEPOSIT", {
			"resource": Places.Text.text("TRIBE_RESOURCE_" + str(stock.kind).to_upper()),
			"count": stock.remaining})
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion: _hover(_hit(event.position))
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var index: int = _hit(event.position)
		if index >= 0:
			accept_event()
			picked.emit(index)

func _draw() -> void:
	if places.is_empty() or minf(size.x, size.y) < 1: return
	var span: float = maxf(size.x, size.y)
	draw_texture_rect(terrain.texture, Rect2((size - Vector2.ONE * span) * 0.5, Vector2.ONE * span), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Design.INK, 0.34))
	# A metric grid centred on the village, not on the screen.
	var unit: float = (5.0 if _pixels_per_meter() < 23 else 2.0) * _pixels_per_meter()
	var home: Vector2 = point_at(places[0].address)
	if unit > 8:
		for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
			var offset: float = fposmod(home.dot(axis), unit)
			while offset < size.dot(axis):
				draw_line(axis * offset, axis * offset + (Vector2.ONE - axis) * size, Color(Design.TEXT, 0.095))
				offset += unit
	if _show_band(): _founding_ring(home)
	_draw_deposits()
	_scale_and_north()
	for row: Dictionary in places:
		if row.kind == "outpost" and not row.freight.is_empty():
			var path := PackedVector2Array()
			for address: Dictionary in row.freight.route: path.append(point_at(address))
			if path.size() > 1:
				draw_polyline(path, Color(Design.INK, 0.9), 7, true)
				draw_polyline(path, COLORS.outpost, 3, true)
			_parcel(row.freight.position, COLORS.outpost)
		elif row.kind == "neighbor" and row.contact.met:
			var partner: Vector2 = point_at(row.address)
			draw_dashed_line(home, partner, Design.INK, 6, 9)
			draw_dashed_line(home, partner, COLORS.neighbor, 2.5, 9)
			_parcel(row.courier, COLORS.neighbor)
	var occupied: Array[Rect2] = []
	for pos: Vector2 in _visible_supplies:
		occupied.append(Rect2(pos - Vector2(16, 20), Vector2(32, 32)))
	occupied.append(Rect2(Vector2(size.x - 56, 0), Vector2(56, 66)))
	var factor: float = _scale()
	var order: Array = range(places.size())
	order.erase(selected)
	order.append(selected)
	for index: int in order:
		var row: Dictionary = places[index]
		var point: Vector2 = point_at(row.address)
		var scale_factor: float = factor * (1.1 if index == _hovered else 1.0)
		occupied.append(Rect2(point - Vector2(36, 44) * scale_factor, Vector2(72, 81) * scale_factor))
		draw_set_transform(point, 0.0, Vector2.ONE * scale_factor)
		_draw_site(row, index == selected)
		draw_set_transform(Vector2.ZERO)
	_labels.clear()
	order.reverse()
	for index: int in order: _label(index, occupied)
	draw_rect(Rect2(Vector2.ZERO, size), Design.EDGE, false, 2)

func _founding_ring(home: Vector2) -> void:
	var inner: float = Places.Sites.MIN_SITE_DISTANCE * _pixels_per_meter()
	var outer: float = Places.Sites.MAX_SITE_DISTANCE * _pixels_per_meter()
	draw_arc(home, (inner + outer) * 0.5, 0, TAU, 120, Color(Design.ACCENT, 0.20), outer - inner, true)
	for radius: float in [inner, outer]:
		draw_arc(home, radius, 0, TAU, 120, Color(Design.ACCENT, 0.77), 1.5, true)
		for index: int in 32:
			var ray := Vector2.from_angle(index * TAU / 32.0)
			draw_line(home + ray * (radius - 3), home + ray * (radius + 3), Design.ACCENT, 1.5, true)
		var center: Vector2 = home + Vector2.UP * radius
		var text: String = AtlasText.distance_text(radius / _pixels_per_meter())
		draw_rect(Rect2(center - Vector2(28, 12), Vector2(56, 24)), Design.INK)
		draw_string(get_theme_default_font(), center + Vector2(-28, 5), text, HORIZONTAL_ALIGNMENT_CENTER, 56, 15, Design.ACCENT)

func _draw_deposits() -> void:
	_visible_supplies.clear()
	var factor: float = _scale()
	var taken: Array[Vector2] = []
	for row: Dictionary in places: taken.append(point_at(row.address))
	for deposit: Dictionary in _deposits:
		var pos: Vector2 = point_at(deposit.address)
		if not Rect2(Vector2.ZERO, size).grow(-19).has_point(pos): continue
		if taken.any(func(p: Vector2) -> bool: return p.distance_to(pos) < 52 * factor): continue
		taken.append(pos)
		_visible_supplies[pos] = deposit
		draw_set_transform(pos, 0.0, Vector2.ONE * minf(factor, 1))
		draw_rect(Rect2(-13, 2, 27, 8), Color(Design.INK, 0.30))
		match deposit.kind:
			"wood":
				for p: Vector2 in [Vector2(-6, 0), Vector2(6, 5)]:
					draw_rect(Rect2(p + Vector2(-2, -7), Vector2(4, 12)), Color("ab724c"))
					for step: int in 3:
						var w: int = 9 - step * 2
						draw_rect(Rect2(p + Vector2(-w, -7 - step * 5), Vector2(2 * w, 6)), Color("195449").lerp(Color("9bc66b"), step * 0.42))
			"food":
				draw_rect(Rect2(-12, -3, 24, 9), Color("28624e"))
				draw_rect(Rect2(-8, -8, 15, 9), Color("659a55"))
				for p: Vector2 in [Vector2(-7, 0), Vector2(0, -5), Vector2(6, 1)]:
					draw_rect(Rect2(p, Vector2(5, 5)), Color("ff9c6a"))
			"stone":
				for p: Vector2 in [Vector2(-5, 3), Vector2(5, -4)]:
					draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 11)), Color("657080"))
					draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 5)), Color("c2d0d5"))
			"water":
				draw_rect(Rect2(-11, -5, 22, 10), Color("539cbe"))
				draw_line(Vector2(-8, 0), Vector2(4, 0), Color("c7edff"), 2)
		draw_set_transform(Vector2.ZERO)

func _scale_and_north() -> void:
	var font: Font = get_theme_default_font()
	var px: int = roundi(14 * ui_scale)
	var p := Vector2(size.x - 29, 42)
	draw_circle(p, 20, Color(Design.INK, 0.7), true, -1, true)
	draw_colored_polygon([p + Vector2.UP * 14, p + Vector2(8, 10), p, p + Vector2(-8, 10)], Design.ACCENT)
	draw_string(font, p + Vector2(-15, -24), "N", HORIZONTAL_ALIGNMENT_CENTER, 30, px, Design.TEXT)
	var length_m: float = 5 if _pixels_per_meter() * 5 < size.x * 0.24 else 2
	var w: float = length_m * _pixels_per_meter()
	if w < 30 or size.y < 200: return
	var a := Vector2(20, size.y - 20)
	draw_rect(Rect2(a - Vector2(8, px + 14), Vector2(w + 16, px + 24)), Color(Design.INK, 0.75))
	draw_line(a, a + Vector2.RIGHT * w, Design.TEXT, 2)
	for x: float in [a.x, a.x + w]: draw_line(Vector2(x, a.y - 4), Vector2(x, a.y + 3), Design.TEXT, 2)
	draw_string(font, a + Vector2.UP * 7, AtlasText.distance_text(length_m), HORIZONTAL_ALIGNMENT_CENTER, w, px, Design.TEXT)

func _parcel(address: Dictionary, color: Color) -> void:
	if address.is_empty(): return
	var center: Vector2 = point_at(address)
	draw_set_transform(center)
	draw_circle(Vector2.ZERO, 13, Design.INK, true, -1, true)
	draw_colored_polygon([Vector2(-9, -5), Vector2(0, -9), Vector2(9, -5), Vector2(0, -1)], color.lightened(0.35))
	draw_colored_polygon([Vector2(-9, -4), Vector2(-1, 0), Vector2(-1, 10), Vector2(-9, 6)], color)
	draw_colored_polygon([Vector2(9, -4), Vector2(1, 0), Vector2(1, 10), Vector2(9, 6)], color.darkened(0.27))
	draw_line(Vector2(-4, -7), Vector2(4, -3), Design.INK, 2)
	draw_set_transform(Vector2.ZERO)

func _label(index: int, occupied: Array[Rect2]) -> void:
	var row: Dictionary = places[index]
	var font: Font = get_theme_default_font()
	var px: int = roundi(16 * ui_scale)
	var caption: String = Places.title(row)
	var extent := Vector2(ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 22, px + 15)
	var point: Vector2 = point_at(row.address)
	for direction: Vector2 in [Vector2.DOWN, Vector2.UP, Vector2.RIGHT, Vector2.LEFT]:
		var origin: Vector2 = point + direction * (Vector2.ONE * 46 * _scale() + extent * 0.5) - extent * 0.5
		var rect := Rect2(origin.round(), extent)
		if not Rect2(Vector2.ONE * 5, size - Vector2.ONE * 10).encloses(rect): continue
		if occupied.any(func(other: Rect2) -> bool: return rect.intersects(other)): continue
		_labels[index] = rect
		occupied.append(rect)
		draw_style_box(Trim.frame("sun" if selected == index else "ink", 0), rect)
		draw_string(font, rect.position + Vector2(0, font.get_ascent(px) + 4), caption, HORIZONTAL_ALIGNMENT_CENTER, extent.x, px, Design.INK if selected == index else Design.TEXT)
		return

func _draw_site(row: Dictionary, lit: bool) -> void:
	var tone: Color = COLORS[row.kind]
	draw_circle(Vector2(0, 4), 35, Color(Design.INK, 0.48), true, -1, true)
	draw_circle(Vector2.ZERO, 33, Color("133047"), true, -1, true)
	draw_arc(Vector2.ZERO, 32, 0, TAU, 56, tone, 3 if lit else 1, true)
	if lit:
		for i: int in 4:
			var angle: float = i * PI / 2.0
			draw_arc(Vector2.ZERO, 38, angle - 0.36, angle + 0.36, 12, tone, 3, true)
	# Terraced turf, timber framing and a different silhouette for each role.
	draw_colored_polygon([Vector2(-24, 11), Vector2(2, 2), Vector2(24, 11), Vector2(24, 16), Vector2(0, 25), Vector2(-24, 16)], Color("725741"))
	draw_colored_polygon([Vector2(-24, 11), Vector2(2, 2), Vector2(24, 11), Vector2(0, 20)], Color("80ab72"))
	if row.kind == "neighbor" and not row.contact.get("market", {}).get("met", false):
		# A tent becomes a two-colour stall only once the pact exists.
		draw_colored_polygon([Vector2(-19, 13), Vector2(-2, -18), Vector2(19, 13)], tone)
		draw_colored_polygon([Vector2(-2, -18), Vector2(19, 13), Vector2(4, 13)], tone.darkened(0.25))
		draw_colored_polygon([Vector2(-11, 13), Vector2(-4, -2), Vector2(2, 13)], Design.INK)
		draw_rect(Rect2(-3, -27, 2, 12), Design.TEXT)
		draw_rect(Rect2(-1, -26, 11, 6), Design.ACCENT if row.contact.met else tone)
	elif row.kind == "neighbor":
		for x: int in [-15, 13]: draw_rect(Rect2(x, -6, 3, 19), Color("c1885a"))
		draw_rect(Rect2(-16, 5, 33, 10), Color("a96743"))
		draw_rect(Rect2(-17, 4, 35, 3), Color("ffd58c"))
		for i: int in 6:
			var x: int = -21 + i * 7
			var fabric: Color = tone if i % 2 == 0 else Design.TEXT
			draw_colored_polygon([Vector2(x * 0.74, -18), Vector2((x + 7) * 0.74, -18), Vector2(x + 7, -6), Vector2(x, -6)], fabric)
			draw_rect(Rect2(x, -6, 7, 5), fabric.darkened(0.24))
		for i: int in mini(4, int(row.stock.food)): draw_circle(Vector2(-12 + i * 5, 2), 2.5, Color("ff775d"))
	elif row.kind == "outpost":
		for x: int in [-11, 8]: draw_rect(Rect2(x, -8, 4, 23), Color("d99555"))
		draw_line(Vector2(-10, 12), Vector2(10, -5), Color("f5c282"), 3)
		draw_line(Vector2(10, 12), Vector2(-10, -5), Color("c68654"), 3)
		draw_rect(Rect2(-15, -16, 30, 11), Color("efbd77"))
		draw_rect(Rect2(-17, -8, 34, 4), Color("9d5a39"))
		draw_rect(Rect2(-2, -28, 2, 14), Design.TEXT)
		draw_rect(Rect2(0, -27, 12, 7), tone)
	else:
		draw_rect(Rect2(-16, -3, 32, 18), Color("ffc47a"))
		draw_rect(Rect2(7, -3, 9, 18), Color("c48650"))
		draw_rect(Rect2(9, -21, 5, 16), Color("d5774b"))
		draw_rect(Rect2(-10, 3, 7, 12), Color("624439"))
		draw_rect(Rect2(0, 2, 5, 6), Color("fff5be"))
		for i: int in 5:
			draw_rect(Rect2(-5 - 4 * i, -21 + 4 * i, 10 + 8 * i, 5), tone.lerp(Color("db623c"), i * 0.23))
