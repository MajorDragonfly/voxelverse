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
	_expect(grazer.ai_state == "watch" and visitor.get_node("BehaviorController").find_target() == grazer, "Could not reach the animal during the calm window")
	var result: Dictionary = social.befriend(visitor)
	_expect(result.ok and social.entry().trust == 35.0, "Real observation failed during calm window: " + str(result))
	await _frames(4)
	_expect(grazer.ai_state == "social", "Curiosity retained movement control during friendship")
