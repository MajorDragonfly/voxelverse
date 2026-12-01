extends "res://tests/cultivated_field_world_test.gd"
## Genuine prior-stage schema6 prerequisite and its complete original userdata.
## The retained positive native Field run supplied these bytes; the fixed slot
## hash below binds that real garden/tool stage, including its original regions.
## This test never changes stock, fauna bodies, actor positions or saved receipts.
const PREREQUISITE_ZIP: String = "res://tests/fixtures/d4/plow-prerequisite.zip"
const PLOW_CHECKPOINT: String = "user://field-plow-world.json"
const SOURCE_SIZE: int = 121713
const SOURCE_SHA: String = "4dc9c5b0cf4cbe505ba779b456515bc0714587fafd4145013963c47b1f0bda3e"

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
	var identity: String = tribe.village().members[1].id
	# The normal economy supplies the implement and its production prerequisites.
	await _gather_bench("wood", 10)
	await _gather_bench("stone", 2)
	await _plow_home()
	var produced_before: Dictionary = tribe.village().economy.produced.duplicate(true)
	tribe.select_all()
	if not await _place_plow_station("forester"):
		await _finish()
		return
	await _work_until("plow actual forester", func() -> bool: return tribe.village().economy.stations.has("forester") and tribe.village().project.is_empty(), 45000)
	tribe.select_all()
	if not await _place_plow_station("fiberbed"):
		await _finish()
		return
	await _work_until("plow actual fiberbed", func() -> bool: return tribe.village().economy.stations.has("fiberbed") and tribe.village().project.is_empty(), 45000)
	await _gather_bench("wood", 4)
	await _gather_bench("fiber", 2)
	await _gather_bench("food", 12)
	await _work_until("plow actual renewable materials", func() -> bool: return int(tribe.village().economy.produced.wood) > int(produced_before.wood) and int(tribe.village().economy.produced.fiber) > int(produced_before.fiber), 15000)
	_expect(int(tribe.village().economy.produced.wood) > int(produced_before.wood) and int(tribe.village().economy.produced.fiber) > int(produced_before.fiber), "Normal wood/fiber production did not run")
	await _plow_home()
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
	_expect(tribe.village().project.get("kind") == "field_plow" and tribe.village().get(Field.FIELD, {}).get("schema") == 2 and tribe.village()[Field.FIELD].plow_receipt.is_empty(), "Public paid plow build did not use existing lazy project")
	await _work_until("plow real material trips and fifteen second build", func() -> bool: return not tribe.village().get(Field.FIELD, {}).get("plow_receipt", {}).is_empty(), 45000)
	_expect(tribe.village().stock.wood == paid_stock.wood - 4 and tribe.village().stock.fiber == paid_stock.fiber - 2, "Paid plow did not conserve4wood/2fiber")
	_expect(tribe.village()[Field.FIELD].schema == 2, "Paid completion did not install Field2")
	await _plow_home()
	tribe.select_member(identity)
	animal_id = await _tame_actual_draught(identity)
	if animal_id.is_empty():
		await _finish()
		return
	_expect(tribe.domestication.issue_command(animal_id, "follow").ok, "Handler follow prerequisite lost")
	_expect(runtime.command("assign", animal_id).ok, "Actual two-actor harness assignment rejected: " + runtime.feedback)
	await _plow_wait("plow actual physical partial stroke", func() -> bool: return Field.total_work(tribe.village()) >= 0.4, 45000)
	_expect(Field.total_work(tribe.village()) > 0 and Field.completed(tribe.village()) < 8, "No actual partial plow work")
	_expect(runtime.command("pause", animal_id).ok, "Public pause failed")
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
	flow.return_to_title()
	await scene_changed
	var arguments: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path]
	if DisplayServer.get_name() == "headless": arguments.append("--headless")
	else: arguments.append_array(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--resolution", "1280x720"])
	arguments.append_array(["--", "--plow-world-cold"])
	if not capture_dir.is_empty(): arguments.append_array(["--capture", capture_dir])
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	print(output)
	_expect(code == 0 and str(output).contains("FIELD_PLOW_WORLD_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Actual plow cold continuation failed")
	if failures.is_empty(): print("FIELD_PLOW_WORLD_PASSED")
	await _finish()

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

func _plow_home() -> void:
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Plow carriers cannot return home")
	await _work_until("plow carriers return home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)

func _plow_wait(label: String, predicate: Callable, milliseconds: int) -> void:
	await _work_until(label, predicate, milliseconds)
	if predicate.call(): return
	var runtime: Node = tribe.field_plow
	print("FIELD_PLOW_PHYSICAL_DIAGNOSTIC ", JSON.stringify({"label": label, "feedback": runtime.feedback, "cell": runtime._cell, "phase": runtime._phase, "proof": runtime._proof, "work": Field.work(tribe.village())}))

func _cold_plow_world() -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(PLOW_CHECKPOINT))
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null:
		_expect(false, "Cold plow sphere did not load")
		return
	_expect(paused and BenchMigration.fingerprint(tribe.village()) == BenchMigration.fingerprint(expected.village), "Cold/offline load changed partial soil, stock or receipt")
	flow.resume()
	if not await _wait_for_tribe("cold plow activation"): return
	tribe.select_member(expected.worker)
	var runtime: Node = tribe.field_plow
	var partial: Array = Field.work(tribe.village()).duplicate()
	await _frames(12)
	_expect(Field.work(tribe.village()) == partial, "Cold paused binding worked without fresh proof")
	_expect(runtime.command("resume", expected.animal).ok, "Cannot resume paid partial plow after cold load")
	await _plow_wait("cold actual plow completion", func() -> bool: return Field.completed(tribe.village()) == 8, 90000)
	_expect(Field.completed(tribe.village()) == 8 and Field.growth_rate(tribe.village()) == 1.25, "Cold physical plow did not finish bounded eight cells")
	tribe.panel.toggle_game_pause()
	await _plow_views("plow-complete")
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
	flow.return_to_title()
	await scene_changed
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	_expect(tribe != null and Field.work(tribe.village()) == Field.work(finished) and tribe.village().get(Field.FIELD, {}).get("plow_receipt") == finished[Field.FIELD].plow_receipt and tribe.village().stock == finished.stock, "Completed reload duplicated receipt, material or closed soil work")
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
	# Enter the ordinary placement tool, then submit an actual ground-ray click.
	# A zero-destination order alone only opens the preview; it builds nothing.
	await _click(tribe.panel._buttons[kind])
	if tribe.placement != kind:
		_expect(false, "Cannot enter ordinary plow prerequisite placement: " + kind)
		return false
	var candidates: Array[Vector3] = []
	for saved_site: Variant in tribe.village().sites:
		candidates.append(Space.resolve(tribe, saved_site))
	for point_id: int in tribe.navigation.graph.get_point_ids():
		candidates.append(tribe.navigation.graph.get_point_position(point_id))
	for candidate: Vector3 in candidates:
		var point: Vector2 = tribe.camera.unproject_position(candidate)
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
