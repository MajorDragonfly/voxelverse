extends Node3D
## Stable house sites with a silhouette for each age.
const Architecture = preload("res://world/tribe/settlement_architecture.gd")
const Forms = preload("res://world/tribe/village_dressing.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
var screen_labels := false
var _plumes: Array[MultiMeshInstance3D] = []
var _smoke_time := 0.0
var _signature: String = ""
var _waiting_clear: Dictionary = {}
const LABEL_HIDE_DISTANCE: float = 70.0
const LABEL_SHOW_DISTANCE: float = 60.0
var _captions: Dictionary = {}
var _caption_clock: float = 0.0

func _ready() -> void:
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		for label: Label3D in _captions.values():
			label.text = Text.text(label.get_meta("home_caption"))


func _process(delta: float) -> void:
	_caption_clock -= delta
	if _caption_clock > 0.0: return
	_caption_clock = 0.25
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null: return
	for building: Node3D in _captions:
		var label: Label3D = _captions[building]
		var distance: float = camera.global_position.distance_to(building.global_position)
		if label.visible and distance > LABEL_HIDE_DISTANCE: label.hide()
		elif not label.visible and distance < LABEL_SHOW_DISTANCE: label.show()

func hearth_step(delta: float) -> void:
	if delta <= 0.0 or _plumes.is_empty(): return
	_smoke_time += delta
	for i in _plumes.size(): Forms.drift(_plumes[i], _smoke_time + 2.31 * i, 0.82)

func sync(data: Dictionary, actors: Dictionary) -> void:
	if Space.adapter(self) != null:
		global_position = Space.resolve(self, data.anchor)
		global_basis = Space.frame(self, global_position)
		Space.track(self, str(data.id) + ":buildings")

	var phase := Architecture.era(self)
	var antique := Architecture.antiquity(data, phase)
	var signature: String = JSON.stringify([phase, antique, data["housing"]["homes"]])
	if signature == _signature:
		return
	_signature = signature
	_waiting_clear.clear()
	_plumes.clear()
	_captions.clear()
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for shelter: Dictionary in data["housing"]["homes"]:
		var building := StaticBody3D.new()
		building.name = shelter["id"].validate_node_name()
		building.collision_layer = 1
		building.collision_mask = 0
		add_child(building)
		building.global_position = Forms.ground_site(self, Space.resolve(self, shelter["position"]))
		building.global_basis = Space.frame(self, building.global_position)
		# Older decorative huts could contain a resident or overlap its capsule.
		# Keep that exact saved position; enable walls once the resident walks out.
		if _occupied(shelter, actors):
			building.collision_layer = 0
			_waiting_clear[building] = shelter
		add_model(building, shelter["kind"], true, phase, _captions.size(), antique)
		var tent: bool = shelter["kind"] == "tent"
		if phase >= 3 and not tent:
			var chimney: Vector3 = Architecture.flue(_captions.size()) + Vector3.UP * 0.73
			_plumes.append(Forms.new().chimney(building, chimney))
		var label := Label3D.new()
		if screen_labels: label.layers = 0
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		var key := Architecture.caption(phase, tent, antique)
		label.set_meta("home_caption", key)
		label.text = Text.text(key)
		label.position = Vector3.UP * (Architecture.roof_height(phase, tent, antique) + 0.52)
		label.font_size = 26
		label.pixel_size = 0.014
		label.modulate = Color("edd5a8")
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		building.add_child(label)
		_captions[building] = label
	_caption_clock = 0.0
	set_process(not _captions.is_empty())

## Shared by finished homes and the collision-free placement ghost.
func add_model(building: Node3D, kind: String, with_collision: bool = true, phase: int = 0, variant: int = 0, antique := true) -> void:
	if phase == 0: phase = Architecture.era(self)
	var tent: bool = kind == "tent"
	var walls := not tent or phase > 1
	var wall := Color("f2d6a5") if phase == 2 and antique else Color("a7876c") if phase > 1 else Color("957049")
	_part(building, Vector3(-1, 0.85, 0), Vector3(0.15, 1.7, 2.1), wall, with_collision, walls)
	_part(building, Vector3(1, 0.85, 0), Vector3(0.15, 1.7, 2.1), wall, with_collision, walls)
	_part(building, Vector3(0, 0.85, -1), Vector3(2.1, 1.7, 0.15), wall, with_collision, walls)
	# Open 1.6m doorway, facing +Z; walls and lintel agree with the model.
	for side in [-1, 1]:
		_part(building, Vector3(side * 0.95, 0.85, 1), Vector3(0.3, 1.7, 0.15), wall, with_collision, walls)
	_part(building, Vector3(0, 2.0, 1), Vector3(2.1, 0.3, 0.15), wall, with_collision, walls)
	_part(building, Vector3(0, 2.25, 0), Vector3(2.5, 0.23, 2.4), wall, with_collision, false)
	Architecture.dress(building, phase, tent, variant, antique)
	if not tent and phase >= 2 and with_collision:
		var width := Architecture.width(phase)
		var height := Architecture.cornice(phase) - Architecture.UPPER_BASE
		_part(building, Vector3.UP * (Architecture.UPPER_BASE + height * 0.5), Vector3(width, height, width), wall, true, false)


func clear_entrances(actors: Dictionary) -> void:
	for building: StaticBody3D in _waiting_clear.keys():
		if not _occupied(_waiting_clear[building], actors):
			building.collision_layer = 1
			_waiting_clear.erase(building)

func _occupied(shelter: Dictionary, actors: Dictionary) -> bool:
	for actor: Node3D in actors.values():
		if Housing.contains(shelter, Space.encode(self, actor.global_position)):
			return true
	return false

func _part(building: Node3D, offset: Vector3, size: Vector3, color: Color, collision: bool, visible_mesh: bool = true) -> void:
	if visible_mesh:
		var visual := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		visual.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.95
		visual.material_override = material
		visual.position = offset
		building.add_child(visual)
	if collision:
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collider.shape = shape
		collider.position = offset
		building.add_child(collider)
