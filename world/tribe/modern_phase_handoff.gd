extends RefCounted
## A second, distinct handoff over the same settlement collection.
const Medieval = preload("res://world/tribe/medieval_phase_handoff.gd")
const Focus = preload("res://core/progression/modern_focus.gd")
const Text = preload("res://core/localization/ui_text.gd")
const FROM := 2
const TO := 3

static func owns_origin(campaign: Dictionary, body_id: String) -> bool:
	return Focus.entry(campaign, "1:2").get("body_id") == body_id and Medieval.has_committed_handoff(campaign)

static func blockers(state: Node) -> Array[String]:
	var runtime := state.get_tree().get_first_node_in_group(&"tribe_controller")
	if int(state.current_phase) != FROM or not state.campaign.data.pending_transition.is_empty() or state.get_node("/root/SaveGameService").is_phase_transition_active():
		return [Text.text("EPOCH_MODERN_SEQUENCE")]
	if runtime == null or not runtime.has_method("modern_runtime_available") or not runtime.modern_runtime_available():
		return [Text.text("EPOCH_MODERN_RETURN")]
	var progress: Dictionary = state.get_node("/root/ProgressionService").get_tribal_economy_progress()
	var facts := Medieval.Civilization.describe(state.campaign.data, state.active_body_id, FROM, TO, progress, false, true)
	var missing: Array[String] = []
	for row: Dictionary in facts.requirements:
		if not row.met: missing.append(Text.text("PATH_REQUIREMENT_MODERN_" + str(row.id).to_upper()))
	return missing

static func confirmed_handoff(state: Node, token: String) -> Dictionary:
	var runtime := state.get_tree().get_first_node_in_group(&"tribe_controller")
	if runtime == null or not runtime.has_method("confirmed_modern_handoff"): return {}
	return runtime.confirmed_modern_handoff(token)

static func install(campaign: Dictionary, body_id: String, handoff: Dictionary) -> String:
	if not owns_origin(campaign, body_id) or handoff.size() != 5 or handoff.get("focus") not in Focus.OPTIONS:
		return Text.text("EPOCH_MODERN_SEQUENCE")
	var body: Dictionary = campaign.bodies[body_id]
	if Medieval.Settlements.ids(body).size() < 2: return Text.text("PATH_REQUIREMENT_MODERN_SETTLEMENTS")
	var origin := handoff.duplicate()
	origin.erase("focus")
	return Medieval.install(campaign, body_id, origin)

static func receipt(handoff: Dictionary) -> Dictionary:
	return handoff.merged({"version": Focus.VERSION})

static func has_committed_handoff(campaign: Dictionary) -> bool:
	var row := Focus.entry(campaign, "2:3")
	if row.size() != 10 or Focus.read(campaign, TO).is_empty(): return false
	var body_id := str(row.get("body_id", ""))
	return owns_origin(campaign, body_id) and Medieval.Settlements.ids(campaign.bodies[body_id]).size() >= 2

static func unsupported(campaign: Dictionary) -> bool:
	var row := Focus.entry(campaign, "2:3")
	return not row.is_empty() and (row.get("version") != Focus.VERSION or row.get("focus") not in Focus.OPTIONS)
