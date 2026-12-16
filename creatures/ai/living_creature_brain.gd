extends "res://creatures/ai/social_play_brain.gd"
## Encounter continuity above the existing needs, social and navigation layers.
## Bites have a cancellable wind-up; nest alarms never grant player rewards.
const WINDUP_SECONDS: float = 0.32
const ALARM_RANGE: float = 11.0
const WATCH_MARGIN: float = 3.5
const STARTLE_SPEED: float = 3.2
const SCAN_ARC: float = 1.12
const SCAN_RATE: float = 2.65
const PEER_RANGE: float = 7.0
var colony_id: String = ""
var _bite_target: WeakRef
var _windup: float = 0.0
var _alarm_cooldown: float = 0.0
var _alarm_attacker: int = 0
var _recovering: bool = false
var _recovery_tick: float = 0.0
var _noticed_visitor := false
var _visitor_offset := Vector3.ZERO
var _watch_left := 0.0
var _watch_quiet := 0.0
var _watch_distance := INF
var _watch_sample_age := 0.0
var _still_time := 0.0
var _approachable := false
var _scan_time := 0.0
var _scan_center := 0.0
var _pace := 1.0
var walk: RefCounted

func can_join_walk() -> bool:
	return not is_dead and GameState.current_phase == 0 and not _recovering and not _returning \
		and _threat_timer <= 0.0 and _memory <= 0.0 and _bite_target == null \
		and _intent in ["rest", "wander", "watch", "herd", "social"] and get_health_ratio() > 0.30

func outside_walk_range(point: Vector3) -> bool:
	return _anchor_ready and _flat_distance(point, _anchor) > territory_radius + (0.0 if ecological_role == "predator" else 6.0)

func begin_walk(outing: RefCounted) -> void:
	walk = outing
	_sense_remaining = 0.0
	_steer_remaining = 0.0

func leave_walk() -> void:
	if _anchor_ready and _flat_distance(global_position, _anchor) > 2.5:
		_begin_return()
	_steer_remaining = 0.0

func play_available() -> bool:
	return walk == null and super.play_available()

func _ready() -> void:
	super._ready()
	get_node("/root/SaveGameService").game_loaded.connect(_reset_vigilance)

func _reset_vigilance(_path: String) -> void:
	if walk != null: walk.finish()
	_noticed_visitor = false
	_watch_left = 0.0
	_watch_quiet = 0.0
	_watch_distance = INF
	_watch_sample_age = 0.0
	_still_time = 0.0
	_approachable = false
	_scan_time = 0.0
	_pace = 1.0
	if _intent == "watch":
		_intent = "rest"
		ai_state = "rest"
		_sense_remaining = 0.0

func _physics_process(delta: float) -> void:
	var dt: float = GameState.simulation_delta(delta)
	if get_tree().paused or dt <= 0.0: return
	_alarm_cooldown = maxf(0.0, _alarm_cooldown - dt)
	_watch_left = maxf(0.0, _watch_left - dt)
	_watch_quiet = maxf(0.0, _watch_quiet - dt)
	# Closing speed is measured against physical movement, like the sight ticks.
	_watch_sample_age += delta
	super._physics_process(delta)
	if _threat_timer <= 0.0 and _memory <= 0.0: _alarm_attacker = 0
	# Player combat can enter through SocialBehavior directly, so observe the
	# accepted threat here as well as the ordinary creature-damage interface.
	if _threat_timer > 0.0 and is_instance_valid(_threat): _call_nest(_threat)
	if _bite_target != null:
		var target: Node3D = _bite_target.get_ref()
		if not _can_bite(target):
			_cancel_bite()
		else:
			_windup -= dt
			if _windup <= 0.0:
				_cancel_bite()
				_attack_timer = predator_attack_cooldown
				if target.has_method("receive_creature_attack"):
					target.receive_creature_attack(predator_attack_damage, self)
				elif target.has_method("receive_wildlife_bite"):
					target.receive_wildlife_bite(predator_attack_damage, self)
				elif target.has_method("receive_damage"):
					target.receive_damage(predator_attack_damage)
				if is_instance_valid(_preview): _preview.play_part_action("bite")
	if _recovering and not is_dead and _flat_distance(global_position, _anchor) < 2.5:
		_recovery_tick += dt
		if _recovery_tick >= 0.5:
			var encounter: Dictionary = get_node("SocialBehavior").entry()
			if not encounter.is_empty() and GameState.current_phase == 0:
				encounter.health_ratio = minf(1.0, get_health_ratio() + 0.75 / maximum_health)
				if get_node("/root/ProgressionService").store_creature_encounter(encounter).get("ok", false):
					current_health = maximum_health * float(encounter.health_ratio)
			_recovery_tick = 0.0
		if get_health_ratio() >= 0.60:
			_recovering = false
			_cooldown = 5.0
	_update_attention(dt)

func _update_attention(dt: float) -> void:
	if is_dead or ai_state == "unloaded":
		_scan_time = 0.0
		return
	var yaw: float = _visual_root.rotation.y
	# controls_movement already checked the exact actor, range, threat and
	# physical sightline this tick. Never follow the nearest herd member.
	if ai_state == "social":
		_scan_time = 0.0
		var social := get_node("SocialBehavior")
		var visitor := social.get("attention_actor") as Node3D
		if social.attention_remaining > 0.0 and is_instance_valid(visitor):
			_turn_toward(visitor.global_position, 6.8, dt)
		return
	if GameState.current_phase == 0 and _intent == "search" and _memory > 0.0 and _flat_distance(global_position, _last_seen) < 0.8:
		# Sweep around the arrival heading. The next ordinary field-of-view
		# test can rediscover a target, but the sweep has no live target input.
		if _scan_time == 0.0: _scan_center = yaw
		_scan_time += dt
		var sweep := _scan_center + _side * SCAN_ARC * sin(_scan_time * SCAN_RATE)
		_visual_root.rotation.y = lerp_angle(yaw, sweep, 1.0 - exp(-7.0 * dt))
		return
	_scan_time = 0.0
	if walk != null and can_join_walk():
		var interest: Node3D = walk.looking_at()
		if is_instance_valid(interest): _turn_toward(interest.global_position, 4.2, dt)
	elif _intent == "alert" or _bite_target != null or (GameState.current_phase == 0 and _intent == "watch"):
		var point := _goal if _intent == "watch" else _last_seen
		_turn_toward(point, 5.2 if _intent == "watch" else 7.0, dt)
	elif ai_state == "rest" and _noticed_visitor and is_instance_valid(_player):
		_turn_toward(global_position + _visitor_offset, 3.0, dt)

func _turn_toward(point: Vector3, rate: float, dt: float) -> void:
	var local := global_basis.inverse() * (point - global_position)
	if local.x * local.x + local.z * local.z < 0.001: return
	_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-local.x, -local.z), 1.0 - exp(-rate * dt))

func _movement_speed(delta: float) -> float:
	var target := 1.0
	if GameState.current_phase == 0 and catalog_species.is_empty():
		match _intent:
			"wander": target = 0.78
			"flee": target = 1.0 + 0.26 * smoothstep(0.4, 1.8, _memory)
			"hunt", "chase": target = 1.18
	if walk != null and can_join_walk(): target = walk.pace
	_pace = move_toward(_pace, target, delta * (3.8 if walk != null else 2.2))
	return _move_speed * _pace

func _sense() -> void:
	_noticed_visitor = GameState.current_phase == 0 and not is_dead and is_instance_valid(_player) \
		and _player.get("is_dead") != true and not _player.is_queued_for_deletion() \
		and _threat_timer <= 0.0 and _memory <= 0.0 and _intent in ["rest", "wander", "herd"] \
		and can_perceive(_player, minf(sight_range, 7.5))
	if _noticed_visitor: _visitor_offset = _player.global_position - global_position
	if is_instance_valid(_target) and (not _target.is_inside_tree() or _target.is_queued_for_deletion()
		or _target.get("is_dead") == true or (_target.has_method("is_combat_target") and not _target.is_combat_target())):
		if _threat == _target:
			_threat = null
			_threat_timer = 0.0
		_target = null
		_memory = 0.0
		_chase_time = 0.0
	# A connected melee is not abandoned because the approach timer expired.
	# A fleeing/occluded target still has the original finite pursuit budget.
	if _intent == "chase" and _can_bite(_target): _chase_time = 0.0
	var was_watching := _intent == "watch" and ai_state == "watch"
	# Herd steering may reuse _goal during the inherited decision.
	var previous_goal := _goal
	super._sense()
	if is_dead: return
	if get_health_ratio() <= 0.30 and _memory > 0.0: _recovering = true
	if _recovering:
		_stop_play("injured")
		if _memory <= 0.0:
			_begin_return()
			if _flat_distance(global_position, _anchor) < 2.5:
				_returning = false
				_intent = "rest"
	# Alarm information is a last-seen position, not omniscient tracking.
	if _threat_timer > 0.0 and is_instance_valid(_threat): _call_nest(_threat)
	_consider_watch(was_watching, previous_goal)
	if _intent != "watch":
		_approachable = false
		_still_time = 0.0

func _player_caution_range() -> float:
	# Friendly interaction reaches 6 m. After a quiet observation, allow a
	# short approach inside that radius without awarding trust automatically.
	if _approachable and _intent == "watch" and ai_state == "watch" and _watch_left > 0.0 \
			and GameState.current_phase == 0:
		return 4.25
	return super._player_caution_range()

func _consider_watch(was_watching: bool, previous_goal: Vector3) -> void:
	# The needs, play and recovery layers have already chosen their intent.
	# Only interrupt free time. One short look, then give normal life priority.
	if GameState.current_phase != 0 or ecological_role not in PLANT_EATERS or _ignore_player \
			or not catalog_species.is_empty() or _recovering or _threat_timer > 0.0 \
			or _intent not in ["rest", "wander", "herd"] or _cooldown > 0.0 \
			or _meal_rest > 0.0 or _water_rest > 0.0 or (_watch_quiet > 0.0 and not was_watching):
		return
	if was_watching and _watch_left <= 0.0: return
	var caution := super._player_caution_range()
	var distance := INF
	if is_instance_valid(_player) and _player.is_inside_tree() and not _player.is_queued_for_deletion() and _player.get("is_dead") != true \
			and _player.get_world_3d() == get_world_3d() \
			and can_perceive(_player, minf(sight_range, caution + WATCH_MARGIN)):
		distance = global_position.distance_to(_player.global_position)
		# Require two consecutive, unobstructed samples. A fleeing nestmate
		# never supplies the player's position, speed or threat memory.
		if was_watching and is_finite(_watch_distance) and not _approachable:
			if distance < caution + 1.8 and _watch_distance - distance > STARTLE_SPEED * _watch_sample_age:
				_target = _player
				_last_seen = _player.global_position
				_memory = MEMORY_SECONDS
				_intent = "flee"
				_steer_remaining = 0.0
				return
			var movement := _flat_distance(previous_goal, _player.global_position)
			_still_time = _still_time + _watch_sample_age if movement <= 0.10 else 0.0
			if _still_time >= 0.55 + 0.15 * posmod(individual_seed, 3):
				_approachable = true
				_watch_left = 2.5
		_goal = _player.global_position
	else:
		var peer := _visible_fleeing_peer()
		if peer == null: return
		_approachable = false
		_still_time = 0.0
		_goal = peer.global_position
	if not was_watching:
		_watch_left = 1.45 + float(posmod(individual_seed, 8)) * 0.1
		_watch_quiet = _watch_left + 5.0
		if is_instance_valid(_preview):
			_preview.play_part_action("ear_perk")
	_watch_distance = distance
	_watch_sample_age = 0.0
	_intent = "watch"
	_steer_remaining = 0.0

func _visible_fleeing_peer() -> Node3D:
	if colony_id.is_empty(): return null
	var nearest: Node3D
	var best := PEER_RANGE * PEER_RANGE
	for peer: Node3D in _sensed_neighbors:
		if not is_instance_valid(peer) or peer.is_queued_for_deletion() or peer.get("ai_state") != "flee": continue
		if peer.get("colony_id") != colony_id or peer.get_world_3d() != get_world_3d(): continue
		var distance := global_position.distance_squared_to(peer.global_position)
		if distance < best:
			nearest = peer
			best = distance
	# At most one extra peer ray per sensing batch, no alarm propagation.
	return nearest if nearest != null and can_perceive(nearest, PEER_RANGE) else null

func get_expression_context() -> Dictionary:
	var context := super.get_expression_context()
	if context.get("attention", false) or is_dead: return context
	if ai_state == "watch":
		var local: Vector3 = _visual_root.global_basis.inverse() * (_goal - global_position)
		context.look_yaw = atan2(-local.x, -local.z)
		context.approachable = _approachable
	elif _noticed_visitor and ai_state in ["rest", "wander", "herd"] and _threat_timer <= 0.0 and is_instance_valid(_player):
		var face := _visual_root.global_basis.inverse() * _visitor_offset
		context.look_yaw = atan2(-face.x, -face.z)
		context.attention = true
	elif _scan_time > 0.0 and _intent == "search":
		context.look_yaw = _side * 0.28 * cos(_scan_time * SCAN_RATE)
	context.windup = _bite_target != null
	return context

func get_inspection_data() -> Dictionary:
	var data := super.get_inspection_data()
	if not wild_rank.is_empty():
		data.name = Text.text("AW_" + wild_rank.to_upper()) + " · " + str(data.name)
	if ai_state == "watch":
		data.ai_description = Text.text("WILDLIFE_STATE_APPROACH" if _approachable else "WILDLIFE_STATE_WATCH")
	return data

func _try_predator_attack(target: Node) -> void:
	if _attack_timer > 0.0 or _bite_target != null or not _can_bite(target): return
	_bite_target = weakref(target)
	_windup = WINDUP_SECONDS
	react_expression("warn")

func _can_bite(target: Node) -> bool:
	if not is_instance_valid(target) or not target is Node3D or not target.is_inside_tree() or target.is_queued_for_deletion(): return false
	# Wind-up belongs to one selected target; a new attacker cannot leave an
	# otherwise reachable old victim eligible for a delayed hit.
	if is_instance_valid(_target) and target != _target: return false
	if is_dead or target.get("is_dead") == true or _intent != "chase" or _warning > 0.0 or _recovering: return false
	if target.has_method("is_combat_target") and not target.is_combat_target(): return false
	var social: Node = get_node("SocialBehavior")
	if float(social.get("attention_remaining")) > 0.0: return false
	if target.is_in_group(&"player") and social.entry().get("relation") == "ally": return false
	if GameState.current_phase != 0 or (_ignore_player and target.is_in_group(&"player")): return false
	return global_position.distance_to(target.global_position) <= predator_attack_distance and Steering.clear_sight(self, target)

func _cancel_bite() -> void:
	_bite_target = null
	_windup = 0.0
	get_node("ExpressionBehavior").request_sample()

func _desired_heading() -> Vector3:
	# Plant feet while preparing the bite; stepping away cancels it.
	if _bite_target != null: return Vector3.ZERO
	# Never override hunger, thirst, a predator response or the home leash.
	# The normal separation, floor and obstacle tests still steer this heading.
	if walk != null and can_join_walk(): return walk.heading()
	return super._desired_heading()

func _call_nest(attacker: Node3D) -> void:
	if colony_id.is_empty() or _alarm_cooldown > 0.0 or not is_instance_valid(attacker): return
	if _alarm_attacker == attacker.get_instance_id(): return
	_alarm_attacker = attacker.get_instance_id()
	_alarm_cooldown = 6.0
	for other: Node3D in _sensed_neighbors:
		if not is_instance_valid(other) or not other.has_method("receive_nest_alarm"): continue
		if global_position.distance_to(other.global_position) > ALARM_RANGE or not Steering.clear_sight(self, other): continue
		other.receive_nest_alarm(self, attacker)

func receive_nest_alarm(caller: Node3D, attacker: Node3D) -> void:
	if is_dead or colony_id.is_empty() or caller.colony_id != colony_id or _recovering: return
	if not is_instance_valid(attacker) or attacker.get("is_dead") == true: return
	if get_node("SocialBehavior").entry().get("relation") == "ally" and attacker.is_in_group(&"player"): return
	if _memory > 0.0: return
	_stop_play("alarm")
	_target = attacker
	_last_seen = caller._last_seen if caller._memory > 0.0 else attacker.global_position
	_memory = MEMORY_SECONDS
	_warning = warning_seconds
	_chase_time = 0.0
	_intent = "alert" if ecological_role == "predator" else "flee"
	_sense_remaining = SENSE_INTERVAL
	_steer_remaining = 0.0
	audio_event.emit(&"warn")

func threatens_party(player_actor: Node3D, companions: Array) -> bool:
	if is_dead or _intent != "chase" or not is_instance_valid(_target): return false
	return _target == player_actor or _target in companions

func get_ai_debug_state() -> Dictionary:
	var data: Dictionary = super.get_ai_debug_state()
	data["colony_id"] = colony_id
	data["windup"] = _windup
	data["recovering"] = _recovering
	data["watch_remaining"] = _watch_left if _intent == "watch" else 0.0
	data["approachable"] = _approachable and ai_state == "watch"
	data["scanning"] = _scan_time > 0.0
	return data
