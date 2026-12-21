extends RefCounted
## Two live partners share a clock. A free nestmate can answer a duet without
## taking over either partner. Weak handles never retain streamed scenes.
const APPROACH_LIMIT := 5.0
const GREETING_SECONDS := 1.65
const PLAY_SECONDS := 5.4
const REST_SECONDS := 1.4
const REUNION_RANGE := 10.5
# Allow a little movement between inviting a partner and their first step.
const MAX_DISTANCE := REUNION_RANGE + 0.5
const CALL_GAP := 0.88
const VIGIL_TURN := 4.2
const MIRROR_BEATS := ["tilt", "sway", "bow"]
const LABELS := {"circle": "WILD_CIRCLE", "trail": "WILD_TRAIL", "echo": "WILD_ECHO", "groom": "WILD_GROOM"}

var first: WeakRef
var second: WeakRef
var guest: WeakRef
var stage := "approach"
var routine := "circle"
var familiar := false
var bond := 0
var _distant := false
var _guest_notes := 0
var elapsed := 0.0
var stage_elapsed := 0.0
var spacing := 2.4
var face_contact := 0.0
var reason := ""
var _blocked := 0.0
var _last_frame := -1
var _beat := -1
var _side := 1.0
var _duration := PLAY_SECONDS

func configure(a: Node3D, b: Node3D, personal_space: float, activity: String = "circle") -> void:
	first = weakref(a)
	second = weakref(b)
	routine = activity
	match routine:
		"circle": _duration = 3.75
		"vigil": _duration = VIGIL_TURN * 2.0
		"mirror": _duration = CALL_GAP * 8.0
	# A movement capsule does not describe the length of a snout. Read the
	# actual body's forward extent once so a long face can't enter its partner.
	face_contact = _front(a) + _front(b)
	spacing = maxf(personal_space, face_contact + 0.38)
	bond = a.social_memory.familiarity(a, b)
	familiar = bond > 0
	_distant = familiar and a.global_position.distance_to(b.global_position) > 7.0
	_side = 1.0 if posmod(a.individual_seed + b.individual_seed, 2) == 0 else -1.0

static func _front(actor: Node3D) -> float:
	var preview: Node3D = actor._preview
	if not is_instance_valid(preview): return 0.0
	if not preview.has_meta(&"face_extent"):
		var bounds := preload("res://creatures/runtime/creature_limb_rig.gd").bounds(preview)
		preview.set_meta(&"face_extent", maxf(0.0, -bounds.position.z))
	return float(preview.get_meta(&"face_extent")) * preview.scale.z

func partner(actor: Node) -> Node3D:
	return second.get_ref() if first.get_ref() == actor else first.get_ref()

func is_guest(actor: Node) -> bool:
	return guest != null and guest.get_ref() == actor

func active() -> bool:
	return reason.is_empty()

func _release_guest(why: String) -> void:
	if guest == null: return
	var visitor: Node = guest.get_ref()
	if is_instance_valid(visitor): visitor.play_session_ended(self, why)
	guest = null

func cancel(why: String, caller: Node = null) -> void:
	if not active(): return
	if caller != null and is_guest(caller):
		_release_guest(why)
		return
	reason = why
	_release_guest(why)
	for handle: WeakRef in [first, second]:
		var actor: Node = handle.get_ref()
		if is_instance_valid(actor): actor.play_session_ended(self, why)

func valid() -> bool:
	if not active(): return false
	var a: Node3D = first.get_ref()
	var b: Node3D = second.get_ref()
	if not is_instance_valid(a) or not is_instance_valid(b):
		cancel("removed")
		return false
	if not a.play_available() or not b.play_available():
		cancel("priority")
		return false
	if a.get_world_3d() != b.get_world_3d() or a.global_position.distance_to(b.global_position) > MAX_DISTANCE:
		cancel("separated")
		return false
	if guest != null:
		var visitor: Node3D = guest.get_ref()
		if not is_instance_valid(visitor) or not visitor.play_available() or visitor.get_world_3d() != a.get_world_3d() \
				or visitor.global_position.distance_squared_to(a.global_position) > 49.0:
			_release_guest("left_chorus")
	return true

func advance(actor: Node, delta: float, frame: int) -> void:
	if not is_finite(delta) or delta <= 0.0 or actor != first.get_ref() or frame == _last_frame or not valid(): return
	_last_frame = frame
	elapsed += delta
	stage_elapsed += delta
	var a: Node3D = first.get_ref()
	var b: Node3D = second.get_ref()
	var distance: float = a.global_position.distance_to(b.global_position)
	_blocked = _blocked + delta if a.ai_state == "blocked" or b.ai_state == "blocked" else 0.0
	# A tree, the player or a steep bank may cut off a running game. Settle
	# into a stationary exchange in place instead of pushing at it for seconds.
	if _blocked > 0.3 and stage == "play" and routine != "echo":
		routine = "echo"
		_blocked = 0.0
		_refresh(a)
		_refresh(b)
	if _blocked > 1.5:
		cancel("blocked")
		return
	if stage == "approach":
		var gap := (b.global_position - a.global_position).slide(a.up_direction).length()
		if gap <= spacing + 0.35 and gap >= _greeting_minimum() and distance <= spacing + 0.75:
			_set_stage("greet")
		elif stage_elapsed >= APPROACH_LIMIT + (2.0 if _distant else 0.0):
			cancel("approach_timeout")
	elif distance > spacing + 2.0:
		cancel("separated")
	elif stage == "greet" and stage_elapsed >= GREETING_SECONDS:
		_set_stage("play")
	elif stage == "play" and stage_elapsed >= _duration:
		_set_stage("rest")
	elif stage == "rest" and stage_elapsed >= REST_SECONDS:
		cancel("complete")
	if active(): _exchange()

func _set_stage(value: String) -> void:
	stage = value
	stage_elapsed = 0.0
	_beat = -1
	if value == "play" and routine == "echo" and first.get_ref().has_method("invite_singer"):
		first.get_ref().invite_singer(self)
	if value == "rest":
		# A visitor belongs to the song, not the subsequent pair rest.
		if guest != null and _guest_notes == 2:
			var singer: Node3D = guest.get_ref()
			if is_instance_valid(singer):
				for partner_ref: WeakRef in [first, second]:
					var main: Node3D = partner_ref.get_ref()
					singer.remember_partner(main, "echo")
					main.remember_partner(singer, "echo")
		_release_guest("sang")
	_refresh(first.get_ref())
	_refresh(second.get_ref())

func _refresh(actor: Node) -> void:
	actor._sense_remaining = 0.0
	actor._steer_remaining = 0.0
	actor.get_node("ExpressionBehavior").request_sample()

func _exchange() -> void:
	if stage != "greet" and stage != "play" and not (stage == "approach" and _distant): return
	var beat := int(stage_elapsed / (0.78 if stage == "greet" else CALL_GAP))
	if beat == _beat: return
	_beat = beat
	# No delayed timer callbacks. Cancelling either partner stops the next note.
	var a: Node3D = first.get_ref()
	var b: Node3D = second.get_ref()
	if stage == "approach" and beat < 2:
		_signal(a if beat == 0 else b, "sing", &"contact" if beat == 0 else &"friend")
	elif stage == "greet" and beat < 2:
		_signal(a if beat == 0 else b, "bow" if not familiar and beat == 0 else "nod", &"friend" if routine not in ["echo", "vigil"] and not _distant else &"")
	elif stage == "play" and routine == "echo" and beat < 6:
		var voice := singer(beat)
		if voice != null:
			if is_guest(voice): _guest_notes += 1
			_signal(voice, "sing", &"contact" if beat < 3 else &"friend")
	elif stage == "play" and routine == "vigil" and beat in [0, 5]:
		_refresh(a)
		_refresh(b)
	elif stage == "play" and routine == "mirror":
		# One animal teaches a gesture, the other copies on the next beat.
		# Reverse roles halfway through, finish with both moving together.
		if beat < 6:
			var leader := a if beat < 2 or beat >= 4 else b
			var motion: String = MIRROR_BEATS[(floori(beat / 2.0) + posmod(a.individual_seed + b.individual_seed, 3)) % 3]
			_signal(leader if beat % 2 == 0 else partner(leader), motion)
		elif beat == 6:
			_signal(a, "sway", &"friend")
			_signal(b, "sway")
	elif stage == "play" and routine == "groom" and beat in [1, 3, 5]:
		_signal(a if beat != 3 else b, "brush")
		_signal(b if beat != 3 else a, "relax")
	elif stage == "play" and routine in ["circle", "trail"] and beat in [0, 3]:
		_signal(a if beat == 0 else b, "invite")

func singer(beat: int) -> Node3D:
	if beat % 3 == 0: return first.get_ref()
	if beat % 3 == 1: return second.get_ref()
	return guest.get_ref() if guest != null else null

func _signal(actor: Node3D, motion: String, voice: StringName = &"") -> void:
	var driver: Node = actor.get_node("ExpressionBehavior")
	driver.emotion.exchange(motion)
	driver.request_sample()
	if voice != &"": actor.audio_event.emit(voice)

func guarding(actor: Node3D) -> bool:
	return stage == "play" and routine == "vigil" and ((first.get_ref() == actor) == (stage_elapsed < VIGIL_TURN))

func watch_angle(actor: Node3D) -> float:
	if not guarding(actor): return 0.0
	return _side * 1.36 * sin(TAU * stage_elapsed / VIGIL_TURN)

func expression(actor: Node3D, context: Dictionary) -> void:
	if stage != "play" or routine != "vigil": return
	context["vigil"] = "guard" if guarding(actor) else "nap"
	context["look_yaw"] = 0.30 * cos(TAU * stage_elapsed / VIGIL_TURN) * _side if guarding(actor) else 0.0

func facing_partner(actor: Node3D) -> bool:
	if stage in ["greet", "rest"]: return true
	return stage == "play" and (routine in ["echo", "vigil", "mirror"] or (routine == "groom" and heading(actor).is_zero_approx()))

func description_key(actor: Node3D) -> String:
	if stage == "approach" and _distant: return "WILD_RECALL"
	if stage == "greet" and bond >= 2: return "WILD_CLOSE"
	if stage == "greet" and familiar: return "WILD_REUNION"
	if stage != "play": return ""
	if routine == "vigil": return "WILD_GUARD" if guarding(actor) else "WILD_NAP"
	if routine == "mirror":
		if _beat >= 6: return "WILD_DANCE"
		return "WILD_SHOW" if ((actor == first.get_ref()) == (_beat < 2 or _beat >= 4)) else "WILD_COPY"
	if routine == "trail": return "WILD_LEAD" if _leads(actor) else "WILD_TRAIL"
	return LABELS[routine]

func _leads(actor: Node3D) -> bool:
	return (first.get_ref() == actor) == (stage_elapsed < PLAY_SECONDS * 0.5)

func _greeting_minimum() -> float:
	return maxf(spacing * 0.75, face_contact + 0.08)

func _close_gap() -> float:
	return maxf(face_contact, maxf(spacing * 0.74, spacing - 0.62))

func pace(actor: Node3D) -> float:
	var other: Node3D = partner(actor)
	if not is_instance_valid(other): return 0.0
	var distance: float = actor.global_position.distance_to(other.global_position)
	if stage == "approach":
		return lerpf(0.26, 0.92, smoothstep(0.30, 2.1, absf(distance - spacing)))
	if stage != "play": return 0.0
	match routine:
		"groom": return 0.24
		"circle":
			return 0.42 + 0.48 * sin(PI * stage_elapsed / _duration)
		"trail":
			var wave := sin(TAU * stage_elapsed / PLAY_SECONDS)
			var speed := 0.24 + 0.77 * absf(wave)
			var gap := clampf(distance - spacing, -0.8, 0.8)
			return clampf(speed + gap * (-0.48 if _leads(actor) else 0.55), 0.18, 1.18)
	return 0.0

func heading(actor: Node3D) -> Vector3:
	var other: Node3D = partner(actor)
	if not is_instance_valid(other) or is_guest(actor): return Vector3.ZERO
	var toward: Vector3 = (other.global_position - actor.global_position).slide(actor.up_direction)
	var distance := toward.length()
	if distance < 0.01:
		if stage != "approach": return Vector3.ZERO
		return actor.global_basis.x.slide(actor.up_direction).normalized() * (1.0 if actor == first.get_ref() else -1.0)
	var forward := toward / distance
	if stage == "approach":
		if distance < _greeting_minimum(): return -forward
		return forward if distance > spacing + 0.15 else Vector3.ZERO
	if stage != "play": return Vector3.ZERO
	match routine:
		"groom":
			if distance > _close_gap() + 0.06: return forward
			if distance < _close_gap() - 0.14: return -forward
		"circle":
			var correction := clampf((distance - spacing) * 1.4, -1.0, 1.0)
			return (actor.up_direction.cross(forward) * _side + forward * correction).normalized()
		"trail":
			# The leader waits for the slower animal. Both turn when roles swap.
			if _leads(actor): return -forward if distance < spacing + 0.82 else Vector3.ZERO
			return forward if distance > spacing - 0.34 else Vector3.ZERO
	return Vector3.ZERO
