extends VBoxContainer
## A cell cursor only. The builder owns every mutation and its undo step.
const Parts = preload("res://civilization/buildings/building_part_library.gd")
const Placement = preload("res://civilization/buildings/building_placement.gd")
const Text = preload("res://civilization/buildings/building_editor_text.gd")
const Design = preload("res://ui/design/design_system.gd")

var material_id: String = "block_brick"
var edge: float = 1.0
var cursor := MeshInstance3D.new()
var _swatches := {}
var _sizes := {}
var _material := StandardMaterial3D.new()


func install(world: Node3D) -> void:
	cursor.name = "BlockPreview"
	cursor.mesh = BoxMesh.new()
	cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cursor.material_override = _material
	cursor.hide()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	world.add_child(cursor)
	hide()
	_header("BEDITOR_BLOCKS_MATERIAL")
	var grid := GridContainer.new()
	grid.columns = 2
	add_child(grid)
	for definition: Dictionary in Parts.get_parts_for_category(Parts.CATEGORY_BLOCK):
		var id: String = definition.id
		var b := _button(grid, "Block_" + id)
		Text.bind(b, "text", Text.part(id))
		Text.bind(b, "tooltip_text", Text.part(id, "description"))
		b.pressed.connect(_choose_material.bind(id))
		_swatches[id] = b
	_header("BEDITOR_BLOCKS_SIZE")
	var sizes := HBoxContainer.new()
	add_child(sizes)
	for value: float in [.5, 1.0, 2.0]:
		var button := _button(sizes, "Edge%d" % int(value * 100))
		button.text = str(value).trim_suffix(".0") + " m"
		button.pressed.connect(_choose_edge.bind(value))
		_sizes[value] = button
	var help := Label.new()
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_color_override("font_color", Design.MUTED)
	help.add_theme_font_size_override("font_size", 14)
	Text.bind(help, "text", "BEDITOR_BLOCKS_TIP")
	add_child(help)
	_choose_edge(edge)
	_choose_material(material_id)


func _header(key: String) -> void:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Design.ACCENT)
	Text.bind(label, "text", key)
	add_child(label)


func _button(container: Control, id: String) -> Button:
	var button := Button.new()
	button.name = id
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 34
	button.add_theme_font_size_override("font_size", 14)
	container.add_child(button)
	return button


func _choose_material(id: String) -> void:
	material_id = id
	for key: String in _swatches:
		var b: Button = _swatches[key]
		var color: Color = Parts.get_part(key).geometry[0].color
		var box := Design.box(Design.PRESSED if key == id else Design.INK, Design.SOCIAL if key == id else Design.EDGE, 4)
		box.border_color = color
		box.border_width_left = 12
		b.add_theme_stylebox_override("normal", box)
		b.add_theme_color_override("font_color", Design.SOCIAL if key == id else Design.TEXT)
		if key == id: _material.albedo_color = Color(color.lightened(.38), .63)


func _choose_edge(size_m: float) -> void:
	edge = size_m
	cursor.scale = Vector3.ONE * (edge + .012)
	for key: float in _sizes:
		_sizes[key].add_theme_stylebox_override("normal",
			Design.box(Design.PRESSED if edge == key else Design.INK, Design.SOCIAL if edge == key else Design.EDGE, 4))


func target(blueprint: Dictionary, camera: Camera3D, pixel: Vector2) -> Dictionary:
	var hit := Placement.pick(blueprint, camera, pixel)
	var aim: Vector3
	if hit.is_empty():
		var ground: Variant = Plane(Vector3.UP, 0).intersects_ray(camera.project_ray_origin(pixel), camera.project_ray_normal(pixel))
		if ground == null or Vector3(ground).length() > 80.0: return {}
		aim = ground
	else:
		aim = hit.point + hit.normal * (edge * .499)
	# Cell corners share the same origin at all three block sizes. Bias the
	# contact axis outwards on a face so exact shared edges stay deterministic.
	var corner: Vector3 = (aim / edge).floor() * edge
	var position := corner + Vector3(edge * .5, 0, edge * .5)
	return {"position": position, "hit": hit.get("index", -1)}


func point_at(blueprint: Dictionary, camera: Camera3D, pixel: Vector2) -> void:
	var cell := target(blueprint, camera, pixel)
	cursor.visible = not cell.is_empty()
	if cursor.visible: cursor.position = cell.position + Vector3.UP * edge * .5


func occupied(blueprint: Dictionary, position: Vector3) -> bool:
	var candidate := AABB(position - Vector3(.5, 0, .5) * edge, Vector3.ONE * edge).grow(-.001)
	for part: Dictionary in blueprint.parts:
		if not str(part.part_id).begins_with("block_"): continue
		var transform := Transform3D(Basis.from_euler(part.rotation * PI / 180.0), part.position)
		var bounds := AABB(Vector3(-.5, 0, -.5) * part.scale, part.scale)
		if candidate.intersects(transform * bounds): return true
	return false
