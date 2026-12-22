extends RefCounted
## Transient decisions on the existing perception tick. No world scans, new
## actors or persistent bonds. A destination is relative to the moving anchor.
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const FREE := ["rest","wander","herd"]
const RANGE := 8.5
var step := 0
var destination := Vector3.ZERO
var leg_left := 0.0
var graze_left := 0.0
var alarm_left := 0.0
const STARTLE := 0.88
var heard_warning := 0.0
var shelter_time := 0.0
# One measured escape lane, never a persistent handle to the predator.
const COVER_TIME := 1.65
var cover_left := 0.0
var _screen := Vector3.ZERO
var _ward: WeakRef
var peek := false
var intercept := Vector3.ZERO
var stalk_left := 0.0
var _hunt_id := 0
var _last_nose := Vector3.ZERO
var _sniffed := false
const REUNION := 2.45
var nuzzle_left := 0.0
var _kin_face: WeakRef

func reunion(other: CharacterBody3D) -> void:
	nuzzle_left = REUNION
	_kin_face = weakref(other)

func reunion_partner(a: CharacterBody3D) -> CharacterBody3D:
	if nuzzle_left <= 0.0 or _kin_face == null: return null
	var other: CharacterBody3D = _kin_face.get_ref()
	if not _kin(a,other) or a._play_session != null or other._play_session != null: return null
	if a._intent not in FREE or other._intent not in FREE or a._threat_timer > 0.0 or other._threat_timer > 0.0: return null
	if other.global_position.distance_squared_to(a.global_position) > 4.1*4.1: return null
	return other

func advance(dt: float) -> void:
	nuzzle_left = maxf(0.0,nuzzle_left-dt)
	cover_left = maxf(0.0, cover_left - dt)
	if cover_left <= 0.0: _ward = null
	heard_warning = maxf(0.0, heard_warning - dt)
	alarm_left = maxf(0.0,alarm_left-dt)
	leg_left = maxf(0.0,leg_left-dt)
	graze_left = maxf(0.0,graze_left-dt)
	stalk_left = maxf(0.0,stalk_left-dt)

func decide(a: CharacterBody3D) -> void:
	intercept = Vector3.ZERO
	var was_peeking := peek
	peek = false
	if a.ecological_role == "predator":
		_track_prey(a)
		return
	if a.colony_id.is_empty() or a.ecological_role != "grazer": return
	if a._intent == "flee":
		graze_left = 0.0
		leg_left = 0.0
		_warn(a)
		return
	var relative := reunion_partner(a)
	if relative != null and a.walk == null and a._meal_rest <= 0.0 and a._water_rest <= 0.0:
		a._goal = relative.global_position
		a._rally_look = relative.global_position - a.global_position
		a._intent = "herd" if a._rally_look.length() > 2.38 and nuzzle_left > 1.15 else "rest"
		a._formation = "beside"
		return
	if a.route != null and a._intent != "watch": return
	if a.walk != null or a._recovering or a._returning or a._memory > 0.0 or a._threat_timer > 0.0 \
		or a._play_session != null or a._meal_rest > 0 or a._water_rest > 0 or a._cooldown > 0 \
		or a._needs.get("seeking",false) or a._drinking.get("seeking",false): return
	if a._intent not in FREE and a._intent != "watch": return
	var guardian: CharacterBody3D
	var nearest := INF
	var company := false
	for peer: Node3D in a._visible_nestmates:
		if not _kin(a,peer) or peer.ai_state not in ["rest","herd","wander","watch"]: continue
		company = true
		if peer.wild_rank == "young": continue
		var distance := a.global_position.distance_squared_to(peer.global_position)
		if (peer.wild_rank == "alpha" and distance < 49.0) or distance < nearest:
			guardian = peer
			nearest = distance
			if peer.wild_rank == "alpha" and distance < 49.0: break
	if a._intent == "watch":
		if a.wild_rank == "young" and a._approachable and is_finite(a._watch_distance) and nearest < 49.0:
			peek = true
			if not was_peeking:
				_sniffed = false
				_gesture(a,"tilt")
			if not _sniffed and a._watch_distance < 5.4:
				_sniffed = true
				# Leave a moment to greet the youngster after its approach.
				a._watch_left = maxf(a._watch_left,2.4)
				_gesture(a,"nod")
				a.audio_event.emit(&"contact")
		return
	if a._formation == "wait": return
	# Finish the current leg even after turning away from the others.
	if a.wild_rank == "alpha" and (company or leg_left>0.0 or graze_left>0.0):
		_lead(a)
	elif guardian != null and (a.wild_rank == "young" or guardian._formation == "lead"):
		_accompany(a,guardian)

func _kin(a: CharacterBody3D, peer: Node3D) -> bool:
	return is_instance_valid(peer) and peer.is_inside_tree() and not peer.is_queued_for_deletion() \
		and peer.has_method("_same_play_species") and peer.is_physics_processing() and not peer.is_dead \
		and peer.colony_id == a.colony_id and a._same_play_species(peer)

func _lead(a: CharacterBody3D) -> void:
	# A finite leg cannot hold a group against a cliff indefinitely.
	if graze_left > 0.0:
		a._formation = "graze"
		a._intent = "rest"
		return
	if leg_left <= 0.0:
		var theta := float(posmod(a.individual_seed,61))*TAU/61.0 + step*2.39996
		var across: Vector3 = (a.global_basis.x*cos(theta)+a.global_basis.z*sin(theta)).slide(a.up_direction).normalized()
		destination = across * minf(RANGE,a.territory_radius*0.72)
		step += 1
		leg_left = 11.0
	var point: Vector3 = a._anchor + destination
	if a._flat_distance(a.global_position,point) < 1.65:
		graze_left = 3.2
		leg_left = 0.0
		a._intent = "rest"
		a._formation = "graze"
		_gesture(a,"nod")
		return
	a._intent = "herd"
	a._formation = "lead"
	a._goal = point

func _accompany(a: CharacterBody3D, adult: CharacterBody3D) -> void:
	var ahead: Vector3 = (-adult._visual_root.global_basis.z).slide(a.up_direction).normalized()
	var side: Vector3 = ahead.cross(a.up_direction)
	var young: bool = a.wild_rank == "young"
	var point: Vector3 = adult.global_position - ahead*(1.9 if young else 2.45)
	point += side * (-1.6 if young else 1.2 + posmod(a.individual_seed,5)*0.45)
	if a._flat_distance(a.global_position,point) < 1.5 or (adult._formation!="lead" and a._flat_distance(a.global_position,adult.global_position)<2.9):
		a._intent = "rest"
		a._formation = "graze" if adult._formation=="graze" else "beside"
		a._rally_look = adult.global_position - a.global_position
	else:
		a._intent = "herd"
		a._formation = "trot" if young else "follow"
		a._goal = point

func _gesture(a: CharacterBody3D, motion: String) -> void:
	var driver := a.get_node("ExpressionBehavior")
	driver.emotion.exchange(motion)
	driver.request_sample()

func _warn(a: CharacterBody3D) -> void:
	# Only a direct sighting of a predator can initiate a call. Listeners
	# receive a single point, with no target handle to update it or relay it.
	if alarm_left > 0.0 or a._threat_timer > 0.0 or not is_instance_valid(a._target): return
	var danger: Node3D = a._target
	if danger.get("ecological_role") != "predator" or danger.get("is_dead") == true \
		or not danger.is_physics_processing() or not a.can_perceive(danger,9.0): return
	var count := 0
	for peer: Node3D in a._sensed_neighbors:
		if not _kin(a,peer) or peer._threat_timer>0.0 or peer._returning or peer.walk!=null: continue
		var can_cover: bool = a.wild_rank != "young" and peer.wild_rank == "young" and _ward == null \
			and peer.herd.cover_left <= 0.0 and a.global_position.distance_squared_to(peer.global_position) < 30.25
		if peer._memory > 0.0 and not (can_cover and peer._intent == "flee"): continue
		if peer.get_node("SocialBehavior").attention_remaining>0.0: continue
		if a.global_position.distance_squared_to(peer.global_position)>100.0 or not Steering.clear_sight(a,peer): continue
		if can_cover:
			_protect(a, peer)
			# A youngster that independently saw the danger retains its
			# own target, memory and escape direction.
			if peer._memory > 0.0: continue
		peer._stop_play("alarm")
		peer._flee_warning(a._last_seen)
		peer._formation = ""
		peer.herd.peek = false
		count += 1
		if count==3: break
	var warned_neighbor: bool = a.crossing != null and a.crossing.warn(a)
	if count or _ward != null or warned_neighbor:
		a.audio_event.emit(&"warn")
		alarm_left = 6.0

func _protect(a: CharacterBody3D, peer: CharacterBody3D) -> void:
	var away := (a.global_position - Vector3(a._last_seen)).slide(a.up_direction).normalized()
	var side := (peer.global_position - a.global_position).slide(a.up_direction).slide(away)
	# Close the lateral gap without ever heading toward the hunter. At
	# immediate bite range keep full escape speed, even during the display.
	_screen = side.limit_length(1.0)
	_ward = weakref(peer)
	cover_left = COVER_TIME
	peer.herd.cover_left = COVER_TIME
	for member: CharacterBody3D in [a, peer]:
		member._steer_remaining = 0.0
		member.get_node("ExpressionBehavior").request_sample()


func protecting() -> bool:
	if cover_left <= 0.0 or _ward == null: return false
	var young: Node3D = _ward.get_ref()
	return is_instance_valid(young) and young.is_inside_tree() and not young.is_queued_for_deletion() \
		and young.is_physics_processing() and not young.is_dead and young._intent == "flee"


func screen_heading(escape: Vector3) -> Vector3:
	if not protecting() or escape.is_zero_approx(): return escape
	var step := smoothstep(0.18, 1.12, cover_left)
	return (escape + _screen.slide(escape) * 0.95 * step).normalized()


func brace(a: CharacterBody3D) -> float:
	if cover_left < COVER_TIME - 0.68 or a._intent != "flee" or not protecting() or a._threat_timer > 0.0: return 0.0
	var distance := a.global_position.distance_to(a._last_seen)
	return smoothstep(4.0, 5.8, distance) * smoothstep(COVER_TIME - 0.68, COVER_TIME - 0.40, cover_left)


func _track_prey(a: CharacterBody3D) -> void:
	# The hunting layer already required unobstructed vision, a hungry
	# predator, and an eligible wild prey. No lead on player or unseen prey.
	if a._intent != "hunt" or not is_instance_valid(a._hunt_target):
		_hunt_id = 0
		stalk_left = 0.0
		return
	var prey: Node3D = a._hunt_target
	var offset := (prey.global_position-a.global_position).slide(a.up_direction)
	if _hunt_id != prey.get_instance_id():
		_hunt_id = prey.get_instance_id()
		stalk_left = 0.72 if offset.length()>5.5 else 0.0
	elif offset.length()>3.0 and stalk_left<=0.0:
		var motion := (prey.global_position-_last_nose).slide(a.up_direction)
		if motion.length_squared() < 2.25:
			intercept = (motion*2.1).limit_length(1.45)
	_last_nose = prey.global_position
	if offset.length() <= 3.0: stalk_left = 0.0

func shift_origin(shift: Vector3) -> void:
	if _hunt_id: _last_nose += shift
