extends "res://tests/home_group_test.gd"

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://living_companion.json"
	if "--living-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Fresh process failed to load companion health")
		var group: Dictionary = state.get_current_body_record().home_group
		var memory := preload("res://creatures/ai/wildlife_social_memory.gd").new()
		memory.restore(group.members[0], group.members[0].id)
		_expect(memory.visits(group.members[1].id) >= 1, "Fresh process lost the companions' shared experience")
		_expect(group.members[0].health == 20.0 and group.members[0].order == "wait", "Restart lost health/order")
		_expect(group.get("portions") == 1 and Model.fed(group.members[0], float(state.campaign.data.elapsed_seconds)) and not Model.fed(group.members[1], float(state.campaign.data.elapsed_seconds)), "Fresh process lost the remaining portion or switched recipients")
		_finish()
		return
	state.start_world_with_seed(15838)
	await process_frame
	_build_fixture()
	await _frames(30)
	_expect(home.establish_home().ok, "Cannot establish actual home group")
	if home.actors.size() != 2:
		_expect(false, "Missing residents")
		await _cleanup()
		_finish()
		return
	var a: Node = home.actors.values()[0]
	var b: Node = home.actors.values()[1]
	_expect(a.personality != b.personality and a._preview.scale != b._preview.scale, "Residents still have identical roles and presentation")
	var original_ids: Array = home.actors.keys()
	await _call_and_return(a, b)
	_expect(home.issue_order("follow").ok, "Follow order failed")
	await _frames(3)
	a._play_cooldown = 0.0
	b._play_cooldown = 0.0
	var stages: Dictionary = {}
	for i in range(570):
		await _frames(1)
		if a._play_session != null: stages[a._play_session.stage] = true
	_expect(stages.has("greet") and stages.has("play") and stages.has("rest"), "Companions did not complete mutual greeting/play: " + str(stages) + " reason=" + a._play_last_reason + " position=" + str(a.global_position) + " other=" + str(b.global_position))
	# Reaching rest is not a completed encounter. Wait for its actual end.
	for tick in 100:
		if a._play_session == null: break
		await _frames(1)
	_expect(a._play_last_reason == "complete" and a.social_memory.familiarity(a, b) == 1, "Companions did not remember their first game: " + a._play_last_reason)
	_expect(a.has_node("_VoxelverseAudio") and b.has_node("_VoxelverseAudio"), "Companions were not bound to the existing voice budget")
	_expect(home.issue_order("wait").ok, "Wait order failed")
	await _frames(4)
	var stopped: Vector3 = a.global_position
	await _frames(35)
	_expect(a._play_session == null and a.global_position.distance_to(stopped) < 0.05, "Wait did not cancel social movement")
	_expect(home.issue_order("follow").ok, "Cannot resume following")
	await _frames(3)
	var enemy: CharacterBody3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	enemy.configure(919, 333, Vector2i.ZERO, "predator")
	enemy.position = a.global_position + Vector3(0, 0, -1.4)
	scene.add_child(enemy)
	enemy.set_physics_process(false)
	enemy._intent = "chase"
	enemy._target = player
	enemy._warning = 0.0
	var health: float = enemy.current_health
	await _frames(65)
	_expect(enemy.current_health < health, "Follower did not actually damage an attacker threatening the player")
	_expect(enemy._threat in [a, b], "Wild creature cannot retaliate against the defending companion")
	enemy.queue_free()
	await _frames(4)
	# The curious companion points at an actual finite food source. It cannot
	# consume it remotely or manufacture food for the player.
	var food: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	food.snap_to_terrain = false
	food.position = Vector3(0, 100.02, -3)
	scene.add_child(food)
	player.current_hunger = 40.0
	await _frames(35)
	_expect(b.status_code == "scouting" and is_instance_valid(b._food_source), "Curious companion ignored nearby real food")
	_expect(player.current_hunger == 40.0, "Scouting manufactured food")
	player.current_hunger = 100.0
	await _shared_meal(a, b, food)
	food.queue_free()
	await _frames(3)
	a.receive_damage(80.0)
	_expect(a.current_health == 20.0 and home.member_record(a.member_id).health == 20.0, "Companion damage did not reach its canonical record")
	_expect(home.issue_order("wait").ok, "Cannot stop injured companion")
	await _frames(2)
	var before: float = a.current_health
	paused = true
	await _frames(15)
	_expect(a.current_health == before, "Paused companion recovered")
	paused = false
	state.set_simulation_speed(0.0)
	var stopped_clock: float = a._clock
	await _frames(10)
	_expect(a.current_health == before and a._clock == stopped_clock, "Zero simulation speed advanced a companion")
	state.set_simulation_speed(1.0)
	_expect(saves.save_now(), "Health snapshot failed")
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--living-restart"], output, true)
	_expect(code == 0 and not str(output).contains("ERROR"), "Fresh process rejected health: " + str(output).right(1000))
	_expect(saves.load_now(), "Health reload failed")
	await _frames(30)
	_expect(home.actors.keys() == original_ids and home.actors.size() == 2, "Reload duplicated or changed companion identities")
	a = home.actors.values()[0]
	_expect(a.social_memory.familiarity(a, home.actors.values()[1]) >= 1, "Companion respawn lost their association")
	_expect(a.current_health < 25.0 and a._recovering, "Reload reset the wounded companion")
	a.receive_damage(100.0)
	_expect(a.current_health == 0.0 and not a.is_combat_target(), "Downed companion remained an endless combat target")
	var member: Dictionary = home.member_record(a.member_id)
	member.health = NAN
	_expect(not Model.validate(home.group_state(), home.group_state().body_id, home.group_state().species_id).is_empty(), "Malformed health accepted")
	member.health = 20.0
	# RuntimeShutdown releases the audio owner before quitting the tree.
	# A final late physics frame must not change the stored companion.
	var old_clock: float = a._clock
	var old_health: float = a.current_health
	set_meta(&"runtime_finishing", true)
	a._physics_process(1.0 / 60.0)
	remove_meta(&"runtime_finishing")
	_expect(a._clock == old_clock and a.current_health == old_health, "Companions kept simulating after runtime shutdown began")
	await _cleanup()
	_finish()

func _shared_meal(a: Node, b: Node, food: Node3D) -> void:
	await _ticks(24)
	_expect(b._food_source == food and home.needs_berries(), "Scout ignored a hungry companion while the player was full")
	_expect(home.packing_status(food).code == "WALK_CLOSER", "The guide offered G before the bush was reachable")
	_expect(not home.collect_portion().ok and food.get_food_remaining() == 30.0, "Harvested from a distance")
	player.position.z = -1.85
	await _ticks(4)
	var offer: Dictionary = home.packing_status(food)
	_expect(offer.code == "WALK_PACK" and offer.params == {"count":0, "max":2}, "Missing first packing prompt")
	var path: String = saves.save_path
	saves.save_path = "user://missing_parent/food.json"
	_expect(home.collect_portion().code == "home.save_failed" and food.get_food_remaining() == 30.0 and food._entry().regrow_at == 0.0, "Failed write depleted a shrub or started regrowth")
	saves.save_path = path
	_expect(home.packing_status(food) == offer, "A failed save changed the packing prompt")
	state.set_simulation_speed(0.0)
	_expect(home.packing_status(food).is_empty(), "Gathering was offered during a time stop")
	_key(KEY_G)
	state.set_simulation_speed(1.0)
	_expect(food.get_food_remaining() == 30.0, "Time stop allowed harvest")
	_key(KEY_G)
	_expect(food.get_food_remaining() == 15.0 and home.group_state().get("portions") == 1 and player.current_hunger == 100.0, "G did not move one portion into the group stock")
	_expect(home.packing_status(food).params.count == 1, "The guide did not count the first packed portion")
	_key(KEY_G)
	_expect(home.packing_status(food).code == "WALK_PACK_FULL", "A full bag still invited another harvest")
	_expect(home.collect_portion().code == "home.full" and food.get_food_remaining() == 0.0 and food.is_depleted, "Full bag or depleted bush yielded a third helping")
	player.position = Vector3(8, 100.05, 0)
	_expect(home.offer_portion(a.member_id).code == "home.too_far", "Shared away from the nest")
	player.position.x = 0.0
	_expect(home.issue_order("wait").ok, "Could not wait for a meal")
	a.receive_damage(10.0)
	await _ticks(46)
	saves.save_path = "user://missing_parent/food.json"
	_expect(home.offer_portion(a.member_id).code == "home.save_failed" and a.current_health == 90.0 and home.group_state().get("portions") == 2, "Uncommitted portion had an effect")
	saves.save_path = path
	_key(KEY_N)
	await _frames(3)
	var button: Button = home.panel.find_child("OfferMember", true, false)
	_expect(paused and not home.offer_portion(a.member_id).ok and is_instance_valid(button) and not button.disabled, "Modal or disabled meal action invalid")
	if is_instance_valid(button):
		var scroll: ScrollContainer = home.panel._surface.get_node("Centre/Panel/Stack/Scroll")
		scroll.ensure_control_visible(button)
		await _frames(3)
		await _click(button)
	await _ticks(12)
	var meal: Node = a.get_node("AdaptiveLocomotionAnimator")
	var member: Dictionary = home.member_record(a.member_id)
	_expect(not paused and meal.meal_action() == "meal" and a.has_node("MealVoxels") and a.get_node("MealVoxels").visible, "Choice did not start a visible meal on the recipient")
	_expect(home.is_fed(member) and not home.is_fed(home.member_record(b.member_id)) and member.order == "wait" and a.current_health == 100.0 and home.group_state().get("portions") == 1, "Meal changed the wrong resident, health, order or stock")
	if not member.has("fed_until"): return
	_expect(not Model.fed(member, member.fed_until) and not home.offer_portion(a.member_id).ok, "Satiety never ends or was bypassed")
	state.set_simulation_speed(0.0)
	var stamp: float = meal._meal.elapsed
	await _ticks(10)
	_expect(meal._meal.elapsed == stamp, "Frozen meal kept playing")
	state.set_simulation_speed(1.0)
	await _ticks(155)
	var unchanged: Dictionary = home.group_state().duplicate(true)
	_expect(home.offer_portion(a.member_id).code == "home.declined" and home.group_state() == unchanged and meal.meal_action() == "decline", "Sated companion consumed a second portion")
	unchanged.portions = 1.5
	_expect(Model.validation_code(unchanged, unchanged.body_id, unchanged.species_id) == "home.invalid_record", "Fractional meal accepted")
	unchanged.portions = 1
	unchanged.members[0].fed_until = NAN
	_expect(Model.validation_code(unchanged, unchanged.body_id, unchanged.species_id) == "home.invalid_member_record", "Invalid meal timestamp accepted")
	await _ticks(78)
	_expect(meal.meal_action().is_empty() and not a.get_node("MealVoxels").visible, "Resource prop outlived the exchange")

func _ticks(count: int) -> void:
	for tick in count: await physics_frame

func _call_and_return(a: Node, b: Node) -> void:
	var before: Dictionary = root.get_node("ProgressionService").export_state().duplicate(true)
	var voices: Array[String] = []
	a.audio_event.connect(func(event: StringName) -> void:
		if event == &"friend": voices.append("guardian"))
	b.audio_event.connect(func(event: StringName) -> void:
		if event == &"friend": voices.append("scout"))
	var event := InputEventKey.new()
	event.keycode = KEY_N
	event.physical_keycode = KEY_N
	event.shift_pressed = true
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	await _ticks(19)
	_expect(not paused and not home.panel.is_open and home.group_state().members.all(func(m: Dictionary) -> bool: return m.order == "follow"), "Quick call did not order both residents without a modal pause")
	_expect(a.response == "answer" and b.response.is_empty() and voices == ["guardian"], "Guardian did not answer first")
	var animator: Node = a.get_node("AdaptiveLocomotionAnimator")
	var beat: float = a.response_progress()
	var pose: Transform3D = a._preview.transform
	state.set_simulation_speed(0.0)
	await _ticks(10)
	_expect(a.response_progress() == beat and a._preview.transform == pose and b.response.is_empty(), "Gesture advanced during a simulation stop")
	state.set_simulation_speed(1.0)
	await _ticks(31)
	_expect(b.response == "answer" and voices == ["guardian", "scout"], "Scout did not reply on its own beat")
	_expect(not animator._pose.is_empty() and absf(animator._lift) > 0.02 and not is_equal_approx(animator._pitch, b.get_node("AdaptiveLocomotionAnimator")._pitch), "Responses never reached the two different terrain rigs")
	_expect(not home.call_group().ok and voices.size() == 2, "Repeated quick call restarted voices")
	_expect(home.issue_order("wait").ok, "Could not end recall")
	await _ticks(4)
	var resting: Vector3 = a.global_position
	player.position.x = 14.0
	await _ticks(105)
	_expect(a._reunion_due and b._reunion_due, "Real separation did not arm a greeting")
	player.position.x = 0.0
	await _ticks(6)
	_expect(a.response == "reunion" and b.response == "reunion" and voices.size() == 4, "Return did not elicit a single greeting from each companion")
	await _ticks(108)
	_expect(a.response.is_empty() and b.response.is_empty() and voices.size() == 4 and resting.distance_to(a.global_position) < 0.05, "Reunion repeated or broke wait")
	_expect(home.issue_order("follow", b.member_id).ok, "Individual recall failed")
	await _ticks(46)
	_expect(b.response == "answer" and a.response.is_empty() and voices.size() == 5, "Individual call changed both animals")
	player.velocity = Vector3.RIGHT * 5.0
	for tick in 78:
		player.position.x += 5.0 / 60.0
		await _ticks(1)
	var route: Vector3 = home.follow_target(false) - player.global_position
	_expect(route.x > 1.5 and route.z > 1.5 and b.global_position.x > player.global_position.x and a.global_position.distance_to(resting) < 0.05, "Scout did not lead in the direction of travel or stationary partner moved")
	player.velocity = Vector3.ZERO
	player.position.x = 0.0
	_expect(home.issue_order("follow").ok, "Regroup failed")
	await _ticks(160)
	_expect(root.get_node("ProgressionService").export_state() == before, "Calls and reunions granted points")
