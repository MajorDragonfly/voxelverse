extends RefCounted
## Cycle-free read port for exclusive bench ownership and refundable capacity.
const FIELD: String = "resident_equipment"
const Recipes = preload("res://world/tribe/production_catalog.gd")

static func job(data: Dictionary) -> Dictionary:
	var value: Variant = data.get(FIELD, {})
	if not value is Dictionary or value.get("schema") != 2: return {}
	var pending: Variant = value.get("job", {})
	return pending if pending is Dictionary else {}

static func bound(data: Dictionary, identity: String) -> bool:
	return not job(data).is_empty() and job(data).get("resident_id") == identity

static func reserved(data: Dictionary, resource: String) -> int:
	var pending: Dictionary = job(data)
	if pending.is_empty(): return 0
	return int(Recipes.definition(str(pending.get("recipe_id", ""))).get("inputs", {}).get(resource, 0))

static func spent(data: Dictionary, resource: String) -> int:
	var total: int = reserved(data, resource)
	var value: Variant = data.get(FIELD, {})
	if not value is Dictionary or not value.get("items", {}) is Dictionary: return total
	for item: Variant in value.get("items", {}).values():
		if item is Dictionary: total += int(Recipes.definition("equipment." + str(item.get("kind", ""))).get("inputs", {}).get(resource, 0))
	return total
