extends "res://tests/wildlife_ai_test.gd"
## Real wildlife bodies and collision queries. Only ambient needs and wander
## timers are held steady so each sight and movement case is reproducible.

var state: Node

func _run() -> void:
	var saves := root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://wildlife_vigilance.json"
	state = root.get_node("GameState")
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	await _frames(3)
	var before: Dictionary = root.get_node("ProgressionService").export_state().duplicate(true)
	await _approach_and_escape()
	await _quiet_timeout()
	await _nest_attention()
	await _search_and_rediscover()
	_expect(root.get_node("ProgressionService").export_state() == before, "Observation changed progression")
	await _friendly_window()
	scene.queue_free()
	await _frames(4)
	print(JSON.stringify({"test": "wildlife_vigilance", "passed": failures.is_empty(), "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _resting(role: String, point := Vector3(0, 100.05, 0)) -> CharacterBody3D:
	var actor := _animal(role, point, 771 if role == "grazer" else 411)
	actor._decision_timer = 100.0
	actor._ambient_heading = Vector3.ZERO
	actor._visual_root.rotation.y = 0.0
	actor.satiety = 90.0
	actor.hydration = 90.0
	actor._needs.seeking = false
	actor._drinking.seeking = false
	return actor

func _approach_and_escape() -> void:
	player.position = Vector3(0, 100.05, 8.6)
	var grazer := _resting("grazer")
	await _frames(18)
	_expect(grazer.ai_state == "rest", "Watched someone behind its back")
	player.position = Vector3(5, 100.05, -7)
	var wall := _box(Vector3(5, 4, 0.3), Vector3(2.5, 101.8, -3.5))
	await _frames(20)
	_expect(grazer.ai_state == "rest", "Curiosity saw through cover")
	wall.queue_free()
	for tick in range(25):
		await _frames(1)
		if grazer.ai_state == "watch": break
	await _frames(8)
	_expect(grazer.ai_state == "watch" and grazer._visual_root.rotation.y < -0.10, "No turn to face a visible visitor")
	_expect(grazer._memory == 0.0 and grazer._target == null, "Curiosity selected a combat target")
	var left: float = grazer.get_ai_debug_state().watch_remaining
	var yaw: float = grazer._visual_root.rotation.y
	state.set_simulation_speed(0.0)
	await _frames(12)
	_expect(grazer.get_ai_debug_state().watch_remaining == left and grazer._visual_root.rotation.y == yaw, "Frozen watch advanced")
	state.set_simulation_speed(1.0)
	player.position = Vector3(4, 100.05, -5.7)
	await _frames(20)
	_expect(grazer.ai_state == "flee" and grazer._preview.motion_mode == "run", "Fast approach outside 6 m did not trigger a running escape")
	_expect(grazer.get_real_velocity().length() > grazer._move_speed, "Run pose without faster movement")
	player.position = Vector3(30, 100.05, 30)
	await _frames(190)
	_expect(grazer._preview.motion_mode != "run", "Escape never slowed down")
	grazer.queue_free()
	await _frames(3)

func _quiet_timeout() -> void:
	player.position = Vector3(0, 100.05, -8)
	var animal := _resting("grazer")
	await _frames(19)
	root.get_node("LocaleManager")._apply("de")
	_expect(animal.get_inspection_data().ai_description.contains("stillhalten"), "Missing German observation hint")
	# Rebase the local frame during observation. This is not a closing step.
	var shift := Vector3(0, 0, 1.4)
	player.position += shift
	animal.position += shift
	animal.surface_origin_shifted(shift)
	await _frames(58)
	root.get_node("LocaleManager")._apply("en")
	_expect(animal.get_ai_debug_state().approachable and animal.get_inspection_data().ai_description.contains("approach now"), "Rebase startled the animal or English hint missing")
	root.get_node("LocaleManager")._apply("de")
	await _frames(158)
	_expect(animal.ai_state == "rest" and not animal.get_ai_debug_state().approachable, "Watching the same visitor trapped an idle animal")
	player.position = animal.position + Vector3.FORWARD * 5.2
	await _frames(18)
	_expect(animal.ai_state == "flee", "Expired calm window disabled ordinary caution")
	animal.queue_free()
	await _frames(3)

func _nest_attention() -> void:
	player.position = Vector3(0, 100.05, -12)
	var runner := _resting("grazer", Vector3(0, 100.05, -6.5))
	var sibling := _resting("grazer")
	var outsider := _resting("grazer", Vector3(3.5, 100.05, -1.5))
	runner.colony_id = "one"
	sibling.colony_id = "one"
	outsider.colony_id = "two"
	await _frames(24)
	_expect(runner.ai_state == "flee" and sibling.ai_state == "watch", "Visible nestmate's escape was ignored")
	_expect(sibling._target == null and sibling._memory == 0.0 and not sibling.get_ai_debug_state().approachable, "Secondhand sight invented player knowledge")
	_expect(outsider.ai_state != "watch", "Attention crossed nest boundary")
	runner.queue_free()
	await _frames(18)
	_expect(sibling.ai_state != "watch", "A removed neighbor remained a focus")
	sibling.queue_free()
	outsider.queue_free()
	await _frames(3)

func _search_and_rediscover() -> void:
	player.position = Vector3(0, 100.05, -1.2)
	var predator := _resting("predator")
	for tick in range(110):
		await _frames(1)
		if predator._bite_target != null: break
	await _frames(9)
	var pose: Dictionary = predator._preview._motion.expression_pose
	_expect(player.health == 100.0 and pose.get("mouth_open", 0.0) > 0.2 and pose.get("body_drop", 0.0) > 0.035, "Bite was not visibly prepared before damage")
	var last: Vector3 = predator._last_seen
	player.position = Vector3(30, 100.05, 30)
	for tick in range(60):
		await _frames(1)
		if predator.get_ai_debug_state().scanning: break
	_expect(predator.get_ai_debug_state().scanning and predator._bite_target == null and player.health == 100.0, "Lost bite was not cancelled into a search")
	var center: float = predator._visual_root.rotation.y
	var at: Vector3 = predator.position
	var low := 0.0
	var high := 0.0
	for tick in range(120):
		await _frames(1)
		var offset := angle_difference(center, predator._visual_root.rotation.y)
		low = minf(low, offset)
		high = maxf(high, offset)
	_expect(low < -0.75 and high > 0.75 and predator.position.distance_to(at) < 0.05, "Search did not sweep both sides in place")
	_expect(predator._last_seen == last and predator._preview._motion.expression_pose.mouth_open < 0.01, "Unseen position leaked or bite pose stuck")
	player.position = predator.position - predator._visual_root.global_basis.z * 5.0
	await _frames(18)
	_expect(predator.ai_state == "chase" and not predator.get_ai_debug_state().scanning, "Visible target did not interrupt the sweep")
	predator.queue_free()
	await _frames(3)

func _friendly_window() -> void:
	player.free()
	var visitor: CharacterBody3D = load("res://creatures/player/player.tscn").instantiate()
	scene.add_child(visitor)
	visitor.position = Vector3(0, 100.05, 8)
	var grazer := _resting("grazer")
	grazer._visual_root.rotation.y = PI
	var social: Node = grazer.get_node("SocialBehavior")
	await _frames(78)
	_expect(grazer.get_ai_debug_state().approachable and social.entry().trust == 0.0, "Quiet visitor not tolerated or passively rewarded")
	visitor.position.z = 5.25
	await _frames(17)
	var behavior: Node = visitor.get_node("BehaviorController")
	_expect(grazer.ai_state == "watch" and behavior.find_target() == grazer, "Could not reach the animal during the calm window")
	# A nearer animal passes beside the sightline. Explicit aim must win,
	# while a third-person camera above a low ledge grants no physical reach.
	var neighbor := _resting("grazer", Vector3(0.95, 100.05, 2.85))
	neighbor.set_physics_process(false)
	var camera: Camera3D = visitor.get_node("CameraPivot/SpringArm3D/Camera3D")
	await _frames(2)
	camera.look_at(grazer.get_node("CollisionShape3D").global_position)
	_expect(visitor._get_camera_wildlife_target(6.0) == grazer and visitor._find_wildlife_target(6.0, 65.0, true) == neighbor, "Group fixture did not separate direct aim from proximity")
	_expect(behavior.find_target() == grazer, "A closer neighbor stole the aimed greeting")
	var ledge := _box(Vector3(0.6, 1.0, 0.18), Vector3(0, 100.5, 2.6))
	await _frames(2)
	_expect(visitor._get_camera_wildlife_target(6.0) == grazer and not social.can_reach(visitor), "Ledge should block only the player sightline")
	_expect(behavior.find_target() == null, "Blocked greeting went through cover or switched animals")
	ledge.queue_free()
	await _frames(2)
	var chosen: Node = behavior.find_target()
	_expect(chosen == grazer, "Lost focus when cover cleared")
	if chosen == null: return
	# Approach was already facing the player. Simulate a turn before the
	# accepted gesture so a frozen, sideways animal cannot satisfy this test.
	grazer._visual_root.rotation.y = PI * 0.5
	var result: Dictionary = chosen.get_node("SocialBehavior").befriend(visitor)
	_expect(result.ok and social.entry().trust == 35.0, "Real observation failed during calm window: " + str(result))
	_expect(neighbor.get_node("SocialBehavior").entry().trust == 0.0, "Greeting affected the wrong herd member")
	await _frames(4)
	_expect(grazer.ai_state == "social", "Curiosity retained movement control during friendship")
	_expect(visitor.get_node("AdaptiveLocomotionAnimator")._gesture == "greet", "Visitor did not greet")
	await _frames(24)
	var line := (visitor.global_position - grazer.global_position).normalized()
	_expect(-grazer._visual_root.global_basis.z.dot(line) > 0.95, "The greeted animal did not turn to make eye contact")
	_expect(grazer._preview._motion.expression_pose.state == "playful", "No visible answer to first successful greeting")
	# A real harvest drives exactly one sound and chewing gesture. Failed
	# repeats and a mouth that cannot handle meat must not consume anything.
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	bush.position = visitor.position + Vector3.RIGHT * 1.15
	scene.add_child(bush)
	visitor.current_hunger = 30.0
	await _frames(4)
	var sounds: Array[StringName] = []
	var audio := root.get_node("AudioManager")
	var capture := func(event: StringName, source: int) -> void:
		if source == visitor.get_instance_id(): sounds.append(event)
	audio.actions.action_played.connect(capture)
	bush.interact(visitor)
	bush.interact(visitor)
	_expect(sounds == [&"eat"] and bush.is_depleted and visitor.current_hunger > 50.0, "Harvest sound or quantity incorrect " + str(sounds))
	audio.actions.action_played.disconnect(capture)
	var animation := visitor.get_node("AdaptiveLocomotionAnimator")
	_expect(animation._gesture == "eat", "Eating berries did not animate the player")
	var before: float = visitor.current_hunger
	visitor.diet_meat = 0.0
	_expect(not visitor.consume_food("meat", 12.0) and visitor.current_hunger == before, "Wrong mouth changed hunger")
	_expect(visitor._message_label.text == visitor.tr("MEAL_UNSUITABLE") and "Your mouth" not in visitor._message_label.text, "Untranslated food notice")
