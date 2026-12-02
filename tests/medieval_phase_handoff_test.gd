extends "res://tests/field_plow_test.gd"
## Real existing paid work is retained; full UI/writer rollback is a world case.
const Medieval = preload("res://world/tribe/medieval_phase_handoff.gd")

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	var fixture: Dictionary = _plow_fixture()
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	var context: Dictionary = {"body": fixture.body, "near": true, "harness_ready": true}
	# A following animal already reserves its handler. Build the implement
	# before attaching that pair, exactly as in the existing plow contract.
	var stock_before: Dictionary = data.stock.duplicate(true)
	var build: Dictionary = Plow.command(data, _plow_request(data, resident, "build"), context)
	_expect(build.ok, "Paid plow preparation failed: " + str(build.code))
	_arrived_build(data, resident)
	_expect(data.stock.wood == stock_before.wood - 4 and data.stock.fiber == stock_before.fiber - 2 and not data[Field.FIELD].plow_receipt.is_empty(), "Implement did not consume its actual inputs and complete work")
	var animal: String = _owned_pair(fixture)
	_expect(Plow.command(data, _plow_request(data, resident, "assign", {"animal_id": animal}), context).ok, "Real existing animal binding failed")
	fixture.campaign.bodies[fixture.body.id] = fixture.body
	var handoff: Dictionary = {"body_id": fixture.body.id, "tribe_id": data.id, "species_id": data.species_id, "faction_id": data.faction_id}
	var before: String = Atomic.stringify(fixture.campaign, "")
	_expect(Medieval.install(fixture.campaign, fixture.body.id, handoff).is_empty(), "Valid existing settlement rejected")
	_expect(Atomic.stringify(fixture.campaign, "") == before, "Epoch adapter changed stock, residents, field or animal ownership")
	var wrong: Dictionary = handoff.duplicate(true)
	wrong.faction_id = "other-owner"
	_expect(not Medieval.install(fixture.campaign, fixture.body.id, wrong).is_empty() and Atomic.stringify(fixture.campaign, "") == before, "Invalid ownership changed existing data")
	var receipt: Dictionary = Medieval.receipt(handoff)
	_expect(receipt.tribe_id == data.id and receipt.body_id == fixture.body.id, "Receipt replaced existing identity")
	var locked: Dictionary = Medieval.Civilization.describe(fixture.campaign, fixture.body.id, 1, 2, {}, true)
	_expect(not locked.available, "Runtime support bypassed earned M6 requirements")
	var later: Dictionary = Medieval.Civilization.describe(fixture.campaign, fixture.body.id, 2, 3, {}, true)
	_expect(not later.implemented and not later.available, "M7 handoff unlocked M8")
	if failures.is_empty(): print("MEDIEVAL_HANDOFF_MODEL_PASSED")
	await _finish()
