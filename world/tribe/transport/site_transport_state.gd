extends RefCounted
## One bounded shipment per body, sharing the campaign's villages and snapshot.
## The regional reducer owns movement; this adapter commits its stock effects.
const Focus = preload("res://core/progression/modern_focus.gd")
const Transport = preload("res://world/tribe/transport/regional_transport.gd")
const Routes = Transport.Routes
const Economy = Routes.Economy
const Home = Routes.Home
const Ledger = Economy.Freight
const Ids = Transport.Ids
const FIELD: String = "site_transport"
const CAPACITY: int = 4
const ACTIVE: Array[String] = ["reserved", "moving", "arrived"]

## Read the committed transition, never a preview or a selected UI chapter.
static func kinds(body: Dictionary, campaign: Dictionary) -> Array[String]:
	if Focus.entry(campaign, "2:3").get("body_id") == body.get("id") and not Focus.read(campaign, 3).is_empty():
		return Ledger.MODERN_KINDS
	return Ledger.KINDS

static func village(body: Dictionary, id: String) -> Dictionary:
	return body.get("settlements", {}).get("entries", {}).get(id, {}).get("village", {})

static func job(body: Dictionary) -> Dictionary:
	return body.get(FIELD, {}).get("job", {})

static func active(body: Dictionary) -> bool:
	return job(body).get("status", "") in ACTIVE

## A starting load for an empty store. Leave one unit per resident at
## home. This only suggests amounts, it never restricts a manual order.
static func supply_offer(body: Dictionary, source: String, destination: String) -> Dictionary:
	if source == destination or active(body): return {}
	var a := village(body, source)
	var b := village(body, destination)
	if a.is_empty() or b.is_empty() or a.faction_id != b.faction_id: return {}
	for kind: String in ["food", "water"]:
		if int(b.stock[kind]) > 0 or Ledger.amount(b, "held", kind) > 0: continue
		var spare: int = int(a.stock[kind]) - a.members.size()
		var amount := mini(spare, mini(CAPACITY, free_space(b, kind)))
		if amount > 0: return {"kind": kind, "amount": amount}
	return {}

## Keep empty stores first. Once both towns have housing, a village with
## a working smelter can help build the same chain in the other one.
## Only loose stock can leave. Count supplies on their way into the
## receiving store once and never promise material tied to a project.
static func load_offer(body: Dictionary, source: String, destination: String, phase: int) -> Dictionary:
	var basic := supply_offer(body, source, destination)
	if not basic.is_empty() or phase not in [2, 3] or source == destination or active(body): return basic
	var a := village(body, source)
	var b := village(body, destination)
	if a.is_empty() or b.is_empty() or a.faction_id != b.faction_id or not b.project.is_empty(): return {}
	if not Economy.MedievalTechnology.unlocked(a) or not Economy.MedievalTechnology.unlocked(b): return {}
	if int(b.stock.food) < 1 or int(b.stock.water) < 1: return {}
	if phase == 3:
		if shared_mine(b, a) and not Economy.Industry.site(a).is_empty():
			var ready := return_metal(a)
			if ready > 0: return _furnace_load(a, b, "metal", ready)
		if shared_mine(a, b) and not Economy.Industry.site(b).is_empty():
			# A supplied furnace does not need a duplicate mine. Draw a new
			# load only after the last payment and any suggested backhaul.
			var needed := demand(b, "ore")
			if needed == 0 or return_metal(b) > 0: return {}
			return _furnace_load(a, b, "ore", needed)
	if not a.economy.stations.has(Economy.Industry.BUILD_KIND): return {}
	var projects: Array[String] = []
	if a.economy.stations.has("mine") and not b.economy.stations.has("mine") and int(b.stock.ore) < Economy.Industry.INPUT_ORE:
		projects.append("mine")
	if not b.economy.stations.has(Economy.Industry.BUILD_KIND): projects.append(Economy.Industry.BUILD_KIND)
	if projects.is_empty(): return {}
	var offer := {"projects": projects, "wood": 0, "stone": 0, "kind": "", "amount": 0}
	for kind: String in ["wood", "stone"]:
		var price := 0
		for project: String in projects: price += int(Economy.COSTS[project][kind])
		var incoming := Economy.carried(b, kind) + Economy.pending(b, kind)
		var missing := maxi(0, price - int(b.stock[kind]) - incoming)
		offer[kind] = missing
		if missing == 0 or offer.amount > 0: continue
		var amount := mini(mini(CAPACITY, missing), mini(int(a.stock[kind]), free_space(b, kind)))
		if amount > 0 or offer.kind == "":
			offer.kind = kind
			offer.amount = amount
	return {} if offer.kind == "" else offer

## This is a planning choice, never permission to move goods. The picker
## and dispatch still require the campaign's committed modern transition.
static func shared_mine(source: Dictionary, target: Dictionary) -> bool:
	if source.is_empty() or target.is_empty() or source.id == target.id: return false
	if source.faction_id != target.faction_id or source.species_id != target.species_id: return false
	if not source.economy.stations.has("mine") or target.economy.stations.has("mine"): return false
	for site: Dictionary in [source, target]:
		if not Economy.MedievalTechnology.unlocked(site, Economy.MedievalTechnology.STORAGE): return false
	return true

static func _furnace_load(a: Dictionary, b: Dictionary, kind: String, remaining: int) -> Dictionary:
	var free := free_space(b, kind)
	var load := mini(mini(int(a.stock[kind]), free), mini(remaining, CAPACITY))
	return {"kind": kind, "amount": load, "remaining": remaining, "full": free == 0}

## A transport plan is derived from committed village state. The physical
## courier still carries one bounded load; saving and loading recomputes the
## remaining amount without introducing a second order owner.
static func demand(data: Dictionary, kind: String) -> int:
	if kind != "ore" or Economy.Industry.site(data).is_empty() or Economy.Industry.active(data): return 0
	return maxi(0, Economy.Industry.INPUT_ORE - Economy.reserve(data, kind) - Economy.pending(data, kind))

## Suggest a backhaul only for metal the settlement could have made from
## incoming ore. Stock is fungible. This is a hint, never a new reservation.
static func return_metal(data: Dictionary) -> int:
	var batches := floori(float(Ledger.amount(data, "imports", "ore")) / Economy.Industry.INPUT_ORE)
	var output := mini(batches * Economy.Industry.OUTPUT_METAL, Economy.Industry.metal_produced(data))
	var remaining := maxi(0, output - Ledger.amount(data, "exports", "metal"))
	return mini(remaining, int(data.get("stock", {}).get("metal", 0)))

static func free_space(data: Dictionary, kind: String) -> int:
	if data.is_empty(): return 0
	return maxi(0, 48 - Economy.reserve(data, kind) - Economy.pending(data, kind))

static func planned_amount(body: Dictionary, source: String, destination: String, kind: String) -> int:
	var a: Dictionary = village(body, source)
	var b: Dictionary = village(body, destination)
	if a.is_empty() or b.is_empty(): return 1
	var available: int = int(a.get("stock", {}).get(kind, 0))
	var free: int = free_space(b, kind)
	var needed: int = return_metal(a) if kind == "metal" else demand(b, kind)
	return maxi(1, mini(CAPACITY, mini(available, mini(free, needed if needed > 0 else 1))))

static func bound(body: Dictionary, id: String) -> bool:
	return active(body) and job(body).carrier_id == id

static func member(body: Dictionary) -> Dictionary:
	var shipment: Dictionary = job(body)
	if shipment.is_empty(): return {}
	for resident: Dictionary in village(body, shipment.source.settlement_id).get("members", []):
		if resident.id == shipment.carrier_id: return resident
	return {}

static func idle_carrier(body: Dictionary, source: String, carrier: String, player: String) -> bool:
	return _eligible(body, source, carrier, player, "wait")

## A separate, explicit reassignment is possible when two people are on
## provisions. An active worker never counts as an idle picker or carrier.
static func relief(body: Dictionary, source: String, player: String) -> String:
	var providers: int = 0
	var available := ""
	for person: Dictionary in village(body, source).get("members", []):
		if person.order != "provision" or person.id == player: continue
		providers += 1
		if not available.is_empty() or person.stage in ["meal", "drink"]: continue
		if person.get("workplace_id", "") != "" or person.get("resource_area_id", "") != "": continue
		if _eligible(body, source, person.id, player, "provision"): available = person.id
	return available if providers >= 2 else ""

static func _eligible(body: Dictionary, source: String, carrier: String, player: String, order: String) -> bool:
	if Economy.Path.bound(village(body, source), carrier) or active(body) or carrier == player or Economy.PlowBinding.bound(village(body, source), carrier) or Economy.EquipmentBinding.bound(village(body, source), carrier): return false
	for animal: Dictionary in body.get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
		if animal.get("handler_id") == carrier or animal.get("pending", {}).get("actor_id") == carrier: return false
	# Carriers are permanent proof of past aid. Only an outstanding shipment
	# or a live trade leg owns the resident beyond the exchange.
	var neighbor: Dictionary = body.get("tribal_neighbor", {})
	if neighbor.get("aid", {}).get("shipments", {}).has(carrier): return false
	var trade: Dictionary = neighbor.get("barter", {})
	if trade.get("carrier") == carrier and trade.get("leg") in ["outbound", "inbound", "return_wood", "return_food"]: return false
	for resident: Dictionary in village(body, source).get("members", []):
		if resident.id == carrier:
			return resident.order == order and resident.paused_order == "" and resident.cargo == "" and resident.construction_id == "" and resident.care_pen_id == ""
	return false

static func available(body: Dictionary, source: String, carrier: String, player: String, loading_point: Dictionary = {}) -> bool:
	if not idle_carrier(body, source, carrier, player): return false
	var data := village(body, source)
	var anchor: Dictionary = data.anchor
	for resident: Dictionary in data.members:
		if resident.id != carrier: continue
		if Home.distance(resident.position, anchor) <= 1.0: return true
		# The store itself can obstruct a path sample after a rebuild.
		# Accept only its certified approach, not the whole surrounding area.
		return not loading_point.is_empty() and Home.distance(loading_point, anchor) <= 1.8 and Home.distance(resident.position, loading_point) <= 0.55
	return false

## The caller certifies each segment using loaded navigation before this call.
static func graph(body: Dictionary, source: String, destination: String, path: Array) -> Dictionary:
	if path.size() < 2 or path.size() > Routes.MAX_LEGS + 1: return {}
	var faction: String = village(body, source).faction_id
	var nodes: Array = []
	for i: int in path.size():
		nodes.append({"id": "site_gate_%d" % i, "region_id": Ids.scoped("region", body.id, "site-corridor"), "settlement_id": source if i == 0 else (destination if i == path.size() - 1 else ""), "faction_id": faction, "place": path[i].duplicate(true)})
	return _corridor(body, nodes)

static func _corridor(body: Dictionary, nodes: Array) -> Dictionary:
	var result: Dictionary = {"schema": 1, "id": Ids.scoped("routes", body.id, "sites"), "body_id": body.id, "nodes": {}, "edges": {}}
	for i: int in nodes.size():
		var id: String = nodes[i].id
		result.nodes[id] = nodes[i]
		if i == 0: continue
		var previous: String = nodes[i - 1].id
		var seconds: float = maxf(0.01, Home.distance(nodes[i - 1].place, nodes[i].place) / 2.28)
		for reverse: bool in [false, true]:
			var edge_id: String = "site_edge_%d_%s" % [i, "back" if reverse else "out"]
			result.edges[edge_id] = {"id": edge_id, "from": id if reverse else previous, "to": previous if reverse else id, "mode": "foot", "seconds": seconds, "capacity": CAPACITY, "revision": 1, "blocked": false}
	return result if Routes.validate(result).is_empty() else {}

## Only a live, blocked courier at the last observed gate can take a newly
## sampled path. Keep the visited gates for cancellation and preserve both
## terminal identities, even if the remaining path changes length.
static func detour(body: Dictionary, via: Array) -> bool:
	var value := job(body)
	if value.get("status") != "moving" or value.owner != "near" or not value.at_gateway or value.blocked != "route.blocked": return false
	var index := int(value.leg)
	if via.is_empty() or index + via.size() + 1 > Routes.MAX_LEGS: return false
	var start: Dictionary = value.route.nodes[index]
	var target: Dictionary = value.route.nodes.back()
	if Home.distance(member(body).position, start.place) > 1.0: return false
	var nodes: Array = value.route.nodes.slice(0, index + 1, 1, true)
	var changed_path: bool = index + via.size() + 2 != value.route.nodes.size()
	var used := {target.id: true}
	for gate: Dictionary in nodes: used[gate.id] = true
	var serial := 0
	for place: Variant in via:
		while used.has("site_via_%d" % serial): serial += 1
		var step := {"id": "site_via_%d" % serial, "region_id": start.region_id, "settlement_id": "", "faction_id": value.faction_id, "place": place}
		if not Routes.node_valid(step, body.id) or place.radius != target.place.radius: return false
		if not changed_path and Home.distance(place, value.route.nodes[nodes.size()].place) > 0.1: changed_path = true
		nodes.append(step.duplicate(true))
		serial += 1
	if not changed_path: return false
	nodes.append(target.duplicate(true))
	var network := _corridor(body, nodes)
	if network.is_empty(): return false
	var plan: Dictionary = Routes.plan(network, nodes.front().id, target.id, int(value.amount))
	if not plan.ok: return false
	var changed := value.duplicate(true)
	changed.route = plan.route
	changed.blocked = ""
	changed.epoch += 1
	if not Transport.validate(changed).is_empty(): return false
	body[FIELD].graph = network
	body[FIELD].job = changed
	return true

static func reserve(body: Dictionary, campaign: Dictionary, source: String, destination: String, carrier: String, kind: String, amount: int, network: Dictionary, loading_point: Dictionary = {}) -> Dictionary:
	if not available(body, source, carrier, campaign.player_object_id, loading_point): return {"ok": false, "code": "carrier"}
	var a: Dictionary = village(body, source)
	var b: Dictionary = village(body, destination)
	if a.is_empty() or b.is_empty() or a.id == b.id or a.faction_id != b.faction_id or kind not in kinds(body, campaign) or amount < 1 or amount > CAPACITY: return {"ok": false, "code": "request"}
	for endpoint: Dictionary in [a, b]:
		if not endpoint.stock.has(kind): return {"ok": false, "code": "request"}
		if endpoint.economy.has("freight") and not Ledger.valid(endpoint.economy.freight): return {"ok": false, "code": "ledger"}
	if int(a.stock.get(kind, 0)) < amount: return {"ok": false, "code": "stock"}
	if free_space(b, kind) < amount: return {"ok": false, "code": "capacity"}
	var plan: Dictionary = Routes.plan(network, "site_gate_0", "site_gate_%d" % (network.get("nodes", {}).size() - 1), amount)
	if not plan.ok: return {"ok": false, "code": "route"}
	if not loading_point.is_empty() and (plan.route.nodes.size() < 3 or plan.route.nodes[1].place != loading_point): return {"ok": false, "code": "route"}
	if plan.route.nodes.front().place != a.anchor or plan.route.nodes.back().place != b.anchor or plan.route.nodes.front().settlement_id != source or plan.route.nodes.back().settlement_id != destination: return {"ok": false, "code": "route"}
	var sequence: int = int(body.get(FIELD, {}).get("sequence", 0)) + 1
	if sequence > 1000000000: return {"ok": false, "code": "limit"}
	var identity: String = Ids.scoped("site_transport", body.id, str(sequence))
	var proposal: Dictionary = Transport.create(identity, a.faction_id, carrier, Ids.scoped("reservation", identity, "stock"), kind, amount, plan.route, campaign.elapsed_seconds)
	if not proposal.ok: return proposal
	if Ledger.amount(a, "exports", kind) + amount > 1000000000 or Ledger.amount(b, "imports", kind) + amount > 1000000000: return {"ok": false, "code": "limit"}
	for data: Dictionary in [a, b]:
		if not data.economy.has("freight"): data.economy.freight = Ledger.create()
		Ledger.upgrade(data.economy.freight, kind in Ledger.INDUSTRIAL)
	# Escrow removes spendable stock; source capacity is held for a possible
	# return, destination capacity for arrival. Neither is a second goods copy.
	var source_stock: Dictionary = a.stock.duplicate()
	a.stock[kind] -= amount
	Economy.MedievalTechnology.StorageLedger.observe(a, source_stock)
	a.economy.freight.exports[kind] += amount
	a.economy.freight.held[kind] += amount
	b.economy.freight.held[kind] += amount
	body[FIELD] = {"schema": 1, "body_id": body.id, "sequence": sequence, "graph": network.duplicate(true), "job": proposal.data, "cancel_requested": false}
	return {"ok": true, "code": ""}

static func _apply(body: Dictionary, proposal: Dictionary) -> bool:
	var accepted: Dictionary = Transport.admit(job(body), proposal)
	if not accepted.ok: return false
	body[FIELD].job = accepted.data
	return true

static func depart(body: Dictionary) -> bool:
	var value: Dictionary = job(body)
	return _apply(body, Transport.depart(value, int(value.epoch), float(value.cursor)))

static func cancel(body: Dictionary) -> bool:
	if not active(body): return false
	body[FIELD].cancel_requested = true
	if job(body).status == "reserved": return _finish(body, "cancel")
	_turn_back(body)
	return true

static func _turn_back(body: Dictionary) -> void:
	var value: Dictionary = job(body)
	if not body[FIELD].cancel_requested or value.returning or not value.at_gateway: return
	var route: Dictionary = Routes.plan(body[FIELD].graph, value.route.nodes[int(value.leg)].id, value.source.id, int(value.amount))
	if route.ok: _apply(body, Transport.return_to_source(value, int(value.epoch), float(value.cursor), route.route))

static func _finish(body: Dictionary, action: String) -> bool:
	var value: Dictionary = job(body)
	var proposal: Dictionary = Transport.finish(value, int(value.epoch), float(value.cursor), action)
	if not proposal.ok: return false
	var a: Dictionary = village(body, value.source.settlement_id)
	var b: Dictionary = village(body, value.destination.settlement_id)
	var returning: bool = action == "cancel" or value.returning
	var target: Dictionary = a if returning else b
	var kind: String = value.resource_id
	var amount: int = int(value.amount)
	if not _apply(body, proposal): return false
	a.economy.freight.held[kind] -= amount
	b.economy.freight.held[kind] -= amount
	var target_stock: Dictionary = target.stock.duplicate()
	target.stock[kind] += amount
	Economy.MedievalTechnology.StorageLedger.observe(target, target_stock)
	if returning: a.economy.freight.exports[kind] -= amount
	else: b.economy.freight.imports[kind] += amount
	member(body).blocked = false
	return true

static func settle(body: Dictionary) -> bool:
	if not active(body): return false
	_turn_back(body)
	var value: Dictionary = job(body)
	if value.status != "arrived" or (body[FIELD].cancel_requested and not value.returning): return false
	var target: String = value.source.settlement_id if value.returning else value.destination.settlement_id
	# Do not let a lagging village consume a newly arrived load retroactively.
	if float(body.settlements.entries[target].simulation.get("cursor", 0)) + 0.000001 < float(value.cursor): return false
	return _finish(body, "deliver")

## Physical observations can hand off within a certified straight segment.
## Projection is bounded to the corridor; time never supplies near arrival.
static func handoff(body: Dictionary, owner: String) -> bool:
	var value: Dictionary = job(body)
	if value.owner == owner: return true
	if value.at_gateway: return _apply(body, Transport.handoff(value, int(value.epoch), owner, float(value.cursor)))
	var changed: Dictionary = value.duplicate(true)
	if owner == "far":
		var a: Dictionary = value.route.nodes[int(value.leg)].place
		var b: Dictionary = value.route.nodes[int(value.leg) + 1].place
		var position: Dictionary = member(body).position
		var length: float = Home.distance(a, b)
		var start: float = Home.distance(a, position)
		var end: float = Home.distance(b, position)
		var fraction: float = clampf((start * start + length * length - end * end) / maxf(0.000001, 2 * length * length), 0.0, 0.999999)
		if start * start - pow(fraction * length, 2) > 0.36: return false
		changed.elapsed = fraction * float(value.route.legs[int(value.leg)].seconds)
		changed.at_gateway = changed.elapsed == 0
	if owner == "near": changed.elapsed = 0.0
	changed.owner = owner
	changed.epoch += 1
	if not Transport.validate(changed).is_empty(): return false
	body[FIELD].job = changed
	return true

static func observe(body: Dictionary, place: Dictionary, clock: float, arrived: bool, blocked: bool) -> bool:
	if not active(body): return false
	var value: Dictionary = job(body)
	if value.status == "reserved": depart(body); value = job(body)
	if value.status != "moving" or not handoff(body, "near"): return settle(body)
	value = job(body)
	var network: Dictionary = body[FIELD].graph
	var edge: Dictionary = network.get("edges", {}).get(value.route.legs[int(value.leg)].id, {})
	if not edge.is_empty(): edge.blocked = blocked
	# Only pass a target observation after the physical host reports arrival.
	# RegionalTransport's generic one-metre threshold must not skip waypoints.
	if arrived or blocked:
		_apply(body, Transport.observe_near(value, int(value.epoch), clock, place, network))
	else:
		value.cursor = clock
		value.at_gateway = Home.distance(place, value.route.nodes[int(value.leg)].place) <= 0.05
		value.blocked = ""
		if value.at_gateway: value.elapsed = 0.0
	_turn_back(body)
	settle(body)
	return true

static func advance(body: Dictionary, clock: float) -> bool:
	if not active(body): return false
	var value: Dictionary = job(body)
	var limit: float = clock
	for id: String in [value.source.settlement_id, value.destination.settlement_id]:
		limit = minf(limit, float(body.settlements.entries[id].simulation.get("cursor", 0)))
	if limit <= float(value.cursor) + 0.000001: return settle(body)
	if not handoff(body, "far"): return false
	if value.status == "reserved": depart(body)
	_turn_back(body)
	value = job(body)
	if value.status == "moving":
		if not _apply(body, Transport.advance_far(value, int(value.epoch), limit, body[FIELD].graph)): return false
		value = job(body)
		var a: Dictionary = value.route.nodes[int(value.leg)].place
		var position: Dictionary = a
		if value.status == "moving" and value.elapsed > 0:
			var b: Dictionary = value.route.nodes[int(value.leg) + 1].place
			var first: Array = Home.Cube.cartesian(a, a.radius)
			var last: Array = Home.Cube.cartesian(b, b.radius)
			var t: float = float(value.elapsed) / float(value.route.legs[int(value.leg)].seconds)
			position = Home.Cube.from_cartesian(a.body_id, [lerpf(first[0], last[0], t), lerpf(first[1], last[1], t), lerpf(first[2], last[2], t)], a.radius)
			position.radius = a.radius
		member(body).position = position.duplicate(true)
		member(body).blocked = not value.blocked.is_empty()
	settle(body)
	return true

static func validate(body: Dictionary, campaign: Dictionary) -> String:
	var data: Variant = body.get(FIELD, {})
	if not data is Dictionary: return "site_transport.fields"
	var collection: Variant = body.get("settlements", {})
	if not collection is Dictionary or not collection.get("entries", {}) is Dictionary: return "site_transport.settlements"
	var entries: Dictionary = collection.get("entries", {})
	var allowed := kinds(body, campaign)
	if not data.is_empty():
		if not Routes.fields(data, ["schema", "body_id", "sequence", "graph", "job", "cancel_requested"]) or not Economy.integer(data.schema, 1, 1): return "site_transport.schema"
		if data.body_id != body.id or not Economy.integer(data.sequence, 1, 1000000000) or not data.cancel_requested is bool: return "site_transport.identity"
		if not Transport.validate(data.job).is_empty(): return "site_transport.job"
		if data.job.resource_id not in allowed: return "site_transport.resource"
		if data.job.id != Ids.scoped("site_transport", body.id, str(int(data.sequence))) or data.job.reservation_id != Ids.scoped("reservation", data.job.id, "stock") or data.job.amount > CAPACITY or data.job.status == "lost": return "site_transport.identity"
		if not data.graph is Dictionary or (not data.graph.is_empty() and not Routes.validate(data.graph).is_empty()): return "site_transport.graph"
		if data.job.cursor > float(campaign.elapsed_seconds) + 0.000001 or data.job.route.body_id != body.id: return "site_transport.clock"
		for endpoint: Dictionary in [data.job.source, data.job.destination]:
			var place: Dictionary = village(body, endpoint.settlement_id)
			if place.is_empty() or place.anchor != endpoint.place or place.faction_id != data.job.faction_id: return "site_transport.endpoint"
		var resident: Dictionary = member(body)
		if resident.is_empty() or resident.id == campaign.player_object_id: return "site_transport.carrier"
		if active(body) and (Economy.PlowBinding.bound(village(body, data.job.source.settlement_id), str(resident.id)) or Economy.EquipmentBinding.bound(village(body, data.job.source.settlement_id), str(resident.id))): return "site_transport.carrier_busy"
		if active(body) and (resident.order != "wait" or resident.cargo != "" or resident.construction_id != "" or resident.care_pen_id != "" or resident.paused_order != ""): return "site_transport.carrier_busy"
	for id: String in entries:
		var place: Dictionary = village(body, id)
		var ledger: Variant = place.economy.get("freight", {})
		if not ledger is Dictionary or (not ledger.is_empty() and not Ledger.valid(ledger)): return "site_transport.ledger"
		if ledger.get("schema") == Ledger.MODERN_SCHEMA:
			if "ore" not in allowed or place.economy.schema < 10: return "site_transport.era"
	for kind: String in Ledger.MODERN_KINDS:
		var balance: int = 0
		for id: String in entries:
			var place: Dictionary = village(body, id)
			balance += Ledger.amount(place, "exports", kind) - Ledger.amount(place, "imports", kind)
			var held: int = int(data.job.amount) if active(body) and data.job.resource_id == kind and id in [data.job.source.settlement_id, data.job.destination.settlement_id] else 0
			if Ledger.amount(place, "held", kind) != held: return "site_transport.reservation"
		var cargo: int = int(data.job.amount) if active(body) and data.job.resource_id == kind else 0
		if balance != cargo: return "site_transport.balance"
	return ""

static func unsupported(body: Dictionary) -> bool:
	var data: Variant = body.get(FIELD)
	if not data is Dictionary: return false
	if data.get("schema") != 1: return true
	var shipment: Variant = data.get("job")
	if shipment is Dictionary:
		if shipment.get("resource_revision") != Transport.Resources.REVISION: return true
		if shipment.get("route") is Dictionary and shipment.route.get("schema") != 1: return true
	for key: String in ["job", "graph"]:
		var value: Variant = data.get(key)
		if value is Dictionary and not value.is_empty() and value.get("schema") != 1: return true
	return false
