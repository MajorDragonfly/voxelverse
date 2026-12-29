extends RefCounted
## One local own-species faction and a conserved, finite aid shipment.
const PlowBinding = preload("res://world/tribe/field_plow_binding.gd")
const Path = preload("res://world/tribe/local_path_model.gd")
const EquipmentBinding = preload("res://world/tribe/resident_equipment_binding.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Registry = preload("res://core/campaign/body_registry.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Barter = preload("res://world/tribe/neighbors/neighbor_barter.gd")
const SCHEMA: int = 4
const LEGACY_SCHEMA: int = 2
const COST: Dictionary = {"food": 6, "wood": 4}
const FOOD_RESERVE := 6
const CARRIER_LIMIT := 5
const BUILD_SECONDS: float = 12.0
const NAV_EXTENT: int = 18
const SITE_RADIUS: float = 16.0
const MEMBER_RADIUS: float = 22.0

static func faction_id(campaign: Dictionary, body_id: String) -> String:
	return Ids.scoped("faction", campaign["player_species_id"], body_id + ":neighbor:0")

static func create(campaign: Dictionary, village: Dictionary, center: Variant, places: Array, foundation: Array = []) -> Dictionary:
	var id: String = faction_id(campaign, village["body_id"])
	var people: Array[Dictionary] = []
	for index in range(2):
		people.append({"id": Ids.scoped("object", id, "resident:" + str(index)), "name": "Nachbar " + str(index + 1),
			"position": Home.place(places[index]), "workplace": Home.place(places[index]), "blocked": false, "walk": 0})
	if foundation.is_empty():
		for corner: Vector3 in [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(-1,0,1), Vector3(1,0,1)]:
			foundation.append(Home.offset_place(Home.place(center), corner))
	return {"schema": SCHEMA if center is Dictionary else LEGACY_SCHEMA, "id": id, "species_id": campaign["player_species_id"], "body_id": village["body_id"],
		"village_id": village["id"], "name": "Uferbund", "phase": 1, "technology": {"shelter": 0}, "relation": "neutral",
		"anchor": Home.place(center), "foundation": foundation.duplicate(true), "members": people, "stock": {"food": 0, "wood": 0},
		"aid": {"id": Ids.scoped("agreement", id, "first_shelter"), "status": "offered", "received": {"food": 0, "wood": 0},
			"withdrawn": {"food": 0, "wood": 0}, "returned": {"food": 0, "wood": 0}, "carriers": {}, "shipments": {}, "build_seconds": 0.0, "builders": {}}}

static func in_transit(data: Dictionary, kind: String) -> int:
	var count: int = 0
	for shipment: Dictionary in data["aid"]["shipments"].values():
		count += 1 if shipment["resource"] == kind else 0
	return count

## Compatibility port: an empty code still means success; errors are stable IDs.
static func begin(data: Dictionary, village: Dictionary, selected: Array) -> String:
	var outcome := begin_result(data, village, selected)
	return "" if outcome.ok else str(outcome.code)

static func result(ok: bool, code: String, params: Dictionary = {}) -> Dictionary:
	return {"ok": ok, "code": code, "params": params.duplicate(true)}

static func begin_result(data: Dictionary, village: Dictionary, selected: Array) -> Dictionary:
	if data["aid"]["status"] not in ["offered", "active"]:
		return result(false, "neighbor.aid_finished")
	if selected.size() < 2:
		return result(false, "neighbor.selection_required", {"count": 2})
	var seen := {}
	for id: String in selected:
		if seen.has(id):
			return result(false, "neighbor.selection_required", {"count": 2})
		seen[id] = true
		var member: Dictionary = resident(village, id)
		if Path.bound(village, id) or PlowBinding.bound(village, id) or EquipmentBinding.bound(village, id) or member.is_empty() or not member["cargo"].is_empty() or data["aid"]["shipments"].has(id):
			return result(false, "neighbor.carriers_busy")
	data["aid"]["status"] = "active"
	data["schema"] = SCHEMA if data.anchor is Dictionary else LEGACY_SCHEMA
	for id: String in selected:
		var member: Dictionary = resident(village, id)
		member["order"] = "move"
		member["destination"] = village["anchor"].duplicate()
		member["paused_order"] = ""
		member["work"] = 0.0
		member["stage"] = "outbound"
		data["aid"]["shipments"][id] = {"leg": "collect", "resource": ""}
	return result(true, "neighbor.aid_started", {"count": selected.size()})

static func resident(village: Dictionary, id: String) -> Dictionary:
	for member: Dictionary in village["members"]:
		if member["id"] == id:
			return member
	return {}

static func target(data: Dictionary, village: Dictionary, member: Dictionary) -> Variant:
	if Barter.active(data) and data.barter.carrier == member.id:
		return Barter.target(data, village, member)
	var shipment: Dictionary = data["aid"]["shipments"].get(member["id"], {})
	if shipment.is_empty() or member["order"] == "wait":
		return Vector3.INF
	# A new order cancels only future aid pickups. Real carried goods return home
	# before that order proceeds, including across a save between command and tick.
	if member["order"] != "move" or member["destination"] != village["anchor"]:
		if shipment["resource"].is_empty():
			data["aid"]["shipments"].erase(member["id"])
			return Vector3.INF
		shipment["leg"] = "return"
	if member["stage"] in ["meal", "drink"] and member["cargo"].is_empty():
		return Vector3.INF
	var result: Variant = data["anchor"] if shipment["leg"] == "deliver" else village["anchor"]
	return Home.vector(result) if result is Array else result

## Called only after the shared movement controller reached the selected target.
static func work(data: Dictionary, village: Dictionary, member: Dictionary) -> bool:
	if Barter.active(data) and data.barter.carrier == member.id:
		return Barter.work(data, village, member)
	var aid: Dictionary = data["aid"]
	var shipment: Dictionary = aid["shipments"].get(member["id"], {})
	if shipment.is_empty() or member["order"] == "wait" or (member["stage"] in ["meal", "drink"] and member["cargo"].is_empty()):
		return false
	var point: Variant = data["anchor"] if shipment["leg"] == "deliver" else village["anchor"]
	if Home.distance(member["position"], point) > 2.9:
		return true
	var kind: String = shipment["resource"]
	if not kind.is_empty():
		if member["cargo"] != kind:
			return true
		if shipment["leg"] == "return":
			village["stock"][kind] += 1
			aid["returned"][kind] += 1
			aid["shipments"].erase(member["id"])
		else:
			data["stock"][kind] += 1
			aid["received"][kind] += 1
			aid["carriers"][member["id"]] = int(aid["carriers"].get(member["id"], 0)) + 1
			shipment["resource"] = ""
			shipment["leg"] = "collect"
		member["cargo"] = ""
		member.erase("cargo_source_id")
		member["stage"] = "outbound"
		if _received_all(aid):
			aid["status"] = "building"
		return true
	# Five units per person make a completed ten-unit delivery require real
	# cooperation; another resident can take over if one carrier stays paused.
	if int(aid["carriers"].get(member["id"], 0)) >= CARRIER_LIMIT or aid["status"] != "active":
		aid["shipments"].erase(member["id"])
		member["order"] = "wait"
		return true
	for resource: String in COST:
		if int(aid["received"][resource]) + in_transit(data, resource) >= int(COST[resource]):
			continue
		# Keep a food buffer for the home village. Empty reserves retain the job.
		if int(village["stock"][resource]) <= (FOOD_RESERVE if resource == "food" else 0):
			continue
		village["stock"][resource] -= 1
		aid["withdrawn"][resource] += 1
		shipment["leg"] = "deliver"
		shipment["resource"] = resource
		member["cargo"] = resource
		member["stage"] = "return"
		break
	return true

static func within_workplace(member: Dictionary) -> bool:
	return not member.is_empty() and Home.distance(member["position"], member["workplace"]) <= 0.75

static func build(data: Dictionary, member_id: String, delta: float) -> bool:
	var aid: Dictionary = data["aid"]
	if aid["status"] != "building" or not is_finite(delta) or delta <= 0.0:
		return false
	var builder: Dictionary = resident(data, member_id)
	if not within_workplace(builder):
		return false
	aid["build_seconds"] = minf(BUILD_SECONDS, float(aid["build_seconds"]) + delta * 0.5)
	aid["builders"][member_id] = true
	if float(aid["build_seconds"]) >= BUILD_SECONDS and aid["builders"].size() == 2:
		data["stock"]["wood"] -= 4
		data["technology"]["shelter"] = 1
		data["relation"] = "friendly"
		aid["status"] = "completed"
	return true

## Read-only facts, with copied containers. No language or display text in the model.
static func progress(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return {"met": false, "known": false}
	var aid: Dictionary = data["aid"]
	return {"met": aid["status"] == "completed", "known": true,
		"name": data["name"], "status": aid["status"], "residents": data["members"].size(),
		"received": aid["received"].duplicate(true), "required": COST.duplicate(true),
		"contributors": aid["carriers"].size(),
		"shelter_percent": roundi(float(aid["build_seconds"]) / BUILD_SECONDS * 100),
		"market": market_progress(data), "council": Barter.Council.facts(data.get("barter", {})),
		"trade": {"food": int(data.stock.food), "wood": int(data.stock.wood), "leg": str(data.get("barter", {}).get("leg", "idle")), "exchanges": int(data.get("barter", {}).get("food_home", 0)) + int(data.get("barter", {}).get("market", {}).get("wood_home", 0)),
			"reverse": Barter.reverse(data.get("barter", {})), "active": Barter.active(data)}}

## Snapshot for the home village. Avoid target(), which can cancel a collection
## or turn cargo around. Even a stopped or returning load still belongs to a carrier.
static func delivery(data: Dictionary, village: Dictionary) -> Dictionary:
	if data.is_empty() or data.village_id != village.get("id") or data.aid.status not in ["offered", "active"]:
		return {}
	var aid: Dictionary = data.aid
	var cargo := {"food": 0, "wood": 0}
	var returning := {"food": 0, "wood": 0}
	var carriers: Array[String] = []
	var stopped: Array[String] = []
	var blocked: Array[String] = []
	for id: String in aid.shipments:
		var shipment: Dictionary = aid.shipments[id]
		var member := resident(village, id)
		if member.is_empty(): continue
		var resource: String = shipment.resource
		if not resource.is_empty():
			cargo[resource] += 1
			if shipment.leg == "return":
				returning[resource] += 1
		carriers.append(id)
		if member.order == "wait":
			stopped.append(id)
		elif member.get("blocked", false):
			blocked.append(id)
	# Subtract carried goods once. Returning goods will first replenish the home
	# stock, so they cannot count as deliveries or bypass the protected reserve.
	var missing := {}
	for kind: String in COST:
		var needed := int(COST[kind]) - int(aid.received[kind]) - int(cargo[kind]) + int(returning[kind])
		var reserve := FOOD_RESERVE if kind == "food" else 0
		var available := int(village.stock[kind]) + int(returning[kind])
		missing[kind] = maxi(0, needed + reserve - available) if needed > 0 else 0
	return {"cargo": cargo, "missing": missing, "reserve": FOOD_RESERVE,
		"returning": returning.food + returning.wood, "carriers": carriers,
		"stopped": stopped, "blocked": blocked}

static func market_progress(data: Dictionary) -> Dictionary:
	var trade: Dictionary = data.get("barter", {})
	return {"met": Barter.signed(data), "trips": int(trade.get("food_home", 0)),
		"required": Barter.REQUIRED_TRIPS, "timber": Barter.STALL_WOOD,
		"agreement_id": str(trade.get("market", {}).get("id", ""))}

static func sign_market_result(data: Dictionary, village: Dictionary, campaign: Dictionary, phase: int) -> Dictionary:
	if (phase != 2 and preload("res://core/progression/modern_focus.gd").read(campaign, phase).is_empty()) or village.get("faction_id") != campaign.get("player_faction_id") or village.get("species_id") != campaign.get("player_species_id"):
		return result(false, "neighbor.unavailable")
	if has_unsupported_contract(data) or not validate(data, village, campaign).is_empty():
		return result(false, "neighbor.trade_invalid")
	return Barter.sign_market(data, village)

static func council_result(data: Dictionary, village: Dictionary, campaign: Dictionary, phase: int, selected: Array, action: String, trips: int = 0) -> Dictionary:
	if (phase != 2 and preload("res://core/progression/modern_focus.gd").read(campaign, phase).is_empty()) or village.get("faction_id") != campaign.get("player_faction_id") or village.get("species_id") != campaign.get("player_species_id"):
		return result(false, "neighbor.unavailable")
	if has_unsupported_contract(data) or not validate(data, village, campaign).is_empty(): return result(false, "neighbor.trade_invalid")
	if not Barter.signed(data): return result(false, "neighbor.market_required")
	if Barter.active(data): return result(false, "neighbor.trade_busy")
	if action == "ally":
		if trips != 0 or not Barter.Council.ready(data.barter) or Barter.Council.allied(data.barter): return result(false, "neighbor.council_required")
		data.barter.market.council.allied = true
		return result(true, "neighbor.council_allied")
	if action not in ["food", "wood"]: return result(false, "neighbor.trade_invalid")
	return Barter.send_contract(data, village, selected, action == "wood", trips)

static func begin_trade_result(data: Dictionary, village: Dictionary, selected: Array, buy_wood: bool = false) -> Dictionary:
	if has_unsupported_contract(data): return result(false, "neighbor.trade_invalid")
	return Barter.begin(data, village, selected, buy_wood)

static func cancel_trade_result(data: Dictionary, village: Dictionary) -> Dictionary:
	if has_unsupported_contract(data): return result(false, "neighbor.trade_invalid")
	return Barter.cancel(data, village)

static func has_unsupported_contract(data: Variant) -> bool:
	return data is Dictionary and (Rules.is_newer_version(data.get("schema"), SCHEMA) or (data.get("schema") == 3 and not data.get("anchor") is Dictionary) or Barter.unsupported(data.get("barter")))

## Completed aid records who delivered the goods. The person may have since
## founded the other site on this body. Live shipments always require a local
## resident and are validated separately against their actual cargo.
static func _outpost_helper(campaign: Dictionary, origin: Dictionary, actor: String) -> bool:
	var body := Registry.by_id(campaign, origin.body_id)
	if body.is_empty() or not body.get("settlements") is Dictionary: return false
	var entries: Variant = body.settlements.get("entries")
	if not entries is Dictionary or not entries.has(origin.id): return false
	var site := Ids.scoped("settlement", origin.body_id, "outpost:1")
	if origin.id == site or not entries.get(site) is Dictionary: return false
	var village: Variant = entries[site].get("village")
	if not village is Dictionary or village.get("id") != site or village.get("body_id") != origin.body_id: return false
	if village.get("species_id") != campaign.player_species_id or village.get("faction_id") != campaign.player_faction_id: return false
	if not village.get("members") is Array: return false
	for member: Variant in village.members:
		if member is Dictionary and member.get("id") == actor and member.get("species_id") == campaign.player_species_id and member.get("faction_id") == campaign.player_faction_id: return true
	return false

static func validate(data: Variant, village: Dictionary, campaign: Dictionary) -> String:
	if not data is Dictionary or not Rules.is_integer(data.get("schema"), 1, SCHEMA) or village.is_empty():
		return "Nicht unterstütztes Nachbarlager."
	if village.anchor is Dictionary and int(data.schema) not in [3, SCHEMA]: return "Radiales Nachbarlager benötigt Format 3 oder 4."
	if data.schema == 3 and not village.anchor is Dictionary: return "Radiales Nachbarlager benötigt einen Kugelheimatort."
	if data.has("barter") and data.schema != SCHEMA: return "Handel benötigt Nachbarformat 4."
	var id: String = faction_id(campaign, village["body_id"])
	if data.get("id") != id or data.get("species_id") != campaign["player_species_id"] or data.get("id") == campaign["player_faction_id"] or data.get("body_id") != village["body_id"] or data.get("village_id") != village["id"] or data.get("phase") != 1 or data.get("name") != "Uferbund":
		return "Nachbarfraktion und eigene Spezies stimmen nicht überein."
	if not _point(data.get("anchor"), village["anchor"], SITE_RADIUS) or not data.get("members") is Array or data["members"].size() != 2:
		return "Ungültiger Nachbarort."
	if not data.get("foundation") is Array or data["foundation"].size() != 4:
		return "Ungültige Bodenauflagen."
	var corners: Array[Vector3] = [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(-1,0,1), Vector3(1,0,1)]
	for index in range(4):
		var point: Variant = data["foundation"][index]
		if not _point(point, village["anchor"]) or Home.distance(point, Home.offset_place(data["anchor"], corners[index])) > 0.75:
			return "Nachbarunterkunft ohne passende Bodenauflagen."
	var neighbors: Dictionary = {}
	for index in range(2):
		var member: Variant = data["members"][index]
		if not member is Dictionary or member.get("id") != Ids.scoped("object", id, "resident:" + str(index)) or member.get("name") != "Nachbar " + str(index + 1) or not _point(member.get("position"), village["anchor"]) or not _point(member.get("workplace"), village["anchor"]) or not member.get("blocked") is bool or not Rules.is_integer(member.get("walk"), 0, 1):
			return "Ungültiger Nachbarbewohner."
		neighbors[member["id"]] = true
	var aid: Variant = data.get("aid")
	if not aid is Dictionary or aid.get("id") != Ids.scoped("agreement", id, "first_shelter") or aid.get("status") not in ["offered", "active", "building", "completed"]:
		return "Ungültige Hilfsvereinbarung."
	for key: String in ["received", "withdrawn", "returned", "carriers", "shipments", "builders"]:
		if not aid.get(key) is Dictionary:
			return "Ungültiges Lieferbuch."
	var carrier_limit: int = 6 if int(data["schema"]) >= 2 else 3
	if aid["shipments"].size() > carrier_limit or aid["carriers"].size() > carrier_limit or aid["builders"].size() > 2:
		return "Lieferbuch überschreitet seine Grenze."
	var carried: Dictionary = {"food": 0, "wood": 0}
	for actor: Variant in aid["shipments"]:
		var shipment: Variant = aid["shipments"][actor]
		var member: Dictionary = resident(village, str(actor))
		if member.is_empty() or not shipment is Dictionary or shipment.get("leg") not in ["collect", "deliver", "return"] or shipment.get("resource") not in ["", "food", "wood"] or shipment["resource"] != member["cargo"]:
			return "Hilfsfracht und Bewohner stimmen nicht überein."
		if shipment["resource"].is_empty() != (shipment["leg"] == "collect"):
			return "Ungültiger Transportabschnitt."
		if not shipment["resource"].is_empty():
			carried[shipment["resource"]] += 1
	var total: int = 0
	for actor: Variant in aid["carriers"]:
		if not actor is String or not Rules.is_integer(aid["carriers"][actor], 1, CARRIER_LIMIT):
			return "Ungültiger Mitwirkender."
		if resident(village, actor).is_empty() and (aid.status != "completed" or not _outpost_helper(campaign, village, actor)):
			return "Ungültiger Mitwirkender."
		total += int(aid["carriers"][actor])
	if not data.get("stock") is Dictionary or not data.get("technology") is Dictionary or not _number(aid.get("build_seconds"), 0.0, BUILD_SECONDS):
		return "Ungültiger Nachbarbestand."
	var trade_problem := Barter.validate(data, village)
	if not trade_problem.is_empty(): return trade_problem
	var complete: bool = aid["status"] == "completed"
	var trade: Dictionary = data.get("barter", {})
	var market: Dictionary = trade.get("market", {})
	var exchange := int(trade.get("exchanges", 0)) - int(market.get("exchanges", 0))
	for resource: String in COST:
		if not Rules.is_integer(aid["received"].get(resource), 0, COST[resource]) or not Rules.is_integer(aid["withdrawn"].get(resource), 0, 1000000000) or not Rules.is_integer(aid["returned"].get(resource), 0, 1000000000):
			return "Ungültige Liefermenge."
		var expected_stock: int = int(aid["received"][resource]) - (4 if complete and resource == "wood" else 0) + (exchange - int(market.get("timber", 0)) if resource == "wood" else -exchange)
		if int(aid["withdrawn"][resource]) != int(aid["received"][resource]) + int(aid["returned"][resource]) + int(carried[resource]) or int(aid["received"][resource]) + int(carried[resource]) > int(COST[resource]) or data["stock"].get(resource) != expected_stock:
			return "Hilfswaren wurden vervielfacht oder verloren."
	if total != int(aid["received"]["food"]) + int(aid["received"]["wood"]):
		return "Lieferquittungen passen nicht zum Ziellager."
	for builder: Variant in aid["builders"]:
		if not neighbors.has(builder) or not aid["builders"][builder] is bool or not aid["builders"][builder]:
			return "Ungültige Nachbarbauarbeit."
	if data["technology"].get("shelter") != (1 if complete else 0) or data.get("relation") != ("friendly" if complete else "neutral"):
		return "Beziehung oder Technik ohne erfüllte Hilfe."
	if aid["status"] in ["building", "completed"]:
		if not _received_all(aid) or aid["carriers"].size() < 2:
			return "Unterkunft ohne Gemeinschaftslieferung."
	elif float(aid["build_seconds"]) != 0.0 or not aid["builders"].is_empty():
		return "Bau begann ohne Waren."
	if complete and (float(aid["build_seconds"]) != BUILD_SECONDS or aid["builders"].size() != 2):
		return "Unterkunft ohne fertige Bauarbeit."
	if aid["status"] == "offered" and (total != 0 or not aid["shipments"].is_empty() or int(aid["withdrawn"]["food"]) != 0 or int(aid["withdrawn"]["wood"]) != 0):
		return "Hilfslieferung ohne begonnenen Auftrag."
	return ""

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func _received_all(aid: Dictionary) -> bool:
	return int(aid["received"]["food"]) == 6 and int(aid["received"]["wood"]) == 4

static func _point(value: Variant, anchor: Variant, limit: float = MEMBER_RADIUS) -> bool:
	return Home.local_place(value, anchor, limit)
