extends RefCounted
## Two local leaders share a single, short encounter. Their own routes keep
## ownership of travel and provisioning. No global scanning or saved handles.
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const BRAKE := 0.39
const RANGE := 8.25
const ACK := 1.14
const DECIDE := 2.45
const END := 6.60
const OPEN := ["rest", "wander", "herd"]
const FORMATIONS := ["listen", "browse", "pass", "yield", "shelter"]
const LABELS := {"listen":"WILD_STRANGERS", "browse":"WILD_SHARE", "pass":"WILD_PASS",
	"yield":"WILD_YIELD", "shelter":"WILD_SHELTER"}

var _hosts: Array[WeakRef] = []
var _starts: Array[Vector3] = []
var _approach: Array[Vector3] = []
var _through: Array[bool] = []
var _frame := -1
var _beat := -1
var _axis := Vector3.ZERO
var _across := Vector3.ZERO
var _width := 0.0
var _gap := 0.0
var elapsed := 0.0
var passing := false

static func free_to_meet(a: CharacterBody3D) -> bool:
	return is_instance_valid(a) and not a.is_queued_for_deletion() and a.is_inside_tree() \
		and a.is_physics_processing() and not a.is_dead and a.ai_state not in ["social", "unloaded"] \
		and a.ecological_role == "grazer" and not a.colony_id.is_empty() and a.catalog_species.is_empty() \
		and a._intent in OPEN and a.walk == null and a._play_session == null and a.company.action.is_empty() \
		and a._memory <= 0.0 and a._threat_timer <= 0.0 and not a._returning and not a._recovering \
		and a._cooldown <= 0.0 and a.herd.nuzzle_left <= 0.0 and a._meal_rest <= 0.0 and a._water_rest <= 0.0 \
		and a._formation not in ["wait", "nap", "sentry"] and a.get_health_ratio() >= 0.55 \
		and minf(a.hydration, a.satiety) >= 50.0 and not a._needs.get("seeking", false) \
		and not a._drinking.get("seeking", false) and a.get_node("SocialBehavior").attention_remaining <= 0.0 \
		and _unclaimed(a)

static func _unclaimed(a: CharacterBody3D) -> bool:
	var guest: RefCounted = a.route.visitor() if a.route != null else null
	return guest == null or (guest.has_method("allows_crossing") and guest.allows_crossing())

static func _leader(a: CharacterBody3D) -> bool:
	if a.wild_rank == "young" or a.wild_rank == "beast": return false
	return a.wild_rank == "alpha" if a.route == null else a.route.leader() == a

static func _candidate(a: CharacterBody3D) -> bool:
	return a.crossing == null and a.crossing_quiet <= 0.0 and _leader(a) and free_to_meet(a) \
		and a._campaign_identity.get("body_id") == a.get_node("/root/GameState").active_body_id

static func _heading(a: CharacterBody3D) -> Vector3:
	var path: RefCounted = a.route
	if path != null and not path.plan.settled and path.plan.has("target"):
		var goal := Space.resolve(a, path.plan.target)
		return (goal - a.global_position).slide(a.up_direction).normalized()
	if a._intent == "herd" and a._formation == "lead":
		return (a._goal - a.global_position).slide(a.up_direction).normalized()
	var velocity := a.velocity.slide(a.up_direction)
	return velocity.normalized() if velocity.length() > 0.22 else Vector3.ZERO

func arrival_speed(a: CharacterBody3D) -> float:
	return _approach[index(a)].length() * (1.0 - smoothstep(0.0, BRAKE, elapsed))

# One candidate ray per search. A single listener cannot be claimed by two
# groups in the same frame. Only a leader with actual sight starts a call.
func invite(a: CharacterBody3D) -> void:
	if not _candidate(a): return
	var other: CharacterBody3D
	var best := RANGE * RANGE
	for b: Node3D in a._sensed_neighbors:
		if not is_instance_valid(b) or not b is CharacterBody3D or not b.has_method("_meet_herd") or not b.is_inside_tree() or b.is_queued_for_deletion(): continue
		if b.colony_id == a.colony_id or b.colony_id.is_empty() or b.ecological_role != "grazer": continue
		var d := a.global_position.distance_squared_to(b.global_position)
		if d < best and _candidate(b):
			other = b
			best = d
	if other == null or not a.can_perceive(other, RANGE) or not other._ground_before_moving(): return
	var span := (other.global_position - a.global_position).slide(a.up_direction)
	_gap = span.length()
	_width = maxf(1.58, (a._body_radius + other._body_radius + 1.6) * 0.58)
	if _gap < _width * 1.65: return
	_axis = span / _gap
	_across = _axis.cross(a.up_direction).normalized()
	var out := _heading(a)
	var back := _heading(other)
	# Avoid a U-turn when two families are already heading the same way.
	if out.dot(_axis) < -0.32 or back.dot(_axis) > 0.32: return
	_through = [out.dot(_axis) > 0.42, back.dot(_axis) < -0.42]
	passing = _through[0] or _through[1]
	var stop_room := maxf(0.0, _gap - _width * 1.65) / BRAKE
	for actor: CharacterBody3D in [a, other]:
		_approach.append(actor.velocity.slide(actor.up_direction).limit_length(stop_room))
	if passing:
		if not _open_lane(a, other):
			_across = -_across
			if not _open_lane(a, other): return
	_hosts = [weakref(a), weakref(other)]
	_starts = [a.global_position, other.global_position]
	for host: CharacterBody3D in [a, other]:
		host.crossing = self
		host._steer_remaining = 0.0
		host._sense_remaining = 0.0
		host.get_node("ExpressionBehavior").request_sample()
	_frame = Engine.get_physics_frames()

func _open_lane(a: CharacterBody3D, b: CharacterBody3D) -> bool:
	var angle := (_across + _axis * 0.47).normalized()
	return Steering.safe_direction(a, angle, a.maximum_step_height) \
		and Steering.safe_direction(b, -angle, b.maximum_step_height)

func index(a: CharacterBody3D) -> int:
	return 0 if _hosts[0].get_ref() == a else 1

func partner(a: CharacterBody3D) -> CharacterBody3D:
	return _hosts[1 - index(a)].get_ref()

func shift(a: CharacterBody3D, offset: Vector3) -> void:
	_starts[index(a)] += offset

func finish() -> void:
	for ref in _hosts:
		var host: CharacterBody3D = ref.get_ref()
		if not is_instance_valid(host) or host.crossing != self: continue
		host.crossing = null
		host.crossing_quiet = 19.0
		# Let the last calf clear the oncoming group before a new invitation.
		if passing and elapsed >= DECIDE:
			host._play_cooldown = maxf(host._play_cooldown, 4.0)
		host._sense_remaining = 0.0
		host._steer_remaining = 0.0
		if host._formation in FORMATIONS: host._formation = ""
		if host.is_inside_tree() and not host.is_queued_for_deletion():
			host.get_node("ExpressionBehavior").request_sample()

func advance(a: CharacterBody3D, dt: float) -> void:
	var now := Engine.get_physics_frames()
	if now == _frame: return
	_frame = now
	var b := partner(a)
	if not free_to_meet(a) or not free_to_meet(b) or b.crossing != self \
			or a.get_world_3d() != b.get_world_3d() or a.global_position.distance_squared_to(b.global_position) > 110.25:
		finish()
		return
	elapsed += dt
	if elapsed >= END:
		finish()
		return
	var beat := int(elapsed >= BRAKE) + int(elapsed >= ACK + 0.39) + int(elapsed >= DECIDE) + int(elapsed >= 4.5)
	if beat == _beat: return
	_beat = beat
	if beat == 1 or beat == 2:
		_hosts[beat - 1].get_ref().audio_event.emit(&"contact" if beat == 1 else &"friend")
	for host: CharacterBody3D in [a, b]:
		host._sense_remaining = 0.0
		host.get_node("ExpressionBehavior").request_sample()

# Both lanes bend around a fixed meeting point. A head-on pair first moves
# outwards, then walks through. It never follows a moving opposite shoulder.
func decide(a: CharacterBody3D) -> void:
	var b := partner(a)
	if not free_to_meet(a) or not free_to_meet(b) or not _leader(a) or not _leader(b) \
			or not Steering.clear_sight(a, b):
		finish()
		return
	a._rally_look = b.global_position - a.global_position
	a._intent = "rest"
	var slot := index(a)
	if elapsed < DECIDE:
		a._formation = "listen"
		# Keep the landing direction while the last stride shortens. The
		# movement owner still checks every step against the local floor.
		if elapsed < BRAKE and _approach[slot].length() > 0.15:
			a._intent = "herd"
			a._goal = a.global_position + _approach[slot].normalized() * 3.0
		return
	if not passing:
		a._formation = "browse"
		return
	var sign_side := 1.0 if slot == 0 else -1.0
	var delta := (a.global_position - _starts[slot]) * sign_side
	var offset := delta.dot(_across)
	if not _through[slot]:
		# A stationary group gives space without being dragged past its
		# original resting place, and watches the travellers go by.
		a._formation = "yield"
		a._goal = _starts[slot] + _across * sign_side * (_width + 1.08)
		if offset < _width * 0.81: a._intent = "herd"
		return
	var turn := smoothstep(0.18, 0.88, offset / _width)
	var advance_by := lerpf(0.65, _gap * 0.5 + 2.3, turn)
	a._goal = _starts[slot] + (_axis * advance_by + _across * _width) * sign_side
	a._intent = "herd"
	a._formation = "yield" if turn < 0.66 else "pass"
	if _arrived(0) and _arrived(1): finish()

func _arrived(slot: int) -> bool:
	if not _through[slot]: return true
	var actor: CharacterBody3D = _hosts[slot].get_ref()
	return (actor.global_position - _starts[slot]).dot(_axis) * (1 if slot == 0 else -1) > _gap * 0.5 + 1.0

# A calf watches from its own adult's outer flank. It never joins the pair
# or reserves either adult. No response to another observer.
static func shelter(a: CharacterBody3D) -> void:
	if not free_to_meet(a): return
	for host: Node3D in a._visible_nestmates:
		if not is_instance_valid(host) or not host.has_method("_meet_herd") or host.crossing == null: continue
		if not free_to_meet(host) or host.colony_id != a.colony_id or a.global_position.distance_squared_to(host.global_position) > 49.0: continue
		var exchange: RefCounted = host.crossing
		if exchange.elapsed > DECIDE + 0.95 and exchange.passing: return
		var b: CharacterBody3D = exchange.partner(host)
		if not free_to_meet(b): return
		var away := (host.global_position - b.global_position).slide(a.up_direction).normalized()
		var flank := away.cross(a.up_direction)
		if exchange.passing:
			flank = exchange._across * (1.0 if exchange.index(host) == 0 else -1.0)
		elif (a.global_position - host.global_position).dot(flank) < 0.0:
			flank = -flank
		a._goal = host.global_position + away * 1.74 + flank * 1.35
		a._rally_look = (b if Steering.clear_sight(a, b) else host).global_position - a.global_position
		a._intent = "herd" if a._flat_distance(a.global_position, a._goal) > 1.35 else "rest"
		a._formation = "shelter"
		return

# Only the two leaders in direct contact can share a predator sighting.
# A listener gets a measured direction, no tracking handle or second call.
func warn(a: CharacterBody3D) -> bool:
	var b := partner(a)
	if not free_to_meet(b) or b.crossing != self or b.global_position.distance_squared_to(a.global_position) > 90.25 \
			or not Steering.clear_sight(a, b): return false
	b.herd.heard_warning = b.herd.STARTLE
	b._flee_warning(a._last_seen)
	finish()
	return true
