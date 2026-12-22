extends RefCounted
## An invitation is bound to the exact visible encounter, never just the
## nearest animal. Leaving the original route is the final step of acceptance.
const Field = preload("res://creatures/behavior/herd_field.gd")
const LOOK := 0.82
var _meeting: WeakRef
var _last: WeakRef
var _seen := 0.0
var offered := false

func clear() -> void:
	_meeting = null
	_seen = 0.0
	offered = false

func _target(visit: RefCounted) -> CharacterBody3D:
	var current: CharacterBody3D = visit.leader
	if current.crossing == null or not visit.allows_crossing() or visit.actor.inspection_mode_enabled \
			or visit.control.echo_game.playing() or visit.route.visitor() != visit: return null
	var event: RefCounted = current.crossing
	if _last != null and _last.get_ref() == event: return null
	var other: CharacterBody3D = event.partner(current)
	if not Field.visible(visit.actor, other, 17.0) or other.route == null or other.route == visit.route \
			or other.route.visitor() != null or other.route.leader() != other or other.crossing != event \
			or not other.can_join_walk() or not current.can_join_walk() \
			or not event.free_to_meet(other) or not event.free_to_meet(current) \
			or visit.actor.global_position.distance_squared_to(other.global_position) < 6.4 * 6.4: return null
	return other

# Called after danger, escort, guide, task and line-of-sight checks. Re-read
# membership at the key press so a dead, busy or hostile family cannot be taken.
func advance(visit: RefCounted, dt: float, pressed: bool) -> bool:
	var other := _target(visit)
	var event: RefCounted = visit.leader.crossing
	var same: bool = _meeting != null and _meeting.get_ref() == event
	var accept := same and offered and pressed
	if other == null:
		clear()
		return false
	if not same:
		clear()
		_meeting = weakref(event)
	var members: Array[CharacterBody3D] = other.route.members()
	var welcomed := {}
	for member in members:
		if not Field.acceptable(member) or member._memory > 0.0 or member._threat_timer > 0.0:
			clear()
			return false
		welcomed[member.get_instance_id()] = true
	if not welcomed.has(other.get_instance_id()) or Field.danger(visit.tracks.nearby, visit.actor, members) != null:
		clear()
		return false
	_seen += dt
	offered = _seen >= LOOK and event.elapsed >= event.ACK + 0.43
	var offset: Vector3 = other.global_position - visit.actor.global_position
	if not accept or not offered:
		visit._show("CROSS", "SWITCH" if offered else "CALLS", offset, 1.0 if offered else minf(_seen / LOOK, event.elapsed / (event.ACK + 0.43)), 2)
		return true
	_last = weakref(event)
	clear()
	visit.change_herd(other, welcomed)
	return true
