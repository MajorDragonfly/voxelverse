extends "res://tests/local_path_model_test.gd"
## Arrived-work contract fixtures, not genuine native earning evidence.
const Evidence = preload("res://core/progression/tribal_economy_progress.gd")

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	var paid_field: Dictionary = _plow_fixture()
	var data: Dictionary = paid_field.body.tribe
	var build: Dictionary = Plow.command(data, _plow_request(data, data.members[1], "build"), {"near": true, "body": paid_field.body})
	_expect(build.ok, "Paid field preparation rejected")
	_arrived_build(data, data.members[1])
	_expect(data.schema == Tribe.FIELD_SCHEMA and not data[Field.FIELD].plow_receipt.is_empty(), "Fixture did not earn its paid Field2 receipt")
	_exercise_evidence(paid_field)
	var paid_path: Dictionary = _path_fixture()
	data = paid_path.body.tribe
	_expect(_start_path(paid_path).ok, "Paid path preparation rejected")
	_deliver_path(data)
	data.members[1].position = data.project.entrance.duplicate(true)
	Work.step(data, data.members[1], Path.WORK_SECONDS, 1.0, [], NEAR)
	_expect(data.schema == Tribe.SCHEMA and Path.completed(data) == 1 and data.project.is_empty(), "Fixture did not earn its paid Path8 receipt")
	_exercise_evidence(paid_path)
	if failures.is_empty(): print("TRIBAL_ECONOMY_CURRENT_SCHEMA_PASSED")
	await _finish()

func _station(fixture: Dictionary, kind: String, offset: Vector3) -> void:
	var data: Dictionary = fixture.body.tribe
	if data.economy.stations.has(kind): return
	var resident: Dictionary = data.members[0]
	for resource: String in Tribe.Economy.COSTS[kind]:
		_harvest(data, resident, resource, int(Tribe.Economy.COSTS[kind][resource]))
	for resource: String in Tribe.Economy.COSTS[kind]:
		data.stock[resource] -= int(Tribe.Economy.COSTS[kind][resource])
	data.project = Tribe.Economy.station_project(data, kind, Home.offset_place(data.anchor, offset))
	resident.order = kind
	_arrived_build(data, resident)
	resident.order = "wait"

func _cycle(fixture: Dictionary, progress: RefCounted, worker: Dictionary, resource: String) -> void:
	var data: Dictionary = fixture.body.tribe
	var kind: String = "well" if resource == "water" else "fiberbed"
	worker.order = resource
	worker.workplace_id = data.economy.stations[kind].id
	worker.position = Tribe.Economy.source(data, worker, resource).position.duplicate(true)
	var before: Dictionary = Work.snapshot(data, worker)
	Work.step(data, worker, 3.0, 1.0, [])
	_expect(worker.cargo == resource, "Actual evidence pickup failed: " + resource)
	progress.observe(before, data, worker.id, fixture.body, fixture.campaign, 1)
	worker.position = data.anchor.duplicate(true)
	before = Work.snapshot(data, worker)
	Work.step(data, worker, 0.1, 1.0, [])
	progress.observe(before, data, worker.id, fixture.body, fixture.campaign, 1)

func _exercise_evidence(fixture: Dictionary) -> void:
	var data: Dictionary = fixture.body.tribe
	var schema: int = int(data.schema)
	_station(fixture, "well", Vector3(0, 0, -7))
	_station(fixture, "fiberbed", Vector3(-7, 0, 0))
	# Actually empty enough of the finite garden stock before real regrowth.
	_harvest(data, data.members[2], "food", maxi(0, int(data.deposits.food.remaining) - 7))
	Tribe.grow(data, Tribe.GROW_SECONDS)
	Tribe.Economy.tick(data, 40.0)
	_expect(data.grown > 0 and data.economy.produced.water > 0, "Evidence fixture did not actually grow food/water")
	_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Paid current-schema fixture is invalid before evidence")
	var progress := Progress.new()
	data.members[0].profession = "provider"
	data.members[2].profession = "weaver"
	for cycle in range(3):
		_cycle(fixture, progress, data.members[0], "water")
		_cycle(fixture, progress, data.members[2], "fiber")
	_expect(progress.economy_progress(data).professions.met and progress.data.awards.has("working_professions"), "Valid schema %d lost real two-worker/two-profession cycles" % schema)
	# Replenish through the real production/pickup/delivery functions, not stock edits.
	while int(data.stock.water) < 12:
		Tribe.Economy.tick(data, 5.0)
		_cycle(fixture, progress, data.members[0], "water")
	for worker: Dictionary in data.members:
		worker.order = "food"
		worker.erase("workplace_id")
		worker.position = data.anchor.duplicate(true)
		# Real elapsed need decay, then the ordinary arrived drink/meal branches.
		Work.prepare(data, worker, 800.0)
		for need in range(2):
			var before: Dictionary = Work.snapshot(data, worker)
			Work.step(data, worker, 0.25, 1.0, [])
			progress.observe(before, data, worker.id, fixture.body, fixture.campaign, 1)
			Work.prepare(data, worker, 0.25)
	var first: Dictionary = progress.observe_supply(data, fixture.body, fixture.campaign, 1, 179.0)
	_expect(first.changed and not progress.economy_progress(data).supply.met, "Supply did not accrue or completed before 180 seconds for schema %d" % schema)
	var final: Dictionary = progress.observe_supply(data, fixture.body, fixture.campaign, 1, 1.0)
	_expect(final.changed and progress.economy_progress(data).supply.met and progress.data.awards.has("sustained_supply"), "Valid schema %d lost actual meal/drink/supply evidence" % schema)
	var again: Dictionary = progress.observe_supply(data, fixture.body, fixture.campaign, 1, 1.0)
	_expect(again.rewards.is_empty(), "Supply milestone rewarded twice")
	var future: Dictionary = data.duplicate(true)
	future.schema = Tribe.SCHEMA + 1
	var ledger: String = Atomic.stringify(progress.export_state(), "")
	var rejected: Dictionary = progress.observe_supply(future, fixture.body, fixture.campaign, 1, 180.0)
	_expect(not Evidence.supported(future) and not rejected.changed and rejected.rewards.is_empty() and Atomic.stringify(progress.export_state(), "") == ledger, "Future village schema earned supply or mutated evidence")
