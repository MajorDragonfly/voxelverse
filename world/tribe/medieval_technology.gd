extends RefCounted
## Productive medieval technology state. The preview catalog is deliberately
## excluded: it has no wallet, persistence or balance authority.
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Costs = preload("res://world/tribe/village_costs.gd")
const SCHEMA: int = 1
const HOUSING: String = "medieval.housing"
const RESIDENCE: String = "building.template.residence"

static func install(economy: Dictionary) -> void:
	economy["technology"] = {"schema": SCHEMA, "receipts": {}}

static func unsupported(value: Variant) -> bool:
	if not value is Dictionary or value.get("schema") != SCHEMA: return true
	var receipts: Variant = value.get("receipts")
	if receipts is Dictionary:
		for receipt: Variant in receipts.values():
			if receipt is Dictionary and receipt.has("schema") and int(receipt.schema) > 1: return true
	return false

static func empty(value: Variant) -> bool:
	return not unsupported(value) and value.size() == 2 and value.get("receipts") is Dictionary and value.receipts.is_empty()

static func validate(village: Dictionary) -> String:
	var state: Variant = village.get("economy", {}).get("technology")
	if not state is Dictionary or state.get("schema") != SCHEMA or not state.get("receipts") is Dictionary:
		return "Ungültiger mittelalterlicher Technikstand."
	if state.receipts.size() > 1: return "Ungültiges mittelalterliches Technikbuch."
	for key: Variant in state.receipts:
		var receipt: Variant = state.receipts[key]
		var expected: String = Ids.scoped("technology", str(village.get("id", "")), HOUSING)
		if key != HOUSING or not receipt is Dictionary or receipt.get("schema") != 1 or receipt.get("id") != expected or receipt.get("technology_id") != HOUSING or receipt.get("template_id") != RESIDENCE or receipt.get("phase") != 2 or not _matches_hut_cost(receipt.get("cost")):
			return "Ungültiger Wohntechnikbeleg."
	return ""

static func _matches_hut_cost(value: Variant) -> bool:
	if not value is Dictionary or value.size() != Costs.HUT.size(): return false
	for kind: String in Costs.HUT:
		var amount: Variant = value.get(kind)
		if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) != float(Costs.HUT[kind]): return false
	return true

static func unlocked(village: Dictionary, technology_id: String = HOUSING) -> bool:
	return technology_id == HOUSING and validate(village).is_empty() and village.economy.technology.receipts.has(technology_id)

static func entitlements(village: Dictionary) -> Array[String]:
	var result: Array[String] = []
	if unlocked(village): result.append(RESIDENCE)
	return result

static func status(village: Dictionary, phase: int) -> Dictionary:
	var problem: String = validate(village)
	var owned: bool = problem.is_empty() and unlocked(village)
	var affordable: bool = problem.is_empty()
	for kind: String in Costs.HUT:
		affordable = affordable and int(village.get("stock", {}).get(kind, 0)) >= int(Costs.HUT[kind])
	return {"id": HOUSING, "implemented": true, "unlocked": owned, "available": phase == 2 and not owned and affordable,
		"cost": Costs.HUT.duplicate(), "template_id": RESIDENCE, "problem": problem}

static func acquire(village: Dictionary, phase: int) -> Dictionary:
	var current: Dictionary = status(village, phase)
	if not current.problem.is_empty(): return {"ok": false, "code": "invalid_contract"}
	if phase != 2: return {"ok": false, "code": "wrong_phase"}
	if current.unlocked: return {"ok": false, "code": "already_unlocked"}
	if not current.available: return {"ok": false, "code": "insufficient_materials"}
	for kind: String in Costs.HUT: village.stock[kind] -= int(Costs.HUT[kind])
	village.economy.technology.receipts[HOUSING] = {
		"schema": 1, "id": Ids.scoped("technology", str(village.id), HOUSING),
		"technology_id": HOUSING, "template_id": RESIDENCE, "phase": 2, "cost": Costs.HUT.duplicate(),
	}
	return {"ok": true, "code": "acquired", "receipt": village.economy.technology.receipts[HOUSING].duplicate(true)}

static func spent(village: Dictionary, kind: String) -> int:
	return int(Costs.HUT.get(kind, 0)) if unlocked(village) else 0
