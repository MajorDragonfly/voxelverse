extends RefCounted
## Actor-relative gestures. The shared clock chooses who acts. The local
## anatomy sets the reach of the planted body and the scraping forefoot.
const Family = preload("res://creatures/ai/wildlife_family_game.gd")


static func pulse(t: float, start: float, peak: float, end: float) -> float:
	return smoothstep(start,peak,t) * (1.0 - smoothstep(peak,end,t))


static func _rake(pose: Dictionary, t: float, duration: float, strength: float, side: float) -> void:
	var u := clampf(t / duration,0.0,1.0)
	var load_leg := smoothstep(0.0,0.23,u) * (1.0 - smoothstep(0.72,1.0,u)) * strength
	if load_leg <= 0.0: return
	var lift := pulse(u,0.14,0.34,0.51)
	var release := pulse(u,0.68,0.79,0.92)
	var forward := smoothstep(0.17,0.42,u) - 1.66 * smoothstep(0.47,0.72,u) + 0.66 * smoothstep(0.74,0.92,u)
	pose["paw_side"] = side
	if u >= 0.51 and u < 0.70: pose["scatter"] = true
	pose["paw"] = Vector3(0.036 * side * lift,0.23 * lift + 0.09 * release,-0.27 * forward) * strength
	pose["paw_roll"] = (0.25 * lift - 0.18 * release) * strength
	pose["shift"] = Vector3(-0.063 * side,0.0,0.035 * forward) * load_leg
	pose["lean"] = 0.10 * side * load_leg
	pose.body_drop += 0.056 * load_leg
	pose.neck_nod += 0.15 * load_leg * (lift - 0.82 * pulse(u,0.43,0.62,0.92))
	pose.arm_pitch -= 0.48 * load_leg * forward
	pose.tail_yaw += side * load_leg * 0.35
	pose.ear -= load_leg * 0.36


static func lesson(a: Node3D, game: Family, pose: Dictionary) -> void:
	var t := game.stage_elapsed
	var calf := not game.senior(a)
	var side := game._side * (-1.0 if calf else 1.0)
	var dip: float
	if calf:
		# Watch the raised paw, make a small attempt, then commit.
		var watch := pulse(t,0.12,0.95,2.38)
		pose.head_roll += 0.28 * side * watch
		pose.look_yaw += side * watch * 0.13
		pose.neck_nod -= 0.24 * watch
		pose.ear += 0.67 * watch
		_rake(pose,t - 2.43,1.04,0.60,side)
		_rake(pose,t - 3.58,1.23,1.10,side)
		dip = smoothstep(2.42,3.40,t) * (1.0 - smoothstep(4.85,5.47,t))
		var rise := pulse(t,4.92,5.35,6.21)
		pose.body_pitch += 0.14 * rise
		pose.neck_nod += 0.23 * rise
		pose.ear += rise * 0.72
		pose.tail_yaw += sin((t - 5.0) * 11.0) * rise * 0.35
	else:
		_rake(pose,t,1.24,1.0,side)
		_rake(pose,t - 1.12,1.12,0.87,side)
		dip = smoothstep(0.10,0.64,t) * (1.0 - smoothstep(2.10,2.89,t))
		var watch := pulse(t,2.59,3.85,5.41)
		pose.neck_nod -= 0.21 * watch
		pose.head_roll += side * 0.14 * watch
		pose.ear += pulse(t,4.23,4.47,4.91) * 0.77
		pose.eye_open *= 1.0 - 0.76 * pulse(t,5.05,5.32,5.76)
	pose.lower = maxf(pose.lower, 0.73 * dip)
	pose.head_pitch -= 0.22 * dip
	pose.neck_turn += side * 0.16 * dip
	pose.neck_nod += sin(10.3 * t) * 0.06 * dip
	pose.tail_yaw *= 1.0 - 0.63 * dip


static func learned(a: Node3D, game: Family, pose: Dictionary) -> void:
	var adult := game.senior(a)
	var t := game.stage_elapsed
	var side := game._side * (1.0 if adult else -1.0)
	var offset := 0.65 if adult else 0.035
	_rake(pose,t - offset,0.96,0.84 if adult else 1.0,side)
	var nod := pulse(t,offset,offset + 0.47,offset + 0.96)
	pose.neck_nod -= 0.23 * nod
	pose.head_roll += 0.13 * side * nod
	pose.lower += 0.42 * nod
	pose.ear += 0.7 * pulse(t,0.08 if adult else 0.82,0.37 if adult else 1.17,0.74 if adult else 1.64)


static func spar(a: Node3D, other: Node3D, game: Family, pose: Dictionary) -> void:
	var t := game.stage_elapsed
	var elder := game.senior(a)
	var sign_role := 1.0 if elder else -1.0
	if not elder: _rake(pose,t,0.95,1.0,game._side)
	var down := smoothstep(0.16 if elder else 0.53,1.35,t) * (1.0 - smoothstep(4.07,4.82,t))
	var push := pulse(t,1.92,2.42,3.03)
	var answer := pulse(t,2.88,3.76,4.38)
	var drive := (answer - push) * sign_role
	var load_chest := (0.58 * down + 0.42 * (push + answer))
	pose["pressure"] = drive
	pose.body_pitch -= down * 0.115
	pose.body_drop += 0.10 * load_chest
	pose.head_pitch -= down * 0.19
	pose.neck_nod -= 0.13 * down
	pose.tail_yaw *= 1.0 - 0.88 * down
	pose.ear -= 0.73 * down
	pose.eye_open *= 1.0 - 0.46 * load_chest
	pose.breathing += 0.045 * load_chest
	pose.head_roll += (0.16 * push - 0.22 * answer) * sign_role
	pose["lean"] = pose.get("lean",0.0) + 0.085 * drive
	if t > 1.30: pose["shift"] = Vector3(0.034 * drive,0.0,-0.064 * drive)
	if t >= 4.12:
		var up := pulse(t,4.12,4.77,6.56)
		pose.neck_nod += up * (0.22 if elder else -0.07)
		pose.ear += up * (0.56 if elder else -0.48)
		pose.tail_pitch += up * (-0.12 if elder else 0.48)
	if not game._met: return
	var toward := other.global_position - a.global_position
	var line := toward.slide(a.up_direction).normalized()
	var facing := minf(-a._visual_root.global_basis.z.dot(line),other._visual_root.global_basis.z.dot(line))
	var touch := smoothstep(1.37,2.08,t) * (1.0 - smoothstep(4.00,4.44,t))
	touch *= smoothstep(0.70,0.96,facing)
	if touch <= 0.0: return
	var own: Vector3 = a._preview.resting_muzzle()
	var peer: Vector3 = other._preview.resting_muzzle()
	if not own.is_finite() or not peer.is_finite(): return
	# Both snouts follow one midpoint, first towards the defender and then
	# back towards the challenger. Never read a previous frame's posed face.
	var axes: Basis = a._visual_root.global_basis
	var extent := minf(a._preview.scale.y,other._preview.scale.y)
	var point: Vector3 = (axes * own + toward + other._visual_root.global_basis * peer) * 0.5
	point += (line * 0.185 * drive - a.up_direction * (0.30 + 0.11 * load_chest)) * extent
	pose["meet"] = touch
	pose["meet_point"] = axes.inverse() * point + Vector3.RIGHT * 0.046 * extent


static func chorus(a: Node3D, s: RefCounted, pose: Dictionary) -> void:
	var beat := floori(s.stage_elapsed / s.CALL_GAP)
	if beat >= 6: return
	var source: Node3D = s.singer(beat)
	if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion(): return
	var u: float = fposmod(s.stage_elapsed, s.CALL_GAP) / s.CALL_GAP
	if a == source:
		var voice := pulse(u,0.08,0.42,0.94)
		pose.neck_nod += 0.15 * voice
		pose.breathing += 0.051 * pulse(u,0.0,0.29,0.81)
		pose.eye_open *= 1.0 - 0.69 * voice
		pose.tail_pitch -= voice * 0.18
	else:
		var hear := pulse(u,0.06,0.38,1.0)
		var offset: Vector3 = a._visual_root.global_basis.inverse() * (source.global_position - a.global_position)
		var look := clampf(atan2(-offset.x,-offset.z),-0.60,0.60)
		pose.neck_turn += look * hear
		pose.look_yaw = lerpf(pose.look_yaw,0.51 * look,hear)
		pose.ear += 0.92 * pulse(u,0.02,0.26,0.69)
		pose.head_roll += 0.14 * hear * (1.0 if s.is_guest(a) else -1.0)
		pose.tail_yaw *= 1.0 - 0.85 * hear

static func company(a: CharacterBody3D, pose: Dictionary) -> void:
	var cue: RefCounted = a.company
	var t: float = cue.elapsed
	match cue.action:
		"audience":
			var offset: Vector3 = cue.look(a)
			if offset.is_zero_approx(): return
			var local: Vector3 = a._visual_root.global_basis.inverse() * offset
			var scene: RefCounted = cue.game(a)
			var response := smoothstep(0.0,0.44,t) * (1.0 - smoothstep(scene._duration - 0.6,scene._duration,scene.stage_elapsed))
			var look := clampf(atan2(-local.x,-local.z),-0.58,0.58)
			pose.look_yaw = lerpf(pose.look_yaw,0.44 * look,response)
			pose.neck_turn += look * response * 0.74
			pose.head_roll += 0.15 * sin(t * 3.2) * response
			pose.ear += 0.49 * response
			if scene.routine == "spar":
				var start: float = scene.stage_elapsed
				var flinch := pulse(start,2.28,2.62,3.04) + pulse(start,3.63,3.94,4.42)
				pose.body_drop += 0.12 * flinch
				pose.neck_nod += 0.27 * flinch
				pose.ear -= 0.81 * flinch
				pose.eye_open *= 1.0 - 0.69 * flinch
		"yawn","answer":
			# Raise the muzzle first, let the jaw follow, then relax into the
			# same nap the animal would take without the contagious cue.
			var rise := pulse(t,0.02,0.97,2.51)
			var yawn := pulse(t,0.31,1.30,2.14)
			var awake := 1.0 - smoothstep(1.02,2.52,t)
			pose.curl *= 1.0 - awake
			pose.body_drop *= 1.0 - awake
			pose.body_pitch += 0.18 * awake + 0.09 * rise
			pose.neck_turn *= 1.0 - awake
			pose.neck_nod += 0.38 * rise
			pose.head_pitch += 0.47 * rise
			pose.eye_open = maxf(pose.eye_open,0.71 * awake) * (1.0 - 0.96 * yawn)
			pose.ear -= 0.76 * yawn
			pose.breathing += 0.046 * rise
			pose.mouth_open = maxf(pose.mouth_open,yawn)
		"stretch":
			var wake := smoothstep(0.0,1.35,t)
			var bow := pulse(t,0.04,0.63,1.37)
			pose.curl *= 1.0 - wake
			pose.body_drop = pose.body_drop * (1.0 - wake) + 0.085 * bow
			pose.body_pitch = pose.body_pitch * (1.0 - wake) - 0.16 * bow
			pose.neck_nod += 0.21 * pulse(t,0.71,1.20,1.61)
			pose.neck_turn *= 1.0 - wake
			pose.head_pitch *= 1.0 - wake
			pose.ear += 0.65 * wake
			pose.eye_open = maxf(pose.eye_open,wake)
			pose.tail_pitch -= 0.48 * bow
			pose["shift"] = Vector3.BACK * 0.055 * bow
		"shake":
			var whip := pulse(t,0.20,0.74,1.61)
			var angle := (t - 0.23) * TAU * 3.47
			if t >= 0.40 and t < 0.67: pose["spray"] = -1.0
			if t >= 0.82 and t < 1.12: pose["spray"] = 1.0
			# A damped travelling wave from the wet muzzle to the tail.
			pose.neck_turn += sin(angle) * whip * 0.42
			pose.head_roll += sin(angle - 0.52) * whip * 0.40
			pose.neck_nod += pulse(t,0.04,0.47,1.72) * 0.17
			pose.ear += sin(angle - 1.54) * whip
			pose.eye_open *= 1.0 - whip
			pose["lean"] = 0.105 * sin(angle - 1.28) * whip
			pose.body_drop += 0.055 * whip
			pose.tail_yaw += 0.55 * sin(angle - 2.45) * pulse(t,0.35,1.03,1.92)
		"flinch":
			var avoid := pulse(t,0.02,0.29,0.96)
			pose.head_roll += avoid * 0.19
			pose.neck_nod += avoid * 0.21
			pose.eye_open *= 1.0 - 0.96 * pulse(t,0.02,0.19,0.54)
			pose.ear -= avoid * 0.74
