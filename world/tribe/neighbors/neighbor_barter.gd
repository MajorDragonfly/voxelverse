extends RefCounted
## A single physical courier exchanges existing wood for existing neighbor food.
## The neighbor remains the owner of this finite ledger and its stock.
const Home = preload("res://world/home_group/home_group_state.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const SCHEMA: int = 1
const ACTIVE: Array[String] = ["outbound", "inbound", "return_wood"]

static func create() -> Dictionary:
	return {"schema": SCHEMA, "wood_sent": 0, "wood_returned": 0, "exchanges": 0, "food_home": 0, "carrier": "", "leg": "idle"}

static func active(data: Dictionary) -> bool:
	var trade: Variant = data.get("barter")
	return trade is Dictionary and trade.get("leg", "") in ACTIVE

static func resident(village: Dictionary, id: String) -> Dictionary:
	for member: Dictionary in village.get("members", []):
		if member.id == id: return member
	return {}

static func result(ok: bool, code: String) -> Dictionary:
	return {"ok": ok, "code": code, "params": {}}

static func begin(data: Dictionary, village: Dictionary, selected: Array) -> Dictionary:
	if data.get("aid", {}).get("status") != "completed" or data.get("relation") != "friendly": return result(false, "neighbor.trade_requires_friend")
	if active(data): return result(false, "neighbor.trade_busy")
	if selected.size() != 1: return result(false, "neighbor.trade_select_one")
	var member := resident(village, str(selected[0]))
	if data.aid.shipments.has(str(selected[0])): return result(false, "neighbor.carriers_busy")
	if Economy.Path.bound(village, str(selected[0])) or Economy.PlowBinding.bound(village, str(selected[0])) or Economy.EquipmentBinding.bound(village, str(selected[0])) or member.is_empty() or member.get("cargo", "") != "" or member.get("order") != "wait" or member.get("paused_order", "") not in ["", "move", "wait"] or member.get("construction_id", "") != "" or member.get("care_pen_id", "") != "" or member.get("workplace_id", "") != "" or member.get("blocked", false): return result(false, "neighbor.carriers_busy")
	if Home.distance(member.position, village.anchor) > 2.9: return result(false, "neighbor.trade_at_home")
	if int(village.stock.get("wood", 0)) < 1 or int(data.stock.get("food", 0)) < 1: return result(false, "neighbor.trade_no_stock")
	if Economy.reserve(village, "food") >= 48: return result(false, "neighbor.trade_no_capacity")
	if data.has("barter") and not validate(data, village).is_empty(): return result(false, "neighbor.trade_invalid")
	var trade: Dictionary = data.get("barter", create())
	if int(trade.wood_sent) >= 1000000000: return result(false, "neighbor.trade_invalid")
	data.barter = trade
	data.schema = 4
	trade.carrier = member.id
	trade.leg = "outbound"
	trade.wood_sent += 1
	village.stock.wood -= 1
	member.cargo = "wood"
	member.order = "move"
	member.paused_order = ""
	member.destination = village.anchor.duplicate(true)
	member.stage = "outbound"
	member.work = 0.0
	return result(true, "neighbor.trade_started")

static func target(data: Dictionary, village: Dictionary, member: Dictionary) -> Variant:
	if not active(data) or data.barter.carrier != member.id or member.order == "wait": return Vector3.INF
	var trade: Dictionary = data.barter
	if member.order != "move" or member.destination != village.anchor:
		# Before exchange the same wood returns; an already purchased meal returns home.
		if trade.leg == "outbound": trade.leg = "return_wood"
	var point: Variant = data.anchor if trade.leg == "outbound" else village.anchor
	return Home.vector(point) if point is Array else point

static func cancel(data: Dictionary, village: Dictionary) -> Dictionary:
	if not active(data): return result(false, "neighbor.trade_no_active")
	var member := resident(village, str(data.barter.carrier))
	if member.is_empty() or member.cargo != ("food" if data.barter.leg == "inbound" else "wood"): return result(false, "neighbor.trade_invalid")
	if data.barter.leg == "outbound": data.barter.leg = "return_wood"
	member.order = "move"
	member.paused_order = ""
	member.destination = village.anchor.duplicate(true)
	member.stage = "return"
	return result(true, "neighbor.trade_returning")

static func work(data: Dictionary, village: Dictionary, member: Dictionary) -> bool:
	if not active(data) or data.barter.carrier != member.id or member.order == "wait": return false
	var point: Variant = target(data, village, member)
	if point is Vector3 and not point.is_finite(): return false
	var trade: Dictionary = data.barter
	var resource: String = "food" if trade.leg == "inbound" else "wood"
	# A stale/missing cargo record must never be paid a second time.
	if member.cargo != resource: return true
	var arrival_place: Variant = data.anchor if trade.leg == "outbound" else village.anchor
	if Home.distance(member.position, arrival_place) > 2.9: return true
	if trade.leg == "outbound":
		if int(data.stock.food) < 1 or Economy.reserve(village, "food") >= 48: return true
		data.stock.wood += 1
		data.stock.food -= 1
		trade.exchanges += 1
		member.cargo = "food"
		trade.leg = "inbound"
		member.stage = "return"
		return true
	village.stock[resource] += 1
	if resource == "wood": trade.wood_returned += 1
	else: trade.food_home += 1
	trade.leg = "cancelled" if resource == "wood" else "completed"
	trade.carrier = ""
	member.cargo = ""
	member.erase("cargo_source_id")
	# Preserve a manual replacement command once the physical cargo is safe.
	if member.order == "move" and member.destination == village.anchor: member.order = "wait"
	member.stage = "outbound"
	return true

static func validate(data: Dictionary, village: Dictionary) -> String:
	if not data.has("barter"): return ""
	var trade: Variant = data.barter
	if not trade is Dictionary or trade.size() != 7 or not Rules.is_integer(trade.get("schema"), SCHEMA, SCHEMA) or data.get("aid", {}).get("status") != "completed": return "Ungültiger Nachbarhandel."
	for field: String in ["wood_sent", "wood_returned", "exchanges", "food_home"]:
		if not Rules.is_integer(trade.get(field), 0, 1000000000): return "Ungültige Handelsmenge."
	if not trade.get("carrier") is String or trade.get("leg") not in ["idle", "outbound", "inbound", "return_wood", "completed", "cancelled"]: return "Ungültiger Handelsweg."
	var wood: int = 1 if trade.leg in ["outbound", "return_wood"] else 0
	var food: int = 1 if trade.leg == "inbound" else 0
	if int(trade.wood_sent) != int(trade.wood_returned) + int(trade.exchanges) + wood or int(trade.exchanges) != int(trade.food_home) + food or int(trade.exchanges) > int(data.aid.received.food): return "Handelswaren wurden vervielfacht oder verloren."
	if active(data):
		var member := resident(village, trade.carrier)
		if member.is_empty() or member.cargo != ("wood" if wood == 1 else "food") or data.aid.shipments.has(trade.carrier): return "Handelsfracht und Bewohner stimmen nicht überein."
	elif trade.carrier != "": return "Abgeschlossener Handel bindet einen Bewohner."
	return ""
