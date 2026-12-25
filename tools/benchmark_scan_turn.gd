extends SceneTree
## Isolated CPU comparison with fixed animation steps. Use the same script
## against either checkout with --headless --fixed-fps 60 and fresh user data.
## No GPU frame-rate or full campaign timing is inferred from a scan query.
const STEPS := 180
const WARMUP := 90
const SAMPLES := 4 * STEPS

func _initialize() -> void: call_deferred("_run")


func _run() -> void:
	var saves: Node = root.get_node("SaveGameService")
	saves.session_managed = true
	saves.autosave_enabled = false
	saves.create_slot("Camera sweep", 15838, "legacy_plane_v9")
	var player: Node3D = load("res://creatures/player/player.tscn").instantiate()
	root.add_child(player)
	player.global_position = Vector3(0, 100, 0)
	player.fall_acceleration = 0.0
	var scanner: Node = player.get_node("CreatureScanner")
	scanner.set_physics_process(false)
	for i in 4: await physics_frame; await process_frame
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var camera: Camera3D = player._gameplay_camera
	root.size = Vector2i(1280, 720)
	root.content_scale_factor = 1.0
	camera.global_position = player.global_position + Vector3.UP * 1.1
	camera.fov = 66
	var animals: Array[Node3D] = []
	for i in 12:
		var actor: Node3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
		actor.configure(2771337, 950 + i, Vector2i.ZERO, "forager")
		root.add_child(actor)
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		actor._preview.set_motion("walk")
		actor._preview.set_process(false)
		actor.global_position = player.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 12) * 7.0
		animals.append(actor)
	var landmarks: Array[Node3D] = []
	for i in 64:
		var marker := Node3D.new()
		marker.add_to_group(&"wildlife_nest")
		var visual := MeshInstance3D.new()
		visual.mesh = BoxMesh.new()
		marker.add_child(visual)
		root.add_child(marker)
		marker.global_position = player.global_position + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 64) * 48.0
		landmarks.append(marker)
	for i in 4: await physics_frame; await process_frame
	# No asynchronous AI, camera smoothing or wall-clock-dependent expression
	# update between samples. Record misses and exact contacts for A/B replay.
	var trace := []
	var timings: Array[int] = []
	var hits := 0
	for tick in WARMUP + SAMPLES:
		var yaw := (tick % STEPS) * TAU / STEPS
		for actor in animals: actor._preview._process(1.0 / 60.0)
		camera.look_at(player.global_position + Vector3.FORWARD.rotated(Vector3.UP, yaw) * 7.0 + Vector3.UP * 0.56)
		scanner.target = scanner.get_scan_target()
		if tick < WARMUP: continue
		var index := animals.find(scanner.target)
		if index >= 0: hits += 1
		trace.append([index, scanner.target_pixel.x, scanner.target_pixel.y, scanner.last_scan_rays])
		timings.append(scanner.last_query_usec)
	timings.sort()
	print("SCAN_TURN ", JSON.stringify({"hits": hits, "samples": SAMPLES,
		"p50_us": timings[SAMPLES / 2], "p95_us": timings[ceili(SAMPLES * 0.95) - 1],
		"p99_us": timings[ceili(SAMPLES * 0.99) - 1], "max_us": timings.back(),
		"trace_sha256": JSON.stringify(trace).sha256_text()}))
	for actor in animals: actor.queue_free()
	for marker in landmarks: marker.queue_free()
	player.queue_free()
	await process_frame
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if hits > 0 and hits < SAMPLES else 1)
