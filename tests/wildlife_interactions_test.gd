extends "res://tests/wildlife_social_play_test.gd"
## Real actors use their perception, terrain steering, expressions and bite path.
## Only the initial disposition and the wait between encounters are controlled.

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://animal_interactions.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.position = Vector3(30, 100.05, 30)
	await _frames(3)
	var before: Dictionary = root.get_node("ProgressionService").export_state().duplicate(true)
	await _familiar_animals()
	_expect(root.get_node("ProgressionService").export_state() == before, "Play altered player progress")
	var pair := get_nodes_in_group(&"wildlife")
	_expect(pair.size() == 2, "Reload fixture lost the live pair")
	if pair.size() == 2:
		_expect(saves.save_now() and saves.load_now(), "Unable to reload after repeated encounters")
		_expect(pair[0].social_memory.familiarity(pair[0], pair[1]) == 3 and pair[1].social_memory.last == "groom", "The same save lost the completed pair")
		_expect(pair[0]._play_session == null and pair[1]._play_session == null, "A loaded save retained a live session")
		# Compare like-for-like snapshots. Save migration can normalize the
		# numeric representation and starter-variant provenance on first load.
		before = root.get_node("ProgressionService").export_state().duplicate(true)
	await _call_to_food()
	await _interrupted_invitation()
	await _alpha_and_straggler()
	await _passing_beast()
	await _turn_and_stop()
	_expect(root.get_node("ProgressionService").export_state() == before, "Animal interactions altered player progress")
	scene.queue_free()
	await _frames(4)
	print(JSON.stringify({"test": "wildlife_interactions", "passed": failures.is_empty(), "checks": checks, "observations": observations, "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _familiar_animals() -> void:
	var pair := await _new_pair(4.5)
	var a: CharacterBody3D = pair[0]
	var b: CharacterBody3D = pair[1]
	var voices: Array = []
	a.audio_event.connect(func(key): voices.append(["a", str(key), Engine.get_physics_frames()]))
	b.audio_event.connect(func(key): voices.append(["b", str(key), Engine.get_physics_frames()]))
	var order: Array = []
	var distant: float = 0.0
	for routine: String in ["circle", "echo", "trail", "groom"]:
		if not order.is_empty():
			for animal: Node3D in pair:
				animal._play_cooldown = 0.0
				animal._play_search = 0.0
				animal._sense_remaining = 0.0
			await _frames(4)
		var session: RefCounted = a._play_session
		_expect(session != null and session == b._play_session, "Reunion did not form before " + routine)
		if session == null: return
		_expect(session.familiar == (not order.is_empty()), "Familiarity did not follow completed encounters")
		_expect(session.routine == routine, "Expected " + routine + " got " + session.routine)
		order.append(session.routine)
		voices.clear()
		var guest: CharacterBody3D
		if routine == "echo":
			a.colony_id = "nest"
			b.colony_id = "nest"
			var midpoint: Vector3 = (a.position + b.position) / 2.0
			guest = _ready_animal(midpoint + Vector3.UP.cross(a.position - b.position).normalized() * 3.0)
			guest.colony_id = "nest"
			guest.audio_event.connect(func(key): voices.append(["c", str(key), Engine.get_physics_frames()]))
		var role_keys: Dictionary = {}
		var poses: Dictionary = {}
		var givers := {}
		var touching := false
		var muzzle_gap := INF
		var starting: Vector3 = a.position
		var closest := INF
		var shared := false
		for i in 840:
			await physics_frame
			if not session.active(): break
			var x: Dictionary = a._preview._motion.expression_pose
			var y: Dictionary = b._preview._motion.expression_pose
			if session.stage == "greet" and minf(x.get("meet", 0.0), y.get("meet", 0.0)) > 0.2:
				touching = true
			if session.stage != "play": continue
			if minf(x.get("brush", 0.0), y.get("tuck", 0.0)) > 0.4: givers["a"] = true
			if minf(y.get("brush", 0.0), x.get("tuck", 0.0)) > 0.4: givers["b"] = true
			if routine == "groom" and minf(x.get("meet", 0.0), y.get("meet", 0.0)) > 0.8:
				var ra = a._preview._motion._spine
				var rb = b._preview._motion._spine
				var tip: Vector3 = ra._mouth.to_global(ra._lip)
				muzzle_gap = minf(muzzle_gap, tip.distance_to(rb._mouth.to_global(rb._lip)))
			closest = minf(closest, a.position.distance_to(b.position))
			if i % 4 == 0:
				role_keys[session.description_key(a)] = true
				poses[a.get_node("ExpressionBehavior").emotion._exchange] = true
				poses[b.get_node("ExpressionBehavior").emotion._exchange] = true
			if routine == "trail": distant = maxf(distant, a.position.distance_to(starting))
			if routine == "echo" and guest._play_session == session: shared = true
			if routine == "echo" and shared and session.stage_elapsed > 2.25 and guest._play_session != null:
				guest.get_node("SocialBehavior").attention_remaining = 0.8
				await _frames(3)
				_expect(guest._play_session == null and a._play_session == session and b._play_session == session, "Guest could not leave the live duet independently")
		_expect(session.reason == "complete", "Failed to settle after " + routine + ": " + session.reason)
		_expect(a.social_memory.visits(b.play_key()) == mini(order.size(), 3) and b.social_memory.visits(a.play_key()) > 0, "One-sided or missing memory")
		_expect(closest > 1.48 and a.is_on_floor() and b.is_on_floor(), "Lost clearance or ground: " + routine)
		if routine == "circle":
			_expect(voices.size() == 2 and voices[0][0] != voices[1][0] and voices[1][2] - voices[0][2] >= 35, "Greeting did not alternate")
		elif routine == "echo":
			_expect(shared and voices.size() >= 5 and voices[2][0] == "c" and poses.has("sing"), "Third voice/pose missing " + str(voices))
			observations["calls"] = voices.duplicate(true)
			_expect(guest.social_memory.visits(a.play_key()) == 0 and not guest._needs.has("playmates"), "An interrupted chorus counted as a complete song")
			guest.queue_free()
			await _frames(3)
		elif routine == "trail":
			_expect(role_keys.has("WILD_LEAD") and role_keys.has("WILD_TRAIL") and distant > 1.0, "Running pair failed to exchange roles")
		elif routine == "groom":
			_expect(muzzle_gap < 0.10, "Grooming missed the other muzzle " + str(muzzle_gap))
			_expect(touching and givers.size() == 2, "Missing reunion, brush or simultaneous receiving pose " + str([touching, givers]))
			_expect(closest < session.spacing - 0.19 and absf(closest - session.face_contact) < 0.16 and poses.has("brush") and poses.has("relax"), "Pair did not lean in and reciprocate")
	observations["encounters"] = order
	observations["trail_distance"] = distant

func _call_to_food() -> void:
	await _clear_animals()
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	scene.add_child(bush)
	bush.position = Vector3(0, 100, 0)
	await _frames(4)
	var a := _ready_animal(Vector3(-1.35, 100.05, 0))
	var b := _ready_animal(Vector3(5, 100.05, 0))
	a.colony_id = "nest"
	b.colony_id = "nest"
	a._play_cooldown = 20.0
	b._play_cooldown = 20.0
	a.satiety = 42.0
	b.satiety = 54.0
	b._visual_root.rotation.y = -PI * 0.5
	a._needs.seeking = true
	var initial: float = bush.get_food_remaining()
	var waited := false
	var original: Vector3 = b.position
	for i in 390:
		await physics_frame
		if not waited and a._dinner_guest != null and b._food_guide != null:
			waited = true
			_expect(b._food == bush and not b._needs.seeking and bush.get_food_remaining() == initial - 10.0, "Call created food or fabricated hunger")
			var delay: float = a._wait_for_guest
			state.set_simulation_speed(0.0)
			await _frames(8)
			_expect(delay == a._wait_for_guest and bush.get_food_remaining() == initial - 10.0, "Paused invitation advanced")
			state.set_simulation_speed(1.0)
		if b.satiety > 60.0: break
	_expect(waited and b.satiety > 60.0 and b.position.distance_to(original) > 1.8, "Nestmate did not walk up and take a bite: " + str([a.ai_state, b.ai_state, a.satiety, b.satiety]))
	_expect(bush.get_food_remaining() == initial - 20.0, "Two bites did not reduce the same bush by 20")
	observations["shared_food"] = [initial, bush.get_food_remaining(), b.satiety]
	await _frames(70)
	_expect(a._dinner_guest == null and b._food_guide == null and bush.get_food_remaining() == 0.0, "Host never resumed its meal")
	bush.queue_free()

func _turn_and_stop() -> void:
	await _clear_animals()
	var animal := _ready_animal(Vector3(0, 100.05, 0))
	animal._ambient_heading = Vector3.RIGHT
	animal._visual_root.rotation.y = -PI * 0.5
	animal._sense_remaining = 0.0
	await _frames(45)
	var cruise: float = animal.velocity.slide(Vector3.UP).length()
	animal._ambient_heading = Vector3.LEFT
	animal._steer_remaining = 0.0
	animal._sense_remaining = 0.0
	await _frames(2)
	var pivot: float = animal.velocity.slide(Vector3.UP).length()
	_expect(cruise > 0.8 and pivot < cruise * 0.25, "Actor ran backwards on abrupt turn")
	await _frames(48)
	_expect(animal.velocity.x < -0.8, "Actor never accelerated out of the turn")
	animal.get_node("SocialBehavior").attention_remaining = 1.0
	var stop := animal.position
	await _frames(8)
	_expect(stop.distance_to(animal.position) < 0.04, "Social contact coasted past the caller")
	observations["turn_speed"] = [cruise, pivot]

func _alpha_and_straggler() -> void:
	await _clear_animals()
	var leader: CharacterBody3D = wildlife.instantiate()
	leader.configure(773, 227, Vector2i.ZERO, "grazer")
	leader.wild_rank = "alpha"
	leader.colony_id = "brook"
	leader.position = Vector3(4.5, 100.05, 0)
	scene.add_child(leader)
	var other := _ready_animal(Vector3(-4.5, 100.05, 0), 773)
	other.colony_id = leader.colony_id
	other._visual_root.rotation.y = -PI * 0.5
	for actor: Node3D in [leader, other]:
		actor.current_health = actor.maximum_health
		actor.satiety = 80.0
		actor.hydration = 80.0
		actor._needs.seeking = false
		actor._drinking.seeking = false
		actor._ambient_heading = Vector3.ZERO
		actor._decision_timer = 100.0
		actor._play_cooldown = 30.0
	var wall := _box(Vector3(0.25, 4.0, 8.0), Vector3(0, 101.5, 0))
	var calls: Array[String] = []
	leader.audio_event.connect(func(key): calls.append(str(key)))
	await _frames(18)
	_expect(calls.is_empty() and other._formation.is_empty(), "An alpha located a straggler behind a wall")
	wall.queue_free()
	await _frames(24)
	_expect(leader._formation == "wait" and other._formation == "follow" and calls == ["contact"], "The leader did not wait for a visible lagging member " + str([leader._formation, other._formation, calls]))
	var start: float = leader.position.distance_to(other.position)
	var spot := leader.position
	await _frames(68)
	_expect(leader.position.distance_to(spot) < 0.08 and leader.position.distance_to(other.position) < start - 1.0, "Group failed to close the gap while the alpha watched")
	await _frames(170)
	_expect(leader._formation != "wait" and calls.size() == 1, "The alpha waited indefinitely or repeated its call")
	observations["regroup"] = [start, leader.position.distance_to(other.position)]

func _passing_beast() -> void:
	await _clear_animals()
	var pair := await _new_pair()
	var a: CharacterBody3D = pair[0]
	var b: CharacterBody3D = pair[1]
	var giant: CharacterBody3D = wildlife.instantiate()
	giant.configure(774, 345, Vector2i.ZERO, "grazer")
	giant.position = a.position + Vector3(0, 0, -3.2)
	giant.wild_rank = "beast"
	scene.add_child(giant)
	giant._decision_timer = 100.0
	giant._ambient_heading = Vector3.ZERO
	var original: float = a.position.distance_to(giant.position)
	await _frames(18)
	_expect(a._play_session == null and b._play_session == null and a.ai_state == "give_way", "Playing pair ignored a nearby giant")
	_expect(not giant.play_available() and a._memory == 0.0 and a._threat_timer == 0.0, "Peaceful beast became a threat or entered the pair")
	await _frames(84)
	_expect(a.position.distance_to(giant.position) > original + 1.0 and a.ai_state != "give_way", "The grazer did not clear the beast and settle")
	observations["beast_clearance"] = [original, a.position.distance_to(giant.position)]

func _interrupted_invitation() -> void:
	await _clear_animals()
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	scene.add_child(bush)
	bush.position = Vector3(0, 100, -8)
	await _frames(4)
	var a := _ready_animal(Vector3(-1.3, 100.05, -8))
	var b := _ready_animal(Vector3(4.5, 100.05, -8))
	a.colony_id = "hollow"
	b.colony_id = "hollow"
	a.satiety = 41.0
	a._needs.seeking = true
	b.satiety = 53.0
	var wall := _box(Vector3(0.25, 4.0, 8.0), Vector3(2.5, 101.5, -8))
	await _frames(62)
	_expect(b._food_guide == null and a._dinner_guest == null and bush.get_food_remaining() == 20.0, "Invitation reached through a stone wall")
	wall.queue_free()
	await _frames(4)
	a._invite_to_meal()
	_expect(b._food_guide != null and a._dinner_guest != null, "Cleared route did not allow an invitation")
	b.get_node("SocialBehavior").attention_remaining = 1.2
	await _frames(6)
	_expect(b.ai_state == "social" and b._food_guide == null and a._dinner_guest == null, "Player attention did not release a meal invitation")
	_expect(b.satiety < 53.0 and bush.get_food_remaining() == 20.0, "Invitation alone fed a distracted animal")
	await _frames(52)
	_expect(bush.get_food_remaining() == 10.0, "Caller continued waiting for a distracted guest")
	bush.queue_free()
