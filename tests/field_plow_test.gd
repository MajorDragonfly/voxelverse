extends "res://tests/cultivated_field_test.gd"
## Arrived-work contracts and a physical transport fixture. Taming uses the world test.
const Plow = preload("res://world/tribe/field_plow_model.gd")
const Rig = preload("res://world/tribe/field_plow_runtime.gd")
const PLOW_FILE: String = "user://field-plow-contract.json"

func _plow_request(data: Dictionary, resident: Dictionary, action: String, extra: Dictionary = {}) -> Dictionary:
	return {"village_id": data.id, "resident_id": resident.id, "action": action}.merged(extra)

func _arrived_build(data: Dictionary, resident: Dictionary) -> void:
	for iteration in range(32):
		if data.project.is_empty(): return
		resident.position = Work.target(data, resident).duplicate(true)
		Work.step(data, resident, 15.0, 1.0, [])
	_expect(data.project.is_empty(), "Bounded material trips did not finish actual construction")

func _plow_fixture() -> Dictionary:
	var fixture: Dictionary = _ready_fixture()
	var data: Dictionary = fixture.body.tribe
	fixture.body.village_simulation.owner = "near"
	var resident: Dictionary = data.members[1]
	_harvest(data, resident, "wood", 6)
	_harvest(data, resident, "stone", 1)
	var inputs: Dictionary = Tribe.Economy.COSTS.fiberbed
	for resource: String in inputs: data.stock[resource] -= int(inputs[resource])
	data.project = Tribe.Economy.station_project(data, "fiberbed", Home.offset_place(data.anchor, Vector3(0, 0, 7)))
	resident.order = "fiberbed"
	_arrived_build(data, resident)
	Tribe.Economy.tick(data, 24.0)
	_harvest(data, resident, "fiber", 2)
	Field.install(data)
	resident.order = "cultivate"
	resident.position = Field.cell_position(data, 0)
	Work.step(data, resident, 1.0, 1.0, [])
	resident.order = "wait"
	resident.position = data.anchor.duplicate(true)
	return fixture

func _owned_pair(fixture: Dictionary) -> String:
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	var registry: Dictionary = Plow.D2.empty_registry(fixture.campaign.id, fixture.body.id)
	registry.schema = Plow.D2.SCHEMA
	var identity: String = "d4-contract-animal"
	var animal: Dictionary = Plow.D2.individual(identity, "d4-contract-work-species", fixture.body.id, {"id": "d4-contract-body", "revision": 0}, data.anchor)
	animal.merge({"status": "tamed", "trust": 100.0, "owner_faction_id": data.faction_id, "order": "follow", "handler_id": resident.id}, true)
	registry.animals[identity] = animal
	_expect(Plow.D2.validate(registry).is_empty(), "Pure D2 individual fixture is invalid")
	# Minimal read-port source; full CampaignAnimalState/body/harness is covered
	# only by the separate ordinary-world test, using actual tamed bodies.
	fixture.body.domesticated_animals = {"schema": 1, "registry": registry, "sources": {identity: {"blueprint": {"species": {"domestication": Plow.D1.suitability("work")}}}}}
	return identity

func _joint(fixture: Dictionary, index: int, from_z: float, to_z: float) -> Dictionary:
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	var pair: Dictionary = Plow.Binding.draught(data)
	var animal: Dictionary = fixture.body.domesticated_animals.registry.animals[pair.animal_id]
	var center: Variant = Field.cell_position(data, index)
	var geometry: Dictionary = Plow.stroke(data, index)
	var animal_from: Variant = Home.offset_place(center, Vector3(0, 0, from_z + 1))
	var animal_to: Variant = Home.offset_place(center, Vector3(0, 0, to_z + 1))
	var handler_from: Variant = Home.offset_place(center, Vector3(1, 0, from_z + 2))
	var handler_to: Variant = Home.offset_place(center, Vector3(1, 0, to_z + 2))
	animal.position = animal_to.duplicate(true)
	resident.position = handler_to.duplicate(true)
	return {"schema": 1, "owner": "near", "animal_id": pair.animal_id, "handler_id": resident.id, "cell": index,
		"animal": animal.duplicate(true), "traits": Plow.D1.suitability("work"), "animal_from": animal_from, "animal_to": animal_to,
		"handler_from": handler_from, "handler_to": handler_to, "blade_from": Home.offset_place(center, Vector3(0, 0, from_z)),
		"blade_to": Home.offset_place(center, Vector3(0, 0, to_z)), "stroke_ground_from": geometry.start, "stroke_ground_to": geometry.end,
		"grounded": true, "harness_ready": true, "blocked": false}

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--plow-cold" in OS.get_cmdline_user_args():
		_cold_plow()
		await _finish()
		return
	await _transport_clearance()
	var fixture: Dictionary = _plow_fixture()
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	var stock: Dictionary = data.stock.duplicate(true)
	var partial: float = Field.total_work(data)
	var poor: Dictionary = data.duplicate(true)
	poor.stock.wood = 3
	var poor_before: String = Atomic.stringify(poor, "")
	_expect(not Plow.command(poor, _plow_request(poor, poor.members[1], "build"), {"near": true, "body": fixture.body}).ok and Atomic.stringify(poor, "") == poor_before, "Rejected paid build changed legacy field or stock")
	var start: Dictionary = Plow.command(data, _plow_request(data, resident, "build"), {"near": true, "body": fixture.body})
	_expect(start.ok and data[Field.FIELD].schema == 2 and Field.total_work(data) == partial and data.stock.wood == stock.wood - 4 and data.stock.fiber == stock.fiber - 2 and data[Field.FIELD].plow_receipt.is_empty(), "Paid project replaced old soil or fabricated a completed implement")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Started plow project is invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	_expect(Home.distance(data.project.position, Home.offset_place(data.anchor, Vector3(0, 0, 1.3))) == 0.0, "New portable plow did not use warehouse crafting site")
	var legacy: Dictionary = data.duplicate(true)
	legacy.project.position = Home.offset_place(legacy.deposits.food.position, Vector3(0, 0, 1.3))
	legacy.project.entrance = legacy.project.position.duplicate(true)
	var legacy_site: Dictionary = legacy.project.position.duplicate(true)
	_expect(Plow.validate(legacy).is_empty() and Home.distance(legacy_site, Plow.parked_position(legacy)) > 0.01, "Paid legacy garden site was rejected or fixture did not distinguish sites")
	var legacy_completed: Dictionary = legacy.duplicate(true)
	_arrived_build(legacy_completed, legacy_completed.members[1])
	_expect(legacy_completed[Field.FIELD].plow_receipt.id == Plow.receipt_id(legacy_completed) and legacy_completed.stock == legacy.stock and Field.total_work(legacy_completed) == partial and Home.distance(legacy_site, legacy.project.position) == 0.0, "Legacy site continuation moved/refunded paid project or changed soil")
	var cancelled: Dictionary = legacy.duplicate(true)
	var carrier: Dictionary = cancelled.members[1]
	carrier.position = cancelled.anchor.duplicate(true)
	Work.step(cancelled, carrier, 0.25, 1.0, [])
	_expect(carrier.cargo == "wood" and carrier.construction_id != "", "Real material pickup did not bind construction cargo")
	_expect(Tribe.Construction.command(cancelled, "cancel").ok and not cancelled.project.is_empty(), "Held material bypassed cancellation recovery")
	carrier.position = cancelled.anchor.duplicate(true)
	Work.step(cancelled, carrier, 0.25, 1.0, [])
	_expect(cancelled.project.is_empty() and cancelled.stock.wood == stock.wood and cancelled.stock.fiber == stock.fiber and cancelled[Field.FIELD].plow_receipt.is_empty() and Field.total_work(cancelled) == partial, "Physical cancellation lost/duplicated original materials or soil")
	_expect(not Tribe.Construction.command(cancelled, "cancel").ok, "Completed cancellation refunded twice")
	_arrived_build(data, resident)
	_expect(data[Field.FIELD].plow_receipt.id == Plow.receipt_id(data) and Plow.Binding.spent(data, "wood") == 4 and Plow.Binding.spent(data, "fiber") == 2, "Actual build did not create one paid stable implement")
	_expect(not Plow.command(data, _plow_request(data, resident, "build"), {"near": true, "body": fixture.body}).ok and not Tribe.Construction.command(data, "cancel").ok, "Completed plow rebuilt or refunded")
	var identity: String = _owned_pair(fixture)
	var context: Dictionary = {"near": true, "harness_ready": true, "body": fixture.body}
	_expect(Plow.command(data, _plow_request(data, resident, "assign", {"animal_id": identity}), context).ok, "Valid existing D2 follow pair could not bind")
	var bound_copy: Dictionary = data.duplicate(true)
	bound_copy.members[1].position = bound_copy.anchor.duplicate(true)
	_expect(not Equipment.command(bound_copy, _request(bound_copy, bound_copy.members[1], "return", {"slot": "tool"})).ok, "Bound plow handler changed owned equipment at warehouse")
	bound_copy[Field.FIELD].draught = {}
	_expect(Equipment.command(bound_copy, _request(bound_copy, bound_copy.members[1], "return", {"slot": "tool"})).ok, "Unbound control could not return actual equipped tool")
	# The common field/save validator must accept measured furrow order and
	# retained manual partials without accepting arbitrary skipped soil.
	var serial_fixture: Dictionary = fixture.duplicate(true)
	var serial: Dictionary = serial_fixture.body.tribe
	serial[Field.FIELD].work = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for index: int in [0, 4]:
		Work.step(serial, serial.members[1], 2.0, 1.0, [], _joint(serial_fixture, index, -0.49, 0.49))
	_expect(Plow.command(serial, _plow_request(serial, serial.members[1], "pause"), {"near": true, "harness_ready": true, "body": serial_fixture.body}).ok and Field.validate(serial).is_empty() and Tribe.validate(serial, serial_fixture.body, serial_fixture.campaign).is_empty(), "Measured first straight furrow could not pause in common save validator")
	var serial_restored: Dictionary = Atomic.parse_dictionary(Atomic.stringify(serial_fixture, ""))
	_expect(Field.validate(serial_restored.body.tribe).is_empty() and float(serial_restored.body.tribe[Field.FIELD].work[0]) == 4.0 and float(serial_restored.body.tribe[Field.FIELD].work[4]) == 4.0, "Saved straight furrow did not restore through actual numeric reader")
	for reachable: Array in [[4.0, 4.0, 2.0, 0.0, 4.0, 0.0, 0.0, 0.0], [4.0, 4.0, 2.0, 0.0, 1.0, 0.0, 0.0, 0.0], [4.0, 4.0, 2.0, 0.0, 4.0, 1.0, 0.0, 0.0]]:
		serial[Field.FIELD].work = reachable.duplicate()
		_expect(Field.validate(serial).is_empty(), "Promoted manual prefix/partial and measured plow prefix were rejected")
	for skipped: Array in [[4.0, 0.0, 1.0, 0.0, 4.0, 0.0, 0.0, 0.0], [4.0, 0.0, 0.0, 0.0, 4.0, 1.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0, 4.0, 0.0, 0.0, 0.0]]:
		serial[Field.FIELD].work = skipped.duplicate()
		_expect(not Field.validate(serial).is_empty(), "Paid plow accepted unreachable skipped cells")
	serial[Field.FIELD].work = [4.0, 0.0, 0.0, 0.0, 4.0, 0.0, 0.0, 0.0]
	serial[Field.FIELD].draught = {}
	serial[Field.FIELD].plow_receipt = {}
	_expect(not Field.validate(serial).is_empty(), "Unpaid schema2 field accepted plow-only work order")
	serial[Field.FIELD] = {"schema": 1, "work": serial[Field.FIELD].work.duplicate()}
	_expect(not Field.validate(serial).is_empty(), "Legacy field lost its strict manual-prefix skip guard")
	var ordered: Dictionary = data.duplicate(true)
	for index: int in Plow.CELL_ORDER:
		_expect(Plow.next_cell(ordered) == index, "Partial saved cells lost straight-furrow order")
		ordered[Field.FIELD].work[index] = 4.0
	_expect(Plow.next_cell(ordered) == -1, "Completed ordered field retained work")
	ordered[Field.FIELD].work = [4.0, 4.0, 4.0, 4.0, 1.5, 0.0, 0.0, 0.0]
	var restored_order: Dictionary = Atomic.parse_dictionary(Atomic.stringify(ordered, ""))
	_expect(Plow.next_cell(restored_order) == 4 and float(restored_order[Field.FIELD].work[4]) == 1.5, "Old row-order partial save lost remaining cells")
	for previous in range(-1, 9):
		for next in range(-1, 9):
			_expect(Plow.can_continue_stroke(previous, next) == (previous >= 0 and previous < 4 and next == previous + 4), "Unsafe lateral/foreign furrow continuation")
	var fast_fixture: Dictionary = fixture.duplicate(true)
	var fast_data: Dictionary = fast_fixture.body.tribe
	fast_data[Field.FIELD].work[0] = 0.0
	Work.step(fast_data, fast_data.members[1], 0.5, 1.0, [], _joint(fast_fixture, 0, -0.49, 0.0))
	_expect(float(fast_data[Field.FIELD].work[0]) == 1.0, "Measured plow sweep did not apply exactly twice the productive time cap")
	var before: float = Field.total_work(data)
	Work.step(data, resident, 100.0, 1.0, [])
	_expect(Field.total_work(data) == before, "Missing near joint proof produced plowing")
	var proof: Dictionary = _joint(fixture, 0, -0.49, -0.0875)
	proof.animal_from = proof.animal_to.duplicate(true)
	Work.step(data, resident, 1.0, 1.0, [], proof)
	_expect(Field.total_work(data) == before, "Standing animal and moving harness/handler produced soil")
	proof = _joint(fixture, 0, -0.49, -0.0875)
	proof.handler_from = proof.handler_to.duplicate(true)
	Work.step(data, resident, 1.0, 1.0, [], proof)
	_expect(Field.total_work(data) == before, "Standing handler produced plowing")
	proof = _joint(fixture, 0, -0.49, -0.0875)
	proof.grounded = false
	Work.step(data, resident, 1.0, 1.0, [], proof)
	_expect(Field.total_work(data) == before, "Airborne blade produced plowing")
	proof = _joint(fixture, 0, -0.49, -0.0875)
	proof.handler_from = Home.offset_place(proof.handler_to, Vector3(0, 0, 0.1))
	Work.step(data, resident, 1.0, 1.0, [], proof)
	_expect(Field.total_work(data) == before, "Backward handler movement earned forward soil")
	proof = _joint(fixture, 0, -0.49, -0.0875)
	proof.stroke_ground_to = Home.offset_place(proof.stroke_ground_to, Vector3(0.2, 0, 0))
	Work.step(data, resident, 1.0, 1.0, [], proof)
	_expect(Field.total_work(data) == before, "Foreign ground projection certified another soil stroke")
	proof = _joint(fixture, 0, -0.49, -0.0875)
	var snapshot: Dictionary = Work.snapshot(data, resident)
	Work.step(data, resident, 1.0, 1.0, [], proof)
	_expect(Field.total_work(data) > before and Field.total_work(snapshot) == before, "Real dual-actor sweep did not advance or mutated before-image")
	var soil_reward: Dictionary = Progress.new().observe(snapshot, data, resident.id, fixture.body, fixture.campaign, 1)
	_expect(not soil_reward.changed and soil_reward.rewards.is_empty(), "Waiting-order plow soil earned tribal progression")
	# Resume rechecks the saved pair without pretending an old blockage vanished.
	_expect(Plow.command(data, _plow_request(data, resident, "pause"), context).ok, "Cannot pause existing joint work")
	resident.blocked = true
	var suspended_work: float = Field.total_work(data)
	_expect(Plow.command(data, _plow_request(data, resident, "resume"), context).ok and resident.blocked and Field.total_work(data) == suspended_work, "Saved blocked handler could not retry or resume cleared/credited the old observation")
	var blocked_proof: Dictionary = _joint(fixture, 0, -0.49, 0.0)
	blocked_proof.blocked = true
	Work.step(data, resident, 1.0, 1.0, [], blocked_proof)
	_expect(Field.total_work(data) == suspended_work, "Resumed blocked handler produced soil")
	# This fixture substitutes the next measured physical observation only.
	# The command itself does not clear blocked; the real runtime owns that fact.
	resident.blocked = false
	Work.step(data, resident, 1.0, 1.0, [], blocked_proof)
	_expect(Field.total_work(data) == suspended_work, "Stale blocked joint proof produced soil after handler recovery")
	var recovered_proof: Dictionary = _joint(fixture, 0, -0.49, 0.0)
	Work.step(data, resident, 1.0, 1.0, [], recovered_proof)
	_expect(Field.total_work(data) > suspended_work, "Fresh recovered joint interval could not resume measured work")
	# Ordinary needs consume existing stock once, only after warehouse arrival.
	var needs_work: float = Field.total_work(data)
	resident.hydration = 10.0
	var water: int = int(data.stock.water)
	var drinks: int = int(data.economy.drinks)
	Work.prepare(data, resident, 0.25)
	_expect(resident.stage == "drink", "Active waiting-order plow handler did not request water")
	resident.position = Field.cell_position(data, 0)
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(data.stock.water == water and data.economy.drinks == drinks and Field.total_work(data) == needs_work, "Remote handler consumed water or earned soil during needs travel")
	_expect(Plow.command(data, _plow_request(data, resident, "pause"), context).ok, "Could not pause pending drink")
	resident.position = data.anchor.duplicate(true)
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(data.stock.water == water and resident.stage == "drink" and Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Paused pending need consumed stock or could not save")
	_expect(Plow.command(data, _plow_request(data, resident, "resume"), context).ok, "Could not resume pending drink")
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(data.stock.water == water - 1 and data.economy.drinks == drinks + 1 and resident.hydration > 10.0 and resident.stage == "outbound" and Field.total_work(data) == needs_work, "Arrived handler did not drink exactly once without soil credit")
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(data.stock.water == water - 1 and data.economy.drinks == drinks + 1, "Completed drink was consumed twice")
	# Observe real shared deliveries, then ordinary meals for the other residents.
	var meal_progress := Progress.new()
	for worker_index: int in [0, 0, 2]:
		var worker: Dictionary = data.members[worker_index]
		worker.order = "food"
		worker.position = data.deposits.food.position.duplicate(true)
		Work.step(data, worker, 3.0, 1.0, [])
		_expect(worker.cargo == "food", "Meal evidence fixture did not pick up real food")
		worker.position = data.anchor.duplicate(true)
		var delivery_before: Dictionary = Work.snapshot(data, worker)
		Work.step(data, worker, 0.1, 1.0, [])
		meal_progress.observe(delivery_before, data, worker.id, fixture.body, fixture.campaign, 1)
	for worker_index: int in [0, 2]:
		var worker: Dictionary = data.members[worker_index]
		worker.hunger = 10.0
		worker.hydration = 100.0
		Work.prepare(data, worker, 0.25)
		var ordinary_before: Dictionary = Work.snapshot(data, worker)
		Work.step(data, worker, 1.0, 1.0, [])
		meal_progress.observe(ordinary_before, data, worker.id, fixture.body, fixture.campaign, 1)
		worker.order = "wait"
	_expect(meal_progress.data.villages[data.id].fed.size() == 2 and not meal_progress.data.awards.has("shared_meals"), "Ordinary meal observations lost shared-delivery evidence")
	resident.hunger = 10.0
	resident.hydration = 100.0
	var food: int = int(data.stock.food)
	var meals: int = int(data.meals)
	Work.prepare(data, resident, 0.25)
	resident.position = Field.cell_position(data, 0)
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(resident.stage == "meal" and data.stock.food == food and data.meals == meals, "Meal was missing or consumed away from storage")
	resident.position = data.anchor.duplicate(true)
	var meal_before: Dictionary = Work.snapshot(data, resident)
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(data.stock.food == food - 1 and data.meals == meals + 1 and resident.hunger > 10.0 and resident.stage == "outbound" and Field.total_work(data) == needs_work, "Arrived handler did not eat exactly once without soil credit")
	var meal_reward: Dictionary = meal_progress.observe(meal_before, data, resident.id, fixture.body, fixture.campaign, 1)
	_expect(meal_reward.changed and meal_reward.rewards.size() == 1 and meal_reward.rewards[0].outcome == "shared_meals" and meal_progress.data.villages[data.id].fed.has(resident.id), "Active waiting-order handler's real meal did not complete normal shared meals")
	var replay: Dictionary = meal_progress.observe(meal_before, data, resident.id, fixture.body, fixture.campaign, 1)
	_expect(not replay.changed and replay.rewards.is_empty(), "Replayed plow meal earned progression twice")
	Work.step(data, resident, 1.0, 1.0, [])
	_expect(data.stock.food == food - 1 and data.meals == meals + 1, "Completed meal was consumed twice")
	var idle_before: Dictionary = Work.snapshot(data, data.members[0])
	Work.step(data, data.members[0], 1.0, 1.0, [])
	var idle_reward: Dictionary = meal_progress.observe(idle_before, data, data.members[0].id, fixture.body, fixture.campaign, 1)
	_expect(not idle_reward.changed and idle_reward.rewards.is_empty(), "Ordinary waiting earned meal progression")
	fixture.plow_food_baseline = {"remaining": data.deposits.food.remaining, "grown": data.grown, "stock": data.stock.food}
	var invalid: Dictionary = data.duplicate(true)
	invalid[Field.FIELD].plow_receipt.recipe_revision = 2
	_expect(Field.unsupported(invalid), "Future paid recipe not protected before backup")
	var registry: Dictionary = fixture.body.domesticated_animals.registry.duplicate(true)
	registry.animals[identity].merge({"status": "dead", "health": 0.0, "order": "wait", "handler_id": ""}, true)
	var lost: Dictionary = data.duplicate(true)
	_expect(Plow.reconcile(lost, registry) and Plow.Binding.draught(lost).state == "paused" and Field.total_work(lost) == Field.total_work(data) and Plow.validate(lost, {"domesticated_animals": {"registry": registry}}).is_empty(), "D2 loss made the shared save invalid or erased paid work")
	_certify(fixture.body, fixture.campaign)
	fixture.body.village_simulation.cursor = fixture.campaign.elapsed_seconds
	before = Field.total_work(data)
	fixture.campaign.elapsed_seconds += 0.25
	Simulation.advance(fixture.body, fixture.campaign.elapsed_seconds)
	_expect(Plow.Binding.draught(data).state == "paused" and Field.total_work(data) == before, "Resident-only Far routes produced joint animal work")
	fixture.body.village_simulation.owner = "near"
	_expect(Plow.command(data, _plow_request(data, resident, "resume"), context).ok, "Valid near pair could not resume after Far suspension")
	_expect(Atomic.write(PLOW_FILE, fixture, false) == OK, "Actual partial model checkpoint failed")
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--plow-cold"]), output, true)
	print(output)
	_expect(code == 0 and str(output).contains("FIELD_PLOW_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Cold partial plow continuation failed")
	if failures.is_empty(): print("FIELD_PLOW_MODEL_PASSED")
	await _finish()

func _cold_plow() -> void:
	var fixture: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(PLOW_FILE))
	var data: Dictionary = fixture.body.tribe
	var resident: Dictionary = data.members[1]
	_expect(Field.total_work(data) > 1 and Field.completed(data) == 0 and Plow.Binding.active(data, str(resident.id)), "Closed process advanced soil or lost pair ownership")
	var implement: String = data[Field.FIELD].plow_receipt.id
	for index: int in Plow.CELL_ORDER: Work.step(data, resident, 4.0, 1.0, [], _joint(fixture, index, -0.49, 0.49))
	_expect(Field.completed(data) == 8 and Field.growth_rate(data) == 1.25 and data[Field.FIELD].plow_receipt.id == implement and Plow.Binding.draught(data).state == "paused", "Cold joint work did not complete exactly one paid field")
	var total: float = Field.total_work(data)
	for repeat in range(4): Work.step(data, resident, 100.0, 1.0, [])
	_expect(Field.total_work(data) == total and Field.growth_rate(data) == 1.25 and data.deposits.food.remaining == fixture.plow_food_baseline.remaining and data.grown == fixture.plow_food_baseline.grown and data.stock.food == fixture.plow_food_baseline.stock, "Repeated plowing stacked growth or created extra food")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Completed cold plow state invalid: " + Tribe.validate(data, fixture.body, fixture.campaign))
	if failures.is_empty(): print("FIELD_PLOW_COLD_PASSED")

# Only the left trace catches the low voxel edge, as in the actual field
# failure. The floor and step are shapes of one static terrain patch.
func _transport_clearance() -> void:
	var patch := StaticBody3D.new()
	var animal := CharacterBody3D.new()
	var origin := Vector3(0, 1000, 0)
	patch.position = origin
	animal.position = origin + Vector3(0, 0.5, 1)
	root.add_child(patch)
	root.add_child(animal)
	_rig_box(patch, Vector3(0, -0.5, 0), Vector3(5, 1, 5))
	var edge := _rig_box(patch, Vector3(-0.15, 0.25, 0.16), Vector3(0.25, 0.5, 0.1))
	await physics_frame
	await physics_frame
	var left := origin + Vector3(-0.6, 1.65, 1)
	var right := origin + Vector3(0.6, 1.65, 1)
	var ground := Rig.Space.floor_hit(animal, origin)
	var excluded: Array[RID] = [animal.get_rid()]
	_expect(not ground.is_empty(), "Missing transport floor")
	if not ground.is_empty():
		_expect(Rig._drawbar_lift(animal, left, right, ground, excluded, false) < 0, "Cut ignored terrain in the left trace")
		_expect(Rig._drawbar_lift(animal, left, right, ground, excluded, true) == Rig.TRANSPORT_LIFT, "A low step permanently blocked the approach")
		var barrier := StaticBody3D.new()
		barrier.collision_layer = 2
		barrier.position = origin
		root.add_child(barrier)
		_rig_box(barrier, Vector3(0.12, 0.88, 0.2), Vector3(0.14, 0.18, 0.11))
		await physics_frame
		await physics_frame
		_expect(Rig._drawbar_lift(animal, left, right, ground, excluded, true) < 0, "Lift missed an obstacle on the opposite raised trace")
		barrier.free()
		edge.position.y = 0.75
		await physics_frame
		await physics_frame
		_expect(Rig._drawbar_lift(animal, left, right, ground, excluded, true) < 0, "Tall ledge failed to block transport")
		edge.free()
		await physics_frame
		await physics_frame
		_expect(Rig._drawbar_lift(animal, left, right, ground, excluded, true) == 0.0, "Clear ground did not lower the plow")
	patch.free()
	animal.free()


func _rig_box(parent: StaticBody3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	parent.add_child(shape)
	return shape
