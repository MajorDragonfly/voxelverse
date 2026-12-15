extends Node3D
## Cosmetic undergrowth on the current solid cover. No save data, game targets,
## physics objects, or additional requests to the terrain streamer.
const Cube = preload("res://world/space/cube_sphere.gd")
const Assets = preload("res://world/visuals/scenery/authored_environment_assets.gd")
const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
const Forms = preload("res://world/surface/visuals/verge_forms.gd")
const Shade = preload("res://world/surface/visuals/verge.gdshader")
const MAX_PAGES := Scatter.PAGE_COUNT
const RADIUS := 90.0
const SEARCH_MARGIN := 12.0
const ARRIVAL_RADIUS := 40.0
const EDGE := 0.3
# verge.gdshader reaches zero at 68 m from each individual root. Keep an
# extra metre for rounding and retain all instances for a fast zoom back.
const ROOT_FADE_END := 68.0

var trail: MultiMeshInstance3D
var _surface: RefCounted
var _terrain: Node3D
var _player: CharacterBody3D
var _nest: Node3D
var _sun: DirectionalLight3D
var _weather: Node
var _state: Node
var _job: RefCounted
var _task := -1
var _pending := ""
var _pending_node: Node3D
var _wanted := {}
var _near_ids: Array[String] = []
var _search_center := Vector3.ZERO
var _search_revision := -1
var _deferred := false
var _pages := {}
var _restitch := {}
var _replaced := 0
var _meshes := {}
var _next_form := 0
var _green := ShaderMaterial.new()
var _flight := ShaderMaterial.new()
var _slots := PackedFloat32Array()
var _timer := 0.0
var _last := Vector3.ZERO
var _wake := Vector3.ZERO
var _breeze := 1.0
var _air := 0.0
var _max_us := 0
var _worker_us := 0
var _published := 0
var _stale := 0
var _street: Node3D

func street_cover(street: Node3D, installed: bool) -> void:
	if not installed and street != _street: return
	_street = street if installed else null
	for mat: ShaderMaterial in [_green, _flight]:
		mat.set_shader_parameter("home_clearance", 11.5 if installed else 4.0)

func configure(surface: RefCounted, actor: CharacterBody3D, nest: Node3D, sun: DirectionalLight3D) -> void:
	_surface = surface
	_terrain = surface.terrain
	_player = actor
	_nest = nest
	_sun = sun
	_job = Scatter.new(_terrain.surface.body)

func _ready() -> void:
	add_to_group(&"home_meadow")
	process_priority = 114
	_state = get_node("/root/GameState")
	_last = _player.global_position
	_wake = _last
	_slots.resize(MAX_PAGES)
	_green.shader = Shade
	_flight.shader = Shade
	_flight.set_shader_parameter("insects", true)
	_surface.origin_shifted.connect(_rebase)
	trail = preload("res://world/surface/visuals/footfall_trail.gd").new()
	trail.configure(_player, _nest, _terrain)
	add_child(trail)
	get_node("/root/AudioManager").director.stride_contact.connect(trail.contact)

func _rebase(shift: Vector3) -> void:
	trail.rebase(shift)
	_wake += shift
	_last += shift
	_search_revision = -1
	for page: Dictionary in _pages.values():
		page.root.global_position = Cube.local_position(page.anchor, _terrain.origin)
	_timer = 0.0

func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_terrain) or not is_instance_valid(_nest): return
	var start := Time.get_ticks_usec()
	# Warm at most one shared silhouette per loading frame. A first visit
	# to a reed bank or scree field then needs only the new instance data.
	if _next_form < Scatter.Form.size() and get_node("/root/SessionFlow").loading:
		if not _meshes.has(_next_form): _meshes[_next_form] = Forms.new().build(_next_form)
		_next_form += 1
	var dt: float = _state.simulation_delta(delta)
	var position_now := _player.global_position
	if position_now.distance_squared_to(_last) > 16.0:
		_wake = position_now
		_timer = 0.0
	_wake = _wake.lerp(position_now, 1.0 - exp(-dt * 6.0))
	_last = position_now
	_timer -= delta
	# Keep player motion and fades live even on a terrain handoff. Delay
	# scenery work by at most one frame, never indefinitely at low FPS.
	_deferred = not _deferred and _terrain.heavy_stream_frame == Engine.get_process_frames()
	if _timer <= 0.0 and not _deferred:
		_timer = 0.18
		_focus()
		_clearings()
		if not is_instance_valid(_weather): _weather = get_tree().get_first_node_in_group(&"campaign_weather")
		if is_instance_valid(_weather):
			var sample: Dictionary = _weather.snapshot()
			_breeze = flight_activity(sample)
	if not _deferred: _stream()
	trail.advance(dt)
	_animate(dt)
	_max_us = maxi(_max_us, Time.get_ticks_usec() - start)

static func flight_activity(sample: Dictionary) -> float:
	if not sample.get("atmosphere_present", true) or sample.get("preview", false): return 0.0
	var rain := float(sample.get("precipitation", 0.0))
	return (1.0 - smoothstep(0.06, 0.42, rain)) * (1.0 - smoothstep(7.5, 14.0, float(sample.get("wind_mps", 0.0))))

# The farthest actual root covers off-centre tiles and steep cliffs.
# Resolve this once per worker result, without reading geometry back.
static func page_reach_squared(radius_squared: float) -> float:
	var reach := ROOT_FADE_END + 1.0 + sqrt(radius_squared)
	return reach * reach

func _animate(dt: float) -> void:
	var changed := false
	var camera := get_viewport().get_camera_3d()
	var eye := camera.get_camera_transform().origin if camera != null else Vector3.ZERO
	for page: Dictionary in _pages.values():
		var holder: Node3D = page.root
		var in_range := camera == null or holder.global_position.distance_squared_to(eye) <= float(page.reach_squared)
		if holder.visible != in_range: holder.visible = in_range
		if _slots[page.slot] < 1.0:
			_slots[page.slot] = minf(1.0, _slots[page.slot] + dt / EDGE)
			changed = true
	_air = move_toward(_air, _breeze, dt * 1.4)
	var elevation := _sun.global_basis.z.dot(_player.up_direction)
	_flight.set_shader_parameter("dusk", 1.0 - smoothstep(-0.15, 0.15, elevation))
	_flight.set_shader_parameter("flight", _air)
	for mat: ShaderMaterial in [_green, _flight]:
		Assets.apply_meadow_motion(mat)
		mat.set_shader_parameter("walker", _last)
		mat.set_shader_parameter("wake", _wake)
		mat.set_shader_parameter("home", _nest.global_position)
		if changed: mat.set_shader_parameter("growth", _slots)

func _clearings() -> void:
	var clear := PackedVector4Array()
	clear.resize(8)
	var index := 0
	for nest: Node3D in get_tree().get_nodes_in_group(&"wildlife_nest"):
		if index == clear.size(): break
		if nest.global_position.distance_squared_to(_last) > RADIUS * RADIUS: continue
		var p := nest.global_position
		clear[index] = Vector4(p.x, p.y, p.z, 1.82)
		index += 1
	_green.set_shader_parameter("clearings", clear)
	_flight.set_shader_parameter("clearings", clear)

func _focus() -> void:
	_wanted.clear()
	var priorities := {}
	# Published terrain has CPU triangles before acquiring one of the
	# 24 physics slots. Stream flora independently, using the same node
	# across the shape transition to avoid a second publication.
	# Within the margin every eligible page must have been inside the
	# previous expanded sphere. Keep IDs only, never retired mesh owners.
	var rebuild := _search_revision != int(_terrain.updates) or _last.distance_squared_to(_search_center) >= SEARCH_MARGIN * SEARCH_MARGIN
	if rebuild:
		_search_revision = _terrain.updates
		_search_center = _last
		_near_ids.clear()
	var candidates: Array = _terrain.leaves.keys() if rebuild else _near_ids
	for id: String in candidates:
		var tile: Dictionary = _terrain.leaves[id]
		if not tile.has("node") or not (tile.has("shape") or tile.has("collision_faces")): continue
		var distance: float = tile.node.global_position.distance_squared_to(_last)
		if rebuild and distance <= (RADIUS + SEARCH_MARGIN) * (RADIUS + SEARCH_MARGIN):
			_near_ids.append(id)
		if distance > RADIUS * RADIUS: continue
		_wanted[id] = tile.node
		priorities[id] = distance
	# When the active cover is larger than our budget, do not let an old
	# far page starve the next near one. Small bias prevents boundary churn.
	if _wanted.size() > MAX_PAGES:
		_trim(priorities)
	for id: String in _pages.keys():
		var page: Dictionary = _pages[id]
		if _wanted.has(id):
			if _wanted[id] == page.tile: continue
			if _terrain.leaves[id].anchor == page.anchor:
				# Same physical patch, new edge stitching. Keep the existing
				# vegetation and growth slot until its new triangles are ready.
				page.tile = _wanted[id]
				_restitch[id] = true
				continue
		_restitch.erase(id)
		page.root.queue_free()
		_slots[page.slot] = 0.0
		_pages.erase(id)

func near_cover_ready() -> bool:
	if _wanted.is_empty(): _focus()
	for id: String in _wanted:
		var tile: Node3D = _wanted[id]
		if not _pages.has(id) and is_instance_valid(tile) and tile.global_position.distance_squared_to(_last) < ARRIVAL_RADIUS * ARRIVAL_RADIUS:
			return false
	return true

func _trim(priorities: Dictionary) -> void:
	var ids := _wanted.keys()
	for id: String in ids:
		if _pages.has(id): priorities[id] -= 50.0
	ids.sort_custom(func(a: String, b: String) -> bool: return priorities[a] < priorities[b])
	for i in range(MAX_PAGES, ids.size()): _wanted.erase(ids[i])

func _stream() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task): return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_worker_us = maxi(_worker_us, _job.elapsed_us)
		var tile: Dictionary = _terrain.leaves.get(_pending, {})
		if not is_instance_valid(_pending_node) or _wanted.get(_pending) != _pending_node or tile.get("node") != _pending_node:
			_stale += 1
		else:
			_publish()
		_pending_node = null
		_pending = ""
		return
	if _restitch.is_empty() and _pages.size() == _wanted.size(): return
	var id := ""
	var nearest := INF
	for key: String in _wanted:
		if _pages.has(key) and not _restitch.has(key): continue
		var tile: Dictionary = _terrain.leaves.get(key, {})
		if not is_instance_valid(tile.get("node")) or tile.node != _wanted[key]: continue
		var distance: float = tile.node.global_position.distance_squared_to(_last)
		# Empty ground inside the arrival radius takes precedence over
		# replanting a seam that still has its previous cover.
		if _restitch.has(key): distance += ARRIVAL_RADIUS * ARRIVAL_RADIUS
		if distance < nearest:
			nearest = distance
			id = key
	if id.is_empty(): return
	var chosen: Dictionary = _terrain.leaves[id]
	# Snapshot collision faces once. No GPU readback, rays or shared live arrays.
	_pending = id
	_pending_node = chosen.node
	if _restitch.has(id):
		_job.page = _pages[id].slot
	else:
		var used := {}
		for page: Dictionary in _pages.values(): used[page.slot] = true
		_job.page = 0
		while used.has(_job.page): _job.page += 1
	var faces: PackedVector3Array = chosen.collision_faces if chosen.has("collision_faces") else chosen.shape.get_faces()
	_job.prepare(id, chosen.anchor, faces, chosen.get("water") != null)
	_task = WorkerThreadPool.add_task(_job.run, false, "Meadow silhouettes")

func _publish() -> void:
	var holder := Node3D.new()
	add_child(holder)
	holder.global_position = Cube.local_position(_job.anchor, _terrain.origin)
	for kind: int in _job.batches:
		if not _meshes.has(kind): _meshes[kind] = Forms.new().build(kind)
		var values: PackedFloat32Array = _job.batches[kind]
		var geometry := MultiMesh.new()
		geometry.transform_format = MultiMesh.TRANSFORM_3D
		geometry.use_colors = true
		geometry.use_custom_data = true
		geometry.mesh = _meshes[kind]
		geometry.instance_count = values.size() / 20
		geometry.buffer = values
		var visual := MultiMeshInstance3D.new()
		visual.multimesh = geometry
		if kind not in [Scatter.Form.COPSE, Scatter.Form.WINDFALL, Scatter.Form.SCREE, Scatter.Form.LEDGE]:
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.extra_cull_margin = 3.2 if kind == Scatter.Form.FLIGHT else 0.9
		visual.material_override = _flight if kind == Scatter.Form.FLIGHT else _green
		holder.add_child(visual)
	if _restitch.erase(_pending):
		var old: Node3D = _pages[_pending].root
		remove_child(old)
		old.queue_free()
		_replaced += 1
	_pages[_pending] = {"root": holder, "anchor": _job.anchor, "tile": _pending_node,
		"reach_squared": page_reach_squared(_job.root_radius_squared),
		"count": _job.count, "slot": _job.page}
	if get_node("/root/SessionFlow").loading:
		# Simulation time is paused during arrival. Make prepared plants
		# fully visible before the very first view of the world.
		_slots[_job.page] = 1.0
		for mat: ShaderMaterial in [_green, _flight]: mat.set_shader_parameter("growth", _slots)
	_published += 1

func report() -> Dictionary:
	var clumps := 0
	var visuals := 0
	for page: Dictionary in _pages.values():
		clumps += int(page.count)
		visuals += page.root.get_child_count()
	return {"pages": _pages.size(), "replaced": _replaced, "refreshing": _restitch.size(), "clumps": clumps, "visuals": visuals, "published": _published,
		"max_us": _max_us, "worker_us": _worker_us, "rejected": _stale, "forms": _meshes.keys(), "steps": trail.total, "rings": trail.waves}

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _surface != null and _surface.origin_shifted.is_connected(_rebase):
		_surface.origin_shifted.disconnect(_rebase)
