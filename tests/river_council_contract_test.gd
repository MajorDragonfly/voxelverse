extends "res://tests/neighbor_barter_contract_test.gd"
const Council = Neighbor.Barter.Council
const Neighbors = preload("res://world/tribe/neighbors/neighbor_runtime.gd")
const SaveSections = preload("res://core/persistence/save_participants.gd")

func _run() -> void:
	_counter_inventory()
	await _trader_clearance()
	var fixture := _friendly()
	var campaign: Dictionary = fixture.campaign
	var village: Dictionary = fixture.village
	var data: Dictionary = fixture.data
	var carrier: Dictionary = village.members[2]
	carrier.position = village.anchor.duplicate()
	carrier.order = "wait"
	var id: String = carrier.id
	_expect(not Neighbor.council_result(data, village, campaign, 2, [id], "food", 1).ok, "No market")
	for i in 3:
		_expect(Neighbor.begin_trade_result(data, village, [id]).ok, "Ordinary exchange unavailable")
		_trip(data, village, campaign, carrier)
	_expect(Neighbor.sign_market_result(data, village, campaign, 2).ok, "Expected signed market")
	var signed := data.duplicate(true)
	var local := village.duplicate(true)
	_expect(not Neighbor.progress(data).council.food and not Council.ready(data.barter) and data == signed, "Earlier trades awarded seals or mutated pact")
	for request: Array in [["food", 0], ["food", -1], ["food", 3], ["wood", 1], ["ally", 0], ["other", 1]]:
		_expect(not Neighbor.council_result(data, village, campaign, 2, [id], request[0], request[1]).ok and data == signed and village == local, "Invalid request mutated inventory " + str(request))
	for phase in [0, 1, 3]:
		_expect(not Neighbor.council_result(data, village, campaign, phase, [id], "food", 1).ok and data == signed, "Wrong phase")
	var foreign := campaign.duplicate(true)
	foreign.player_faction_id = "foreign"
	_expect(not Neighbor.council_result(data, village, foreign, 2, [id], "food", 1).ok, "Foreign council")
	for selection: Array in [[], ["unknown"], [id, id]]:
		_expect(not Neighbor.council_result(data, village, campaign, 2, selection, "food", 1).ok and data == signed and village == local, "Invalid courier")
	var scarce := village.duplicate(true)
	scarce.stock.wood = 1
	_expect(Council.available(data, scarce, false) == 0, "Home reserve")
	scarce.stock.wood = 4
	scarce.stock.food = 46
	scarce.economy.incoming.append({"schema": 2, "resource_id": "food", "remaining": 1})
	_expect(Council.available(data, scarce, false) == 1, "Incoming goods must count against storage")
	_expect(not Neighbor.council_result(data, scarce, campaign, 2, [id], "food", 2).ok, "Storage overbooked")
	_expect(Neighbor.council_result(data, village, campaign, 2, [id], "food", 2).ok, "Cannot start order")
	_expect(data.barter.market.schema == 2 and carrier.cargo == "wood" and int(village.stock.wood) == int(local.stock.wood) - 1, "Charged more than current load")
	_expect(not Neighbor.council_result(data, village, campaign, 2, [id], "food", 1).ok, "Second departure")
	_corruptions(data, village, campaign)
	_interruptions(data, village, campaign, id)
	_trip(data, village, campaign, carrier)
	_expect(Council.facts(data.barter).done == 1 and not Council.ready(data.barter) and carrier.cargo == "wood", "Did not continue after first receipt")
	_trip(data, village, campaign, carrier)
	_expect(Council.facts(data.barter).food and not Council.ready(data.barter) and not Neighbor.Barter.active(data), "First seal")
	_expect(Neighbor.council_result(data, village, campaign, 2, [id], "wood", 2).ok, "Reverse order")
	_trip(data, village, campaign, carrier)
	_trip(data, village, campaign, carrier)
	_expect(Council.ready(data.barter) and village.stock == local.stock and data.stock == signed.stock, "Reciprocal seals or inventory")
	_expect(Neighbor.council_result(data, village, campaign, 2, [], "ally").ok, "Alliance unavailable")
	var allied := data.duplicate(true)
	_expect(not Neighbor.council_result(data, village, campaign, 2, [], "ally").ok and data == allied, "Duplicate alliance")
	_expect(Council.maximum(data.barter) == 3 and Council.available(data, village, false) == 3, "Alliance did not unlock last unit")
	var recovered: Dictionary = JSON.parse_string(JSON.stringify(data))
	_expect(Neighbor.Barter.signed(recovered) and Council.allied(recovered.barter) and Neighbor.validate(recovered, village, campaign).is_empty(), "JSON number conversion broke market")
	_far(recovered, village.duplicate(true), campaign, id)
	_expect(Neighbor.begin_trade_result(data, village, [id]).ok, "Manual barter locked after alliance")
	_trip(data, village, campaign, carrier)
	_expect(Council.record(data.barter) == Council.record(allied.barter), "Manual trip rewrote the council")
	print(JSON.stringify({"test":"river_council", "checks":checks, "passed":failures.is_empty(), "failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _trader_clearance() -> void:
	var actor := CharacterBody3D.new()
	actor.collision_mask = 1 | 2
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.35
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.68
	actor.add_child(shape)
	var visual := Node3D.new()
	visual.name = "CreatureRuntimeVisual"
	actor.add_child(visual)
	root.add_child(actor)
	actor.position = Vector3(-3, 0, 1.5)
	var beam := StaticBody3D.new()
	var obstruction := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1, 0.2, 0.25)
	obstruction.shape = block
	beam.add_child(obstruction)
	beam.collision_layer = 2
	beam.position = Vector3(-3, 1.75, 0.5)
	root.add_child(beam)
	await physics_frame
	await physics_frame
	var at := actor.global_transform
	var high := PackedVector3Array([Vector3(-3, 0.06, 1.5), Vector3(-3, 0.06, 0.5)])
	var free := PackedVector3Array([high[0], Vector3(-3, 0.06, 2.5)])
	_expect(not actor.test_move(at, Vector3.FORWARD) and not Neighbors._aisle_clear(actor, high, Vector3.ZERO, Basis.IDENTITY, -1.0), "Trader missed obstruction at step height")
	_expect(Neighbors._aisle_clear(actor, free, Vector3.ZERO, Basis.IDENTITY, -1.0), "Trader rejected an open path")
	_expect(not Neighbors._aisle_clear(actor, free, Vector3.ZERO, Basis.IDENTITY, 1.0), "Trader crossed the counter")
	Neighbors._face(actor, actor.position + Vector3.RIGHT, 0.3)
	var facing := visual.rotation.y
	Neighbors._face(actor, actor.position - Vector3.RIGHT, 0.0)
	_expect(facing < -0.5 and is_equal_approx(facing, visual.rotation.y) and actor.global_transform == at, "Greeting moved the body or continued during pause")
	actor.free()
	beam.free()

func _counter_inventory() -> void:
	var market := preload("res://world/tribe/neighbors/river_market.gd").new()
	var host := Node3D.new()
	root.add_child(host)
	market.dress(Vector3.ZERO, Vector3.ZERO)
	market.dress_alliance(Vector3.ZERO)
	var stall := market.open_counter(host, Vector3.ZERO, {"food": 3, "wood": 1})
	market.lanterns(stall, Vector3.ZERO)
	var batch := stall.multimesh
	var lamp := stall.get_child(0)
	var fixed := batch.visible_instance_count - 9
	_expect(fixed > 0 and market._delivery == 0.0, "Opening a market replayed a delivery")
	market.restock({"food": 2, "wood": 2})
	_expect(batch.visible_instance_count == fixed + 10 and market._parts == 3, "Timber delivery lost its stack")
	market.advance(0.1)
	var pending := market._delivery
	market.advance(0.0)
	market.restock({"food": 2, "wood": 2})
	_expect(pending > 0.0 and market._delivery == pending, "Pause or refresh advanced a handover")
	market.restock({"food": 3, "wood": 1})
	_expect(market._parts == 2 and market._slot == fixed + 4, "Reverse trade pointed at the wrong tray")
	market.advance(1.0)
	_expect(market._delivery == 0.0, "Arrival never settled")
	market.restock({"food": 0, "wood": 0})
	_expect(batch.visible_instance_count == fixed and market._delivery == 0.0, "Empty counter kept goods")
	market.restock({"food": 7, "wood": 11})
	_expect(batch.visible_instance_count == batch.instance_count and batch.instance_count == fixed + 20, "Counter exceeded its display limit")
	_expect(host.get_child_count() == 1 and stall.multimesh == batch and stall.get_child(0) == lamp, "Restocking recreated the stall")
	host.free()

func _trip(data: Dictionary, village: Dictionary, campaign: Dictionary, carrier: Dictionary) -> void:
	var count: int = Neighbor.progress(data).trade.exchanges
	carrier.position = data.anchor.duplicate()
	Neighbor.work(data, village, carrier)
	_expect(data.barter.leg == "inbound" and Neighbor.progress(data).trade.exchanges == count, "Credited purchase before arrival")
	_expect(Neighbor.validate(data, village, campaign).is_empty(), "Invalid at pickup")
	carrier.position = village.anchor.duplicate()
	Neighbor.work(data, village, carrier)
	_expect(Neighbor.validate(data, village, campaign).is_empty() and Neighbor.progress(data).trade.exchanges == count + 1, "Invalid home receipt")
	var before := data.duplicate(true)
	Neighbor.work(data, village, carrier)
	_expect(data == before, "Repeated work credited twice")

func _corruptions(data: Dictionary, village: Dictionary, campaign: Dictionary) -> void:
	for field: String in ["id", "food_at", "wood_at", "allied", "order", "schema"]:
		var corrupt := data.duplicate(true)
		corrupt.barter.market.council[field] = {"id":"forged", "food_at":3, "wood_at":1, "allied":true, "order":[], "schema":9}[field]
		_expect(not Neighbor.validate(corrupt, village, campaign).is_empty(), "Forged council " + field)
		if field == "schema":
			_expect(SaveSections.unsupported_body({"tribal_neighbor":corrupt}), "Future council was not protected")
			var before := corrupt.duplicate(true)
			_expect(not Neighbor.council_result(corrupt, village, campaign, 2, [], "ally").ok and corrupt == before, "Future council overwritten")
	for field: String in ["amount", "baseline", "carrier", "reverse", "stop"]:
		var corrupt := data.duplicate(true)
		corrupt.barter.market.council.order[field] = {"amount":3, "baseline":2, "carrier":"foreign", "reverse":true, "stop":1}[field]
		_expect(not Neighbor.validate(corrupt, village, campaign).is_empty(), "Forged order " + field)
	var next := data.duplicate(true)
	next.barter.market.schema = 3
	_expect(SaveSections.unsupported_body({"tribal_neighbor":next}), "Future market was not protected")

func _interruptions(original: Dictionary, home: Dictionary, campaign: Dictionary, id: String) -> void:
	for reason: String in ["outbound", "inbound", "replacement", "reserve", "second", "full"]:
		var data := original.duplicate(true)
		var village := home.duplicate(true)
		var member := Neighbor.resident(village, id)
		if reason == "second": _trip(data, village, campaign, member)
		if reason in ["inbound", "reserve"]:
			member.position = data.anchor.duplicate()
			Neighbor.work(data, village, member)
		if reason == "full":
			village.stock.food = 47
			village.economy.incoming.append({"schema": 2, "resource_id": "food", "remaining": 1})
			member.position = data.anchor.duplicate()
			Neighbor.work(data, village, member)
			_expect(data.barter.leg == "return_wood" and member.cargo == "wood" and Council.facts(data.barter).stopping, "Blocked courier did not take goods home")
		elif reason == "reserve":
			village.stock.wood = 1
		elif reason == "replacement":
			member.destination = data.anchor.duplicate()
			Neighbor.target(data, village, member)
		else:
			_expect(Neighbor.cancel_trade_result(data, village).ok, "Recall " + reason)
		_expect(Neighbor.validate(data, village, campaign).is_empty(), "Cannot save during recall " + reason)
		member.position = village.anchor.duplicate()
		Neighbor.work(data, village, member)
		_expect(Council.order(data.barter).is_empty() and not Council.facts(data.barter).food and not Neighbor.Barter.active(data), "Interrupted order continued " + reason)
		_expect(member.cargo == "" and Neighbor.validate(data, village, campaign).is_empty(), "Stale goods on recall")
		_expect(data.stock.food == (3 if reason in ["outbound", "replacement", "full"] else 2), "Rolled back an exchange or lost outbound cargo")
		if reason == "full": _expect(village.stock.wood == home.stock.wood + 1 and village.stock.food == 47, "Return exceeded capacity or destroyed goods")
		if reason == "replacement": _expect(member.destination == data.anchor and member.order == "move", "Replacement order lost")

func _far(data: Dictionary, village: Dictionary, campaign: Dictionary, id: String) -> void:
	for member: Dictionary in village.members:
		member.order = "wait"
		member.position = village.anchor.duplicate()
	var food: int = village.stock.food
	var wood: int = village.stock.wood
	_expect(Neighbor.council_result(data, village, campaign, 2, [id], "food", 3).ok, "Far contract start")
	var roads: Dictionary = {}
	for place: Variant in [village.anchor, data.anchor]:
		roads[Simulation.key(place)] = [village.anchor.duplicate(), place.duplicate()]
	var body := {"id":village.body_id, "tribe":village, "tribal_neighbor":data, "village_simulation":Simulation.create(village.body_id, 0, roads, [], str(village.members[0].id))}
	for tick in range(110): Simulation.advance(body, 20.0)
	_expect(village.stock.food == food + 3 and village.stock.wood == wood - 3 and data.stock.food == 0 and Council.order(data.barter).is_empty(), "Far settlement lost or repeated a delivery")
	_expect(Neighbor.validate(data, village, campaign).is_empty() and Council.allied(data.barter), "Far settlement corrupted alliance")
