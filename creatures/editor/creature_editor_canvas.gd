extends Control
var editor: Node
var _hovered := -1


func _ready() -> void:
	mouse_exited.connect(func() -> void:
		_hovered = -1
		if is_instance_valid(editor): editor.clear_drop_model()
		queue_redraw()
	)


func _draw() -> void:
	if not is_instance_valid(editor) or editor._studio_mode != "body" or not is_instance_valid(editor._preview):
		return
	var camera: Camera3D = editor._camera
	var preview: Node3D = editor._preview
	var points := PackedVector2Array()
	for index in range(7):
		var handle := preview.get_node_or_null("BodyV4/SpineHandleV4_%d" % index) as Node3D
		if handle == null or camera.is_position_behind(handle.global_position): return
		points.append(camera.unproject_position(handle.global_position) - global_position)
	var focus: int = editor._drag_spine if editor._drag_spine >= 0 else _hovered
	if focus >= 0:
		# Project the actual cross-section, not a circle aligned to the screen.
		var t: float = editor.SpineProfile.get_segment(editor.blueprint, focus).t
		var section: Dictionary = editor.Surface.section(editor.blueprint, t)
		var arc := PackedVector2Array()
		for i in range(41):
			var angle := TAU * float(i) / 40.0
			var radial := Vector3(cos(angle) * section.radius.x, sin(angle) * section.radius.y, 0)
			arc.append(camera.unproject_position(preview.to_global(section.center + radial)) - global_position)
		draw_polyline(arc, Color("ffe9abbb"), 1.8, true)
	draw_polyline(points, Color("06232bd0"), 4.0, true)
	draw_polyline(points, Color("b4eee6cf"), 1.6, true)
	for i in points.size():
		var active: bool = i == editor.selected_body_segment or i == focus
		var color := Color("ffd075") if active else Color("98ebd8")
		var radius := 8.5 if active else 6.5
		draw_circle(points[i], radius + 1.8, Color("0d2634"), true, -1.0, true)
		draw_circle(points[i], radius, color, true, -1.0, true)
		draw_circle(points[i], radius - 2.2, Color("193a47"), true, -1.0, true)
		if active: draw_circle(points[i], 3.2, color, true, -1.0, true)


func _gui_input(event: InputEvent) -> void:
	if editor != null:
		if event is InputEventMouseMotion:
			var hit: int = -1
			if editor._studio_mode == "body" and not editor._orbiting and editor._drag_spine < 0:
				hit = editor._body_point_at(event.position + global_position)
			if hit != _hovered:
				_hovered = hit
				queue_redraw()
			mouse_default_cursor_shape = CURSOR_DRAG if hit >= 0 else CURSOR_ARROW
		editor.call("handle_canvas_input", event)
		accept_event()


func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if editor == null or not (data is Dictionary) or not data.has("creature_part"):
		return false
	return bool(editor.call("preview_drop", str(data["creature_part"]), at_position + global_position))


func _drop_data(at_position: Vector2, data: Variant) -> void:
	editor.call("drop_part", str(data["creature_part"]), at_position + global_position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and is_instance_valid(editor):
		editor.clear_drop_model()
