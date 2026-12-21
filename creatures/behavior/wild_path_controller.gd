extends Node
## One active trail, at most four landmarks and a travelling companion.
## Canonical surface locations outlive the floating origin and the scene.
const Space = preload("res://world/surface/gameplay_space.gd")
const Marker = preload("res://world/surface/wild_path_marker.gd")
const Flock = preload("res://creatures/behavior/lightwing_flock.gd")
const Trial = preload("res://creatures/behavior/wild_trial.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Keys = preload("res://core/input_preferences.gd")
const Warm := Color("ffe486")
const Danger := Color("ff5340")
const Fresh := Color("63fff2")
var state: Node
var control: Node
var actor: CharacterBody3D
var paths: RefCounted
var trial: RefCounted
var version := -1
var markers: Array[Node3D] = []
var traveler: Node3D
var chicks: Array[Node3D] = []
var positions: Array[Vector3] = []
var _place_index := 0
var _angle := 0.0
var _tries := 0
var _delay := 0.0
var _metres := INF
var _invite := 60.0
var _flight_from := Vector3.ZERO
var _flight_goal := -1
var _last_center := Vector3.ZERO
var _sprint := false
var _introduced := false
var flock: Flock
var _welcomed := false

func _ready() -> void:
	name = "WildPath"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	control = get_parent()
	actor = control.player
	paths = get_node("/root/ProgressionService").paths
	state = get_node("/root/GameState")
	state.campaign_event.connect(_encounter)
	control.echo_game.duet_completed.connect(func() -> void: animal("A"))
	control.outing.tag_won.connect(func() -> void: animal("T"))
	control.outing.found.connect(func(_source: Node3D, icon: String) -> void:
		if icon == "trail": animal("D")
		elif icon == "nectar": animal("P"))
	get_node("/root/SaveGameService").game_loaded.connect(func(_path: String) -> void: _clear())
	state.phase_changed.connect(func(_phase: int) -> void: _clear())
	actor.died.connect(_clear)
	var scan := actor.get_node_or_null("CreatureScanner")
	if scan != null:
		scan.scan_completed.connect(func(_identity: String) -> void: animal("E"))

func _clear(keep_departure := false) -> void:
	if not keep_departure or flock == null or flock.flight != Flock.Flight.RELEASE:
		_dismiss()
	for node in markers:
		if is_instance_valid(node): node.queue_free()
	markers.clear()
	for chick in chicks:
		if is_instance_valid(chick): chick.queue_free()
	chicks.clear()
	if is_instance_valid(traveler): traveler.queue_free()
	traveler = null
	positions.clear()
	_place_index = 0
	_angle = 0.0
	_tries = 0
	_flight_goal = -1
	_metres = INF
	_introduced = false
	_sprint = false
	trial = null
	version = -1

func _encounter(event: Dictionary) -> void:
	if event.get("outcome") in ["befriended","won","helped"] and str(event.get("encounter_id","")).begins_with("creature:"):
		animal("V")

func animal(code: String) -> void:
	if _live() and paths.station() == code and _delay <= 0.0:
		_advance(paths.revision, true)

func _live() -> bool:
	return paths.data.active and paths.data.body == state.active_body_id and control._active() and state.simulation_delta(1.0)>0.0 and Space.adapter(actor) != null

func note(high: bool) -> bool:
	if trial == null or paths.revision != version or trial.stage not in ["listen","answer"] or not _live(): return false
	if _metres > 5.0 or control.echo_game.playing(): return false
	trial.note(high)
	return true

func call_site() -> bool:
	if trial == null or version != paths.revision or not _live(): return false
	if trial.kind == "K" and trial.stage == "circuit":
		if trial.goal() != 0 and not trial.call_chick(actor.global_position.distance_to(positions[trial.goal()])):
			actor.show_gameplay_message(Text.text("WP_CLOSER"),1.4)
		return true
	if trial.kind == "D" and _metres < 26.0:
		trial.reveal = 3.8
		_sound(1)
		return true
	if trial.stage == "answer" and _metres <= 5.0:
		trial._listen(false)
		return true
	return false

func _dismiss() -> void:
	if flock == null: return
	flock.queue_free()
	flock = null

func _summon(mode: Flock.Flight) -> void:
	if flock == null:
		flock = Flock.new()
		add_child(flock)
	flock.begin(mode,actor)

# Only after wild animals, resonant sites and trial interactions have declined.
# Shift+C explicitly asks for a bearing in a crowd.
func call_guides() -> bool:
	if not control._active() or state.simulation_delta(1.0)<=0.0 or actor.inspection_mode_enabled \
			or control.echo_game.playing() or Space.adapter(actor) == null: return false
	var message := "WP_WINGS_HOME"
	if paths.data.active:
		if not _live() or version != paths.revision or paths.data.target.is_empty(): return false
		# A petal can be in reach from outside the centre's guide radius.
		if _call_pollinator():
			if flock != null and flock.flight == Flock.Flight.TRAIL:
				_summon(Flock.Flight.POLLEN)
			return true
		if _metres <= _guide_limit(): return false
		_summon(Flock.Flight.TRAIL)
		message = "WP_WINGS_TRAIL"
	else:
		var nest := actor.get_parent().get_node_or_null("Nest") as Node3D
		if nest == null: return false
		var near := actor.global_position.distance_to(nest.global_position) <= 6.0
		_summon(Flock.Flight.GREETING if near else Flock.Flight.HOME)
		if near: message = "WP_WINGS_CALL"
	_welcomed = true
	actor.show_gameplay_message(Text.text(message),3.0)
	return true

func _call_pollinator() -> bool:
	if trial == null or trial.kind != "P" or trial.stage != "circuit" or positions.size() != 4: return false
	var up := actor.up_direction
	# The camera can turn independently of the creature while standing.
	var forward: Vector3 = (-actor.camera_pivot.global_basis.z).slide(up).normalized()
	var reach: float = actor.get_behavior_multiplier("call_reach")
	for i in range(1,4):
		if trial.visited & (1 << i): continue
		var offset := (positions[i]-actor.global_position).slide(up)
		if not Trial.can_reach_bloom(offset,forward,reach): continue
		if not actor._has_clear_line_of_sight(markers[i],actor.global_position+up*1.1,positions[i]+up*1.8): continue
		return trial.take_pollen(i,true)
	return false

func call_hint() -> String:
	if _live() and version == paths.revision and trial != null and trial.kind == "P" and trial.stage == "circuit":
		if trial.cursor == 3: return Text.text("WP_CENTER")
		var reach := roundi(6.0 * actor.get_behavior_multiplier("call_reach"))
		return Text.format_text("WP_WINGS_REACH",{"reach":reach})
	return Text.text("AW_NO_REPLY")

func _guide_limit() -> float:
	# Leave the hidden-track search and the chick calls to their own mechanics.
	return 26.0 if paths.station() == "D" else 15.0

func _flight_tick(dt: float) -> void:
	if flock == null and (_welcomed or paths.data.active): return
	if not control._active() or state.simulation_delta(dt) <= 0.0 or Space.adapter(actor) == null: return
	if actor.inspection_mode_enabled or control.echo_game.playing(): return
	if flock == null:
		if not actor.is_on_floor(): return
		_welcomed = true
		var nest := actor.get_parent().get_node_or_null("Nest") as Node3D
		if nest == null or not paths.data.body.is_empty() or actor.global_position.distance_to(nest.global_position)>6.0: return
		_summon(Flock.Flight.GREETING)
		var message := actor.get_node_or_null("HUD/GameplayMessage") as Label
		if message != null and not message.visible:
			actor.show_gameplay_message(Text.text("WP_WINGS_CALL"),4.0)
	match flock.flight:
		Flock.Flight.POLLEN:
			return # Driven by the same trial tick as the four flowers.
		Flock.Flight.RELEASE:
			if flock.depart(actor,dt): _dismiss()
		Flock.Flight.TRAIL:
			if not _live() or version!=paths.revision or paths.data.target.is_empty() or _metres<=_guide_limit():
				_dismiss()
			else:
				flock.guide(actor,Space.resolve(actor,paths.data.target),dt)
		_:
			var nest := actor.get_parent().get_node_or_null("Nest") as Node3D
			if paths.data.active or nest == null:
				_dismiss()
				return
			var welcome := flock.flight == Flock.Flight.GREETING
			if (welcome and flock.clock>=5.2) or (not welcome and actor.global_position.distance_to(nest.global_position)<4.0):
				flock.release(actor)
			else:
				flock.guide(actor,nest.global_position,dt)

func _sound(high: int) -> void:
	if markers.is_empty(): return
	var source := markers[0].global_position
	if trial != null and trial.kind == "P" and trial.cursor > 0:
		source = markers[trial.pattern[trial.cursor-1]].global_position
	get_node("/root/AudioManager").play_world(&"creature_chirp_friend",source,-1.0,1.34 if high else 0.76, get_instance_id(),2)

func _advance(expected: int, from_animal := false) -> void:
	var result: String = paths.complete(expected, from_animal)
	if result.is_empty(): return
	if flock != null and flock.flight == Flock.Flight.POLLEN and not from_animal:
		flock.release(actor)
	_clear(true)
	_delay = 1.15
	control.stamina = minf(100.0, control.stamina + 18.0)
	var report := Text.text("WP_ANIMAL" if from_animal else "WP_SITE_DONE")
	if result == "leg":
		report = Text.text("WP_LEG_%d_%d" % [paths.chapter(),paths.index()%4])
	elif result in ["decision","ending","chapter","replay"]:
		report = Keys.hint("WP_END_" + result.to_upper())
	actor.show_gameplay_message(report, 1.5 if result == "station" else 4.5)
	# Persist ordinary progress and its newly generated destination together.
	get_node("/root/SaveGameService").schedule_autosave(2.4 if paths.data.active else 0.35)

func _physics_process(delta: float) -> void:
	_flight_tick(delta)
	if not paths.data.active:
		if version >= 0: _clear()
		if _invite > 0 and paths.data.body.is_empty() and control._active() and Space.adapter(actor) != null:
			_invite -= state.simulation_delta(delta)
			if _invite <= 0: actor.show_gameplay_message(Keys.hint("WP_INVITE"),4.0)
		return
	if not _live():
		if paths.data.body != state.active_body_id and version >= 0: _clear()
		return
	# Keyboard reaction windows follow the player, even in fast-forward.
	var dt: float = delta
	paths.data.seconds += delta
	_delay = maxf(0, _delay-dt)
	if _delay > 0 or actor.inspection_mode_enabled or control.echo_game.playing(): return
	if version != paths.revision:
		_clear(true)
		version = paths.revision
		trial = Trial.new()
		trial.setup(paths.station(), paths.serial() + int(state.get_world_seed()), paths.chapter())
	if paths.data.target.is_empty():
		_find_destination()
		return
	var target := Space.resolve(actor, paths.data.target)
	if positions.is_empty():
		_metres = actor.global_position.distance_to(target)
		if _metres > 40.0: return
		if not Space.ground_ready(actor,target): return
		if not _anchor(target):
			paths.relocate()
			return
		_last_center = target
	elif _last_center.distance_squared_to(target) > 0.001:
		# Apply one translation after a rebase. No player transform is stored.
		var shift := target - _last_center
		for i in positions.size():
			positions[i] += shift
			markers[i].global_position = positions[i]
		if is_instance_valid(traveler): traveler.global_position += shift
		_flight_from += shift
		_last_center = target
	_metres = actor.global_position.distance_to(positions[0])
	if _metres > 70:
		_clear()
		return
	if Trial.CIRCUITS.contains(trial.kind) and positions.size() < 4:
		_petal()
		return
	if not _introduced and _metres < 15.0:
		_introduced = true
		actor.show_gameplay_message(Text.format_text("WP_TASK_"+trial.kind, {
			"scan": Keys.binding_label("inspection_mode"), "jump": Keys.binding_label("jump")}), 5.0)
	var distances := []
	for pos in positions: distances.append(actor.global_position.distance_to(pos))
	var speed := actor.velocity.slide(actor.up_direction).length()
	trial.tick(dt,distances,speed,control._guard_left > 0.0,not actor.is_on_floor(),_sprint)
	_sprint = false
	if trial.sound >= 0:
		_sound(trial.sound)
		trial.sound = -1
	if trial.done:
		_advance(version)
		return
	_animate(dt)

func _find_destination() -> void:
	# Spread terrain sampling over frames. Do not query unloaded colliders or
	# navigate in an unloaded area. The first step stays close to the nest.
	var start := actor.global_position
	var seed_value: int = paths.serial() + int(state.get_world_seed())
	var radius := 72.0 + posmod(seed_value * 37, 75)
	if paths.index() == 0: radius = 30.0 + 8.0 * paths.data.step
	var turn := float(posmod(seed_value * 13, 135) - 67)*PI/180.0 + _tries*2.39996
	# Turn long expeditions into loops. The last leg bends home, so
	# finishing a story also leaves the editor and phase handoff in reach.
	var heading: Vector3 = actor.forward
	var nest := actor.get_parent().get_node_or_null("Nest") as Node3D
	if nest != null and paths.index() > 0 and paths.data.attempt < 3:
		var home := (nest.global_position-start).slide(actor.up_direction)
		var distance := home.length()
		var returning: bool = paths.index()%4==3
		var limit: float = 325.0 + paths.chapter()*22.0
		if returning or distance>limit:
			heading = home.normalized() if distance>2.0 else actor.forward
			var orbit: float = (-1.0 if paths.chapter()%2==0 else 1.0)
			if returning:
				turn = orbit*0.26+turn*0.23+_tries*0.71
				if distance < 125.0:
					radius = clampf(distance-22.0,42.0,90.0)
					if distance < 48.0: turn += orbit*1.35
			else:
				turn = orbit*clampf(1.34-(distance-limit)*0.004,0.12,1.34)+turn*0.38+_tries*0.9
	var dir: Vector3 = Space.frame(actor,start,heading) * Vector3(sin(turn),0,-cos(turn))
	if _tries >= 12: radius = maxf(18.0, radius*0.35)
	var point: Vector3 = start + dir*radius
	if nest != null and point.distance_to(nest.global_position)<16.0 and _tries<12:
		_tries += 1
		return
	var terrain := Space.environment(actor,point)
	_tries += 1
	var climb := float(terrain.height)-float(terrain.altitude)
	if terrain.get("water",false) or absf(climb) > radius*0.5:
		if _tries > 24:
			_tries = 0
			_delay = 1.2
		return
	var address := Space.address(actor,point)
	address.height = terrain.height
	paths.data.target = address

func _floor(point: Vector3, rise: float) -> Dictionary:
	var hit := Space.floor_hit(actor,point,rise,rise+4.0)
	if hit.is_empty() or hit.normal.dot(actor.up_direction)<0.74 or not Space.dry(actor,hit.position): return {}
	return hit

func _anchor(point: Vector3) -> bool:
	var hit := _floor(point,6.0)
	if hit.is_empty(): return false
	_angle = float(posmod(paths.serial(), 31)) * 0.22
	_add(hit.position)
	return true

func _petal() -> void:
	var radius := 10.0 if trial.kind == "T" else 8.0
	var i := positions.size()-1
	var theta := _angle + TAU*i/3.0 + sin(float(_place_index)*2.1)*0.45
	var point := Space.offset(actor,positions[0],Vector3(cos(theta),0,sin(theta))*radius)
	if not Space.ground_ready(actor,point) and _metres > 20.0: return
	var hit := _floor(point,4.0)
	_place_index += 1
	if not hit.is_empty() and absf((hit.position-positions[0]).dot(actor.up_direction))<3.6:
		_add(hit.position)
		_place_index = 0
	elif _place_index > 8:
		paths.relocate()

func _add(point: Vector3) -> void:
	var mark := Marker.new()
	add_child(mark)
	mark.global_transform = Transform3D(Space.frame(actor,point,point-actor.global_position),point)
	mark.build(trial.kind,positions.size(),paths.chapter())
	mark.visible = trial.kind != "D"
	markers.append(mark)
	positions.append(point)

func _animate(dt: float) -> void:
	var goal: int = 0 if trial.seed_loss else trial.goal()
	var circuit: bool = trial.stage == "circuit"
	if trial.kind == "P" and positions.size() == 4 and (flock == null or flock.flight != Flock.Flight.TRAIL or _metres <= _guide_limit()):
		if flock == null or flock.flight != Flock.Flight.POLLEN: _summon(Flock.Flight.POLLEN)
		flock.pollinate(actor,positions,trial.visited,dt)
	for i in markers.size():
		var marker := markers[i]
		if trial.kind == "P":
			marker.bloom(dt,trial.clock,trial.visited,circuit)
			continue
		marker.visible = trial.kind != "D" or _metres < 4.0 or trial.reveal > 0.0
		var active: bool = i == goal
		var color: Color = Warm if active else marker.light_color
		var size := 1.0
		if trial.kind == "S" or (trial.kind=="N" and circuit):
			color = Fresh if trial.safe else Danger
			if i==0: active=true
		if trial.stage == "pulse":
			color = Danger if trial.timer < 0.65 else Fresh if trial.jump_wave() else Warm
			marker.wave(trial.pulse,color)
			size = 0.65 + trial.pulse
		if trial.stage == "listen":
			color = Fresh if trial.cursor == 0 or trial.pattern[trial.cursor-1] == 1 else Warm
		marker.animate(trial.clock,color,active,size)
	if trial.kind=="K":
		_brood(dt,circuit)
		return
	if is_instance_valid(traveler) and not circuit:
		traveler.queue_free()
		traveler = null
		_flight_goal = -1
	if not circuit or trial.kind not in ["H","G","L","F"]: return
	if not is_instance_valid(traveler):
		var pet := Marker.new()
		add_child(pet)
		traveler = pet
		pet.global_position = positions[0]
		if trial.kind == "H":
			pet.hatchling()
			markers[0].visible = false
		else:
			pet.build("D",0,paths.chapter())
			pet.scale = Vector3.ONE*0.18
	if trial.kind == "H":
		markers[0].visible = goal == 0
		var aim: Vector3 = actor.global_position - actor.forward*1.35
		var near := traveler.global_position.move_toward(aim,4.5*dt)
		var hit := Space.floor_hit(actor,near,1.7,3.8)
		if not hit.is_empty(): near = hit.position
		traveler.global_transform = Transform3D(Space.frame(actor,near,actor.global_position-near),near+actor.up_direction*(0.05+0.12*absf(sin(trial.clock*7))))
	elif trial.kind in ["L","F"]:
		traveler.visible = trial.kind=="L" or (goal!=0 and not trial.seed_loss)
		traveler.global_position = actor.global_position + actor.up_direction*2.2
		traveler.animate(trial.clock,Warm,true,3.0)
	else:
		if _flight_goal != goal:
			_flight_from = traveler.global_position
			_flight_goal = goal
		var aim: Vector3 = positions[goal] + actor.up_direction * (1.7+0.38*sin(trial.clock*5))
		traveler.global_position = _flight_from.lerp(aim,smoothstep(0.0,1.0,5.55-trial.timer))
		traveler.animate(trial.clock,Fresh,true,4.0)

func _brood(dt: float, active: bool) -> void:
	for i in 3:
		if chicks.size() <= i:
			var bird := Marker.new()
			add_child(bird)
			bird.hatchling()
			chicks.append(bird)
		var chick := chicks[i]
		var petal: int = trial.pattern[i]
		var from := positions[petal]
		var towards := (positions[0]-from).normalized()
		var home := positions[0] - towards*1.1
		var waiting := from+towards*1.15
		var rescued: bool = active and trial.cursor>i
		var at := waiting
		if rescued:
			var progress := clampf((chick.global_position-waiting).dot(towards)+dt*4.7,0,waiting.distance_to(home))
			at = waiting.move_toward(home,progress)
		var look := home-at if rescued and at.distance_to(home)>0.2 else actor.global_position-at
		var hop := 0.26*absf(sin(trial.clock*6.0+i)) if rescued or (active and trial.goal()==petal) else 0.02
		chick.global_transform = Transform3D(Space.frame(actor,at,look),at+actor.up_direction*hop)

func compass() -> String:
	if paths.data.target.is_empty() or Space.adapter(actor)==null: return ""
	var target := Space.resolve(actor,paths.data.target)
	if trial != null and trial.kind=="D" and _metres < 23.0 and trial.reveal <= 0: return "C"
	if trial != null and trial.goal() < positions.size():
		target = positions[0 if trial.seed_loss else trial.goal()]
	var camera := actor.get_viewport().get_camera_3d()
	var heading: Vector3 = -camera.global_basis.z if camera != null else actor.forward
	var local := Space.frame(actor,actor.global_position,heading).inverse() * (target-actor.global_position)
	var arrow: String = ["↑","↗","→","↘","↓","↙","←","↖"][posmod(roundi(atan2(local.x,-local.z)*4.0/PI),8)]
	return "%s %d m" % [arrow,roundi(local.length())]
