extends RefCounted
## One itinerary per active wandering family. Only body-relative places and
## simulation time go into the region record. A stop never owns an animal.
const Space = preload("res://world/surface/gameplay_space.gd")
const Shore = preload("res://creatures/ai/shore_water_search.gd")
const REACH := 48.0
const IDLE := ["rest", "wander", "herd"]
var plan := initial()
var _members: Array[WeakRef] = []
var _guide: WeakRef
var _review := 0.0
var _probe := 0
var _avoid: Variant
var _retry := 0.0
var _closest := INF
var _stalled := 0.0
var guest: WeakRef
var _guided_leg := -1
var _yawn_leg := -1

# Only one initiator per clearing. Other animals must see the gesture.
func begin_yawn() -> bool:
	if not plan.settled or plan.kind != "rest" or _yawn_leg == plan.leg: return false
	_yawn_leg = plan.leg
	return true


func leader() -> CharacterBody3D:
	var a: CharacterBody3D = _guide.get_ref() if _guide else null
	return a if _available(a) else _elect()

func members() -> Array[CharacterBody3D]:
	var active: Array[CharacterBody3D] = []
	for ref in _members:
		var a: CharacterBody3D = ref.get_ref()
		if _available(a) and a.route == self: active.append(a)
	return active

func visitor() -> RefCounted:
	return guest.get_ref() if guest else null

func end_visit(sender: RefCounted) -> void:
	if visitor() != sender: return
	guest = null
	_guided_leg = -1

# A recommendation is an ordinary, expiring family destination. Only a
# real member can settle it. Hunger, thirst, obstructions and danger can
# pre-empt it, and an unloaded guest leaves no special AI instructions.
func recommend(sender: RefCounted, kind: String, point: Vector3, sip: Vector3) -> bool:
	var a := leader()
	if a == null or sender == null or visitor() != sender or not a.can_join_walk(): return false
	if kind not in ["rest","food","water"] or not point.is_finite(): return false
	if kind == "water" and not sip.is_finite(): return false
	if a.global_position.distance_to(point) > REACH or not Space.ground_ready(a,point): return false
	if plan.kind in ["water","food"] and kind != plan.kind: return false
	plan.erase("water")
	_target_stop(a,kind,point)
	if kind == "water": plan["water"] = Space.encode(a,sip)
	_guided_leg = plan.leg
	_review = 0.0
	return true

func guided() -> bool:
	return visitor() != null and int(plan.leg) == _guided_leg


static func initial() -> Dictionary:
	return {"schema":1, "leg":0, "kind":"", "left":0.0, "settled":false}

func join(a: CharacterBody3D, saved: Dictionary) -> void:
	# Siblings can stream in on different frames and from different pages.
	if _members.is_empty() or int(saved.leg) > int(plan.leg):
		plan = saved.duplicate(true)
		_closest = INF
		_stalled = 0.0
	_members.append(weakref(a))
	a.route = self
	_elect()

func snapshot() -> Dictionary:
	return plan.duplicate(true)

func _available(a: CharacterBody3D) -> bool:
	return is_instance_valid(a) and a.is_inside_tree() and not a.is_queued_for_deletion() \
		and not a.is_dead and a.is_physics_processing() and a.walk == null

func _elect() -> CharacterBody3D:
	var first: CharacterBody3D
	for i in range(_members.size()-1, -1, -1):
		var animal: CharacterBody3D = _members[i].get_ref()
		if not is_instance_valid(animal) or animal.is_queued_for_deletion() or not animal.is_inside_tree():
			_members.remove_at(i)
			continue
		if not _available(animal): continue
		if first == null or animal.wild_rank == "alpha" or (first.wild_rank == "young" and animal.wild_rank != "young"):
			first = animal
	_guide = weakref(first) if first != null else null
	return first

func advance(a: CharacterBody3D, dt: float) -> void:
	if _guide == null or _guide.get_ref() != a: return
	plan.left = maxf(0.0, plan.left - dt)
	_review = maxf(0.0, _review - dt)
	_retry = maxf(0.0, _retry - dt)
	if _retry <= 0.0: _avoid = null
	if not plan.settled and a._intent == "herd" and a._formation == "lead":
		_stalled += dt

func _target_stop(a: CharacterBody3D, kind: String, goal: Vector3) -> void:
	plan.merge({"kind":kind, "target":Space.encode(a, goal), "leg":int(plan.leg)+1,
		"settled":false, "left":36.0}, true)
	_closest = INF
	_stalled = 0.0
	_review = 1.0
	a._steer_remaining = 0.0

func _leave(a: CharacterBody3D) -> void:
	if plan.has("target"):
		_avoid = plan.target
		_retry = 12.0
	if plan.kind == "rest" and plan.settled:
		if plan.has("last"): plan["previous"] = plan.last
		plan["last"] = plan.target
	plan.erase("target")
	plan.erase("water")
	plan.merge({"leg":int(plan.leg)+1, "kind":"", "left":0.0, "settled":false}, true)
	_review = 0.0
	_stalled = 0.0
	a._steer_remaining = 0.0

func _nearest(a: CharacterBody3D, group: StringName, food: bool) -> Vector3:
	var best := Vector3.INF
	var limit := INF
	var avoid := Space.resolve(a, _avoid) if _avoid != null else Vector3.INF
	var last := Space.resolve(a, plan.last) if plan.has("last") else Vector3.INF
	var previous := Space.resolve(a, plan.previous) if plan.has("previous") else Vector3.INF
	# Both groups are owned by the active plant stream (at most 16 sites).
	for spot: Node3D in a.get_tree().get_nodes_in_group(group):
		if spot.is_queued_for_deletion() or spot.get_world_3d() != a.get_world_3d(): continue
		var point := spot.global_position
		var distance := point.distance_to(a.global_position)
		if distance >= REACH or (not food and distance < 7.0): continue
		if avoid.is_finite() and point.distance_to(avoid) < 3.0: continue
		# Prefer a new meadow over shuttling between the two nearest clearings.
		if not food:
			if last.is_finite() and point.distance_to(last) < 3.0: continue
			if previous.is_finite() and point.distance_to(previous) < 3.0: distance += REACH
		if distance >= limit: continue
		if not Space.ground_ready(a, point): continue
		if food and (a._avoided.has(spot.get_instance_id()) or not spot.has_food_available()): continue
		best = point
		limit = distance
	return best

func _needs(a: CharacterBody3D) -> bool:
	var thirst := INF
	var hunger := INF
	var bank := Vector3.INF
	var sip := Vector3.INF
	var meal := Vector3.INF
	for ref: WeakRef in _members:
		var other: CharacterBody3D = ref.get_ref()
		if not _available(other) or other._memory > 0.0 or a.global_position.distance_to(other.global_position) > 16.0: continue
		if other.hydration < 56.0 or other._drinking.get("seeking", false):
			thirst = minf(thirst, other.hydration)
			if not other._water_source.is_empty():
				bank = other._water_source.bank
				sip = other._water_source.water
		if other.satiety < 56.0 or other._needs.get("seeking", false):
			hunger = minf(hunger, other.satiety)
			if other._valid_food(): meal = other._food.global_position
	if thirst < INF and not bank.is_finite() and is_instance_valid(a.water_provider):
		# One group query per review, never a global map search. The extra
		# rings locate a bank beyond an individual's normal drinking radius.
		var water := Shore.find_batch(a, a.water_provider, a.global_position, _probe, a._water_avoided, true)
		_probe = (_probe + Shore.BATCH) % Shore.SAMPLES
		if not water.is_empty():
			bank = water.bank
			sip = water.water
	if hunger < INF and not meal.is_finite(): meal = _nearest(a, &"wildlife_plant_food", true)
	if _avoid != null:
		var avoid := Space.resolve(a, _avoid)
		if meal.is_finite() and meal.distance_to(avoid) < 3.0: meal = Vector3.INF
		if bank.is_finite() and bank.distance_to(avoid) < 3.0: bank = Vector3.INF
	if bank.is_finite() and (thirst <= hunger or not meal.is_finite()):
		_target_stop(a, "water", bank)
		plan["water"] = Space.encode(a, sip)
		return true
	if meal.is_finite():
		_target_stop(a, "food", meal)
		return true
	return false

func _depart(a: CharacterBody3D) -> void:
	var meadow := _nearest(a, &"wildlife_rest_site", false)
	if meadow.is_finite():
		_target_stop(a, "rest", meadow)
		return
	# No active stop nearby. Continue in a steady species-specific direction
	# and try a different bearing when terrain prevents forward progress.
	var heading := float(posmod(a.species_seed, 61)) * TAU / 61.0 + int(plan.leg) * 0.11
	for turn: float in [0.0, 1.3, -1.3, PI]:
		var aim := Vector3.RIGHT.rotated(Vector3.UP, heading + turn) * 15.0
		var floor := Space.floor_hit(a, Space.offset(a, a.global_position, aim), 4.0, 7.0)
		if floor.is_empty() or floor.normal.dot(a.up_direction) < 0.85 or not Space.dry(a, floor.position): continue
		_target_stop(a, "trail", floor.position)
		return
	_review = 2.0

func _plan(a: CharacterBody3D) -> void:
	if not plan.kind.is_empty():
		var point := Space.resolve(a, plan.target)
		var distance: float = a._flat_distance(a.global_position, point)
		if distance < _closest - 0.5:
			_closest = distance
			_stalled = 0.0
		if plan.left <= 0.0 or _stalled > 5.0 or distance > REACH + 8.0:
			_leave(a)
		elif not plan.settled and distance <= (2.6 if plan.kind in ["water", "food"] else 1.9):
			plan.settled = true
			plan.left = 8.0 if plan.kind == "rest" else 1.0 if plan.kind == "trail" else 10.0
			_stalled = 0.0
			if plan.kind == "rest": a.audio_event.emit(&"contact")
	if _review > 0.0: return
	_review = 0.8
	if plan.kind in ["food", "water"]:
		# Actual consumption and individual validation remain with the existing
		# brains. Do not camp on an empty plant or an unusable shoreline.
		if plan.kind == "food":
			var found := false
			var target := Space.resolve(a, plan.target)
			for bush: Node3D in a.get_tree().get_nodes_in_group(&"wildlife_plant_food"):
				if bush.global_position.distance_to(target)<0.6 and bush.has_food_available():
					found = true
					break
			if not found: _leave(a)
		else:
			var source := {"bank":Space.resolve(a, plan.target), "water":Space.resolve(a, plan.water)}
			if not Shore.valid_source(a, a.water_provider, source): _leave(a)
		if not plan.kind.is_empty(): return
	if _needs(a): return
	if plan.kind.is_empty(): _depart(a)

func decide(a: CharacterBody3D) -> void:
	var lead: CharacterBody3D = _guide.get_ref() if _guide else null
	if not _available(lead) or (a.wild_rank == "alpha" and a != lead and _available(a)): lead = _elect()
	if lead == null or a.walk != null: return
	if a._intent == "flee" or a._memory > 0.0 or a._threat_timer > 0.0:
		if a == lead and not plan.kind.is_empty(): _leave(a)
		return
	if a._recovering or a._returning or a._play_session != null or a._intent == "watch": return
	# The safe return point is the travelling group, never its birth cell.
	if lead._memory <= 0.0: a._anchor = lead.global_position
	var companion := visitor()
	if companion != null and companion.steer(a, lead): return
	if a == lead: _plan(a)
	if plan.kind.is_empty(): return
	var target := Space.resolve(a, plan.target)
	var gap: float = a._flat_distance(a.global_position, target)
	# Activate the normal eat/drink code only in its own search radius.
	# Nothing at a waypoint alone gives food or hydration.
	if gap < 12.0 and a._meal_rest <= 0.0 and a._water_rest <= 0.0:
		var threshold := 79.0 if guided() and gap < 5.0 else 56.0
		if plan.kind == "food" and a.satiety < threshold and not a._needs.is_empty(): a._needs.seeking = true
		if plan.kind == "water" and a.hydration < threshold and not a._drinking.is_empty(): a._drinking.seeking = true
	if a._intent not in IDLE or a._meal_rest > 0.0 or a._water_rest > 0.0 or a._formation == "wait": return
	if plan.settled and gap < (2.5 if a == lead else 5.0):
		a._intent = "rest"
		a._formation = ("sentry" if a == lead else "nap") if plan.kind == "rest" else "beside"
		a._rally_look = target - a.global_position
		return
	if a == lead:
		a._intent = "herd"
		a._formation = "lead"
		a._goal = target
	elif plan.settled or lead.global_position.distance_to(a.global_position) > 10.0:
		a._intent = "herd"
		a._formation = "trot" if a.wild_rank == "young" else "follow"
		a._goal = target if plan.settled else lead.global_position
	else:
		a.herd._accompany(a, lead)
