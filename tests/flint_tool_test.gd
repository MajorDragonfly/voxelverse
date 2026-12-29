extends "res://tests/settlement_collection_test.gd"
const Sources = Tribe.Economy.LocalSources
const Construction = Tribe.Construction
const TOOL_SAVE: String = "user://flint-tool.json"
const TOOL_EXPECTED: String = "user://flint-tool-expected.json"

func _run() -> void:
	var state: Node = root.get_node("GameState")
	var saves: Node = root.get_node("SaveGameService")
	state.set_process(false)
	saves.autosave_enabled = false
	if "--tool-restart" in OS.get_cmdline_user_args():
		_restart_tool(state, saves)
		await _finish_tool(); return
	_expect(not saves.create_slot("Finite flint tool", 15838, Home.Cube.MODE).is_empty(), "Tool slot creation failed.")
	saves.save_path = TOOL_SAVE
	state.current_phase = 1
	state.campaign.data.elapsed_seconds = 100.0
	var body: Dictionary = state.get_current_body_record()
	var campaign: Dictionary = state.campaign.data
	var anchor: Dictionary = body.surface_context.spawn.duplicate(true)
	anchor.radius = body.surface_context.radius
	var home: Dictionary = Home.create(body.id, campaign.player_species_id, Vector3.ZERO)
	home.merge({"schema": Home.SCHEMA, "surface_mode": Home.Cube.MODE, "anchor": anchor}, true)
	for m: Dictionary in home.members: m.position = Home.offset_place(anchor, Home.vector(m.position))
	body.home_group = home
	body.tribe = Tribe.create(home, campaign, {"surface_address": anchor}, _sites(anchor))
	var data: Dictionary = body.tribe
	var worker: Dictionary = data.members[1]
	worker.order = "wood"
	for i: int in 3:
		worker.position = data.deposits.wood.position.duplicate(true)
		Work.step(data, worker, 3.0, 1.0, [])
		worker.position = anchor.duplicate(true)
		Work.step(data, worker, 0.25, 1.0, [])
	var admitted: int = 0
	for dy: int in range(-4, 5):
		for dx: int in range(-4, 5):
			var source: Dictionary = Sources.candidate(anchor, dx, dy)
			if admitted == 2 or source.resource_id != "flint" or not Sources.record_valid(data, source) or Home.distance(source.position, anchor) < 5.0: continue
			_expect(Sources.admit(data, source), "Real canonical finite-source admission failed.")
			if admitted == 0:
				_check_camp_assignment(data, worker, source)
			worker.order = "flint"
			worker.resource_source_id = source.id
			worker.position = source.position.duplicate(true)
			Work.step(data, worker, 3.0, 1.0, [])
			_expect(worker.cargo == "flint" and Sources.get_source(data, source.id).remaining == 0, "Finite source pickup did not hold one unit.")
			worker.position = anchor.duplicate(true)
			Work.step(data, worker, 0.25, 1.0, [])
			admitted += 1
	worker.erase("resource_source_id")
	_expect(admitted == 2 and data.stock.wood == 3 and data.stock.flint == 2, "Arrived finite materials missing.")
	_expect(Tribe.order_costs(data).tool == {"wood": 3, "flint": 2}, "New radial command did not request flint.")
	for version: int in [5, Tribe.Economy.SCHEMA + 1]:
		var unsupported: Dictionary = data.duplicate(true)
		unsupported.economy.schema = version
		_expect(Tribe.order_costs(unsupported).tool.is_empty(), "Unsupported radial format fell back to stone.")
	_legacy_tools(body, campaign)
	var pristine: Dictionary = data.duplicate(true)
	data.project = Tribe.Housing.tool_project(data)
	for kind: String in Construction.costs(data.project): data.stock[kind] -= Construction.costs(data.project)[kind]
	worker.order = "tool"
	worker.position = anchor.duplicate(true)
	Work.step(data, worker, 0.25, 1.0, [])
	_expect(worker.construction_id == data.project.id and worker.cargo == "wood" and data.project.progress == 0 and data.tools == 0, "First reserved unit skipped material cargo.")
	_expect(Construction.command(data, "pause").ok and data.project.control.schema == 2, "Pause erased new-slot old-reader guard.")
	Work.step(data, worker, 0.25, 1.0, [])
	_expect(worker.cargo == "" and data.project.delivered_materials.wood == 1 and data.project.progress == 0, "Paused arriving material was lost or crafted early.")
	var paused: Dictionary = data.duplicate(true)
	Work.step(data, worker, 10.0, 1.0, [])
	_expect(data == paused, "Paused recipe acquired material/work.")
	var cancelled: Dictionary = data.duplicate(true)
	_expect(Construction.command(cancelled, "cancel").ok and cancelled.project.control.schema == 2, "Recovery erased new recipe guard.")
	var recoverer: Dictionary = cancelled.members[1]
	for i: int in 4: Work.step(cancelled, recoverer, 0.25, 1.0, [])
	_expect(cancelled.project.is_empty() and cancelled.stock == pristine.stock and cancelled.tools == 0, "Cancellation did not restore exactly paid wood/flint.")
	_corrupt_tool(body, campaign)
	_certify(body, campaign)
	body.village_simulation.cursor = campaign.elapsed_seconds
	body.village_simulation.owner = "near"
	_expect(Tribe.validate(data, body, campaign).is_empty(), "Tool material contract invalid: " + Tribe.validate(data, body, campaign))
	_expect(saves.save_now(), "Tool paused save failed: " + saves.last_error)
	_expect(Atomic.write(TOOL_EXPECTED, {"body": body.duplicate(true)}, false) == OK, "Tool expected snapshot failed.")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--tool-restart"])
	_expect(OS.execute(OS.get_executable_path(), args, output, true) == 0 and not str(output).contains("ERROR"), "Cold tool process failed: " + str(output))
	print(str(output))
	await _finish_tool()

func _check_camp_assignment(data: Dictionary, worker: Dictionary, source: Dictionary) -> void:
	var before := data.duplicate(true)
	var reachable := func(_member: Dictionary, _source: Dictionary) -> bool: return true
	var closed := func(_member: Dictionary, _source: Dictionary) -> bool: return false
	var choices: Array = [worker.id, data.members[2].id]
	var plan := Tribe.Economy.Areas.plan_flint(data, choices, 2, reachable)
	_expect(plan.orders.size() == 1 and plan.orders.get(worker.id) == source.id and not plan.covered, "One source was assigned twice or to an unselected worker")
	_expect(Tribe.Economy.Areas.plan_flint(data, choices, 2, closed).orders.is_empty(), "Flint order crossed an impassable route")
	_expect(before == data, "Planning collected or reserved a real unit")
	var busy := data.duplicate(true)
	busy.members[0].order = "flint"
	busy.members[0].resource_source_id = source.id
	var pending := Tribe.Economy.Areas.flint_trips(busy, 2)
	_expect(pending.travelling == [busy.members[0].id] and pending.missing == 1, "The first reserved stone must occupy just its collector")
	_expect(Tribe.Economy.Areas.plan_flint(busy, choices, 2, reachable).orders.is_empty(), "Camp took another resident's source")
	busy.stock.flint = 1
	_expect(Tribe.Economy.Areas.plan_flint(busy, choices, 2, reachable).covered, "Existing trip did not count toward outstanding work")

func _legacy_tools(body: Dictionary, campaign: Dictionary) -> void:
	var old: Dictionary = body.tribe.duplicate(true)
	old.stock.stone = 2
	old.deposits.stone.remaining -= 2
	old.project = {"kind": "tool", "progress": 3.0}
	for kind: String in Tribe.COSTS.tool: old.stock[kind] -= Tribe.COSTS.tool[kind]
	var paid: Dictionary = old.duplicate(true)
	_expect(not Tribe.upgrade(old) and old == paid, "Upgrade reinterpreted prepaid wood/stone tool.")
	_expect(Construction.costs(old.project) == {"wood": 3, "stone": 2}, "Legacy tool refund recipe changed.")
	var copy: Dictionary = old.duplicate(true)
	_expect(Construction.command(copy, "cancel").ok and copy.stock.wood == 3 and copy.stock.stone == 2 and copy.stock.flint == 2, "Legacy prepaid refund converted stone/flint.")
	old.members[1].order = "tool"
	old.members[1].position = old.anchor.duplicate(true)
	Work.step(old, old.members[1], 7.0, 1.0, [])
	_expect(old.tools == 1 and old.project.is_empty() and old.stock.flint == 2, "Legacy prepaid work did not finish unchanged.")
	paid = old.duplicate(true)
	_expect(not Tribe.upgrade(old) and old == paid and Tribe.validate(old, body, campaign).is_empty(), "Already owned tool changed on upgrade.")

func _corrupt_tool(body: Dictionary, campaign: Dictionary) -> void:
	for mode: String in ["missing", "duplicate", "progress", "recipe", "control", "guard", "shape"]:
		var copy: Dictionary = body.duplicate(true)
		match mode:
			"missing": copy.tribe.project.materials.flint -= 1
			"duplicate": copy.tribe.project.delivered_materials.flint += 1
			"progress": copy.tribe.project.progress = 1.0
			"recipe": copy.tribe.project.tool_recipe = 2
			"control": copy.tribe.project.control.schema = 3
			"guard": copy.tribe.project.control.schema = 1
			"shape": copy.tribe.project.control = "invalid"
		_expect(not Tribe.validate(copy.tribe, copy, campaign).is_empty(), "Invalid tool case accepted: " + mode)
		if mode in ["recipe", "control"]: _expect(Construction.unsupported(copy.tribe), "Future tool not protected: " + mode)

func _restart_tool(state: Node, saves: Node) -> void:
	_expect(saves.load_now(TOOL_SAVE), "Cold tool load failed: " + saves.last_error)
	var body: Dictionary = state.get_current_body_record()
	var data: Dictionary = body.tribe
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(TOOL_EXPECTED)).body
	_expect(_fingerprint(body) == _fingerprint(expected), "Cold load changed reserved/arrived tools or sources.")
	# Protect future recipe and envelope even when a valid backup exists.
	for field: String in ["tool_recipe", "control"]:
		var future: Dictionary = saves._read_save(TOOL_SAVE)
		var project: Dictionary = preload("res://core/campaign/body_registry.gd").active(future.game_state).tribe.project
		if field == "tool_recipe": project.tool_recipe = 2
		else: project.control.schema = 3
		var path: String = "user://tool-future-" + field + ".json"
		_expect(Atomic.write(path, future, false) == OK and Atomic.write(path + ".bak", saves._read_save(TOOL_SAVE), false) == OK, "Future tool fixture write failed.")
		var bytes: String = FileAccess.get_file_as_string(path)
		_expect(not saves.load_now(path) and not saves.save_now(path) and bytes == FileAccess.get_file_as_string(path), "Future recipe used backup or allowed overwrite: " + field)
	_expect(saves.load_now(TOOL_SAVE), "Cannot reload current tool after future rejection.")
	body = state.get_current_body_record()
	data = body.tribe
	_expect(Construction.command(data, "resume").ok and data.project.control.schema == 2, "Resume lost recipe/envelope.")
	var worker: Dictionary = data.members[1]
	for i: int in 12:
		worker.position = Work.target(data, worker).duplicate(true)
		Work.step(data, worker, 0.25, 1.0, [])
	_expect(Tribe.Housing.supplied(data.project) and data.tools == 0, "All units must arrive before craft completion.")
	Work.step(data, worker, 10.0, 1.0, [])
	_expect(data.tools == 1 and data.project.is_empty() and data.stock.wood == 0 and data.stock.flint == 0 and Sources.withdrawn(data, "flint") == 2, "Resumed craft lost finite material conservation.")
	_expect(Tribe.validate(data, body, state.campaign.data).is_empty() and saves.save_now() and saves.load_now(), "Completed tool save/reload failed: " + saves.last_error)
	data = state.get_current_body_record().tribe
	Work.step(data, data.members[1], 10.0, 1.0, [])
	_expect(data.tools == 1 and data.project.is_empty(), "Completed tool repeated after load.")

func _finish_tool() -> void:
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("FLINT_TOOL_PASSED: %d checks, finite gathered source, arrived material units, old prepaid/owned tools, pause/recovery, conservation, current/future save and cold restart." % checks)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
