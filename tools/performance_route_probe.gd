extends SceneTree
## ARCH-02: real spherical player input, no position snapping or speed changes.
const Surface = preload("res://core/campaign/surface_context.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const Stats = preload("res://tools/performance_stats.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const PopulationRecorder = preload("res://tools/performance_population_recorder.gd")
const TITLE: String = "res://ui/frontend/main_menu.tscn"
var config: Dictionary
var recipe: Dictionary
var report: Dictionary
var failures: Array[String] = []
var segments: Array = []
var snapshots: Array = []
var saves: Node
var flow: Node
var raw: FileAccess
var samples: Dictionary = {}
var started: int
var last_tick: int
var next_snapshot: int = 0
var next_picture: int = 0
var stage: String
var cycle: int = -1
var headless: bool
var breadcrumbs: Array[Dictionary] = []
var source_world: WeakRef
var population_recorder: RefCounted
var next_steer: int = 0
var steered: Vector3 = Vector3.ZERO

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1: push_error("Expected performance config path."); await Shutdown.finish(self, 1); return
	config = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	recipe = config.recipe
	saves = root.get_node("SaveGameService")
	flow = root.get_node("SessionFlow")
	headless = DisplayServer.get_name() == "headless"
	Engine.max_fps = recipe.frame_cap
	root.size = Vector2i(recipe.resolution[0], recipe.resolution[1])
	root.content_scale_size = root.size
	if not headless:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	raw = FileAccess.open(str(config.output).path_join("frames.csv"), FileAccess.WRITE)
	if raw == null: push_error("Cannot write raw frames."); await Shutdown.finish(self, 1); return
	raw.store_csv_line(["cycle", "stage", "tick_us", "frame_ms", "process_monitor_ms", "physics_monitor_ms", "render_cpu_ms", "render_gpu_ms", "draw_calls"])
	report = {"protocol": 2, "recipe": recipe, "source": config.source,
		"godot": Engine.get_version_info().string, "cpu": OS.get_processor_name(), "logical_cpus": OS.get_processor_count(),
		"software_renderer": headless or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU,
		"renderer": "headless" if headless else RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(), "user_data_dir": OS.get_user_data_dir(),
		"target_pc_acceptance": false, "segments": segments, "snapshots": snapshots, "failures": failures,
		"scope": "Spherical campaign through SessionFlow; actual player physics/input, terrain, flora, population, save/load and menu teardown. Short routes are instrumentation checks, not ten-minute acceptance.",
		"metrics": Stats.metric_notes(), "deferred_routes": ["developed village", "A-B-A body travel", "target-PC ten-minute walk"]}
	_begin("cold_menu")
	change_scene_to_file(TITLE)
	await scene_changed
	await _settle()
	_end()
	report.engine_start_to_menu_ready_ms = Time.get_ticks_usec() / 1000.0
	var slot: String = ""
	var saved_address: Dictionary = {}
	for index in range(recipe.cycles):
		cycle = index
		population_recorder = PopulationRecorder.new()
		_begin("cold_world" if index == 0 else "reload_world")
		if index == 0 and config.has("replay_initial_save"):
			var replay_slot: String = config.replay_slot
			if not saves.is_slot_path(replay_slot) or preload("res://core/persistence/atomic_json.gd").write(replay_slot, config.replay_initial_save, false) != OK:
				failures.append("Cannot restore isolated route fixture."); break
			flow.load_game(replay_slot)
		elif index == 0: flow.new_game("ARCH-02 measurement", recipe.seed)
		else: flow.load_game(slot)
		if not await _ready_world(): break
		if index == 0: report.engine_start_to_world_ready_ms = Time.get_ticks_usec() / 1000.0
		slot = saves.save_path
		var player: CharacterBody3D = current_scene.player
		source_world = weakref(current_scene)
		if index > 0 and _distance(player.location(), saved_address) > 0.3:
			failures.append("Reload changed the saved spherical address.")
		_end()
		# Freeze the exact initial snapshot in immutable slot history before walking.
		if not saves.save_now(): failures.append(saves.last_error); break
		if index == 0:
			report.initial_save = saves._read_save(slot)
			report.initial_address = player.location()
			report.surface = current_scene.terrain.surface.body.duplicate(true)
		_begin("settle")
		await _settle()
		_end()
		if recipe.has("scan_sweep_frames"):
			await _paired_turns(player)
			if not failures.is_empty(): break
		_begin("walk_outward")
		await _walk_outward(player)
		_end()
		if not failures.is_empty(): break
		_begin("walk_return")
		await _walk_return(player)
		_end()
		if not failures.is_empty(): break
		saved_address = player.location()
		_begin("save_and_menu")
		flow.toggle_pause()
		# Capture counters before the scene and its diagnostic samples disappear.
		report["world_%d" % index] = _world_snapshot()
		report["population_%d" % index] = population_recorder.report()
		report["world_%d" % index]["terrain_upload_samples_ms"] = current_scene.terrain.upload_samples.duplicate()
		report["world_%d" % index]["terrain_job_samples"] = current_scene.terrain.job_samples.duplicate(true)
		report["world_%d" % index]["sample_limits"] = {"upload_samples": 2048, "job_samples": 256,
			"note": "Existing diagnostic arrays retain the first samples; lifetime maxima still cover later work. Not an unbiased full-route percentile."}
		var save_start: int = Time.get_ticks_usec()
		if not saves.save_now(): failures.append(saves.last_error); break
		report["save_%d_ms" % index] = (Time.get_ticks_usec() - save_start) / 1000.0
		saved_address = saves._read_save(slot).player.surface_address
		flow.return_to_title()
		var deadline: int = Time.get_ticks_msec() + int(recipe.stage_timeout_seconds * 1000)
		while current_scene == null or current_scene.scene_file_path != TITLE:
			if Time.get_ticks_msec() > deadline: failures.append("Menu/save transition timed out."); break
			await _tick()
		await _settle()
		_end()
		if source_world.get_ref() != null or not get_nodes_in_group(&"campaign_surface_population").is_empty():
			failures.append("Spherical world survived menu teardown.")
		if not failures.is_empty(): break
	Input.action_release("move_forward")
	raw.close()
	if _is_world(): report.final_world = _world_snapshot()
	report.passed = failures.is_empty() and cycle == recipe.cycles - 1
	report.full_walk_protocol = recipe.walk_seconds >= 600 and report.passed
	report.fixture_slot = slot
	var file := FileAccess.open(str(config.output).path_join("capture.json"), FileAccess.WRITE)
	if file == null: push_error("Cannot write performance capture."); await Shutdown.finish(self, 1); return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	for failure in failures: push_error(failure)
	await Shutdown.finish(self, 0 if report.passed else 1)

func _ready_world() -> bool:
	var deadline: int = Time.get_ticks_msec() + int(recipe.stage_timeout_seconds * 1000)
	while Time.get_ticks_msec() < deadline:
		await _tick()
		if _is_world() and not flow.loading and current_scene.world_initialized:
			if not report.has("startup_loads"): report.startup_loads = []
			report.startup_loads.append({"cycle": cycle, "trace": flow.startup_diagnostics()})
			return true
	report.startup_timeout = flow.startup_diagnostics()
	failures.append("Spherical start timed out in phase %s: %s" % [report.startup_timeout.last_phase, saves.last_error])
	return false

func _is_world() -> bool:
	# SessionFlow yields after attaching the player, before constructing
	# the streamers. Keep recording frame and process counters across that
	# boundary, but only sample world data once its owners exist.
	return current_scene != null and current_scene.scene_file_path == Surface.SCENE \
		and is_instance_valid(current_scene.player) and is_instance_valid(current_scene.terrain) \
		and is_instance_valid(current_scene.flora) and is_instance_valid(current_scene.population)

func _paired_turns(player: CharacterBody3D) -> void:
	# Two matched rotations in the running campaign. Reverse the order on reload
	# to expose warm-up bias. No manual physics calls, teleports or paused AI.
	var pivot: Node3D = player.camera_pivot
	var scanner: Node = player.get_node("CreatureScanner")
	var start_rotation := pivot.rotation
	var previous_mode := Input.mouse_mode
	var initial_scan: bool = player.inspection_mode_enabled
	var frames: int = int(recipe.scan_sweep_frames)
	if not headless: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for enabled: bool in ([false, true] if cycle % 2 == 0 else [true, false]):
		pivot.rotation = start_rotation
		_begin("turn_scan" if enabled else "turn_normal")
		if player.inspection_mode_enabled != enabled: player.toggle_inspection_mode()
		for index in range(frames):
			pivot.rotation.y = start_rotation.y + TAU * float(index + 1) / float(frames)
			await _tick()
			if player.is_dead or scanner.active() != enabled or not scanner.is_physics_processing():
				failures.append("Scanner state changed during the paired turn.")
				break
		_end()
		if not failures.is_empty(): break
	pivot.rotation = start_rotation
	if player.inspection_mode_enabled != initial_scan: player.toggle_inspection_mode()
	if not headless: Input.mouse_mode = previous_mode


func _walk_outward(player: CharacterBody3D) -> void:
	if config.has("fixed_route"):
		await _walk_fixed_outward(player)
		return
	breadcrumbs = [player.location()]
	next_steer = 0
	var initial_forward: Vector3 = player.forward
	var begin: int = Time.get_ticks_msec()
	var duration: float = recipe.walk_seconds
	var last_progress: int = begin
	Input.action_press("move_forward")
	while (Time.get_ticks_msec() - begin) / 1000.0 < duration:
		var elapsed: float = (Time.get_ticks_msec() - begin) / 1000.0
		var leg: int = mini(2, int(elapsed / (duration / 3.0)))
		var up: Vector3 = current_scene.adapter.up_at(player.location())
		_steer_route(player, initial_forward.rotated(up, [0.0, PI / 4.0, -PI / 4.0][leg]))
		await _tick()
		if player.is_dead: failures.append("Player died on the route; no survival overrides applied."); break
		if _distance(player.location(), breadcrumbs[-1]) >= 0.75:
			breadcrumbs.append(player.location())
			last_progress = Time.get_ticks_msec()
		if Time.get_ticks_msec() - last_progress > int(recipe.stage_timeout_seconds * 1000):
			failures.append("Walk blocked; actual progress and terrain wait are retained in raw evidence."); break
	Input.action_release("move_forward")
	segments.append({"stage": "route_outcome", "cycle": cycle, "breadcrumbs": breadcrumbs.duplicate(true),
		"actual_outward_m": _path_length(), "requested_outward_seconds": duration})
	if breadcrumbs.size() < 2: failures.append("Route produced no measurable physical movement.")

func _walk_fixed_outward(player: CharacterBody3D) -> void:
	breadcrumbs = [player.location()]
	var points: Array = config.fixed_route
	if points[0].body_id != player.location().body_id or _distance(points[0], player.location()) > 0.75:
		failures.append("Fixed route belongs to a different start/body."); return
	var deadline: int = Time.get_ticks_msec() + int((recipe.walk_seconds * 2 + recipe.stage_timeout_seconds) * 1000)
	Input.action_press("move_forward")
	for destination: Dictionary in points.slice(1):
		next_steer = 0
		while _distance(player.location(), destination) > 0.65:
			if player.is_dead or Time.get_ticks_msec() > deadline:
				failures.append("Fixed physical route blocked or player died; no teleport used.")
				Input.action_release("move_forward"); return
			var up: Vector3 = current_scene.adapter.up_at(player.location())
			var delta: Vector3 = current_scene.adapter.to_local(destination) - player.global_position
			_steer_route(player, delta.slide(up).normalized(), minf(0.9, delta.slide(up).length()))
			await _tick()
			if _distance(player.location(), breadcrumbs[-1]) >= 0.75: breadcrumbs.append(player.location())
	Input.action_release("move_forward")
	segments.append({"stage":"route_outcome", "cycle":cycle, "breadcrumbs":breadcrumbs.duplicate(true),
		"actual_outward_m":_path_length(), "requested_outward_seconds":recipe.walk_seconds,
		"fixed_route_sha256":recipe.route_sha256, "fixed_waypoints":points.size()})

func _walk_return(player: CharacterBody3D) -> void:
	var deadline: int = Time.get_ticks_msec() + int((recipe.walk_seconds * 2 + recipe.stage_timeout_seconds) * 1000)
	var jump_tick: int = -1
	Input.action_press("move_forward")
	var points: Array = config.fixed_route if config.has("fixed_route") else breadcrumbs
	for index in range(points.size() - 1, -1, -1):
		var destination: Dictionary = points[index]
		next_steer = 0
		var closest: float = INF
		var last_approach: int = Time.get_ticks_msec()
		while _distance(player.location(), destination) > 0.65:
			if player.is_dead or Time.get_ticks_msec() > deadline:
				report.blockage = {"actual": player.location(), "target": destination, "is_dead": player.is_dead,
					"waypoint_index": index, "distance_m": _distance(player.location(), destination),
					"health": player.current_health, "hunger": player.current_hunger, "thirst": player.current_thirst,
					"terrain_wait": player.waiting_for_terrain, "on_floor": player.is_on_floor(), "collisions": [], "wildlife": []}
				for animal: Node3D in get_nodes_in_group(&"wildlife"):
					if animal.global_position.distance_to(player.global_position) <= 8.0:
						report.blockage.wildlife.append({"role": animal.ecological_role, "dead": animal.is_dead,
							"distance": animal.global_position.distance_to(player.global_position), "intent": animal.get_ai_debug_state().get("intent", "")})
				for hit_index in range(player.get_slide_collision_count()):
					var hit: KinematicCollision3D = player.get_slide_collision(hit_index)
					var collider: Object = hit.get_collider()
					report.blockage.collisions.append({"normal": [hit.get_normal().x, hit.get_normal().y, hit.get_normal().z],
						"collider": str(collider.get_path()) if collider is Node else str(collider)})
				print("PERFORMANCE_BLOCKAGE ", JSON.stringify(report.blockage))
				failures.append("Physical return blocked or player died; no teleport used.")
				Input.action_release("jump")
				Input.action_release("move_forward")
				return
			var up: Vector3 = current_scene.adapter.up_at(player.location())
			var delta: Vector3 = current_scene.adapter.to_local(destination) - player.global_position
			var tangent: Vector3 = delta.slide(up)
			var now: int = Time.get_ticks_msec()
			if tangent.length() < closest - 0.1:
				closest = tangent.length()
				last_approach = now
			var tick: int = Engine.get_physics_frames()
			if jump_tick >= 0 and tick > jump_tick:
				Input.action_release("jump")
				if player.is_on_floor(): jump_tick = -1
			if jump_tick < 0 and now - last_approach >= 650 and player.is_on_floor() and not player.waiting_for_terrain:
				last_approach = now
				if _near_pursuer(player):
					Input.action_press("jump")
					jump_tick = tick
					report["return_jump_inputs"] = int(report.get("return_jump_inputs", 0)) + 1
			# The ground steering ray cannot pick a heading at the top of a jump.
			# Hold normal forward input toward the same waypoint until landing.
			if jump_tick >= 0:
				player.global_basis = Cube.frame(up, tangent.normalized())
				Input.action_press("move_forward")
			else:
				_steer_route(player, tangent.normalized(), minf(0.9, tangent.length()))
			await _tick()
	Input.action_release("jump")
	Input.action_release("move_forward")
	segments.append({"stage": "return_outcome", "cycle": cycle, "distance_from_start_m": _distance(player.location(), breadcrumbs[0])})

func _near_pursuer(player: CharacterBody3D) -> bool:
	for animal: Node3D in get_nodes_in_group(&"wildlife"):
		if animal.global_position.distance_squared_to(player.global_position) > 9.0 or animal.is_dead: continue
		if animal.get_ai_debug_state().get("intent") == "chase": return true
	return false

func _steer_route(player: CharacterBody3D, desired: Vector3, lookahead: float = 0.9) -> void:
	# A breadcrumb can become occupied by a moving animal after the outward
	# walk. Use normal turning/input around physical bodies instead of walking
	# into them until the observer dies. Collision, damage and speed stay real.
	if Time.get_ticks_msec() >= next_steer:
		next_steer = Time.get_ticks_msec() + 100
		steered = Steering.choose(player, desired, player.maximum_step_height, 1.0, lookahead)
		if steered == Vector3.ZERO:
			steered = Steering.choose(player, -desired, player.maximum_step_height, 1.0, lookahead)
		if steered != Vector3.ZERO and steered.dot(desired) < 0.99:
			report["obstacle_avoidance_steps"] = int(report.get("obstacle_avoidance_steps", 0)) + 1
	if steered == Vector3.ZERO:
		Input.action_release("move_forward")
	else:
		player.global_basis = Cube.frame(current_scene.adapter.up_at(player.location()), steered)
		Input.action_press("move_forward")

func _distance(a: Dictionary, b: Dictionary) -> float:
	# Directional displacement ignores standing-height oscillation on voxel steps.
	var left: Dictionary = a.duplicate(); left.height = 0.0
	var right: Dictionary = b.duplicate(); right.height = 0.0
	var radius: float = current_scene.terrain.surface.body.radius
	return Cube.local_position(Cube.cartesian(left, radius), Cube.cartesian(right, radius)).length()

func _path_length() -> float:
	var result: float = 0.0
	for i in range(1, breadcrumbs.size()): result += _distance(breadcrumbs[i - 1], breadcrumbs[i])
	return result

func _tick() -> void:
	await process_frame
	var now: int = Time.get_ticks_usec()
	var frame: float = (now - last_tick) / 1000.0
	last_tick = now
	saves.autosave_enabled = false
	var rid: RID = root.get_viewport_rid()
	var values: Array = [frame, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		null if headless else RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(),
		null if headless else RenderingServer.viewport_get_measured_render_time_gpu(rid),
		null if headless else RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)]
	var keys: Array = ["frame_ms", "process_monitor_ms", "physics_monitor_ms", "render_cpu_ms", "render_gpu_ms", "draw_calls"]
	var row: PackedStringArray = [str(cycle), stage, str(now)]
	for i in range(keys.size()):
		if values[i] != null: samples[keys[i]].append(float(values[i]))
		row.append("" if values[i] == null else str(values[i]))
	raw.store_csv_line(row)
	if _is_world() and not flow.loading:
		population_recorder.sample(current_scene.population, now)
		if recipe.has("scan_sweep_frames") and stage in ["walk_outward", "walk_return"]:
			population_recorder.sample_camera(current_scene.population, stage, now)
			if recipe.has("film_walk") and now >= next_picture:
				next_picture = now + 100000
				if not report.has("pictures"): report.pictures = []
				if report.pictures.size() >= 2400:
					if failures.is_empty(): failures.append("Walk picture budget exceeded")
				else:
					var path := "walk/%04d.jpg" % report.pictures.size()
					var image := root.get_texture().get_image()
					if image == null or image.is_empty() or image.save_jpg(str(config.output).path_join(path), 0.88) != OK:
						if failures.is_empty(): failures.append("Could not save walk frame")
					else:
						report.pictures.append({"file":path, "cycle":cycle, "stage":stage, "tick_us":now})
	if now >= next_snapshot:
		var snapshot: Dictionary = _world_snapshot()
		snapshot.merge(Stats.process_memory())
		snapshot.merge({"cycle": cycle, "stage": stage, "tick_us": now, "static_bytes": OS.get_static_memory_usage(),
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT), "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
			"physics_active_objects": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			"physics_collision_pairs": Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
			"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)})
		snapshots.append(snapshot)
		next_snapshot = now + 1_000_000
		print("PERFORMANCE_PROGRESS ", cycle, " ", stage, " ", now)

func _world_snapshot() -> Dictionary:
	if not _is_world(): return {}
	var terrain: Node = current_scene.terrain
	var flora: Node = current_scene.flora
	var population: Node = current_scene.population
	var store: RefCounted = population.storage.store
	var workers: int = 0
	if terrain._job != null: workers = terrain._job._tasks.size() + int(terrain._job._selection_task >= 0)
	return {"address": current_scene.player.location(), "terrain_wait": current_scene.player.waiting_for_terrain,
		"terrain_streaming": terrain.streaming_diagnostics(),
		"terrain_tiles": terrain.leaves.size(), "terrain_collisions": terrain.active.size(), "terrain_pending_uploads": terrain._pending.size(),
		"terrain_workers": workers, "terrain_cached_tiles": terrain._cache.size(), "terrain_resident_peak": terrain.peak_resident_meshes,
		"rebases": terrain.rebases, "flora_instances": flora.instance_count(), "flora_worker": int(flora._task >= 0),
		"active_animals": population.animals.size(), "active_plants": population.plants.size(),
		"region_cache": store.cache.size(), "region_pages": store.pages.size(), "region_dirty": store.dirty.size(),
		"region_reads": store.reads, "region_writes": store.writes, "region_io_max_ms": store.max_io_usec / 1000.0,
		"terrain_initial_publish_ms": terrain.max_initial_publish_usec / 1000.0, "terrain_publish_max_ms": terrain.max_publish_usec / 1000.0,
		"terrain_upload_max_ms": terrain.max_build_usec / 1000.0, "terrain_worker_max_ms": terrain.max_worker_usec / 1000.0,
		"flora_work_max_ms": flora.max_frame_work_ms, "population_work_max_ms": population.max_frame_work_ms,
		"population_spawn_max_ms": population.max_spawn_attempt_ms,
		"population_spawn_stage_max_ms": population.max_spawn_stage_ms.duplicate(),
		"population_tick_stage_max_ms": population.max_tick_stage_ms.duplicate(),
		"population_spawn_attempts": population.last_spawn_attempts,
		"population_peak_spawn_attempts": population.peak_spawn_attempts,
		"population_peak_animals": population.peak_animals,
		"render_memory_bytes": null if headless else RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}

func _settle() -> void:
	for i in range(recipe.settle_frames): await _tick()

func _begin(label: String) -> void:
	stage = label
	samples = {}
	for key in ["frame_ms", "process_monitor_ms", "physics_monitor_ms", "render_cpu_ms", "render_gpu_ms", "draw_calls"]: samples[key] = []
	started = Time.get_ticks_usec()
	last_tick = started
	next_picture = 0

func _end() -> void:
	var value: Dictionary = {"stage": stage, "cycle": cycle, "elapsed_ms": (Time.get_ticks_usec() - started) / 1000.0}
	for key in samples: value[key] = Stats.distribution(samples[key])
	value.gpu_timestamps_available = not samples.render_gpu_ms.is_empty() and samples.render_gpu_ms.max() > 0.0
	if not value.gpu_timestamps_available: value.render_gpu_ms = null
	segments.append(value)
	print("PERFORMANCE_STAGE ", JSON.stringify(value))
