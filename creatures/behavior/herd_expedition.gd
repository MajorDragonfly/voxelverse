extends RefCounted
## A visitor, never an owner. The route and its members stay authoritative.
## A field session owns neither animals nor persistent world coordinates.
const Field = preload("res://creatures/behavior/herd_field.gd")
const Tracks = preload("res://world/surface/animal_tracks.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Text = preload("res://core/localization/ui_text.gd")
const PACE := 9.0
const LOOK := 1.65
const WATCH := 3.2
const WARNING_COST := 22.0
var actor: CharacterBody3D
var control: Node
var book: RefCounted
var tracks: Tracks
var senses := preload("res://creatures/behavior/herd_senses.gd").new()
var enabled := false
var joined := false
var bonds := 0
var transfer := preload("res://creatures/behavior/herd_transfer.gd").new()
var guide := preload("res://creatures/behavior/herd_wayfinder.gd").new()
var group := ""
var route: RefCounted
var leader: CharacterBody3D
var calf: CharacterBody3D
var returning := false
var metres := 0.0
var still := 0.0
var watching := 0.0
var notes := {}
var direction := Vector3.ZERO
var hint := ""
var task := ""
var ratio := -1.0
var accent := 0
var invite := false
var _waiting := false
var _sample := 0.0
var _missing := 0.0
var _whistle := 0.0
var _answer := 0.0
var _call_delta := Vector3.ZERO
var _signal_left := 0.0
var _kid_left := 0.0
var _kid_anchor: Variant
var _last_lead: Variant
var _last_actor: Variant
var _first_print: Variant
var _reader: Variant
var _first_serial := -1
var _invited := {}
var _target_leg := -1
var _alarm_left := 0.0

func setup(parent: Node) -> void:
	control = parent
	actor = control.player
	book = actor.get_node("/root/ProgressionService").paths
	tracks = Tracks.new()
	tracks.name = "AnimalTracks"
	parent.add_child(tracks)
	tracks.observed.connect(_mouthful)

func reset(full := false) -> void:
	if route != null: route.end_visit(self)
	joined = false
	transfer.clear()
	bonds = 0
	guide.clear()
	enabled = false
	group = ""
	route = null
	leader = null
	notes.clear()
	_invited.clear()
	_whistle = 0.0
	_answer = 0.0
	_signal_left = 0.0
	_target_leg = -1
	_last_lead = null
	_last_actor = null
	_first_print = null
	_reader = null
	_first_serial = -1
	_call_delta = Vector3.ZERO
	_waiting = false
	_missing = 0.0
	metres = 0.0
	watching = 0.0
	still = 0.0
	direction = Vector3.ZERO
	task = ""
	hint = ""
	invite = false
	_sample = 0.0
	senses.clear()
	if not is_instance_valid(tracks): return
	_release_calf()
	tracks.focus(false,"",false)
	tracks.flag(Vector3.INF)
	if full:
		tracks.reset()
		_alarm_left = 0.0

func toggle() -> void:
	if enabled:
		reset()
		_message("LEAVE")
		return
	if control.outing.active() or control.echo_game.playing():
		_message("BUSY")
		return
	enabled = true
	_sample = 0.0
	_message("START")

func request() -> void:
	if enabled and _signal_left <= 0.0: _waiting = true

func accepts(a: CharacterBody3D) -> bool:
	return joined and a.route == route and _invited.has(a.get_instance_id()) and is_instance_valid(actor) \
		and a.global_position.distance_squared_to(actor.global_position) < 34.0*34.0

func _message(key: String) -> void:
	actor.show_gameplay_message(Text.text("HF_"+key),2.6)

func _stamp(note: String, a: CharacterBody3D) -> void:
	if notes.has(note): return
	notes[note] = true
	var before: int = book.field_rank()
	var first: bool = book.record_herd(note)
	var old := bonds
	if joined: bonds = book.remember(group,note)
	var label := Text.text("HF_NOTE_"+note)
	if first: label = Text.text("HF_NEW") + "  ·  " + label
	if book.field_rank() > before: label = Text.text("HF_RANK_%d"%book.field_rank())
	if old<3 and bonds>=3: label=Text.text("HF_UNLOCK")
	actor.show_gameplay_message(label,3.0)
	if note!="guard": control.stamina = minf(100.0,control.stamina+12.0)
	if is_instance_valid(a) and not a.is_dead:
		tracks.burst(a.global_position,a.global_basis,Color("ffe07b"),1.2)
		if a._intent in ["rest","wander","herd","watch"]:
			a.herd._gesture(a,"nod")
			a.audio_event.emit(&"friend")
	actor.get_node("/root/SaveGameService").schedule_autosave(2.4)

func _show(title: String, instruction: String, offset := Vector3.ZERO, fraction := -1.0, tint := 0) -> void:
	task = Text.text("HF_"+title)
	hint = Text.text("HF_"+instruction)
	direction = offset
	ratio = fraction
	accent = tint

func _range() -> float:
	return 30.0 if book.field_rank() >= 3 else 23.0

func _candidate() -> CharacterBody3D:
	var best := INF
	var choice: CharacterBody3D
	var camera := actor.get_viewport().get_camera_3d()
	var view := (-camera.global_basis.z if camera else -actor.global_basis.z).slide(actor.up_direction).normalized()
	for a in tracks.nearby:
		if not is_instance_valid(a) or not Tracks.live(a,actor) or a.route == null or a.colony_id.is_empty() or a.walk != null: continue
		if group and group != a.colony_id: continue
		var offset := a.global_position-actor.global_position
		var distance := offset.length()
		var aim := view.dot(offset.normalized())
		# Prefer a visible family ahead to a grazing neighbour behind us.
		var score := distance + (1.0-aim)*7.0 if distance<=17.0 else distance+16.0
		if score>=best: continue
		if distance<=17.0 and not Field.visible(actor,a,17.0): score += 21.0
		if score>=best: continue
		best = score
		choice = a
	return choice

func _trail(mark: Dictionary) -> void:
	if mark.is_empty(): return
	if group.is_empty(): group = mark.group
	if _first_print == null:
		_reader = Space.encode(actor,actor.global_position)
		_first_print = Space.encode(actor,mark.at)
		_first_serial = mark.id
	elif mark.id > _first_serial and mark.at.distance_to(Space.resolve(actor,_first_print)) >= 3.0 \
			and actor.global_position.distance_to(Space.resolve(actor,_reader)) >= 2.85:
		_stamp("trail",null)

func _seek(a: CharacterBody3D, mark: Dictionary, dt: float) -> void:
	var visible_herd := a != null and Field.visible(actor,a,16.0)
	if visible_herd:
		var head: CharacterBody3D = a.route.leader()
		if head != null and head.wild_rank != "young" and Field.visible(actor,head,17.0):
			route = a.route
			leader = head
			group = head.colony_id
			bonds = book.shared(group)
			_missing = 0.0
			_observe(dt)
			return
		_show("TRACE","FIND_LEAD",a.global_position-actor.global_position)
		return
	if not mark.is_empty():
		_show("TRACE","HURRY" if mark.alarm else "PRINTS",-mark.frame.z)
		return
	# A reply carries a bearing at the time of the call. Neither a saved home
	# nor an unseen animal's current position is drawn through terrain.
	if _whistle <= 0.0:
		control._call_voice()
		_whistle = 7.0
		if a != null:
			a.audio_event.emit(&"contact")
			_call_delta = a.global_position-actor.global_position
			_answer = 4.8
	if _answer > 0.0: _show("TRACE","REPLY",_call_delta)
	else: _show("TRACE","SEARCH" if a == null else "LISTEN")

func _observe(dt: float) -> void:
	var delta := leader.global_position - actor.global_position
	var gap := delta.length()
	var visible_lead := Field.visible(actor,leader,17.0)
	if not visible_lead or gap < 6.4 or leader._memory > 0.0 or leader._threat_timer > 0.0 or leader._intent == "flee":
		still = 0.0
		_show("WAIT","CLOSE" if gap < 6.4 else "CALM" if visible_lead else "RETURN",delta,-1,1)
		return
	if not _invited.has(leader.get_instance_id()):
		if not Field.acceptable(leader):
			_show("WAIT","HOSTILE",delta,-1,1)
			return
		_invited[leader.get_instance_id()] = true
	if bonds>=3:
		still = LOOK
	elif actor.velocity.slide(actor.up_direction).length() > 0.58 and still < LOOK: still = 0.0
	else: still = minf(LOOK,still+dt)
	if still < LOOK:
		_show("WAIT","STILL",delta,still/LOOK)
		return
	_show("FAMILIAR" if bonds>=3 else "WAIT","ASK",delta,1.0,2)
	if not _waiting: return
	if not _welcome(): return
	_waiting = false
	joined = true
	route.guest = weakref(self)
	control._call_voice()
	actor.return_greeting(leader)
	leader.herd._gesture(leader,"tilt")
	leader.audio_event.emit(&"contact")
	_message("AGAIN" if bonds>=3 else "AGREED")

func _welcome() -> bool:
	for member: CharacterBody3D in route.members():
		if not Field.acceptable(member):
			_show("WAIT","HOSTILE",Vector3.ZERO,-1,1)
			return false
		_invited[member.get_instance_id()] = true
	return true

func allows_crossing() -> bool:
	return joined and _kid_left <= 0.0 and _target_leg < 0 and not guide.busy() and not route.guided()

func change_herd(next: CharacterBody3D, welcomed: Dictionary) -> void:
	# No teleport, free discovery, allegiance, or transfer of the old bond.
	# Keep the current outing's stamps and alarm cooldown against repeated use.
	route.end_visit(self)
	leader = next
	route = next.route
	route.guest = weakref(self)
	group = next.colony_id
	_invited = welcomed
	bonds = book.shared(group)
	guide.clear()
	senses.clear()
	_last_lead = null
	_last_actor = null
	_first_print = null
	_reader = null
	_first_serial = -1
	metres = 0.0
	watching = 0.0
	still = 0.0
	_signal_left = 1.4
	tracks.focus(true,group,book.field_rank()>=1)
	tracks.flag(Vector3.INF)
	control._call_voice()
	actor.return_greeting(next)
	next.herd._gesture(next, "tilt")
	next.audio_event.emit(&"friend")
	control._signs.call_at(next, false)
	_show("TRAVEL","MOVE",next.global_position-actor.global_position,0.0,2)
	_message("SWITCHED")

func _pace(dt: float, visible_lead: bool) -> void:
	if notes.has("pace"): return
	# Only simultaneous progress down the leader's current path counts.
	# Running circles round a resting family or teleporting earns nothing.
	if visible_lead and _last_lead != null and _last_actor != null and leader._intent == "herd":
		var a := (actor.global_position-Space.resolve(actor,_last_actor)).slide(actor.up_direction)
		var b := (leader.global_position-Space.resolve(actor,_last_lead)).slide(actor.up_direction)
		if a.length() < maxf(1.7,dt*14) and b.length() < maxf(1.4,dt*10):
			metres += clampf(a.dot(b.normalized()),0.0,b.length()*1.25)
	_last_actor = Space.encode(actor,actor.global_position)
	_last_lead = Space.encode(actor,leader.global_position)
	if metres >= PACE: _stamp("pace",leader)

func tick(dt: float) -> void:
	if not is_instance_valid(tracks) or not is_instance_valid(actor) or dt <= 0.0: return
	if enabled and control.outing.active(): reset()
	_alarm_left = maxf(0.0,_alarm_left-dt)
	_signal_left = maxf(0.0,_signal_left-dt)
	_whistle = maxf(0.0,_whistle-dt)
	_answer = maxf(0.0,_answer-dt)
	tracks.focus(enabled or actor.inspection_mode_enabled,group,book.field_rank()>=1)
	tracks.advance(actor,dt)
	if enabled and not actor.inspection_mode_enabled and not control.echo_game.playing() and Input.is_key_pressed(KEY_CTRL) and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		senses.update(actor,leader if is_instance_valid(leader) else null,tracks,dt)
	elif senses.active:
		senses.clear()
	_sample += dt
	if _sample < 0.13 and not _waiting: return
	var step := minf(0.45,_sample)
	_sample = 0.0
	var a: CharacterBody3D = _candidate() if route == null else null
	var mark := tracks.scent(actor,group) if not notes.has("trail") else {}
	invite = not enabled and (not mark.is_empty() or (a != null and Field.visible(actor,a,12.0)))
	if not enabled: return
	if actor.inspection_mode_enabled or control.echo_game.playing():
		_waiting = false
		guide.cancel_request()
	if not mark.is_empty() and a != null and a.colony_id != mark.get("group","") and Field.visible(actor,a,16.0):
		mark = {}
	_trail(mark)
	if route == null:
		if group and a == null:
			_missing += step
			if _missing >= 10.0:
				reset()
				_message("LOST")
				return
		_seek(a,mark,step)
	else:
		var next: CharacterBody3D = route.leader()
		if next == null or next.wild_rank == "young" or next.colony_id != group:
			reset()
			_message("LOST")
			return
		if leader != next:
			_last_lead = null
			leader = next
			if joined and not _welcome():
				reset()
				_message("HOSTILE")
				return
		var distance := actor.global_position.distance_to(leader.global_position)
		_missing = _missing+step if distance > 36.0 else 0.0
		if _missing > 6.0:
			reset()
			_message("LOST")
			return
		if not joined: _observe(step)
		else: _travel(step)
	_waiting = false

func _travel(dt: float) -> void:
	var family: Array[CharacterBody3D] = route.members()
	var offset := leader.global_position - actor.global_position
	var gap := offset.length()
	var seen := Field.visible(actor,leader,_range()+2.0)
	var requested := _waiting and _signal_left <= 0.0
	for a in family:
		if (a._threat_timer > 0.0 and a._threat == actor) or (not _invited.has(a.get_instance_id()) and not Field.acceptable(a)):
			reset()
			_message("HOSTILE")
			return
		_invited[a.get_instance_id()] = true
	var switch_pressed := requested and transfer.offered
	if switch_pressed: requested = false
	var hunter := Field.danger(tracks.nearby,actor,family)
	if hunter != null:
		transfer.clear()
		guide.clear()
		_release_calf()
		watching = 0.0
		_last_lead = null
		var ready: bool = _alarm_left <= 0.0 and control.stamina >= WARNING_COST
		_show("ALARM","WARN" if ready else "WIND",hunter.global_position-actor.global_position,-1.0,1)
		if requested and ready:
			control.stamina -= WARNING_COST
			control.recovery_delay = 1.6
			_alarm_left = 16.0
			hunter.break_pursuit(actor.global_position)
			actor.get_node("/root/AudioManager").play_world(&"creature_throat_warn",actor.global_position,0.0,0.92,actor.get_instance_id(),2)
			control._signs.call_at(actor,true)
			tracks.burst(actor.global_position,actor.global_basis,Color("ff9856"),1.55)
			_stamp("guard",null)
		return
	if leader._memory > 0.0 or leader._intent == "flee" or leader._threat_timer > 0.0:
		transfer.clear()
		guide.clear()
		_release_calf()
		_last_lead = null
		watching = 0.0
		_show("ALARM","CALM",offset,-1.0,1)
		return
	if _kid_left > 0.0:
		transfer.clear()
		_scout(dt,requested)
		return
	var settled: bool = route.plan.settled and route.plan.kind == "rest"
	if not seen or gap > _range():
		transfer.clear()
		guide.cancel_request()
		_last_lead = null
		watching = 0.0
		_show("TRAVEL","RETURN",offset,-1,1)
		return
	_pace(dt,seen and gap < 14.0)
	if guide.advance(self,dt):
		transfer.clear()
		return
	var pending: bool = _target_leg == route.plan.leg and route.guided()
	if not pending:
		tracks.flag(Vector3.INF)
		_target_leg = -1
	else:
		var goal := Space.resolve(actor,route.plan.target)
		var distance := leader.global_position.distance_to(goal)
		if distance < 3.2 and gap < 13.0 and (route.plan.settled or leader.ai_state in ["eat","drink"]):
			_stamp("lead",leader)
			tracks.flag(Vector3.INF)
			_target_leg = -1
		else:
			var code := str(route.plan.kind).to_upper()
			_show("TO_"+code,"ARRIVE",goal-actor.global_position,1.0-clampf(distance/_range(),0.0,1.0))
			return
	if transfer.advance(self, dt, switch_pressed): return
	if settled and leader._formation == "sentry" and not notes.has("rest"):
		var watchable := gap > 4.2 and gap < 12.5 and actor.velocity.slide(actor.up_direction).length() < 0.65
		watching = watching+dt if watchable else maxf(0.0,watching-dt)
		if watching >= WATCH: _stamp("rest",leader)
		elif not requested:
			_show("DAWN","WATCH",offset,watching/WATCH,2)
			return
	else: watching = 0.0
	var young := _near_young(family)
	if young != null and not notes.has("young"):
		_show("CALF","SCOUT",young.global_position-actor.global_position,-1,2)
		if requested: _invite(young)
		return
	if senses.active and not requested:
		var site := senses.best(actor,family)
		if not site.is_empty():
			var ready: bool = gap >= 7.0 and site.gap <= (2 if site.kind=="water" else 4)
			_show("TO_"+str(site.kind).to_upper(),"SHOW" if ready else "WALK",site.offset,-1,2)
			task += "  ·  %d m"%site.gap
			return
	if gap < 7.0:
		_show("FAMILIAR" if bonds>=3 else "TRAVEL","ASK_GUIDE" if bonds>=3 else "AHEAD",offset,metres/PACE)
	elif gap >= 7.0:
		var detail := "SHOW" if notes.has("pace") else "MOVE"
		_show("TRAVEL",detail,offset,metres/PACE)
		if requested: _recommend()

func _recommend() -> void:
	_signal_left = 0.75
	var stop := Field.stop(actor,leader)
	if stop.is_empty() or leader.global_position.distance_to(stop.point) < 5.5:
		_message("NO_GROUND")
		return
	if not route.recommend(self,stop.kind,stop.point,stop.get("water",Vector3.INF)):
		_message("NEEDS")
		return
	_target_leg = route.plan.leg
	_signal_left = 1.4
	tracks.flag(stop.point,Color("81efff") if stop.kind=="water" else Color("c2f875") if stop.kind=="food" else Color("ffe497"))
	control._call_voice()
	leader.herd._gesture(leader,"tilt")
	control._signs.call_at(leader,false)


func _mouthful(a: CharacterBody3D, kind: String) -> void:
	if not joined or a.route != route or a.walk != null or not accepts(a) or not control._active(): return
	if Field.visible(actor,a,12.0): _stamp(kind,a)

func _near_young(family: Array[CharacterBody3D]) -> CharacterBody3D:
	if leader.global_position.distance_to(actor.global_position) > 6.5 or not leader.can_join_walk(): return null
	for a in family:
		if a.wild_rank != "young" or a == leader or not a.can_join_walk(): continue
		if a._play_session != null or not Field.visible(actor,a,4.6): continue
		if a.global_position.distance_to(leader.global_position) < 5.5: return a
	return null

func _invite(young: CharacterBody3D) -> void:
	calf = young
	_kid_anchor = Space.encode(actor,leader.global_position)
	_kid_left = 36.0
	_signal_left = 0.8
	returning = false
	control._call_voice()
	calf.audio_event.emit(&"contact")
	calf.herd._gesture(calf,"tilt")
	control._signs.call_at(calf,false)
	_message("OUT")

func _release_calf() -> void:
	if is_instance_valid(calf) and calf.is_inside_tree() and not calf.is_queued_for_deletion():
		calf._sense_remaining = 0.0
		calf._steer_remaining = 0.0
	calf = null
	_kid_left = 0.0
	_kid_anchor = null
	returning = false

func _scout(dt: float, stop: bool) -> void:
	_kid_left -= dt
	if stop or _kid_left <= 0.0 or not is_instance_valid(calf) or not Tracks.live(calf,actor) or calf.route != route or calf.walk != null \
			or calf._memory > 0.0 or calf._threat_timer > 0.0 or calf._recovering or calf._returning \
			or calf._intent in ["forage","eat","seek_water","drink","flee"] or leader._intent in ["forage","eat","seek_water","drink"] \
			or actor.global_position.distance_to(leader.global_position) > 19.0:
		_release_calf()
		_message("KID_BACK")
		return
	var distance := calf.global_position.distance_to(leader.global_position)
	var gap := calf.global_position.distance_to(actor.global_position)
	var together := Field.visible(actor,calf,5.6)
	var to_lead := leader.global_position-actor.global_position
	if not returning and distance >= 7.0 and together and to_lead.length() > 7.0:
		returning = true
		leader.audio_event.emit(&"contact")
		calf.herd._gesture(calf,"nod")
	if returning and distance <= 3.7 and together and to_lead.length() < 6.5 and Field.visible(leader,calf,4.0):
		_stamp("young",calf)
		calf.herd.reunion(leader)
		leader.herd.reunion(calf)
		_release_calf()
		return
	if not together or gap > 4.5: _show("CALF","SLOW",calf.global_position-actor.global_position,_kid_left/36.0,1)
	elif returning: _show("CALF","HOME",to_lead,1.0-distance/8.0,2)
	else: _show("CALF","OUT",-to_lead,distance/7.0,2)

# Called by the animal on its existing sense tick. Never supersede a need,
# flight, recovery, explicit attention or an ongoing social encounter.
func steer(a: CharacterBody3D, lead: CharacterBody3D) -> bool:
	if _kid_left <= 0.0 or not is_instance_valid(calf) or not accepts(a) or not a.can_join_walk(): return false
	if a._meal_rest > 0.0 or a._water_rest > 0.0 or a._play_session != null: return false
	if a._intent not in ["rest","wander","herd"]: return false
	if a == calf:
		var target := actor.global_position
		if not Field.visible(a,actor,9.0):
			a._formation = "wait"
			a._intent = "rest"
			return true
		if returning and target.distance_to(lead.global_position)<4.0: target = lead.global_position
		var close: bool = a._flat_distance(a.global_position,target) < 2.45
		a._goal = target
		a._formation = "beside" if close else "trot"
		a._intent = "rest" if close else "herd"
		a._rally_look = target - a.global_position
		return true
	if a == lead:
		var anchor := Space.resolve(actor,_kid_anchor)
		var settled: bool = a._flat_distance(a.global_position,anchor) < 1.65
		a._intent = "rest" if settled else "herd"
		a._formation = "wait" if settled else "lead"
		a._goal = anchor
		a._rally_look = calf.global_position - a.global_position
		return true
	return false

func match_stride(motion: Vector3, dt: float, held: bool) -> Vector3:
	if not held or not enabled or actor.is_swimming or actor.inspection_mode_enabled or control.echo_game.playing() or motion.is_zero_approx():
		senses.speed = 0.0
		return motion
	var a: CharacterBody3D = leader if joined and is_instance_valid(leader) else null
	var cap := senses.pace(actor,a,motion.length(),dt,_kid_left>0.0)
	return motion.limit_length(cap)

func panel() -> Dictionary:
	if not enabled:
		return {"title":Text.text("HF_TITLE"),"hint":Text.text("HF_OPEN"),"bearing":Vector2.ZERO,"ratio":-1.0,
			"color":0,"counter":"%d / 8"%book.data.get("herds",{}).size()}
	var bearing := Vector2.ZERO
	if not direction.is_zero_approx():
		var camera := actor.get_viewport().get_camera_3d()
		var forward := -camera.global_basis.z if camera != null else -actor.global_basis.z
		var axis := Space.frame(actor,actor.global_position,forward)
		bearing = Vector2(axis.x.dot(direction),axis.z.dot(direction)).normalized()
	var counter := Text.text("HF_EXIT")
	if joined and task == Text.text("HF_TRAVEL"):
		counter = "%d / %d m"%[floori(metres),PACE] if metres < PACE else Text.text("HF_CTRL")
	if joined and bonds<3 and counter==Text.text("HF_EXIT") and accent==0: counter = Text.format_text("HF_BOND",{"n":bonds})
	if _kid_left > 0.0: counter = "%d s"%ceili(_kid_left)
	return {"tracking":true,"title":task,"hint":hint,"bearing":bearing,"ratio":clampf(ratio,0.0,1.0) if ratio>=0.0 else -1.0,"color":accent,"counter":counter}
