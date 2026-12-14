extends RefCounted
## Optional extension of a signed market. The market ledger remains the only
## source of goods and home deliveries, even when the village changes owner.
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const MARKET_SCHEMA := 2
const SCHEMA := 1
const HOME_FLOOR := 1
const STANDARD_TRIPS := 2
const ALLIED_TRIPS := 3

static func record(trade: Dictionary) -> Dictionary:
	return trade.get("market", {}).get("council", {})

static func order(trade: Dictionary) -> Dictionary:
	return record(trade).get("order", {})

static func receipt(trade: Dictionary, reverse: bool) -> int:
	return int(trade.market.wood_home if reverse else trade.food_home)

static func trade_key(reverse: bool) -> String:
	return "wood_at" if reverse else "food_at"

static func ready(trade: Dictionary) -> bool:
	var council := record(trade)
	return int(council.get("food_at", 0)) > 0 and int(council.get("wood_at", 0)) > 0

static func allied(trade: Dictionary) -> bool:
	return bool(record(trade).get("allied", false))

static func maximum(trade: Dictionary) -> int:
	return ALLIED_TRIPS if allied(trade) else STANDARD_TRIPS

static func available(data: Dictionary, village: Dictionary, reverse: bool) -> int:
	var trade: Dictionary = data.get("barter", {})
	if not trade.has("market"): return 0
	var offer := "food" if reverse else "wood"
	var purchase := "wood" if reverse else "food"
	var local: int = int(village.stock.get(offer, 0)) - HOME_FLOOR
	var remote: int = int(data.stock.get(purchase, 0)) - (0 if allied(trade) else 1)
	var space: int = 48 - Economy.reserve(village, purchase) - Economy.pending(village, purchase)
	return maxi(0, mini(maximum(trade), mini(space, mini(local, remote))))

static func shortage(data: Dictionary, village: Dictionary, reverse: bool) -> String:
	var offer := "food" if reverse else "wood"
	var purchase := "wood" if reverse else "food"
	if int(data.stock.get(purchase, 0)) <= 0: return "empty"
	if not allied(data.barter) and int(data.stock[purchase]) == 1: return "reserve"
	if int(village.stock.get(offer, 0)) <= HOME_FLOOR: return "home"
	return "full"

static func facts(trade: Dictionary) -> Dictionary:
	var council := record(trade)
	var plan := order(trade)
	return {"allied": allied(trade), "ready": ready(trade),
		"food": int(council.get("food_at", 0)) > 0, "wood": int(council.get("wood_at", 0)) > 0,
		"amount": int(plan.get("amount", 0)), "reverse": bool(plan.get("reverse", false)),
		"done": 0 if plan.is_empty() else receipt(trade, plan.reverse) - int(plan.baseline),
		"stopping": bool(plan.get("stop", false)), "max": maximum(trade)}

static func identity(market: Dictionary) -> String:
	return Ids.scoped("agreement", str(market.id), "river_council")

## Only called after a first ordinary courier departure succeeded. No migration
## on load or read. Older markets without a council retain their original bytes.
static func attach(trade: Dictionary, amount: int) -> void:
	var market: Dictionary = trade.market
	if not market.has("council"):
		market.schema = MARKET_SCHEMA
		market.council = {"schema": SCHEMA, "id": identity(market), "food_at": 0,
			"wood_at": 0, "allied": false, "order": {}}
	market.council.order = {"reverse": market.reverse, "amount": amount,
		"baseline": receipt(trade, market.reverse), "carrier": trade.carrier, "stop": false}

static func request_stop(trade: Dictionary) -> void:
	var plan := order(trade)
	if not plan.is_empty(): plan.stop = true

## Called once, with the returned cargo already put away. Every other outcome
## releases the worker, including a recall or a competing command.
static func arrived(trade: Dictionary, delivered: bool) -> Dictionary:
	var plan := order(trade)
	if plan.is_empty(): return {}
	var council := record(trade)
	council.order = {}
	if not delivered: return {}
	var count := receipt(trade, plan.reverse)
	if count - int(plan.baseline) == int(plan.amount):
		council[trade_key(plan.reverse)] = count
		return {}
	return {} if plan.stop else plan

static func unsupported(market: Dictionary) -> bool:
	if Rules.is_newer_version(market.get("schema"), MARKET_SCHEMA): return true
	var council: Variant = market.get("council")
	if market.get("schema") == MARKET_SCHEMA and not council is Dictionary: return true
	return council is Dictionary and Rules.is_newer_version(council.get("schema"), SCHEMA)

static func valid(trade: Dictionary, initial_food: int) -> bool:
	var market: Dictionary = trade.market
	var c: Variant = market.get("council")
	if not c is Dictionary or c.size() != 6 or not Rules.is_integer(c.get("schema"), SCHEMA, SCHEMA) or c.get("id") != identity(market): return false
	if not c.get("allied") is bool or not c.get("order") is Dictionary: return false
	for reverse: bool in [false, true]:
		var value: Variant = c.get(trade_key(reverse))
		if not Rules.is_integer(value, 0, receipt(trade, reverse)): return false
		if not reverse and int(value) > 0 and int(value) <= int(market.signed_after): return false
	if c.allied and not ready(trade): return false
	var plan: Dictionary = c.order
	if plan.is_empty(): return true
	if plan.size() != 5 or not plan.get("reverse") is bool or plan.reverse != market.reverse or not plan.get("stop") is bool: return false
	if plan.get("carrier") != trade.carrier or trade.carrier == "" or trade.leg not in ["outbound", "inbound", "return_food", "return_wood"]: return false
	if trade.leg.begins_with("return_") and not plan.stop: return false
	if not Rules.is_integer(plan.get("amount"), 1, maximum(trade)): return false
	var earliest: int = maxi(int(c[trade_key(plan.reverse)]), 0 if plan.reverse else int(market.signed_after))
	var count := receipt(trade, plan.reverse)
	if not Rules.is_integer(plan.get("baseline"), earliest, count) or count - int(plan.baseline) >= int(plan.amount): return false
	# Inventory was finite on departure. A forged order cannot request more
	# remaining trips than the partner could still cover, including this cargo.
	var bought: int = int(market.exchanges) if plan.reverse else int(trade.exchanges)
	var sold: int = int(trade.exchanges) if plan.reverse else int(market.exchanges)
	var initial: int = -int(market.timber) if plan.reverse else initial_food
	var remaining: int = int(plan.amount) - (count - int(plan.baseline)) - int(trade.leg == "inbound")
	return remaining <= initial + sold - bought - (0 if c.allied else 1)
