extends RefCounted
## One voluntary outing with an existing wild friend. This is intentionally
## local to the two actors, with no ownership change or replacement spawn.
signal found(animal: Node3D, icon: String)
const Sight = preload("res://creatures/ai/wildlife_steering.gd")
const Scent = preload("res://core/discovery/nearby_trail.gd")
const Text = preload("res://core/localization/ui_text.gd")
const WELCOME := "creature.social.approach"
const FIND_RANGE := 10.0
const LEASH := 15.0
var companion: CharacterBody3D
var leader: CharacterBody3D
var signal_target: Node3D
var signal_group := ""
var _reported := {}
var _look_in := 0.0
var _point_left := 0.0
var _sniff_in := 0.0
var _side := 1.0
var _out_of_sight := 0.0
var _moving := false
var _clear := true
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
	var animal := companion
	companion = null
	if is_instance_valid(animal) and animal.walk == self:
		animal.walk = null
		if home and animal.is_inside_tree() and not animal.is_queued_for_deletion() and animal.can_join_walk():
			animal.leave_walk()
	if message and is_instance_valid(leader) and leader.is_inside_tree() and not leader.is_dead:
		leader.show_gameplay_message(Text.text(message), 2.3)
	leader = null
	_moving = false
	_clear = true
	_point_left = 0.0
	_sniff_in = 0.65
	_look_in = 0.0
	_out_of_sight = 0.0
	pace = 1.0
	signal_target = null
	signal_group = ""
	_reported.clear()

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
	if _look_in <= 0.0:
		_look_in = 0.25
		_clear = Sight.clear_sight(companion, leader)
	_out_of_sight = 0.0 if _clear else _out_of_sight + dt
	if _out_of_sight > 3.0:
		finish("WALK_LOST", true)
		return
	_point_left = maxf(0.0, _point_left - dt)
	_sniff_in -= dt
	if playing or not _clear or distance > 7.5 or _point_left <= 0.0 or not is_instance_valid(signal_target) or signal_target.is_queued_for_deletion():
		signal_target = null
		signal_group = ""
	if playing or not _clear or distance > 6.5 or _sniff_in > 0.0: return
	_sniff_in = 0.65
	_sniff()

func _sniff() -> void:
	var progression := leader.get_node("/root/ProgressionService")
	if signal_target != null:
		if not Scent.eligible(signal_target, signal_group, progression, leader.get_node("/root/GameState")) or not Sight.clear_sight(companion, signal_target):
			signal_target = null
			signal_group = ""
		return
	for group: String in ["wildlife_nest", "berry_bush"]:
		var nest := group == "wildlife_nest"
		if not progression.creature_talent("creature.exploration.trail" if nest else "creature.exploration.scent"): continue
		var point := Scent.nearest(companion, group, progression, FIND_RANGE, _reported)
		if point == null or companion.outside_walk_range(point.global_position): continue
		if leader.global_position.distance_to(point.global_position) < 3.0 or not Sight.clear_sight(companion, point): continue
		_reported[point.get_instance_id()] = true
		signal_group = group
		signal_target = point
		_point_left = 5.0
		_sniff_in = 0.65
		companion.react_expression("greet")
		companion.audio_event.emit(&"friend")
		found.emit(companion, "trail" if nest else "nectar")
		leader.show_gameplay_message(Text.text("WALK_NEST" if nest else "WALK_BERRIES"), 2.6)
		return

func heading() -> Vector3:
	# A flank slot in the player's tangent frame. Recompute from the actors
	# every tick so a spherical origin shift never leaves a stale waypoint.
	if not is_instance_valid(leader) or not _clear: return Vector3.ZERO
	var pointing := is_instance_valid(signal_target)
	var offset := leader.global_basis.x * (1.65 * _side) + leader.global_basis.z * 1.35
	var point := signal_target.global_position if pointing else leader.global_position + offset
	var delta := (point - companion.global_position).slide(companion.up_direction)
	var gap := delta.length()
	var stop := 2.45 if pointing else 0.52
	_moving = gap > (stop if _moving else stop + 0.72)
	var speed := leader.velocity.slide(leader.up_direction).length()
	pace = clampf((speed + gap * 1.5) / maxf(companion._move_speed, 0.5), 0.72, 2.6)
	if pointing: pace = minf(1.38, pace)
	return delta.normalized() if _moving else Vector3.ZERO

func looking_at() -> Node3D:
	if _moving or not _clear: return null
	return signal_target if is_instance_valid(signal_target) else leader
