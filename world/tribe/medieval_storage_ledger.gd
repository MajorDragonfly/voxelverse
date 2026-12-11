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
	return _valid(value, [])

## Read-only admission for the economy format immediately before ore existed.
## Migration adds the missing counters at zero; it never rewrites history.
static func valid_legacy(value: Variant) -> bool:
	return _valid(value, ["ore", "metal"])

static func valid_for_economy(value: Variant, economy_schema: int) -> bool:
	if economy_schema <= 8: return _valid(value, ["ore", "metal"])
	if economy_schema == 9: return _valid(value, ["metal"])
	return _valid(value, [])

static func _valid(value: Variant, omitted: Array) -> bool:
	if not value is Dictionary or value.size() != 3 or value.get("schema") != SCHEMA: return false
	var expected_size: int = Resources.IDS.size() - omitted.size()
	for field: String in ["deliveries", "withdrawals"]:
		var counters: Variant = value.get(field)
		if not counters is Dictionary or counters.size() != expected_size: return false
		for missing: String in omitted:
			if counters.has(missing): return false
		for kind: String in Resources.IDS:
			if kind in omitted: continue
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
