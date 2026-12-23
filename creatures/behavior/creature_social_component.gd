extends Node

const FRIEND_RANGE: float = 6.0
const SOCIAL_TRUST: Array[float] = [35.0, 70.0, 100.0]
const SOCIAL_ACTIONS: Array[String] = ["Ruhig beobachten", "Behutsam annähern", "Auf das Tier antworten"]
const HELP_COST: float = 12.0
const HELP_HEALTH: float = 0.30
const Space = preload("res://world/surface/gameplay_space.gd")

const Text = preload("res://core/localization/ui_text.gd")

var creature: CharacterBody3D
var call_range := FRIEND_RANGE
var _invited := false
var _answer_caller: WeakRef
var _answer_delay := 0.0
var _answer_reach := 0.0
var attention_remaining: float = 0.0
var help_cooldown: float = 0.0
var greet_cooldown: float = 0.0
var response_remaining: float = 0.0
var attention_actor: Node3D
var presentation_relation: String = "wild"
var _save_service: Node


func _ready() -> void:
	creature = get_parent()
	_restore()


func _enter_tree() -> void:
	_save_service = get_node("/root/SaveGameService")
	_save_service.game_loaded.connect(_on_game_loaded)


func _on_game_loaded(_path: String) -> void:
	# A previous listener can detach this actor during the same load emission.
	if is_inside_tree() and not is_queued_for_deletion(): _restore()


func _exit_tree() -> void:
	if is_instance_valid(_save_service) and _save_service.game_loaded.is_connected(_on_game_loaded):
		_save_service.game_loaded.disconnect(_on_game_loaded)


func _process(delta: float) -> void:
	var dt: float = get_node("/root/GameState").simulation_delta(delta)
	if get_tree().paused or dt <= 0.0: return
	attention_remaining = maxf(attention_remaining - dt, 0.0)
	help_cooldown = maxf(help_cooldown - dt, 0.0)
	greet_cooldown = maxf(greet_cooldown - dt, 0.0)
	response_remaining = maxf(response_remaining - dt, 0.0)
	if _answer_caller != null:
		_answer_delay -= dt
		if _answer_delay <= 0.0:
			var caller: Node3D = _answer_caller.get_ref()
			_answer_caller = null
			# The second voice has its own needs, vision and danger checks.
			if is_instance_valid(caller) and creature.play_available() and creature._play_session == null:
				_respond(caller, _answer_reach, 2.45, &"friend")


func entry() -> Dictionary:
	var data: Dictionary = get_node("/root/ProgressionService").get_creature_encounter(
		creature.get_campaign_identity(), creature.ecological_role, creature.individual_seed)
	if data.has("social_response_until_ms"):
		data["social_response_until_ms"] = int(data["social_response_until_ms"])
	presentation_relation = str(data.get("relation", "wild"))
	return data


func _restore() -> void:
	_invited = false
	_answer_caller = null
	var data: Dictionary = entry()
	if data.is_empty(): return
	creature.current_health = creature.maximum_health * float(data["health_ratio"])
	creature.is_dead = data["dead"]
	creature.carcass_food_remaining = data["carcass_food"]
	attention_remaining = 0.0
	attention_actor = null
	greet_cooldown = 0.0
	help_cooldown = 0.0
	# A streamed actor/load must not erase a deliberate action's response. The
	# existing persisted simulation clock stops during pause and closed games.
	response_remaining = maxf(float(data.get("social_response_until_ms", 0)) / 1000.0 - _campaign_seconds(), 0.0)
	creature._threat_timer = 0.0
	if creature.is_dead:
		creature.velocity = Vector3.ZERO


func can_reach(actor: Node, reach: float = FRIEND_RANGE) -> bool:
	if not is_instance_valid(actor) or not actor is Node3D or not actor.is_inside_tree() or actor.is_queued_for_deletion() or not actor.is_in_group(&"player") or actor.is_dead or creature.is_dead:
		return false
	if get_tree().paused or not actor.is_physics_processing() or get_node("/root/GameState").current_phase != 0:
		return false
	if get_node("/root/GameState").simulation_delta(1.0) <= 0.0:
		return false
	if actor.global_position.distance_to(creature.global_position) > reach:
		return false
	if not actor.has_method("_has_clear_line_of_sight"):
		return false
	return actor._has_clear_line_of_sight(creature, actor.global_position + Space.up(actor, actor.global_position) * 0.7,
		creature.global_position + Space.up(creature, creature.global_position) * 0.7)


func hear_call(actor: Node3D, reach: float, duration: float) -> bool:
	if not _respond(actor, reach, duration, &"contact"): return false
	_invited = true
	# Only a pair already playing together answers. The second answer cannot
	# relay the call again or grant trust, progress or control of a third animal.
	var session: RefCounted = creature.get("_play_session")
	if session != null and session.familiar and session.active() and not session.is_guest(creature):
		var other: Node3D = session.partner(creature)
		if is_instance_valid(other) and other.play_available() and other._play_session == session:
			other.get_node("SocialBehavior")._queue_answer(actor, reach)
	return true

func approach_heading() -> Vector3:
	# A return call from a playmate never pulls a second animal out of its activity.
	if not _invited or not is_instance_valid(attention_actor) or attention_remaining <= 0.0: return Vector3.ZERO
	var toward := (attention_actor.global_position - creature.global_position).slide(creature.up_direction)
	if toward.length() <= 2.85:
		_invited = false
		return Vector3.ZERO
	return toward.normalized()


func _queue_answer(actor: Node3D, reach: float) -> void:
	if not can_reach(actor, reach): return
	_answer_caller = weakref(actor)
	_answer_delay = 0.62 + 0.06 * posmod(creature.individual_seed, 4)
	_answer_reach = reach

func _respond(actor: Node3D, reach: float, duration: float, sound: StringName) -> bool:
	if not can_reach(actor, reach) or creature._threat_timer > 0.0: return false
	var relation := entry()
	if creature.get("wild_rank") == "beast" or relation.is_empty() or relation.player_harmed or relation.relation == "hostile": return false
	if creature.get_expression_context().get("intent", "") in ["alert", "chase", "unloaded"]: return false
	_answer_caller = null
	_invited = false
	call_range = reach
	attention_actor = actor
	attention_remaining = duration
	creature.react_expression("greet")
	creature.audio_event.emit(sound)
	return true


func social_status(data: Dictionary = {}) -> Dictionary:
	if data.is_empty(): data = entry()
	var step: int = 0
	while step < SOCIAL_TRUST.size() and float(data.get("trust", 0.0)) >= SOCIAL_TRUST[step]:
		step += 1
	var temperament: int = posmod(creature.individual_seed, 3)
	var action: String = SOCIAL_ACTIONS[mini(step, 2)]
	if step == 2 and temperament == 0: action = "Spielgeste erwidern"
	return {"step": step, "action": action, "playful": step == 2 and temperament == 0,
		"temperament": ["neugierig", "vorsichtig", "zurückhaltend"][temperament],
		"ready": response_remaining <= 0.0,
		"response_remaining": response_remaining}


func befriend(actor: Node, delta: float = 0.1, playful: bool = false, answered_song := false) -> Dictionary:
	if creature.get("wild_rank") == "beast": return _failure(Text.text("AW_UNTAMED"))
	if creature.get("wild_rank") == "alpha" and not answered_song: return _failure(Text.text("AW_ALPHA_SONG"))
	# One call is one deliberate action. Frame duration can never grow trust.
	if get_node("/root/GameState").simulation_delta(1.0) <= 0.0:
		return _failure("Die Welt ist gerade angehalten.")
	if not can_reach(actor) or not is_finite(delta) or delta <= 0.0 or delta > 0.25:
		return _failure("Komm näher und halte Sichtkontakt.")
	var data: Dictionary = entry()
	if data.is_empty(): return _failure("Begegnungsdaten konnten nicht geladen werden.")
	if data["relation"] == "ally":
		return _failure("Diese Kreatur ist bereits mit dir befreundet.")
	if data["relation"] == "hostile" or data["player_harmed"] or creature._threat_timer > 0.0:
		return _failure("Diese Kreatur fühlt sich bedroht und lässt sich nicht befreunden.")
	if creature.get_expression_context().get("intent", "rest") in ["flee", "alert", "chase"]:
		return _failure("Warte, bis das Tier wieder ruhig ist.")
	if response_remaining > 0.0:
		return _failure("Das Tier reagiert noch. Beobachte es einen Moment.")
	var status: Dictionary = social_status(data)
	var step: int = status.step
	if (step == 0 and playful) or (step == 2 and playful != status.playful) or (step == 1 and playful and status.temperament != "neugierig"):
		# A rushed or mismatched gesture is rejected. The real threat state makes
		# the refusal visible through the existing AI/expression pipeline.
		# Refusal also keeps its quiet interval through save/load or unloading.
		data["social_response_until_ms"] = ceili((_campaign_seconds() + 2.0) * 1000.0)
		var refused: Dictionary = get_node("/root/ProgressionService").store_creature_encounter(data)
		if not refused.get("ok", false):
			return _failure("Speichern fehlgeschlagen. Befreunden kann erneut versucht werden.")
		response_remaining = 2.0
		creature._threat = actor
		creature._threat_timer = 2.0
		attention_remaining = 0.0
		return _failure("Das Tier weicht zurück. Warte, bis es wieder ruhig ist.")
	var multiplier: float = actor.get_behavior_multiplier("befriend_efficiency")
	data["trust"] = maxf(float(data["trust"]), SOCIAL_TRUST[step])
	var completed: bool = float(data["trust"]) >= 100.0
	var response: float = 0.0 if completed else (1.4 + 0.45 * float(posmod(creature.individual_seed, 3))) / maxf(multiplier, 0.1)
	if completed:
		data.erase("social_response_until_ms")
	else:
		# Integer milliseconds survive the existing JSON readers exactly. Rounding
		# up adds at most 1 ms and can never shorten the required quiet interval.
		data["social_response_until_ms"] = ceili((_campaign_seconds() + response) * 1000.0)
	var context := {"target_relation": data["relation"]}
	if completed:
		data["relation"] = "ally"
	var result: Dictionary = get_node("/root/ProgressionService").store_creature_encounter(
		data, completed, "befriended" if completed else "", context)
	if not result["ok"]:
		return _failure("Speichern fehlgeschlagen. Befreunden kann erneut versucht werden.")
	attention_actor = actor as Node3D
	presentation_relation = str(data["relation"])
	attention_remaining = 2.5
	if actor.has_method("return_greeting"): actor.return_greeting(creature)
	if completed:
		creature._threat_timer = 0.0
		creature.react_expression("friend")
		creature.audio_event.emit(&"friend")
		actor.show_gameplay_message(Text.text("CHORUS_FRIEND"), 3.5)
	else:
		# Individual temperament changes the observation interval; Offenheit
		# shortens it without changing the number of meaningful actions.
		response_remaining = response
		creature.react_expression("greet")
		creature.audio_event.emit(&"contact")
		actor.show_gameplay_message("%s · Tier %s · Reaktion abwarten (%d/3)." % [status.action, status.temperament, step + 1])
	return {"ok": true, "completed": completed, "trust": data["trust"], "step": step + 1}


func _campaign_seconds() -> float:
	return float(get_node("/root/GameState").campaign.data.get("elapsed_seconds", 0.0))


func sharing_cost(actor: Node, relation: String) -> float:
	if relation != "ally": return HELP_COST
	return HELP_COST * (2.0 - float(actor.get_behavior_multiplier("sharing_saving")))


func help(actor: Node) -> Dictionary:
	if creature.get("wild_rank") == "beast": return _failure(Text.text("AW_UNTAMED"))
	if not can_reach(actor, 3.6):
		return _failure("Zum Helfen näher herangehen und Sichtkontakt halten.")
	var data: Dictionary = entry()
	if data.is_empty(): return _failure("Begegnungsdaten konnten nicht geladen werden.")
	if help_cooldown > 0.0:
		return _failure("Einen Moment warten.")
	if data["relation"] == "hostile" or data["player_harmed"]:
		return _failure("Selbst verursachte Not bringt keine Hilfe-Belohnung.")
	if float(data["health_ratio"]) >= 1.0 or data["need_origin"] not in ["environment", "third_party"]:
		return _failure("Diese Kreatur benötigt gerade keine Hilfe.")
	var cost := sharing_cost(actor, data.relation)
	if actor.current_hunger < cost + 10.0:
		return _failure(Text.format_text("INSTINCT_MEAL_SHARE", {"amount": roundi(cost + 10.0)}))
	var multiplier: float = actor.get_behavior_multiplier("ally_support_efficiency") if data["relation"] == "ally" else 1.0
	data["health_ratio"] = minf(float(data["health_ratio"]) + HELP_HEALTH * multiplier, 1.0)
	var context := {"target_relation": data["relation"], "need_origin": data["need_origin"]}
	var completed: bool = float(data["health_ratio"]) >= 1.0
	if completed:
		data["need_origin"] = "none"
	var before_hunger: float = actor.current_hunger
	actor.current_hunger -= cost
	var result: Dictionary = get_node("/root/ProgressionService").store_creature_encounter(
		data, true, "helped" if completed else "", context)
	if not result["ok"]:
		actor.current_hunger = before_hunger
		return _failure("Speichern fehlgeschlagen. Deine Sättigung wurde zurückgegeben.")
	creature.current_health = creature.maximum_health * float(data["health_ratio"])
	help_cooldown = 0.8
	attention_remaining = 1.2
	attention_actor = actor as Node3D
	creature.react_expression("help")
	actor._update_hud()
	actor.show_gameplay_message(Text.format_text("INSTINCT_RECOVERED" if completed else "INSTINCT_HEALED",
		{"health": roundi(float(data.health_ratio) * 100.0), "cost": roundi(cost)}))
	return {"ok": true, "completed": completed, "health_ratio": data["health_ratio"]}


func expression_context(player: Node3D) -> Dictionary:
	var attention: bool = attention_remaining > 0.0 and is_instance_valid(attention_actor) and can_reach(attention_actor, call_range)
	var near: bool = presentation_relation == "ally" and is_instance_valid(player) and can_reach(player, 3.6)
	return {"attention": attention, "friendly_near": near, "target": attention_actor if attention else player if near else null}


func greet(actor: Node) -> Dictionary:
	# A repeatable gesture, with no extra trust, healing or point payout.
	if not can_reach(actor, 3.6) or greet_cooldown > 0.0 or creature._threat_timer > 0.0 or get_node("/root/GameState").simulation_delta(1.0) <= 0.0:
		return _failure(Text.text("EXPRESSION_GREET_UNAVAILABLE"))
	if creature.get_expression_context().get("intent", "rest") in ["flee", "alert", "chase"]:
		return _failure(Text.text("EXPRESSION_GREET_UNAVAILABLE"))
	if entry().get("relation", "wild") != "ally":
		return _failure(Text.text("EXPRESSION_GREET_UNAVAILABLE"))
	greet_cooldown = 3.0
	attention_remaining = 1.4
	if actor.has_method("return_greeting"): actor.return_greeting(creature)
	attention_actor = actor as Node3D
	creature.react_expression("greet")
	creature.audio_event.emit(&"friend")
	return {"ok": true, "message": Text.text("EXPRESSION_GREET_OK")}


## The first attack freezes its cause. Betrayal can never become a rewarded hunt.
func receive_player_attack(damage: float, actor: Node) -> bool:
	if not can_reach(actor, actor.bite_reach + 0.35) or not is_finite(damage) or damage <= 0.0:
		return false
	var data: Dictionary = entry()
	if data.is_empty(): return false
	if str(data["conflict_relation"]).is_empty():
		if data["relation"] == "hostile":
			data["conflict_relation"] = "hostile"
			data["conflict_reason"] = "self_defense"
		elif data["relation"] == "wild" and actor.get_diet_affinity("meat") > 0.05:
			data["conflict_relation"] = "prey"
			data["conflict_reason"] = "hunt"
		else:
			data["conflict_relation"] = data["relation"]
			data["conflict_reason"] = "unprovoked"
	data["player_harmed"] = true
	data["need_origin"] = "player"
	data["relation"] = "hostile"
	data["trust"] = 0.0
	data.erase("social_response_until_ms")
	response_remaining = 0.0
	data["health_ratio"] = maxf(float(data["health_ratio"]) - damage / creature.maximum_health, 0.0)
	data["dead"] = float(data["health_ratio"]) == 0.0
	if data["dead"]:
		data["carcass_food"] = clampf(creature.maximum_health * 0.55, 20.0, 90.0)
	var result: Dictionary = get_node("/root/ProgressionService").store_creature_encounter(data, true,
		"won" if data["dead"] else "", {"target_relation": data["conflict_relation"], "conflict_reason": data["conflict_reason"]})
	if not result["ok"]:
		actor.show_gameplay_message("Treffer nicht gespeichert. Angriff wurde zurückgenommen.")
		return false
	creature.current_health = creature.maximum_health * float(data["health_ratio"])
	creature._threat = actor
	creature._threat_timer = creature.threat_memory_seconds
	attention_remaining = 0.0
	presentation_relation = "hostile"
	creature.react_expression("hurt")
	if data["dead"]:
		creature._die(actor)
		get_node("/root/SaveGameService").schedule_autosave(0.1)
	else:
		actor.show_gameplay_message("Treffer · %.1f Schaden · %d/%d Gesundheit" % [damage, roundi(creature.current_health), roundi(creature.maximum_health)])
	if creature.has_method("show_behavior_hit"):
		creature.show_behavior_hit()
	return true


func controls_movement() -> bool:
	if get_node("/root/GameState").current_phase != 0:
		return false
	# A real attack interrupts attention immediately, before the next AI sense.
	# Keep saved trust/relationships; only the transient movement lock is released.
	if attention_remaining > 0.0 and (creature._threat_timer > 0.0 or (attention_actor != null and not can_reach(attention_actor, call_range))):
		attention_remaining = 0.0
		attention_actor = null
	if attention_remaining <= 0.0:
		_invited = false
		call_range = FRIEND_RANGE
	if attention_remaining > 0.0:
		creature._wander_direction = Vector3.ZERO
		return true
	if entry().get("relation") != "ally":
		return false
	if creature._threat_timer > 0.0 and is_instance_valid(creature._threat) and not creature._threat.is_in_group(&"player"):
		return false
	# Friends keep their natural wandering but no longer flee/attack the player.
	# Nest membership and companion commands belong to the separate group workstream.
	return true


func record_external_damage(attacker: Node) -> void:
	if get_node("/root/GameState").current_phase == 1:
		get_node("/root/ProgressionService").store_fauna_health(
			creature.get_campaign_identity()["object_id"], creature.get_health_ratio(), creature.is_dead, creature.carcass_food_remaining)
		return
	if get_node("/root/GameState").current_phase != 0:
		return
	var data: Dictionary = entry()
	if data.is_empty(): return
	data["health_ratio"] = creature.get_health_ratio()
	data["dead"] = creature.is_dead
	data["carcass_food"] = creature.carcass_food_remaining
	# Unknown causes do not manufacture a help reward. A future ecology producer
	# supplies its real wildlife attacker through the existing combat interface.
	if not data["player_harmed"]:
		data["need_origin"] = "third_party" if is_instance_valid(attacker) and attacker.is_in_group(&"wildlife") else "none"
	get_node("/root/ProgressionService").store_creature_encounter(data)


func store_carcass() -> bool:
	if get_node("/root/GameState").current_phase == 1:
		return get_node("/root/ProgressionService").store_fauna_health(creature.get_campaign_identity()["object_id"], creature.get_health_ratio(), creature.is_dead, creature.carcass_food_remaining, true)
	var data: Dictionary = entry()
	if data.is_empty(): return false
	data["carcass_food"] = creature.carcass_food_remaining
	return get_node("/root/ProgressionService").store_creature_encounter(data, true).get("ok", false)


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "message": message}
