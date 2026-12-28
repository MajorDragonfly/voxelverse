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
var _stride := 0.0
var walk: RefCounted
var _rally_left := 0.0
var _rally_quiet := 0.0
var _rally_look := Vector3.ZERO
var _formation := ""
const Herd = preload("res://creatures/ai/herd_behavior.gd")
var herd := Herd.new()
const Company = preload("res://creatures/ai/wildlife_company.gd")
var company := Company.new()
const Crossing = preload("res://creatures/ai/herd_crossing.gd")
var crossing: RefCounted
var crossing_quiet := 0.0
var route: RefCounted
var _repelled := 0.0

func accepts_guest() -> bool:
	if route == null or _threat_timer > 0.0 or GameState.current_phase != 0: return false
	var tracker: RefCounted = route.visitor()
	return tracker != null and tracker.accepts(self)

func break_pursuit(from: Vector3) -> void:
	# A brief flinch, followed by ordinary sensing, steering and pursuit.
	# This never damages the hunter or pays a combat reward.
	_cancel_bite()
	_drop_hunt(true)
	_repelled = 2.65
	_last_seen = from
	_target = null
	_memory = 0.0
	_intent = "flee"
	_steer_remaining = 0.0
	_sense_remaining = 0.0
	audio_event.emit(&"warn")


func can_join_walk() -> bool:
	return not is_dead and GameState.current_phase == 0 and not _recovering and not _returning \
		and _threat_timer <= 0.0 and _memory <= 0.0 and _bite_target == null \
		and _intent in ["rest", "wander", "watch", "herd", "social"] and get_health_ratio() > 0.30

func outside_walk_range(point: Vector3) -> bool:
	return _anchor_ready and _flat_distance(point, _anchor) > territory_radius + (0.0 if ecological_role == "predator" else 6.0)

func _can_approach_caller() -> bool:
	if not can_join_walk() or crossing != null: return false
	if walk == null: return super._can_approach_caller()
	# Both endpoints must still be inside this friend's normal outing range.
	return walk.returning and walk.showing_find() and not outside_walk_range(global_position) \
		and not outside_walk_range(walk.leader.global_position)

func begin_walk(outing: RefCounted) -> void:
	walk = outing
	_sense_remaining = 0.0
	_steer_remaining = 0.0

func leave_walk() -> void:
	if _anchor_ready and _flat_distance(global_position, _anchor) > 2.5:
		_begin_return()
	_steer_remaining = 0.0

func play_available() -> bool:
	if crossing != null or _formation == "shelter": return false
	# Keep a guided excursion and real provisioning trips in charge.
	if route != null and (route.visitor() != null or (route.plan.kind in ["water", "food"] and not route.plan.settled)): return false
	return walk == null and herd.nuzzle_left <= 0.0 and super.play_available()

func _ready() -> void:
	super._ready()
	get_node("/root/SaveGameService").game_loaded.connect(_reset_vigilance)

func _reset_vigilance(_path: String) -> void:
	_repelled = 0.0
	if crossing != null: crossing.finish()
	crossing_quiet = 0.0
	herd = Herd.new()
	company = Company.new()
	if walk != null: walk.finish()
	_rally_left = 0.0
	_rally_quiet = 0.0
	_formation = ""
	_noticed_visitor = false
	_watch_left = 0.0
	_watch_quiet = 0.0
	_watch_distance = INF
	_watch_sample_age = 0.0
	_still_time = 0.0
	_approachable = false
	_scan_time = 0.0
	_pace = 1.0
	_stride = 0.0
	if _intent == "watch":
		_intent = "rest"
		ai_state = "rest"
		_sense_remaining = 0.0

func _physics_process(delta: float) -> void:
	var dt: float = GameState.simulation_delta(delta)
	if get_tree().paused or dt <= 0.0: return
	crossing_quiet = maxf(0.0, crossing_quiet - dt)
	if crossing != null:
		if GameState.current_phase != 0: crossing.finish()
		else: crossing.advance(self, dt)
	herd.advance(dt)
	herd.shelter_time = herd.shelter_time + dt if _formation == "shelter" else 0.0
	if route != null and GameState.current_phase == 0: route.advance(self, dt)
	_repelled = maxf(0.0, _repelled - dt)
	_alarm_cooldown = maxf(0.0, _alarm_cooldown - dt)
	_rally_left = maxf(0.0, _rally_left - dt)
	_rally_quiet = maxf(0.0, _rally_quiet - dt)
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
	if crossing != null and not Crossing.free_to_meet(self): crossing.finish()
	company.advance(self, dt)
	_update_attention(dt)

func _update_attention(dt: float) -> void:
	if is_dead or ai_state == "unloaded":
		_stride = 0.0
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
	if herd.brace(self) > 0.2:
		_turn_toward(_last_seen, 13.0, dt)
	elif _dinner_guest != null and ai_state == "eat":
		var guest: Node3D = _dinner_guest.get_ref()
		if is_instance_valid(guest) and guest.is_inside_tree(): _turn_toward(guest.global_position, 3.6, dt)
	elif ai_state == "drink" and _water_source.has("water"):
		_turn_toward(_water_source.water, 5.4, dt)
	elif ai_state == "eat" and is_instance_valid(_food):
		_turn_toward(_food.global_position, 4.0, dt)
	elif walk != null and can_join_walk():
		var interest: Node3D = walk.looking_at()
		if is_instance_valid(interest): _turn_toward(interest.global_position, 4.2, dt)
	elif _intent == "alert" or _bite_target != null or (GameState.current_phase == 0 and _intent == "watch"):
		var point := _goal if _intent == "watch" else _last_seen
		_turn_toward(point, 5.2 if _intent == "watch" else 7.0, dt)
	elif ai_state == "rest" and _formation in ["wait","beside","audience","listen","browse","shelter","yield"]:
		_turn_toward(global_position + _rally_look, 3.8, dt)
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
			"give_way": target = 0.87
			"flee": target = 1.0 + 0.26 * smoothstep(0.4, 1.8, _memory)
			"hunt", "chase": target = 1.18
		if _intent=="herd" and _formation=="lead": target = 0.69
		if _intent=="herd" and _formation=="yield": target = 0.73
		if _intent=="herd" and _formation=="shelter": target = 0.92
		if _intent=="herd" and _formation=="trot": target = 1.16
		if _intent=="watch" and herd.peek: target = 0.68
		if _intent=="hunt" and herd.stalk_left > 0.0: target = 0.35
	if _intent == "flee" and herd.cover_left > 0.0:
		if wild_rank == "young": target *= 1.13
		elif herd.protecting(): target *= 1.0 - 0.18 * smoothstep(4.0, 6.0, global_position.distance_to(_last_seen))
	if walk != null and can_join_walk(): target = walk.pace
	_pace = move_toward(_pace, target, delta * (3.8 if walk != null else 2.2))
	var speed := _move_speed * _pace
	if crossing != null and _formation == "listen" and _intent == "herd":
		speed = crossing.arrival_speed(self)
	var urgent := _intent in ["flee", "chase", "hunt"]
	if _play_session != null and _intent in PLAY_INTENTS:
		speed = _move_speed * _play_session.pace(self)
	elif walk == null and ai_state == "wander":
		speed *= lerpf(0.32, 1.0, smoothstep(0.0, 0.38, _decision_timer))
	elif walk == null and ai_state in ["herd", "return", "search"] and _formation != "listen":
		var goal := _last_seen if ai_state == "search" else _goal
		var radius := (1.3 if _formation in ["follow","trot","lead"] else 3.0) if ai_state == "herd" else 1.8 if ai_state == "return" else 0.8
		if _formation in ["pass","yield","shelter"]: radius = 0.55
		speed *= lerpf(0.34, 1.0, smoothstep(radius, radius + 1.3, _flat_distance(global_position, goal)))
	_stride = Steering.stride(_stride, speed, -_visual_root.global_basis.z, _wander_direction, delta, urgent)
	return _stride

func _sense() -> void:
	if _repelled > 0.0 and ecological_role == "predator" and GameState.current_phase == 0 and _threat_timer <= 0.0:
		_intent = "flee"
		return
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
	var making_room := _intent == "give_way"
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
	if not accepts_guest(): _consider_watch(was_watching, previous_goal)
	var previous := _formation
	_keep_together()
	if GameState.current_phase==0 and catalog_species.is_empty():
		if route != null: route.decide(self)
		herd.decide(self)
		company.decide(self)
	_make_room(making_room)
	if GameState.current_phase == 0 and ecological_role == "grazer" and not colony_id.is_empty() and catalog_species.is_empty():
		_meet_herd()
	if _formation != previous: _steer_remaining = 0.0
	if _intent != "watch":
		_approachable = false
		_still_time = 0.0

func _meet_herd() -> void:
	if wild_rank == "young":
		Crossing.shelter(self)
		return
	if crossing == null and crossing_quiet <= 0.0 and (wild_rank == "alpha" or route != null) and not _sensed_neighbors.is_empty():
		Crossing.new().invite(self)
	if crossing != null: crossing.decide(self)

# Large peaceful animals are not predators. Step off their path without
# creating a threat or telling the whole nest to flee. One ray per batch.
func _make_room(already_moving: bool) -> void:
	if GameState.current_phase != 0 or wild_rank == "beast" or walk != null or _recovering or _threat_timer > 0.0 or _memory > 0.0: return
	if _intent not in ["rest", "wander", "herd"] and _intent not in PLAY_INTENTS: return
	var giant: Node3D
	var nearest_gap := 2.0 if already_moving else 1.45
	for candidate: Node3D in _sensed_neighbors:
		if not is_instance_valid(candidate) or candidate.get("wild_rank") != "beast": continue
		var distance := global_position.distance_to(candidate.global_position)
		var gap: float = distance - candidate._body_radius - _body_radius
		if gap >= nearest_gap: continue
		giant = candidate
		nearest_gap = gap
	if giant == null or not Steering.clear_sight(self, giant): return
	_stop_play("passing_beast")
	var away := (global_position - giant.global_position).slide(up_direction).normalized()
	if away.is_zero_approx(): away = global_basis.x * _side
	var travel: Vector3 = giant.velocity.slide(up_direction).normalized()
	if travel.dot(away) > 0.5:
		var side := up_direction.cross(travel)
		away = (away + side * (1.7 if side.dot(away) >= 0.0 else -1.7)).normalized()
	_goal = global_position + away * 2.0
	_intent = "give_way"
	_formation = ""
	if not already_moving: _steer_remaining = 0.0

# Reuse the normal sight batch. A leader checks back for a few seconds;
# stragglers aim off its shoulder, never at the center of another collider.
func _keep_together() -> void:
	var previous := _formation
	_formation = ""
	if GameState.current_phase != 0 or _intent not in ["rest", "herd", "wander"] or walk != null or _recovering \
			or _visible_nestmates.is_empty() or _threat_timer > 0.0 or _memory > 0.0 or _play_session != null \
			or _meal_rest > 0.0 or _water_rest > 0.0 or _needs.get("seeking", false) or _drinking.get("seeking", false):
		_rally_left = 0.0
		return
	var straggler: Node3D
	var farthest := 4.5 if previous == "wait" else 7.5
	for other: Node3D in _visible_nestmates:
		if not is_instance_valid(other) or not other.is_physics_processing() or other.is_queued_for_deletion(): continue
		if other.get("ai_state") not in ["rest", "herd", "wander"] or not _same_play_species(other): continue
		var distance := _flat_distance(global_position, other.global_position)
		if wild_rank == "alpha":
			if distance > farthest:
				straggler = other
				farthest = distance
		elif other.get("wild_rank") == "alpha" and distance > (3.1 if previous == "follow" else 4.1):
			var heading: Vector3 = other.velocity.slide(up_direction)
			var to_leader := (other.global_position - global_position).slide(up_direction).normalized()
			if heading.length_squared() < 0.16 or heading.dot(to_leader) < 0.0: heading = to_leader
			var flank := up_direction.cross(heading.normalized())
			var offset := -1.0 if flank.dot(to_leader) > 0.0 else 1.0
			_goal = other.global_position + flank * offset * 1.28 - heading.normalized() * 1.55
			_formation = "follow"
			_intent = "herd"
			break
	if straggler != null:
		if _rally_quiet <= 0.0:
			_rally_left = 2.8
			_rally_quiet = 10.0
			audio_event.emit(&"contact")
			if is_instance_valid(_preview): _preview.play_part_action("ear_perk")
		if _rally_left > 0.0:
			_formation = "wait"
			_rally_look = straggler.global_position - global_position
			_intent = "rest"
	else:
		_rally_left = 0.0

func _player_caution_range() -> float:
	if accepts_guest(): return 0.0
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

func _invite_to_meal() -> void:
	if colony_id.is_empty() or is_dead or GameState.current_phase != 0 or _memory > 0.0 or _threat_timer > 0.0: return
	var guest: Node3D
	var best := INF
	for i in mini(_sensed_neighbors.size(), CANDIDATE_BUDGET):
		var other: Node3D = _sensed_neighbors[i]
		if not is_instance_valid(other) or not other.has_method("can_join_meal") or not _same_play_species(other): continue
		if other.colony_id != colony_id or not other.can_join_meal(_food): continue
		var distance := global_position.distance_to(other.global_position)
		var priority: float = other.satiety + 1.6 * distance
		if priority >= best or distance > PEER_RANGE or not Steering.clear_sight(self, other): continue
		if not Steering.clear_sight(other, _food): continue
		guest = other
		best = priority
	if guest == null: return
	_dinner_guest = weakref(guest)
	_wait_for_guest = 3.8
	guest._food_guide = weakref(self)
	guest._food = _food
	guest._invited_here = true
	guest._food_distance = guest.global_position.distance_to(_food.global_position)
	guest._sense_remaining = 0.0
	guest._steer_remaining = 0.0
	audio_event.emit(&"contact")
	if is_instance_valid(guest._preview): guest._preview.play_part_action("ear_perk")

func can_join_meal(source: Node3D) -> bool:
	if not is_inside_tree() or is_queued_for_deletion() or not is_physics_processing() or is_dead or ai_state == "unloaded": return false
	if _intent not in ["rest", "wander", "herd", "forage"] or _returning or _recovering or walk != null or _play_session != null: return false
	if _food_guide != null or _dinner_guest != null or _threat_timer > 0.0 or _memory > 0.0: return false
	if _needs.is_empty() or ecological_role not in PLANT_EATERS or satiety >= 60.0 or _meal_rest > 0.0: return false
	if _water_rest > 0.0 or _drinking.get("seeking", false) or get_node("SocialBehavior").attention_remaining > 0.0: return false
	if is_instance_valid(_food) and _food != source or _avoided.has(source.get_instance_id()): return false
	return _flat_distance(_anchor, source.global_position) <= territory_radius + 6.0 and not Steering.ground(self, global_position).is_empty()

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
	context["young"] = wild_rank == "young"
	if context.get("attention", false) or is_dead: return context
	if ai_state == "drink" and _water_source.has("water"):
		# Only a height relative to the creature survives the sampling interval.
		context["water_height"] = (_water_source.water - global_position).dot(up_direction)
	if ai_state == "eat" and _dinner_guest != null:
		context.intent = "play_greet"
	elif ai_state == "watch":
		var local: Vector3 = _visual_root.global_basis.inverse() * (_goal - global_position)
		context.look_yaw = atan2(-local.x, -local.z)
		context.approachable = _approachable
	elif _noticed_visitor and ai_state in ["rest", "wander", "herd"] and _threat_timer <= 0.0 and is_instance_valid(_player):
		var face := _visual_root.global_basis.inverse() * _visitor_offset
		context.look_yaw = atan2(-face.x, -face.z)
		context.attention = true
	elif _scan_time > 0.0 and _intent == "search":
		context.look_yaw = _side * 0.28 * cos(_scan_time * SCAN_RATE)
	if ai_state == "rest" and _formation == "graze": context.grazing = true
	if ai_state == "rest" and _formation == "sentry": context.vigil = "guard"
	if ai_state == "rest" and _formation == "nap" and not company.awake(self): context.vigil = "nap"
	if ai_state == "hunt" and herd.stalk_left>0.0: context.stalking = true
	context.windup = _bite_target != null
	return context

func get_inspection_data() -> Dictionary:
	var data := super.get_inspection_data()
	if not wild_rank.is_empty():
		data.name = Text.text("AW_" + wild_rank.to_upper()) + " · " + str(data.name)
	if ai_state == "give_way": data.ai_description = Text.text("WILD_GIVE_WAY")
	elif ai_state == "rest" and _formation == "wait": data.ai_description = Text.text("WILD_WAIT")
	elif ai_state == "rest" and _formation=="graze": data.ai_description = Text.text("HERD_GRAZE")
	elif ai_state == "herd" and _formation=="lead": data.ai_description = Text.text("HERD_LEAD")
	elif ai_state == "herd" and _formation in ["follow","trot"]: data.ai_description = Text.text("WILD_FOLLOW")
	elif ai_state == "watch" and herd.peek: data.ai_description = Text.text("HERD_PEEK")
	elif ai_state == "hunt" and herd.stalk_left>0.0: data.ai_description = Text.text("HERD_STALK")
	elif ai_state == "watch":
		data.ai_description = Text.text("WILDLIFE_STATE_APPROACH" if _approachable else "WILDLIFE_STATE_WATCH")
	if route != null:
		data["lifestyle"] = "wander"
		if ai_state == "herd" and _formation in ["lead", "follow", "trot"]:
			data.ai_description = Text.text("ROUTE_" + str(route.plan.kind).to_upper()) if not route.plan.kind.is_empty() else Text.text("ROUTE_TRAIL")
		elif ai_state == "rest" and _formation in ["nap", "sentry"]:
			data.ai_description = Text.text("ROUTE_" + _formation.to_upper())
	elif not colony_id.is_empty():
		data["lifestyle"] = "nest"
	if Company.LABELS.has(company.action): data.ai_description = Text.text(Company.LABELS[company.action])
	if Crossing.LABELS.has(_formation) and ai_state in ["herd", "rest"]:
		data.ai_description = Text.text(Crossing.LABELS[_formation])
	if route != null or not colony_id.is_empty():
		var label := "ROUTE_HERD" if route != null else "HERD_NEST_FAMILY"
		data.ai_description = Text.text(label) + " · " + str(data.get("ai_description", ""))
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
	if target.has_method("wildlife_protected") and target.wildlife_protected(): return false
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
	if GameState.current_phase==0:
		if _intent == "flee" and herd.cover_left > 0.0 and wild_rank != "young":
			if herd.brace(self) > 0.55: return Vector3.ZERO
			return herd.screen_heading(super._desired_heading())
		if _intent=="watch" and herd.peek and _approachable:
			var nose := (_goal-global_position).slide(up_direction)
			return nose.normalized() if nose.length()>4.95 else Vector3.ZERO
		if _intent=="hunt" and not herd.intercept.is_zero_approx() and _flat_distance(_goal,global_position)>3.0:
			return (_goal+herd.intercept-global_position).slide(up_direction).normalized()
	return super._desired_heading()

func surface_origin_shifted(shift: Vector3) -> void:
	super.surface_origin_shifted(shift)
	herd.shift_origin(shift)
	if crossing != null: crossing.shift(self, shift)
	if walk != null: walk.shift_origin(shift)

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
	data["formation"] = _formation
	data["company"] = company.action
	if route != null: data["herd_route"] = route.snapshot()
	data["curious_young"] = herd.peek and ai_state=="watch"
	data["stalking"] = herd.stalk_left>0.0 and ai_state=="hunt"
	data["intercept"] = herd.intercept if ai_state=="hunt" else Vector3.ZERO
	data["windup"] = _windup
	data["recovering"] = _recovering
	data["watch_remaining"] = _watch_left if _intent == "watch" else 0.0
	data["approachable"] = _approachable and ai_state == "watch"
	data["scanning"] = _scan_time > 0.0
	return data
