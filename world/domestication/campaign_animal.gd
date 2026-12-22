extends CharacterBody3D
## An adopted individual uses its frozen D1 body, never the species generator.
const Space = preload("res://world/surface/gameplay_space.gd")
const State = preload("res://world/domestication/animal_state.gd")
const D1 = preload("res://world/fauna/domestication/domestication_contract.gd")
const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const STEP: float = 0.55
const HOME_REACH: float = 1.5
signal health_changed(current_health: float, maximum_health: float)
signal creature_defeated(creature: Node)
var runtime: Node
var object_id: String
var source: Dictionary
var blueprint: Dictionary
var species_seed: int
var individual_seed: int
var ecological_role: String
var maximum_health: float
var current_health: float
var is_dead: bool = false
## Wildlife can sense dead neighbors. A domestic death stays in its own
## registry and has no harvestable wild carcass or second food reward.
var carcass_food_remaining: float:
	get: return 0.0
var status: String = ""
var steer_distance: float = 1.1
var _visual_root: Node3D
var _preview: Node3D
var _side: float = 1.0
var _fear_origin := Vector3.ZERO
var _expression_context: Dictionary = {"active": false}

func setup(host: Node, record: Dictionary, appearance: Dictionary) -> void:
	runtime = host
	object_id = record["object_id"]
	source = appearance.duplicate(true)
	blueprint = D1.decode(source["blueprint"])
	species_seed = int(source["species_seed"])
	individual_seed = int(source["individual_seed"])
	ecological_role = source["role"]
	maximum_health = source["maximum_health"]
	position = Space.resolve(host, record["position"])
	collision_layer = 4
	collision_mask = 1 | 2
	floor_snap_length = 0.6
	_side = -1.0 if posmod(individual_seed, 2) == 0 else 1.0
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.15
	shape.shape = capsule
	shape.position.y = 0.56
	add_child(shape)
	_visual_root = Node3D.new()
	_visual_root.name = "SpeciesVisual"
	add_child(_visual_root)
	_preview = Preview.new()
	_preview.name = "ModularWildlifeCreature"
	_preview.scale = Vector3.ONE * float(source["visual_scale"])
	_visual_root.add_child(_preview)
	_preview.set_editor_state(blueprint, -1, -1, false)
	_preview.position = State.vector(source["preview_offset"])
	_visual_root.rotation.y = float(source["heading"])
	_disable_collisions(_preview)
	apply_record(record)

func _ready() -> void:
	# Preview._ready rebuilds its editor pick colliders after setup.
	_disable_collisions(_preview)
	add_to_group(&"domesticated_animals")
	add_to_group(&"wildlife")
	var expression := preload("res://creatures/behavior/creature_expression_driver.gd").new()
	expression.name = "ExpressionBehavior"
	add_child(expression)

func get_expression_context() -> Dictionary:
	var context: Dictionary = _expression_context.duplicate()
	context["dead"] = is_dead
	context["health"] = get_health_ratio()
	var target: Variant = context.get("look_target")
	if context.get("friendly_near", false) and (not is_instance_valid(target) or not Steering.clear_sight(self, target)):
		context["friendly_near"] = false
		context["look_yaw"] = 0.0
	context.erase("look_target")
	context["active"] = is_instance_valid(runtime) and runtime.is_active() and runtime.animal_is_near(object_id) and bool(context.get("active", false))
	return context

func apply_record(record: Dictionary) -> void:
	current_health = float(record["health"]) * maximum_health / 100.0
	is_dead = record["status"] == "dead"
	if is_dead:
		velocity = Vector3.ZERO
		_visual_root.rotation.z = deg_to_rad(72)
		if _preview.motion_mode != "edit": _preview.set_motion("edit")

func _physics_process(delta: float) -> void:
	_expression_context = {"active": false}
	if not is_instance_valid(runtime) or not runtime.is_active() or not runtime.animal_is_near(object_id): return
	var record: Dictionary = runtime.controller.record(object_id)
	if record.is_empty(): return
	apply_record(record)
	if runtime.tribe.get("riding") != null and runtime.tribe.riding.owns(object_id):
		_expression_context = runtime.tribe.riding.expression(self)
		return
	if is_instance_valid(runtime.tribe.field_plow) and runtime.tribe.field_plow.owns_animal(object_id):
		return
	if is_dead:
		status = "Verstorben"
		return
	Space.orient(self)
	if Steering.ground(self, global_position).is_empty():
		velocity = Vector3.ZERO
		_preview.set_locomotion_speed(0.0, float(source["speed"]))
		status = "Wartet auf geladenen Boden"
		return
	var target: Vector3 = global_position
	var desired := Vector3.ZERO
	steer_distance = 1.1
	var fear: bool = runtime.frightened(object_id)
	_expression_context = {"active": true, "intent": "flee" if fear else "rest"}
	status = "Wartet"
	if fear:
		desired = global_position - _fear_origin
		if desired.length_squared() < 0.1: desired = global_basis * Vector3(_side, 0, 1)
		status = "Flieht"
	elif not record["pending"].is_empty():
		status = "Nimmt Futter an"
		_expression_context["intent"] = "eat"
	elif record["status"] == "tamed":
		if record["order"] == "follow":
			var handler: Node3D = runtime.handler_actor(record["handler_id"])
			if handler != null:
				target = handler.global_position
				status = "Folgt / bei dir"
				_expression_context["friendly_near"] = global_position.distance_to(target) < 3.6
				_expression_context["look_target"] = handler
				if _expression_context["friendly_near"]:
					var local: Vector3 = _visual_root.global_basis.inverse() * (target - global_position)
					_expression_context["look_yaw"] = atan2(-local.x, -local.z)
			else: status = "Betreuer nicht verfügbar"
		elif record["order"] == "home":
			target = Space.resolve(self, record["home"])
			status = "Kehrt heim / am Heimatplatz"
		else:
			target = Space.resolve(self, record["wait_position"])
		var offset: Vector3 = (target - global_position).slide(up_direction)
		# Arrival is the small home area around the shared village anchor.
		var reach: float = 1.6 if record["order"] == "follow" else HOME_REACH if record["order"] == "home" else 0.5
		if offset.length() > reach:
			desired = runtime.heading(self, target)
	else:
		status = "Wild / Zähmung begonnen"
		var home: Vector3 = Space.resolve(self, record["home"])
		if global_position.distance_to(home) > 8.0: desired = home - global_position
		else:
			var cycle: float = fmod(runtime.simulation_time() + float(posmod(individual_seed, 7)), 12.0)
			if cycle < 3:
				var angle: float = float(posmod(individual_seed, 53)) + floorf(runtime.simulation_time() / 12.0) * 1.9
				desired = global_basis * Vector3(cos(angle), 0, sin(angle))
	desired = desired.slide(up_direction)
	var direction: Vector3 = Steering.choose(self, desired, STEP, _side, steer_distance)
	if desired != Vector3.ZERO and direction == Vector3.ZERO: status = "Weg blockiert"
	var speed: float = float(source["speed"])
	velocity = direction * speed + up_direction * (-0.5 if is_on_floor() else maxf(-15, velocity.dot(up_direction) - 20 * delta))
	if is_on_floor(): Space.step(self, direction * speed * delta, STEP, 0.15)
	move_and_slide()
	if is_on_floor(): apply_floor_snap()
	if direction != Vector3.ZERO: _visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-(global_basis.inverse() * direction).x, -(global_basis.inverse() * direction).z), 1.0 - exp(-7.0 * delta))
	var motion_mode: String = "walk" if direction != Vector3.ZERO else "idle"
	if _preview.motion_mode != motion_mode: _preview.set_motion(motion_mode)
	_preview.set_locomotion_speed(velocity.slide(up_direction).length(), speed)
	runtime.controller.record_position(object_id, Space.encode(self, global_position))
	runtime.sources[object_id]["heading"] = _visual_root.rotation.y

func receive_creature_attack(damage: float, attacker: Node = null) -> void:
	if is_dead or not is_finite(damage) or damage <= 0: return
	if attacker != null and attacker.is_in_group(&"player"): return
	var was_alive: bool = not is_dead
	if runtime.damage_animal(object_id, damage * 100.0 / maximum_health):
		get_node("ExpressionBehavior").react("hurt")
		if attacker is Node3D: _fear_origin = attacker.global_position
		apply_record(runtime.controller.record(object_id))
		health_changed.emit(current_health, maximum_health)
		if was_alive and is_dead: creature_defeated.emit(self)

func get_campaign_identity() -> Dictionary: return source["identity"].duplicate(true)
func get_display_name() -> String: return source["name"]
func get_health_ratio() -> float: return current_health / maximum_health
func get_target_health_data() -> Dictionary:
	return {"name": get_display_name(), "current_health": current_health, "maximum_health": maximum_health, "health_ratio": get_health_ratio(), "dead": is_dead}

func _disable_collisions(node: Node) -> void:
	if node is CollisionObject3D:
		node.collision_layer = 0
		node.collision_mask = 0
	for child: Node in node.get_children(): _disable_collisions(child)

func surface_origin_shifted(shift: Vector3) -> void:
	_fear_origin += shift

## Read-only M2B provider. Consumers cannot edit the frozen body or socket nodes.
func plow_sockets() -> Dictionary:
	if not is_instance_valid(_preview): return {}
	return {"left": _preview.body_socket("harness.left"), "right": _preview.body_socket("harness.right")}

func plow_rear_direction() -> Vector3:
	return _preview.global_basis.z.slide(up_direction).normalized()

func plow_drive(target: Vector3, delta: float, speed: float, facing: Vector3, direct_cut: bool = false) -> bool:
	return _drive(target, delta, speed, facing, direct_cut, false)

func ride_drive(target: Vector3, delta: float, speed: float, facing: Vector3) -> bool:
	return _drive(target, delta, speed, facing, true, true)

func _drive(target: Vector3, delta: float, speed: float, facing: Vector3, direct_cut: bool, riding: bool) -> bool:
	if is_dead or not runtime.is_active() or not runtime.animal_is_near(object_id): return false
	Space.orient(self)
	if Steering.ground(self, global_position).is_empty():
		velocity = Vector3.ZERO
		return false
	var offset: Vector3 = (target - global_position).slide(up_direction)
	var arrived: bool = offset.length() < 0.06
	var desired: Vector3 = Vector3.ZERO
	if not arrived: desired = offset.normalized() if direct_cut else runtime.heading(self, target)
	# The graph provides the safe approach. Its nearest node is followed by a
	# bounded checked segment to the exact canonical field route waypoint.
	if not arrived and desired.is_zero_approx() and offset.length() < 1.8: desired = offset.normalized()
	var direction: Vector3 = Vector3.ZERO
	if direct_cut:
		# Cutting may hold for an obstacle; it must not steer the drawbar off
		# the entered furrow or turn through an intermediate graph sample.
		if not desired.is_zero_approx() and Steering.safe_direction(self, desired, STEP, minf(0.5, offset.length())):
			direction = desired
	else:
		direction = Steering.choose(self, desired, STEP, _side, minf(0.5, offset.length()))
	var pace: float = minf(speed * runtime._state.simulation_delta(1.0), offset.length() / maxf(delta, 0.000001))
	velocity = direction * pace + up_direction * (-0.5 if is_on_floor() else maxf(-15, velocity.dot(up_direction) - 20 * delta))
	if is_on_floor(): Space.step(self, direction * pace * delta, STEP, 0.15)
	move_and_slide()
	if is_on_floor(): apply_floor_snap()
	var look: Vector3 = direction if not direction.is_zero_approx() else facing
	if not look.is_zero_approx():
		var local: Vector3 = global_basis.inverse() * look
		_visual_root.rotation.y = lerp_angle(_visual_root.rotation.y, atan2(-local.x, -local.z), 1.0 - exp(-7.0 * delta))
	_preview.set_motion("walk" if not direction.is_zero_approx() else "idle")
	_preview.set_locomotion_speed(velocity.slide(up_direction).length(), maxf(speed, 0.01))
	status = "Weg blockiert" if not arrived and direction.is_zero_approx() else "Pflügt"
	if riding:
		status = preload("res://core/localization/ui_text.gd").text("RIDE_ORDER")
		runtime.controller.ride_position(object_id, Space.encode(self, global_position))
	else:
		runtime.controller.record_position(object_id, Space.encode(self, global_position))
	runtime.sources[object_id]["heading"] = _visual_root.rotation.y
	return arrived
