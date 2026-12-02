extends "res://tests/cultivated_field_world_test.gd"
## Genuine prior-stage schema6 prerequisite and its complete original userdata.
## The retained positive native Field run supplied these bytes; the fixed slot
## hash below binds that real garden/tool stage, including its original regions.
## This test never changes stock, fauna bodies, actor positions or saved receipts.
const PREREQUISITE_ZIP: String = "res://tests/fixtures/d4/plow-prerequisite.zip"
const PLOW_CHECKPOINT: String = "user://field-plow-world.json"
const SOURCE_SIZE: int = 121713
const SOURCE_SHA: String = "4dc9c5b0cf4cbe505ba779b456515bc0714587fafd4145013963c47b1f0bda3e"

const PlowExposure = preload("res://world/weather/r33_exposure_runtime.gd")

class PlowWeatherPort:
	extends Node
	var handler: Node3D
	var calls: int = 0
	var last_order: String = ""
	var normal: Dictionary = {"extreme_storm_schema": 1, "preview": false, "hazard_intensity": 1.0, "wind_velocity": [1.0, 0.0, 0.0]}
	func suspends_resident_work(actor: Node3D, order: String) -> bool:
		if actor == handler:
			calls += 1
			last_order = order
		return PlowExposure.suspends_work(normal, PlowExposure.protection(actor, normal), order)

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
	_plow_trace("bootstrap_title_begin")
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	_plow_trace("bootstrap_title_ready")
	if "--plow-world-cold" in args:
		await _cold_plow_world()
		await _finish()
		return
	if "--plow-source" not in args and not _install_plow_prerequisite():
		await _finish()
		return
	var source: String = args[args.find("--plow-source") + 1] if "--plow-source" in args else "user://d4-checkpoint/actual-schema6-garden-tool.json"
	var source_bytes: PackedByteArray = FileAccess.get_file_as_bytes(source)
	_expect(source_bytes.size() == SOURCE_SIZE and FileAccess.get_sha256(source) == SOURCE_SHA, "Plow prerequisite must be the exact genuine stage6 garden/tool slot")
	if not failures.is_empty():
		await _finish()
		return
	var path: String = "user://saves/slot_d4_plow_checkpoint.json"
	_expect(saves.is_slot_path(path), "Plow prerequisite must use the existing managed slot contract")
	_expect(_copy_actual_slot(source, path), "Could not copy genuine plow prerequisite")
	flow.load_game(path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	var loaded: bool = not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE
	_expect(loaded, "Genuine managed plow slot did not load: scene=" + current_scene.scene_file_path + " loading=" + str(flow.loading) + " error=" + str(saves.last_error))
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	_expect(tribe != null, "Loaded plow prerequisite has no actual Nest/Tribe")
	if not loaded or tribe == null or not await _wait_for_tribe("plow genuine stage6 activation"):
		await _finish()
		return
	_expect(tribe.village().schema == 6 and tribe.village().garden == 1 and not tribe.village().has(Field.FIELD), "Genuine prerequisite has changed schema/garden/field")
	if not failures.is_empty():
		await _finish()
		return
	var identity: String = tribe.village().members[1].id
	# The normal economy supplies the implement and its production prerequisites.
	if not await _plow_material("wood", 10):
		await _finish()
		return
	if not await _plow_material("stone", 2):
		await _finish()
		return
	if not await _plow_home():
		await _finish()
		return
	var produced_before: Dictionary = tribe.village().economy.produced.duplicate(true)
	tribe.select_all()
	if not await _place_plow_station("forester"):
		await _finish()
		return
	await _work_until("plow actual forester", func() -> bool: return tribe.village().economy.stations.has("forester") and tribe.village().project.is_empty(), 45000)
	var forester_ready: bool = tribe.village().economy.stations.has("forester") and tribe.village().project.is_empty()
	_expect(forester_ready, "Actual forester prerequisite did not finish")
	if not forester_ready:
		_plow_material_diagnostic("wood", 0)
		await _finish()
		return
	tribe.select_all()
	if not await _place_plow_station("fiberbed"):
		await _finish()
		return
	await _work_until("plow actual fiberbed", func() -> bool: return tribe.village().economy.stations.has("fiberbed") and tribe.village().project.is_empty(), 45000)
	var fiberbed_ready: bool = tribe.village().economy.stations.has("fiberbed") and tribe.village().project.is_empty()
	_expect(fiberbed_ready, "Actual fiberbed prerequisite did not finish")
	if not fiberbed_ready:
		_plow_material_diagnostic("fiber", 0)
		await _finish()
		return
	# The first forester retains the existing finite wood ledger. While its
	# remaining stock exceeds the bounded renewable capacity, zero new wood
	# production is correct. Require another real pickup from that same source.
	var wood_stock_before: int = int(tribe.village().stock.wood)
	var wood_remaining_before: int = int(tribe.village().deposits.wood.remaining)
	if not await _plow_material("wood", maxi(wood_stock_before + 1, 4)):
		await _finish()
		return
	var wood_picked_up: bool = int(tribe.village().stock.wood) > wood_stock_before and int(tribe.village().deposits.wood.remaining) < wood_remaining_before
	_expect(wood_picked_up, "Post-station wood did not physically leave its finite source and arrive in stock")
	print("FIELD_PLOW_WOOD_PICKUP ", JSON.stringify({"stock_before": wood_stock_before, "stock_after": tribe.village().stock.wood,
		"remaining_before": wood_remaining_before, "remaining_after": tribe.village().deposits.wood.remaining,
		"produced_before": produced_before.wood, "produced_after": tribe.village().economy.produced.wood}))
	if not wood_picked_up:
		_plow_material_diagnostic("wood", maxi(wood_stock_before + 1, 4))
		await _finish()
		return
	# Stage ordinary food deliveries around the renewable fiber trip; retain
	# the final twelve-food target and every original bounded gather guard.
	if not await _plow_material("food", 6):
		await _finish()
		return
	if not await _plow_material("fiber", 2):
		await _finish()
		return
	if not await _plow_material("food", 12):
		await _finish()
		return
	await _work_until("plow actual renewable fiber", func() -> bool: return int(tribe.village().economy.produced.fiber) > int(produced_before.fiber), 15000)
	_expect(int(tribe.village().economy.produced.fiber) > int(produced_before.fiber), "Normal renewable fiber production did not run")
	if not failures.is_empty():
		_plow_material_diagnostic("fiber", 2)
		await _finish()
		return
	if not await _plow_home():
		await _finish()
		return
	tribe.select_member(identity)
	var animal_id: String = ""
	var paid_stock: Dictionary = tribe.village().stock.duplicate(true)
	var runtime: Node = tribe.field_plow
	var blocker: FileAccess = FileAccess.open("user://plow-blocker", FileAccess.WRITE)
	blocker.store_string("not a directory")
	blocker.close()
	saves.save_path = "user://plow-blocker/save.json"
	var before: Dictionary = tribe.village().duplicate(true)
	_expect(not runtime.command("build", animal_id).ok and tribe.village() == before, "Failed build save changed project/materials/schema")
	saves.save_path = path
	tribe.panel.refresh()
	var controls: Node = tribe.panel._plow_controls
	await _click(controls._buttons.build)
	var build_started: bool = tribe.village().project.get("kind") == "field_plow" and tribe.village().get(Field.FIELD, {}).get("schema") == 2 and tribe.village()[Field.FIELD].plow_receipt.is_empty()
	_expect(build_started, "Public paid plow build did not use existing lazy project: " + runtime.feedback)
	if not build_started:
		_plow_material_diagnostic("fiber", 2)
		await _finish()
		return
	await _work_until("plow real material trips and fifteen second build", func() -> bool: return not tribe.village().get(Field.FIELD, {}).get("plow_receipt", {}).is_empty(), 45000)
	var build_complete: bool = not tribe.village().get(Field.FIELD, {}).get("plow_receipt", {}).is_empty()
	_expect(build_complete, "Actual paid plow construction did not finish")
	if not build_complete:
		_plow_material_diagnostic("fiber", 2)
		await _finish()
		return
	_expect(tribe.village().stock.wood == paid_stock.wood - 4 and tribe.village().stock.fiber == paid_stock.fiber - 2, "Paid plow did not conserve4wood/2fiber")
	_expect(tribe.village()[Field.FIELD].schema == 2, "Paid completion did not install Field2")
	if not await _plow_home():
		await _finish()
		return
	tribe.select_member(identity)
	animal_id = await _tame_actual_draught(identity)
	if animal_id.is_empty():
		await _finish()
		return
	_expect(tribe.domestication.issue_command(animal_id, "follow").ok, "Handler follow prerequisite lost")
	_expect(runtime.command("assign", animal_id).ok, "Actual two-actor harness assignment rejected: " + runtime.feedback)
	await _plow_wait("plow actual physical partial stroke", func() -> bool: return Field.total_work(tribe.village()) >= 0.4, 45000)
	_expect(Field.total_work(tribe.village()) > 0 and Field.completed(tribe.village()) < 8, "No actual partial plow work")
	# Preserve the failed prerequisite; weather/cold cases require real partial work.
	if not failures.is_empty():
		await _finish()
		return
	await _plow_weather_hold(identity)
	if not failures.is_empty():
		await _finish()
		return
	_expect(runtime.command("pause", animal_id).ok, "Public pause failed")
	_plow_resource_selector_probe(identity)
	var partial: Array = Field.work(tribe.village()).duplicate()
	await _frames(20)
	_expect(Field.work(tribe.village()) == partial, "Paused plow advanced")
	# A real collision cage holds the animal; no route/arrival flag is forged.
	var obstacle: Node3D = _plow_obstacle(tribe.domestication.actor_for(animal_id))
	_expect(runtime.command("resume", animal_id).ok, "Cannot resume toward actual obstacle")
	await _work_until("plow real blocked animal", func() -> bool: return tribe.domestication.actor_for(animal_id).status == "Weg blockiert", 12000)
	partial = Field.work(tribe.village()).duplicate()
	await _frames(20)
	_expect(Field.work(tribe.village()) == partial, "Blocked animal credited handler-only or blade-only motion")
	obstacle.queue_free()
	await _frames(2)
	_expect(runtime.command("pause", animal_id).ok, "Cannot pause blocked team")
	# D2 loss/order reconciliation is part of its existing atomic transaction.
	before = tribe.village().duplicate(true)
	var before_registry: Dictionary = tribe.domestication.current_registry().duplicate(true)
	saves.save_path = "user://plow-blocker/save.json"
	_expect(not tribe.domestication.issue_command(animal_id, "wait").ok and tribe.village() == before and tribe.domestication.current_registry() == before_registry, "Failed D2 command split animal and field transaction")
	saves.save_path = path
	_expect(tribe.domestication.issue_command(animal_id, "wait").ok, "Actual D2 wait failed")
	_expect(Field.work(tribe.village()) == partial and runtime.binding().get("state") != "working", "Actual D2 wait left productive binding")
	_expect(tribe.domestication.issue_command(animal_id, "follow").ok, "Cannot restore original D2 follow")
	if runtime.binding().is_empty(): _expect(runtime.command("assign", animal_id).ok, "Cannot reattach preserved paid plow")
	_expect(runtime.command("pause", animal_id).ok, "Cannot preserve paused binding for cold continuation")
	tribe.panel.toggle_game_pause()
	await _plow_views("plow-partial")
	_expect(saves.save_now(), "Actual partial plow save failed")
	_expect(_copy_actual_slot(path, "user://plow-old-field-reader-primary.json"), "Could not preserve genuine Field2 old-reader primary")
	_expect(_copy_actual_slot(source, "user://plow-old-field-reader-compatible.json"), "Could not preserve genuine old-reader compatible backup")
	_expect(Atomic.write(PLOW_CHECKPOINT, {"path": path, "worker": identity, "animal": animal_id, "village": tribe.village().duplicate(true)}, false) == OK, "Plow partial expectation could not save")
	_plow_trace("warm_title_begin")
	flow.return_to_title()
	await scene_changed
	_plow_trace("warm_title_ready")
	var arguments: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path]
	if DisplayServer.get_name() == "headless": arguments.append("--headless")
	else: arguments.append_array(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--resolution", "1280x720"])
	var diagnostic_dir: String = OS.get_environment("VOXELVERSE_VALIDATION_DIAGNOSTIC_DIR")
	if not diagnostic_dir.is_empty():
		arguments.append_array(["--log-file", diagnostic_dir.path_join("field_plow_world_cold.log")])
	arguments.append_array(["--", "--plow-world-cold"])
	if not capture_dir.is_empty(): arguments.append_array(["--capture", capture_dir])
	var output: Array = []
	_plow_trace("warm_cold_process_begin")
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	_plow_trace("warm_cold_process_return")
	print(output)
	_expect(code == 0 and str(output).contains("FIELD_PLOW_WORLD_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Actual plow cold continuation failed")
	if failures.is_empty(): print("FIELD_PLOW_WORLD_PASSED")
	await _finish()

func _plow_weather_hold(identity: String) -> void:
	# The team, paid implement and partial soil come from the real game above.
	# Only the normal-storm input port is synthetic; cover uses actual physics.
	var actor: CharacterBody3D = tribe.actors[identity]
	var runtime: Node = tribe.field_plow
	var port := PlowWeatherPort.new()
	port.handler = actor
	var cover: Dictionary = PlowExposure.protection(actor, port.normal)
	_expect(not bool(cover.get("protected", true)), "Actual partial plow handler is not exposed for weather hold")
	_expect(runtime.binding().get("state") == "working" and runtime.binding().get("handler_id") == identity and tribe.member_record(identity).order == "wait", "Weather regression needs genuine working wait-order plow binding")
	if bool(cover.get("protected", true)) or runtime.binding().get("state") != "working":
		port.free()
		return
	var previous_weather: Array[Node] = []
	for weather: Node in get_nodes_in_group(&"campaign_weather"):
		previous_weather.append(weather)
		weather.remove_from_group(&"campaign_weather")
	current_scene.add_child(port)
	port.add_to_group(&"campaign_weather")
	_expect(get_first_node_in_group(&"campaign_weather") == port, "Controlled weather port did not own the temporary group")
	var held_member: Dictionary = tribe.member_record(identity).duplicate(true)
	var held_soil: Array = Field.work(tribe.village()).duplicate()
	for tick in range(2):
		await physics_frame
		await process_frame
	var held_unchanged: bool = tribe.member_record(identity) == held_member and Field.work(tribe.village()) == held_soil
	var zero_velocity: bool = actor.velocity == Vector3.ZERO
	_expect(port.calls >= 2 and port.last_order == "tool", "Controller did not classify active plow as productive weather work")
	_expect(held_unchanged and zero_velocity, "Exposed storm changed actual plow member/soil or kept handler moving")
	# Always restore the real weather owners before any continuation assertion.
	port.remove_from_group(&"campaign_weather")
	for weather: Node in previous_weather:
		if is_instance_valid(weather): weather.add_to_group(&"campaign_weather")
	port.queue_free()
	for weather: Node in previous_weather:
		_expect(is_instance_valid(weather) and weather.is_in_group(&"campaign_weather"), "Weather regression did not restore original weather owner")
	var before_resume: float = Field.total_work(tribe.village())
	for tick in range(2):
		await physics_frame
		await process_frame
	_expect(runtime.binding().get("state") == "working" and Field.total_work(tribe.village()) > before_resume, "Restored actual weather did not allow fresh physical plow continuation")
	print("FIELD_PLOW_WEATHER_HOLD ", JSON.stringify({"handler": identity, "held_member": held_unchanged, "handler_zero_velocity": zero_velocity, "restored_weather_nodes": previous_weather.size(), "work_before_resume": before_resume, "work_after_resume": Field.total_work(tribe.village())}))

func _tame_actual_draught(handler: String) -> String:
	var host: Node = tribe.domestication
	await _work_until("plow live D1 draught species", func() -> bool: return not _actual_draught().is_empty(), 30000)
	var target: String = _actual_draught()
	_expect(not target.is_empty(), "No actual near D1 draught animal")
	if target.is_empty(): return ""
	tribe.select_member(handler)
	var attempts: int = 0
	while attempts < 12:
		attempts += 1
		_expect(host.approach(target), "Cannot physically approach actual D1 draught animal")
		await _work_until("plow handler approaches actual animal", func() -> bool: return tribe.member_record(handler).order == "wait", 15000)
		var offered: Dictionary = host.offer(target)
		if not offered.ok: continue
		await _work_until("plow actual food offer", func() -> bool: return host.controller.record(target).get("pending", {}).is_empty(), 6000)
		if host.controller.record(target).get("status") == "tamed": return target
	_expect(false, "Actual D1 draught taming did not finish: " + host.status)
	return ""

func _plow_home() -> bool:
	var previous_failures: int = failures.size()
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Plow carriers cannot return home")
	await _work_until("plow carriers return home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)
	var arrived: bool = tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == "")
	_expect(arrived, "Actual prerequisite carriers did not return home")
	if not arrived or failures.size() != previous_failures:
		_plow_material_diagnostic("", 0)
		return false
	return true

func _plow_wait(label: String, predicate: Callable, milliseconds: int) -> void:
	await _work_until(label, predicate, milliseconds)
	if predicate.call(): return
	var runtime: Node = tribe.field_plow
	print("FIELD_PLOW_PHYSICAL_DIAGNOSTIC ", JSON.stringify({"label": label, "feedback": runtime.feedback, "cell": runtime._cell, "phase": runtime._phase, "proof": runtime._proof, "work": Field.work(tribe.village())}))

	print("FIELD_PLOW_FAILED_GUARD_INPUTS ", JSON.stringify(_plow_failed_guard_snapshot()))

func _cold_plow_world() -> void:
	_plow_trace("cold_entry")
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(PLOW_CHECKPOINT))
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	_plow_trace("cold_load_begin")
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	_plow_trace("cold_load_return")
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null:
		_expect(false, "Cold plow sphere did not load")
		return
	_expect(paused and BenchMigration.fingerprint(tribe.village()) == BenchMigration.fingerprint(expected.village), "Cold/offline load changed partial soil, stock or receipt")
	flow.resume()
	_plow_trace("cold_navigation_begin")
	if not await _wait_for_tribe("cold plow activation"): return
	_plow_trace("cold_navigation_ready")
	tribe.select_member(expected.worker)
	var runtime: Node = tribe.field_plow
	var partial: Array = Field.work(tribe.village()).duplicate()
	await _frames(12)
	_expect(Field.work(tribe.village()) == partial, "Cold paused binding worked without fresh proof")
	_expect(runtime.command("resume", expected.animal).ok, "Cannot resume paid partial plow after cold load")
	_plow_trace("cold_work_begin")
	await _plow_wait("cold actual plow completion", func() -> bool: return Field.completed(tribe.village()) == 8, 90000)
	_plow_trace("cold_work_return")
	_expect(Field.completed(tribe.village()) == 8 and Field.growth_rate(tribe.village()) == 1.25, "Cold physical plow did not finish bounded eight cells")
	tribe.panel.toggle_game_pause()
	await _plow_views("plow-complete")
	_plow_trace("cold_views_return")
	_expect(saves.save_now(), "Completed plow did not save")
	var finished: Dictionary = tribe.village().duplicate(true)
	var accepted: Dictionary = saves._read_save(expected.path)
	var future: Dictionary = accepted.duplicate(true)
	future.game_state.campaign.bodies[state.active_body_id].tribe[Field.FIELD].schema = 3
	var future_path: String = "user://future-plow.json"
	_expect(Atomic.write(future_path, future, false) == OK and Atomic.write(future_path + ".bak", accepted, false) == OK, "Future plow primary/backup could not save")
	saves.save_path = future_path
	var future_bytes: String = FileAccess.get_file_as_string(future_path)
	_expect(not saves.load_now() and not saves.save_now() and FileAccess.get_file_as_string(future_path) == future_bytes, "Future Field3 primary used compatible backup or was overwritten")
	saves.save_path = expected.path
	var compatible: bool = saves.load_now()
	_expect(compatible, "Compatible plow slot did not recover after protected future primary")
	if not compatible: return
	_plow_trace("cold_completed_title_begin")
	flow.return_to_title()
	await scene_changed
	_plow_trace("cold_completed_title_ready")
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	_plow_trace("cold_completed_reload_begin")
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	_plow_trace("cold_completed_reload_return")
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	_expect(tribe != null and Field.work(tribe.village()) == Field.work(finished) and tribe.village().get(Field.FIELD, {}).get("plow_receipt") == finished[Field.FIELD].plow_receipt and tribe.village().stock == finished.stock, "Completed reload duplicated receipt, material or closed soil work")
	_plow_trace("cold_final_assertions_return")
	if failures.is_empty(): print("FIELD_PLOW_WORLD_COLD_PASSED")

func _plow_views(prefix: String) -> void:
	var before: String = BenchMigration.fingerprint(tribe.body())
	var previous: String = TranslationServer.get_locale()
	for locale: String in ["de", "en"]:
		root.get_node("LocaleManager")._apply(locale)
		tribe.panel.refresh()
		tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(tribe.panel._work_page)
		var controls: Node = tribe.panel._plow_controls
		await tribe.panel._scroll_to_detail(controls._detail)
		await _frames(4)
		_expect(not controls._detail.text.contains("PLOW_") and not controls._heading.text.contains("PLOW_"), "Public plow view contains untranslated keys")
		_bench_capture_targets = [controls._detail]
		await _capture(prefix + "-" + locale)
		_bench_capture_targets.clear()
	root.get_node("LocaleManager")._apply(previous)
	_expect(BenchMigration.fingerprint(tribe.body()) == before, "Paused plow views mutated actual body")

func _plow_obstacle(animal: CharacterBody3D) -> Node3D:
	var obstacle := Node3D.new()
	current_scene.add_child(obstacle)
	var up: Vector3 = animal.up_direction
	var forward: Vector3 = animal.plow_rear_direction()
	var right: Vector3 = forward.cross(up).normalized()
	for index in range(4):
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		obstacle.add_child(wall)
		var side: Vector3 = right if index < 2 else forward
		wall.global_position = animal.global_position + side * (-0.85 if index % 2 == 0 else 0.85) + up * 0.7
		wall.global_basis = Basis.looking_at(forward, up)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.18, 2.0, 1.9) if index < 2 else Vector3(1.9, 2.0, 0.18)
		shape.shape = box
		wall.add_child(shape)
	return obstacle

func _actual_draught() -> String:
	for actor: Node3D in tribe.domestication.visible_animals():
		if actor.is_dead: continue
		var suitability: Dictionary = actor.blueprint.get("species", {}).get("domestication", {})
		if "draught" in suitability.get("roles", []): return actor.get_campaign_identity().object_id
	return ""

func _install_plow_prerequisite() -> bool:
	# CI starts with an empty isolated profile. Restore the actual retained
	# support files together with the slot; a JSON-only profile cannot load its
	# RegionStore. Explicit source callers supply their own complete profile.
	var archive := ZIPReader.new()
	if archive.open(PREREQUISITE_ZIP) != OK:
		_expect(false, "Cannot open genuine plow prerequisite archive")
		return false
	var entries: PackedStringArray = archive.get_files()
	var seen: Dictionary = {}
	for entry: String in entries:
		var relative: String = entry.trim_suffix("/")
		if relative.is_empty() or entry.begins_with("/") or entry.contains("\\") or entry.contains(":") or entry.to_utf8_buffer().has(0):
			archive.close()
			_expect(false, "Unsafe path in genuine plow prerequisite archive")
			return false
		for component: String in relative.split("/", true):
			if component in ["", ".", ".."]:
				archive.close()
				_expect(false, "Unsafe path component in genuine plow prerequisite archive")
				return false
		if seen.has(relative):
			archive.close()
			_expect(false, "Duplicate path in genuine plow prerequisite archive")
			return false
		seen[relative] = true
	if not seen.has("d4-checkpoint/actual-schema6-garden-tool.json"):
		archive.close()
		_expect(false, "Genuine plow archive is missing its original stage6 slot")
		return false
	for entry: String in entries:
		var destination: String = "user://" + entry
		var directory: String = destination if entry.ends_with("/") else destination.get_base_dir()
		if DirAccess.make_dir_recursive_absolute(directory) != OK:
			archive.close()
			_expect(false, "Cannot restore genuine plow prerequisite directory")
			return false
		if entry.ends_with("/"): continue
		var original: PackedByteArray = archive.read_file(entry)
		var output: FileAccess = FileAccess.open(destination, FileAccess.WRITE)
		if output == null:
			archive.close()
			_expect(false, "Cannot restore genuine plow prerequisite file")
			return false
		output.store_buffer(original)
		output.flush()
		var problem: Error = output.get_error()
		output.close()
		if problem != OK or FileAccess.get_file_as_bytes(destination) != original:
			archive.close()
			_expect(false, "Restored plow prerequisite differs from genuine archive bytes")
			return false
	archive.close()
	return true

func _place_plow_station(kind: String) -> bool:
	# Rank real valid ground hits by actual distance before opening placement.
	# The writer, live ghost and world click still check the selected site again.
	var candidates: Array[Dictionary] = []
	var positions: Array[Vector3] = []
	for saved_site: Variant in tribe.village().sites:
		positions.append(Space.resolve(tribe, saved_site))
	for point_id: int in tribe.navigation.graph.get_point_ids():
		positions.append(tribe.navigation.graph.get_point_position(point_id))
	for position: Vector3 in positions:
		var point: Vector2 = tribe.camera.unproject_position(position)
		if not Rect2(Vector2.ZERO, Vector2(root.size)).has_point(point): continue
		var hit: Dictionary = tribe.ground_hit(point)
		if hit.is_empty() or not tribe.placement_check(kind, hit.position).ok: continue
		candidates.append({"position": hit.position, "distance": tribe.anchor().distance_squared_to(hit.position)})
	candidates.sort_custom(func(left: Dictionary, right: Dictionary) -> bool: return float(left.distance) < float(right.distance))
	await _click(tribe.panel._buttons[kind])
	if tribe.placement != kind:
		_expect(false, "Cannot enter ordinary plow prerequisite placement: " + kind)
		return false
	for candidate: Dictionary in candidates:
		var point: Vector2 = tribe.camera.unproject_position(candidate.position)
		if not Rect2(Vector2.ZERO, Vector2(root.size)).has_point(point): continue
		var hit: Dictionary = tribe.ground_hit(point)
		if hit.is_empty() or not tribe.placement_check(kind, hit.position).ok: continue
		await _pointer(point)
		if root.gui_get_hovered_control() != null: continue
		if not tribe.building_preview.visible or not tribe.building_preview.result.get("ok", false): continue
		await _world_click(point, MOUSE_BUTTON_RIGHT)
		var committed: bool = tribe.village().project.get("kind") == kind and tribe.last_order_metrics.get("committed", false)
		_expect(committed, "Actual ground click did not create paid prerequisite project: " + kind)
		return committed
	_expect(false, "No visible reachable valid prerequisite site: " + kind + " · " + tribe.status)
	return false

func _plow_material(resource: String, target: int) -> bool:
	var previous_failures: int = failures.size()
	# Reuse the original public gather command and unchanged 45-second guard.
	await _gather_bench(resource, target)
	if int(tribe.village().stock.get(resource, 0)) < target or failures.size() != previous_failures:
		_plow_material_diagnostic(resource, target)
		return false
	return true

func _plow_material_diagnostic(resource: String, target: int) -> void:
	var data: Dictionary = tribe.village()
	var residents: Array[Dictionary] = []
	for member: Dictionary in data.members:
		var actor: Node3D = tribe.actors.get(str(member.id)) as Node3D
		residents.append({"id": member.id, "position": member.position,
			"physical_position": Space.encode(tribe, actor.global_position) if is_instance_valid(actor) else null,
			"order": member.order, "paused_order": member.get("paused_order", ""),
			"stage": member.stage, "cargo": member.cargo, "cargo_source_id": member.get("cargo_source_id", ""),
			"workplace_id": member.get("workplace_id", ""), "destination": member.get("destination"), "blocked": member.blocked,
			"hunger": member.hunger, "hydration": member.hydration})
	print("FIELD_PLOW_MATERIAL_DIAGNOSTIC ", JSON.stringify({"resource": resource, "target": target,
		"anchor": data.anchor, "stock": data.stock, "deposit": data.deposits.get(resource, {}),
		"produced": data.economy.produced, "clocks": data.economy.clocks, "stations": data.economy.stations,
		"project": data.project, "residents": residents, "navigation_ready": tribe.navigation.is_ready(), "status": tribe.status}))

func _plow_resource_selector_probe(handler: String) -> void:
	var members: Array = tribe.village().members
	if members.size() < 3 or members[1].id != handler:
		_expect(false, "Actual selector regression needs its original second-member handler")
		return
	var earlier: String = str(members[0].id)
	var available: String = str(members[2].id)
	var source: String = str(tribe.village().economy.stations.get("forester", {}).get("id", ""))
	var site: Dictionary = tribe.resource_details(source)
	var ready: bool = not site.is_empty() and not site.get("local", false) and site.get("station", false) and site.kind == "wood" and tribe.member_record(earlier).order == "wait" and tribe.member_record(available).order == "wait" and tribe.member_record(handler).order == "wait"
	_expect(ready, "Actual selector fixture lost its original idle residents or paid forester")
	if not ready: return
	var pair: Dictionary = tribe.village()[Field.FIELD].draught.duplicate(true)
	var soil: Array = Field.work(tribe.village()).duplicate()
	tribe.select_member(earlier)
	_expect(tribe.issue_workplace(source), "Earlier resident could not take ordinary existing forester work")
	_expect(tribe._works_at_resource(tribe.member_record(earlier), site), "Earlier resident was not assigned to the exact existing forester")
	_expect(tribe.adjust_resource_workers(source, 1), "Automatic resource assignment stopped at the paused plow handler instead of choosing a free resident")
	_expect(tribe._works_at_resource(tribe.member_record(earlier), site) and tribe._works_at_resource(tribe.member_record(available), site) and tribe.member_record(handler).order == "wait" and tribe.village()[Field.FIELD].draught == pair and Field.work(tribe.village()) == soil, "Resource assignment stole the bound handler or changed paid pair/soil")
	tribe.select_member(earlier)
	_expect(tribe.issue_order("wait"), "Could not restore earlier resident after resource selector probe")
	tribe.select_member(available)
	_expect(tribe.issue_order("wait"), "Could not restore chosen resident after resource selector probe")
	tribe.select_member(handler)
	_expect(tribe.village()[Field.FIELD].draught == pair and Field.work(tribe.village()) == soil, "Selector cleanup changed the paused pair or soil")

func _plow_trace(label: String) -> void:
	print("FIELD_PLOW_PHASE_TRACE ", JSON.stringify({"label": label, "pid": OS.get_process_id(), "wall_ms": Time.get_ticks_msec(), "physics_frames": Engine.get_physics_frames(), "paused": paused, "loading": flow.loading, "scene": current_scene.scene_file_path if current_scene != null else ""}))

func _plow_failed_guard_snapshot() -> Dictionary:
	# Failure-time inputs, not a historical production-guard trace.
	var binding: Dictionary = tribe.field_plow.binding()
	var handler_id: String = str(binding.get("handler_id", ""))
	var animal_id: String = str(binding.get("animal_id", ""))
	var actor: CharacterBody3D = tribe.actors.get(handler_id) as CharacterBody3D
	var animal: CharacterBody3D = tribe.domestication.actor_for(animal_id) as CharacterBody3D
	if not is_instance_valid(actor) or not is_instance_valid(animal): return {"available": false, "binding": binding}
	var before: String = Atomic.stringify(tribe.body(), "")
	var member: Dictionary = tribe.member_record(handler_id)
	var runtime: Node3D = tribe.field_plow
	var row: Dictionary = {"physics_interval": Engine.get_physics_frames(), "wall_ms": Time.get_ticks_msec(), "simulation_clock": state.campaign.data.elapsed_seconds,
		"controller_active": tribe.is_active(), "navigation_ready": tribe.navigation.is_ready(), "navigation_pending": tribe.navigation.pending,
		"binding": runtime.binding().duplicate(true), "member_stage": member.get("stage", ""),
		"runtime_before_tick": {"phase": runtime._phase, "cell": runtime._cell, "feedback": runtime.feedback, "proof": runtime._proof.duplicate(true)},
		"handler": {"position": Space.encode(tribe, actor.global_position), "on_floor": actor.is_on_floor(), "velocity": _plow_diag_vector(actor.velocity), "dead": actor.is_dead},
		"animal": {"position": Space.encode(tribe, animal.global_position), "on_floor": animal.is_on_floor(), "velocity": _plow_diag_vector(animal.velocity), "dead": animal.is_dead}, "work": Field.work(tribe.village()).duplicate()}
	var weather: Node = get_first_node_in_group(&"campaign_weather")
	var weather_hold: bool = false
	if weather != null:
		weather_hold = weather.has_method("suspends_resident_work") and weather.suspends_resident_work(actor, "tool")
		row.weather = {"path": str(weather.get_path()), "suspends_productive_tool": weather_hold, "snapshot": weather.snapshot() if weather.has_method("snapshot") else {}}
	var sockets: Dictionary = runtime.sockets(animal)
	var problems: Array[String] = []
	if sockets.is_empty(): problems.append("BLADE_SOCKETS_INVALID_OR_MISSING")
	else:
		var left: Vector3 = sockets.left.world_transform.origin
		var right: Vector3 = sockets.right.world_transform.origin
		var blade_point: Vector3 = (left + right) * 0.5 + animal.plow_rear_direction() * 1.0
		var floor: Dictionary = _plow_diag_floor(animal, blade_point, 0.85, 6.0)
		row.blade = {"left_socket": Space.encode(tribe, left), "right_socket": Space.encode(tribe, right), "probe_point": Space.encode(tribe, blade_point), "floor": floor}
		if not floor.ready: problems.append("BLADE_GROUND_NOT_LOADED")
		if not floor.hit: problems.append("BLADE_FLOOR_RAY_EMPTY")
		elif not floor.dry: problems.append("BLADE_WATER_CLEARANCE_FAIL")
		else:
			var blade: Vector3 = Space.resolve(tribe, floor.position)
			var up: Vector3 = animal.up_direction
			var side: Vector3 = (right - left).normalized()
			var excluded: Array[RID] = [animal.get_rid(), actor.get_rid()]
			var rays: Array[Dictionary] = []
			for endpoints: Array in [[left, blade + up * 0.25], [right, blade + up * 0.25], [blade - side * 0.16 + up * 0.12, blade + side * 0.16 + up * 0.12]]:
				var query := PhysicsRayQueryParameters3D.create(endpoints[0], endpoints[1], 1 | 2)
				query.exclude = excluded
				var hit: Dictionary = animal.get_world_3d().direct_space_state.intersect_ray(query)
				rays.append({"from": Space.encode(tribe, endpoints[0]), "to": Space.encode(tribe, endpoints[1]), "hit": _plow_diag_hit(hit)})
				if not hit.is_empty(): problems.append("DRAWBAR_RAY_" + str(rays.size()) + "_COLLISION")
			row.blade.drawbar_rays = rays
	var raw_mounts: Dictionary = animal.plow_sockets()
	var mount_descriptions: Dictionary = {}
	for key: String in ["left", "right"]:
		var mount: Dictionary = raw_mounts.get(key, {})
		var description: Dictionary = {"id": mount.get("id"), "schema": mount.get("schema"), "world_transform_present": mount.get("world_transform") is Transform3D, "body_transform_present": mount.get("body_transform") is Transform3D}
		if mount.get("world_transform") is Transform3D:
			var world_pose: Transform3D = mount.world_transform
			description.merge({"world_finite": world_pose.is_finite(), "world_determinant": world_pose.basis.determinant(), "world_origin": Space.encode(tribe, world_pose.origin) if world_pose.is_finite() else {"unavailable": "nonfinite_transform", "raw_origin": str(world_pose.origin)}})
		if mount.get("body_transform") is Transform3D:
			var body_pose: Transform3D = mount.body_transform
			description.body_finite = body_pose.is_finite()
		mount_descriptions[key] = description
	row.sockets = {"raw_keys": raw_mounts.keys(), "validated_keys": runtime.sockets(animal).keys(), "mounts": mount_descriptions}
	var index: int = Field.Plow.next_cell(tribe.village())
	row.model_next_cell = index
	if index >= 0:
		var center: Vector3 = Space.resolve(tribe, Field.cell_position(tribe.village(), index))
		var start: Dictionary = _plow_diag_floor(animal, Space.offset(tribe, center, Vector3(0, 0, -0.35)), 3.5, 7.0)
		var finish: Dictionary = _plow_diag_floor(animal, Space.offset(tribe, center, Vector3(0, 0, 0.35)), 3.5, 7.0)
		row.plot = {"start": start, "finish": finish}
		for key: String in ["start", "finish"]:
			var ground: Dictionary = row.plot[key]
			if not ground.hit: problems.append("PLOT_" + key.to_upper() + "_FLOOR_EMPTY")
			elif ground.normal_dot < 0.70: problems.append("PLOT_" + key.to_upper() + "_NORMAL_BELOW_070")
			elif not ground.dry: problems.append("PLOT_" + key.to_upper() + "_WATER_CLEARANCE_FAIL")
	row.failed_inputs = problems
	row.precheck = "CONTROLLER_INACTIVE" if not tribe.is_active() else "CONTROLLER_NAVIGATION_NOT_READY" if not tribe.navigation.is_ready() else "CONTROLLER_WEATHER_HOLD" if weather_hold else "SETTLE_PAIR_HANDLER_FLOOR" if not actor.is_on_floor() else "SETTLE_PAIR_ANIMAL_FLOOR" if not animal.is_on_floor() else "PLOW_NEEDS" if member.get("stage", "") in ["meal", "drink"] else "PLOW_GROUND_INPUT_FAILURE" if not problems.is_empty() else "NO_INITIAL_GROUND_INPUT_FAILURE_OBSERVED"
	var readonly: bool = Atomic.stringify(tribe.body(), "") == before
	row.body_readonly = readonly
	return row

func _plow_diag_floor(animal: CharacterBody3D, point: Vector3, rise: float, drop: float) -> Dictionary:
	var ready: bool = Space.ground_ready(animal, point)
	var hit: Dictionary = Space.floor_hit(animal, point, rise, drop)
	var row: Dictionary = {"ready": ready, "hit": not hit.is_empty(), "probe": Space.encode(tribe, point), "rise": rise, "drop": drop}
	if not hit.is_empty():
		var sample: Dictionary = Space.sample(animal, hit.position)
		row.merge({"position": Space.encode(tribe, hit.position), "normal": _plow_diag_vector(hit.normal), "normal_dot": hit.normal.dot(animal.up_direction), "water_level": sample.water_level, "altitude": sample.altitude, "dry": float(sample.water_level) < float(sample.altitude) - 0.18, "collider": _plow_diag_hit(hit)})
	return row

func _plow_diag_hit(hit: Dictionary) -> Dictionary:
	if hit.is_empty(): return {}
	var collider: Object = hit.get("collider")
	return {"collider_id": hit.get("collider_id"), "collider_class": collider.get_class() if is_instance_valid(collider) else "", "collider_path": str(collider.get_path()) if is_instance_valid(collider) and collider is Node else "", "rid": hit.rid.get_id() if hit.get("rid") is RID else -1, "shape": hit.get("shape")}

func _plow_diag_vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]
