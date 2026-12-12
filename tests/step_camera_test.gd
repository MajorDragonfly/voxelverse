extends SceneTree
## A real player crosses a physical voxel ledge; only the camera target eases.
var failures: Array[String] = []
var observations: Array[Dictionary] = []

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	await _case(Vector3.UP)
	await _case(Vector3(1, 2, 3).normalized())
	await _stalled_frame_case()
	for size in [0.65, 1.5]:
		for diagonal in [false, true]: await _sphere_case(size, diagonal)
	for failure: String in failures: push_error(failure)
	print("STEP_CAMERA_EVIDENCE ", JSON.stringify(observations))
	if failures.is_empty(): print("STEP_CAMERA_PASSED")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _case(up: Vector3) -> void:
	var host := Node3D.new()
	host.basis = Basis.looking_at(-Vector3.FORWARD.slide(up).normalized(), up) if absf(up.dot(Vector3.FORWARD)) < 0.95 else Basis.IDENTITY
	root.add_child(host)
	_box(host, Vector3(12, 1, 6), Vector3(0, -0.5, 0))
	_box(host, Vector3(3, 0.5, 4), Vector3(2.5, 0.25, 0))
	var player: CharacterBody3D = load("res://creatures/player/player.tscn").instantiate()
	player.position = Vector3(-1, 0.03, 0)
	host.add_child(player)
	player.up_direction = host.global_basis.y
	player.move_speed = 4.0
	for tick in range(5): await physics_frame
	var body_peak: float = 0.0
	var camera_peak: float = 0.0
	var previous_body: Vector3 = player.global_position
	var pivot: Node3D = player.camera_pivot
	var previous_camera: Vector3 = pivot.global_position
	var reached: bool = false
	Input.action_press("move_right")
	for tick in range(90):
		await physics_frame
		var body_delta: float = (player.global_position - previous_body).dot(up)
		var camera_delta: float = (pivot.global_position - previous_camera).dot(up)
		body_peak = maxf(body_peak, body_delta)
		camera_peak = maxf(camera_peak, camera_delta)
		previous_body = player.global_position
		previous_camera = pivot.global_position
		if host.to_local(player.global_position).x > 2.3:
			reached = true
			break
	Input.action_release("move_right")
	_check(reached and player.is_on_floor(), "Player did not remain grounded on the ledge: " + str(up))
	_check(body_peak > 0.30, "Step case did not reproduce the physical height change: " + str(up))
	_check(camera_peak < 0.22, "Step jolted the camera target: " + str(up) + " / " + str(camera_peak))
	for tick in range(40): await process_frame
	_check(absf(pivot.position.y - 1.7) < 0.03, "Camera did not settle on the player: " + str(up))
	observations.append({"up": str(up), "body_peak": body_peak, "camera_peak": camera_peak, "reached": reached})
	host.queue_free()
	await process_frame

func _box(parent: Node3D, size: Vector3, position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = position
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)

func _stalled_frame_case() -> void:
	var player: CharacterBody3D = load("res://creatures/player/player.tscn").instantiate()
	root.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	var body_before: Vector3 = player.global_position
	player._camera_step_offset = -player.maximum_step_height
	player._apply_step_camera()
	var before: float = player.camera_pivot.position.y
	player._process(0.25)
	var camera_rise: float = player.camera_pivot.position.y - before
	_check(camera_rise < 0.22, "A stalled render frame erased step smoothing: " + str(camera_rise))
	_check(player.global_position == body_before, "Camera catch-up moved the collision body.")
	for tick in range(40): player._process(1.0 / 60.0)
	_check(absf(player.camera_pivot.position.y - 1.7) < 0.03, "Stalled-frame smoothing did not settle.")
	observations.append({"render_delta": 0.25, "camera_peak": camera_rise, "body_moved": player.global_position != body_before})
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.factor = 12.0
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	var distance: float = player.spring_arm.spring_length
	_check(not player._take_jump(false, false, true, 0.016) and player._take_jump(true, false, false, 0.09), "Buffered jump was lost before landing.")
	_check(not player._take_jump(false, false, true, 0.016) and not player._take_jump(true, false, false, 0.14), "Expired jump launched after landing.")
	_check(player._take_jump(false, false, true, 0.05) and not player._take_jump(false, false, true, 0.016), "Ledge grace failed or caused a double jump.")
	_check(not player._take_jump(false, true, true, 0.01) and not player._take_jump(true, false, false, 0.01), "Swimming left a queued land jump.")
	_expect_zoom(player, wheel, player.NEAR_VIEW)
	player._process(0.25)
	_check(player.spring_arm.spring_length > player.NEAR_VIEW and player.spring_arm.spring_length < distance, "Wheel snapped the camera after a late frame.")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	player.inspection_mode_enabled = true
	_check(not player._zoom_view(wheel) and player._view_distance == player.NEAR_VIEW, "Inspection consumed wheel zoom.")
	player.inspection_mode_enabled = false
	_expect_zoom(player, wheel, player.FAR_VIEW)
	for i in 45: player._process(1.0 / 30.0)
	_check(is_equal_approx(player.spring_arm.spring_length, player.FAR_VIEW) and player.global_position == body_before, "Zoom never settled or moved the player.")
	player.free()

func _expect_zoom(player: CharacterBody3D, wheel: InputEventMouseButton, target: float) -> void:
	_check(player._zoom_view(wheel) and is_equal_approx(player._view_distance, target), "Wheel did not respect zoom limits.")

func _check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func _sphere_case(size: float, diagonal: bool) -> void:
	var fixture := preload("res://tests/r32_03_step_fixture.gd").new()
	root.add_child(fixture)
	current_scene = fixture
	fixture.setup(size, diagonal)
	await _sphere_ticks(fixture, "settle", 30)
	Input.action_press("move_forward")
	await _sphere_ticks(fixture, "up + fall", 192)
	Input.action_release("move_forward")
	_check(fixture.point(fixture.player).x > 10.0, "Active sphere player did not cross all stairs")
	await _sphere_ticks(fixture, "land", 42)
	_check(fixture.player.is_on_floor(), "Active sphere player did not land")
	Input.action_press("jump")
	await _sphere_ticks(fixture, "jump", 7)
	Input.action_release("jump")
	await _sphere_ticks(fixture, "jump + land", 65)
	fixture.put_on_plateau()
	await _sphere_ticks(fixture, "plateau settle", 30)
	Input.action_press("move_back")
	await _sphere_ticks(fixture, "down", 144)
	Input.action_release("move_back")
	await _sphere_ticks(fixture, "settle after down", 60)
	_check(fixture.point(fixture.player).x < 1.0 and fixture.player.is_on_floor(), "Active sphere descent did not return to ground")
	var before: Vector3 = fixture.point(fixture.player.camera)
	fixture.shift_origin()
	_check(fixture.point(fixture.player.camera).distance_to(before) < 0.0001, "Rebase displaced the active camera")
	await _sphere_ticks(fixture, "rebase", 30)
	_check(absf(fixture.player._camera_step_offset) < 0.002, "Active sphere offset did not settle")
	var steps: int = 0
	var camera_peak: float = 0.0
	var jump_rise: float = 0.0
	var floor_gap: float = 0.0
	for i in range(1, fixture.rows.size()):
		var row: Dictionary = fixture.rows[i]
		var previous: Dictionary = fixture.rows[i - 1]
		if row.phase == "rebase":
			_check(Vector3(row.camera[0], row.camera[1], row.camera[2]).distance_to(Vector3(previous.camera[0], previous.camera[1], previous.camera[2])) < 0.01, "Origin shift extended the collision camera after rebasing")
		if row.phase == "up + fall" and row.body[1] - previous.body[1] > 0.3:
			steps += 1
			camera_peak = maxf(camera_peak, absf(row.pivot[1] - previous.pivot[1]))
		if row.phase.begins_with("jump"): jump_rise = maxf(jump_rise, float(row.body[1]))
		if row.floor and row.capsule_support_gap_m != null: floor_gap = maxf(floor_gap, absf(float(row.capsule_support_gap_m)))
	_check(steps == 3, "Active sphere fixture did not exercise three full steps")
	_check(camera_peak < 0.22, "Active sphere step jolted the camera: " + str(camera_peak))
	_check(jump_rise > 0.7, "Active sphere jump did not rise")
	_check(floor_gap < 0.12, "Grounded capsule lost floor contact: " + str(floor_gap))
	observations.append({"active_sphere": true, "visual_size": size, "diagonal": diagonal, "steps": steps,
		"camera_step_peak": camera_peak, "jump_rise": jump_rise, "grounded_floor_gap": floor_gap,
		"rebase_error": fixture.adapter.max_rebase_error_m, "ticks": fixture.rows.size()})
	var trace_dir: String = OS.get_environment("R32_03_TRACE_DIR")
	if not trace_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(trace_dir)
		var trace := FileAccess.open(trace_dir.path_join("%s-%s.json" % [size, diagonal]), FileAccess.WRITE)
		trace.store_string(JSON.stringify(fixture.rows))
		trace.close()
	fixture.close()
	await process_frame
	current_scene = null

func _sphere_ticks(fixture: Node3D, phase: String, ticks: int) -> void:
	fixture.phase = phase
	var end: int = fixture.rows.size() + ticks
	while fixture.rows.size() < end: await process_frame
