extends "res://tests/equipment_workbench_world_test.gd"
## Ordinary sphere and inherited public input helpers; the bench probe is unchanged.
const Field = preload("res://world/tribe/cultivated_field.gd")
const FieldSimulation = preload("res://world/tribe/village_simulation.gd")
const FIELD_CHECKPOINT: String = "user://cultivated-field-world.json"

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
		# Only unrecorded raster work is suspended. Original physics, input,
		# navigation, scene loading and watchdogs remain live in both processes.
		root.disable_3d = true
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	if "--field-world-cold" in args:
		await _cold_field_world()
		await _finish()
		return
	_expect(Playtest.start(flow), "Regular sphere setup did not start")
	await _until(func() -> bool:
		var candidate: Node = current_scene.get_node_or_null("Nest/Tribe")
		return candidate != null and candidate.panel.confirmation_open, 90000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null or not tribe.panel.confirmation_open:
		_expect(false, "Regular sphere did not reach ordinary tribal confirmation")
		await _finish()
		return
	tribe.panel.confirm.pressed.emit()
	if not await _wait_for_tribe("bench initial activation"):
		await _finish()
		return
	# Procure the shared tool and garden first; personal craft is a later need.
	await _gather_bench("wood", 8)
	await _gather_bench("stone", 4)
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Workers could not return before finite gathering")
	await _work_until("bench workers home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)
	await _work_until("bench finite admission", func() -> bool: return tribe.village().economy.has(BenchSources.FIELD), 45000)
	var finite: Array[String] = []
	for source: Dictionary in BenchSources.sources(tribe.village(), "flint"):
		if source.remaining == 1 and tribe.resource_areas.reachable(tribe.village().members[0], source): finite.append(source.id)
	if finite.size() < 2:
		_expect(false, "Real shared tool prerequisite lacks two reachable finite flints")
		await _finish()
		return
	for identity: String in finite.slice(0, 2): _expect(tribe.resource_areas.source_workers(identity, 1), "Actual finite source command failed")
	await _work_until("bench finite delivery", func() -> bool: return tribe.village().stock.flint == 2, 45000)
	_expect(tribe.village().stock.flint == 2, "Finite flint did not physically arrive")
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Workers could not return before shared tool")
	await _work_until("bench shared tool home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)
	var shared_stock: Dictionary = tribe.village().stock.duplicate(true)
	await _click(tribe.panel._buttons.tool)
	await _work_until("bench shared tool", func() -> bool: return tribe.village().tools == 1, 45000)
	if tribe.village().tools != 1:
		_expect(false, "Actual shared tool did not finish")
		await _finish()
		return
	_expect(tribe.village().stock.wood == shared_stock.wood - 3 and tribe.village().stock.flint == shared_stock.flint - 2, "Actual shared tool did not pay its original3wood/2flint")
	tribe.select_all()
	var garden_stock: Dictionary = tribe.village().stock.duplicate(true)
	_expect(tribe.issue_order("garden"), "Existing paid garden order rejected")
	await _work_until("field actual garden construction", func() -> bool: return tribe.village().garden == 1, 30000)
	if tribe.village().garden != 1:
		_expect(false, "Existing garden construction did not finish")
		await _finish()
		return
	_expect(tribe.village().stock.wood == garden_stock.wood - 4 and tribe.village().stock.stone == garden_stock.stone - 1, "Actual garden did not pay its original4wood/1stone")
	# Normal player procurement: gather the outstanding personal recipe, then
	# physically return every carrier before selecting its crafter.
	await _gather_bench("wood", 3)
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Personal-recipe carriers could not return home")
	await _work_until("field personal recipe carriers home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)
	var identity: String = tribe.village().members[1].id
	tribe.select_member(identity)
	_expect(not tribe.issue_order("cultivate") and not tribe.village().has(Field.FIELD), "Shared unlock substituted for equipped personal tool")
	_expect(tribe.issue_order("move", tribe.anchor()), "Field resident could not return to workbench")
	await _work_until("field workbench arrival", func() -> bool: return tribe.member_record(identity).order == "wait" and tribe.member_record(identity).cargo == "", 25000)
	detail = tribe.panel._resident_detail
	tribe.panel.refresh()
	var personal_stock: Dictionary = tribe.village().stock.duplicate(true)
	await _click(detail.craft_button)
	_expect(Equipment.bound(tribe.village(), identity), "Field prerequisite did not start actual bench work")
	_expect(tribe.village().stock.wood == personal_stock.wood - 3 and tribe.village().stock.stone == personal_stock.stone - 2, "Actual personal tool did not reserve its original3wood/2stone")
	print("CULTIVATED_FIELD_STAGED_PROCUREMENT ", JSON.stringify({"shared_wood": 3, "shared_flint": 2, "garden_wood": 4, "garden_stone": 1, "personal_wood": 3, "personal_stone": 2, "total_paid_wood": 10, "total_paid_stone": 3, "stock_wood": tribe.village().stock.wood, "stock_stone": tribe.village().stock.stone, "wood_remaining": tribe.village().deposits.wood.remaining, "stone_remaining": tribe.village().deposits.stone.remaining}))
	await _work_until("field personal tool craft", func() -> bool: return Equipment.job(tribe.village()).is_empty(), 15000)
	tribe.panel.refresh()
	await _click(detail.equip_buttons.tool)
	_expect(Equipment.owned(tribe.village(), identity, "tool").get("kind") == "stone_tool", "Actual crafted field tool did not equip")
	tribe.set_physics_process(false)
	var path: String = saves.save_path
	_expect(_copy_actual_slot(path, "user://field-old-reader-compatible.json"), "Could not preserve the actual schema6 slot for the old reader")
	var blocker: FileAccess = FileAccess.open("user://field-blocker", FileAccess.WRITE)
	blocker.store_string("not a directory")
	blocker.close()
	saves.save_path = "user://field-blocker/save.json"
	var before: Dictionary = tribe.village().duplicate(true)
	_expect(before.schema == 6 and not tribe.issue_order("cultivate") and tribe.village() == before, "Failed initial field save changed schema/work/worker")
	saves.save_path = path
	tribe.panel.refresh()
	await _click(tribe.panel._buttons.cultivate)
	_expect(tribe.member_record(identity).order == "cultivate" and tribe.village().schema == 7, "Public cultivation input failed")
	tribe.set_physics_process(true)
	await _field_wait("field actual partial soil", func() -> bool: return Field.total_work(tribe.village()) >= 1.0, 18000)
	tribe.panel.toggle_game_pause()
	_expect(paused and Field.total_work(tribe.village()) > 0 and Field.completed(tribe.village()) < 8, "No physical partial soil was reached")
	before = tribe.village().duplicate(true)
	await _frames(12)
	_expect(tribe.village() == before, "Tactical pause advanced soil or food")
	await _field_views("field-partial")
	await _exported_field_probe(identity)
	_expect(saves.save_now(), "Partial soil common save failed: " + saves.last_error)
	_expect(_copy_actual_slot(path, "user://field-old-reader-primary.json"), "Could not preserve the actual partial schema7 primary for the old reader")
	_expect(Atomic.write(FIELD_CHECKPOINT, {"path": path, "worker": identity, "village": tribe.village().duplicate(true)}, false) == OK, "Partial soil expectation did not save")
	flow.return_to_title()
	await scene_changed
	var arguments: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path]
	if DisplayServer.get_name() == "headless": arguments.append("--headless")
	else: arguments.append_array(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--resolution", "1280x720"])
	arguments.append_array(["--", "--field-world-cold"])
	if not capture_dir.is_empty(): arguments.append_array(["--capture", capture_dir])
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	print(output)
	_expect(code == 0 and str(output).contains("CULTIVATED_FIELD_WORLD_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Actual field cold continuation failed")
	if failures.is_empty(): print("CULTIVATED_FIELD_WORLD_PASSED")
	await _finish()

func _cold_field_world() -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(FIELD_CHECKPOINT))
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null:
		_expect(false, "Cold field sphere did not load")
		return
	_expect(paused and BenchMigration.fingerprint(tribe.village()) == BenchMigration.fingerprint(expected.village), "Closed game/load advanced partial soil, food or resident work")
	flow.resume()
	if not await _wait_for_tribe("cold field activation"): return
	tribe.select_member(expected.worker)
	# A real ordinary assignment suspends the saved field; resume uses its public button.
	var partial: Array = Field.work(tribe.village()).duplicate()
	_expect(tribe.issue_order("wait"), "Cannot suspend actual field worker")
	await _frames(12)
	_expect(Field.work(tribe.village()) == partial, "Wait order lost or advanced saved soil")
	_expect(tribe.issue_order("resume"), "Cannot resume saved field worker: " + tribe.status)
	await _field_wait("field cold actual completion", func() -> bool: return Field.completed(tribe.village()) == 8, 50000)
	_expect(Field.completed(tribe.village()) == 8 and Field.growth_rate(tribe.village()) == 1.25 and tribe.member_record(expected.worker).order == "wait", "Cold physical cultivation did not finish with one bounded benefit")
	tribe.panel.toggle_game_pause()
	await _field_views("field-complete")
	_expect(saves.save_now(), "Completed field common save failed")
	var finished: Dictionary = tribe.village().duplicate(true)
	var accepted: Dictionary = saves._read_save(expected.path)
	var future: Dictionary = accepted.duplicate(true)
	future.game_state.campaign.bodies[state.active_body_id].tribe[Field.FIELD].schema = Field.SCHEMA + 1
	var future_path: String = "user://future-field.json"
	_expect(Atomic.write(future_path, future, false) == OK and Atomic.write(future_path + ".bak", accepted, false) == OK, "Field future primary/backup fixture failed")
	saves.save_path = future_path
	var future_bytes: String = FileAccess.get_file_as_string(future_path)
	_expect(not saves.load_now() and not saves.save_now() and FileAccess.get_file_as_string(future_path) == future_bytes, "Future field primary fell back to backup or was overwritten")
	saves.save_path = expected.path
	var compatible: bool = saves.load_now()
	_expect(compatible, "Compatible field slot did not recover after protected future primary")
	if not compatible: return
	flow.return_to_title()
	await scene_changed
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	_expect(tribe != null and Field.work(tribe.village()) == Field.work(finished) and Field.growth_rate(tribe.village()) == 1.25 and tribe.village().grown == finished.grown and tribe.village().deposits.food == finished.deposits.food, "Completed reload repeated soil benefit or produced closed food")
	if failures.is_empty(): print("CULTIVATED_FIELD_WORLD_COLD_PASSED")

func _field_views(prefix: String) -> void:
	var before: String = BenchMigration.fingerprint(tribe.body())
	var previous: String = TranslationServer.get_locale()
	for locale: String in ["de", "en"]:
		root.get_node("LocaleManager")._apply(locale)
		tribe.panel.refresh()
		tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(tribe.panel._work_page)
		await tribe.panel._scroll_to_detail(tribe.panel._supply)
		await _frames(4)
		_expect(not tribe.panel._supply.text.contains("FIELD_") and tribe.panel._supply.text.contains("8"), "Actual soil status is untranslated")
		_bench_capture_targets = [tribe.panel._supply]
		await _capture(prefix + "-" + locale)
		_bench_capture_targets.clear()
	root.get_node("LocaleManager")._apply(previous)
	_expect(BenchMigration.fingerprint(tribe.body()) == before, "Paused field views changed canonical state")

func _field_wait(context: String, predicate: Callable, milliseconds: int) -> void:
	await _work_until(context, predicate, milliseconds)
	if predicate.call(): return
	for resident: Dictionary in tribe.village().members:
		if resident.order != "cultivate": continue
		var cell: int = Field.next_cell(tribe.village())
		var target: Variant = Field.cell_position(tribe.village(), cell)
		var offset: Vector3 = Field.Home.local_offset(target, resident.position)
		print("CULTIVATED_FIELD_PHYSICAL_DIAGNOSTIC ", JSON.stringify({"context": context, "resident": resident.id, "position": resident.position, "target": target, "cell": cell, "horizontal": Vector2(offset.x, offset.z).length(), "height": offset.y, "blocked": resident.blocked, "navigation_ready": tribe.navigation.is_ready()}))

func _copy_actual_slot(source: String, destination: String) -> bool:
	var original: PackedByteArray = FileAccess.get_file_as_bytes(source)
	if original.is_empty(): return false
	var copy: FileAccess = FileAccess.open(destination, FileAccess.WRITE)
	if copy == null: return false
	copy.store_buffer(original)
	copy.close()
	return FileAccess.get_file_as_bytes(destination) == original

func _exported_field_probe(identity: String) -> void:
	# Actual geometry/export consumer, then an isolated diagnostic simulation.
	# This does not claim a public native Far-travel or obstacle-handoff test.
	var original: String = BenchMigration.fingerprint(tribe.body())
	var exported: Dictionary = await tribe.prepare_far_simulation()
	_expect(paused and not exported.is_empty(), "Paused actual field could not export certified routes")
	if exported.is_empty(): return
	for index in range(Field.CELLS):
		var point: Variant = Field.cell_position(tribe.village(), index)
		var road: Array = FieldSimulation.road_to(exported, point)
		_expect(not road.is_empty() and road.back() == point, "Actual export lost precise field endpoint " + str(index))
	var probe: Dictionary = tribe.village_body().duplicate(true)
	probe.village_simulation = exported.duplicate(true)
	var data: Dictionary = probe.tribe
	var partial: float = Field.total_work(data)
	var food: Dictionary = {"remaining": data.deposits.food.remaining, "stock": data.stock.food, "grown": data.grown}
	var origin: Dictionary = {"village": data.id, "food": data.deposits.food.id, "members": data.members.map(func(m: Dictionary) -> String: return str(m.id)), "items": Equipment.inventory_snapshot(data)}
	var clock: float = float(exported.cursor)
	for tick in range(320):
		FieldSimulation.advance(probe, clock + (tick + 1) * FieldSimulation.STEP)
		if Field.completed(data) == Field.CELLS: break
	_expect(partial > 0 and Field.total_work(data) > partial and Field.completed(data) == Field.CELLS and Field.growth_rate(data) == 1.25 and Equipment.member(data, identity).order == "wait", "Actual exported field routes did not continue/finish bounded soil work in the Far model")
	_expect(data.id == origin.village and data.deposits.food.id == origin.food and data.members.map(func(m: Dictionary) -> String: return str(m.id)) == origin.members and Equipment.inventory_snapshot(data) == origin.items, "Export/model integration changed canonical identities or equipment")
	_expect(data.deposits.food.remaining == food.remaining and data.stock.food == food.stock and data.grown == food.grown, "Full original food source gained extra food through soil/export probe")
	probe.village_simulation.owner = "near"
	var held: Array = Field.work(data).duplicate()
	_expect(not FieldSimulation.advance(probe, clock + 100.0) and Field.work(data) == held, "Far model also advanced a near-owned field")
	_expect(BenchMigration.fingerprint(tribe.body()) == original, "Read-only actual route-export probe mutated paused canonical body")
	print("CULTIVATED_FIELD_ACTUAL_EXPORT_MODEL ", JSON.stringify({"endpoints": Field.CELLS, "partial": partial, "completed": Field.completed(data), "growth_rate": Field.growth_rate(data), "canonical_body": original, "scope": "Actual public export endpoints consumed by a deep-copy Far model; no native Far travel claim"}))
