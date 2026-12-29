extends RefCounted
## One courier, two finite stores. A signed market also permits the reverse trip.
## The neighbor remains the owner of this finite ledger and its stock.
const Home = preload("res://world/home_group/home_group_state.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Council = preload("res://world/tribe/neighbors/river_council.gd")
const LEGACY_SCHEMA: int = 1
const SCHEMA: int = 2
const MARKET_SCHEMA: int = 1
const REQUIRED_TRIPS: int = 3
const STALL_WOOD: int = 2
const LIMIT: int = 1000000000
const ACTIVE: Array[String] = ["outbound", "inbound", "return_wood", "return_food"]

static func create() -> Dictionary:
	return {"schema": LEGACY_SCHEMA, "wood_sent": 0, "wood_returned": 0, "exchanges": 0, "food_home": 0, "carrier": "", "leg": "idle"}

static func active(data: Dictionary) -> bool:
	var trade: Variant = data.get("barter")
	return trade is Dictionary and trade.get("leg", "") in ACTIVE

static func resident(village: Dictionary, id: String) -> Dictionary:
	for member: Dictionary in village.get("members", []):
		if member.id == id: return member
	return {}

static func result(ok: bool, code: String) -> Dictionary:
	return {"ok": ok, "code": code, "params": {}}

static func unsupported(trade: Variant) -> bool:
	if not trade is Dictionary: return false
	if Rules.is_newer_version(trade.get("schema"), SCHEMA): return true
	# Schema 2 is reserved for an explicitly signed market. Never infer one.
	if trade.get("schema") == SCHEMA and not trade.get("market") is Dictionary: return true
	return trade.get("market") is Dictionary and Council.unsupported(trade.market)

static func signed(data: Dictionary) -> bool:
	var trade: Variant = data.get("barter")
	return trade is Dictionary and trade.get("schema") == SCHEMA and trade.get("market") is Dictionary and Rules.is_integer(trade.market.get("schema"), MARKET_SCHEMA, Council.MARKET_SCHEMA)

static func agreement_id(data: Dictionary, village: Dictionary) -> String:
	return Ids.scoped("agreement", str(data.id), "river_market:" + str(village.id))

## Called after NeighborState validates both parties. Only delivered wood is spent.
static func sign_market(data: Dictionary, village: Dictionary) -> Dictionary:
	if signed(data): return result(false, "neighbor.market_exists")
	if active(data): return result(false, "neighbor.trade_busy")
	var trade: Dictionary = data.get("barter", {})
	if data.relation != "friendly" or int(trade.get("food_home", 0)) < REQUIRED_TRIPS or int(data.stock.wood) < STALL_WOOD:
		return result(false, "neighbor.market_required")
	trade.market = {
		"schema": MARKET_SCHEMA, "id": agreement_id(data, village), "owner_id": village.faction_id,
		"signed_after": int(trade.food_home), "timber": STALL_WOOD, "reverse": false,
		"food_sent": 0, "food_returned": 0, "exchanges": 0, "wood_home": 0}
	trade.schema = SCHEMA
	data.stock.wood -= STALL_WOOD
	return result(true, "neighbor.market_signed")

static func reverse(trade: Dictionary) -> bool:
	return trade.get("market", {}).get("reverse", false)

static func _cargo(trade: Dictionary) -> String:
	return "wood" if (trade.leg == "inbound") == reverse(trade) else "food"

static func carrier_problem(data: Dictionary, village: Dictionary, id: String) -> String:
	var member := resident(village, id)
	if data.aid.shipments.has(id): return "neighbor.carriers_busy"
	if member.is_empty() or member.get("blocked", false): return "neighbor.carriers_busy"
	if member.get("order") != "wait" or member.get("paused_order", "") not in ["", "move", "wait"]: return "neighbor.carriers_busy"
	for binding in ["cargo", "construction_id", "care_pen_id", "workplace_id"]:
		if member.get(binding, "") != "": return "neighbor.carriers_busy"
	if Economy.Path.bound(village, id) or Economy.PlowBinding.bound(village, id) or Economy.EquipmentBinding.bound(village, id):
		return "neighbor.carriers_busy"
	if Home.distance(member.position, village.anchor) > 2.9: return "neighbor.trade_at_home"
	return ""

## Read-only. Prefer someone in the player's group, then use village order.
## During a trip the only useful selection is the actual owner of the cargo.
static func courier_id(data: Dictionary, village: Dictionary, selected: Array, reserved: String = "") -> String:
	if data.get("village_id") != village.get("id"): return ""
	if data.get("aid", {}).get("status") != "completed" or data.get("relation") != "friendly": return ""
	if active(data): return str(data.barter.carrier)
	for id: String in selected:
		if id != reserved and carrier_problem(data, village, id).is_empty(): return id
	for member: Dictionary in village.get("members", []):
		if member.id == reserved or member.id in selected: continue
		if carrier_problem(data, village, member.id).is_empty(): return member.id
	return ""

static func stock_problem(data: Dictionary, village: Dictionary, buy_wood: bool) -> String:
	var offer := "food" if buy_wood else "wood"
	var purchase := "wood" if buy_wood else "food"
	if int(village.stock.get(offer, 0)) < 1 or int(data.stock.get(purchase, 0)) < 1:
		return "neighbor.wood_no_stock" if buy_wood else "neighbor.trade_no_stock"
	if Economy.reserve(village, purchase) + Economy.pending(village, purchase) >= 48:
		return "neighbor.wood_no_capacity" if buy_wood else "neighbor.trade_no_capacity"
	return ""

static func begin(data: Dictionary, village: Dictionary, selected: Array, buy_wood: bool = false) -> Dictionary:
	if data.get("aid", {}).get("status") != "completed" or data.get("relation") != "friendly": return result(false, "neighbor.trade_requires_friend")
	if active(data): return result(false, "neighbor.trade_busy")
	if selected.size() != 1: return result(false, "neighbor.trade_select_one")
	var problem := carrier_problem(data, village, str(selected[0]))
	if not problem.is_empty(): return result(false, problem)
	var member := resident(village, str(selected[0]))
	if data.has("barter") and not validate(data, village).is_empty(): return result(false, "neighbor.trade_invalid")
	if buy_wood and not signed(data): return result(false, "neighbor.market_required")
	problem = stock_problem(data, village, buy_wood)
	if not problem.is_empty(): return result(false, problem)
	var offer := "food" if buy_wood else "wood"
	var trade: Dictionary = data.get("barter", create())
	var ledger: Dictionary = trade.market if buy_wood else trade
	if int(ledger[offer + "_sent"]) >= LIMIT: return result(false, "neighbor.trade_invalid")
	if trade.has("market"): trade.market.reverse = buy_wood
	data.barter = trade
	data.schema = 4
	trade.carrier = member.id
	trade.leg = "outbound"
	ledger[offer + "_sent"] += 1
	village.stock[offer] -= 1
	member.cargo = offer
	member.order = "move"
	member.paused_order = ""
	member.destination = village.anchor.duplicate(true)
	member.stage = "outbound"
	member.work = 0.0
	return result(true, "neighbor.wood_started" if buy_wood else "neighbor.trade_started")

static func send_contract(data: Dictionary, village: Dictionary, selected: Array, buy_wood: bool, trips: int) -> Dictionary:
	if not signed(data) or unsupported(data.get("barter")) or not validate(data, village).is_empty(): return result(false, "neighbor.trade_invalid")
	if active(data): return result(false, "neighbor.trade_busy")
	if trips < 1 or trips > Council.available(data, village, buy_wood): return result(false, "neighbor.council_stock")
	var departure := begin(data, village, selected, buy_wood)
	if not departure.ok: return departure
	Council.attach(data.barter, trips)
	return result(true, "neighbor.council_started")

static func target(data: Dictionary, village: Dictionary, member: Dictionary) -> Variant:
	if not active(data) or data.barter.carrier != member.id or member.order == "wait": return Vector3.INF
	var trade: Dictionary = data.barter
	if member.order != "move" or member.destination != village.anchor:
		Council.request_stop(trade)
		# A new order first brings the actual cargo home, even after the exchange.
		if trade.leg == "outbound": trade.leg = "return_food" if reverse(trade) else "return_wood"
	var point: Variant = data.anchor if trade.leg == "outbound" else village.anchor
	return Home.vector(point) if point is Array else point

static func cancel(data: Dictionary, village: Dictionary) -> Dictionary:
	if not active(data): return result(false, "neighbor.trade_no_active")
	var member := resident(village, str(data.barter.carrier))
	if member.is_empty() or member.cargo != _cargo(data.barter): return result(false, "neighbor.trade_invalid")
	Council.request_stop(data.barter)
	if data.barter.leg == "outbound": data.barter.leg = "return_food" if reverse(data.barter) else "return_wood"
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
	var resource := _cargo(trade)
	if member.cargo != resource: return true
	var arrival_place: Variant = data.anchor if trade.leg == "outbound" else village.anchor
	if Home.distance(member.position, arrival_place) > 2.9: return true
	var ledger: Dictionary = trade.market if reverse(trade) else trade
	if trade.leg == "outbound":
		var purchase := "wood" if reverse(trade) else "food"
		if int(data.stock[purchase]) < 1 or Economy.reserve(village, purchase) + Economy.pending(village, purchase) >= 48:
			# Another delivery can fill the last place after departure. Keep
			# the original load, turn back physically and release this order.
			if not Council.order(trade).is_empty(): cancel(data, village)
			return true
		data.stock[resource] += 1
		data.stock[purchase] -= 1
		ledger.exchanges += 1
		member.cargo = purchase
		trade.leg = "inbound"
		member.stage = "return"
		return true
	var delivered: bool = trade.leg == "inbound"
	village.stock[resource] += 1
	ledger[resource + ("_home" if delivered else "_returned")] += 1
	trade.leg = "completed" if delivered else "cancelled"
	trade.carrier = ""
	member.cargo = ""
	member.erase("cargo_source_id")
	# Preserve a manual replacement command once the physical cargo is safe.
	if member.order == "move" and member.destination == village.anchor: member.order = "wait"
	member.stage = "outbound"
	# One real home arrival before each new departure. The same reducer runs
	# on certified far roads, without a second clock or a background queue.
	var next := Council.arrived(trade, delivered)
	if not next.is_empty() and member.order == "wait":
		var remaining: int = int(next.amount) - (Council.receipt(trade, next.reverse) - int(next.baseline))
		if Council.available(data, village, next.reverse) >= remaining:
			var departure := begin(data, village, [member.id], next.reverse)
			if departure.ok: trade.market.council.order = next
	return true

static func _balanced(ledger: Dictionary, offer: String, purchase: String, leg: String) -> bool:
	var sent := offer + "_sent"
	var returned := offer + "_returned"
	var home := purchase + "_home"
	for field: String in [sent, returned, "exchanges", home]:
		if not Rules.is_integer(ledger.get(field), 0, LIMIT): return false
	var outbound := int(leg == "outbound" or leg == "return_" + offer)
	var inbound := int(leg == "inbound")
	return int(ledger[sent]) == int(ledger[returned]) + int(ledger.exchanges) + outbound and int(ledger.exchanges) == int(ledger[home]) + inbound

static func validate(data: Dictionary, village: Dictionary) -> String:
	if not data.has("barter"): return ""
	var trade: Variant = data.barter
	if not trade is Dictionary or not Rules.is_integer(trade.get("schema"), LEGACY_SCHEMA, SCHEMA) or data.get("aid", {}).get("status") != "completed": return "Ungültiger Nachbarhandel."
	if not trade.get("carrier") is String or trade.get("leg") not in ACTIVE + ["idle", "completed", "cancelled"]: return "Ungültiger Handelsweg."
	if not Rules.is_integer(data.aid.received.get("food"), 0, LIMIT): return "Ungültige Hilfslieferung."
	var buy_wood := false
	var repaid := 0
	var timber := 0
	if trade.schema == SCHEMA:
		var pact: Variant = trade.get("market")
		if trade.size() != 8 or not pact is Dictionary or not Rules.is_integer(pact.get("schema"), MARKET_SCHEMA, Council.MARKET_SCHEMA):
			return "Ungültiges Marktabkommen."
		var extended: bool = pact.schema == Council.MARKET_SCHEMA
		if pact.size() != (11 if extended else 10) or pact.has("council") != extended: return "Ungültiger Ratsvertrag."
		if pact.get("id") != agreement_id(data, village) or pact.get("owner_id") != village.get("faction_id") or not pact.get("reverse") is bool:
			return "Der Markt gehört zu einer anderen Siedlung."
		if not Rules.is_integer(pact.get("signed_after"), REQUIRED_TRIPS, int(data.aid.received.food)) or pact.get("timber") != STALL_WOOD:
			return "Markt ohne bezahlten Stand."
		buy_wood = pact.reverse
		if not _balanced(pact, "food", "wood", trade.leg if buy_wood else "idle"): return "Ungültiger Holzrückhandel."
		repaid = int(pact.exchanges)
		timber = STALL_WOOD
	elif trade.size() != 7 or trade.has("market"):
		return "Ungültiges altes Handelsformat."
	if (trade.leg == "return_food" and not buy_wood) or (trade.leg == "return_wood" and buy_wood): return "Rückweg mit falscher Ware."
	if not _balanced(trade, "wood", "food", "idle" if buy_wood else trade.leg): return "Handelswaren wurden vervielfacht oder verloren."
	if timber > 0 and int(trade.food_home) < int(trade.market.signed_after): return "Fehlende Heimlieferungen vor dem Marktbau."
	var net := int(trade.exchanges) - repaid
	if net < timber or net > int(data.aid.received.food): return "Der Markt hat mehr Waren ausgegeben als erhalten."
	if active(data):
		var member := resident(village, trade.carrier)
		if member.is_empty() or member.cargo != _cargo(trade) or data.aid.shipments.has(trade.carrier): return "Handelsfracht und Bewohner stimmen nicht überein."
	elif trade.carrier != "": return "Abgeschlossener Handel bindet einen Bewohner."
	if signed(data) and trade.market.schema == Council.MARKET_SCHEMA and not Council.valid(trade, int(data.aid.received.food)):
		return "Ratsauftrag und bestätigte Heimlieferungen stimmen nicht überein."
	return ""
