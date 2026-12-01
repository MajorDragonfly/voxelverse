extends "res://tests/settlement_collection_test.gd"
## Radial contract fixture, not a world/collision claim. World proof is separate.
const Equipment = preload("res://world/tribe/resident_equipment_model.gd")
const FILE_WORK: String = "user://equipment-workbench.json"

func _request(data: Dictionary, identity: String, action: String, extra: Dictionary = {}) -> Dictionary:
	return {"village_id": data.id, "resident_id": identity, "action": action}.merged(extra)

func _harvest(data: Dictionary, resident: Dictionary, resource: String, count: int) -> void:
	for unit in range(count):
		resident.order = resource
		resident.work = 0.0
		resident.position = data.deposits[resource].position.duplicate(true)
		var effects: Array = []
		Work.step(data, resident, 3.0, 1.0, effects)
		_expect(resident.cargo == resource, "Fixture failed actual shared pickup")
		resident.position = data.anchor.duplicate(true)
		Work.step(data, resident, 0.1, 1.0, effects)
	resident.order = "wait"

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--workbench-cold" in OS.get_cmdline_user_args():
		_cold()
		await _finish()
		return
	var fixture: Dictionary = _legacy()
	# The parent contract deliberately preserves a placeholder foreign record;
	# this actual far-step fixture has no neighboring tribe to simulate.
	fixture.body.erase("tribal_neighbor")
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_harvest(data, resident, "wood", 6)
	_harvest(data, resident, "stone", 4)
	# A literal supported schema-1 paid/owned receipt survives the new job.
	var legacy: Dictionary = data.duplicate(true)
	var old_id: String = Equipment.Ids.scoped("equipment", legacy.id, "1")
	legacy.stock.wood -= 3
	legacy.stock.stone -= 2
	legacy[Equipment.FIELD] = {"schema": 1, "next_sequence": 2, "items": {old_id: {"id": old_id, "sequence": 1, "kind": "stone_tool", "recipe_id": "equipment.stone_tool", "recipe_revision": 1, "owner_id": resident.id}}}
	_expect(Equipment.validate(legacy).is_empty(), "Supported old paid receipt fixture invalid")
	var old_items: Dictionary = legacy[Equipment.FIELD].items.duplicate(true)
	var legacy_work: Dictionary = Equipment.command(legacy, _request(legacy, resident.id, "craft", {"kind": "stone_tool"}))
	_expect(legacy_work.ok and legacy[Equipment.FIELD].schema == Equipment.SCHEMA and legacy[Equipment.FIELD].items == old_items, "New work converted or recharged existing personal ownership")
	_expect(Equipment.command(legacy, _request(legacy, resident.id, "cancel_craft", {"work_id": legacy_work.work_id})).ok and legacy[Equipment.FIELD].items == old_items and Equipment.validate(legacy).is_empty(), "Cancel changed old owned receipts")
	var stock: Dictionary = data.stock.duplicate(true)
	var result: Dictionary = Equipment.command(data, _request(data, resident.id, "craft", {"kind": "stone_tool"}))
	_expect(result.ok and Equipment.items(data).is_empty() and Equipment.job(data).progress == 0.0, "Craft was instant or failed to reserve")
	_expect(data.stock.wood == stock.wood - 3 and data.stock.stone == stock.stone - 2 and Equipment.spent(data, "wood") == 3, "Bench did not escrow exact original recipe")
	_expect(Tribe.Economy.reserve(data, "wood") == stock.wood, "Refund capacity was not held")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Started work is invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	var full: Dictionary = data.duplicate(true)
	var other: Dictionary = full.members[2]
	_harvest(full, other, "wood", 42)
	_expect(full.stock.wood == 45 and Tribe.Economy.reserve(full, "wood") == 48, "Other work consumed the bench refund capacity")
	var overbooked: Dictionary = full.duplicate(true)
	overbooked.stock.wood += 1
	overbooked.economy.produced.wood += 1 # paid supply is valid; only capacity is overbooked
	_expect(not Equipment.validate(overbooked).is_empty(), "Paid produced stock consumed the bench refund capacity")
	var full_job: Dictionary = Equipment.job(full)
	_expect(Equipment.command(full, _request(full, resident.id, "cancel_craft", {"work_id": full_job.id})).ok and full.stock.wood == 48 and Equipment.job(full).is_empty(), "Full warehouse cancellation overflowed or lost material")
	var invalid: Dictionary = data.duplicate(true)
	invalid.stock.wood += 3
	_expect(not Equipment.validate(invalid).is_empty(), "Bench reservation accepted duplicated spendable stock")
	invalid = data.duplicate(true)
	invalid[Equipment.FIELD].job.progress = Equipment.WORK_SECONDS
	_expect(not Equipment.validate(invalid).is_empty(), "Completed-but-pending job was accepted for another item")
	invalid = data.duplicate(true)
	invalid[Equipment.FIELD].job.resident_id = "foreign-worker"
	_expect(not Equipment.validate(invalid).is_empty(), "Foreign worker owned bench job")
	var instanced: Dictionary = Settlements.prepare_legacy(fixture.body, fixture.campaign)
	_expect(instanced.ok, "Active bench job blocked lossless settlement authority migration")
	if instanced.ok:
		instanced.body.erase("tribal_neighbor")
		var origin: String = Settlements.origin_id(instanced.body)
		_second(instanced.body, fixture.campaign)
		_expect(not Tribe.Economy.EquipmentBinding.job(Settlements.village(instanced.body, origin)).is_empty(), "Settlement migration lost pending bench work")
		_expect(not preload("res://world/tribe/transport/site_transport_state.gd").available(instanced.body, origin, resident.id, fixture.campaign.player_object_id), "Bench worker was admitted as regional carrier")
		var unbound: Dictionary = instanced.body.duplicate(true)
		var origin_data: Dictionary = Settlements.village(unbound, origin)
		_expect(Equipment.command(origin_data, _request(origin_data, resident.id, "cancel_craft", {"work_id": Equipment.job(origin_data).id})).ok, "Migrated bench worker cannot cancel")
		_expect(preload("res://world/tribe/transport/site_transport_state.gd").available(unbound, origin, resident.id, fixture.campaign.player_object_id), "Control resident remained unavailable after bench cancellation")
	var held: Dictionary = data.duplicate(true)
	_expect(not Equipment.command(data, _request(data, data.members[2].id, "craft", {"kind": "stone_tool"})).ok and data == held, "Concurrent work spent escrow twice")
	var effects: Array = []
	resident.position = data.deposits.wood.position.duplicate(true)
	Work.step(data, resident, 4.0, 1.0, effects)
	_expect(Equipment.job(data).progress == 0.0, "Distant resident produced bench work")
	resident.position = data.anchor.duplicate(true)
	resident.blocked = true
	Work.step(data, resident, 4.0, 1.0, effects)
	_expect(Equipment.job(data).progress == 0.0, "Blocked resident produced bench work")
	resident.blocked = false
	Work.step(data, resident, 2.0, 1.0, effects)
	_expect(Equipment.job(data).progress == 2.0 and Equipment.items(data).is_empty(), "Partial work created an item or lost progress")
	var control: Dictionary = {"work_id": Equipment.job(data).id}
	_expect(Equipment.command(data, _request(data, resident.id, "pause_craft", control)).ok, "Cannot pause owned work")
	held = data.duplicate(true)
	Work.step(data, resident, 50.0, 1.0, effects)
	_expect(data == held, "Paused work advanced or consumed material")
	_expect(not Equipment.command(data, _request(data, data.members[2].id, "cancel_craft", control)).ok and data == held, "Other resident cancelled owned work")
	_expect(Equipment.command(data, _request(data, resident.id, "cancel_craft", control)).ok and data.stock == stock and Equipment.items(data).is_empty(), "Cancel did not return exact escrow")
	_expect(not Equipment.command(data, _request(data, resident.id, "cancel_craft", control)).ok and data.stock == stock, "Repeated cancellation duplicated materials")
	result = Equipment.command(data, _request(data, resident.id, "craft", {"kind": "stone_tool"}))
	_expect(result.ok and result.work_id != control.work_id, "Cancelled work identity was reused")
	Work.step(data, resident, 2.0, 1.0, effects)
	fixture.expected = data.duplicate(true)
	_expect(Atomic.write(FILE_WORK, fixture, false) == OK, "Cannot checkpoint actual work fixture")
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--workbench-cold"]), output, true)
	print(output)
	_expect(code == 0 and str(output).contains("EQUIPMENT_WORKBENCH_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Cold model continuation failed")
	var future: Dictionary = data.duplicate(true)
	future[Equipment.FIELD].schema = Equipment.SCHEMA + 1
	_expect(Equipment.unsupported(future), "Future work contract not protected")
	future = data.duplicate(true)
	future[Equipment.FIELD].job.recipe_revision = 2
	_expect(Equipment.unsupported(future), "Future pending recipe not protected")
	_certify(fixture.body, fixture.campaign)
	var clock: float = fixture.campaign.elapsed_seconds
	for tick in range(40): Simulation.advance(fixture.body, clock + (tick + 1) * 0.25)
	_expect(Equipment.job(data).is_empty() and Equipment.items(data).size() == 1, "Shared far owner did not finish one arrived bench item")
	held = data[Equipment.FIELD].duplicate(true)
	fixture.body.village_simulation.owner = "near"
	Simulation.advance(fixture.body, clock + 20.0)
	_expect(data[Equipment.FIELD] == held, "Far owner duplicated near work")
	await _finish()

func _cold() -> void:
	var fixture: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(FILE_WORK))
	var data: Dictionary = fixture.body.tribe
	_expect(_fingerprint(data) == _fingerprint(fixture.expected), "Closed process advanced work or changed IDs/escrow")
	var pending: Dictionary = Equipment.job(data)
	var effects: Array = []
	Work.step(data, Equipment.member(data, pending.resident_id), Equipment.WORK_SECONDS - float(pending.progress), 1.0, effects)
	_expect(Equipment.items(data).size() == 1 and Equipment.job(data).is_empty(), "Cold continuation did not finish exactly once")
	var items: Dictionary = Equipment.inventory_snapshot(data)
	data = JSON.parse_string(JSON.stringify(data))
	for resident: Dictionary in data.members: Work.step(data, resident, 50.0, 1.0, effects)
	_expect(Equipment.inventory_snapshot(data) == items and Equipment.validate(data).is_empty(), "Completed reload duplicated or changed item")
	if failures.is_empty(): print("EQUIPMENT_WORKBENCH_COLD_PASSED")
