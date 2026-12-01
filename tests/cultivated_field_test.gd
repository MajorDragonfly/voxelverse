extends "res://tests/settlement_collection_test.gd"
## Shared arrived-work/cold-state contract; regular-world proof is separate.
const Field = preload("res://world/tribe/cultivated_field.gd")
const Equipment = preload("res://world/tribe/resident_equipment_model.gd")
const Participants = preload("res://core/persistence/save_participants.gd")
const Progress = preload("res://core/progression/tribal_progression.gd")
const CHECKPOINT: String = "user://cultivated-field-contract.json"

func _request(data: Dictionary, resident: Dictionary, action: String, extra: Dictionary = {}) -> Dictionary:
	return {"village_id": data.id, "resident_id": resident.id, "action": action}.merged(extra)

func _harvest(data: Dictionary, resident: Dictionary, resource: String, count: int) -> void:
	for unit in range(count):
		resident.order = resource
		resident.position = data.deposits[resource].position.duplicate(true)
		var effects: Array = []
		Work.step(data, resident, 3.0, 1.0, effects)
		_expect(resident.cargo == resource, "Actual shared pickup failed")
		resident.position = data.anchor.duplicate(true)
		Work.step(data, resident, 0.1, 1.0, effects)
	resident.order = "wait"

func _ready_fixture() -> Dictionary:
	var fixture: Dictionary = _legacy()
	fixture.body.erase("tribal_neighbor")
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_harvest(data, resident, "wood", 7)
	_harvest(data, resident, "stone", 3)
	data.stock.wood -= 4
	data.stock.stone -= 1
	data.project = {"kind": "garden", "progress": 0.0}
	resident.order = "garden"
	resident.position = data.deposits.food.position.duplicate(true)
	Work.step(data, resident, 15.0, 1.0, [])
	_expect(data.garden == 1 and data.project.is_empty(), "Existing paid garden did not finish")
	resident.position = data.anchor.duplicate(true)
	var result: Dictionary = Equipment.command(data, _request(data, resident, "craft", {"kind": "stone_tool"}))
	_expect(result.ok and Equipment.items(data).is_empty(), "Actual craft did not reserve work")
	Work.step(data, resident, Equipment.WORK_SECONDS, 1.0, [])
	var identity: String = Equipment.items(data).keys()[0]
	_expect(Equipment.command(data, _request(data, resident, "equip", {"slot": "tool", "item_id": identity})).ok, "Crafted stone tool did not equip")
	return fixture

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--field-cold" in OS.get_cmdline_user_args():
		_cold_field()
		await _finish()
		return
	var fixture: Dictionary = _ready_fixture()
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_expect(data.schema == Tribe.RADIAL_BASE_SCHEMA and not data.has(Field.FIELD) and Field.growth_rate(data) == 1.0, "Garden/craft changed the old no-field default")
	var before: Dictionary = data.duplicate(true)
	Tribe.upgrade(data)
	_expect(data == before, "Legacy upgrade eagerly created soil work or changed IDs")
	var baseline: Dictionary = data.duplicate(true)
	_harvest(baseline, baseline.members[1], "food", 41)
	Tribe.grow(baseline, 19.5)
	_expect(baseline.deposits.food.remaining == 7 and baseline.grown == 0, "Zero-field garden grew sooner than its old20seconds")
	Tribe.grow(baseline, 0.5)
	_expect(baseline.deposits.food.remaining == 8 and baseline.grown == 1 and baseline.growth == 0, "Zero-field garden lost its old20second/cap8 contract")
	_expect(Field.preflight(data, data.members[2]) == "FIELD_NEEDS_TOOL", "Shared village tool unlocked personal soil work")
	_expect(Field.preflight(data, resident).is_empty(), "Equipped crafted tool did not enable field work")
	Field.install(data)
	resident.order = "cultivate"
	_expect(data.schema == 7 and Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "First field assignment is invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	before = data.duplicate(true)
	Work.step(data, resident, 50.0, 1.0, [])
	_expect(data == before, "Distant worker cultivated without travel")
	resident.position = Field.cell_position(data, 1)
	Work.step(data, resident, 100.0, 1.0, [])
	_expect(Field.total_work(data) == 0, "Neighboring cell substituted for actual current cell arrival")
	resident.position = Home.offset_place(Field.cell_position(data, 0), Vector3(0, 4, 0))
	Work.step(data, resident, 100.0, 1.0, [])
	_expect(Field.total_work(data) == 0, "Worker outside vertical gathering reach cultivated")
	resident.position = Field.cell_position(data, 0)
	resident.blocked = true
	Work.step(data, resident, 2.0, 1.0, [])
	_expect(Field.total_work(data) == 0 and Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Blocked worker worked or could not save safely")
	resident.blocked = false
	before = Work.snapshot(data, resident)
	Work.step(data, resident, 1.25, 1.0, [])
	_expect(Field.total_work(data) == 1.25 and Field.total_work(before) == 0 and Field.completed(data) == 0 and Field.growth_rate(data) == 1.0, "Partial soil or read-only before-image changed growth")
	var progress := Progress.new()
	var reward: Dictionary = progress.observe(before, data, resident.id, fixture.body, fixture.campaign, 1)
	_expect(reward.rewards.is_empty(), "Soil work created social points")
	_expect(not Equipment.command(data, _request(data, resident, "return", {"slot": "tool"})).ok, "Active field worker removed prerequisite tool")
	resident.order = "wait"
	resident.paused_order = "cultivate"
	before = data.duplicate(true)
	Work.step(data, resident, 100.0, 1.0, [])
	_expect(data == before, "Wait did not suspend partial soil")
	resident.order = "wood"
	resident.paused_order = ""
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(Field.total_work(data) == 1.25, "Assignment change continued soil work")
	resident.order = "cultivate"
	var invalid: Dictionary = data.duplicate(true)
	invalid.members[2].order = "cultivate"
	_expect(not Field.validate(invalid).is_empty(), "Two residents simultaneously owned cultivation")
	invalid = data.duplicate(true)
	invalid[Field.FIELD].work[3] = 0.5
	_expect(not Field.validate(invalid).is_empty(), "Skipped field cells were accepted")
	invalid = data.duplicate(true)
	invalid[Field.FIELD].work[0] = 4.1
	_expect(not Field.validate(invalid).is_empty(), "Unbounded soil progress accepted")
	invalid = data.duplicate(true)
	invalid[Field.FIELD].schema = Field.SCHEMA + 1
	_expect(Field.unsupported(invalid), "Future nested field version was not protected")
	var future_body: Dictionary = fixture.body.duplicate(true)
	future_body.tribe = invalid
	_expect(Participants.unsupported_body(future_body), "Primary save reader missed future field before backup")
	var converted: Dictionary = Settlements.prepare_legacy(fixture.body, fixture.campaign)
	_expect(converted.ok, "Cultivated origin could not migrate without changing owner")
	if converted.ok:
		var origin: String = Settlements.origin_id(converted.body)
		converted.body.settlements.entries[origin].village[Field.FIELD].schema = Field.SCHEMA + 1
		_expect(Settlements.unsupported(converted.body), "Nested settlement field lost future protection")
	var short_json: Dictionary = JSON.parse_string(JSON.stringify(data))
	var short_problem: String = Tribe.validate(short_json, fixture.body, fixture.campaign)
	# Match AtomicJson's actual persistent scalar precision. A lossy, village-only
	# serialization changes its radial anchor against the untouched home record.
	var json_data: Dictionary = JSON.parse_string(JSON.stringify(data, "", true, true))
	var json_problem: String = Tribe.validate(json_data, fixture.body, fixture.campaign)
	print("CULTIVATED_FIELD_JSON_DIAGNOSTIC ", JSON.stringify({"short_validation": short_problem, "short_anchor": short_json.anchor, "original_anchor": data.anchor, "full_validation": json_problem, "full_anchor": json_data.anchor, "schema6": Tribe.radial_schema(6.0), "schema7": Tribe.radial_schema(7.0), "fractional6_5": Tribe.radial_schema(6.5)}, "", true, true))
	# The actual save reader restores the complete shared context, including
	# home provenance and precise numeric tokens, before village validation.
	var json_fixture: Dictionary = Atomic.parse_dictionary(Atomic.stringify(fixture, ""))
	var coherent_problem: String = Tribe.validate(json_fixture.body.tribe, json_fixture.body, json_fixture.campaign)
	print("CULTIVATED_FIELD_COMPLETE_JSON_CONTEXT ", JSON.stringify({"validation": coherent_problem, "village_anchor": json_fixture.body.tribe.anchor, "home_anchor": json_fixture.body.home_group.anchor, "schema6": Tribe.radial_schema(6.0), "schema7": Tribe.radial_schema(7.0), "fractional6_5": Tribe.radial_schema(6.5)}, "", true, true))
	_expect(json_fixture.body.tribe.anchor == json_fixture.body.home_group.anchor, "Actual complete JSON context changed shared home provenance")
	var restored_anchor: Dictionary = json_fixture.body.tribe.anchor
	var original_keys: Array = data.anchor.keys()
	# Equal size plus every original key below proves set equality, without
	# comparing the storage representation or ordering of dictionary key arrays.
	_expect(restored_anchor.size() == data.anchor.size(), "Actual AtomicJson numeric restoration changed radial anchor keys")
	for key: String in original_keys:
		var original_value: Variant = data.anchor[key]
		var restored_value: Variant = restored_anchor.get(key)
		var scalar_equal: bool = restored_anchor.has(key) and restored_value == original_value
		print("CULTIVATED_FIELD_ANCHOR_SCALAR ", JSON.stringify({"key": key, "original": original_value, "original_type": typeof(original_value), "restored": restored_value, "restored_type": typeof(restored_value), "exact_scalar_equal": scalar_equal}, "", true, true))
		_expect(scalar_equal, "Actual AtomicJson numeric restoration changed original radial anchor scalar: " + key)
	_expect(coherent_problem.is_empty() and Tribe.radial_schema(6.0) and Tribe.radial_schema(7.0) and not Tribe.radial_schema(6.5), "Integral JSON schema compatibility changed: " + coherent_problem)
	_expect(Atomic.write(CHECKPOINT, fixture, false) == OK, "Partial soil checkpoint failed")
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--field-cold"]), output, true)
	print(output)
	_expect(code == 0 and str(output).contains("CULTIVATED_FIELD_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Cold partial field continuation failed")
	_certify(fixture.body, fixture.campaign)
	for index in range(Field.CELLS):
		var point: Dictionary = Field.cell_position(data, index)
		fixture.body.village_simulation.roads[Simulation.key(point)] = [data.anchor.duplicate(true), point]
	fixture.body.village_simulation.cursor = fixture.campaign.elapsed_seconds
	for tick in range(320): Simulation.advance(fixture.body, fixture.campaign.elapsed_seconds + (tick + 1) * 0.25)
	_expect(Field.completed(data) == 8 and resident.order == "wait", "Certified far owner did not finish existing cells")
	var held: Array = Field.work(data).duplicate()
	fixture.body.village_simulation.owner = "near"
	_expect(not Simulation.advance(fixture.body, fixture.campaign.elapsed_seconds + 200.0) and Field.work(data) == held, "Far owner duplicated near soil work")
	if failures.is_empty(): print("CULTIVATED_FIELD_PASSED")
	await _finish()

func _cold_field() -> void:
	var fixture: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(CHECKPOINT))
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_expect(Field.total_work(data) == 1.25 and data.grown == 0 and data.growth == 0, "Closed process produced soil or food")
	var food_id: String = data.deposits.food.id
	for index in range(Field.CELLS):
		resident.position = Field.cell_position(data, index)
		var before: float = Field.total_work(data)
		Work.step(data, resident, 100.0, 1.0, [])
		_expect(Field.total_work(data) - before <= Field.WORK_SECONDS and Field.completed(data) == index + 1, "One work step skipped physical cell travel")
	_expect(Field.completed(data) == 8 and Field.growth_rate(data) == 1.25 and resident.order == "wait", "Completed soil did not derive one bounded benefit")
	var held: Array = Field.work(data).duplicate()
	for repeat in range(10): Work.step(data, resident, 100.0, 1.0, [])
	_expect(Field.work(data) == held and Field.growth_rate(data) == 1.25 and Field.preflight(data, resident) == "FIELD_COMPLETE", "Repeated command/work stacked a growth bonus")
	_harvest(data, resident, "food", 42)
	var old_stock: int = data.stock.food
	Tribe.grow(data, 15.5)
	_expect(data.deposits.food.remaining == 6, "Soil produced food early")
	Tribe.grow(data, 0.5)
	_expect(data.deposits.food.remaining == 7 and data.grown == 1 and data.stock.food == old_stock, "Soil bypassed the existing food deposit")
	Tribe.grow(data, 100.0)
	_expect(data.deposits.food.remaining == 8 and data.grown == 2 and data.growth == 0 and data.stock.food == old_stock, "Food cap or canonical growth accounting changed")
	resident.order = "food"
	resident.position = data.deposits.food.position.duplicate(true)
	Work.step(data, resident, 3.0, 1.0, [])
	_expect(resident.cargo == "food" and data.stock.food == old_stock, "Grown food skipped physical pickup/carry")
	Work.step(data, resident, 3.0, 1.0, [])
	_expect(data.stock.food == old_stock, "Grown food delivered away from warehouse")
	resident.position = data.anchor.duplicate(true)
	Work.step(data, resident, 0.1, 1.0, [])
	_expect(resident.cargo == "" and data.stock.food == old_stock + 1 and data.deposits.food.id == food_id and Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Physical food delivery duplicated ownership or invalidated save")
	if failures.is_empty(): print("CULTIVATED_FIELD_COLD_PASSED")
