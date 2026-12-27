extends SceneTree
## The actual preview, player animator, companion meal and rendered sockets.
const Assembly = preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const Anatomy = preload("res://creatures/editor/creature_anatomy.gd")
const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Animator = preload("res://creatures/runtime/adaptive_locomotion_animator_v2.gd")
const Gait = preload("res://creatures/runtime/creature_gait_profile.gd")
const Reach = preload("res://creatures/runtime/creature_reach.gd")
const Meal = preload("res://creatures/runtime/meal_gesture.gd")
const Emotion = preload("res://creatures/behavior/creature_emotion.gd")
const Visuals = preload("res://world/visuals/scenery/resource_visual_factory.gd")
var failures: Array[String] = []
var worst := 0.0

class Actor extends CharacterBody3D:
	var move_speed := 2.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for count in range(1, 11): _check_feet(count)
	for pairs in [0, 1, 2]: _check_gestures(pairs)
	for message in failures: push_error(message)
	print("CREATURE_REACH ", {"legs": "1..10", "arms": [0, 2, 4], "max_hand_error": worst, "failures": failures})
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)


func _check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)


func _design(count: int, pairs: int) -> Dictionary:
	var design := Assembly.create_default()
	design.parts = []
	for id in ["eyes_beady", "mouth_grazer", "tail_balance"]:
		Assembly.BaseBlueprint.add_part(design, id)
	for i in ceili(count * 0.5):
		var leg := Assembly.BaseBlueprint.add_part(design, "legs_walker")
		if i * 2 + 1 == count:
			design.parts[leg].mirrored = false
			design.parts[leg].center_locked = true
	for i in pairs:
		var arm := Assembly.BaseBlueprint.add_part(design, "arms_climber" if i == 0 else "arms_grasping")
		design.parts[arm].end_part_id = "hands_crab_claws" if i == 0 else "hands_grasp"
		design.parts[arm].end_rotation = Vector3(15, -12, 8)
		design.parts[arm].rotation = Vector3(-12, 13, 9)
		design.parts[arm].joint = {"upper": 1.3, "lower": 0.83, "offset": Vector3(0.13, 0.05, 0.16)}
	Anatomy.reset_all_anchors(design)
	return design


func _check_feet(count: int) -> void:
	var preview := Preview.new()
	preview.blueprint = _design(count, 0)
	root.add_child(preview)
	preview.set_motion("walk")
	preview.set_process(false)
	var legs := preview._motion._legs
	_check(legs.size() == count, "Missing legs for %d" % count)
	var phases := {}
	for leg in legs: phases[roundi(leg.phase_offset * 1000)] = true
	_check(phases.size() == count, "Repeated foot beats for %d" % count)
	for running in [false, true]:
		var params := Gait.parameters(preview._motion._profile, running)
		for frame in 64:
			var phase := TAU * float(frame) / 64.0
			preview._motion.sample("run" if running else "walk", phase / params.cadence)
			var planted := 0
			for leg in legs:
				var step := Gait.sample(params, phase + leg.phase_offset, 1.0, leg)
				var height: float = leg.foot.global_position.y - preview.get_meta("ground_y")
				_check(height > -0.001, "Foot below plane for %d" % count)
				if not step.swing:
					planted += 1
					_check(absf(height) < 0.001, "Stance missed floor for %d" % count)
					_check(is_equal_approx(step.stride / step.duty, params.stride / params.duty), "Mismatched stance speed")
			_check(planted >= count >> 1, "Insufficient support for %d" % count)
	preview.free()


func _check_gestures(pairs: int) -> void:
	var actor := Actor.new()
	root.add_child(actor)
	actor.transform = Transform3D(Basis.from_euler(Vector3(0.7, -0.4, 0.9)), Vector3(1150, -630, 1800))
	actor.up_direction = actor.global_basis.y
	var visual := Node3D.new()
	visual.name = "CreatureRuntimeVisual"
	actor.add_child(visual)
	var preview := Preview.new()
	preview.name = "BlueprintCreatureVisual"
	preview.blueprint = _design(3, pairs)
	visual.add_child(preview)
	preview.position.y = -float(preview.get_meta("ground_y"))
	var authored := var_to_str(preview.blueprint)
	var animator := Animator.new()
	actor.add_child(animator)
	animator.set_physics_process(false)
	animator._bind_runtime_visual()
	var arms: Array[Dictionary] = []
	for part in animator._part_roots:
		var hand := Reach.hand(part)
		if not hand.is_empty(): arms.append(hand)
	_check(arms.size() == 2 * pairs, "Unrecognized graspers")
	for arm in arms:
		var side := float(arm.root.get_meta("creature_part_side"))
		for fraction in [0.72, 0.93, 2.3, 0.001, 0.0]:
			var goal: Vector3 = arm.root.position + Vector3(0.48 * side, 0.52, -0.71).normalized() * fraction * Reach.radius(arm)
			animator._animate_non_leg_parts()
			Reach.aim(arm, goal, 1.0)
			var point := preview.to_local(Reach.position(arm))
			var error := absf(point.distance_to(goal) - Reach.miss(arm, goal))
			worst = maxf(worst, error)
			_check(point.is_finite() and error < 0.001, "Hand missed IK target or clamp")
			_check(is_equal_approx(arm.knee.position.length(), arm.upper_length) and is_equal_approx(arm.socket.position.length(), arm.lower_length), "Arm stretched")
	animator._animate_non_leg_parts()
	var bush := Node3D.new()
	actor.add_child(bush)
	var fruit := MeshInstance3D.new()
	fruit.name = "FruitMesh"
	bush.add_child(fruit)
	fruit.mesh = Visuals.forage(12, 0.75, 1.0, 8, 0.25, 0.12, {}, "grassland").fruit
	var centers: PackedVector3Array = fruit.mesh.get_meta("fruit_centers")
	_check(centers.size() > 1, "Plant did not expose actual fruit clusters")
	bush.position = Vector3(0.2, 0, -1.1)
	fruit.hide()
	animator.trigger_gesture("eat", bush)
	var pickup := animator._pickup
	_check(pickup.arm.is_empty() == (pairs == 0), "Wrong hand or no-arm fallback")
	var chosen: Dictionary = pickup.arm
	for frame in range(1, 61):
		animator._physics_process(0.95 / 60.0)
		if frame == 22: bush.free()
		if frame in [21, 26, 30] and not chosen.is_empty():
			_check(pickup.arm.root == chosen.root, "Switched arms mid-action")
			_check(Reach.position(chosen).distance_to(pickup._fruit.global_position) < 0.001, "Fruit left the fingers in transit")
			for arm in arms:
				_check(arm.has("aimed") == (arm.root == chosen.root), "More than one arm reached for a single berry")
	_check(not pickup._fruit.visible and preview._articulation._hold == 0.0, "Grip or prop survived bite")
	# A successful bite may interrupt the approach before the fruit arrives.
	var replacement := Node3D.new()
	actor.add_child(replacement)
	replacement.position = Vector3(0.1, 0, -1.02)
	var cluster := MeshInstance3D.new()
	cluster.name = "FruitMesh"
	cluster.mesh = Visuals.forage(17, 0.75, 1.0, 8, 0.25, 0.12, {}, "grassland").fruit
	replacement.add_child(cluster)
	animator.trigger_gesture("eat", replacement)
	animator._physics_process(0.34)
	animator.trigger_bite()
	animator._physics_process(0.08)
	_check(not pickup._fruit.visible and preview._articulation._hold == 0.0, "Interrupt left a stale pickup")
	for arm in arms: _check(not arm.has("aimed"), "Attack retained the previous reach")
	animator._physics_process(0.5)
	replacement.position.z = -5.0
	animator.trigger_gesture("eat", replacement)
	_check(pickup.arm.is_empty(), "A distant target stretched an arm")
	animator._physics_process(1.0)
	var giver := Node3D.new()
	actor.add_child(giver)
	giver.position = Vector3(1.3, 0, -1.0)
	var meal := Meal.new()
	meal.start(actor, "meal", "scout", giver, "food")
	for frame in 40:
		meal.unpose(preview)
		animator._animate_non_leg_parts()
		meal.apply(actor, preview, animator._part_roots, 2.45 / 80.0, 0.0)
		if frame == 29 and pairs:
			_check(not meal._hand.is_empty() and Reach.position(meal._hand).distance_to(meal._prop.global_position) < 0.001, "Companion failed to catch portion")
	meal.unpose(preview)
	meal.cancel()
	for gesture in ["cheer", "greet", "bow"]:
		animator.trigger_gesture(gesture)
		animator._physics_process(animator._duration * 0.4)
		for arm in arms: _check(arm.has("aimed"), "Gesture omitted a hand")
		animator._physics_process(animator._duration)
		for arm in arms: _check(arm.socket.basis.is_equal_approx(arm.wrist_rest), "Wrist stuck after gesture")
	var expression := Emotion.new()
	expression.react("cheer")
	preview.set_motion("idle")
	preview.set_process(false)
	preview.set_expression_pose(expression.advance(0.5, {"active": true}))
	preview._motion.sample("idle", 0.5)
	for arm in arms: _check(arm.has("aimed"), "Animal did not answer the cheer")
	preview.set_motion("edit")
	for arm in arms: _check(arm.socket.basis.is_equal_approx(arm.wrist_rest), "Wrist leaked into edit mode")
	_check(var_to_str(preview.blueprint) == authored, "Motion modified the blueprint")
	actor.free()
