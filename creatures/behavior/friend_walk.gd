extends RefCounted
## One voluntary outing with an existing wild friend. This is intentionally
## local to the two actors, with no ownership change or replacement spawn.
signal tag_won
signal found(animal: Node3D, icon: String)
const Sight = preload("res://creatures/ai/wildlife_steering.gd")
const Scent = preload("res://core/discovery/nearby_trail.gd")
const Text = preload("res://core/localization/ui_text.gd")
const WELCOME := "creature.social.approach"
const BERRIES := "berry_bush"
const NESTS := "wildlife_nest"
const TALENTS := {BERRIES: "creature.exploration.scent", NESTS: "creature.exploration.trail"}
const MODES := {"auto": "WALK_AUTO", BERRIES: "WALK_FRUIT_ONLY", NESTS: "WALK_NEST_ONLY", "heel": "WALK_HEEL"}
const FIND_RANGE := 10.0
const WAIT_GAP := 4.8
const RESUME_GAP := 3.2
const GUIDE_TIME := 18.0
const STALL_TIME := 3.0
const LEASH := 15.0
const SIGHT_SAMPLES := 4
const TURN_REACHED := 0.65
const TAG_GAP := 5.0
const TAG_TOUCH := 2.45
const TAG_SECONDS := 30.0
var tag_phase := ""
var tag_left := 0.0
var _head_start := 0.0
var companion: CharacterBody3D
var leader: CharacterBody3D
var signal_target: Node3D
var signal_group := ""
var search_mode := "auto"
var waiting := false
var returning := false
var _closest := 0.0
var _stalled := 0.0
var _arrived := false
var _beside := Vector3.ZERO
var _skipped := {}
var _reported := {}
var _look_in := 0.0
var guide_left := 0.0
var _sniff_in := 0.0
var _side := 1.0
var _out_of_sight := 0.0
var _moving := false
var _clear := true
var _leader_path: Array[Vector3] = []
var _own_path: Array[Vector3] = []
var _turn := Vector3.ZERO
var _can_rejoin := false
var pace := 1.0

func active() -> bool:
	return is_instance_valid(companion) and companion.is_inside_tree() and not companion.is_queued_for_deletion()

func invite(player: CharacterBody3D, friend: Node3D) -> String:
	if active() or not is_instance_valid(friend) or not friend.has_method("can_join_walk"): return "WALK_NEAR"
	var social := friend.get_node("SocialBehavior")
	if not social.can_reach(player, 3.6) or social.entry().get("relation") != "ally": return "WALK_NEAR"
	if not player.get_node("/root/ProgressionService").creature_talent(WELCOME): return "WALK_LOCKED"
	if not friend.can_join_walk(): return "WALK_BUSY"
	finish()
	leader = player
	companion = friend
	_side = 1.0 if (friend.global_position - player.global_position).dot(player.global_basis.x) >= 0.0 else -1.0
	companion.begin_walk(self)
	social.attention_actor = player
	social.attention_remaining = 0.65
	player.return_greeting(friend)
	friend.react_expression("friend")
	friend.audio_event.emit(&"friend")
	return "WALK_HELLO"

func finish(message := "", home := false) -> void:
	stop_tag()
	var animal := companion
	companion = null
	if is_instance_valid(animal) and animal.walk == self:
		animal.walk = null
		if home and animal.is_inside_tree() and not animal.is_queued_for_deletion() and animal.can_join_walk():
			animal.leave_walk()
	if message and is_instance_valid(leader) and leader.is_inside_tree() and not leader.is_dead:
		leader.show_gameplay_message(Text.text(message), 2.3)
	leader = null
	_clear_find()
	search_mode = "auto"
	_skipped.clear()
	_clear = true
	_forget_turn()
	_sniff_in = 0.65
	_look_in = 0.0
	_out_of_sight = 0.0
	pace = 1.0
	_reported.clear()

func shift_origin(shift: Vector3) -> void:
	for i in _leader_path.size():
		_leader_path[i] += shift
		_own_path[i] += shift
	if _can_rejoin: _turn += shift

func _forget_turn() -> void:
	_leader_path.clear()
	_own_path.clear()
	_can_rejoin = false

func _observe_turn() -> void:
	# A maximum of four paired samples, on the ordinary sight clock only.
	# Drop all old waypoints as soon as the pair has reunited.
	if _out_of_sight > 0.0: _forget_turn()
	if _leader_path.size() == SIGHT_SAMPLES:
		_leader_path.pop_front()
		_own_path.pop_front()
	_leader_path.append(leader.global_position)
	_own_path.append(companion.global_position)

func _choose_turn() -> void:
	_can_rejoin = false
	if _leader_path.is_empty(): return
	# A sight ray can just graze a bend that the animal cannot squeeze
	# past. Prefer the latest observed approach with space for its body.
	for i in range(_leader_path.size() - 1, -1, -1):
		var point := _leader_path[i]
		var motion := (point - companion.global_position).slide(companion.up_direction)
		if motion.length_squared() <= TURN_REACHED * TURN_REACHED:
			_forget_turn()
			return
		if companion.outside_walk_range(point) or companion.test_move(companion.global_transform, motion): continue
		if not Sight.clear_point(companion, point, leader): continue
		_turn = point
		_can_rejoin = true
		return
	# We may already have passed the corner. Retrace at most one second
	# of our own steps and check again on the next sight tick.
	var back := _own_path[0]
	if companion.global_position.distance_squared_to(back) > 1.0 and not companion.outside_walk_range(back) and Sight.clear_point(companion, back, leader):
		_turn = back
		_can_rejoin = true

func _clear_find() -> void:
	signal_target = null
	signal_group = ""
	waiting = false
	returning = false
	_moving = false
	_arrived = false
	_beside = Vector3.ZERO
	guide_left = 0.0
	_stalled = 0.0

# Only learned scents can be requested. A single unlocked sense already
# covers everything in automatic mode, so its only alternative is heel.
func _modes() -> Array[String]:
	var result: Array[String] = []
	if not active() or not tag_phase.is_empty(): return result
	var progression := leader.get_node("/root/ProgressionService")
	for group: String in [BERRIES, NESTS]:
		if progression.creature_talent(TALENTS[group]): result.append(group)
	if result.is_empty(): return result
	if result.size() == 1: result.clear()
	result.push_front("auto")
	result.append("heel")
	return result

func search_hint() -> String:
	if _modes().is_empty(): return ""
	return Text.text(MODES[search_mode])

func cycle_search() -> void:
	var choices := _modes()
	if choices.is_empty(): return
	search_mode = choices[(choices.find(search_mode) + 1) % choices.size()]
	# A deliberate change may revisit a passed find. Its wild-path event
	# still belongs to the first indication of this object on this outing.
	_skipped.clear()
	if showing_find() and search_mode in ["auto", signal_group]:
		_skipped[signal_target.get_instance_id()] = true
	else:
		_clear_find()
	_sniff_in = 0.65
	leader.show_gameplay_message(Text.text(MODES[search_mode]), 1.4)

func advance(dt: float, playing: bool) -> void:
	if leader == null or dt <= 0.0: return
	if not active() or companion.is_dead or companion.get_world_3d() != leader.get_world_3d():
		finish("WALK_LOST")
		return
	if not companion.can_join_walk() or companion.get_node("SocialBehavior").presentation_relation != "ally":
		finish("WALK_BUSY")
		return
	var distance := companion.global_position.distance_to(leader.global_position)
	if distance > LEASH:
		finish("WALK_LOST", true)
		return
	if companion.outside_walk_range(leader.global_position):
		finish("WALK_HOME", true)
		return
	_look_in -= dt
	var check_sight := _look_in <= 0.0
	var following := not playing and tag_phase.is_empty()
	if not following and not _leader_path.is_empty(): _forget_turn()
	if check_sight:
		_look_in = 0.25
		_clear = Sight.clear_sight(companion, leader)
		if following:
			if _clear: _observe_turn()
			else: _choose_turn()
	_out_of_sight = 0.0 if _clear else _out_of_sight + dt
	if _out_of_sight > 3.0:
		finish("WALK_LOST", true)
		return
	if not tag_phase.is_empty():
		_advance_tag(distance, dt)
		return
	_sniff_in -= dt
	if playing or distance > 8.5 or search_mode == "heel":
		if not signal_group.is_empty(): _clear_find()
		return
	if not signal_group.is_empty():
		_guide(dt, distance, check_sight)
		return
	if not _clear or distance > 6.5 or _sniff_in > 0.0 or leader.inspection_mode_enabled: return
	_sniff_in = 0.65
	_sniff()

func toggle_tag() -> void:
	if not tag_phase.is_empty():
		stop_tag()
		return
	if not active() or not companion.can_join_walk(): return
	if not companion.get_node("SocialBehavior").can_reach(leader, 3.6):
		leader.show_gameplay_message(Text.text("WALK_NEAR"), 1.8)
		return
	_clear_find()
	_forget_turn()
	tag_left = TAG_SECONDS
	tag_phase = "lead"
	_gesture("bow")

func stop_tag() -> void:
	if tag_phase.is_empty(): return
	tag_phase = ""
	tag_left = 0.0
	_moving = false
	_sniff_in = 1.5
	pace = 1.0

func _gesture(action: String) -> void:
	companion.react_expression(action)
	companion.audio_event.emit(&"friend")
	var animator := leader.get_node_or_null("AdaptiveLocomotionAnimator")
	if animator != null: animator.trigger_gesture(action, companion)

func _advance_tag(distance: float, dt: float) -> void:
	tag_left -= dt
	if tag_left <= 0.0:
		stop_tag()
		leader.show_gameplay_message(Text.text("TAG_REST"), 1.8)
		return
	if not _clear: return
	# Both sides need real separation before contact can change the roles.
	match tag_phase:
		"lead":
			if distance >= TAG_GAP: tag_phase = "follow"
		"follow":
			if distance <= TAG_TOUCH and Sight.clear_sight(companion, leader):
				tag_phase = "dash"
				_head_start = 0.65
				_gesture("bow")
		"dash":
			_head_start -= dt
			if distance >= TAG_GAP: tag_phase = "catch"
		"catch":
			if distance <= TAG_TOUCH and Sight.clear_sight(companion, leader):
				stop_tag()
				_gesture("cheer")
				tag_won.emit()
				leader.show_gameplay_message(Text.text("TAG_WIN"), 2.4)

func tag_visible() -> bool:
	return not tag_phase.is_empty() and _clear and active() and is_instance_valid(leader)

func tag_progress() -> float:
	var distance := companion.global_position.distance_to(leader.global_position)
	var separation := clampf(inverse_lerp(TAG_TOUCH, TAG_GAP, distance), 0.0, 1.0)
	return separation if tag_phase in ["lead", "dash"] else 1.0 - separation

func _tag_heading() -> Vector3:
	var away := (companion.global_position - leader.global_position).slide(companion.up_direction).normalized()
	_moving = true
	pace = 1.65
	if tag_phase == "follow": return -away
	if tag_phase == "dash" and _head_start <= 0.0:
		if away.is_zero_approx(): away = leader.global_basis.x
		var run := away.rotated(companion.up_direction, 0.45 * _side)
		if companion.outside_walk_range(companion.global_position + run * 1.5):
			run = run.rotated(companion.up_direction, 1.8 * _side)
		if not companion.outside_walk_range(companion.global_position + run * 1.5): return run
	_moving = false
	return Vector3.ZERO

func _sniff() -> void:
	var progression := leader.get_node("/root/ProgressionService")
	var order := [BERRIES, NESTS] if leader.get_hunger_ratio() < 0.4 else [NESTS, BERRIES]
	for group: String in order:
		if search_mode != "auto" and search_mode != group: continue
		if not progression.creature_talent(TALENTS[group]): continue
		var point := Scent.nearest(companion, group, progression, FIND_RANGE, _skipped, _can_point_at)
		if point == null: continue
		var id := point.get_instance_id()
		_skipped[id] = true
		signal_group = group
		signal_target = point
		guide_left = GUIDE_TIME
		_closest = (point.global_position - companion.global_position).slide(companion.up_direction).length()
		_moving = true
		companion.react_expression("greet")
		companion.audio_event.emit(&"friend")
		if not _reported.has(id):
			_reported[id] = true
			found.emit(companion, "trail" if group == NESTS else "nectar")
		return

func _can_point_at(point: Node3D) -> bool:
	# Visibility is a hint, not proof of a walkable path. Normal steering
	# still tests the terrain, and a stalled guide gives up on this candidate.
	return not companion.outside_walk_range(point.global_position) \
		and leader.global_position.distance_squared_to(point.global_position) >= 9.0 \
		and Sight.clear_sight(companion, point, leader)

func _stop_gap() -> float:
	return 3.8 if signal_group == NESTS else 2.45

func showing_find() -> bool:
	return active() and _clear and is_instance_valid(signal_target) and signal_target.is_inside_tree() \
		and not signal_target.is_queued_for_deletion() and signal_target.is_in_group(signal_group) \
		and signal_target.is_visible_in_tree() and signal_target.get_world_3d() == companion.get_world_3d()

func guide_prompt() -> Dictionary:
	var nest := signal_group == NESTS
	var caption := "WALK_NEST" if nest else "WALK_BERRIES"
	if _arrived: caption = "WALK_SCAN" if nest else "WALK_RIPE"
	elif waiting: caption = "WALK_WAIT_NEST" if nest else "WALK_WAIT_FRUIT"
	elif returning: caption = "WALK_RESUME_NEST" if nest else "WALK_RESUME_FRUIT"
	var hint := {"task":Text.text(caption), "task_icon":"trail" if nest else "nectar"}
	if _arrived and not nest:
		var home := leader.get_tree().get_first_node_in_group(&"home_group_controller")
		if home != null and home.player == leader:
			var offer: Dictionary = home.packing_status(signal_target)
			if not offer.is_empty(): hint.effect = Text.format_text(offer.code, offer.get("params", {}))
	return hint

func recall_guide(animal: Node3D) -> bool:
	# The caller already passed the ordinary voice, reach and sight checks.
	if not showing_find() or animal != companion or _arrived or not companion.can_join_walk(): return false
	if companion.crossing != null or companion.outside_walk_range(leader.global_position): return false
	if not waiting and leader.global_position.distance_to(companion.global_position) < RESUME_GAP: return false
	returning = true
	waiting = false
	_moving = false
	pace = 1.0
	return true

func _guide(dt: float, distance: float, check_sight: bool) -> void:
	guide_left -= dt
	# Keep the original deadline. The first clear sight tick rechecks
	# the same find before its sign can return, without a second event.
	if not _clear and guide_left > 0.0 and is_instance_valid(signal_target): return
	if not showing_find() or guide_left <= 0.0:
		_clear_find()
		return
	if check_sight:
		var progression := leader.get_node("/root/ProgressionService")
		if not Scent.eligible(signal_target, signal_group, progression, leader.get_node("/root/GameState")) \
				or companion.outside_walk_range(signal_target.global_position) \
				or not Sight.clear_sight(companion, signal_target, leader):
			_clear_find()
			return
	if _arrived:
		if leader.global_position.distance_to(signal_target.global_position) > _stop_gap() + 2.0: _clear_find()
		return
	var offset := signal_target.global_position - companion.global_position
	var gap := offset.slide(companion.up_direction).length()
	if returning:
		# The ordinary social approach owns movement until the reply ends.
		# Keep checking the same find and spend its original time budget.
		var social := companion.get_node("SocialBehavior")
		if social.attention_actor == leader and social.attention_remaining > 0.0: return
		returning = false
		_closest = gap
		_stalled = 0.0
	var player_gap := leader.global_position.distance_to(signal_target.global_position)
	# Wait only when leading. If the player passed us, go to the find too.
	var behind := player_gap > maxf(gap, _stop_gap() + 1.0)
	if waiting and (not behind or distance <= RESUME_GAP):
		waiting = false
	elif not waiting and behind and distance >= WAIT_GAP:
		waiting = true
		_moving = false
		companion.react_expression("bow")
	if waiting: return
	if gap <= _stop_gap() + 0.2:
		_moving = false
		if player_gap <= _stop_gap() + 1.0 and check_sight and Sight.clear_sight(leader, signal_target, companion):
			_arrived = true
			guide_left = 5.0
			_make_room()
			_sniff_in = 5.0
			companion.react_expression("cheer")
			companion.audio_event.emit(&"friend")
		return
	# Track progress in the actors' current tangent frame, never in cached
	# world coordinates. A ledge or missing floor must not trap either actor.
	if gap < _closest - 0.25:
		_closest = gap
		_stalled = 0.0
	else:
		_stalled += dt
		if _stalled >= STALL_TIME: _clear_find()

func _make_room() -> void:
	# Stopping directly between the player and a find can block the last
	# step into reach. Choose one flank, then move with ordinary steering.
	var up := companion.up_direction
	var to_goal := (signal_target.global_position - leader.global_position).slide(up)
	if to_goal.length_squared() < 0.01: return
	var along := to_goal.normalized()
	var from_leader := companion.global_position - leader.global_position
	var ahead := from_leader.dot(along)
	if ahead <= 0.0 or ahead >= to_goal.length(): return
	var across := up.cross(along)
	var lateral := from_leader.dot(across)
	if absf(lateral) >= 1.1: return
	var preferred := signf(lateral) if absf(lateral) > 0.12 else _side
	for side: float in [preferred, -preferred]:
		var distance := 1.35 - side * lateral
		var direction := across * side
		var spot := companion.global_position + direction * distance
		if companion.outside_walk_range(spot): continue
		if Sight.safe_direction(companion, direction, companion.maximum_step_height, distance):
			# Relative to the find, so a change of world origin needs no patch.
			_beside = spot - signal_target.global_position
			return

func _beside_heading() -> Vector3:
	if _beside.is_zero_approx(): return Vector3.ZERO
	var delta := (signal_target.global_position + _beside - companion.global_position).slide(companion.up_direction)
	_moving = delta.length_squared() > 0.18 * 0.18
	pace = 1.0
	if _moving: return delta.normalized()
	_beside = Vector3.ZERO
	return Vector3.ZERO

func _rejoin_heading() -> Vector3:
	# Only previously observed points are known around a bend. Feed a
	# direction to ordinary floor/step steering, never a new transform.
	if not _can_rejoin: return Vector3.ZERO
	var delta := (_turn - companion.global_position).slide(companion.up_direction)
	if delta.length_squared() <= TURN_REACHED * TURN_REACHED:
		_can_rejoin = false
		return Vector3.ZERO
	pace = clampf(delta.length() / maxf(companion._move_speed, 0.5), 0.85, 1.65)
	return delta.normalized()

func heading() -> Vector3:
	# A flank slot in the player's tangent frame. Recompute from the actors
	# every tick so a spherical origin shift never leaves a stale waypoint.
	if not is_instance_valid(leader): return Vector3.ZERO
	if not _clear: return _rejoin_heading()
	if not tag_phase.is_empty(): return _tag_heading()
	if waiting or returning: return Vector3.ZERO
	var pointing := showing_find()
	if pointing and _arrived: return _beside_heading()
	var offset := leader.global_basis.x * (1.65 * _side) + leader.global_basis.z * 1.35
	var point := signal_target.global_position if pointing else leader.global_position + offset
	var delta := (point - companion.global_position).slide(companion.up_direction)
	var gap := delta.length()
	_moving = gap > _stop_gap() if pointing else gap > (0.52 if _moving else 1.24)
	var speed := leader.velocity.slide(leader.up_direction).length()
	pace = clampf((speed + gap * 1.5) / maxf(companion._move_speed, 0.5), 0.72, 2.6)
	if pointing: pace = minf(1.38, pace)
	return delta.normalized() if _moving else Vector3.ZERO

func looking_at() -> Node3D:
	if _moving or not _clear: return null
	if waiting or returning: return leader
	return signal_target if showing_find() else leader
