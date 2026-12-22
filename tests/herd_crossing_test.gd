extends "res://tests/herd_behavior_test.gd"
## Different species, real bodies, perception, simulation clock and steering.
## Only the initial route destinations and starting positions are authored.
const Route = preload("res://creatures/ai/herd_route.gd")
const HERE := Vector3(0, 100.05, 0)

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://herd_crossing.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.position = HERE + Vector3(30, 0, 30)
	await _frames(3)
	# Round-trip both sides: JSON reloads integer counters as floats.
	var before: Variant = JSON.parse_string(JSON.stringify(progression.export_state()))
	await _passage()
	await _side_step()
	await _pasture()
	await _priorities()
	await _alarm()
	_expect(JSON.parse_string(JSON.stringify(progression.export_state())) == before, "Strangers paid rewards or mutated progression")
	scene.queue_free()
	await _frames(3)
	print(JSON.stringify({"test":"herd_crossing","observations":observations,"checks":checks,"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _grazer(species: int, herd_id: String, rank: String, offset: Vector3, path: RefCounted = null) -> CharacterBody3D:
	var a: CharacterBody3D = wildlife.instantiate()
	serial += 1
	a.configure(species, serial, Vector2i.ZERO, "grazer")
	a.colony_id = herd_id
	a.wild_rank = rank
	a.position = HERE + offset
	scene.add_child(a)
	a.current_health = a.maximum_health
	a.hydration = 90.0
	a._drinking.hydration = 90.0
	a._drinking.seeking = false
	_feed_state(a, 90.0)
	a._ambient_heading = Vector3.ZERO
	a._decision_timer = 100.0
	a._visual_root.rotation.y = -PI * 0.5 if offset.x < 0.0 else PI * 0.5
	if path != null: path.join(a, Route.initial())
	return a

func _passage() -> void:
	var east := Route.new()
	var west := Route.new()
	var a := _grazer(88147949, "valley", "alpha", Vector3(-3.65, 0, 0), east)
	var b := _grazer(771, "hill", "alpha", Vector3(3.65, 0, 0), west)
	var calf := _grazer(88147949, "valley", "young", Vector3(-5.4, 0, 2.8), east)
	east._target_stop(a, "trail", HERE + Vector3.RIGHT * 14)
	west._target_stop(b, "trail", HERE + Vector3.LEFT * 14)
	var start_east := east.snapshot()
	var start_west := west.snapshot()
	var calls: Array[String] = []
	for actor: CharacterBody3D in [a, b]:
		actor.audio_event.connect(func(key): calls.append(str(key)))
	var min_gap := INF
	var seen := {}
	var overlap := false
	var elapsed := 0.0
	var greatest_turn := 0.0
	var yaw: float = a._visual_root.rotation.y
	for tick in 610:
		await physics_frame
		min_gap = minf(min_gap, a.global_position.distance_to(b.global_position))
		greatest_turn = maxf(greatest_turn, absf(angle_difference(yaw, a._visual_root.rotation.y)))
		yaw = a._visual_root.rotation.y
		if a.crossing != null:
			elapsed = a.crossing.elapsed
			overlap = overlap or a.crossing != b.crossing or a._play_session != null or b._play_session != null
			for peer: Node3D in [a,b,calf]:
				seen[peer._formation] = true
			if tick == 53:
				var p := a.position
				state.set_simulation_speed(0.0)
				await _ticks(10)
				_expect(a.position == p and a.crossing.elapsed == elapsed, "Paused meeting moved")
				state.set_simulation_speed(1.0)
			if tick == 95:
				var shift := Vector3(2, 0, -0.5)
				var exchange: RefCounted = a.crossing
				var offset: Vector3 = exchange._starts[exchange.index(a)] - a.position
				a.surface_origin_shifted(shift)
				_expect(exchange._starts[exchange.index(a)].is_equal_approx(a.position + shift + offset), "Rebase lost first lane")
				a.surface_origin_shifted(-shift)
		if a.position.x > 3.8 and b.position.x < -3.8: break
	observations.passage = [seen.keys(), calls, min_gap, a.position.x, b.position.x, greatest_turn, elapsed]
	_expect(not overlap and elapsed > 2.5 and elapsed < 6.7 and a.crossing == null and b.crossing == null, "Leaders did not release a single finite encounter")
	_expect(seen.has_all(["listen", "shelter", "yield", "pass"]), "Missing reply, calf cover or separated lanes")
	_expect(calls.count("friend") == 1 and calls.count("contact") >= 1, "Missing call or double answer")
	_expect(min_gap > a._body_radius + b._body_radius + 0.4 and greatest_turn < 0.50, "Body collision or snapped yaw")
	_expect(a.position.x > 3.8 and b.position.x < -3.8 and calf.position.x > -4.4, "Herd did not cross or left the calf behind")
	_expect(east.plan.get("target") == start_east.target and west.plan.get("target") == start_west.target, "Meeting replaced a real route")
	_expect(a.get_inspection_data().lifestyle == "wander" and a.social_memory.visits(b.play_key()) == 0, "Meeting invented a family relationship")
	await _clear()

func _side_step() -> void:
	var east := Route.new()
	var a := _grazer(88147949, "moving", "alpha", Vector3(-6,0,0), east)
	var b := _grazer(771, "still", "alpha", Vector3(4,0,0))
	east._target_stop(a, "trail", HERE + Vector3.RIGHT * 18)
	var start := b.position
	var closing := 0.0
	var speeds: Array[float] = []
	var side := 0.0
	var stationary := 0.0
	for i in 560:
		await physics_frame
		if a.crossing == null:
			if speeds.is_empty(): closing = a.velocity.slide(a.up_direction).length()
			elif a.position.x > start.x + 0.6: break
		elif a._formation == "listen":
			speeds.append(a.velocity.slide(a.up_direction).length())
		if b._formation == "yield":
			side = maxf(side, absf(b.position.z - start.z))
			stationary = maxf(stationary, absf(b.position.x - start.x))
	observations.braking = [closing, speeds.size(), side, stationary, a.position.x]
	_expect(closing > 0.7 and speeds.size() > 45, "No measured moving approach")
	if speeds.size() > 45:
		_expect(speeds[1] > 0.86 * closing and speeds[12] > 0.12 and speeds[12] < 0.85 * closing and speeds[36] < 0.04, "Last stride did not decelerate")
	_expect(side > 0.8 and stationary < 0.35, "Stationary family was pulled into the opposite lane")
	_expect(a.position.x > start.x + 0.5, "Walker did not resume and pass the stationary leader")
	await _clear()

func _pair() -> Array[CharacterBody3D]:
	var a := _grazer(771, "forest", "alpha", Vector3(-2.2,0,0))
	var b := _grazer(801, "clearing", "alpha", Vector3(2.2,0,0))
	await _ticks(9)
	return [a, b]

func _pasture() -> void:
	var pair := await _pair()
	var a := pair[0]
	var b := pair[1]
	_expect(a.crossing != null and a.crossing == b.crossing and not a.crossing.passing, "Resting strangers missed each other")
	if a.crossing == null:
		await _clear()
		return
	var exchange: RefCounted = a.crossing
	var dip := [0,0]
	var spoken := [0,0]
	var looked := false
	var together := false
	for i in 435:
		await physics_frame
		if a.crossing == null: break
		var heads := 0
		for actor in pair:
			var slot: int = exchange.index(actor)
			var pose: Dictionary = actor._preview._motion.expression_pose
			if pose.get("mouth_open", 0) > 0.38 and spoken[slot] == 0: spoken[slot] = i
			if pose.get("neck_nod", 0) < -0.33:
				heads += 1
				if dip[slot] == 0: dip[slot] = i
		if heads == 2: together = true
		if a._formation == "browse": looked = not str(a.get_inspection_data().ai_description).contains("WILD_")
	observations.pasture = [spoken,dip]
	_expect(spoken[1] > spoken[0] + 30 and spoken[0] > 0, "Calls have no staggered jaw motion")
	_expect(dip[0] > 0 and dip[1] > dip[0] + 45 and not together and looked, "Missing alternating head dips or translated inspection")
	_expect(a.satiety <= 90 and b.satiety <= 90 and a.crossing_quiet > 0 and b.crossing_quiet > 0, "Shared pasture paid food or immediately repeated")
	await _clear()

func _priorities() -> void:
	var wall := _box(Vector3(0.35, 3.2, 8), HERE + Vector3.UP)
	var pair := await _pair()
	await _ticks(30)
	_expect(pair[0].crossing == null and pair[1].crossing == null, "Summoned through a wall")
	wall.queue_free()
	await _ticks(30)
	_expect(pair[0].crossing != null, "No sight recovery")
	var third := _grazer(495, "third", "alpha", Vector3(-2,0,-3))
	await _ticks(15)
	_expect(third.crossing == null and pair[0].crossing == pair[1].crossing, "A third leader stole a partner")
	pair[1]._drinking.seeking = true
	pair[1].hydration = 20.0
	pair[1]._drinking.hydration = 20.0
	await _ticks(4)
	_expect(pair[0].crossing == null and pair[1].crossing == null, "Encounter blocked thirst")
	await _clear()
	pair = await _pair()
	pair[1].queue_free()
	await _ticks(5)
	_expect(pair[0].crossing == null and pair[0]._formation != "listen", "Streamed out partner left a stale meeting")
	await _clear()
	pair = await _pair()
	_expect(saves.save_now() and saves.load_now(), "Save during contact failed")
	_expect(pair[0].crossing == null and pair[1].crossing == null, "Save restored a live partner handle")
	await _clear()
	pair = await _pair()
	state.current_phase = 1
	await _ticks(4)
	_expect(pair[0].crossing == null and pair[1].crossing == null, "Encounter survived phase change")
	state.current_phase = 0
	await _clear()

func _alarm() -> void:
	var pair := await _pair()
	var caller := pair[0]
	var listener := pair[1]
	var hunter := _creature("predator", HERE + Vector3(-9.0,0,0), 991)
	var bystander := _grazer(801, "clearing", "young", Vector3(5,0,0))
	await _ticks(3)
	caller._visual_root.rotation.y = PI * 0.5
	caller._sense_remaining = 0.0
	await _ticks(3)
	_expect(caller._intent == "flee" and listener._intent == "flee" and caller.crossing == null, "Sighting did not interrupt both leaders")
	_expect(listener._target == null and listener._last_seen.distance_to(hunter.position) < 0.5, "Warning gave a live target or inaccurate bearing")
	_expect(listener.herd.heard_warning > 0.0 and caller.herd.heard_warning == 0.0, "Speaker and listener played the same reaction")
	var last: Vector3 = listener._last_seen
	hunter.position = HERE + Vector3(-16,0,2)
	await _ticks(20)
	_expect(listener._last_seen == last and listener._memory > 0 and bystander._memory <= 0, "Alarm tracked the hunter or propagated")
	await _ticks(40)
	_expect(listener.herd.heard_warning == 0.0, "Warning reaction latched onto the gait")
	await _clear()
