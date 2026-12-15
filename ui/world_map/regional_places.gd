extends RefCounted
## A paused view of this campaign's own settlements and established contacts.
## Keep all IDs, inventories, routes and orders in their existing owners.
const Sites = preload("res://world/tribe/settlement_collection.gd")
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Freight = Sites.SiteTransport
const Surface = preload("res://core/map/surface_map_projection.gd")
const Navigation = preload("res://core/map/navigation_state.gd")
const Text = preload("res://core/localization/ui_text.gd")

static func read(body: Dictionary, campaign: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var origin: String = Sites.origin_id(body)
	var ids: Array = Sites.ids(body)
	if origin not in ids or Sites.selected_id(body) not in ids or ids.size() > Sites.MAX_SETTLEMENTS: return result
	ids.erase(origin)
	ids.push_front(origin)
	for id: String in ids:
		var village: Dictionary = Sites.village(body, id)
		if village.get("id") != id or village.get("body_id") != body.id or village.get("species_id") != campaign.get("player_species_id") or village.get("faction_id") != campaign.get("player_faction_id"): return []
		var here: Dictionary = address(body, village.get("anchor"))
		if here.is_empty(): return []
		var deposits: Array[Dictionary] = []
		for kind: String in ["wood", "food", "stone", "water"]:
			var deposit: Dictionary = village.get("deposits", {}).get(kind, {})
			if int(deposit.get("remaining", 0)) <= 0: continue
			var point: Dictionary = address(body, deposit.position)
			if not point.is_empty(): deposits.append({"kind": kind, "address": point, "remaining": int(deposit.remaining)})
		result.append({"deposits": deposits, "id": id, "manager": id, "kind": "home" if id == origin else "outpost",
			"address": here, "residents": village.members.size(), "stock": village.stock.duplicate(),
			"demand": {"ore": Freight.demand(village, "ore")},
			"smelter": not Freight.Economy.Industry.site(village).is_empty(),
			"smelting": Freight.Economy.Industry.active(village),
			"backhaul": Freight.return_metal(village),
			"active": id == Sites.selected_id(body), "contact": {}, "freight": {}, "courier": {}})
	var job: Dictionary = Freight.job(body)
	if ids.size() == 2 and Freight.active(body) and job.source.settlement_id in ids and job.destination.settlement_id in ids:
		var route: Array[Dictionary] = []
		for node: Dictionary in job.route.nodes:
			var point: Dictionary = address(body, node.place)
			if point.is_empty():
				route.clear()
				break
			route.append(point)
		var status: String = "SITE_FREIGHT_STATUS_" + str(job.status).to_upper()
		if not job.blocked.is_empty(): status = "SITE_FREIGHT_STATUS_BLOCKED"
		elif body[Freight.FIELD].cancel_requested: status = "SITE_FREIGHT_STATUS_RETURNING"
		var shipment := {"status": status, "resource": job.resource_id, "amount": int(job.amount), "route": route,
			"target": job.source.settlement_id if job.returning else job.destination.settlement_id,
			"position": address(body, Freight.member(body).get("position"))}
		for row: Dictionary in result: row.freight = shipment
	var partner: Dictionary = body.get("tribal_neighbor", {})
	if partner.is_empty() or partner.get("village_id") != origin or partner.get("body_id") != body.id or partner.get("species_id") != campaign.get("player_species_id") or partner.get("id") != Neighbor.faction_id(campaign, body.id): return result
	var location: Dictionary = address(body, partner.get("anchor"))
	if location.is_empty(): return result
	var facts: Dictionary = Neighbor.progress(partner)
	var courier: Dictionary = {}
	if facts.trade.active:
		var person: Dictionary = Neighbor.resident(Sites.village(body, origin), partner.barter.carrier)
		courier = address(body, person.get("position"))
	result.append({"id": partner.id, "manager": origin, "kind": "neighbor", "address": location,
		"residents": facts.residents, "stock": partner.stock.duplicate(), "active": false,
		"contact": facts, "freight": {}, "courier": courier})
	return result

static func address(body: Dictionary, point: Variant) -> Dictionary:
	if point is Array and point.size() == 3:
		point = Surface.plane_address(body.id, Sites.Home.vector(point))
	if not point is Dictionary or not Surface.valid(point) or point.body_id != body.id or point.mode != body.surface_mode: return {}
	return point.duplicate(true)

static func title(place: Dictionary) -> String:
	if place.kind == "neighbor": return place.contact.name
	return Text.text("SETTLEMENT_HOME" if place.kind == "home" else "SETTLEMENT_OUTPOST")

static func waypoint(body: Dictionary, place: Dictionary) -> String:
	var data: Dictionary = Navigation.view(body)
	var match_id: String = ""
	for saved: Dictionary in data.get("waypoints", {}).values():
		if saved.address != place.address: continue
		if saved.id == data.get("target", {}).get("id"): return saved.id
		if match_id.is_empty(): match_id = saved.id
	return match_id

static func track(body: Dictionary, place: Dictionary, atlas: RefCounted) -> bool:
	if not atlas.known(place.address): return false
	var id: String = waypoint(body, place)
	if not id.is_empty(): return Navigation.track(body, id, "waypoint", atlas)
	return not Navigation.add(body, place.address, title(place), atlas).is_empty()
