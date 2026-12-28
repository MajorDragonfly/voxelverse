extends RefCounted
## One detached skin at a time. No actor, save record or world position is
## reserved. Selection, collision and ownership are evaluated at spawn time.
const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Sculpt = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Voxels = preload("res://creatures/editor/creature_voxel_mesh.gd")
const Ears = preload("res://creatures/editor/creature_ear_geometry.gd")
var _ears := {}
var _task: int = -1
var _design: Dictionary = {}
var _input: Dictionary = {}
var _result: Dictionary = {}
var _parts: Dictionary = {}
var _uploads: Array = []
var published_part: bool = false


func request(design: Dictionary) -> bool:
	if Preview.cached_skin(design) != null: return true
	if _task >= 0 or not _design.is_empty(): return false
	_design = design.duplicate(true)
	_parts = Preview.PartGeometry.missing_primitives(_design, _ears)
	_input = Sculpt.capture_skin(design.duplicate(true))
	_task = WorkerThreadPool.add_task(_build, false, "Wildlife voxel surface")
	if _task >= 0: return false
	# If submission fails, the preview can still use its synchronous path.
	_clear()
	return true


func _build() -> void:
	for key: String in _ears:
		var plan: Dictionary = _ears[key]
		_ears[key] = Ears.Raster.surface_data(plan.recipe, plan.skin, plan.accent, plan.shape, plan.side)
	_result = Sculpt.skin_data(_input)
	for key: String in _parts:
		var request: Dictionary = _parts[key]
		_parts[key] = Voxels.primitive_data(request.size, request.kind)


func worker_busy() -> bool:
	return _task >= 0 and not WorkerThreadPool.is_task_completed(_task)


func receive() -> bool:
	published_part = false
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return false
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_uploads = _parts.keys()
	elif _uploads.is_empty() and _result.is_empty():
		return false
	# Two small uploads per frame. The final skin acts as a ready flag,
	# so an actor can never see a partially prepared body.
	if not _ears.is_empty():
		var key: String = _ears.keys()[0]
		Ears.publish(key, _ears[key])
		_ears.erase(key)
		published_part = true
		return false
	if not _uploads.is_empty():
		for index in mini(2, _uploads.size()):
			var key: String = _uploads.pop_back()
			Voxels.publish_primitive(key, _parts[key])
			_parts.erase(key)
		published_part = true
		return false
	if not _result.is_empty() and Preview.cached_skin(_design) == null:
		Preview.remember_skin(_design, Voxels.materialize(_result))
	_clear()
	return true


func close() -> void:
	if _task >= 0: WorkerThreadPool.wait_for_task_completion(_task)
	_clear()


func _clear() -> void:
	_task = -1
	_design = {}
	_input = {}
	_result = {}
	_parts = {}
	_ears.clear()
	_uploads.clear()
	published_part = false
