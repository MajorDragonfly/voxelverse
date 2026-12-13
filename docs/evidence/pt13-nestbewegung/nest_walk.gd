extends SceneTree
## Driven by review_walk.py with a fresh, isolated copy of the same starting slot.
const Cube = preload("res://world/space/cube_sphere.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const STAND_TICKS := 480
const WALK_TICKS := 1800
const SAVE_COUNT := 8

var saves: Node
var frames: Array = []
var receipts: Array = []
var start_tick: int
var previous_tick: int
var previous_usec: int
var walking := false
var starts := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var isolation := OS.get_environment("VOXELVERSE_WALK_PROFILE").replace("\\", "/").trim_suffix("/")
	var user_data := OS.get_user_data_dir().replace("\\", "/")
	if args.size() not in [3, 4] or isolation.is_empty() or not user_data.begins_with(isolation + "/"):
		push_error("Run review_walk.py with an isolated user directory.")
		await Shutdown.finish(self, 1)
		return
	saves = root.get_node("SaveGameService")
	var flow := root.get_node("SessionFlow")
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	for index in 4: await process_frame
	if args[0] == "create":
		var path: String = saves.create_slot("Am Nest", 15838, "cube_sphere_m1_v1")
		var file := FileAccess.open(args[1], FileAccess.WRITE)
		if path.is_empty() or file == null:
			await Shutdown.finish(self, 1)
			return
		file.store_string(path)
		file.close()
		await Shutdown.finish(self)
		return

	var slot := FileAccess.get_file_as_string(args[1]).strip_edges()
	if args[0] != "walk" or not saves.is_slot_path(slot):
		await Shutdown.finish(self, 1)
		return
	flow.load_game(slot)
	await flow.world_started
	var tribe: Node = current_scene.get_node("Nest/Tribe")
	if tribe.panel.confirmation_open: tribe.panel.cancel_confirmation()
	var player: CharacterBody3D = current_scene.player
	var body: Dictionary = current_scene.population.descriptor
	var origin: Array = Cube.cartesian(player.location(), body.radius)
	saves.autosave_enabled = true
	saves.autosave_interval = 300.0
	saves._autosave_timer = saves.autosave_interval
	saves.save_started.connect(_saving)
	saves.background_save_finished.connect(_saved)
	start_tick = Engine.get_physics_frames()
	previous_tick = start_tick
	previous_usec = Time.get_ticks_usec()
	process_frame.connect(_record)
	while Engine.get_physics_frames() - start_tick < STAND_TICKS: await process_frame
	var departure := Engine.get_physics_frames()
	walking = true
	Input.action_press("move_forward")
	var scheduled := 0
	while Engine.get_physics_frames() - departure < WALK_TICKS:
		await process_frame
		var elapsed := Engine.get_physics_frames() - departure
		if scheduled < SAVE_COUNT and elapsed >= 45 + (WALK_TICKS - 100) * scheduled / SAVE_COUNT:
			# The normal timer triggers capture, dispatch and acknowledgement.
			saves._autosave_timer = 0.0
			scheduled += 1
	Input.action_release("move_forward")
	var walking_ticks := Engine.get_physics_frames() - departure
	process_frame.disconnect(_record)
	while saves.background_save_pending(): await process_frame
	var distance := Cube.local_position(Cube.cartesian(player.location(), body.radius), origin).length()
	var passed := starts == SAVE_COUNT and receipts.size() == SAVE_COUNT and distance >= 5.0
	for receipt: Dictionary in receipts: passed = passed and bool(receipt.get("ok", false))
	var report := {"passed": passed, "physics_hz": Engine.physics_ticks_per_second, "body": body.id,
		"wait_ticks": departure - start_tick, "walk_ticks": walking_ticks,
		"seed": root.get_node("GameState").world_seed, "displacement_m": distance,
		"starts": starts, "receipts": receipts, "frames": frames}
	var output := FileAccess.open(args[2], FileAccess.WRITE)
	if output == null:
		await Shutdown.finish(self, 1)
		return
	output.store_string(JSON.stringify(report))
	output.close()
	# The GPU readback happens after timings and receipts have been recorded.
	if args.size() == 4:
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		passed = passed and picture != null and not picture.is_empty() and picture.save_png(args[3]) == OK
	if passed: print("NEST_WALK_PASSED")
	await Shutdown.finish(self, 0 if passed else 1)


func _record() -> void:
	var tick := Engine.get_physics_frames()
	var now := Time.get_ticks_usec()
	frames.append([walking, tick - start_tick, now - previous_usec, tick - previous_tick, saves.background_save_pending()])
	previous_tick = tick
	previous_usec = now


func _saving(_path: String) -> void:
	starts += 1


func _saved(ok: bool) -> void:
	var result: Dictionary = saves.last_autosave_metrics.duplicate()
	result["ok"] = ok
	result["tick"] = Engine.get_physics_frames() - start_tick
	receipts.append(result)
