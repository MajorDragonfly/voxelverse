extends "res://creatures/ai/wildlife_play_session.gd"
## Short lessons and non-combat bouts. Share the ordinary pair's approach,
## needs, line of sight, release, memory, game clock and obstruction handling.
const YIELD_START := 4.65
const YIELD_END := 6.10
var _senior: WeakRef
var _met := false
var reprise := false

# The initiator may be the calf or the challenger. Roles never depend on
# process order. After one game resume the ordinary pair progression.
static func learned(a: Node3D, b: Node3D) -> bool:
	return a.social_memory.last_with(b.play_key()) == "lesson" and b.social_memory.last_with(a.play_key()) == "lesson"


static func select(a: Node3D, b: Node3D, quiet: bool) -> String:
	if a.ecological_role != "grazer" or b.ecological_role != "grazer": return ""
	if a.colony_id.is_empty() or a.colony_id != b.colony_id: return ""
	var bond_count: int = a.social_memory.familiarity(a,b)
	if (a.wild_rank == "young") != (b.wild_rank == "young"):
		if bond_count == 0: return "lesson"
		if not quiet and learned(a,b): return "trail"
		return ""
	if quiet or a.wild_rank == "young" or (a.wild_rank == "alpha") == (b.wild_rank == "alpha"): return ""
	if bond_count == 0: return "spar"
	# Revisit the friendly rivalry after a full circle of other activities.
	if bond_count >= 3 and a.social_memory.last_with(b.play_key()) == "circle" and b.social_memory.last_with(a.play_key()) == "circle":
		return "spar"
	return ""


func configure(a: Node3D, b: Node3D, personal_space: float, activity: String = "circle") -> void:
	reprise = activity == "trail"
	var elder: bool = a.wild_rank == "alpha" if activity == "spar" else a.wild_rank != "young"
	_senior = weakref(a if elder else b)
	# At the next lively meeting the pupil demonstrates the move first and
	# leads the chase. Keep the original trail timing and exchange of roles.
	if reprise and elder: super.configure(b,a,personal_space,activity)
	else: super.configure(a,b,personal_space,activity)
	if not reprise: _duration = 6.75 if activity == "spar" else 6.30


func senior(actor: Node3D) -> bool:
	return actor == _senior.get_ref()


func _exchange() -> void:
	if reprise and stage == "greet" and routine == "trail":
		var now := int(stage_elapsed / 0.78)
		if now == _beat: return
		_beat = now
		if now == 0: first.get_ref().audio_event.emit(&"contact")
		if now == 1: second.get_ref().audio_event.emit(&"friend")
		return
	if routine not in ["lesson", "spar"] or stage != "play":
		super._exchange()
		return
	var elder: Node3D = _senior.get_ref()
	var partner_actor := partner(elder)
	# If rough ground or a third body prevented the approach, never press
	# against thin air. Answer with a call instead.
	if routine == "spar" and not _met:
		var delta := partner_actor.global_position - elder.global_position
		var forward := delta.slide(elder.up_direction).normalized()
		if absf(delta.slide(elder.up_direction).length() - _close_gap()) < 0.18 \
				and absf(delta.dot(elder.up_direction)) < 0.58 \
				and -elder._visual_root.global_basis.z.dot(forward) > 0.80 \
				and partner_actor._visual_root.global_basis.z.dot(forward) > 0.80:
			_met = true
		elif stage_elapsed > 2.45:
			routine = "echo"
			_duration = PLAY_SECONDS
			_set_stage("play")
			return
	var beat := floori(stage_elapsed / CALL_GAP)
	if beat == _beat: return
	_beat = beat
	if routine == "lesson":
		if beat == 0: elder.audio_event.emit(&"contact")
		if beat == 2: _signal(partner_actor,"tilt")
		if beat == 4: _signal(elder,"nod")
		if beat == 6: _signal(partner_actor,"nod",&"friend")
	elif beat == 0:
		partner_actor.audio_event.emit(&"contact")
	elif beat == 7:
		_signal(elder,"nod",&"friend")


func yielding(actor: Node3D) -> bool:
	return stage == "play" and routine == "spar" and not senior(actor) \
		and stage_elapsed >= YIELD_START and stage_elapsed < YIELD_END


func heading(actor: Node3D) -> Vector3:
	if stage != "play" or routine != "spar": return super.heading(actor)
	var other := partner(actor)
	if not is_instance_valid(other): return Vector3.ZERO
	var delta := (other.global_position - actor.global_position).slide(actor.up_direction)
	var forward := delta.normalized()
	if stage_elapsed >= 0.82 and stage_elapsed < 2.42 and delta.length() > _close_gap() + 0.035:
		return forward
	if yielding(actor) and delta.length() < spacing + 0.77:
		return (actor.up_direction.cross(forward) * _side - forward * 0.65).normalized()
	return Vector3.ZERO


func pace(actor: Node3D) -> float:
	if stage != "play" or routine != "spar": return super.pace(actor)
	if yielding(actor):
		return 0.70 * smoothstep(YIELD_START, YIELD_START + 0.26, stage_elapsed) \
			* (1.0 - smoothstep(YIELD_END - 0.32,YIELD_END,stage_elapsed))
	return 0.25


func facing_partner(actor: Node3D) -> bool:
	if stage == "play" and routine in ["lesson","spar"]: return not yielding(actor)
	return super.facing_partner(actor)


func description_key(actor: Node3D) -> String:
	if reprise and stage == "greet" and routine == "trail":
		return "WILD_RECOGNIZE" if senior(actor) else "WILD_LEARNED"
	if stage == "play":
		if routine == "lesson":
			if senior(actor): return "WILD_TEACH" if stage_elapsed < 2.5 else "WILD_ENCOURAGE"
			return "WILD_STUDY" if stage_elapsed < 2.5 else "WILD_PRACTICE"
		if routine == "spar":
			if stage_elapsed >= YIELD_START: return "WILD_HOLD" if senior(actor) else "WILD_YIELD"
			if stage_elapsed < 1.8: return "WILD_ACCEPT" if senior(actor) else "WILD_CHALLENGE"
			return "WILD_SPAR"
	return super.description_key(actor)
