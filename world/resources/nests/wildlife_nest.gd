extends Node3D
## A wildlife landmark, never a player respawn point or a second group owner.
const Visuals = preload("res://world/visuals/scenery/resource_visual_factory.gd")
const Text = preload("res://core/localization/ui_text.gd")
var label: Label3D
var colony: Dictionary
var living_members: int = 0
var _hitbox: StaticBody3D

func setup(value: Dictionary, profile: Dictionary, biome: String, prepared: ArrayMesh = null) -> void:
	var geometry := prepared if prepared != null else Visuals.nest(int(value.seed), 1.7, 0.25, 32, 2, 0.12, profile, biome)
	show_landmark(value, geometry)
	set_scannable(true)


# Keep this exact mesh through approach, scanning and retreat. Only a
# confirmed floor may enable the query layer and expose the scanner target.
func show_landmark(value: Dictionary, geometry: ArrayMesh) -> void:
	colony = value
	var visual := MeshInstance3D.new()
	visual.mesh = geometry
	add_child(visual)


func set_scannable(enabled: bool) -> void:
	if enabled:
		if _hitbox == null: _build_scanner()
		_hitbox.collision_layer = 4
		add_to_group(&"wildlife_nest")
	elif _hitbox != null:
		_hitbox.collision_layer = 0
		remove_from_group(&"wildlife_nest")
		label.hide()


func _build_scanner() -> void:
	_hitbox = StaticBody3D.new()
	_hitbox.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 1.55
	cylinder.height = 0.9
	shape.shape = cylinder
	shape.position.y = 0.45
	_hitbox.add_child(shape)
	add_child(_hitbox)
	label = Label3D.new()
	label.position.y = 2.1
	label.font_size = 28
	label.pixel_size = 0.007
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.modulate = Color(0.98, 0.84, 0.56)
	label.hide()
	add_child(label)

func refresh(player: Node3D, living: int) -> void:
	living_members = living
	var scanner: Node = player.get_node_or_null("CreatureScanner") if is_instance_valid(player) else null
	label.visible = scanner != null and scanner.active() and scanner.target == self
	if label.visible:
		var species: String = _species_name()
		label.text = Text.format_text("LIVING_NEST", {"species": species, "count": living}) if scanner.known else Text.text("LIVING_NEST_UNKNOWN")

func _species_name() -> String:
	# Legacy generated display names append the dietary/AI role. Present the
	# species only; never rewrite the authoritative colony or resident blueprint.
	var species: String = str(colony.get("name", "")).strip_edges()
	var separator: int = species.rfind(" · ")
	if separator >= 0 and _is_role(species.substr(separator + 3)):
		species = species.left(separator).strip_edges()
	return Text.text("LIVING_NEST_SPECIES_UNKNOWN") if _is_role(species) else species

static func _is_role(value: String) -> bool:
	return value.strip_edges().to_lower() in ["", "grazer", "predator", "scavenger", "forager", "herbivore", "carnivore", "pflanzenfresser", "fleischfresser", "aggressiv"]

# Only the appearance is staged. The current floor and colony are always
# resolved again on the next population update before a physical nest exists.
class Preparation extends RefCounted:
	var _task := -1
	var _target := ""
	var _seed := 0
	var _palette: Dictionary = {}
	var _arrays: Array = []
	var _mesh: ArrayMesh

	func accepts(id: String) -> bool:
		return _task < 0 and (_mesh == null or _target == id)

	func request(id: String, seed_value: int, profile: Dictionary, biome: String) -> ArrayMesh:
		if _task >= 0: return null
		if _mesh != null:
			if id != _target or _seed != seed_value: return null
			var result := _mesh
			discard_unused()
			return result
		_target = id
		_seed = seed_value
		_palette = Visuals.species(profile, biome, seed_value).palette.duplicate(true)
		_task = WorkerThreadPool.add_task(_build, false, "Wildlife nest surface")
		if _task >= 0: return null
		discard_unused()
		return Visuals.nest(seed_value, 1.7, 0.25, 32, 2, 0.12, profile, biome)

	func _build() -> void:
		_arrays = Visuals.nest_data(_seed, 1.7, 0.25, 32, 2, 0.12, _palette)

	func receive() -> bool:
		if _task < 0 or not WorkerThreadPool.is_task_completed(_task): return false
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_mesh = Visuals.Voxels.materialize(_arrays)
		_arrays = []
		_palette = {}
		return true

	func discard_unused() -> void:
		if _task >= 0: return
		_mesh = null
		_target = ""
		_palette = {}
		_arrays = []

	func close() -> void:
		if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		discard_unused()
