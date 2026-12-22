extends RefCounted
## Mutual aid. This time the leader chooses a stop for its guest. A request
## is never a refill, a teleport or a second score for guiding the same leg.
const Shore = preload("res://creatures/ai/shore_water_search.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
var _pending := false
var _kind := ""
var _probe := 0
var _leg := -1
var _retry := 0.0
var _from: Variant
var _automatic := false

func clear() -> void:
	_pending = false
	_kind = ""
	_leg = -1
	_probe = 0
	_from = null
	_retry = 0.0

func busy() -> bool:
	return _pending or _leg >= 0 or not _kind.is_empty()

func cancel_request() -> void:
	_pending = false

func request(visit: RefCounted) -> void:
	if visit.bonds < 3:
		visit._message("LOCKED")
		return
	if visit._target_leg >= 0 or visit._kid_left > 0.0 or _retry>0.0 or _leg>=0 or not _kind.is_empty():
		visit._message("NEEDS")
		return
	_pending = true

func _choose(visit: RefCounted) -> String:
	var setting: String = visit.book.data.get("herd_request","auto")
	_automatic = setting=="auto"
	if not _automatic: return setting
	var actor: CharacterBody3D = visit.actor
	var thirst: float = actor.current_thirst/maxf(1.0,actor.maximum_thirst)
	var hunger: float = actor.current_hunger/maxf(1.0,actor.maximum_hunger)
	if minf(thirst,hunger) >= 0.80: return "rest"
	return "water" if thirst<hunger else "food"

func advance(visit: RefCounted, dt: float) -> bool:
	_retry = maxf(0.0,_retry-dt)
	var lead: CharacterBody3D = visit.leader
	var actor: CharacterBody3D = visit.actor
	var route: RefCounted = visit.route
	var offset := lead.global_position-actor.global_position
	if _leg>=0:
		if route.plan.leg!=_leg or not route.guided():
			_finish(visit,"INTERRUPT")
			return false
		var point := Space.resolve(actor,route.plan.target)
		var present := lead.global_position.distance_to(point) < 3.2 and actor.global_position.distance_to(point)<7.5
		if present and (route.plan.settled or lead.ai_state in ["eat","drink"]):
			lead.audio_event.emit(&"friend")
			visit.control._signs.find_at(lead,"trail")
			_finish(visit,"FOUND_"+_kind.to_upper())
			return false
		visit._show("TO_"+_kind.to_upper(),"FOLLOW",offset,-1.0,2)
		return true
	if _pending:
		_pending = false
		if offset.length()>14.0 or not lead.can_join_walk() or not visit.joined or visit.bonds<3:
			_finish(visit,"NEEDS")
			return false
		_kind = _choose(visit)
		_probe = 0
		_from = Space.encode(actor,lead.global_position)
		visit.control._call_voice()
		lead.herd._gesture(lead,"tilt")
	if _kind.is_empty(): return false
	var target := Vector3.INF
	var sip := Vector3.INF
	if _kind=="water":
		if is_instance_valid(lead.water_provider):
			var source := Shore.find_batch(lead,lead.water_provider,Space.resolve(actor,_from),_probe,lead._water_avoided,true)
			_probe += Shore.BATCH
			if not source.is_empty():
				target = source.bank
				sip = source.water
			elif _probe < Shore.SAMPLES:
				visit._show("FAMILIAR","SEEK_BANK",offset,_probe/float(Shore.SAMPLES))
				return true
		if not target.is_finite() and _automatic: _kind = "food"
	if _kind=="food":
		target = route._nearest(lead,&"wildlife_plant_food",true)
		if not target.is_finite() and _automatic: _kind = "rest"
	if _kind=="rest": target = route._nearest(lead,&"wildlife_rest_site",false)
	if not target.is_finite():
		_finish(visit,"EMPTY_"+_kind.to_upper())
		return false
	if not route.recommend(visit,_kind,target,sip):
		_finish(visit,"NEEDS")
		return false
	_leg = route.plan.leg
	lead.audio_event.emit(&"contact")
	visit.control._signs.call_at(lead,false)
	visit._show("TO_"+_kind.to_upper(),"FOLLOW",offset,-1.0,2)
	return true

func _finish(visit: RefCounted, code: String) -> void:
	clear()
	_retry = 6.0
	visit._message(code)
