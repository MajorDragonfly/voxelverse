extends "res://tests/field_plow_world_test.gd"
## The genuine schema6 garden/tool stage and its FULL RegionStore are restored
## unchanged by the inherited helper. Every new quarry/path material, arrival,
## construction receipt and walking sample comes from the ordinary live game.
const PathModel = preload("res://world/tribe/local_path_model.gd")
const PathGeometry = preload("res://world/tribe/local_path_geometry.gd")
const PathConstruction = preload("res://world/tribe/village_construction.gd")
const PATH_CHECKPOINT: String = "user://local-path-world.json"

func _run() -> void:
	flow = root.get_node("SessionFlow")
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	saves.autosave_enabled = false
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--capture" in args:
		capture_dir = args[args.find("--capture") + 1]
		DirAccess.make_dir_recursive_absolute(capture_dir)
	_native_bench_capture = not capture_dir.is_empty() and DisplayServer.get_name() != "headless"
	if _native_bench_capture:
		_bench_previous_disable_3d = root.disable_3d
		RenderingServer.frame_post_draw.connect(func() -> void: _bench_draws += 1)
		root.disable_3d = true
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	if "--path-world-cold" in args:
		await _cold_path_world()
		await _finish()
		return
	if not _install_plow_prerequisite():
		await _finish()
		return
	var source: String = "user://d4-checkpoint/actual-schema6-garden-tool.json"
	_expect(FileAccess.get_file_as_bytes(source).size() == SOURCE_SIZE and FileAccess.get_sha256(source) == SOURCE_SHA, "Path prerequisite differs from the genuine schema6/full-userdata stage")
	var slot: String = "user://saves/slot_local_path_checkpoint.json"
	_expect(saves.is_slot_path(slot) and _copy_actual_slot(source, slot), "Cannot install genuine managed local path slot")
	if not failures.is_empty():
		await _finish()
		return
	flow.load_game(slot)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null or not await _wait_for_tribe("path genuine prerequisite activation"):
		_expect(false, "Genuine path sphere did not load: " + saves.last_error)
		await _finish()
		return
	_expect(tribe.village().schema == 6 and tribe.village().tools == 1 and not tribe.village().has(PathModel.FIELD), "Reading the genuine slot eagerly installed a path")
	if not await _plow_material("wood", 4) or not await _plow_material("stone", 6) or not await _plow_home():
		await _finish()
		return
	var before_quarry: Dictionary = tribe.village().stock.duplicate(true)
	tribe.select_all()
	if not await _place_plow_station("quarry"):
		await _finish()
		return
	await _work_until("path real paid quarry", func() -> bool: return tribe.village().economy.stations.has("quarry") and tribe.village().project.is_empty(), 45000)
	_expect(tribe.village().economy.stations.has("quarry") and tribe.village().project.is_empty(), "Actual quarry construction did not complete")
	_expect(tribe.village().stock.wood == before_quarry.wood - 4 and tribe.village().stock.stone == before_quarry.stone - 2, "Actual quarry did not pay original4wood/2stone")
	if not failures.is_empty() or not await _plow_home():
		await _finish()
		return
	var identity: String = tribe.village().members[1].id
	tribe.select_member(identity)
	var runtime: Node = tribe.local_path
	var paid_stock: Dictionary = tribe.village().stock.duplicate(true)
	# A failed real common writer must restore the lazy schema, escrow and owner.
	var blocker: FileAccess = FileAccess.open("user://path-write-blocker", FileAccess.WRITE)
	blocker.store_string("not a directory")
	blocker.close()
	saves.save_path = "user://path-write-blocker/save.json"
	var before: Dictionary = tribe.village().duplicate(true)
	var failed: Dictionary = runtime.command("build")
	_expect(not failed.ok and failed.code == "PATH_SAVE_FAILED" and tribe.village() == before, "Failed path writer changed village schema, escrow or bound worker: " + str(failed))
	saves.save_path = slot
	if not await _start_actual_path_section(identity):
		await _finish()
		return
	_expect(tribe.village().schema == 8 and PathModel.active(tribe.village()) and PathModel.completed(tribe.village()) == 0 and tribe.village().stock.stone == paid_stock.stone - 1, "Public path input did not reserve exactly one stone without an instant receipt")
	_expect(not tribe.issue_order("wood") and not tribe.assign_profession("forester"), "Bound path builder accepted competing work")
	await _path_wait("path actual transported partial work", func() -> bool: return PathModel.active(tribe.village()) and float(tribe.village().project.progress) >= 0.75, 25000)
	if not PathModel.active(tribe.village()) or float(tribe.village().project.progress) < 0.75:
		_expect(false, "No real partial path work was reached")
		await _finish()
		return
	await _click(tribe.panel._construction._pause)
	_expect(PathConstruction.state(tribe.village().project) == "paused" and PathModel.completed(tribe.village()) == 0, "Existing construction pause did not hold the partial path")
	var held: Dictionary = tribe.village().project.duplicate(true)
	await _frames(12)
	_expect(tribe.village().project == held, "Paused path work advanced or changed its escrow")
	# Cancellation uses the existing two-click confirmation and physical recovery.
	await _click(tribe.panel._construction._cancel)
	await _click(tribe.panel._construction._cancel)
	await _path_wait("path real cancellation cargo recovery", func() -> bool: return tribe.village().project.is_empty(), 30000)
	_expect(tribe.village().project.is_empty() and tribe.village().stock == paid_stock and PathModel.completed(tribe.village()) == 0, "Cancelled path did not return exactly its actual stone through the existing recovery")
	var recovered: Dictionary = tribe.village().stock.duplicate(true)
	_expect(not tribe.control_construction("cancel").ok and tribe.village().stock == recovered, "Repeated cancellation duplicated returned path stone")
	if not failures.is_empty() or not await _start_actual_path_section(identity):
		await _finish()
		return
	await _path_wait("path second real partial", func() -> bool: return PathModel.active(tribe.village()) and float(tribe.village().project.progress) >= 0.75, 25000)
	if not PathModel.active(tribe.village()) or float(tribe.village().project.progress) < 0.75:
		_expect(false, "Restarted path did not reach physical partial work")
		await _finish()
		return
	await _click(tribe.panel._construction._pause)
	tribe.panel.toggle_game_pause()
	_expect(paused and PathConstruction.state(tribe.village().project) == "paused", "Public tactical/construction pause did not hold path")
	before = tribe.village().duplicate(true)
	await _frames(12)
	_expect(tribe.village() == before, "Tactical pause advanced path, food or other resident state")
	await _path_views("path-partial")
	_expect(saves.save_now(), "Partial path common save failed: " + saves.last_error)
	_expect(Atomic.write(PATH_CHECKPOINT, {"path": slot, "worker": identity, "village": tribe.village().duplicate(true), "paid_stock": paid_stock}, false) == OK, "Cannot record genuine cold path expectation")
	flow.return_to_title()
	await scene_changed
	var arguments: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path]
	if DisplayServer.get_name() == "headless": arguments.append("--headless")
	else: arguments.append_array(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--resolution", "1280x720"])
	arguments.append_array(["--", "--path-world-cold"])
	if not capture_dir.is_empty(): arguments.append_array(["--capture", capture_dir])
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	print(output)
	_expect(code == 0 and str(output).contains("LOCAL_PATH_WORLD_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Actual path cold continuation failed")
	if failures.is_empty(): print("LOCAL_PATH_WORLD_PASSED")
	await _finish()

func _start_actual_path_section(identity: String) -> bool:
	tribe.select_member(identity)
	tribe.panel.refresh()
	tribe.local_path.controls.refresh()
	await _click(tribe.local_path.controls.build_button)
	var ready: bool = PathModel.active(tribe.village()) and tribe.village().project.get("resident_id") == identity
	_expect(ready, "Actual build-next button did not create a paid path section: " + str(tribe.local_path.presentation()))
	return ready

func _cold_path_world() -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(PATH_CHECKPOINT))
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null:
		_expect(false, "Cold path sphere did not load")
		return
	_expect(paused and BenchMigration.fingerprint(tribe.village()) == BenchMigration.fingerprint(expected.village), "Closed game/load changed partial path, escrow, food or actor work")
	flow.resume()
	if not await _wait_for_tribe("cold path activation"): return
	tribe.select_member(expected.worker)
	_expect(PathConstruction.state(tribe.village().project) == "paused", "Cold path lost its construction pause")
	var partial: Dictionary = tribe.village().project.duplicate(true)
	await _frames(12)
	_expect(tribe.village().project == partial, "Loaded construction pause performed free work")
	await _click(tribe.panel._construction._pause)
	await _path_wait("path cold actual first completion", func() -> bool: return PathModel.completed(tribe.village()) == 1 and tribe.village().project.is_empty(), 25000)
	_expect(PathModel.completed(tribe.village()) == 1 and tribe.village().project.is_empty() and tribe.village().stock.stone == expected.paid_stock.stone - 1, "Cold path completion duplicated its receipt or failed its paid work")
	if not failures.is_empty(): return
	# Finish the entire actual certified corridor, including its short final
	# section. Each section still pays one stone; the genuine procurement above
	# supplies four after quarry costs. No transform/velocity/completion is injected.
	var target: int = PathModel.sections(tribe.village()).size()
	for completed_count in range(2, target + 1):
		if not await _start_actual_path_section(expected.worker): return
		await _path_wait("path real next completed section " + str(completed_count), func() -> bool: return PathModel.completed(tribe.village()) == completed_count and tribe.village().project.is_empty(), 25000)
		_expect(PathModel.completed(tribe.village()) == completed_count and tribe.village().project.is_empty(), "Next actual paid path section did not complete")
		if not failures.is_empty(): return
	_expect(PathModel.completed(tribe.village()) == target and tribe.village().project.is_empty() and tribe.village().stock.stone == expected.paid_stock.stone - target, "Entire completed path, including the short final section, did not conserve one actual stone per section")
	_expect(tribe.local_path.presentation().reason == "PATH_COMPLETE", "Completed paid path did not show its completion after spending the final stone")
	await _measure_actual_path_walk(expected.worker)
	tribe.panel.toggle_game_pause()
	_expect(paused, "Completed path capture did not pause the live game")
	await _path_views("path-paid")
	_expect(saves.save_now(), "Completed paid path common save failed")
	var finished: Dictionary = tribe.village().duplicate(true)
	var accepted: Dictionary = saves._read_save(expected.path)
	var future: Dictionary = accepted.duplicate(true)
	future.game_state.campaign.bodies[state.active_body_id].tribe.schema = 9
	var future_path: String = "user://future-local-path.json"
	_expect(Atomic.write(future_path, future, false) == OK and Atomic.write(future_path + ".bak", accepted, false) == OK, "Cannot prepare future Village9 primary with a valid Village8 backup")
	var primary_bytes: PackedByteArray = FileAccess.get_file_as_bytes(future_path)
	var backup_bytes: PackedByteArray = FileAccess.get_file_as_bytes(future_path + ".bak")
	saves.save_path = future_path
	_expect(not saves.load_now() and not saves.save_now() and FileAccess.get_file_as_bytes(future_path) == primary_bytes and FileAccess.get_file_as_bytes(future_path + ".bak") == backup_bytes, "Future Village9 fell back to backup or overwrote primary/backup bytes")
	saves.save_path = expected.path
	if not saves.load_now():
		_expect(false, "Valid paid path slot did not recover after future-version protection")
		return
	flow.return_to_title()
	await scene_changed
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	_expect(tribe != null and BenchMigration.fingerprint(tribe.village()) == BenchMigration.fingerprint(finished), "Completed path reload repeated receipts/materials or produced closed work")
	if failures.is_empty(): print("LOCAL_PATH_WORLD_COLD_PASSED")

func _measure_actual_path_walk(identity: String) -> void:
	var actor: CharacterBody3D = tribe.actors.get(identity) as CharacterBody3D
	if not is_instance_valid(actor):
		_expect(false, "Actual path worker is missing for ordinary walking")
		return
	tribe.select_member(identity)
	_expect(tribe.issue_order("move", tribe.anchor()), "Ordinary path walking command was rejected")
	var deadline: int = Time.get_ticks_msec() + 15000
	var samples: Array[Dictionary] = []
	var boosted: int = 0
	var previous_disable: bool = root.disable_3d
	if not capture_dir.is_empty(): root.disable_3d = true
	# physics_frame is emitted BEFORE node physics callbacks. Align once, then
	# sample from that boundary to the next: exactly one controller movement.
	# A process_frame can follow several physics ticks; its last velocity would
	# not describe the whole aggregated before/after interval at a road boundary.
	await physics_frame
	while Time.get_ticks_msec() < deadline and tribe.member_record(identity).order == "move":
		var before_tick: int = Engine.get_physics_frames()
		var before: Dictionary = Space.encode(tribe, actor.global_position)
		var needs: float = minf(float(tribe.member_record(identity).hunger), float(tribe.member_record(identity).hydration))
		var baseline: float = 3.8 * tribe._state.simulation_delta(1.0) * (0.6 if needs < 20.0 else 1.0)
		await physics_frame
		_expect(Engine.get_physics_frames() == before_tick + 1, "Actual path walking sample did not cover exactly one physics tick")
		var after: Dictionary = Space.encode(tribe, actor.global_position)
		var speed: float = actor.velocity.slide(actor.up_direction).length()
		if baseline <= 0 or PathModel.Home.distance(before, after) <= 0.00001 or speed <= 0.01: continue
		var factor: float = PathGeometry.factor(tribe.village()[PathModel.FIELD], before, after, actor.is_on_floor(), {"near": true, "explicitly_paced": false, "fresh_ground": Callable(tribe.local_path, "_ground"), "fresh_edge": Callable(tribe.local_path, "_safe_edge").bind(actor)})
		_expect(speed <= baseline * 1.20 + 0.002, "Actual ordinary footpath walking exceeded the single1.20 multiplier")
		if speed > baseline * 1.10:
			boosted += 1
			_expect(factor == 1.20, "Actual walking received road speed outside a fully paid fresh physical interval")
		if samples.size() < 120: samples.append({"physics_from": before_tick, "physics_to": Engine.get_physics_frames(), "from": before, "to": after, "baseline": baseline, "actual_velocity": speed, "fresh_interval_factor": factor})
	root.disable_3d = previous_disable
	print("LOCAL_PATH_ACTUAL_WALK ", JSON.stringify({"worker": identity, "boosted_samples": boosted, "samples": samples}))
	_expect(tribe.member_record(identity).order == "wait" and boosted > 0, "Actual ordinary walking did not finish with a measured paid-path benefit")

func _path_wait(label: String, predicate: Callable, milliseconds: int) -> void:
	await _work_until(label, predicate, milliseconds)
	if predicate.call(): return
	var residents: Array[Dictionary] = []
	for member: Dictionary in tribe.village().members:
		var actor: CharacterBody3D = tribe.actors.get(str(member.id)) as CharacterBody3D
		residents.append({"id": member.id, "position": member.position, "physical": Space.encode(tribe, actor.global_position) if is_instance_valid(actor) else null, "order": member.order, "stage": member.stage, "cargo": member.cargo, "construction_id": member.construction_id, "blocked": member.blocked})
	print("LOCAL_PATH_WORLD_DIAGNOSTIC ", JSON.stringify({"label": label, "project": tribe.village().project, "path": tribe.village().get(PathModel.FIELD, {}), "residents": residents, "presentation": tribe.local_path.presentation(), "status": tribe.status}))

func _path_views(prefix: String) -> void:
	var before: String = BenchMigration.fingerprint(tribe.body())
	var previous: String = TranslationServer.get_locale()
	for locale: String in ["de", "en"]:
		root.get_node("LocaleManager")._apply(locale)
		tribe.panel.refresh()
		tribe.local_path.controls.refresh()
		var controls: Node = tribe.local_path.controls
		tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(controls.get_parent() as Control)
		await tribe.panel._scroll_to_detail(controls.status_label)
		await _frames(4)
		_expect(not controls.status_label.text.contains("PATH_") and not controls.build_button.text.contains("PATH_"), "Public path work controls are untranslated")
		_bench_capture_targets = [controls.status_label]
		await _capture(prefix + "-" + locale)
		_bench_capture_targets.clear()
	root.get_node("LocaleManager")._apply(previous)
	_expect(BenchMigration.fingerprint(tribe.body()) == before, "Paused path views changed authoritative state")
