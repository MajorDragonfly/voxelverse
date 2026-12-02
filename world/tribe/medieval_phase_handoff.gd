extends RefCounted
## Retains the existing economy; only the shared handoff adds its durable receipt.
const Civilization = preload("res://core/progression/civilization_contract.gd")
const Settlements = preload("res://world/tribe/settlement_collection.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const FROM: int = 1
const TO: int = 2

static func blockers(state: Node) -> Array[String]:
	var reasons: Array[String] = []
	var runtime: Node = state.get_tree().get_first_node_in_group(&"tribe_controller")
	if runtime == null or not runtime.has_method("medieval_blockers"):
		return ["Der spielbare Mittelalter-Anschluss ist noch nicht bereit."]
	reasons.assign(runtime.medieval_blockers())
	var progress: Dictionary = state.get_node("/root/ProgressionService").get_tribal_economy_progress()
	var description: Dictionary = Civilization.describe(state.campaign.data, str(state.active_body_id), FROM, TO, progress, reasons.is_empty())
	for requirement: Dictionary in description.requirements:
		if not requirement.met and requirement.id != "runtime": reasons.append(str(requirement.text))
	return reasons

static func confirmed_handoff(state: Node, token: String) -> Dictionary:
	var runtime: Node = state.get_tree().get_first_node_in_group(&"tribe_controller")
	if runtime == null or not runtime.has_method("confirmed_medieval_handoff"): return {}
	return runtime.confirmed_medieval_handoff(token)

static func install(campaign: Dictionary, body_id: String, handoff: Dictionary) -> String:
	var body: Dictionary = campaign.get("bodies", {}).get(body_id, {})
	var village: Dictionary = Settlements.village(body, Settlements.origin_id(body))
	if village.is_empty(): return "Dem Epochenwechsel fehlt seine bestehende Ursprungssiedlung."
	if handoff.size() != 4 or handoff.get("body_id") != body_id or handoff.get("tribe_id") != village.id \
		or handoff.get("species_id") != campaign.player_species_id or handoff.get("faction_id") != campaign.player_faction_id:
		return "Die bestätigte Siedlung oder ihr Besitzer hat sich geändert."
	if village.species_id != campaign.player_species_id or village.faction_id != campaign.player_faction_id:
		return "Nur die eigene Spezies und Fraktion kann fortschreiten."
	if body.has("settlements"):
		return Settlements.validate(body, campaign)
	return Settlements.Tribe.validate(village, body, campaign)

static func receipt(handoff: Dictionary) -> Dictionary:
	return {"tribe_id": handoff.tribe_id, "body_id": handoff.body_id}

static func has_committed_handoff(campaign: Dictionary) -> bool:
	var identity: String = Ids.scoped("transition", str(campaign.get("id", "")), "1:2")
	var saved: Dictionary = campaign.get("completed_transitions", {}).get(identity, {})
	if saved.get("id") != identity or saved.get("from") != FROM or saved.get("to") != TO or saved.get("confirmed") != true: return false
	var body: Dictionary = campaign.get("bodies", {}).get(str(saved.get("body_id", "")), {})
	var origin: Dictionary = Settlements.village(body, Settlements.origin_id(body))
	return not origin.is_empty() and saved.get("tribe_id") == origin.get("id") and origin.get("species_id") == campaign.get("player_species_id") and origin.get("faction_id") == campaign.get("player_faction_id")
