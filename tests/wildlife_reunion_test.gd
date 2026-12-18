extends "res://tests/wildlife_social_play_test.gd"
## Real scenes, stable identities, independent save slots, joint rest and
## an approaching predator outside the ordinary detection radius.
const Memory = preload("res://creatures/ai/wildlife_social_memory.gd")

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://reunion.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.position = Vector3(30, 100.05, 30)
	await _frames(3)
	_records()
	await _rest_and_dance()
	await _warning()
	await _chorus()
	await _answer_player()
	scene.queue_free()
	await _frames(4)
	print(JSON.stringify({"test": "wildlife_reunion", "passed": failures.is_empty(), "checks": checks, "observations": observations, "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _records() -> void:
	var record := {"satiety": 75.0}
	var memory := Memory.new()
	memory.restore(record, "home")
	_expect(memory.last.is_empty() and not record.has("playmates"), "An old save acquired fabricated friends")
	for id: String in ["a", "b", "c", "a", "d"]:
		memory.remember(id, "groom")
	memory.persist(record, "home")
	memory.clear()
	memory.restore(JSON.parse_string(JSON.stringify(record)), "home")
	_expect(memory.visits("a") == 2 and memory.visits("b") == 0 and memory.visits("c") == 1 and memory.visits("d") == 1, "Order, cap or visit count lost")
	memory.restore(record, "away")
	_expect(memory.visits("a") == 0, "Restored a different animal's history")
	for error: String in ["future", "self", "count", "duplicate", "oversize", "routine", "type"]:
		var broken: Dictionary = JSON.parse_string(JSON.stringify(record))
		var entries: Array = broken.playmates.partners
		match error:
			"future": broken.playmates.schema = 99
			"self": entries[0].id = "home"
			"count": entries[1].visits = 2.5
			"duplicate": entries[1].id = entries[0].id
			"oversize": entries.append({"id": "extra", "routine": "echo", "visits": 1})
			"routine": entries[0].routine = "unknown"
			"type": entries[0] = 4
		var copy := broken.duplicate(true)
		memory.restore(broken, "home")
		_expect(memory.last.is_empty(), "Corrupt memory accepted: " + error)
		memory.remember("new", "circle")
		memory.persist(broken, "home")
		_expect(copy == broken, "Memory overwritten: " + error)

func _teach(a: Node3D, b: Node3D) -> void:
	for activity in ["echo", "groom"]:
		a.remember_partner(b, activity)
		b.remember_partner(a, activity)

func _rest_and_dance() -> void:
	serial = 160
	# Test the outer half-metre of the recall range. An invitation here
	# used to pass the search and fail the session's separation check.
	var a := _ready_animal(Vector3(-5.2, 100.05, 0))
	var b := _ready_animal(Vector3(5.2, 100.05, 0))
	var calls: Array[String] = []
	a.audio_event.connect(func(key): calls.append(str(key)))
	b.audio_event.connect(func(key): calls.append(str(key)))
	await _frames(3)
	_expect(a._play_session == null and b._play_session == null, "Strangers summoned one another from afar")
	var old_path := "user://before-friendship.json"
	_expect(saves.save_now(old_path), "Old slot failed to save")
	_teach(a, b)
	_expect(a.global_position.distance_to(b.global_position) > 10.0, "Pair started outside the recall boundary case")
	a._play_search = 0.0
	a._sense()
	var session: RefCounted = a._play_session
	_expect(session != null and session.familiar and session.routine == "vigil", "A bonded pair did not call from a distance")
	if session == null: return
	var guards := {}
	var closed := {}
	var turned := false
	var froze := false
	for i in 1060:
		await physics_frame
		if not session.active(): break
		if session.stage != "play": continue
		var guard: Node3D = a if session.guarding(a) else b
		var sleeper: Node3D = session.partner(guard)
		if not froze:
			var stamp: float = session.stage_elapsed
			paused = true
			await _frames(4)
			_expect(stamp == session.stage_elapsed, "A pause swapped the lookout")
			paused = false
			froze = true
		if i % 8 != 0: continue
		if session.description_key(guard) == "WILD_GUARD" and session.description_key(sleeper) == "WILD_NAP":
			guards[guard.play_key()] = true
		var emotion: RefCounted = sleeper.get_node("ExpressionBehavior").emotion
		if emotion.state == "nap" and emotion.pose().eye_open < 0.08: closed[sleeper.play_key()] = true
		if absf(session.watch_angle(guard)) > 1.0: turned = true
	_expect(calls == ["contact", "friend"], "Missing or repeating long-distance call " + str(calls))
	_expect(guards.size() == 2 and closed.size() == 2 and turned, "Partners did not take turns resting")
	_expect(session.reason == "complete" and a.social_memory.last == "vigil", "Pair failed to come to rest " + session.reason)
	_expect(saves.save_now("user://after-friendship.json"), "Shared rest did not save")
	_expect(saves.load_now(old_path) and a.social_memory.visits(b.play_key()) == 0 and b.social_memory.last.is_empty(), "Old slot inherited later meetings")
	_expect(saves.load_now("user://after-friendship.json") and a.social_memory.familiarity(a, b) == 3, "Restoring the second slot lost the pair")
	await _clear_animals()
	serial = 160
	a = _ready_animal(Vector3(-1.25, 100.05, 0))
	b = _ready_animal(Vector3(1.25, 100.05, 0))
	await _frames(4)
	session = a._play_session
	_expect(session != null and session.routine == "mirror" and session.bond == 3, "Streamed pair did not continue its own history")
	if session == null: return
	var copied := {}
	var finish := false
	var shown := {}
	for i in 780:
		await physics_frame
		if not session.active(): break
		if session.stage != "play": continue
		var beat: int = session._beat
		var left: String = a.get_node("ExpressionBehavior").emotion._exchange
		var right: String = b.get_node("ExpressionBehavior").emotion._exchange
		if beat >= 6:
			if left == "sway" and right == "sway": finish = true
			continue
		var source := left if session.description_key(a) == "WILD_SHOW" else right
		var answer := right if session.description_key(a) == "WILD_SHOW" else left
		if beat % 2 == 0 and not source.is_empty(): shown[beat] = source
		if beat % 2 == 1 and not answer.is_empty() and shown.get(beat - 1) == answer: copied[answer] = true
	_expect(copied.size() == 3 and finish and session.reason == "complete", "Failed to imitate all three gestures and finish together " + str(copied))
	observations["copied"] = copied.keys()
	observations["watchers"] = guards.size()

func _warning() -> void:
	await _clear_animals()
	var a := _ready_animal(Vector3(-1.25, 100.05, 0))
	var b := _ready_animal(Vector3(1.25, 100.05, 0))
	_teach(a, b)
	await _frames(5)
	var session: RefCounted = a._play_session
	if session == null:
		_expect(false, "Missing guard session")
		return
	for i in 160:
		await physics_frame
		if session.stage == "play": break
	var guard: Node3D = session.first.get_ref()
	var partner: Node3D = session.partner(guard)
	var calls: Array[String] = []
	guard.audio_event.connect(func(key): calls.append(str(key)))
	var wall := _box(Vector3(12, 4, 0.25), Vector3(0, 101.5, -5))
	var threat := _animal("predator", Vector3(0, 100.05, -11), 811)
	await _frames(4)
	guard._visual_root.rotation.y = 0.0
	guard._sense()
	_expect(calls.is_empty() and session.active(), "Guard saw through a wall")
	wall.queue_free()
	await _frames(3)
	guard._visual_root.rotation.y = 0.0
	guard._sense()
	_expect(guard.global_position.distance_to(threat.global_position) > 9.0, "Test predator was already within ordinary range")
	_expect(session.reason == "warning" and calls == ["warn"] and guard._intent == "flee" and partner._intent == "flee", "Lookout did not warn both animals once")
	var spot: Vector3 = partner._last_seen
	threat.position += Vector3(6, 0, -5)
	await _frames(5)
	_expect(spot == partner._last_seen and partner._target == null, "Warning tracked an unseen predator")
	_expect(guard.social_memory.familiarity(guard, partner) == 2, "Interrupted rest reinforced the bond")
	observations["alarm"] = calls

func _chorus() -> void:
	await _clear_animals()
	var a := _ready_animal(Vector3(-1.2, 100.05, 0))
	var b := _ready_animal(Vector3(1.2, 100.05, 0))
	a.remember_partner(b, "circle")
	b.remember_partner(a, "circle")
	a.colony_id = "nest"
	b.colony_id = "nest"
	await _frames(4)
	var guest := _ready_animal(Vector3(0, 100.05, -3.2))
	guest.colony_id = "nest"
	for i in 650:
		await physics_frame
		if a._play_session == null: break
	_expect(guest.social_memory.familiarity(guest, a) == 1 and guest.social_memory.familiarity(guest, b) == 1, "A successful chorus did not connect all three singers")
	_expect(a.social_memory.familiarity(a, b) == 2, "Chorus counted its main pair more than once")

func _answer_player() -> void:
	await _clear_animals()
	player.queue_free()
	await _frames(3)
	var visitor: CharacterBody3D = load("res://creatures/player/player.tscn").instantiate()
	scene.add_child(visitor)
	visitor.position = Vector3(0, 100.05, 12.0)
	visitor.fall_acceleration = 0.0
	var a := _ready_animal(Vector3(-1.25, 100.05, 0))
	var b := _ready_animal(Vector3(1.25, 100.05, 0))
	_teach(a, b)
	await _frames(6)
	var voices: Array[String] = []
	var caller: Node = a.get_node("SocialBehavior")
	var second: Node = b.get_node("SocialBehavior")
	b.audio_event.connect(func(key): voices.append(str(key)))
	var before: Dictionary = second.entry().duplicate(true)
	_expect(caller.hear_call(visitor, 18.0, 4.0), "Pair ignored a real player call")
	paused = true
	await _frames(8)
	_expect(voices.is_empty() and second.attention_remaining == 0.0, "Reply fired immediately or during pause")
	paused = false
	await _frames(56)
	_expect(voices == ["friend"] and second.attention_actor == visitor and second.controls_movement(), "The other animal did not turn and answer")
	_expect(second.entry() == before and not a._play_session and not b._play_session, "Pair call generated trust or kept stale sessions")
	observations["answer"] = voices.duplicate()
	second.attention_remaining = 0.0
	second._queue_answer(visitor, 18.0)
	visitor.position.z = 26.0
	await _frames(54)
	_expect(voices == ["friend"] and second.attention_remaining == 0.0, "An out-of-range player received an answer")
