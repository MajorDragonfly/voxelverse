extends Control
## Screen-only drawing. Coordinates arrive in metres in a body-local map frame.
const Design = preload("res://ui/design/design_system.gd")
const Style = preload("res://ui/progression_style.gd")
const Markers = preload("res://ui/minimap/map_markers.gd")
signal heading_requested(direction: Vector2)
var terrain: RefCounted
var position_m := Vector2.ZERO
var direction := Vector2.UP
var markers: Array[Dictionary] = []
var group_view: bool = false
var navigation: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	clip_contents = true
	tooltip_text = "Norden ist oben. Dreieck: Blickrichtung · Haus: Heimat · Punkte: eigene Gruppe.\nTasten + / −: Kartenmaßstab ändern."
	gui_input.connect(_map_input)

func _map_input(event: InputEvent) -> void:
	accept_event()
	if not group_view or not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not map_rect().has_point(event.position): return
	var offset: Vector2 = event.position - screen_point(position_m)
	if offset.length() < 12.0: return # The separate center button moves the focus.
	heading_requested.emit(offset.normalized())

func map_rect() -> Rect2:
	# A short HUD window may reduce height; do not stretch distances or headings.
	var side := minf(size.x - 24, size.y - 30)
	return Rect2(Vector2((size.x - side) * 0.5, 18), Vector2.ONE * side)

func screen_point(point: Vector2) -> Vector2:
	var area := map_rect()
	return area.get_center() + (point - terrain.center) / (terrain.radius * 2.0) * area.size

func _draw() -> void:
	if terrain == null: return
	var area := map_rect()
	draw_style_box(Style.box(Design.INK, Design.EDGE, 0), Rect2(Vector2.ZERO, size))
	draw_texture_rect(terrain.texture, area, false)
	# Two distance rings share the terrain scale and north-up projection.
	# Each interval equals the scale bar. No additional world samples.
	draw_rect(area, Color("082e3438"))
	draw_rect(area, Color("acd8bd54"), false, 1)
	var origin := area.get_center()
	var unit := area.size.x * 0.25
	for ring in [1, 2]:
		draw_arc(origin, unit * ring, 0, TAU, 80, Color("d2fbd13d"), 1.0, true)
	for tick in range(24):
		var axis := Vector2.UP.rotated(TAU * tick / 24.0)
		var radius := unit * 2.0
		var length := 6.0 if tick % 6 == 0 else 2.0
		draw_line(origin + axis * (radius - length), origin + axis * radius, Color("e1f4d791"), 1.0, true)
	draw_colored_polygon(PackedVector2Array([origin + Vector2(-4, -unit*2), origin + Vector2(4, -unit*2), origin + Vector2(0, 7-unit*2)]), Markers.WAYPOINT)
	var font := get_theme_default_font()
	draw_string(font, Vector2(size.x * 0.5 - 5, 14), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Style.TEXT)
	for marker: Dictionary in markers:
		var point: Vector2 = screen_point(marker["position"])
		if not point.is_finite(): continue
		var inside: Rect2 = area.grow(-8)
		if not inside.has_point(point):
			if marker["kind"] != "home": continue
			var delta: Vector2 = point - inside.get_center()
			var factor: float = minf((inside.size.x * 0.5) / maxf(absf(delta.x), 0.001), (inside.size.y * 0.5) / maxf(absf(delta.y), 0.001))
			point = inside.get_center() + delta * factor
			draw_line(point - delta.normalized() * 12, point, Design.ACCENT, 2)
		if marker["kind"] in ["home", "waypoint", "owned_animal"]:
			Markers.draw_place(self, point, marker.kind, false, 0.8 if marker.kind == "owned_animal" else 1.0)
		else:
			draw_circle(point, 4.5, Design.INK)
			draw_circle(point, 3.0, Style.SOCIAL)
			if marker.get("selected", false): draw_arc(point, 6, 0, TAU, 16, Color.WHITE, 1)
	var center: Vector2 = screen_point(position_m)
	if area.has_point(center):
		var heading: Vector2 = direction if direction.length_squared() > 0.1 else Vector2.UP
		var side := Vector2(-heading.y, heading.x)
		if group_view:
			var left: Vector2 = heading.rotated(-deg_to_rad(25.0)) * 25.0
			var right: Vector2 = heading.rotated(deg_to_rad(25.0)) * 25.0
			draw_colored_polygon(PackedVector2Array([center, center + left, center + right]), Color(Design.SOCIAL, 0.22))
			draw_line(center, center + left, Design.SOCIAL, 1.5)
			draw_line(center, center + right, Design.SOCIAL, 1.5)
			draw_arc(center, 7, 0, TAU, 20, Color.WHITE, 1.5)
		else:
			var wedge := PackedVector2Array([center])
			for step in range(-5, 6):
				wedge.append(center + heading.rotated(step * 0.108) * unit * 0.86)
			draw_colored_polygon(wedge, Color("a6ffe64d"))
			draw_circle(center, 9.5, Color("0d3739"))
			draw_arc(center, 9.5, 0, TAU, 26, Color("8bffda"), 1.5, true)
			draw_colored_polygon(PackedVector2Array([center + heading * 8, center - heading * 5 + side * 5, center - heading * 2, center - heading * 5 - side * 5]), Color("ffffff"))
	_draw_navigation(area)
	# The bar is one quarter of the full width, in the same projection as terrain.
	var bar_start := area.position + Vector2(5, area.size.y - 8)
	draw_line(bar_start, bar_start + Vector2(area.size.x / 4.0, 0), Design.INK, 4)
	draw_line(bar_start, bar_start + Vector2(area.size.x / 4.0, 0), Color.WHITE, 2)

func _draw_navigation(area: Rect2) -> void:
	if navigation.is_empty(): return
	var point: Vector2 = screen_point(navigation.position)
	if not point.is_finite(): return
	var inside: Rect2 = area.grow(-13)
	var origin: Vector2 = screen_point(navigation.get("origin", position_m))
	var bearing: Vector2 = (point - origin).normalized()
	if not inside.has_point(point):
		var delta: Vector2 = point - inside.get_center()
		var factor: float = minf(inside.size.x * 0.5 / maxf(absf(delta.x), 0.001), inside.size.y * 0.5 / maxf(absf(delta.y), 0.001))
		point = inside.get_center() + delta * factor
		if navigation.arrived:
			Markers.draw_place(self, point, "waypoint", true)
		else:
			var direction: Vector2 = bearing
			var wing := Vector2(-direction.y, direction.x)
			draw_colored_polygon(PackedVector2Array([point + direction * 6, point - direction * 7 + wing * 5, point - direction * 7 - wing * 5]), Markers.WAYPOINT)
	else:
		Markers.draw_place(self, point, "waypoint", true)
	if origin.distance_to(point) > 20 and not navigation.arrived:
		draw_dashed_line(origin + origin.direction_to(point) * 12, point - origin.direction_to(point) * 13, Color(Markers.WAYPOINT, 0.7), 1.5, 5)
