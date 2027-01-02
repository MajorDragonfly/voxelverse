extends "res://tests/settlement_collection_test.gd"
const Freight = preload("res://world/tribe/transport/site_transport_state.gd")
const SAVE: String = "user://site-freight-save.json"
const EXPECTED: String = "user://site-freight-expected.json"
const TribalProgress = preload("res://core/progression/tribal_progression.gd")
var state: Node
var saves: Node

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	state.set_process(false)
	if "--site-freight-restart" in OS.get_cmdline_user_args():
		var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(EXPECTED))
		_expect(saves.load_now(SAVE), "Fresh-process common save failed: " + saves.last_error)
		var body: Dictionary = state.get_current_body_record()
		_expect(_fingerprint(body) == expected.fingerprint, "Restart changed stocks, capacity, identity or partial travel.")
		var b: Dictionary = Freight.village(body, Freight.job(body).destination.settlement_id)
		var previous: int = int(b.stock.flint)
		_finish_far(body)
		_expect(b.stock.flint == previous + 3 and Freight.job(body).status == "delivered", "Fresh process did not deliver once.")
		_expect(Freight.validate(body, state.campaign.data).is_empty(), "Restart broke freight balance.")
		_expect(saves.save_now(SAVE), "Completed native shipment did not save: " + saves.last_error)
		await _done()
		return
	_expect(not saves.create_slot("Inter-site freight fixture", 15838, Home.Cube.MODE).is_empty(), "Could not create native radial save.")
	saves.save_path = SAVE
	state.current_phase = 1
	state.campaign.data.elapsed_seconds = 100.0
	var body: Dictionary = state.get_current_body_record()
	_setup(body, state.campaign.data)
	_starter_loads(body.duplicate(true))
	for endpoint_id: String in Settlements.ids(body):
		var endpoint: Dictionary = Freight.village(body, endpoint_id)
		_seed(endpoint, "wood", 6)
		_seed(endpoint, "stone", 3)
		_expect(Freight.Economy.MedievalTechnology.acquire(endpoint, 2).ok, "Freight endpoint could not acquire Housing")
		_expect(Freight.Economy.MedievalTechnology.acquire_storage(endpoint, 2, true).ok, "Freight endpoint could not acquire Storage")
	_building_loads(body.duplicate(true))
	_blocked_delivery(body.duplicate(true))
	_gateway_progress(body)
	_depot_access(body.duplicate(true))
	var pristine: Dictionary = body.duplicate(true)
	# Seven-resource ledgers in existing slots remain readable without granting flint.
	var legacy: Dictionary = Freight.Ledger.create()
	legacy.schema = 1
	for field: String in ["imports", "exports", "held"]: legacy[field].erase("flint")
	_expect(Freight.Ledger.valid(legacy), "Legacy seven-resource ledger rejected.")
	var decoded_legacy: Dictionary = Atomic.parse_dictionary(Atomic.stringify(legacy))
	_expect(Freight.Ledger.valid(decoded_legacy), "Decoded legacy ledger rejected its numeric schema.")
	var old_counters: Dictionary = legacy.duplicate(true)
	old_counters.imports.wood = 9
	old_counters.exports.wood = 6
	old_counters.held.wood = 2
	var industrial: Dictionary = old_counters.duplicate(true)
	Freight.Ledger.upgrade(industrial, true)
	_expect(Freight.Ledger.valid(industrial) and industrial.imports.wood == 9 and industrial.held.wood == 2 and industrial.exports.wood == 6 and industrial.imports.flint == 0 and industrial.held.ore == 0 and industrial.exports.metal == 0, "Industrial freight migration changed historical counters.")
	Freight.Ledger.upgrade(old_counters)
	_expect(Freight.Ledger.valid(old_counters) and old_counters.imports.wood == 9 and old_counters.exports.wood == 6 and old_counters.held.wood == 2 and old_counters.imports.flint == 0, "Ledger upgrade changed historical goods or granted flint.")
	var future_ledger: Dictionary = legacy.duplicate(true)
	future_ledger.schema = 99
	_expect(Freight.Economy.has_unsupported_contract({"schema": Freight.Economy.SCHEMA, "freight": future_ledger}), "Future ledger version not protected.")
	for endpoint_id: String in Settlements.ids(body):
		Freight.village(body, endpoint_id).economy.freight = legacy.duplicate(true)
	var empty_legacy: String = _fingerprint(body)
	_expect(not _reserve(body, "flint", 1).ok and _fingerprint(body) == empty_legacy, "Empty flint request changed legacy stock/ledger/version.")
	_expect(saves.save_now(), "Legacy seven-resource endpoint ledgers cannot save: " + saves.last_error)
	for kind: String in Freight.Ledger.KINDS:
		body.clear(); body.merge(pristine.duplicate(true)); _clocks(body, 100.0)
		var ids: Array = Settlements.ids(body)
		var a: Dictionary = Freight.village(body, ids[0])
		var b: Dictionary = Freight.village(body, ids[1])
		_seed(a, kind, 4)
		# Successful commands migrate both old endpoint ledgers, without mutating failed ones.
		for endpoint: Dictionary in [a, b]: endpoint.economy.freight = legacy.duplicate(true)
		var result: Dictionary = _reserve(body, kind, 3)
		_expect(result.ok, "Reserve failed for " + kind + ": " + str(result))
		if not result.ok: continue
		_expect(a.economy.freight.schema == 2 and b.economy.freight.schema == 2, "Successful shipment did not upgrade endpoint ledgers.")
		_expect(a.stock[kind] == 1 and b.stock[kind] == 0 and Freight.Economy.reserve(a, kind) == 4 and Freight.Economy.reserve(b, kind) == 3, "Stock/capacity reservation failed for " + kind)
		_expect(Freight.Economy.MedievalTechnology.StorageLedger.totals(a).withdrawals == 3, "Shipment withdrawal was not recorded for " + kind)
		_expect(saves.save_now(), "Reserved native save failed for " + kind + ": " + saves.last_error)
		var reserved: Dictionary = body.duplicate(true)
		_expect(Freight.cancel(body) and a.stock[kind] == 4 and b.stock[kind] == 0, "Reserved cancellation lost goods: " + kind)
		_expect(Freight.Economy.MedievalTechnology.StorageLedger.totals(a) == {"deliveries": 3, "withdrawals": 3}, "Shipment cancellation did not balance the source ledger: " + kind)
		_expect(not Freight.cancel(body), "Cancellation replay accepted.")
		_expect(saves.save_now(), "Cancelled native save failed: " + saves.last_error)
		body.clear(); body.merge(reserved)
		_finish_far(body)
		a = Freight.village(body, ids[0]); b = Freight.village(body, ids[1])
		_expect(a.stock[kind] == 1 and b.stock[kind] == 3, "Arrival did not credit correct village: " + kind)
		_expect(Freight.Economy.MedievalTechnology.StorageLedger.totals(a).withdrawals == 3 and Freight.Economy.MedievalTechnology.StorageLedger.totals(b).deliveries == 3, "Shipment arrival was not recorded at both endpoints: " + kind)
		_expect(not Freight.settle(body), "Arrival replay accepted.")
		_expect(saves.save_now(), "Delivered native save failed for " + kind + ": " + saves.last_error)
	# Shared ARCH-26/27 acceptance: two producing wells at both endpoints.
	body.clear(); body.merge(pristine.duplicate(true)); _clocks(body, 100.0)
	for id: String in Settlements.ids(body):
		var data: Dictionary = Freight.village(body, id)
		_seed(data, "water", 4 if id == Settlements.ids(body)[0] else 0)
		var project: Dictionary = Freight.Economy.station_project(data, "well", Home.offset_place(data.anchor, Vector3(0, 0, -7)))
		Freight.Economy.complete_station(data, project)
		Freight.Economy.tick(data, 10.0)
		_expect(Freight.Economy.remaining(data, "water") == 4, "Two-well fixture lost a producing source.")
	_expect(_reserve(body, "water", 3).ok, "Two-well shipment reservation failed.")
	_expect(saves.save_now(), "Reserved two-well shipment failed the shared save contract: " + saves.last_error)
	_finish_far(body)
	var well_destination: Dictionary = Freight.village(body, Settlements.ids(body)[1])
	_expect(well_destination.stock.water == 3 and Freight.Economy.remaining(well_destination, "water") == 4, "Transport altered workplace sources or duplicated stock.")
	_expect(saves.save_now(), "Delivered two-well shipment failed the shared save contract: " + saves.last_error)
	# Faults and lifecycle cases use three actual units and certified model geometry.
	body.clear(); body.merge(pristine.duplicate(true)); _clocks(body, 100.0)
	_seed(Freight.village(body, Settlements.ids(body)[0]), "wood", 4)
	var unloaded: Dictionary = body.duplicate(true)
	_expect(_reserve(body, "wood", 3).ok, "Lifecycle reservation failed.")
	_expect(Freight.depart(body), "Pickup failed.")
	_expect(Freight.handoff(body, "far"), "Near-to-far at source failed.")
	_clocks(body, 100.25)
	_expect(Freight.advance(body, 100.25), "Far movement failed.")
	_expect(Freight.job(body).elapsed > 0 and Freight.job(body).status == "moving", "One slice skipped the route.")
	var moving: Dictionary = body.duplicate(true)
	var paused: String = _fingerprint(body)
	for i: int in 8: _expect(not Freight.advance(body, 100.25), "Paused clock advanced travel.")
	_expect(_fingerprint(body) == paused, "Pause changed position/stock/reservations.")
	# A missing regional graph suspends, never interprets eviction as arrival.
	body[Freight.FIELD].graph = {}
	_clocks(body, 120)
	Freight.advance(body, 120)
	_expect(Freight.job(body).blocked == "route.network_unavailable" and Freight.job(body).elapsed == moving[Freight.FIELD].job.elapsed, "Evicted network granted travel.")
	_expect(saves.save_now(), "Suspended graph could not save: " + saves.last_error)
	body[Freight.FIELD].graph = moving[Freight.FIELD].graph.duplicate(true)
	var held_elapsed: float = Freight.job(body).elapsed
	_clocks(body, 120.25)
	Freight.advance(body, 120.25)
	_expect(is_equal_approx(Freight.job(body).elapsed, held_elapsed + 0.25), "Reopening awarded blocked time.")
	# Return request is persisted mid-leg, then travels a real reverse route.
	_expect(Freight.cancel(body), "Loaded return was rejected.")
	var home_stock: int = Freight.village(body, Freight.job(body).source.settlement_id).stock.wood
	_expect(home_stock == 1, "Loaded cancellation teleported stock home.")
	_finish_far(body)
	_expect(Freight.job(body).status == "returned" and Freight.village(body, Freight.job(body).source.settlement_id).stock.wood == 4, "Return failed to conserve goods.")
	_expect(saves.save_now(), "Returned native save failed: " + saves.last_error)
	# Mid-segment handoffs retain cursor, position and exactly one carrier.
	body.clear(); body.merge(moving.duplicate(true))
	_clocks(body, 100.25)
	var location: Dictionary = Freight.member(body).position.duplicate(true)
	_expect(Freight.handoff(body, "near") and Freight.member(body).position == location, "Far-to-near moved the carrier.")
	_expect(Freight.handoff(body, "far") and Freight.member(body).position == location, "Near-to-far moved the carrier.")
	_expect(saves.save_now(), "Handoff native save failed: " + saves.last_error)
	# The real return preflight drains both existing village clocks and the load
	# before rebinding the source as near; no wall-clock time is introduced.
	state.campaign.data.elapsed_seconds = 125.0
	saves._body_transfer = {"player": saves._export_player_state()}
	_expect(await saves.prepare_body_target(state.system_seed, state.current_planet_index, state.world_seed, body.id), "Return with active shipment failed: " + saves.last_error)
	body = state.get_current_body_record()
	_expect(Freight.job(body).status == "delivered" and Freight.village(body, Freight.job(body).destination.settlement_id).stock.wood == 3, "Return preflight dropped or duplicated active shipment.")
	_expect(Freight.validate(body, state.campaign.data).is_empty(), "Return invalidated transport balances.")
	_expect(saves.save_now(SAVE), "Returning shipment could not save: " + saves.last_error)
	saves._body_transfer.clear()
	body.clear(); body.merge(moving.duplicate(true)); _clocks(body, 100.25)
	# Changed graph revision blocks; existing route is not a fresh certificate.
	var value: Dictionary = Freight.job(body)
	var edge: Dictionary = body[Freight.FIELD].graph.edges[value.route.legs[int(value.leg)].id]
	edge.revision += 1
	_clocks(body, 101)
	Freight.advance(body, 101)
	_expect(Freight.job(body).blocked == "route.recertification_required", "Revised route remained usable.")
	# Incoming capacity cannot be stolen by gathering or a second shipment.
	body.clear(); body.merge(unloaded.duplicate(true))
	var destination: Dictionary = Freight.village(body, Settlements.ids(body)[1])
	_seed(destination, "wood", 47)
	var full: String = _fingerprint(body)
	_expect(not _reserve(body, "wood", 3).ok and _fingerprint(body) == full, "Full destination accepted or mutated shipment.")
	body.clear(); body.merge(moving.duplicate(true)); _clocks(body, 100.25)
	var repeated: String = _fingerprint(body)
	_expect(not _reserve(body, "wood", 1).ok and _fingerprint(body) == repeated, "Double carrier/reservation accepted.")
	# Late receiving village must catch up before new stock becomes spendable.
	var delayed: Dictionary = body.duplicate(true)
	Freight.handoff(delayed, "near")
	for step in range(8):
		if Freight.job(delayed).status != "moving": break
		var j: Dictionary = Freight.job(delayed)
		Freight.member(delayed).position = j.route.nodes[int(j.leg) + 1].place.duplicate(true)
		Freight.observe(delayed, Freight.member(delayed).position, 102, true, false)
	_expect(Freight.job(delayed).status == "arrived" and Freight.village(delayed, Freight.job(delayed).destination.settlement_id).stock.wood == 0, "Arrival was consumed in past village time.")
	_late_unload(delayed.duplicate(true))
	_clocks(delayed, 102)
	_expect(Freight.settle(delayed), "Caught-up destination did not accept arrived cargo.")
	# Validate corruption before restore; no stock-only or orphan capacity saves.
	for mode: String in ["missing_job", "counter", "held", "carrier", "destination"]:
		var bad: Dictionary = body.duplicate(true)
		match mode:
			"missing_job": bad.erase(Freight.FIELD)
			"counter": Freight.village(bad, Freight.job(bad).source.settlement_id).economy.freight.exports.wood += 1
			"held": Freight.village(bad, Freight.job(bad).destination.settlement_id).economy.freight.held.wood = 0
			"carrier": Freight.member(bad).order = "wood"
			"destination": Freight.job(bad).destination.settlement_id = "missing"
		_expect(not Freight.validate(bad, state.campaign.data).is_empty(), "Accepted corrupt freight: " + mode)
	for contract: String in ["job", "graph", "route", "resource"]:
		var future: Dictionary = body.duplicate(true)
		if contract in ["job", "graph"]: future[Freight.FIELD][contract].schema = 99
		elif contract == "route": future[Freight.FIELD].job.route.schema = 99
		else: future[Freight.FIELD].job.resource_revision = 99
		_expect(Freight.unsupported(future), "Future contract failed protection: " + contract)
	# Restart the new finite resource mid-route through the real common save.
	body.clear(); body.merge(pristine.duplicate(true)); _clocks(body, 100.0)
	_seed(Freight.village(body, Settlements.ids(body)[0]), "flint", 4)
	_expect(_reserve(body, "flint", 3).ok, "Finite flint restart reservation failed.")
	Freight.depart(body); Freight.handoff(body, "far"); _clocks(body, 100.25)
	Freight.advance(body, 100.25)
	_expect(Freight.job(body).status == "moving", "Flint restart fixture did not retain an in-flight load.")
	# Reaching the existing long-term counter cap is a rejected, read-only command.
	var capped: Dictionary = unloaded.duplicate(true)
	var capped_ids: Array = Settlements.ids(capped)
	for id: String in capped_ids: Freight.village(capped, id).economy.freight = Freight.Ledger.create()
	Freight.village(capped, capped_ids[0]).economy.freight.exports.wood = 1000000000
	Freight.village(capped, capped_ids[1]).economy.freight.imports.wood = 1000000000
	var capped_before: String = _fingerprint(capped)
	_expect(not _reserve(capped, "wood", 1).ok and _fingerprint(capped) == capped_before, "Counter limit partially mutated live ledgers.")
	# Real common-writer failure plus the same runtime rollback used by the UI.
	_expect(saves.save_now(SAVE), "Pre-error native save failed: " + saves.last_error)
	var committed: String = FileAccess.get_file_as_string(SAVE)
	var before: Dictionary = body.duplicate(true)
	DirAccess.make_dir_absolute(SAVE + ".tmp")
	_expect(Freight.cancel(body), "Could not stage return for write-failure check.")
	_expect(not saves.save_now() and FileAccess.get_file_as_string(SAVE) == committed, "Failed write replaced committed shipment.")
	body.clear(); body.merge(before)
	DirAccess.remove_absolute(SAVE + ".tmp")
	_expect(saves.load_now(SAVE), "Common save reload failed after write error.")
	body = state.get_current_body_record()
	_expect(_fingerprint(body) == _fingerprint(before), "Reload changed original shipment after write failure.")
	_expect(Atomic.write(EXPECTED, {"fingerprint": _fingerprint(body)}, false) == OK, "Could not write restart expectation.")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--site-freight-restart"])
	_expect(OS.execute(OS.get_executable_path(), args, output, true) == 0 and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Fresh process failed: " + str(output))
	# Future field versions must prevent fallback to the older complete backup.
	var saved: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(SAVE))
	var saved_body: Dictionary = saved.game_state.campaign.bodies[body.id]
	saved_body[Freight.FIELD].schema = 99
	_expect(Atomic.write(SAVE, saved, false) == OK, "Could not stage future schema.")
	_expect(not saves.load_now(SAVE) and not saves.save_now(SAVE), "Future freight schema allowed fallback/overwrite.")
	await _done()

func _setup(body: Dictionary, campaign: Dictionary) -> void:
	var anchor: Dictionary = body.surface_context.spawn.duplicate(true)
	anchor.radius = body.surface_context.radius
	var home: Dictionary = Home.create(body.id, campaign.player_species_id, Vector3.ZERO)
	home.merge({"schema": Home.SCHEMA, "surface_mode": Home.Cube.MODE, "anchor": anchor}, true)
	for m: Dictionary in home.members: m.position = Home.offset_place(anchor, Home.vector(m.position))
	body.home_group = home
	body.tribe = Tribe.create(home, campaign, {"surface_address": anchor}, _sites(anchor))
	var target: Dictionary = Home.offset_place(anchor, Vector3(17, 0, 0))
	body.tribe.members[2].position = target.duplicate(true)
	body.tribe.members[2].destination = target.duplicate(true)
	var result: Dictionary = Settlements.found(body, campaign, body.tribe.members[2].id, target, _sites(target))
	_expect(result.ok, "Native fixture founding failed: " + str(result))
	if not result.ok: return
	body.clear(); body.merge(result.body)
	var origin: Dictionary = Freight.village(body, Settlements.ids(body)[0])
	origin.members[1].position = origin.anchor.duplicate(true)
	origin.members[1].destination = origin.anchor.duplicate(true)
	for id: String in Settlements.ids(body): _certify(Settlements.view(body, id), campaign)

func _late_unload(body: Dictionary) -> void:
	var job := Freight.job(body)
	var source: Dictionary = body.settlements.entries[job.source.settlement_id].simulation
	var target: Dictionary = body.settlements.entries[job.destination.settlement_id].simulation
	source.owner = "near"
	source.cursor = job.cursor
	target.owner = "far"
	var store := Freight.village(body, job.destination.settlement_id)
	var scheduler := preload("res://core/campaign/far_scheduler.gd").new()
	var campaign := {"bodies": {body.id: body}, "elapsed_seconds": float(job.cursor) - 0.01}
	scheduler.rebuild(campaign)
	for frame in 12:
		scheduler.process(campaign, body.id, 1.0)
		if target.cursor >= campaign.elapsed_seconds: break
	_expect(target.cursor == campaign.elapsed_seconds and store.stock.wood == 0 and Freight.job(body).status == "arrived", "Cargo was released before the destination reached arrival time.")
	campaign.elapsed_seconds = job.cursor
	scheduler.process(campaign, body.id, 1.0)
	_expect(store.stock.wood == job.amount and not Freight.active(body), "Arrival was not released at the first valid instant.")
	scheduler.process(campaign, body.id, 1.0)
	_expect(store.stock.wood == job.amount and Freight.Ledger.amount(store, "imports", "wood") == job.amount and Freight.Ledger.amount(store, "held", "wood") == 0, "Replayed or retained held goods after settlement.")

func _blocked_delivery(body: Dictionary) -> void:
	var a := Settlements.village(body, Settlements.origin_id(body))
	var b := _other_site(body, a.id)
	_seed(a, "wood", 4)
	_expect(_reserve(body, "wood", 3).ok and Freight.depart(body), "Detour pickup failed.")
	var old := Freight.job(body)
	var gate: Dictionary = old.route.nodes[1].place
	var carrier := Freight.member(body)
	var via: Dictionary = Home.offset_place(gate, Vector3(1, 0, 1))
	_expect(not Freight.detour(body, [via]), "Rewrote a clear route.")
	carrier.position = gate.duplicate(true)
	Freight.observe(body, gate, old.cursor, true, false)
	Freight.observe(body, gate, old.cursor, false, true)
	var blocked := Freight.job(body)
	_expect(blocked.leg == 1 and blocked.blocked == "route.blocked", "Missing physical obstruction.")
	var before := _fingerprint(body)
	var too_long := []
	too_long.resize(Freight.Routes.MAX_LEGS)
	too_long.fill(via)
	_expect(not Freight.detour(body, []) and not Freight.detour(body, too_long) and not Freight.detour(body, [{}]) and before == _fingerprint(body),
		"Invalid path changed the held shipment.")
	var far := body.duplicate(true)
	_expect(Freight.handoff(far, "far") and not Freight.detour(far, [via]), "Near repair edited a far shipment.")
	var remote := body.duplicate(true)
	Freight.member(remote).position = b.anchor
	_expect(not Freight.detour(remote, [via]), "Repair moved a carrier between gates.")
	_expect(Freight.detour(body, [via]), "New safe path not accepted.")
	var next := Freight.job(body)
	_expect(next.leg == 1 and next.epoch == blocked.epoch + 1 and next.cursor == blocked.cursor and next.blocked == ""
		and next.route.nodes[1] == blocked.route.nodes[1] and next.route.nodes[2].place == via
		and next.source == old.source and next.destination == old.destination, "Detour skipped a gate or changed endpoints.")
	_expect(next.id == old.id and next.carrier_id == carrier.id and next.reservation_id == old.reservation_id
		and carrier.position == gate and a.stock.wood == 1 and b.stock.wood == 0
		and Freight.Ledger.amount(b, "held", "wood") == 3, "Detour changed freight or paid early.")
	_expect(Freight.validate(body, state.campaign.data).is_empty(), "Invalid repaired shipment.")
	var back := body.duplicate(true)
	_expect(Freight.cancel(back) and Freight.job(back).returning, "Cannot cancel at repaired gate.")
	Freight.observe(back, gate, old.cursor, false, true)
	_expect(Freight.detour(back, [Home.offset_place(gate, Vector3(-1, 0, 1))]), "Cannot repair return path.")
	_finish_far(back)
	_expect(Freight.job(back).status == "returned" and Freight.village(back, a.id).stock.wood == 4
		and Freight.village(back, b.id).stock.wood == 0, "Cancellation credited the wrong site.")
	_clocks(body, old.cursor)
	_finish_far(body)
	_expect(Freight.job(body).status == "delivered" and b.stock.wood == 3 and a.stock.wood == 1
		and Freight.Ledger.amount(b, "held", "wood") == 0, "Detour did not deliver exactly once.")
	_clocks(body, old.cursor)

func _building_loads(body: Dictionary) -> void:
	var a := Settlements.village(body, Settlements.origin_id(body))
	var b := _other_site(body, a.id)
	_seed(a, "food", a.members.size() + 2)
	_seed(a, "wood", 14)
	_seed(a, "stone", 11)
	_seed(b, "water", 2)
	_expect(Freight.load_offer(body, a.id, b.id, 2) == {"kind": "food", "amount": 2}, "Food must precede materials.")
	_seed(b, "food", 1)
	_expect(Freight.load_offer(body, a.id, b.id, 2).is_empty(), "Taught industry without an example.")
	for kind: String in ["mine", "smelter"]:
		var project := Freight.Economy.station_project(a, kind, Home.offset_place(a.anchor, Vector3(6, 0, -4)))
		Freight.Economy.complete_station(a, project)
	_foundry_loads(body.duplicate(true))
	_expect(Freight.load_offer(body, a.id, b.id, 1).is_empty(), "Industrial load before medieval age.")
	_expect(Freight.load_offer(body, a.id, a.id, 2).is_empty(), "Same-site materials.")
	var before := Atomic.stringify(body)
	var plan := Freight.load_offer(body, a.id, b.id, 2)
	_expect(plan.get("wood") == 12 and plan.get("stone") == 10 and plan.get("kind") == "wood" and plan.get("amount") == 4, "Expected two station prices and one bounded load.")
	_expect(Atomic.stringify(body) == before, "A suggestion must never reserve or move anything.")
	_expect(_reserve(body, "wood", 4).ok, "Could not start the first timber load.")
	_expect(Freight.load_offer(body, a.id, b.id, 2).is_empty(), "Suggested a second active order.")
	_finish_far(body)
	_expect(Freight.load_offer(body, a.id, b.id, 2).get("wood") == 8, "Did not count delivered wood.")
	_seed(b, "wood", 7)
	b.members[0].cargo = "wood"
	plan = Freight.load_offer(body, a.id, b.id, 2)
	_expect(plan.get("kind") == "stone" and plan.get("wood") == 0, "Sent duplicate wood already being carried.")
	b.members[0].cargo = ""
	_expect(Freight.load_offer(body, a.id, b.id, 2).get("amount") == 1, "Overfilled a partial timber load.")
	a.stock.wood = 0
	_seed(b, "stone", 8)
	plan = Freight.load_offer(body, a.id, b.id, 2)
	_expect(plan.get("kind") == "stone" and plan.get("amount") == 2, "Missing wood hid the last two stones.")
	a.stock.stone = 1
	_expect(Freight.load_offer(body, a.id, b.id, 2).get("amount") == 1, "Offered stock not on hand.")
	a.stock.stone = 0
	_expect(Freight.load_offer(body, a.id, b.id, 2).get("amount") == 0, "Empty source should only give a gathering hint.")
	_seed(b, "wood", 1)
	_seed(b, "stone", 2)
	_expect(Freight.load_offer(body, a.id, b.id, 2).is_empty(), "Kept ordering beyond the combined cost.")
	b.stock.wood = 0
	b.stock.stone = 0
	b.project = Freight.Economy.station_project(b, "mine", Home.offset_place(b.anchor, Vector3(5, 0, 3)))
	_expect(Freight.load_offer(body, a.id, b.id, 2).is_empty(), "Ignored the active build.")
	Freight.Economy.complete_station(b, b.project)
	b.project = {}
	plan = Freight.load_offer(body, a.id, b.id, 3)
	_expect(plan.get("projects") == ["smelter"] and plan.get("wood") == 6 and plan.get("stone") == 6, "Counted the mine twice.")
	b.economy.stations["smelter"] = a.economy.stations.smelter.duplicate(true)
	_expect(Freight.load_offer(body, a.id, b.id, 3).is_empty(), "Rebuilding a completed chain.")

func _foundry_loads(body: Dictionary) -> void:
	var a := Settlements.village(body, Settlements.origin_id(body))
	var b := _other_site(body, a.id)
	const Plan = preload("res://ui/tribe/smelter_plan.gd")
	b.tools = 1
	b.stock.wood = 6
	b.stock.stone = 5
	_expect(Plan.partner_step(b, a).get("order") == "stone", "Inter-site foundry bypassed its local stone cost")
	b.stock.stone = 6
	_expect(Plan.partner_step(b, a).get("order") == "smelter" and Plan.next_step(b, 3).order == "mine", "Did not keep both construction choices")
	var stranger := a.duplicate(true)
	stranger.faction_id = "unrelated"
	_expect(Plan.partner_step(b, stranger).is_empty(), "Suggested a foreign mine")
	Freight.Economy.complete_station(b, Freight.Economy.station_project(b, "smelter", Home.offset_place(b.anchor, Vector3(7, 0, 0))))
	_expect(Plan.partner_step(b, a).get("order") == "ore", "No way back to prepare ore")
	a.stock.ore = 12
	var before := Atomic.stringify(body)
	var first := Freight.load_offer(body, a.id, b.id, 3)
	_expect(first.get("kind") == "ore" and first.get("amount") == 4 and first.get("remaining") == 12, "Suggested building a redundant mine instead of supplying the furnace")
	_expect(Freight.load_offer(body, a.id, b.id, 2).get("kind") != "ore", "Early ore logistics")
	_expect(Atomic.stringify(body) == before, "Preview shipped actual materials")
	b.stock.ore = 10
	var last := Freight.load_offer(body, a.id, b.id, 3)
	_expect(last.get("amount") == 2 and last.get("remaining") == 2, "Overfilled the last ore trip")
	b.members[0].cargo = "ore"
	_expect(Freight.load_offer(body, a.id, b.id, 3).get("amount") == 1, "Counted ore in hand twice")
	b.members[0].cargo = ""
	a.stock.ore = 1
	_expect(Freight.load_offer(body, a.id, b.id, 3).get("amount") == 1, "Offered ore still at the mine")
	b.stock.ore = 12
	_expect(Plan.partner_step(b, a).is_empty(), "Sent another load to a full furnace")
	_expect(Freight.load_offer(body, a.id, b.id, 3).is_empty(), "Sent more than one paid load")
	_expect(Freight.Economy.Industry.start(b, b.members[0].id).is_empty(), "Imported stock was not usable")
	_expect(Freight.load_offer(body, a.id, b.id, 3).is_empty(), "Built a redundant mine during a paid batch")
	b.economy.industry.batch = {}
	b.economy.industry.completed_batches = 1
	b.economy.freight = Freight.Ledger.create()
	Freight.Ledger.upgrade(b.economy.freight, true)
	b.economy.freight.imports.ore = 12
	b.stock.metal = 6
	_expect(Plan.partner_step(b, a).get("order") == "metal", "Did not offer a return after smelting imported ore")
	_expect(Freight.load_offer(body, a.id, b.id, 3).is_empty(), "Next ore shipment displaced unreturned metal")
	a.stock.water = 0
	b.stock.water = b.members.size() + 1
	_expect(Freight.load_offer(body, b.id, a.id, 3) == {"kind": "water", "amount": 1}, "Metal displaced emergency water")
	a.stock.water = 1
	var back := Freight.load_offer(body, b.id, a.id, 3)
	_expect(back.get("kind") == "metal" and back.get("amount") == 4 and back.get("remaining") == 6, "Missing first metal return")
	b.economy.freight.exports.metal = 4
	b.stock.metal = 2
	_expect(Freight.load_offer(body, b.id, a.id, 3).get("amount") == 2, "Overshot remaining metal")
	a.stock.metal = 47
	_expect(Freight.load_offer(body, b.id, a.id, 3).get("amount") == 1, "Ignored receiving capacity")
	a.stock.metal = 48
	_expect(Freight.load_offer(body, b.id, a.id, 3).get("amount", 0) == 0, "Sent into a full warehouse")
	a.stock.metal = 0
	a.stock.food = 0
	b.stock.food = b.members.size() + 1
	_expect(Freight.load_offer(body, b.id, a.id, 3) == {"kind": "food", "amount": 1}, "Metal displaced emergency food")

func _starter_loads(body: Dictionary) -> void:
	var a := Settlements.village(body, Settlements.origin_id(body))
	var b := _other_site(body, a.id)
	_seed(a, "food", a.members.size())
	_expect(Freight.supply_offer(body, a.id, b.id).is_empty(), "Suggested giving away the village's last meals.")
	_seed(a, "food", 3)
	_seed(a, "water", 9)
	var before := _fingerprint(body)
	_expect(Freight.supply_offer(body, a.id, b.id) == {"kind": "food", "amount": 3}, "First load ignored local needs.")
	_expect(Freight.supply_offer(body, b.id, a.id).is_empty() and Freight.supply_offer(body, a.id, a.id).is_empty(), "Wrong shipment direction.")
	_expect(before == _fingerprint(body), "Planning changed stock or jobs.")
	_expect(_reserve(body, "food", 3).ok, "Could not reserve starter food.")
	_expect(Freight.supply_offer(body, a.id, b.id).is_empty(), "Offered a second shipment while moving.")
	_finish_far(body)
	_expect(Freight.supply_offer(body, a.id, b.id) == {"kind": "water", "amount": 4}, "Water did not follow food or exceeded capacity.")
	_seed(b, "water", 1)
	_expect(Freight.supply_offer(body, a.id, b.id).is_empty(), "Kept suggesting a load to a stocked village.")
	# Only consider a named, unladen second provider. Never offer the
	# player, a held load, a paused order or an animal handler.
	var player: String = state.campaign.data.player_object_id
	var first: Dictionary = a.members[1]
	first.order = "provision"
	a.members[0].order = "provision"
	_expect(Freight.relief(body, a.id, player).is_empty(), "Player counted as the second provider.")
	var second: Dictionary = first.duplicate(true)
	second.id = "second-provider"
	a.members.append(second)
	_expect(Freight.relief(body, a.id, player) == first.id and not Freight.idle_carrier(body, a.id, first.id, player), "Offer interrupted an active order.")
	first.cargo = "food"
	_expect(Freight.relief(body, a.id, player) == second.id, "Took an occupied provider.")
	second.paused_order = "wood"
	_expect(Freight.relief(body, a.id, player).is_empty(), "Replaced a held order.")
	second.paused_order = ""
	body.domesticated_animals = {"registry": {"animals": {"cow": {"handler_id": second.id}}}}
	_expect(Freight.relief(body, a.id, player).is_empty(), "Reassigned the animal handler.")

func _depot_access(body: Dictionary) -> void:
	var a := Settlements.village(body, Settlements.origin_id(body))
	var b := _other_site(body, a.id)
	var who: Dictionary = a.members[1]
	var player: String = state.campaign.data.player_object_id
	var entry: Dictionary = Home.offset_place(a.anchor, Vector3(1.5, 0, 0))
	who.position = Home.offset_place(a.anchor, Vector3(-1.8, 0, 0))
	_expect(not Freight.available(body, a.id, who.id, player, entry), "Wrong side of depot accepted")
	who.position = Home.offset_place(a.anchor, Vector3(1.8, 0, 0))
	_expect(not Freight.available(body, a.id, who.id, player) and Freight.available(body, a.id, who.id, player, entry), "Navigation access not respected")
	_seed(a, "wood", 1)
	var graph := Freight.graph(body, a.id, b.id, [a.anchor, b.anchor])
	_expect(Freight.reserve(body, state.campaign.data, a.id, b.id, who.id, "wood", 1, graph, entry).code == "route", "Unverified access accepted")

func _gateway_progress(body: Dictionary) -> void:
	body = body.duplicate(true)
	var progress := TribalProgress.new()
	var ids: Array = Settlements.ids(body)
	progress.data.campaign_id = state.campaign.data.id
	progress.data.species_id = state.campaign.data.player_species_id
	progress.data.faction_id = state.campaign.data.player_faction_id
	for id: String in ids:
		progress.data.villages[id] = TribalProgress._supply_entry(Freight.village(body, id))
	progress.data.awards.sustained_supply = {"village_id": ids[0], "village_ids": ids.duplicate()}
	var summary: Dictionary = progress.civilization_progress(body, state.campaign.data)
	_expect(summary.settlements.met and summary.settlements.ready == 2 and not summary.trade.met, "Two supplied Housing settlements were not recognized independently")
	var destination: Dictionary = Freight.village(body, ids[1])
	destination.economy.freight = Freight.Ledger.create()
	destination.economy.freight.schema = 1
	for field: String in ["imports", "exports", "held"]:
		destination.economy.freight[field].erase("flint")
	_expect(Freight.Ledger.valid(destination.economy.freight), "Legacy freight fixture is invalid")
	destination.economy.freight.imports.wood = 29
	summary = progress.civilization_progress(body, state.campaign.data)
	_expect(not summary.trade.met and summary.trade.delivered == 29, "Trade gateway rounded, completed early, or rejected a schema-1 ledger without flint")
	destination.economy.freight.imports.wood = 30
	var restored := TribalProgress.new()
	_expect(restored.import_state(progress.export_state()), "Gateway supply receipts did not survive progression reload")
	summary = restored.civilization_progress(body, state.campaign.data)
	_expect(summary.trade.met and summary.trade.delivered == 30 and summary.settlements.met, "Gateway progress did not survive the saved receipt/counter boundary")

func _seed(data: Dictionary, kind: String, amount: int) -> void:
	if kind == "flint":
		var bank = Freight.Economy.LocalSources
		for dx: int in range(-4, 5):
			for dy: int in range(-4, 5):
				if data.stock.flint >= amount: break
				var source: Dictionary = bank.candidate(data.anchor, dx, dy)
				if source.resource_id != "flint" or not bank.record_valid(data, source): continue
				if not bank.admit(data, source): continue
				if bank.take(bank.get_source(data, source.id)): data.stock.flint += 1
		_expect(data.stock.flint == amount, "Could not withdraw finite source flint.")
	elif kind in ["wood", "stone", "food"]:
		data.deposits[kind].remaining -= amount
		data.stock[kind] += amount
	elif kind in ["water", "fiber"]:
		data.tools = 1
		var station: String = "well" if kind == "water" else "fiberbed"
		data.economy.stations[station] = {"id": Tribe.Ids.scoped("workplace", data.id, station), "position": data.deposits[kind].position.duplicate(true)}
		data.economy.produced[kind] += amount
		data.stock[kind] += amount
	else:
		var recipe: String = Freight.Economy.Batch.Production.MILK if kind == "milk" else Freight.Economy.Batch.Production.EGGS
		var batch: Dictionary = Freight.Economy.Batch.create(data, "freight-test-" + kind, 1, amount, data.anchor, recipe)
		_expect(Freight.Economy.receive_batch(data, batch).is_empty(), "Could not produce batch fixture.")
		var carrier: Dictionary = data.members[0]
		carrier.position = data.anchor.duplicate(true)
		carrier.order = kind
		for i: int in amount:
			_expect(Freight.Economy.collect(data, carrier, kind), "Could not pick up source batch.")
			Work.step(data, carrier, 0, 1, [])
		carrier.order = "wait"

func _reserve(body: Dictionary, kind: String, amount: int) -> Dictionary:
	# Saved dictionaries can be reordered. Always use the actual origin.
	var a := Settlements.village(body, Settlements.origin_id(body))
	var b := _other_site(body, a.id)
	var network: Dictionary = Freight.graph(body, a.id, b.id, [a.anchor, Home.offset_place(a.anchor, Vector3(8, 0, 0)), b.anchor])
	return Freight.reserve(body, state.campaign.data, a.id, b.id, a.members[1].id, kind, amount, network)

func _other_site(body: Dictionary, source_id: String) -> Dictionary:
	for id: String in Settlements.ids(body):
		if id != source_id: return Settlements.village(body, id)
	return {}

func _clocks(body: Dictionary, clock: float) -> void:
	state.campaign.data.elapsed_seconds = clock
	for entry: Dictionary in body.settlements.entries.values(): entry.simulation.cursor = clock

func _finish_far(body: Dictionary) -> void:
	for i: int in 300:
		if not Freight.active(body): return
		_clocks(body, float(state.campaign.data.elapsed_seconds) + 0.25)
		Freight.advance(body, state.campaign.data.elapsed_seconds)
	_expect(false, "Shipment never finished: " + str(Freight.job(body)))

func _done() -> void:
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("SITE_TRANSPORT_PASSED: %d checks; eight resources including finite flint, native save/restart, held capacity, returns, pause, network eviction, owner handoff and future schema." % checks)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
