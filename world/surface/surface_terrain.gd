extends "res://world/planet_lab/adaptive_sphere_tiles.gd"

## All attached objects share the terrain's body-fixed floating origin.
signal origin_changed(previous: Array, current: Array)
var presentation: RefCounted
var _landing: bool = false


func begin_landing(direction: Vector3) -> void:
	# SessionFlow holds the player still and keeps its sky visible. Use the
	# worker normally, without joining it on the first frame.
	_landing = true
	stream_at(direction)


func configure(descriptor: Dictionary) -> void:
	super.configure(descriptor)
	surface = preload("res://world/surface/planet_surface_factory.gd").create(descriptor)
	if descriptor.get("surface_generation") in ["living_planet_v1", "living_planet_v2"]:
		presentation = preload("res://world/surface/visuals/living_surface_materials.gd").new()
		presentation.setup(self)


func _process(delta: float) -> void:
	if _landing:
		# Let cheap patches share the same 4 ms budget until first publication.
		advance_streaming(delta, 128)
		if not leaves.is_empty():
			_finish_transition()
			_landing = false
	else:
		super._process(delta)
	if presentation != null:
		presentation.advance(delta)


func rebase(new_origin: Array) -> void:
	var previous: Array = origin.duplicate()
	super.rebase(new_origin)
	if presentation != null:
		presentation.rebase(new_origin)
	origin_changed.emit(previous, origin)
