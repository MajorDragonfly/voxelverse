extends RefCounted
## Cycle-free read port; the garden alone owns the implement and pair binding.
const Recipes = preload("res://world/tribe/production_catalog.gd")
const FIELD: String = "cultivated_field"
const RECIPE: String = "field.wooden_plow"

static func draught(data: Dictionary) -> Dictionary:
	var field: Variant = data.get(FIELD, {})
	if not field is Dictionary or field.get("schema") != 2: return {}
	return field.get("draught", {}) if field.get("draught", {}) is Dictionary else {}

static func bound(data: Dictionary, identity: String) -> bool:
	return not draught(data).is_empty() and draught(data).get("handler_id") == identity

static func active(data: Dictionary, identity: String) -> bool:
	return bound(data, identity) and draught(data).get("state") == "working"

static func animal_bound(data: Dictionary, identity: String) -> bool:
	return not draught(data).is_empty() and draught(data).get("animal_id") == identity

static func spent(data: Dictionary, resource: String) -> int:
	var value: Variant = data.get(FIELD, {})
	if not value is Dictionary or value.get("schema") != 2 or not value.get("plow_receipt") is Dictionary or value.plow_receipt.is_empty(): return 0
	return int(Recipes.definition(RECIPE).get("inputs", {}).get(resource, 0))
