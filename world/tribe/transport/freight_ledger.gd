extends RefCounted
## Cumulative inter-site transfers and held capacity, inside the village owner.
const KINDS: Array[String] = ["wood", "stone", "food", "water", "fiber", "milk", "eggs", "flint"]

# The first seven resources are schema 1. Schema 2 added flint. New columns
# are only materialized by the first successful industrial shipment.
const INDUSTRIAL: Array[String] = ["ore", "metal"]
const MODERN_KINDS: Array[String] = KINDS + INDUSTRIAL
const MODERN_SCHEMA := 3

static func supports(schema: Variant) -> bool:
	return schema == 1 or schema == 2 or schema == MODERN_SCHEMA

static func create() -> Dictionary:
	var data: Dictionary = {"schema": 2, "imports": {}, "exports": {}, "held": {}}
	for field: String in ["imports", "exports", "held"]:
		for kind: String in KINDS: data[field][kind] = 0
	return data

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 4 or not supports(data.get("schema")): return false
	var kinds := MODERN_KINDS if data.schema == MODERN_SCHEMA else KINDS
	for field: String in ["imports", "exports", "held"]:
		var values: Variant = data.get(field)
		if not values is Dictionary or values.size() != kinds.size() - (1 if data.schema == 1 else 0): return false
		for kind: String in kinds:
			if kind == "flint" and data.schema == 1: continue
			var n: Variant = values.get(kind)
			if not (n is int or n is float) or not is_finite(float(n)) or n != floorf(float(n)) or n < 0 or n > (48 if field == "held" else 1000000000): return false
	return true

static func upgrade(data: Dictionary, industrial: bool = false) -> void:
	if data.schema == 1:
		for field: String in ["imports", "exports", "held"]: data[field]["flint"] = 0
		data.schema = 2
	if industrial and data.schema == 2:
		for field: String in ["imports", "exports", "held"]:
			for kind: String in INDUSTRIAL: data[field][kind] = 0
		data.schema = MODERN_SCHEMA

static func amount(data: Dictionary, field: String, kind: String) -> int:
	return int(data.get("economy", {}).get("freight", {}).get(field, {}).get(kind, 0))

static func net(data: Dictionary, kind: String) -> int:
	return amount(data, "imports", kind) - amount(data, "exports", kind)
