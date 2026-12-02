extends "res://tests/field_plow_test.gd"
## Shared arrived-work and save model; not live terrain/UI acceptance.
const Path = preload("res://world/tribe/local_path_model.gd")
const PATH_FILE: String = "user://local-path-model-cold.json"
const PATH_D4_FILE: String = "user://local-path-plow-cold.json"
const NEAR: Dictionary = {"owner": "near"}

func _path_fixture() -> Dictionary:
	var fixture: Dictionary = _ready_fixture()
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_harvest(data, resident, "wood", 4)
	_harvest(data, resident, "stone", 8)
	for resource: String in Tribe.Economy.COSTS.quarry: data.stock[resource] -= Tribe.Economy.COSTS.quarry[resource]
	data.project = Tribe.Economy.station_project(data, "quarry", Home.offset_place(data.anchor, Vector3(4, 0, 0)))
	resident.order = "quarry"
	for trip in range(16):
		if data.project.is_empty(): break
		resident.position = Work.target(data, resident).duplicate(true)
		Work.step(data, resident, 15.0, 1.0, [])
	_expect(data.project.is_empty() and data.economy.stations.has("quarry"), "Existing arrived quarry construction failed")
	resident.order = "wait"
	return fixture

func _geometry(data: Dictionary) -> Dictionary:
	var points: Array = []
	var parts: Array = []
	for index in range(5): points.append(Home.offset_place(data.anchor, Vector3(index, 0, 0)))
	for index in range(4):
		parts.append({"from": points[index], "to": points[index + 1], "length": 1.0, "points": [points[index], points[index + 1]]})
	return {"ok": true, "code": "", "quarry_id": data.economy.stations.quarry.id, "points": points, "sections": parts}

func _start_path(fixture: Dictionary) -> Dictionary:
	var data: Dictionary = fixture.body.tribe
	return Path.command(data, _request(data, data.members[1], "build"), {"near": true, "body": fixture.body, "geometry": _geometry(data)})

func _deliver_path(data: Dictionary, resident_index: int = 1) -> void:
	var resident: Dictionary = data.members[resident_index]
	resident.position = data.anchor.duplicate(true)
	Work.step(data, resident, 0.1, 1.0, [], NEAR)
	_expect(resident.cargo == "stone" and resident.construction_id == data.project.id, "Path stone did not use real construction cargo")
	resident.position = data.project.entrance.duplicate(true)
	Work.step(data, resident, 0.1, 1.0, [], NEAR)
	_expect(resident.cargo == "" and data.project.delivered_materials.stone == 1, "Path stone was not physically delivered")

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--path-cold" in OS.get_cmdline_user_args():
		_cold_path()
		await _finish()
		return
	_combined_schema_cases()
	var fixture: Dictionary = _path_fixture()
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	var original: Dictionary = data.duplicate(true)
	_expect(data.schema == 6 and not data.has(Path.FIELD), "Quarry construction eagerly installed road/schema8")
	Tribe.upgrade(data)
	_expect(data == original, "Legacy upgrade changed the no-path default")
	var blocked: Dictionary = fixture.duplicate(true)
	blocked.body.tribe.members[1].cargo = "stone"
	var before: String = Atomic.stringify(blocked, "")
	_expect(not _start_path(blocked).ok and Atomic.stringify(blocked, "") == before, "Busy worker acquired a road or spent stone")
	blocked = fixture.duplicate(true)
	blocked.body.tribe[Field.FIELD] = {"draught": {"handler_id": resident.id, "state": "paused"}}
	_expect(not _start_path(blocked).ok, "Paused D4 handler acquired path work")
	blocked = fixture.duplicate(true)
	blocked.body.tribe.schema = 9
	before = Atomic.stringify(blocked, "")
	_expect(not _start_path(blocked).ok and Atomic.stringify(blocked, "") == before, "Paid command downgraded an unknown containing village")
	var invalid_context: Dictionary = {"near": false, "body": fixture.body, "geometry": _geometry(data)}
	_expect(not Path.command(data, _request(data, resident, "build"), invalid_context).ok and data == original, "Far command installed a road")
	var bad_geometry: Dictionary = _geometry(data)
	bad_geometry.quarry_id = "foreign-quarry"
	_expect(not Path.command(data, _request(data, resident, "build"), {"near": true, "body": fixture.body, "geometry": bad_geometry}).ok and data == original, "Foreign quarry certification spent or installed a path")
	bad_geometry = _geometry(data)
	bad_geometry.sections[0].length = 1.01
	_expect(not Path.command(data, _request(data, resident, "build"), {"near": true, "body": fixture.body, "geometry": bad_geometry}).ok and data == original, "Oversized section bypassed one-stone metre budget")
	_expect(Path.recipe().inputs.size() == 1 and Path.recipe().inputs.stone == 1 and Path.WORK_SECONDS == 4.0, "Path recipe/work contract drifted")
	_expect(_start_path(fixture).ok and data.schema == 8 and data.stock.stone == original.stock.stone - 1 and Path.completed(data) == 0, "Path order did not escrow exactly one stone lazily")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "New path/common village invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	_expect(Field.preflight(data, resident) == "FIELD_BUSY", "Path worker simultaneously entered manual cultivation")
	var held_stock: Dictionary = data.stock.duplicate(true)
	_expect(not _start_path(fixture).ok and data.stock == held_stock, "Second command spent concurrent section escrow")
	Work.step(data, resident, 100.0, 1.0, [], NEAR)
	_expect(data.project.progress == 0.0 and Path.completed(data) == 0, "Undelivered stone produced path work")
	# Cancellation before pickup returns only this section's escrow, once.
	var cancelled: Dictionary = data.duplicate(true)
	_expect(Tribe.Construction.command(cancelled, "cancel").ok and cancelled.stock.stone == original.stock.stone and Path.completed(cancelled) == 0 and cancelled.project.is_empty(), "Unpicked section cancellation changed stone")
	_expect(not Tribe.Construction.command(cancelled, "cancel").ok, "Cancelled escrow refunded twice")
	# Held and delivered units must physically return, never instant-refund.
	for delivered in [false, true]:
		cancelled = data.duplicate(true)
		var carrier: Dictionary = cancelled.members[1]
		carrier.position = cancelled.anchor.duplicate(true)
		Work.step(cancelled, carrier, 0.1, 1.0, [], NEAR)
		if delivered:
			carrier.position = cancelled.project.entrance.duplicate(true)
			Work.step(cancelled, carrier, 0.1, 1.0, [], NEAR)
		carrier.order = "wait"
		_expect(Tribe.Construction.command(cancelled, "cancel").ok and carrier.order == Path.KIND and cancelled.stock.stone == held_stock.stone and not cancelled.project.is_empty(), "Held/delivered cancellation instantly fabricated stone")
		for trip in range(3):
			if cancelled.project.is_empty(): break
			carrier.position = Work.target(cancelled, carrier).duplicate(true)
			Work.step(cancelled, carrier, 0.1, 1.0, [], NEAR)
		_expect(cancelled.project.is_empty() and cancelled.stock.stone == original.stock.stone and Path.completed(cancelled) == 0, "Physical path recovery lost/duplicated stone")
	_deliver_path(data)
	resident.position = Home.offset_place(data.project.entrance, Vector3(0, 0, 1))
	Work.step(data, resident, 100.0, 1.0, [], NEAR)
	_expect(data.project.progress == 0.0, "Remote standing body produced section work")
	resident.position = data.project.entrance.duplicate(true)
	Work.step(data, resident, 100.0, 1.0, [])
	Work.step(data, resident, 100.0, 1.0, [], {"owner": "far"})
	_expect(data.project.progress == 0.0, "Missing/Far ownership produced road work")
	resident.blocked = true
	Work.step(data, resident, 100.0, 1.0, [], NEAR)
	_expect(data.project.progress == 0.0, "Blocked worker built a section")
	resident.blocked = false
	Work.step(data, resident, 1.25, 1.0, [], NEAR)
	_expect(data.project.progress == 1.25 and Path.completed(data) == 0, "Partial four-second section completed early")
	_expect(Tribe.Construction.command(data, "pause").ok, "Cannot pause real partial section")
	var paused: String = Atomic.stringify(data, "")
	Work.step(data, resident, 100.0, 1.0, [], NEAR)
	_expect(Atomic.stringify(data, "") == paused, "Paused section changed progress")
	resident.order = "wait"
	_expect(Path.bound(data, str(resident.id)) and not Equipment.command(data, _request(data, resident, "return", {"slot": "tool"})).ok, "Suspended path owner lost exclusive ownership")
	_expect(Tribe.Construction.command(data, "resume").ok and resident.order == Path.KIND and data.project.progress == 1.25, "Cannot resume existing owner without fabricated work")
	# Actual failed writer plus shared snapshot verifies rollback of final receipts.
	var snapshot: Dictionary = Work.snapshot(data, resident)
	Work.step(data, resident, 3.0, 1.0, [], NEAR)
	_expect(Path.completed(data) == 1 and Path.completed(snapshot) == 0 and snapshot.project.progress == 1.25, "Completion aliased its transaction before-image")
	_expect(Atomic.write("user://local-path-no-parent/slot.json", fixture, false) != OK, "Missing-parent save unexpectedly succeeded")
	data.clear()
	data.merge(snapshot, true)
	resident = data.members[1]
	_expect(data.project.progress == 1.25 and Path.completed(data) == 0, "Failed-save rollback retained unpaid completion")
	Field.install(data)
	_expect(data.schema == 8 and Field.work(data).size() == 8 and Field.total_work(data) == 0.0, "Field install downgraded Village8 or produced soil")
	_expect(not Tribe.upgrade(data) and data.schema == 8, "Lazy upgrade downgraded a path village")
	var future: Dictionary = fixture.body.duplicate(true)
	future.tribe[Path.FIELD].schema = 2
	_expect(Participants.unsupported_body(future), "Primary guard missed future nested path schema")
	future = fixture.body.duplicate(true)
	future.tribe.project.recipe_revision = 2
	_expect(Participants.unsupported_body(future), "Primary guard missed future active section recipe")
	var migrated: Dictionary = Settlements.prepare_legacy(fixture.body, fixture.campaign)
	_expect(migrated.ok, "Path village could not use existing settlement owner")
	if migrated.ok:
		var origin: String = Settlements.origin_id(migrated.body)
		migrated.body.settlements.entries[origin].village[Path.FIELD].recipe_revision = 2
		_expect(Settlements.unsupported(migrated.body), "Settlement primary guard lost future path recipe protection")
	_expect(Tribe.radial_schema(6.0) and Tribe.radial_schema(7.0) and Tribe.radial_schema(8.0) and not Tribe.radial_schema(8.5), "JSON integral radial schemas changed")
	_certify(fixture.body, fixture.campaign)
	fixture.body.village_simulation.cursor = fixture.campaign.elapsed_seconds
	var far_position: Variant = resident.position.duplicate()
	fixture.campaign.elapsed_seconds += 2.0
	Simulation.advance(fixture.body, fixture.campaign.elapsed_seconds)
	_expect(data.project.progress == 1.25 and Path.completed(data) == 0 and Home.distance(resident.position, far_position) == 0.0, "Actual Far consumer moved/built an uncertified road section")
	fixture.body.village_simulation.owner = "near"
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Partial path/field state invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	_expect(Atomic.write(PATH_FILE, fixture, false) == OK, "Could not write actual path cold fixture")
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--path-cold"]), output, true)
	print(output)
	_expect(code == 0 and str(output).contains("LOCAL_PATH_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Cold path continuation failed")
	_future_primary_guard(data)
	if failures.is_empty(): print("LOCAL_PATH_MODEL_PASSED")
	await _finish()

func _cold_path() -> void:
	var fixture: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(PATH_FILE))
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_expect(Path.completed(data) == 0 and data.project.progress == 1.25 and data.project.delivered_materials.stone == 1, "Cold load produced path work or lost delivered stone")
	var stock: int = data.stock.stone
	Work.step(data, resident, 2.75, 1.0, [], NEAR)
	_expect(Path.completed(data) == 1 and Path.paid_stone(data) == 1 and data.project.is_empty() and data.stock.stone == stock, "Cold completion lost paid receipt or refunded material")
	_expect(not Tribe.Construction.command(data, "cancel").ok and data.stock.stone == stock, "Completed road refunded stone")
	_expect(_start_path(fixture).ok and data.project.section_index == 1 and data.stock.stone == stock - 1, "Next command did not reserve exactly one next section")
	_deliver_path(data)
	Work.step(data, resident, 4.0, 1.0, [], NEAR)
	_expect(Path.completed(data) == 2 and data[Path.FIELD].receipts[0] == Path.section_id(data, 0) and data[Path.FIELD].receipts[1] == Path.section_id(data, 1), "Stable prefix receipts duplicated or skipped sections")
	var malformed: Dictionary = data.duplicate(true)
	malformed[Path.FIELD].receipts[1] = Path.section_id(data, 3)
	_expect(not Path.validate(malformed).is_empty(), "Skipped paid road receipt accepted")
	malformed = data.duplicate(true)
	malformed.stock.stone = 48
	_expect(not Tribe.validate(malformed, fixture.body, fixture.campaign).is_empty(), "Paid road material was duplicated back into stock")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty() and Field.total_work(data) == 0.0 and Field.growth_rate(data) == 1.0, "Completed path broke common save or generated agriculture")
	_combined_cold()
	if failures.is_empty(): print("LOCAL_PATH_COLD_PASSED")

func _future_primary_guard(village: Dictionary) -> void:
	# Use the actual SaveService and its valid freshly written campaign backup.
	# Future metadata is detected before malformed-current validation/fallback.
	var saves: Node = root.get_node("SaveGameService")
	var state: Node = root.get_node("GameState")
	saves.session_managed = true
	var compatible_path: String = saves.create_slot("Local path future guard", 15838, Home.Cube.MODE)
	_expect(not compatible_path.is_empty(), "Cannot create actual compatible guard backup")
	if compatible_path.is_empty(): return
	var compatible: Dictionary = saves._read_save(compatible_path)
	_expect(saves._validate_save(compatible).is_empty() and not saves._has_unsupported_contract(compatible), "Future guard backup was not actually valid")
	var future: Dictionary = compatible.duplicate(true)
	var bodies: Dictionary = future.game_state.campaign.bodies
	var target: Dictionary = bodies[future.game_state.body_id]
	target.tribe = village.duplicate(true)
	target.tribe[Path.FIELD].schema = Path.SCHEMA + 1
	var primary: String = "user://local-path-future-primary.json"
	_expect(Atomic.write(primary, future, false) == OK and Atomic.write(primary + ".bak", compatible, false) == OK, "Cannot write future-primary guard fixtures")
	var primary_bytes: PackedByteArray = FileAccess.get_file_as_bytes(primary)
	var backup_bytes: PackedByteArray = FileAccess.get_file_as_bytes(primary + ".bak")
	var state_before: String = Atomic.stringify(state.export_state(), "")
	var loaded: Dictionary = {"count": 0}
	saves.game_loaded.connect(func(_path: String) -> void: loaded.count += 1)
	_expect(not saves.load_now(primary) and saves._write_blocked and loaded.count == 0 and Atomic.stringify(state.export_state(), "") == state_before, "Future path primary fell back/imported state or did not block writes")
	_expect(not saves.save_now(primary), "Future path primary allowed overwrite")
	_expect(FileAccess.get_file_as_bytes(primary) == primary_bytes and FileAccess.get_file_as_bytes(primary + ".bak") == backup_bytes, "Future path guard changed original byte streams")

func _expect_soil(data: Dictionary, expected: Array, label: String) -> void:
	for index in range(Field.CELLS):
		_expect(Field.work(data)[index] == expected[index], label + " cell " + str(index))

func _combined_schema_cases() -> void:
	# Reuse the released plow fixture/read-port helpers, not a second D2 model.
	# Physical harness/terrain proof remains the separate native-world test.
	var fixture: Dictionary = _plow_fixture()
	var data: Dictionary = fixture.body.tribe
	var handler: Dictionary = data.members[1]
	var builder: Dictionary = data.members[2]
	# Preserve a real manual prefix and a partial third cell across both installs.
	handler.order = "cultivate"
	for index in range(3):
		handler.position = Field.cell_position(data, index)
		Work.step(data, handler, 3.0 if index == 0 else 4.0 if index == 1 else 1.25, 1.0, [])
	handler.order = "wait"
	var manual: Array = Field.work(data).duplicate()
	_harvest(data, builder, "wood", 4)
	_harvest(data, builder, "stone", 6)
	for resource: String in Tribe.Economy.COSTS.quarry: data.stock[resource] -= Tribe.Economy.COSTS.quarry[resource]
	data.project = Tribe.Economy.station_project(data, "quarry", Home.offset_place(data.anchor, Vector3(4, 0, 0)))
	builder.order = "quarry"
	_arrived_build(data, builder)
	var path_request: Dictionary = _request(data, builder, "build")
	var path_context: Dictionary = {"near": true, "body": fixture.body, "geometry": _geometry(data)}
	_expect(Path.command(data, path_request, path_context).ok and data.schema == 8, "Paid path could not promote an existing manual Field1 village")
	_expect_soil(data, manual, "Path install replaced manual soil")
	_deliver_path(data, 2)
	Work.step(data, builder, 4.0, 1.0, [], NEAR)
	_expect(Path.completed(data) == 1, "Combined fixture did not physically pay/build first path section")
	var path_receipt: String = data[Path.FIELD].receipts[0]
	# Actual paid plow install now runs INSIDE Village8, exercising no downgrade.
	var plow_context: Dictionary = {"near": true, "body": fixture.body}
	_expect(Plow.command(data, _plow_request(data, handler, "build"), plow_context).ok and data.schema == 8 and data[Field.FIELD].schema == 2, "Paid Field2 install downgraded Village8")
	_arrived_build(data, handler)
	_expect_soil(data, manual, "Paid plow install replaced manual soil")
	var implement: String = data[Field.FIELD].plow_receipt.id
	_expect(Path.completed(data) == 1 and data[Path.FIELD].receipts[0] == path_receipt, "Paid plow build replaced/refunded completed path")
	var animal: String = _owned_pair(fixture)
	plow_context.harness_ready = true
	_expect(Plow.command(data, _plow_request(data, handler, "assign", {"animal_id": animal}), plow_context).ok, "Combined saved pair could not bind")
	Work.step(data, handler, 0.5, 1.0, [], _joint(fixture, 4, -0.49, -0.175))
	_expect(Field.work(data)[2] == 1.25 and Field.work(data)[4] > 0.0 and Field.work(data)[4] < 4.0, "Measured plow did not retain separate manual and furrow partials")
	_expect(Plow.command(data, _plow_request(data, handler, "pause"), plow_context).ok, "Combined handler could not pause")
	var unchanged: String = Atomic.stringify(data, "")
	_expect(not Path.command(data, _request(data, handler, "build"), path_context).ok and Atomic.stringify(data, "") == unchanged, "Paused D4 handler spent road escrow or lost its saved binding")
	_expect(Path.command(data, path_request, path_context).ok, "Independent builder could not queue next paid section beside paused D4")
	_deliver_path(data, 2)
	Work.step(data, builder, 1.5, 1.0, [], NEAR)
	_expect(data.schema == 8 and data.project.progress == 1.5 and Path.completed(data) == 1, "Combined partial road state changed schema or completion")
	fixture.expected_soil = Field.work(data).duplicate()
	fixture.expected_plow = implement
	fixture.expected_animal = animal
	fixture.expected_path = path_receipt
	fixture.expected_stone = data.stock.stone
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Combined Village8/Field2/path snapshot invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	_expect(Atomic.write(PATH_D4_FILE, fixture, false) == OK, "Could not retain actual combined cold fixture")

func _combined_cold() -> void:
	var fixture: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(PATH_D4_FILE))
	var data: Dictionary = fixture.body.tribe
	var handler: Dictionary = data.members[1]
	var builder: Dictionary = data.members[2]
	_expect(data.schema == 8 and data[Field.FIELD].schema == 2 and data.project.progress == 1.5 and Path.completed(data) == 1, "Cold combined load advanced/downgraded infrastructure")
	_expect_soil(data, fixture.expected_soil, "Cold combined load changed saved soil")
	_expect(data[Field.FIELD].plow_receipt.id == fixture.expected_plow and data[Field.FIELD].plow_receipt.recipe_revision == 1 and Plow.Binding.draught(data).state == "paused" and Plow.Binding.draught(data).handler_id == handler.id and Plow.Binding.draught(data).animal_id == fixture.expected_animal, "Cold load lost paid plow or paused D2 ownership")
	Work.step(data, builder, 2.5, 1.0, [], NEAR)
	_expect(Path.completed(data) == 2 and data.project.is_empty() and data.stock.stone == fixture.expected_stone and data[Path.FIELD].receipts[0] == fixture.expected_path, "Cold path continuation refunded/duplicated either paid section")
	_expect_soil(data, fixture.expected_soil, "Road completion added field work")
	var context: Dictionary = {"near": true, "harness_ready": true, "body": fixture.body}
	_expect(Plow.command(data, _plow_request(data, handler, "resume"), context).ok and data.schema == 8, "Cold Village8 pair could not resume after path completion")
	var before: float = Field.total_work(data)
	Work.step(data, handler, 100.0, 1.0, [])
	_expect(Field.total_work(data) == before, "Cold resume manufactured joint movement")
	Work.step(data, handler, 0.5, 1.0, [], _joint(fixture, 4, -0.175, 0.0))
	_expect(Field.total_work(data) > before and Path.completed(data) == 2 and data[Field.FIELD].plow_receipt.id == fixture.expected_plow and data.schema == 8, "Fresh combined joint proof lost Village8/path/plow ownership")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Cold combined continuation invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
