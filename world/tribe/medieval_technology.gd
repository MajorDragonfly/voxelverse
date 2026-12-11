extends RefCounted
## Productive medieval technology state. The preview catalog is deliberately
## excluded: it has no wallet, persistence or balance authority.
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Costs = preload("res://world/tribe/village_costs.gd")
const StorageLedger = preload("res://world/tribe/medieval_storage_ledger.gd")
const SCHEMA: int = 2
const HOUSING: String = "medieval.housing"
const STORAGE: String = "medieval.storage"
const RESIDENCE: String = "building.template.residence"

static func install(economy: Dictionary) -> void:
	economy["technology"] = {"schema": SCHEMA, "receipts": {}, "storage": {}}

static func unsupported(value: Variant) -> bool:
	if not value is Dictionary: return true
	var version: Variant = value.get("schema")
	if not (version is int or version is float) or float(version) != floorf(float(version)) or int(version) not in [1, SCHEMA]: return true
	var receipts: Variant = value.get("receipts")
	if receipts is Dictionary:
		for receipt: Variant in receipts.values():
			if receipt is Dictionary and receipt.has("schema") and int(receipt.schema) > 1: return true
	var storage: Variant = value.get("storage", {})
	if storage is Dictionary and not storage.is_empty() and int(storage.get("schema", 0)) > StorageLedger.SCHEMA: return true
	return false

static func empty(value: Variant) -> bool:
	if unsupported(value) or not value.get("receipts") is Dictionary or not value.receipts.is_empty(): return false
	return value.size() == 2 if value.schema == 1 else value.size() == 3 and value.get("storage") is Dictionary and value.storage.is_empty()

static func upgrade(village: Dictionary) -> bool:
	var state: Variant = village.get("economy", {}).get("technology")
	if not state is Dictionary: return false
	if state.get("schema") == SCHEMA: return validate(village).is_empty()
	if state.size() != 2 or state.get("schema") != 1 or not _validate_receipts(village, state.get("receipts"), true).is_empty(): return false
	state["schema"] = SCHEMA
	state["storage"] = {}
	return validate(village).is_empty()

## Read-only admission for the Housing format that immediately precedes the
## Storage migration. SaveGameService validates before migration, so this must
## stay strict while allowing the supported schema-1 receipt book through.
static func validate_legacy(village: Dictionary) -> String:
	var state: Variant = village.get("economy", {}).get("technology")
	if not state is Dictionary or state.size() != 2 or state.get("schema") != 1:
		return "Ungültiger mittelalterlicher Altstand."
	return _validate_receipts(village, state.get("receipts"), true)

static func validate(village: Dictionary) -> String:
	var state: Variant = village.get("economy", {}).get("technology")
	if not state is Dictionary or state.size() != 3 or state.get("schema") != SCHEMA or not state.get("receipts") is Dictionary or not state.get("storage") is Dictionary:
		return "Ungültiger mittelalterlicher Technikstand."
	var problem: String = _validate_receipts(village, state.receipts, false)
	if not problem.is_empty(): return problem
	var owns_storage: bool = state.receipts.has(STORAGE)
	var storage_valid: bool = StorageLedger.valid_legacy(state.storage) if int(village.get("economy", {}).get("schema", 0)) == 8 else StorageLedger.valid(state.storage)
	if owns_storage != not state.storage.is_empty() or owns_storage and not storage_valid: return "Ungültiges mittelalterliches Lagerbuch."
	return ""

static func _validate_receipts(village: Dictionary, receipts: Variant, legacy: bool) -> String:
	if not receipts is Dictionary or receipts.size() > (1 if legacy else 2): return "Ungültiges mittelalterliches Technikbuch."
	for key: Variant in receipts:
		var receipt: Variant = receipts[key]
		if key == HOUSING:
			var expected: String = Ids.scoped("technology", str(village.get("id", "")), HOUSING)
			if not receipt is Dictionary or receipt.size() != 6 or receipt.get("schema") != 1 or receipt.get("id") != expected or receipt.get("technology_id") != HOUSING or receipt.get("template_id") != RESIDENCE or receipt.get("phase") != 2 or not _matches_hut_cost(receipt.get("cost")):
				return "Ungültiger Wohntechnikbeleg."
		elif key == STORAGE and not legacy:
			var expected: String = Ids.scoped("technology", str(village.get("id", "")), STORAGE)
			if not receipts.has(HOUSING) or not receipt is Dictionary or receipt.size() != 5 or receipt.get("schema") != 1 or receipt.get("id") != expected or receipt.get("technology_id") != STORAGE or receipt.get("phase") != 2 or receipt.get("requires") != [HOUSING, "sustained_supply"]:
				return "Ungültiger Lagertechnikbeleg."
		else: return "Unbekannter mittelalterlicher Technikbeleg."
	return ""

static func _matches_hut_cost(value: Variant) -> bool:
	if not value is Dictionary or value.size() != Costs.HUT.size(): return false
	for kind: String in Costs.HUT:
		var amount: Variant = value.get(kind)
		if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) != float(Costs.HUT[kind]): return false
	return true

static func unlocked(village: Dictionary, technology_id: String = HOUSING) -> bool:
	return technology_id in [HOUSING, STORAGE] and validate(village).is_empty() and village.economy.technology.receipts.has(technology_id)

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

static func storage_status(village: Dictionary, phase: int, supply_ready: bool) -> Dictionary:
	var problem: String = validate(village)
	var owned: bool = problem.is_empty() and unlocked(village, STORAGE)
	var housing: bool = problem.is_empty() and unlocked(village, HOUSING)
	return {"id": STORAGE, "implemented": true, "unlocked": owned,
		"available": phase == 2 and housing and supply_ready and not owned,
		"housing": housing, "supply": supply_ready, "problem": problem,
		"ledger": StorageLedger.totals(village)}

static func acquire_storage(village: Dictionary, phase: int, supply_ready: bool) -> Dictionary:
	var current: Dictionary = storage_status(village, phase, supply_ready)
	if not current.problem.is_empty(): return {"ok": false, "code": "invalid_contract"}
	if phase != 2: return {"ok": false, "code": "wrong_phase"}
	if current.unlocked: return {"ok": false, "code": "already_unlocked"}
	if not current.housing: return {"ok": false, "code": "housing_required"}
	if not current.supply: return {"ok": false, "code": "supply_required"}
	village.economy.technology.receipts[STORAGE] = {"schema": 1,
		"id": Ids.scoped("technology", str(village.id), STORAGE), "technology_id": STORAGE,
		"phase": 2, "requires": [HOUSING, "sustained_supply"]}
	village.economy.technology.storage = StorageLedger.create()
	return {"ok": true, "code": "acquired", "receipt": village.economy.technology.receipts[STORAGE].duplicate(true)}

static func spent(village: Dictionary, kind: String) -> int:
	return int(Costs.HUT.get(kind, 0)) if unlocked(village) else 0
