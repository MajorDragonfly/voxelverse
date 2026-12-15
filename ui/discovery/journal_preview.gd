extends SubViewportContainer
## One selected creature, using the same renderer as wildlife. No world actors.

const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const ORBIT_ELEVATION: float = 0.30
const Design = preload("res://ui/design/design_system.gd")

var viewport: SubViewport
var _pivot: Node3D
var _camera: Camera3D
var _model: Node3D
var _center := Vector3.ZERO
var _bounds := AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
var _radius: float = 2.0
var _angle: float = 0.65
var _zoom: float = 1.0
var _environment: Environment


func _ready() -> void:
	stretch = true
	custom_minimum_size = Vector2(0, 230)
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	preload("res://ui/discovery/journal_presentation.gd").bind(self, "tooltip_text", "Mit gedrückter linker Maustaste drehen · Mausrad zum Zoomen")
	viewport = SubViewport.new()
	viewport.size = Vector2i(600, 300)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	_environment = environment.environment
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Design.INK.lerp(Design.PANEL, 0.6)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Design.TEXT
	environment.environment.ambient_light_energy = 0.7
	viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, -32, 0)
	light.light_energy = 1.1
	light.light_color = Color("fff0d5")
	viewport.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-16, 135, 0)
	fill.light_energy = 0.38
	fill.light_color = Color("a9cbb8")
	viewport.add_child(fill)
	_pivot = Node3D.new()
	viewport.add_child(_pivot)
	_camera = Camera3D.new()
	_camera.fov = 38
	_camera.current = true
	viewport.add_child(_camera)
	resized.connect(_frame_camera)
	visibility_changed.connect(_update_rendering)
	gui_input.connect(_on_gui_input)


func show_blueprint(blueprint: Dictionary) -> void:
	clear()
	_angle = 0.65
	_zoom = 1.0
	_model = Preview.new()
	_model.set("blueprint", blueprint.duplicate(true))
	# Avoid editor handles and collision; setting the data before ready builds once.
	_model.set("show_spine_handles", false)
	_pivot.add_child(_model)
	_fit_model()


func _fit_model() -> void:
	var boxes: Array[AABB] = []
	_collect_bounds(_model, Transform3D.IDENTITY, boxes)
	var bounds := AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	if not boxes.is_empty():
		bounds = boxes[0]
		for index in range(1, boxes.size()):
			bounds = bounds.merge(boxes[index])
	_center = bounds.get_center()
	_bounds = bounds
	_radius = maxf(bounds.size.length() * 0.5, 0.5)
	_frame_camera()
	_update_rendering()


func show_part(part_id: String, unlocked: bool = true, thumbnail: bool = false) -> void:
	const Parts = preload("res://creatures/editor/creature_part_library.gd")
	const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
	const Geometry = preload("res://creatures/editor/creature_part_geometry.gd")
	const Surface = preload("res://creatures/editor/creature_sculpt_surface.gd")
	var definition: Dictionary = Parts.get_part(part_id)
	clear()
	if definition.is_empty():
		return
	var category: String = str(definition.get("category", ""))
	# Definitions are also used by the editor; category lives in the catalog.
	if category.is_empty():
		for section in Parts.get_categories():
			for candidate in Parts.get_parts_for_category(str(section["id"])):
				if candidate["id"] == part_id:
					category = str(section["id"])
	var blueprint: Dictionary = Blueprint.create_default()
	blueprint["parts"] = []
	_angle = -2.55
	_zoom = 1.0
	if category in ["body", "paint"]:
		if category == "body": Blueprint.set_body_part(blueprint, part_id)
		else: Blueprint.set_paint_part(blueprint, part_id)
		show_blueprint(blueprint)
		_angle = -2.55
	else:
		_model = Node3D.new()
		_model.set_meta("skin_blueprint", blueprint)
		if thumbnail: _model.set_meta("catalog_thumbnail", true)
		_pivot.add_child(_model)
		if category in ["feet", "hands"]:
			Geometry._terminal(_model, part_id, Surface.colors(blueprint)[0], Color("e3d5b0"))
		else:
			Geometry.build(_model, definition, {"part_id": part_id, "category": category, "part_revision": Geometry.Revisions.current_revision(part_id)}, blueprint)
	if not unlocked:
		_silhouette(_model)
		# Contrast reveals only the outline; no hidden anatomy colors or metrics.
		_environment.background_color = Design.EDGE if thumbnail else Design.MUTED.darkened(0.22)
	_fit_model()


func _silhouette(node: Node) -> void:
	# Voxel clusters use MultiMeshInstance3D, single details use MeshInstance3D.
	# Both must be opaque silhouettes for undiscovered parts.
	if node is GeometryInstance3D:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# Locked anatomy keeps its established flat, non-revealing material.
		material.albedo_color = Color("080f18")
		node.material_override = material
	for child in node.get_children():
		_silhouette(child)


func clear() -> void:
	if _environment != null:
		_environment.background_color = Design.INK.lerp(Design.PANEL, 0.6)
	if is_instance_valid(_model):
		_pivot.remove_child(_model)
		_model.queue_free()
	_model = null
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _collect_bounds(node: Node, parent_transform: Transform3D, boxes: Array[AABB]) -> void:
	var transform: Transform3D = parent_transform
	if node is Node3D:
		transform = parent_transform * node.transform
	if node is VisualInstance3D:
		boxes.append(transform * node.get_aabb())
	if node is CollisionObject3D:
		node.collision_layer = 0
		node.collision_mask = 0
	for child in node.get_children():
		_collect_bounds(child, transform, boxes)


func _frame_camera() -> void:
	if _camera == null:
		return
	var aspect: float = maxf(size.x, 1.0) / maxf(size.y, 1.0)
	var tangent: float = tan(deg_to_rad(_camera.fov * 0.5))
	var direction := Vector3(sin(_angle), ORBIT_ELEVATION, cos(_angle)).normalized()
	# Fit the whole yaw orbit: dragging changes direction, never the zoom.
	var distance: float = _orbit_fit_distance(aspect, tangent) * 1.12 * _zoom
	_camera.far = maxf(distance + _radius * 4.0, 100.0)
	# A responsive layout can resize the viewport while its camera is
	# between parents. Fit in local space even during that notification.
	_camera.transform = Transform3D(Basis.IDENTITY, _center + direction * distance).looking_at(_center)
	if is_instance_valid(_model) and is_visible_in_tree():
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _orbit_fit_distance(aspect: float, tangent: float) -> float:
	# Each corner sweeps a horizontal circle. Maximize its perspective-frustum
	# requirements over that circle, independent of the current viewing angle.
	# This stays tighter than a sphere, especially for long bodies in wide panels.
	var elevation := Vector2(1.0, ORBIT_ELEVATION).normalized()
	var horizontal_factor: float = Vector2(1.0 / (tangent * aspect), elevation.x).length()
	var distance: float = 0.5
	for corner in range(8):
		var offset: Vector3 = _bounds.get_endpoint(corner) - _center
		var radius: float = Vector2(offset.x, offset.z).length()
		distance = maxf(distance, radius * horizontal_factor + offset.y * elevation.y)
		# Both vertical frustum planes; height and camera depth share the yaw.
		for side in [-1.0, 1.0]:
			var height: float = offset.y * (elevation.y + side * elevation.x / tangent)
			var sweep: float = radius * absf(elevation.x - side * elevation.y / tangent)
			distance = maxf(distance, height + sweep)
	return distance


func _update_rendering() -> void:
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_visible_in_tree() and is_instance_valid(_model) else SubViewport.UPDATE_DISABLED


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_angle -= event.relative.x * 0.012
		_frame_camera()
		accept_event()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = maxf(_zoom * 0.9, 0.65)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = minf(_zoom * 1.1, 2.0)
		else:
			return
		_frame_camera()
		accept_event()
