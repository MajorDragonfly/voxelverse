extends RefCounted
## Versioned planning + hard runtime gates. Saved points/flags are never releases.
const Housing = preload("res://world/tribe/village_housing.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Text = preload("res://core/localization/ui_text.gd")
const VERSION: int = 3
const PHASES: Dictionary = {
	2: {"name": "Antike / Mittelalter", "action": "Jetzt in die Antike fortschreiten", "implemented": false,
		"requirements": [
			["housing", "Vier fertige Schlafplätze in Zelten oder Hütten am Heimatort", true],
			["craft", "Ein fertig hergestelltes Steinwerkzeug", true],
			["farming", "Ein angelegter Wurzelgarten mit tatsächlich nachgewachsener Nahrung", true],
			["supply", "Alle Bewohner 180 Spielsekunden mit erneuerbarer Nahrung und Wasser versorgen; jeder hat gegessen und getrunken; am Ende mindestens 12 Nahrung und 6 Wasser im Lager", true],
			["professions", "Mindestens zwei Bewohner erledigen in zwei Berufen jeweils drei erneuerbare Arbeits- und Lieferzyklen", true],
			["neighbors", "Mit mindestens zwei Bewohnern 6 Nahrung und 4 Holz an eine Nachbarfraktion deiner Spezies liefern und deren Unterkunft fertigstellen lassen; später alternativ das Dorf in einem abgeschlossenen Gruppenkonflikt verteidigen", true],
			["runtime", "Spielbares Mittelalter mit Siedlungsverwaltung, Handwerk, Wegen und Handel sowie geprüftem Speichern/Laden", false],
		]},
	3: {"name": "Neuzeit / Weltmacht", "action": "Jetzt in die Neuzeit fortschreiten", "implemented": false,
		"requirements": [
			["settlements", "Zwei eigene Siedlungen mit Wohnraum und 180 Spielsekunden gesicherter Nahrung und Wasserversorgung", true],
			["trade", "Eine begehbare Verbindung zwischen den Siedlungen transportiert insgesamt 30 Waren bis zum Ziellager", true],
			["industry", "Eine vollständige Rohstoffkette verarbeitet 12 Erz zu 6 Metall und daraus 3 nutzbare Werkzeuge", true],
			["energy", "Eine Energiequelle betreibt einen Arbeitsplatz für 30 Spielsekunden; Verbrauch und Erzeugung werden bilanziert", true],
			["institutions", "Ein regionales Abkommen mit dem Uferbund erfüllen", true],
			["runtime", "Spielbare Neuzeit mit Industrie, Energienetz, globalen Orten und Fraktionsverwaltung sowie geprüftem Speichern/Laden", false],
		]},
}

static func describe(campaign: Dictionary, body_key: String, current_phase: int, target: int, economy_progress: Dictionary = {}, runtime_available: bool = false, modern_runtime: bool = false) -> Dictionary:
	var rules: Dictionary = PHASES.get(target, {})
	if rules.is_empty():
		return {}
	var Settlements = preload("res://world/tribe/settlement_collection.gd")
	var body: Dictionary = campaign.get("bodies", {}).get(body_key, {})
	var village: Dictionary = Settlements.village(body, Settlements.origin_id(body))
	var owned: bool = not village.is_empty() and village.get("species_id") == campaign.get("player_species_id") and village.get("faction_id") == campaign.get("player_faction_id")
	var beds := Housing.beds(village) if owned else 0
	var facts: Dictionary = {"housing": owned and beds >= Housing.CAMP_BEDS,
		"craft": owned and int(village.get("tools", 0)) >= 1,
		"farming": owned and int(village.get("garden", 0)) >= 1 and int(village.get("grown", 0)) >= 1}
	for goal: String in ["supply", "professions"]:
		facts[goal] = owned and bool(economy_progress.get(goal, {}).get("met", false))
	for goal: String in ["settlements", "trade", "industry", "energy"]:
		facts[goal] = bool(economy_progress.get(goal, {}).get("met", false))
	var neighbor: Dictionary = campaign.get("bodies", {}).get(body_key, {}).get("tribal_neighbor", {})
	facts["neighbors"] = owned and not neighbor.is_empty() and Neighbor.validate(neighbor, village, campaign).is_empty() and Neighbor.progress(neighbor)["met"]
	var market := Neighbor.market_progress(neighbor if facts.neighbors else {})
	facts["institutions"] = current_phase >= 2 and facts.neighbors and market.met
	var implemented: bool = (target == 2 and runtime_available) or (target == 3 and modern_runtime)
	facts["runtime"] = implemented and owned
	var blockers: Array[String] = []
	var requirements: Array[Dictionary] = []
	for requirement: Array in rules["requirements"]:
		var progress: Dictionary = economy_progress.get(requirement[0], {}).duplicate(true)
		var title := str(requirement[1])
		if requirement[0] in ["housing", "craft", "farming", "neighbors"]:
			var counts := {"housing": [beds, Housing.CAMP_BEDS], "craft": [village.get("tools", 0), 1],
				"farming": [village.get("grown", 0), 1], "neighbors": [int(facts.neighbors), 1]}
			var pair: Array = counts[requirement[0]]
			progress = {"count": mini(int(pair[0]), int(pair[1])) if owned else 0, "required": pair[1]}
		if requirement[0] == "institutions":
			title = Text.text("NEIGHBOR_MARKET_OBJECTIVE")
			progress = market.duplicate(true)
			progress.met = facts.institutions
			progress.trips = mini(progress.trips, progress.required)
			progress.text = Text.text("NEIGHBOR_MARKET_ACTIVE") if progress.met else Text.format_text("NEIGHBOR_MARKET_PROGRESS", progress)
			if progress.met:
				var treaty := Neighbor.Barter.Council.facts(neighbor.barter)
				if treaty.allied: progress.text = Text.text("COUNCIL_ACTIVE")
				elif treaty.ready: progress.text = Text.text("COUNCIL_PACT_READY")
		requirements.append({"id": requirement[0], "text": title, "progress": progress, "supported": bool(requirement[2]) or (requirement[0] == "runtime" and implemented),
			"met": (bool(requirement[2]) or (requirement[0] == "runtime" and implemented)) and bool(facts.get(requirement[0], false))})
		if not requirements[-1].met:
			blockers.append(str(requirements[-1].text) + ("\n" + str(progress.get("text", "")) if not progress.is_empty() else ""))
	return {"version": VERSION, "target": target, "name": rules["name"], "action": rules["action"],
		"implemented": implemented, "available": implemented and target == current_phase + 1 and blockers.is_empty(), "requires_confirmation": true,
		"sequential": target == current_phase + 1, "requirements": requirements,
		"blockers": blockers,
		"retention": "Deine Spezies, Bewohner, Heimat, Gebäude, Vorräte, Aufträge, Entdeckungen und individuellen Tiere mit Besitz und Bindung bleiben erhalten. Der Wechsel benötigt eine ausdrückliche Bestätigung und einen vollständigen gemeinsamen Speicherstand."}

## Only a plan: calling this never spawns a settlement or promotes wildlife.
static func neighbor_plan(campaign: Dictionary, body_id: String, slot: int) -> Dictionary:
	if str(campaign.get("player_species_id", "")).is_empty() or str(campaign.get("player_faction_id", "")).is_empty() or body_id.is_empty() or slot < 0 or slot >= 16:
		return {}
	return {"contract": VERSION, "id": Ids.scoped("faction", str(campaign["player_species_id"]), body_id + ":neighbor:" + str(slot)),
		"species_id": campaign["player_species_id"], "body_id": body_id, "phase": 1,
		"technology": {}, "relation": "neutral", "status": "planned"}

static func validate_faction(faction: Dictionary, campaign: Dictionary) -> String:
	if faction.get("species_id") != campaign.get("player_species_id") or str(faction.get("species_id", "")).is_empty():
		return "Fremde Wildarten können keine Kulturfraktion bilden."
	if not faction.get("id") is String or faction["id"].is_empty() or faction["id"] == campaign.get("player_species_id"):
		return "Fraktion und Spezies benötigen getrennte Identitäten."
	if not faction.get("technology") is Dictionary or not preload("res://core/progression/behavior_catalog.gd").is_integer(faction.get("phase"), 1, 3):
		return "Eine Fraktion benötigt einen eigenen Technik- und Epochenstand."
	return ""

## Integration gate for the eventual transition adapter. Added fields are fine;
## existing bodies/extensions (including future D2 animal records) must survive.
static func validate_retention(before: Dictionary, after: Dictionary) -> String:
	for key: String in ["id", "player_species_id", "player_faction_id", "player_object_id"]:
		if not before.has(key) or before[key] != after.get(key):
			return "Epochenwechsel verändert eine bestehende Identität."
	for key: String in before:
		if key in ["recent_events", "event_cursors", "pending_transition", "completed_transitions"]:
			continue
		if not after.has(key) or not _retained(before[key], after[key]):
			return "Epochenwechsel verliert oder verändert Bestandsdaten: " + key
	return ""

static func _retained(before: Variant, after: Variant) -> bool:
	if before is Dictionary:
		if not after is Dictionary:
			return false
		for key: Variant in before:
			if not after.has(key) or not _retained(before[key], after[key]):
				return false
		return true
	return before == after
