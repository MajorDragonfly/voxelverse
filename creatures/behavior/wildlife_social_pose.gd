extends RefCounted
## Sample the current exchange, including a duet's optional third voice.
## Only the live session owns the clock, movement and relationship changes.
const FamilyPose = preload("res://creatures/behavior/wildlife_family_pose.gd")
const Play = preload("res://creatures/ai/wildlife_play_session.gd")


static func apply(a: Node3D, pose: Dictionary) -> void:
	if pose.state == "hurt": return
	if a.ai_state == "alert" and a._warning > 0.0:
		_display(pose, sin(PI * clampf(a._warning / a.warning_seconds, 0.0, 1.0)))
		return
	if a.ai_state == "flee":
		if a.herd.cover_left > 0.0:
			var u: float = 1.0 - a.herd.cover_left / a.herd.COVER_TIME
			if a.wild_rank == "young":
				pose.ear -= 0.55 * sin(PI * u)
				pose.neck_nod -= 0.18 * sin(PI * u)
			elif a.herd.protecting():
				_display(pose, a.herd.brace(a) * smoothstep(0.0, 0.08, u))
		return
	if not a.company.action.is_empty():
		FamilyPose.company(a,pose)
		return
	if a.herd.nuzzle_left > 0.0:
		var parent: CharacterBody3D = a.herd.reunion_partner(a)
		if parent != null and a.ai_state == "rest":
			_reunion(a,parent,pose)
			return
	var session: Play = a._play_session
	if session == null or not session.active() or a._intent not in a.PLAY_INTENTS: return
	var other: Node3D = session.partner(a)
	if not is_instance_valid(other) or not other.is_inside_tree() or other.is_queued_for_deletion() \
			or other.is_dead or other._play_session != session: return
	if session.stage == "greet" and session.routine == "trail" and session is FamilyPose.Family and session.reprise:
		FamilyPose.learned(a,session,pose)
		return
	if session.stage == "play":
		match session.routine:
			"echo":
				FamilyPose.chorus(a,session,pose)
				return
			"lesson":
				FamilyPose.lesson(a,session,pose)
				return
			"spar":
				FamilyPose.spar(a,other,session,pose)
				return
	if session.is_guest(a) or session.routine == "spar": return
	var t := session.stage_elapsed
	var first: bool = session.first.get_ref() == a
	var young: bool = a.wild_rank == "young"
	if session.stage == "play" and session.routine in ["circle", "trail"]:
		if young:
			_prance(pose, t, first)
		return
	var grooming := session.stage == "play" and session.routine == "groom"
	var family: bool = not a.colony_id.is_empty() and a.colony_id == other.colony_id
	if not grooming and not (session.stage == "greet" and (family or session.familiar)): return
	var toward := other.global_position - a.global_position
	var gap := toward.slide(a.up_direction).length() - session.face_contact
	var direction := toward.slide(a.up_direction).normalized()
	var facing := minf(-a._visual_root.global_basis.z.dot(direction), other._visual_root.global_basis.z.dot(direction))
	var close := (1.0 - smoothstep(0.48, 0.98, gap)) * smoothstep(0.65, 0.96, facing)
	if close <= 0.0: return
	# Both animals approach the same point in space. Youngsters tip their
	# noses up and the taller animal bends down. Never move a physics body.
	var enter := 0.10 if first else 0.30
	var end := Play.PLAY_SECONDS if grooming else Play.GREETING_SECONDS
	var touch := close * smoothstep(enter, enter + 0.47, t) * (1.0 - smoothstep(end - 0.43, end, t))
	var sweep := sin(TAU * (t - enter) / 1.40)
	# Solve against rest sockets, never the partner's last rendered frame:
	# swapping the two actors' process order cannot change the result.
	var nose: Vector3 = a._preview.resting_muzzle()
	var partner: Vector3 = other._preview.resting_muzzle()
	if not nose.is_finite() or not partner.is_finite(): return
	var reach: float = a._preview.scale.y / maxf(a._preview.scale.y + other._preview.scale.y, 0.01)
	var local: Vector3 = a._visual_root.global_basis.inverse() * toward
	var basis: Basis = a._visual_root.global_basis.inverse() * other._visual_root.global_basis
	var target := nose.lerp(local + basis * partner, reach)
	target.x += (0.036 + 0.042 * sweep) * a._preview.scale.y
	pose["meet"] = touch
	pose["meet_point"] = target
	pose.body_pitch *= 1.0 - 0.60 * touch
	pose.head_pitch *= 1.0 - 0.40 * touch
	pose.head_roll += touch * 0.26 * (1.0 if first else -1.0)
	pose.neck_turn += touch * (0.10 + sweep * 0.085)
	pose.eye_open *= 1.0 - 0.52 * touch
	pose.tail_yaw += touch * 0.27 * sweep
	if not grooming: return
	# Three strokes on the existing brush/relax beats. The receiver leans
	# into a stroke before answering with its own on the next beat.
	var beat := floori(t / Play.CALL_GAP)
	if beat not in [1, 3, 5]: return
	var u := fposmod(t, Play.CALL_GAP) / Play.CALL_GAP
	var pulse := touch * pow(sin(PI * u), 2.0)
	if first == (beat != 3):
		pose["brush"] = pulse
		pose.meet_point.y += 0.105 * pulse * sin(TAU * u) * a._preview.scale.y
		pose.neck_nod += pulse * 0.21 * sin(TAU * u)
		pose.mouth_open = maxf(pose.mouth_open, pulse * 0.29)
		pose.ear += pulse * 0.55
	else:
		pose["tuck"] = pulse
		pose.neck_nod += 0.12 * pulse
		pose.eye_open *= 1.0 - 0.92 * pulse
		pose.head_roll -= 0.20 * pulse


static func _prance(pose: Dictionary, t: float, first: bool) -> void:
	# Two short invitations per chase, with a delayed answer. Feet lift
	# only during the airborne part; bend and recover around each landing.
	for start: float in [0.12, Play.CALL_GAP * 3.0]:
		var u := t - start - (0.0 if first else 0.40)
		if u < 0.0 or u >= 0.92: continue
		var takeoff := smoothstep(0.0, 0.19, u) * (1.0 - smoothstep(0.19, 0.34, u))
		var flight := clampf((u - 0.27) / 0.37, 0.0, 1.0)
		var arc := 4.0 * flight * (1.0 - flight)
		var land := smoothstep(0.58, 0.70, u) * (1.0 - smoothstep(0.70, 0.92, u))
		pose["bound"] = arc
		pose.body_drop += 0.085 * (takeoff + 0.66 * land)
		pose.body_pitch += 0.19 * arc * (1.0 - 2.0 * flight) - 0.10 * takeoff
		pose.neck_nod += 0.17 * arc
		pose.tail_pitch -= 0.45 * arc
		pose.ear += 0.84 * arc


static func _display(pose: Dictionary, amount: float) -> void:
	pose["display"] = amount
	pose.neck_nod += 0.26 * amount
	pose.body_pitch -= 0.10 * amount
	pose.breathing += 0.065 * amount
	pose.body_drop += 0.064 * amount
	pose.ear -= 0.82 * amount
	pose.arm_pitch -= 0.46 * amount
	pose.mouth_open = maxf(pose.mouth_open, 0.90 * amount)
	pose.eye_open *= 1.0 - 0.30 * amount


static func _reunion(a: CharacterBody3D, peer: CharacterBody3D, pose: Dictionary) -> void:
	var age: float = a.herd.REUNION - a.herd.nuzzle_left
	var young: bool = a.wild_rank == "young"
	var offset := peer.global_position - a.global_position
	var facing := minf(-a._visual_root.global_basis.z.dot(offset.normalized()),peer._visual_root.global_basis.z.dot(offset.normalized()))
	var weight := smoothstep(0.32,0.93,age) * smoothstep(0.0,0.64,a.herd.nuzzle_left) * smoothstep(0.52,0.94,facing)
	var bow := sin(age*5.2)*weight
	pose.head_roll += weight*(0.15 if young else -0.14)
	pose.eye_open *= 1.0-weight*0.49
	pose.tail_yaw += bow*(0.45 if young else 0.21)
	pose.ear += bow*0.17
	var own: Vector3 = a._preview.resting_muzzle()
	var other: Vector3 = peer._preview.resting_muzzle()
	if not own.is_finite() or not other.is_finite(): return
	var target: Vector3 = a._visual_root.global_basis.inverse() * (offset + peer._visual_root.global_basis*other)
	pose["meet"] = weight
	pose["meet_point"] = own + ((target-own)*0.5).limit_length(0.52) + Vector3.UP*bow*0.038
