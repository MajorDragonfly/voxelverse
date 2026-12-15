extends Control
## Screen-only drawing. Coordinates arrive in metres in a body-local map frame.
const Design = preload("res://ui/design/design_system.gd")
const Markers = preload("res://ui/minimap/map_markers.gd")
signal heading_requested(direction: Vector2)
var terrain: RefCounted
var position_m := Vector2.ZERO
var direction := Vector2.UP
var markers: Array[Dictionary] = []
var group_view: bool = false
var navigation: Dictionary = {}
var _rim := PackedVector2Array()
var _uv := PackedVector2Array()
var _dial := Rect2()

func _has_point(point: Vector2) -> bool:
	for child: Control in get_children():
		if child.visible and child.get_rect().has_point(point): return true
	return _inside_dial(point)

func _inside_dial(point: Vector2) -> bool:
	var area := map_rect()
	return area.get_center().distance_to(point) <= area.size.x * 0.5 + 6.0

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
	if not _inside_dial(event.position): return
	var offset: Vector2 = event.position - screen_point(position_m)
	if offset.length() < 12.0: return # The separate center button moves the focus.
	heading_requested.emit(offset.normalized())

func map_rect() -> Rect2:
	# A short HUD window may reduce height; do not stretch distances or headings.
	var side := maxf(1, minf(size.x - 24, size.y - 30))
	return Rect2(Vector2((size.x - side) * 0.5, 18), Vector2.ONE * side)

func screen_point(point: Vector2) -> Vector2:
	var area := map_rect()
	return area.get_center() + (point - terrain.center) / (terrain.radius * 2.0) * area.size

func _draw() -> void:
	if terrain == null: return
	var area := map_rect()
	var origin := area.get_center()
	var unit := area.size.x * 0.25
	_draw_dial(area, origin, 2 * unit)
	# Positions stay in metres even when the heading is changed from the rim.
	var center: Vector2 = screen_point(position_m)
	for marker: Dictionary in markers:
		var point: Vector2 = screen_point(marker["position"])
		if not point.is_finite(): continue
		var safe_radius := 2.0 * unit - 10.0
		if point.distance_to(origin) > safe_radius:
			if marker["kind"] != "home": continue
			var axis := origin.direction_to(point)
			point = origin + axis * safe_radius
			draw_line(point - axis * 12, point, Design.ACCENT, 2)
		elif marker.kind == "home" and point.distance_to(center) < 19:
			# A short leader keeps the nest readable under the player arrow.
			var anchor := point
			point = center + Vector2(-17, -15)
			draw_line(anchor, point, Color("fff3b7"), 1.0, true)
		if marker["kind"] in ["home", "waypoint", "owned_animal"]:
			Markers.draw_place(self, point, marker.kind, false, 0.8 if marker.kind == "owned_animal" else 1.0)
		else:
			draw_circle(point, 4.5, Design.INK)
			draw_circle(point, 3.0, Color("84eed0"))
			if marker.get("selected", false): draw_arc(point, 6, 0, TAU, 16, Color.WHITE, 1)
	if center.distance_to(origin) < unit * 2.0:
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
	var bar_start := origin + Vector2(-unit * 0.5, unit * 1.58)
	draw_line(bar_start, bar_start + Vector2(area.size.x / 4.0, 0), Design.INK, 4)
	draw_line(bar_start, bar_start + Vector2(area.size.x / 4.0, 0), Color.WHITE, 2)

func _draw_navigation(area: Rect2) -> void:
	if navigation.is_empty(): return
	var point: Vector2 = screen_point(navigation.position)
	if not point.is_finite(): return
	var radius := area.size.x * 0.5 - 13.0
	var origin: Vector2 = screen_point(navigation.get("origin", position_m))
	var bearing: Vector2 = (point - origin).normalized()
	if point.distance_to(area.get_center()) > radius:
		point = area.get_center() + area.get_center().direction_to(point) * radius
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

func _draw_dial(area: Rect2, origin: Vector2, radius: float) -> void:
	# A clipped textured polygon reuses the bounded terrain raster. Rebuild
	# texture coordinates only on resize, never on a pan or a zoom.
	if area != _dial:
		_dial = area
		_rim.clear()
		_uv.clear()
		for i in 80:
			var axis := Vector2.from_angle(TAU * i / 80.0)
			_rim.append(origin + radius * axis)
			_uv.append(Vector2.ONE * 0.5 + axis * 0.5)
	draw_circle(origin + Vector2.DOWN * 2, radius + 8, Color("04142055"), true, -1, true)
	draw_circle(origin, radius + 7.0, Color("241e31"))
	draw_arc(origin, radius + 4.0, 0, TAU, 48, Color("864934"), 4.0)
	for i in 8:
		var pin := (origin + Vector2.UP.rotated(TAU * i / 8.0) * (radius + 4)).round()
		draw_rect(Rect2(pin - Vector2(4,4), Vector2(8,8)), Color("321f2a"))
		draw_rect(Rect2(pin - Vector2(3,3), Vector2(6,6)), Color("df8940"))
		draw_rect(Rect2(pin - Vector2(2,2), Vector2(3,3)), Color("ffedac"))
	draw_arc(origin, radius + 5.0, 0, TAU, 96, Color("e2be78"), 1.4, true)
	draw_polygon(_rim, PackedColorArray([Color.WHITE]), _uv, terrain.texture)
	draw_circle(origin, radius, Color("0b283c45"))
	draw_arc(origin, radius, 0, TAU, 96, Color("8ba998"), 1.2, true)
	draw_arc(origin, radius * 0.5, 0, TAU, 60, Color("e4f9dd54"), 1, true)
	for tick in 32:
		var axis := Vector2.UP.rotated(TAU * tick / 32.0)
		var primary := tick % 8 == 0
		var length := 6.0 if primary else (3.0 if tick % 4 == 0 else 0.0)
		draw_line(origin + axis * (radius - length), origin + axis * (radius + 2.0),
			Color("ffdf96") if primary else Color("effcddbc"), 2.5 if primary else 1.0, true)
	var north := origin + Vector2.UP * radius
	draw_rect(Rect2(north - Vector2(10,10), Vector2(20,20)), Color("ca8048"))
	draw_rect(Rect2(north - Vector2(9,9), Vector2(18,18)), Color("103743"))
	draw_colored_polygon(PackedVector2Array([north + Vector2(-4, 8), north + Vector2(4, 8), north + Vector2(0, 14)]), Color("ffce73"))
	draw_string(get_theme_default_font(), north + Vector2(-10, 4), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("ffdf99"))
