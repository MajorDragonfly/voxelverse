extends "res://tests/herd_behavior_test.gd"
## Real physics, normal perception and generated bodies. Fix only placement,
## initial needs and social cooldowns, never the chosen game or its clock.
const Route = preload("res://creatures/ai/herd_route.gd")
const Family = preload("res://creatures/ai/wildlife_family_game.gd")
const HERE := Vector3(0,100.05,0)


func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://family_games.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.position = Vector3(30,100.05,30)
	await _frames(3)
	if "--family-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(),"Fresh process could not load lesson")
		var calf := _member(2,HERE + Vector3.RIGHT * 1.48)
		var adult := _member(1,HERE + Vector3.LEFT * 1.48)
		_expect(calf._play_session == null and adult._play_session == null and Family.learned(adult,calf),"Restart lost the pair or revived its session")
		print(JSON.stringify({"passed":failures.is_empty(),"failures":failures}))
		scene.queue_free()
		await _frames(3)
		await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)
		return
	var before: Dictionary = progression.export_state().duplicate(true)
	await _lesson()
	await _spar()
	await _rest_stop()
	await _interrupt()
	await _priorities()
	_expect(progression.export_state() == before,"A family game changed player progression")
	scene.queue_free()
	await _frames(3)
	print(JSON.stringify({"test":"wildlife_family_games","observations":observations,"checks":checks,"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)


func _open(a: CharacterBody3D, b: CharacterBody3D) -> void:
	for actor: CharacterBody3D in [a,b]:
		actor._play_cooldown = 0.0
		actor._play_search = 0.0
		actor._sense_remaining = 0.0
		actor._visual_root.rotation.y = -PI * 0.5 if actor.position.x < 0.0 else PI * 0.5


func _lesson() -> void:
	var calf := _member(2,HERE + Vector3.RIGHT * 1.48)
	var adult := _member(1,HERE + Vector3.LEFT * 1.48)
	_open(calf,adult)
	await _ticks(4)
	var s: RefCounted = calf._play_session
	_expect(s is Family and s.routine == "lesson" and s.senior(adult) and not s.senior(calf),"Calf and adult did not choose their own roles")
	if not s is Family: return
	var tracks := preload("res://world/surface/animal_tracks.gd").new()
	scene.add_child(tracks)
	var flecks := {}
	var lift := [0.0,0.0]
	var rest := [INF,INF]
	var actors := [adult,calf]
	var first := [INF,INF]
	var planted := 0.0
	var paused_once := false
	var crossed := false
	for i in 800:
		await physics_frame
		if not s.active(): break
		if s.stage != "play": continue
		tracks.advance(adult,1.0 / 60.0)
		for puff: Dictionary in tracks._puffs:
			if puff.has("gesture"): flecks[puff.born] = true
		var active := 0
		for j in 2:
			var actor: CharacterBody3D = actors[j]
			var preview: Node3D = actor._preview
			var pose: Dictionary = preview._motion.expression_pose
			if pose.has("paw"): active += 1
			var low := INF
			var high := -INF
			for leg: Dictionary in preview._motion._legs:
				var y: float = actor.to_local(leg.foot.global_position).y / preview.scale.y
				low = minf(low,y)
				high = maxf(high,y)
			rest[j] = minf(rest[j],low)
			planted = maxf(planted,low - rest[j])
			lift[j] = maxf(lift[j],high - rest[j])
			if high - rest[j] > 0.045 and pose.has("paw"): first[j] = minf(first[j],s.stage_elapsed)
		crossed = crossed or active > 1
		if not paused_once and s.stage_elapsed > 3.0:
			paused_once = true
			state.set_simulation_speed(0.0)
			var stamp: float = s.elapsed
			var foot: Node3D = calf._preview._motion._legs[0].foot
			var at := foot.global_position
			await _ticks(9)
			_expect(stamp == s.elapsed and at.is_equal_approx(foot.global_position),"Paused paw or cue moved")
			state.set_simulation_speed(1.0)
	observations["lesson"] = [lift,first,planted,s.reason,flecks.size()]
	_expect(flecks.size() == 4 and tracks.marks.is_empty(),"Missed, repeated, or falsely tracked one of four scratches")
	tracks.queue_free()
	_expect(s.reason == "complete" and not crossed,"A lesson failed or both scratched in sync")
	_expect(first[0] < 1.3 and first[1] > 2.45 and first[1] < 4.5 and planted < 0.03,"Missing delayed lifted paw or supporting foot")
	_expect(adult.social_memory.familiarity(adult,calf) == 1 and adult.social_memory.last == "lesson","Lesson did not enter mutual memory once")
	var memory := preload("res://creatures/ai/wildlife_social_memory.gd").new()
	memory.restore(JSON.parse_string(JSON.stringify(adult._needs)),adult.play_key())
	_expect(memory.last == "lesson" and memory.visits(calf.play_key()) == 1,"Saving the lesson lost its history")
	_expect(Family.select(adult,calf,false) == "trail" and Family.select(adult,calf,true).is_empty(),"Pair ignored its shared history or the need for rest")
	# Let the adult rediscover the pupil after both memories have been restored.
	for actor: CharacterBody3D in [adult,calf]:
		actor.social_memory.restore(JSON.parse_string(JSON.stringify(actor._needs)),actor.play_key())
	_open(adult,calf)
	calf._play_search = 2.0
	var copied := {}
	var leading := false
	for i in 245:
		await physics_frame
		var second: RefCounted = adult._play_session
		if second == null: continue
		if second.stage == "play":
			leading = second.description_key(calf) == "WILD_LEAD" and second.description_key(adult) == "WILD_TRAIL"
			break
		for animal: CharacterBody3D in [calf,adult]:
			if animal._preview._motion.expression_pose.has("paw") and not copied.has(animal.wild_rank):
				copied[animal.wild_rank] = i
	_expect(leading,"Pupil did not lead the next chase")
	_expect(saves.save_now(),"Saving during reunion failed")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--family-restart"],output,true)
	_expect(code == 0 and "".join(output).contains('"passed":true'),"Separate process failed to recognize the pupil " + str(output))
	observations["restart"] = code
	_expect(copied.get("alpha",0) > copied.get("young",999) + 22,"Youngster did not show the move first on reunion")


func _spar() -> void:
	await _clear()
	var challenger := _member(3,HERE + Vector3.RIGHT * 1.48)
	var lead := _member(1,HERE + Vector3.LEFT * 1.48)
	var young := _member(2,HERE + Vector3.BACK * 3.1)
	_open(lead,challenger)
	var hp := [lead.current_health,challenger.current_health]
	var voices: Array[String] = []
	lead.audio_event.connect(func(key): voices.append(str(key)))
	await _ticks(4)
	var s: RefCounted = lead._play_session
	_expect(s is Family and s.routine == "spar" and s.senior(lead),"No ritual between challenge and leader")
	if not s is Family: return
	var witness := false
	var response := false
	var pushes := {}
	var closest := INF
	var at := Vector3.INF
	var motion := 0.0
	var clipped := false
	for i in 820:
		await physics_frame
		if not s.active(): break
		if s.stage != "play": continue
		var pose: Dictionary = lead._preview._motion.expression_pose
		var other: Dictionary = challenger._preview._motion.expression_pose
		if young.company.action == "audience":
			witness = young._play_session == null and young._formation == "audience"
			if young._preview._motion.expression_pose.get("body_drop",0.0) > 0.085: response = true
		if pose.get("meet",0.0) > 0.92:
			var ra = lead._preview._motion._spine
			var rb = challenger._preview._motion._spine
			var tip: Vector3 = ra._mouth.to_global(ra._lip)
			closest = minf(closest,tip.distance_to(rb._mouth.to_global(rb._lip)))
			if absf(pose.pressure) > 0.60 and absf(pose.pressure + other.get("pressure",0.0)) < 0.05: pushes[signf(pose.pressure)] = true
		if lead.position.distance_to(challenger.position) < lead._body_radius + challenger._body_radius: clipped = true
		if s.yielding(challenger):
			if not at.is_finite(): at = challenger.position
			motion = maxf(motion,at.distance_to(challenger.position))
	observations["spar"] = [closest,motion,pushes.size(),witness,response,s.reason]
	_expect(s.reason == "complete" and pushes.size() == 2 and closest < 0.19 and not clipped,"No opposing pressure or safe contact")
	_expect(motion > 0.48 and challenger.is_on_floor(),"Challenger never stepped away")
	_expect(witness and response and young.company.action.is_empty() and young._play_session == null,"Observer missed the exchange, stole it or stayed locked")
	_expect(hp == [lead.current_health,challenger.current_health] and "warn" not in voices,"Sparring caused damage or a real alarm")
	_expect(lead.social_memory.last == "spar" and lead.social_memory.familiarity(lead,challenger) == 1,"Finished spar did not register exactly once")


func _rest_stop() -> void:
	await _clear()
	var route := Route.new()
	var a := _member(1,HERE)
	var b := _member(3,HERE + Vector3(-1.1,0,2.4))
	var c := _member(2,HERE + Vector3(1.1,0,2.4))
	var far := _member(4,HERE + Vector3(0,0,-3.4))
	var wall := _box(Vector3(9,4,0.28),HERE + Vector3(0,1.3,-1.7))
	for actor: CharacterBody3D in [a,b,c,far]: route.join(actor,route.initial())
	route._target_stop(a,"rest",a.position)
	var started := {}
	var wake_times := {}
	var bad := false
	var jaw := 0.0
	for i in 470:
		await physics_frame
		for peer: CharacterBody3D in [b,c]:
			var kind: String = peer.company.action
			if kind in ["yawn","answer"]:
				if not started.has(kind): started[kind] = i
				jaw = maxf(jaw,peer._preview._motion.expression_pose.get("mouth_open",0.0))
			if kind == "stretch":
				if not wake_times.has(peer.wild_rank): wake_times[peer.wild_rank] = i
		bad = bad or a.company.action in ["yawn","answer"] or far.company.action == "answer"
	observations["rest"] = [started,jaw,wake_times.size()]
	_expect(started.get("answer",-1) - started.get("yawn",0) > 25 and jaw > 0.78,"Did not see one yawn and delayed reply")
	_expect(not bad and wake_times.size() == 2,"Gesture crossed a wall, guard fell asleep or family missed waking")
	_expect(wake_times.get("",0) > wake_times.get("young",999) + 10,"Calf did not rise first")
	_expect(not route.snapshot().has("yawn"),"Transient reactions leaked into route")
	wall.queue_free()


func _interrupt() -> void:
	await _clear()
	var a := _member(1,HERE + Vector3.LEFT * 1.4)
	var b := _member(2,HERE + Vector3.RIGHT * 1.4)
	for actor: CharacterBody3D in [a,b]: actor.social_memory.clear()
	_open(a,b)
	await _ticks(129)
	var s: RefCounted = a._play_session
	_expect(s != null and s.stage == "play","No interruptible activity")
	b.get_node("SocialBehavior").attention_remaining = 1.0
	await _ticks(12)
	_expect(a._play_session == null and b._play_session == null and b.ai_state == "social","Player attention did not take priority")
	_expect(a.social_memory.last.is_empty() and b.social_memory.last.is_empty(),"Interrupted lesson counted")
	for leg: Dictionary in a._preview._motion._legs:
		_expect(not leg.has("paw"),"Paw hung in midair")

func _priorities() -> void:
	await _clear()
	var a := _member(1,HERE + Vector3.LEFT * 1.4)
	var b := _member(3,HERE + Vector3.RIGHT * 1.4)
	var kin := _member(2,HERE + Vector3.BACK * 3.2)
	for peer: CharacterBody3D in [a,b]: peer.social_memory.clear()
	var route := Route.new()
	for peer: CharacterBody3D in [a,b]: route.join(peer,Route.initial())
	_open(a,b)
	route._target_stop(a,"food",HERE + Vector3.FORWARD * 12.0)
	_expect(not a.play_available() and not b.play_available(),"An outbound food trip could be interrupted")
	route._target_stop(a,"rest",a.position)
	var guest := RefCounted.new()
	route.guest = weakref(guest)
	_expect(not a.play_available(),"A player-led trip admitted another game")
	route.end_visit(guest)
	_expect(Family.select(a,b,true).is_empty(),"Hungry adults began sparring")
	var screen := _box(Vector3(8,3,0.22),HERE + Vector3(0,1.3,1.68))
	await _ticks(146)
	_expect(a._play_session != null and kin.company.action.is_empty(),"A hidden spectator joined behind a wall or pair failed to meet")
	screen.queue_free()
	await _ticks(24)
	_expect(kin.company.action == "audience","Removed screen never revealed the game")
	b.queue_free()
	await _ticks(4)
	_expect(kin.company.action.is_empty() and a._play_session == null and a.social_memory.last.is_empty(),"Removed partner left a stale watcher or false completion")
