extends RefCounted
## M8 local energy ledger. A built wind generator powers only actual applied
## smelter work; opening UI, idling and loading never create progress.
const SCHEMA: int = 1
const SOURCE: String = "wind_generator"
const WORKPLACE: String = "smelter"
const REQUIRED_SECONDS: float = 30.0
const MAX_SECONDS: float = 1000000000.0

static func install(economy: Dictionary) -> void:
	economy["energy"] = {"schema": SCHEMA, "generated": 0.0, "consumed": 0.0, "powered_seconds": 0.0}

static func unsupported(value: Variant) -> bool:
	return value is Dictionary and value.get("schema") != SCHEMA

static func observe_powered_work(data: Dictionary, workplace: String, seconds: float) -> float:
	if workplace != WORKPLACE or not is_finite(seconds) or seconds <= 0.0: return 0.0
	var economy: Variant = data.get("economy")
	if not economy is Dictionary or not economy.get("stations") is Dictionary: return 0.0
	if not economy.stations.has(SOURCE) or not economy.stations.has(WORKPLACE): return 0.0
	var ledger: Variant = economy.get("energy")
	if not ledger is Dictionary or not validate(ledger).is_empty(): return 0.0
	var applied: float = minf(seconds, MAX_SECONDS - float(ledger.powered_seconds))
	if applied <= 0.0: return 0.0
	ledger.generated = float(ledger.generated) + applied
	ledger.consumed = float(ledger.consumed) + applied
	ledger.powered_seconds = float(ledger.powered_seconds) + applied
	return applied

static func progress(data: Dictionary) -> Dictionary:
	var ledger: Variant = data.get("economy", {}).get("energy")
	if not ledger is Dictionary or not validate(ledger).is_empty(): return {"met": false, "generated": 0.0, "consumed": 0.0, "powered_seconds": 0.0}
	return {"met": float(ledger.powered_seconds) >= REQUIRED_SECONDS,
		"generated": float(ledger.generated), "consumed": float(ledger.consumed),
		"powered_seconds": float(ledger.powered_seconds)}

static func validate(value: Variant) -> String:
	if not value is Dictionary or value.size() != 4 or value.get("schema") != SCHEMA: return "Ungültiger Energievertrag."
	for key: String in ["generated", "consumed", "powered_seconds"]:
		var amount: Variant = value.get(key)
		if not (amount is int or amount is float) or not is_finite(float(amount)) or float(amount) < 0.0 or float(amount) > MAX_SECONDS:
			return "Ungültige Energiebilanz."
	if float(value.generated) != float(value.consumed) or float(value.consumed) != float(value.powered_seconds):
		return "Erzeugung und Verbrauch widersprechen sich."
	return ""
