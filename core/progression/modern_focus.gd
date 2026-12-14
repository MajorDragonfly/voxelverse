extends RefCounted
## The signed transition is the only owner of the specialization. It never
## edits a mine, equipment, resource amounts or the energy ledger directly.
const Ids = preload("res://core/campaign/campaign_ids.gd")
const MINING := "mining"
const POWER := "power"
const OPTIONS := [MINING, POWER]
const RATE := 1.25
const VERSION := 1

static func entry(campaign: Dictionary, step: String) -> Dictionary:
	var id := Ids.scoped("transition", str(campaign.get("id", "")), step)
	var records: Variant = campaign.get("completed_transitions")
	if not records is Dictionary: return {}
	var row: Variant = records.get(id)
	return row if row is Dictionary and row.get("id") == id and row.get("confirmed") == true else {}

static func read(campaign: Dictionary, phase: int) -> String:
	if phase != 3: return ""
	var row := entry(campaign, "2:3")
	if row.get("from") != 2 or row.get("to") != 3 or row.get("version") != VERSION or row.get("focus") not in OPTIONS: return ""
	var previous := entry(campaign, "1:2")
	if previous.get("from") != 1 or previous.get("to") != 2: return ""
	if row.get("body_id") != previous.get("body_id") or row.get("tribe_id") != previous.get("tribe_id"): return ""
	if row.get("species_id") != campaign.get("player_species_id") or row.get("faction_id") != campaign.get("player_faction_id"): return ""
	return row.focus

static func rate(focus: String, kind: String, village: Dictionary) -> float:
	var stations: Dictionary = village.get("economy", {}).get("stations", {})
	if kind == "ore" and focus == MINING and stations.has("mine"): return RATE
	if kind == "smelt" and focus == POWER and stations.has("wind_generator") and stations.has("smelter"): return RATE
	return 1.0
