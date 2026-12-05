extends RefCounted
## Cumulative observations of real stock boundaries. This ledger never owns
## goods, reservations, freight or capacity; those remain in VillageEconomy.
const Resources = preload("res://world/tribe/resource_catalog.gd")
const SCHEMA: int = 1

static func create() -> Dictionary:
	var deliveries: Dictionary = {}
	var withdrawals: Dictionary = {}
	for kind: String in Resources.IDS:
		deliveries[kind] = 0
		withdrawals[kind] = 0
	return {"schema": SCHEMA, "deliveries": deliveries, "withdrawals": withdrawals}

static func valid(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 3 or value.get("schema") != SCHEMA: return false
	for field: String in ["deliveries", "withdrawals"]:
		var counters: Variant = value.get(field)
		if not counters is Dictionary or counters.size() != Resources.IDS.size(): return false
		for kind: String in Resources.IDS:
			var amount: Variant = counters.get(kind)
			if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) != floorf(float(amount)) or float(amount) < 0.0 or float(amount) > 1000000000.0: return false
	return true

static func active(village: Dictionary) -> bool:
	var state: Variant = village.get("economy", {}).get("technology", {}).get("storage")
	return state is Dictionary and not state.is_empty()

static func observe(village: Dictionary, before_stock: Variant) -> bool:
	if not before_stock is Dictionary or not village.get("stock") is Dictionary: return false
	var state: Variant = village.get("economy", {}).get("technology", {}).get("storage")
	if not valid(state): return false
	var changes: Dictionary = {}
	for kind: String in Resources.IDS:
		var before: int = int(before_stock.get(kind, 0))
		var after: int = int(village.stock.get(kind, 0))
		var field: String = "deliveries" if after > before else "withdrawals"
		var amount: int = absi(after - before)
		if amount == 0: continue
		if int(state[field][kind]) + amount > 1000000000: return false
		changes[kind] = {"field": field, "amount": amount}
	for kind: String in changes:
		var change: Dictionary = changes[kind]
		state[change.field][kind] += int(change.amount)
	return not changes.is_empty()

static func totals(village: Dictionary) -> Dictionary:
	var state: Variant = village.get("economy", {}).get("technology", {}).get("storage")
	if not valid(state): return {"deliveries": 0, "withdrawals": 0}
	var result: Dictionary = {"deliveries": 0, "withdrawals": 0}
	for kind: String in Resources.IDS:
		result.deliveries += int(state.deliveries[kind])
		result.withdrawals += int(state.withdrawals[kind])
	return result
