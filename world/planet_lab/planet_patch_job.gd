extends RefCounted

const Layout = preload("res://world/planet_lab/planet_tile_layout.gd")
const Batch = preload("res://world/planet_lab/planet_mesh_batch.gd")
const MAX_WORKERS: int = 4
var body: Dictionary
var direction: Vector3
var view_direction := Vector3.ZERO
var previous_masks: Dictionary = {}
var previous_grids: Dictionary = {}
var reused_grids: int = 0
var available: Dictionary = {}
var result: Dictionary = {}
var masks: Dictionary = {}
var retained: Array[String] = []
var arriving: Array[String] = []
var retiring: Array[String] = []
var _missing: Array[Dictionary] = []
var duration_usec: int = 0
var selection_usec: int = 0
var mesh_usec: int = 0
var worker_count: int = 0
var _started: int
var _meshing_started: int
var _selection_task: int = -1
var _tasks: Array[int] = []
var _batches: Array[RefCounted] = []
# The terrain owns at most MAX_WORKERS private samplers. A job borrows
# them exclusively until its tasks have joined, including cancellation.
var pool: Array[RefCounted] = []


static func variant_key(tile: Dictionary) -> String:
	return "%s:%d" % [tile.id, tile.mask]


func start() -> void:
	_started = Time.get_ticks_usec()
	_selection_task = WorkerThreadPool.add_task(_select, false, "Planet tile selection")


func _select() -> void:
	result = Layout.new(body.radius).choose(direction, previous_masks, view_direction)
	# Compute the cover delta while the worker still owns the layout. No
	# nodes, physics handles or mutable mesh cache cross this boundary.
	for id: String in result:
		var tile: Dictionary = result[id]
		masks[id] = tile.mask
		if previous_masks.get(id, -1) == tile.mask:
			retained.append(id)
			continue
		arriving.append(id)
		if previous_grids.has(id): tile["grid"] = previous_grids[id]
		if available.has(variant_key(tile)): continue
		if tile.has("grid"): reused_grids += 1
		_missing.append(tile)
	for id: String in previous_masks:
		if masks.get(id, -1) != previous_masks[id]: retiring.append(id)
	selection_usec = Time.get_ticks_usec() - _started


func advance(blocking: bool = false, receiving_surface: RefCounted = null) -> bool:
	if _selection_task >= 0:
		if not blocking and not WorkerThreadPool.is_task_completed(_selection_task):
			return false
		WorkerThreadPool.wait_for_task_completion(_selection_task)
		_selection_task = -1
		_meshing_started = Time.get_ticks_usec()
		# Leave CPU headroom for physics, foliage and the fauna workers on
		# a moving surface. First arrival still uses the full worker cohort.
		var limit: int = MAX_WORKERS if blocking or previous_masks.is_empty() else 2
		worker_count = mini(_missing.size(), clampi(OS.get_processor_count() - 1, 1, limit))
		for index in range(worker_count):
			var batch: RefCounted
			if index < pool.size() and pool[index].body == body:
				batch = pool[index]
			else:
				batch = Batch.new()
				batch.body = body.duplicate(true)
				batch.prepare()
				if index < pool.size(): pool[index] = batch
				else: pool.append(batch)
			for tile_index in range(index, _missing.size(), worker_count):
				batch.tiles.append(_missing[tile_index])
			_batches.append(batch)
		# Finish all surface/noise resource setup on the owner thread before
		# any worker begins sampling. The batches share no mutable palette.
		for prepared: RefCounted in _batches:
			_tasks.append(WorkerThreadPool.add_task(prepared.run, false, "Planet mesh batch"))
	for task: int in _tasks:
		if not blocking and not WorkerThreadPool.is_task_completed(task):
			return false
	for task: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	for batch: RefCounted in _batches:
		Batch.SurfaceFactory.reuse_nearby_water(receiving_surface, batch.surface, direction)
	_release_batches()
	mesh_usec = Time.get_ticks_usec() - _meshing_started
	duration_usec = Time.get_ticks_usec() - _started
	return true


func try_join() -> bool:
	# Retire obsolete work without blocking or launching a mesh batch.
	if _selection_task >= 0 and not WorkerThreadPool.is_task_completed(_selection_task): return false
	for task: int in _tasks:
		if not WorkerThreadPool.is_task_completed(task): return false
	join()
	return true


func join() -> void:
	# Cancellation joins existing work without starting unused mesh batches.
	if _selection_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_selection_task)
		_selection_task = -1
	for task: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	_release_batches()


func _release_batches() -> void:
	for batch: RefCounted in _batches:
		batch.tiles.clear()
	_batches.clear()
