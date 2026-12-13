extends RefCounted
## One detached skin at a time. No actor, save record or world position is
## reserved. Selection, collision and ownership are evaluated at spawn time.
const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Sculpt = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Voxels = preload("res://creatures/editor/creature_voxel_mesh.gd")
var _task: int = -1
var _design: Dictionary = {}
var _input: Dictionary = {}
var _result: Dictionary = {}


func request(design: Dictionary) -> bool:
	if Preview.cached_skin(design) != null: return true
	if _task >= 0: return false
	_design = design.duplicate(true)
	_input = Sculpt.capture_skin(design.duplicate(true))
	_task = WorkerThreadPool.add_task(_build, false, "Wildlife voxel surface")
	if _task >= 0: return false
	# If submission fails, the preview can still use its synchronous path.
	_clear()
	return true


func _build() -> void:
	_result = Sculpt.skin_data(_input)


func receive() -> bool:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task): return false
	WorkerThreadPool.wait_for_task_completion(_task)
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
