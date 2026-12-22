extends RefCounted
## Short reactions by free bystanders, never a third slot in a pair.
## An answer cannot trigger another answer. All cues are local and transient.
const LABELS := {"yawn":"WILD_YAWN","answer":"WILD_ANSWER","shake":"WILD_SHAKE",
	"audience":"WILD_AUDIENCE","stretch":"WILD_STRETCH","flinch":"WILD_SPLASH"}
const DURATIONS := {"yawn":2.52,"answer":2.52,"shake":1.92,"flinch":0.97,"stretch":1.61,"audience":8.0}
var action := ""
var elapsed := 0.0
var _source: WeakRef
var _pair: WeakRef
var _water := false
var _responded := -1
var _stretched := -1
var _splash_quiet := 0.0


func _begin(a: CharacterBody3D, kind: String, other: CharacterBody3D = null) -> void:
	action = kind
	elapsed = 0.0
	_source = weakref(other) if other != null else null
	_pair = weakref(other._play_session) if kind == "audience" else null
	a.get_node("ExpressionBehavior").request_sample()


func _free(a: CharacterBody3D) -> bool:
	return a._intent in ["rest","wander","herd"] and not a.is_dead and a.walk == null \
		and a._play_session == null and a._threat_timer <= 0.0 and a._memory <= 0.0 \
		and not a._returning and not a._recovering and a.herd.nuzzle_left <= 0.0 \
		and a._meal_rest <= 0.0 and not a._needs.get("seeking",false) and not a._drinking.get("seeking",false) \
		and a.get_node("SocialBehavior").attention_remaining <= 0.0


func _live(a: CharacterBody3D, peer: Node3D) -> bool:
	return is_instance_valid(peer) and peer.is_inside_tree() and not peer.is_queued_for_deletion() \
		and peer.has_method("_same_play_species") and not peer.is_dead and peer.is_physics_processing() and peer.colony_id == a.colony_id \
		and a._same_play_species(peer) and peer.global_position.distance_squared_to(a.global_position) <= 49.0


func game(a: CharacterBody3D) -> RefCounted:
	if _pair == null: return null
	var session: RefCounted = _pair.get_ref()
	if session == null or not session.active() or session.stage != "play" or session.routine not in ["lesson","spar"]: return null
	if not _live(a,session.first.get_ref()) or not _live(a,session.second.get_ref()): return null
	return session


func _valid(a: CharacterBody3D) -> bool:
	if not _free(a) or a.ai_state in ["social","unloaded","give_way"] or GameState.current_phase != 0: return false
	if action == "shake": return a._water_rest > 0.0
	if _source != null and not _live(a,_source.get_ref()): return false
	if action == "audience": return game(a) != null and a._formation == "audience"
	if action == "flinch": return true
	return a.route != null and a._formation == "nap" and a.route.plan.settled and a.route.plan.kind == "rest"


func advance(a: CharacterBody3D, dt: float) -> void:
	_splash_quiet = maxf(0.0,_splash_quiet - dt)
	if a._water_rest <= 0.0: _water = false
	if action.is_empty(): return
	elapsed += dt
	if elapsed >= DURATIONS[action] or not _valid(a):
		_begin(a,"")
		if a._formation == "audience":
			a._formation = ""
			a._sense_remaining = 0.0


func awake(a: CharacterBody3D) -> bool:
	return a.route != null and _stretched >= 0 and a.route.plan.leg == _stretched


func _observe(a: CharacterBody3D, peer: Node3D) -> bool:
	var s: RefCounted = peer._play_session
	if s == null or s.stage != "play" or s.routine not in ["lesson","spar"]: return false
	var other: CharacterBody3D = s.partner(peer)
	if not _live(a,other) or not a._visible_nestmates.has(other): return false
	if a._flat_distance(a.global_position,peer.global_position) < 1.65 or a._flat_distance(a.global_position,other.global_position) < 1.65: return false
	if action != "audience":
		if s.stage_elapsed > 4.1 or not a.can_perceive(peer,7.0): return false
		_begin(a,"audience",peer)
	elif _pair.get_ref() != s: return false
	a._formation = "audience"
	a._intent = "rest"
	a._rally_look = (peer.global_position + other.global_position) * 0.5 - a.global_position
	return true


# Sensing already collected the unobstructed members. No polling of all
# animals and no new timers, even when a family streams out halfway through.
func decide(a: CharacterBody3D) -> void:
	if a.crossing != null or not _free(a): return
	if a._water_rest > 0.0:
		if not _water and a._water_rest > 1.96 and a._intent == "rest":
			_water = true
			_begin(a,"shake")
		return
	if a.colony_id.is_empty() or (a.route != null and a.route.visitor() != null): return
	if action in ["answer","flinch"] and not a._visible_nestmates.has(_source.get_ref()):
		_begin(a,"")
	if action != "" and action != "audience": return
	if a._formation == "nap" and a.route != null:
		var plan: Dictionary = a.route.plan
		var wake := 1.83 + posmod(a.individual_seed,5) * 0.11
		if a.wild_rank == "young": wake += 0.52
		if plan.left <= wake and _stretched != plan.leg:
			_stretched = plan.leg
			if plan.left >= 1.48: _begin(a,"stretch")
		elif plan.left >= 3.5 and _responded != plan.leg:
			if a.route.begin_yawn():
				_responded = plan.leg
				_begin(a,"yawn")
				return
			for peer: Node3D in a._visible_nestmates:
				if not _live(a,peer) or peer.route != a.route: continue
				if peer.company.action != "yawn" or peer.company.elapsed < 0.51 or peer.company.elapsed > 1.69: continue
				if not a.can_perceive(peer,6.0): continue
				_responded = plan.leg
				_begin(a,"answer",peer)
				break
		return
	if a._formation in ["wait","nap","sentry","lead"] or (a.route != null and not a.route.plan.settled): return
	for peer: Node3D in a._visible_nestmates:
		if not _live(a,peer): continue
		if peer.company.action == "shake" and peer.company.elapsed > 0.38 and peer.company.elapsed < 1.23:
			if _splash_quiet > 0.0 or a.global_position.distance_squared_to(peer.global_position) > 10.24: continue
			_begin(a,"flinch",peer)
			_splash_quiet = 3.0
			return
		if a._formation not in ["trot","follow"] and _observe(a,peer): return


func look(a: CharacterBody3D) -> Vector3:
	var s := game(a)
	if s == null: return Vector3.ZERO
	var p: Node3D = s.first.get_ref()
	var q: Node3D = s.second.get_ref()
	var focus := 0.5
	if s.routine == "lesson":
		focus = smoothstep(1.95,2.95,s.stage_elapsed)
	else:
		focus = smoothstep(1.38,2.22,s.stage_elapsed) - smoothstep(3.0,3.8,s.stage_elapsed)
		focus = 1.0 - focus
	if not s.senior(p): focus = 1.0 - focus
	return p.global_position.lerp(q.global_position,0.12 + focus * 0.76) - a.global_position
