extends "epoch_quarry_materials_warm.gd"
## Failure-only, read-only telemetry for the genuine M7 PATH_LENGTH rejection.
## It never calls local_path.command(), a save method, or a model mutator.
const Geometry = preload("res://world/tribe/local_path_geometry.gd")
const Space = preload("res://world/surface/gameplay_space.gd")

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	flow = root.get_node("SessionFlow")
	saves.autosave_enabled = false
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1920, 1080)
	captures = arg("--capture")
	if not expect(DisplayServer.get_name() != "headless", "Path geometry diagnostic requires native physics"):
		await finish(); return
	RenderingServer.frame_post_draw.connect(func() -> void: draws += 1)
	previous_disable_3d = root.disable_3d
	capture_mode = false
	root.disable_3d = true
	await diagnose()
	await finish()

func path_runtime_ready() -> bool:
	if not tribe.is_active() or not tribe.navigation.is_ready(): return false
	for member: Dictionary in tribe.village().members:
		var actor: CharacterBody3D = tribe.actors.get(str(member.id)) as CharacterBody3D
		if free_worker(member) and not member.get("blocked", false) and member.get("resource_source_id", "") == "" and is_instance_valid(actor) and actor.is_on_floor(): return true
	return false

func diagnose() -> void:
	var slot: String = arg("--source-slot")
	if not expect(saves.is_slot_path(slot), "Requires authentic accepted managed slot"): return
	var input: Dictionary = saves._read_save(slot)
	if not expect(input.get("schema") == 10 and input.get("game_state", {}).get("phase") == 2 and saves._validate_save(input).is_empty(), "Requires actual compatible accepted Save10 phase2"): return
	if not await load_slot(slot, true): return
	flow.resume()
	if not expect(await until(path_runtime_ready, 45000), "Path controller/navigation/grounded free actor not ready"): return
	var data: Dictionary = tribe.village()
	var worker_id: String = ""
	var actor: CharacterBody3D
	for member: Dictionary in data.members:
		var candidate: CharacterBody3D = tribe.actors.get(str(member.id)) as CharacterBody3D
		if free_worker(member) and not member.get("blocked", false) and member.get("resource_source_id", "") == "" and is_instance_valid(candidate) and candidate.is_on_floor():
			worker_id = str(member.id)
			actor = candidate
			break
	if not expect(not worker_id.is_empty() and is_instance_valid(actor), "No genuine grounded free actor for read-only shape checks"): return
	var before: Dictionary = _durable_guard(data)
	var route_callback: Callable = _route.bind(actor)
	var ground_callback: Callable = tribe.local_path._ground
	var edge_callback: Callable = tribe.local_path._safe_edge.bind(actor)
	var certificate: Dictionary = Geometry.certify(data, route_callback, ground_callback, edge_callback)
	if certificate.get("code") != "PATH_LENGTH":
		print("EPOCH_PATH_GEOMETRY_NON_TARGET ", JSON.stringify({"certificate": certificate, "worker_id": worker_id}))
		expect(false, "Expected the preserved PATH_LENGTH rejection; refusing unrelated telemetry")
		return
	var trace: Dictionary = _trace(data, actor, route_callback, ground_callback, edge_callback)
	trace.certificate = certificate
	trace.worker_id = worker_id
	trace.durable_before = before
	trace.durable_after = _durable_guard(tribe.village())
	trace.durable_unchanged = trace.durable_before == trace.durable_after
	print("EPOCH_PATH_LENGTH_DIAGNOSTIC ", JSON.stringify(trace))
	expect(trace.durable_unchanged, "Read-only path diagnostic changed durable village fields")

func _route(from: Dictionary, to: Dictionary, actor: CharacterBody3D) -> Array:
	if not tribe.navigation.is_ready(): return []
	var native: PackedVector3Array = tribe.navigation.route(Space.resolve(tribe.local_path, from), Space.resolve(tribe.local_path, to))
	var result: Array = []
	for point: Vector3 in native: result.append(Space.encode(tribe.local_path, point))
	if result.is_empty(): return result
	var first: Dictionary = tribe.local_path._ground(result.front())
	var last: Dictionary = tribe.local_path._ground(result.back())
	var warehouse: Dictionary = tribe.local_path._ground(from)
	var quarry: Dictionary = tribe.local_path._ground(to)
	if first.is_empty() or last.is_empty() or warehouse.is_empty() or quarry.is_empty(): return []
	if Geometry.Home.distance(first.position, warehouse.position) > 0.05:
		if Geometry.Home.distance(first.position, warehouse.position) > 1.8 or not tribe.local_path._safe_edge(from, result.front(), actor): return []
		result.push_front(from.duplicate(true))
	if Geometry.Home.distance(last.position, quarry.position) > 0.05:
		if Geometry.Home.distance(last.position, quarry.position) > 1.8 or not tribe.local_path._safe_edge(result.back(), to, actor): return []
		result.append(to.duplicate(true))
	return result

func _trace(data: Dictionary, actor: CharacterBody3D, route_callback: Callable, ground: Callable, safe_edge: Callable) -> Dictionary:
	var anchor: Dictionary = data.anchor
	var quarry: Dictionary = data.economy.stations.quarry
	var raw: Array = route_callback.call(anchor, quarry.position)
	var result: Dictionary = {
		"failure_branch": "unknown",
		"max_length": Geometry.MAX_LENGTH,
		"direct_length": Geometry._arc_length(anchor, quarry.position),
		"raw_count": raw.size(),
		"raw_points": raw,
		"raw_segment_lengths": [],
		"raw_total": 0.0,
		"projected_count": 0,
		"projected_segment_lengths": [],
		"projected_total": 0.0,
		"ground_count": 0,
		"ground_segment_lengths": [],
		"ground_total": 0.0,
		"section_count": 0,
		"section_lengths": [],
		"actual_total": 0.0,
		"expected_section_count": 0
	}
	result.raw_total = _lengths(raw, result.raw_segment_lengths)
	if raw.size() < 2 or raw.size() > Geometry.MAX_POINTS:
		result.failure_branch = "raw_route_shape_not_PATH_LENGTH"
		return result
	var points: Array = []
	for value: Variant in raw:
		var hit: Dictionary = Geometry._project(value, anchor, ground)
		if hit.is_empty(): result.failure_branch = "raw_projection_not_PATH_LENGTH"; return result
		if points.is_empty() or Geometry._arc_length(points.back(), hit.position) > Geometry.EPSILON: points.append(hit.position.duplicate(true))
	var warehouse_ground: Dictionary = Geometry._project(anchor, anchor, ground)
	var quarry_ground: Dictionary = Geometry._project(quarry.position, anchor, ground)
	if points.size() < 2 or warehouse_ground.is_empty() or quarry_ground.is_empty(): result.failure_branch = "projected_shape_not_PATH_LENGTH"; return result
	points[0] = warehouse_ground.position.duplicate(true)
	points[-1] = quarry_ground.position.duplicate(true)
	result.projected_count = points.size()
	result.projected_total = _lengths(points, result.projected_segment_lengths)
	if result.projected_total > Geometry.MAX_LENGTH + Geometry.EPSILON:
		result.failure_branch = "raw_projected_total_over_cap"
		return result
	var grounded: Array = Geometry._ground_polyline(points, anchor, ground, safe_edge)
	result.ground_count = grounded.size()
	result.ground_total = _lengths(grounded, result.ground_segment_lengths)
	if grounded.is_empty(): result.failure_branch = "ground_polyline_not_PATH_LENGTH"; return result
	var sections: Array = Geometry._split_ground(grounded, anchor, ground, safe_edge)
	result.section_count = sections.size()
	if sections.is_empty(): result.failure_branch = "split_empty_not_PATH_LENGTH"; return result
	for section: Dictionary in sections:
		var length: float = _lengths(section.points, [])
		result.section_lengths.append(length)
		result.actual_total += length
	result.expected_section_count = ceili(float(result.actual_total) - Geometry.EPSILON)
	if sections.size() > int(Geometry.MAX_LENGTH): result.failure_branch = "section_count_over_cap"
	elif result.actual_total > Geometry.MAX_LENGTH + Geometry.EPSILON: result.failure_branch = "actual_total_over_cap"
	elif sections.size() != result.expected_section_count: result.failure_branch = "section_count_rounding_mismatch"
	else: result.failure_branch = "no_reproduced_PATH_LENGTH_branch"
	return result

func _lengths(points: Array, output: Array) -> float:
	var total: float = 0.0
	for index in range(points.size() - 1):
		var length: float = Geometry._arc_length(points[index], points[index + 1])
		output.append(length)
		total += length
	return total

func _durable_guard(data: Dictionary) -> Dictionary:
	return {
		"schema": data.get("schema"),
		"stock": data.get("stock", {}).duplicate(true),
		"project": data.get("project", {}).duplicate(true),
		"path": data.get("local_path", {}).duplicate(true),
		"stations": data.get("economy", {}).get("stations", {}).duplicate(true),
		"field": data.get("cultivated_field", {}).duplicate(true)
	}
