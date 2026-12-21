extends "res://creatures/ai/hunting_brain.gd"
## Ambient same-species play after danger, needs and explicit player attention.
## Uses the existing sensing batch; no new population owner or global search.
const PlaySession = preload("res://creatures/ai/wildlife_play_session.gd")
const FamilyGame = preload("res://creatures/ai/wildlife_family_game.gd")
const PlayText = preload("res://core/localization/ui_text.gd")
const PLAY_INTENTS: Array[String] = ["play_approach", "play_greet", "play_play", "play_rest"]
const PLAY_ROLES: Array[String] = ["grazer", "forager", "climber", "predator", "scavenger"]
const CANDIDATE_BUDGET: int = 8
const SEARCH_RANGE: float = 7.0
const WATCH_RANGE := 12.5
const PLAY_LABELS: Dictionary = {"play_approach": "WILDLIFE_PLAY_APPROACH", "play_greet": "WILDLIFE_PLAY_GREET", "play_play": "WILDLIFE_PLAY_ACTIVE", "play_rest": "WILDLIFE_PLAY_REST"}

var social_memory := preload("res://creatures/ai/wildlife_social_memory.gd").new()
var _play_session: RefCounted
var _play_cooldown: float = 0.0
var _play_search: float = 0.0
var _play_cursor: int = 0
var _play_examined: int = 0
var _play_last_reason: String = ""
var _play_saves: Node

func _ready() -> void:
	super._ready()
	social_memory.restore(_needs, play_key())
	_play_cooldown = 5.0 + float(posmod(individual_seed, 9)) * 0.5
	_play_search = float(posmod(individual_seed, 7)) * 0.13
	_play_saves = get_node("/root/SaveGameService")
	_play_saves.game_loaded.connect(_reset_play)

func _exit_tree() -> void:
	_stop_play("removed")
	if is_instance_valid(_play_saves) and _play_saves.game_loaded.is_connected(_reset_play):
		_play_saves.game_loaded.disconnect(_reset_play)
	super._exit_tree()

func _reset_play(_path: String) -> void:
	_stop_play("loaded")
	# The inherited needs loader is connected first and has already switched
	# to the current body's record. Nothing is carried over from a previous save.
	social_memory.restore(_needs, play_key())
	_play_cooldown = 5.0 + float(posmod(individual_seed, 9)) * 0.5
	_play_search = 1.0
	_play_cursor = 0

func _physics_process(delta: float) -> void:
	# The inherited movement predates simulation-speed pause; do not allow an
	# active play pair to keep walking while its session/needs clock is frozen.
	var dt: float = GameState.simulation_delta(delta)
	if get_tree().paused or dt <= 0.0: return
	_play_cooldown = maxf(0.0, _play_cooldown - dt)
	_play_search = maxf(0.0, _play_search - dt)
	if _play_session != null:
		if not play_available(): _stop_play("priority")
		elif not _ground_before_moving(): _stop_play("unloaded")
		else: _play_session.advance(self, dt, Engine.get_physics_frames())
	super._physics_process(delta)
	if _play_session != null and not play_available(): _stop_play("priority")
	if _play_session != null and _play_session.facing_partner(self):
		var other: Node3D = _play_session.partner(self)
		if is_instance_valid(other):
			var local: Vector3 = global_basis.inverse() * (other.global_position - global_position)
			_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-local.x, -local.z) + _play_session.watch_angle(self), 1.0 - exp(-4.5 * dt))

func play_available() -> bool:
	if not is_inside_tree() or is_queued_for_deletion() or is_dead or not is_physics_processing(): return false
	if GameState.current_phase not in [0, 1] or ecological_role not in PLAY_ROLES: return false
	if str(_campaign_identity.get("body_id", "")) != GameState.active_body_id: return false
	if get_health_ratio() < 0.70 or _threat_timer > 0.0 or _memory > 0.0 or _returning: return false
	if _intent not in ["rest", "wander", "herd"] and _intent not in PLAY_INTENTS: return false
	# Only brief, calm encounters for nestmates near the hunger threshold.
	if ai_state == "unloaded" or wild_rank == "beast": return false
	var minimum := 50.0 if not colony_id.is_empty() else 60.0
	if satiety < minimum or hydration < minimum: return false
	if bool(_needs.get("seeking", false)) or bool(_drinking.get("seeking", false)): return false
	if _meal_rest > 0.0 or _water_rest > 0.0: return false
	var social: Node = get_node_or_null("SocialBehavior")
	if social != null and float(social.get("attention_remaining")) > 0.0: return false
	return true

func _sense() -> void:
	super._sense()
	if get_tree().paused or GameState.simulation_delta(1.0) <= 0.0: return
	if _play_session != null:
		if _play_session.guarding(self) and _warn_partner(): return
		if not _play_session.valid() or _play_session == null: return
		var other: Node3D = _play_session.partner(self)
		if not Steering.clear_sight(self, other) or Steering.ground(other, other.global_position).is_empty():
			_stop_play("occluded_or_unloaded")
			return
	elif _play_search <= 0.0 and _play_cooldown <= 0.0 and play_available():
		_play_search = 1.0
		_find_play_partner()
	if _play_session != null:
		_intent = "play_" + _play_session.stage

# An alert grazer can spot predators beyond the ordinary nine metres. Only
# the pair flees, using one observed point. Neither gets a live target to track.
func _warn_partner() -> bool:
	if ecological_role == "predator" or _threat_timer > 0.0 or _returning: return false
	var other: Node3D = _play_session.partner(self)
	if not is_instance_valid(other) or not other.play_available() or other._play_session != _play_session: return false
	if global_position.distance_to(other.global_position) > PlaySession.MAX_DISTANCE or not Steering.clear_sight(self, other): return false
	for i in mini(_sensed_neighbors.size(), CANDIDATE_BUDGET):
		var animal: Node3D = _sensed_neighbors[i]
		if not is_instance_valid(animal) or animal.get("ecological_role") != "predator" or animal.get("is_dead") == true: continue
		if not animal.is_physics_processing() or animal.is_queued_for_deletion() or not can_perceive(animal, minf(WATCH_RANGE, sight_range)): continue
		var point := animal.global_position
		_stop_play("warning")
		_flee_warning(point)
		other._flee_warning(point)
		audio_event.emit(&"warn")
		return true
	return false

func _flee_warning(point: Vector3) -> void:
	_target = null
	_last_seen = point
	_memory = MEMORY_SECONDS
	_intent = "flee"
	_sense_remaining = SENSE_INTERVAL
	_steer_remaining = 0.0

func _find_play_partner() -> void:
	_play_examined = 0
	var nearest: Node3D
	var best := INF
	var count: int = _sensed_neighbors.size()
	for offset in range(mini(CANDIDATE_BUDGET, count)):
		var other: Node3D = _sensed_neighbors[(_play_cursor + offset) % count]
		_play_examined += 1
		if not is_instance_valid(other) or not other.has_method("play_available") or not other.play_available(): continue
		if other._play_session != null or other._play_cooldown > 0.0: continue
		if not _same_play_species(other): continue
		var distance := global_position.distance_to(other.global_position)
		var affinity := social_memory.familiarity(self, other)
		var radius := minf(sight_range, PlaySession.REUNION_RANGE) if affinity > 0 else SEARCH_RANGE
		var score := distance - minf(1.5, 0.6 * affinity)
		# A nearby unaccompanied calf gets first chance at a new adult.
		if affinity == 0 and not colony_id.is_empty() and other.colony_id == colony_id \
				and (wild_rank == "young") != (other.wild_rank == "young"):
			score -= 1.15
		if score >= best or not can_perceive(other, radius): continue
		if not Steering.ground(other, other.global_position).is_empty():
			nearest = other
			best = score
	_play_cursor = (_play_cursor + CANDIDATE_BUDGET) % maxi(count, 1)
	if nearest == null: return
	# Recheck both sides at the atomic assignment point. SceneTree execution is
	# sequential; an existing session can never be stolen by a third animal.
	if not play_available() or not nearest.play_available() or nearest._play_session != null: return
	# Alpha and catalog animals can have much wider colliders than ordinary
	# wildlife. Use actual capsule radii instead of the default species size.
	var family: bool = not colony_id.is_empty() and colony_id == nearest.colony_id
	var quiet := minf(minf(satiety, hydration), minf(nearest.satiety, nearest.hydration)) < 60.0
	var routine := FamilyGame.select(self, nearest, quiet) if GameState.current_phase == 0 else ""
	var session: PlaySession
	if routine.is_empty():
		session = PlaySession.new()
		routine = social_memory.choose(self, nearest, family, quiet)
	else:
		session = FamilyGame.new()
	session.configure(self, nearest, maxf(2.4, _body_radius + float(nearest._body_radius) + 1.50), routine)
	_play_session = session
	nearest._play_session = session
	nearest._sense_remaining = 0.0
	_steer_remaining = 0.0
	nearest._steer_remaining = 0.0

func play_key() -> String:
	return str(_campaign_identity.get("object_id", ""))

func invite_singer(session: RefCounted) -> void:
	if colony_id.is_empty() or session != _play_session: return
	var other: Node3D = session.partner(self)
	for i in mini(_sensed_neighbors.size(), CANDIDATE_BUDGET):
		var candidate: Node3D = _sensed_neighbors[i]
		if not is_instance_valid(candidate) or candidate == other or not candidate.has_method("play_available"): continue
		if candidate.colony_id != colony_id or not _same_play_species(candidate): continue
		if candidate._play_session != null or candidate._play_cooldown > 0.0 or not candidate.play_available(): continue
		if global_position.distance_to(candidate.global_position) < 1.8 or other.global_position.distance_to(candidate.global_position) < 1.8: continue
		if not can_perceive(candidate, SEARCH_RANGE) or not Steering.clear_sight(candidate, other): continue
		if Steering.ground(candidate, candidate.global_position).is_empty(): continue
		session.guest = weakref(candidate)
		candidate._play_session = session
		candidate._sense_remaining = 0.0
		candidate._steer_remaining = 0.0
		return

func _same_play_species(other: Node3D) -> bool:
	if other.get_world_3d() != get_world_3d() or other == self: return false
	# Stable species/body IDs disambiguate equal seeds on different planets.
	return not str(_campaign_identity.get("species_id", "")).is_empty() \
		and _campaign_identity.get("species_id") == other._campaign_identity.get("species_id") \
		and _campaign_identity.get("body_id") == other._campaign_identity.get("body_id")

func _stop_play(reason: String) -> void:
	if _play_session != null: _play_session.cancel(reason, self)

func remember_partner(other: Node3D, activity: String) -> void:
	if not _same_play_species(other) or _campaign_identity.get("body_id") != GameState.active_body_id: return
	social_memory.remember(other.play_key(), activity)
	social_memory.persist(_needs, play_key())

func play_session_ended(session: RefCounted, reason: String) -> void:
	if session != _play_session: return
	if reason == "complete" and not session.is_guest(self):
		var partner: Node3D = session.partner(self)
		if is_instance_valid(partner): remember_partner(partner, session.routine)
	get_node("ExpressionBehavior").emotion.end_exchange()
	get_node("ExpressionBehavior").request_sample()
	_play_session = null
	_play_last_reason = reason
	_play_cooldown = 12.0 + float(posmod(individual_seed, 11))
	_sense_remaining = 0.0
	_steer_remaining = 0.0
	if _intent in PLAY_INTENTS:
		_intent = "rest"
		_wander_direction = Vector3.ZERO
		_steered = Vector3.ZERO
		velocity = velocity.project(up_direction)
	if ai_state in PLAY_INTENTS: ai_state = "rest"

func _desired_heading() -> Vector3:
	if _play_session != null and _intent in PLAY_INTENTS: return _play_session.heading(self)
	return super._desired_heading()

func get_expression_context() -> Dictionary:
	var context: Dictionary = super.get_expression_context()
	if _play_session != null and _intent in PLAY_INTENTS and play_available():
		var other: Node3D = _play_session.partner(self)
		if is_instance_valid(other):
			var offset: Vector3 = _visual_root.global_basis.inverse() * (other.global_position - global_position)
			context["look_yaw"] = atan2(-offset.x, -offset.z)
			_play_session.expression(self, context)
	return context

func get_inspection_data() -> Dictionary:
	var data: Dictionary = super.get_inspection_data()
	if PLAY_LABELS.has(ai_state):
		var key: String = _play_session.description_key(self) if _play_session != null else ""
		data["ai_description"] = PlayText.text(PLAY_LABELS[ai_state] if key.is_empty() else key)
		if _play_session != null and not _play_session.is_guest(self) and _play_session.familiar:
			data["bond"] = PlayText.text("WILD_BONDED" if _play_session.bond >= 2 else "WILD_KNOWN")
	return data

func get_ai_debug_state() -> Dictionary:
	var data: Dictionary = super.get_ai_debug_state()
	data["play"] = {"active": _play_session != null, "cooldown": _play_cooldown, "last_reason": _play_last_reason, "candidates_examined": _play_examined}
	if _play_session != null:
		var other: Node3D = _play_session.partner(self)
		data.play.merge({"stage": _play_session.stage, "routine": _play_session.routine, "familiar": _play_session.familiar, "guest": _play_session.is_guest(self), "elapsed": _play_session.elapsed, "partner": str(other._campaign_identity.get("object_id", "")) if is_instance_valid(other) else ""})
	return data
