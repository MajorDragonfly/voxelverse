extends CharacterBody3D
class_name PlayerController

signal died
signal respawned
signal gameplay_message(text: String)
signal creature_attacked(target: Node, damage: float)
signal guidance_action(action: String, value: float)
signal freshwater_drank(point: Vector3)

const STARVATION_DAMAGE_INTERVAL: float = 1.0
const DEHYDRATION_DAMAGE_INTERVAL: float = 1.0
const STEP_CAMERA_FOLLOW_RATE: float = 9.0
const STEP_CAMERA_MAX_FRAME_TIME: float = 1.0 / 30.0
const Space = preload("res://world/surface/gameplay_space.gd")
const HudLayout = preload("res://ui/hud_layout.gd")
const MESSAGE_BOTTOM := -86.0
const MESSAGE_HEIGHT := 40.0

@export_category("Movement")
@export var move_speed: float = 5.0
@export var jump_velocity: float = 6.0
@export var fall_acceleration: float = 20.0
@export_range(0.10, 1.20, 0.05) var maximum_step_height: float = 0.58
@export_range(0.02, 0.30, 0.01) var step_floor_probe: float = 0.10

@export_category("Camera")
@export var mouse_sensitivity: float = 0.0025
@export var minimum_camera_angle: float = -60.0
@export var maximum_camera_angle: float = 35.0

@export_category("Interaction")
@export var interaction_range: float = 3.2
@export_range(0.2, 3.0, 0.05) var bite_cooldown: float = 0.68
@export_range(0.5, 20.0, 0.5) var bite_damage_scale: float = 8.0

@export_category("Creature Stats")
@export_range(0.0, 100.0, 0.1) var attack_power: float = 1.0
@export_range(0.0, 100.0, 0.1) var defense_rating: float = 1.0
@export_range(0.0, 100.0, 0.1) var diet_plant: float = 0.0
@export_range(0.0, 100.0, 0.1) var diet_meat: float = 0.0

@export_category("Survival")
@export_range(1.0, 1000.0, 1.0) var maximum_health: float = 100.0
@export_range(1.0, 1000.0, 1.0) var maximum_hunger: float = 100.0
@export_range(1.0, 1000.0, 1.0) var maximum_thirst: float = 100.0
@export_range(0.0, 100.0, 0.01) var hunger_loss_per_second: float = 0.2
@export_range(0.0, 100.0, 0.01) var thirst_loss_per_second: float = 0.3
@export_range(1.0, 100.0, 1.0) var water_drink_amount: float = 35.0
@export_range(0.0, 100.0, 0.1) var starvation_damage_per_second: float = 5.0
@export_range(0.0, 100.0, 0.1) var dehydration_damage_per_second: float = 7.0
@export_range(0.0, 30.0, 0.5) var respawn_delay: float = 2.0

var current_health: float = 100.0
var current_hunger: float = 100.0
var current_thirst: float = 100.0
var is_dead: bool = false
var is_swimming: bool = false
var recovery: Node

# Brief input windows keep jump timing independent of late frames.
const JUMP_BUFFER := 0.125
const LEDGE_GRACE := 0.085
var _jump_request := 0.0
var _ground_grace := 0.0
var _capture_click := false
var _starvation_damage_timer: float = 0.0
var _dehydration_damage_timer: float = 0.0
var _behavior: Node
var _bite_cooldown_timer: float = 0.0
var _message_label: Label
var _message_timer: float = 0.0
var _camera_rest_height: float = 0.0
var _camera_step_offset: float = 0.0
var _camera_rebase_length: float = -1.0
var _camera_rebase_until: int = -1
var _camera_origin_guard: Node

class OriginCameraGuard extends Node:
	var actor: Node
	func _physics_process(_delta: float) -> void:
		actor._apply_origin_camera_guard()
		if actor._camera_rebase_length < 0.0: set_physics_process(false)

@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var interaction_ray: RayCast3D = $CameraPivot/SpringArm3D/Camera3D/InteractionRay
@onready var health_label: Label = $HUD/StatusContainer/HealthLabel
@onready var health_bar: ProgressBar = $HUD/StatusContainer/HealthBar
@onready var hunger_label: Label = $HUD/StatusContainer/HungerLabel
@onready var hunger_bar: ProgressBar = $HUD/StatusContainer/HungerBar
@onready var thirst_label: Label = $HUD/StatusContainer/ThirstLabel
@onready var thirst_bar: ProgressBar = $HUD/StatusContainer/ThirstBar
@onready var hud: CanvasLayer = $HUD


func _ready() -> void:
	add_to_group(&"player")
	floor_snap_length = maximum_step_height + 0.12
	floor_max_angle = deg_to_rad(52.0)
	floor_stop_on_slope = true
	floor_constant_speed = true
	current_health = maximum_health
	current_hunger = maximum_hunger
	current_thirst = maximum_thirst
	spring_arm.add_excluded_object(get_rid())
	_camera_origin_guard = OriginCameraGuard.new()
	_camera_origin_guard.actor = self
	# Run after the native spring arm (priority 0), without moving its query
	# before the player's movement or changing its collision response.
	_camera_origin_guard.process_physics_priority = 1
	add_child(_camera_origin_guard)
	_camera_origin_guard.set_physics_process(false)
	_camera_rest_height = camera_pivot.position.y
	interaction_ray.add_exception(self)
	interaction_ray.target_position = Vector3(0.0, 0.0, -maxf(interaction_range, 0.1))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_initialize_hud()
	_create_message_label()
	_update_hud()
	_behavior = preload("res://creatures/behavior/player_behavior_controller.gd").new()
	_behavior.name = "BehaviorController"
	add_child(_behavior)
	recovery = preload("res://creatures/player/player_recovery.gd").new()
	recovery.name = "Recovery"
	add_child(recovery)


func _process(delta: float) -> void:
	# A successful physical step moves the capsule immediately. Let the view
	# catch up over a few frames without changing collision or input response.
	# A delayed render frame must not erase the smoothing in a single jump.
	# Normal 30/60/120 Hz following keeps its time-based decay.
	_camera_step_offset *= exp(-STEP_CAMERA_FOLLOW_RATE * clampf(delta, 0.0, STEP_CAMERA_MAX_FRAME_TIME))
	if absf(_camera_step_offset) < 0.002: _camera_step_offset = 0.0
	_apply_step_camera()
	_apply_origin_camera_guard()
	var recovering: bool = is_dead
	recovery.advance(delta)
	if recovering: return
	_bite_cooldown_timer = maxf(_bite_cooldown_timer - delta, 0.0)
	if not is_dead:
		_update_survival(delta)
	_update_message(delta)


func _unhandled_input(event: InputEvent) -> void:
	if is_dead: return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var previous_rotation: Vector3 = camera_pivot.rotation
		var settings := get_node_or_null("/root/DisplaySettings")
		var motion: Vector2 = event.screen_relative * mouse_sensitivity
		if settings != null and settings.has_method("camera_motion"):
			motion = settings.camera_motion(event.screen_relative, mouse_sensitivity)
		camera_pivot.rotation.x -= motion.y
		camera_pivot.rotation.y -= motion.x
		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x,
			deg_to_rad(minimum_camera_angle),
			deg_to_rad(maximum_camera_angle)
		)
		guidance_action.emit("look", camera_pivot.rotation.distance_to(previous_rotation))
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
				_capture_click = true
				get_viewport().gui_release_focus()
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _take_jump(grounded: bool, swimming: bool, pressed: bool, delta: float) -> bool:
	if swimming:
		_jump_request = 0.0
		_ground_grace = 0.0
		return false
	_jump_request = JUMP_BUFFER if pressed else maxf(0.0, _jump_request - delta)
	_ground_grace = LEDGE_GRACE if grounded else maxf(0.0, _ground_grace - delta)
	if _jump_request <= 0.0 or _ground_grace <= 0.0: return false
	_jump_request = 0.0
	_ground_grace = 0.0
	return true

func _physics_process(delta: float) -> void:
	Space.orient(self)
	if is_dead:
		velocity = Vector3.ZERO
		return
	var input_vector := Input.get_vector(
		"move_left",
		"move_right",
		"move_forward",
		"move_back"
	)
	var camera_forward := -camera_pivot.global_transform.basis.z
	camera_forward = camera_forward.slide(up_direction)
	camera_forward = camera_forward.normalized()
	var camera_right := camera_pivot.global_transform.basis.x
	camera_right = camera_right.slide(up_direction)
	camera_right = camera_right.normalized()
	var direction: Vector3 = camera_right * input_vector.x + camera_forward * -input_vector.y
	if direction.length_squared() > 0.0:
		direction = direction.normalized()
	var desired: Vector3 = direction * move_speed
	var tracking: bool = _behavior.expedition.enabled and Input.is_key_pressed(KEY_CTRL) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var sprint := not tracking and not direction.is_zero_approx() and not is_swimming and Input.is_key_pressed(KEY_SHIFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _behavior.expedition.enabled and (Input.is_physical_key_pressed(KEY_B) or Input.is_physical_key_pressed(KEY_V)):
		sprint = false
	desired *= _behavior.sprint_factor(delta, sprint)
	if _behavior.echo_game.tailwind > 0.0 and GameState.current_phase == 0 and not is_swimming:
		desired *= 1.12
	if _behavior.expedition.enabled:
		desired = _behavior.expedition.match_stride(desired,delta,tracking)
	desired = _prepare_surface_movement(desired, delta)
	velocity = desired + up_direction * velocity.dot(up_direction)

	var grounded_before_move: bool = is_on_floor()
	var position_before_move: Vector3 = global_position
	var jumped: bool = false
	var stepped: bool = false
	_update_water_movement(delta)
	var launch := _take_jump(grounded_before_move, is_swimming, Input.is_action_just_pressed("jump"), delta)
	if is_swimming:
		velocity = velocity.slide(up_direction) * 0.62 + up_direction * velocity.dot(up_direction)
	elif grounded_before_move or launch:
		velocity = velocity.slide(up_direction)
		if launch:
			velocity += up_direction * jump_velocity
			jumped = true
	else:
		velocity -= up_direction * fall_acceleration * delta

	# Clicking empty space to return to the camera must never also
	# interact with a nearby animal, pickup or food source.
	var just_captured := _capture_click
	_capture_click = false
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not just_captured:
		if Input.is_action_just_pressed("primary_action"):
			_try_primary_action()
		if Input.is_action_just_pressed("bite_action"):
			_try_bite_action()
	if velocity.dot(up_direction) <= 0.0 and not is_swimming and (grounded_before_move or _has_near_step_support()):
		stepped = _attempt_step_up(delta)
	move_and_slide()
	var traveled: Vector3 = global_position - position_before_move
	if input_vector.length_squared() > 0.0:
		guidance_action.emit("move", traveled.slide(up_direction).length())
	if jumped and traveled.dot(up_direction) > 0.001 and velocity.dot(up_direction) > 0.0:
		guidance_action.emit("jump", 1.0)
	if is_on_floor() and not is_swimming:
		apply_floor_snap()
	if (grounded_before_move or stepped) and not jumped and not is_swimming:
		var rise: float = (global_position - position_before_move).dot(up_direction)
		# Ignore slopes, falls, jumps and origin shifts. This only counters a
		# short grounded height correction while the player moved horizontally.
		if (stepped or is_on_floor()) and absf(rise) > 0.08 and absf(rise) <= maximum_step_height + step_floor_probe + 0.03 and traveled.slide(up_direction).length() > 0.005:
			_camera_step_offset = clampf(_camera_step_offset - rise, -maximum_step_height * 2.0, maximum_step_height * 2.0)
			_apply_step_camera()
func _apply_origin_camera_guard() -> void:
	if _camera_rebase_until < Engine.get_physics_frames():
		_camera_rebase_length = -1.0
		return
	# Rebased collision transforms can settle one physics tick after the view.
	# Keep the previous clearance during a false outward spring-arm result;
	# a closer collision still retracts immediately, and look input stays live.
	if _camera_rebase_length >= 0.0:
		var view: Camera3D = spring_arm.get_node("Camera3D")
		view.position.z = minf(view.position.z, _camera_rebase_length)

func _apply_step_camera() -> void:
	camera_pivot.position.y = _camera_rest_height + _camera_step_offset

func _reset_step_camera() -> void:
	_jump_request = 0.0
	_ground_grace = 0.0
	_capture_click = false
	_camera_step_offset = 0.0
	_apply_step_camera()


func _prepare_surface_movement(desired: Vector3, delta: float) -> Vector3:
	return desired if Space.ground_ready(self, global_position + desired * delta * 2.0) else Vector3.ZERO


func _update_water_movement(delta: float) -> void:
	var surface: Dictionary = Space.environment(self, global_position)
	var water: float = surface.water_level
	var depth: float = water - float(surface.height)
	var immersion: float = water - float(surface.altitude)
	is_swimming = depth > 1.1 and immersion > (0.15 if is_swimming else 0.45)
	floor_snap_length = 0.0 if is_swimming else maximum_step_height + 0.12
	if not is_swimming:
		return
	# Damped buoyancy works at elevated lakes as well as sea level. Keep normal
	# collision so shore steps, rocks and buildings still block the creature.
	var vertical: float = velocity.dot(up_direction)
	var acceleration: float = clampf((immersion - 0.65) * 12.0 - vertical * 5.0, -fall_acceleration, fall_acceleration)
	vertical = clampf(vertical + acceleration * delta, -3.5, 3.5)
	if Input.is_action_just_pressed("jump"):
		vertical = 3.5
	velocity = velocity.slide(up_direction) + up_direction * vertical


func _attempt_step_up(delta: float) -> bool:
	return Space.step(self, velocity.slide(up_direction) * delta, maximum_step_height, step_floor_probe)


func _has_near_step_support() -> bool:
	# A grazing wall contact can clear CharacterBody's floor flag even while
	# the capsule stands on the tread. Verify the same physical floor before
	# allowing the unchanged step sweeps; a fall or airborne jump has no support.
	var reach: float = safe_margin + 0.02
	var hit: Dictionary = Space.floor_hit(self, global_position, reach, reach)
	return not hit.is_empty() and hit.normal.dot(up_direction) >= cos(floor_max_angle)


func _update_survival(delta: float) -> void:
	var hunger_rate := hunger_loss_per_second
	if ProgressionService.creature_talent("creature.exploration.forager"):
		hunger_rate *= 2.0 - get_behavior_multiplier("hunger_saving")
	current_hunger = maxf(current_hunger - hunger_rate * delta, 0.0)
	var thirst_rate := thirst_loss_per_second
	if GameState.current_phase == 0 and ProgressionService.creature_talent("creature.exploration.reserve"):
		thirst_rate *= 2.0 - get_behavior_multiplier("thirst_saving")
	current_thirst = maxf(current_thirst - thirst_rate * delta, 0.0)
	if current_hunger <= 0.0:
		_starvation_damage_timer += delta
		while _starvation_damage_timer >= STARVATION_DAMAGE_INTERVAL:
			_starvation_damage_timer -= STARVATION_DAMAGE_INTERVAL
			receive_damage(starvation_damage_per_second * STARVATION_DAMAGE_INTERVAL)
			if is_dead:
				return
	else:
		_starvation_damage_timer = 0.0
	if current_thirst <= 0.0:
		_dehydration_damage_timer += delta
		while _dehydration_damage_timer >= DEHYDRATION_DAMAGE_INTERVAL:
			_dehydration_damage_timer -= DEHYDRATION_DAMAGE_INTERVAL
			receive_damage(dehydration_damage_per_second * DEHYDRATION_DAMAGE_INTERVAL)
			if is_dead:
				return
	else:
		_dehydration_damage_timer = 0.0
	_update_hud()

func surface_origin_shifted(shift: Vector3) -> void:
	var view: Camera3D = spring_arm.get_node("Camera3D")
	_camera_rebase_length = view.position.z if _camera_rebase_length < 0.0 else minf(_camera_rebase_length, view.position.z)
	_camera_rebase_until = Engine.get_physics_frames() + 1
	_camera_origin_guard.set_physics_process(true)
	var animator := get_node_or_null("AdaptiveLocomotionAnimator")
	if animator != null and animator.has_method("surface_origin_shifted"):
		animator.surface_origin_shifted(shift)


func _try_primary_action() -> void:
	if is_swimming:
		_try_drink_water()
		return
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		return
	var collision_point: Vector3 = interaction_ray.get_collision_point()
	if not reachable_drink_source(collision_point).is_empty():
		_try_drink_water(collision_point)
		return
	if global_position.distance_to(collision_point) > interaction_range:
		return
	if Space.environment(self, collision_point).water:
		_try_drink_water(collision_point)
		return
	var collider: Object = interaction_ray.get_collider()
	if collider != null and collider.has_method("interact"):
		collider.call("interact", self)


func _try_bite_action() -> void:
	if _bite_cooldown_timer > 0.0:
		return
	if not can_perform_action(&"bite"):
		show_gameplay_message(tr("ENCOUNTER_NO_BITE"))
		return
	interaction_ray.force_raycast_update()
	if not interaction_ray.is_colliding():
		show_gameplay_message(tr("ENCOUNTER_RANGE"), 1.2)
		return
	var collision_point: Vector3 = interaction_ray.get_collision_point()
	if global_position.distance_to(collision_point) > interaction_range:
		show_gameplay_message(tr("ENCOUNTER_RANGE"), 1.2)
		return
	var collider := interaction_ray.get_collider() as Node
	if collider == null or not collider.has_method("receive_creature_attack"):
		show_gameplay_message(tr("ENCOUNTER_INVALID"), 1.2)
		return
	_bite_cooldown_timer = bite_cooldown
	var damage: float = clampf(attack_power * bite_damage_scale, 2.0, 80.0)
	recovery.end_protection()
	collider.call("receive_creature_attack", damage, self)
	creature_attacked.emit(collider, damage)


func _try_drink_water(point: Vector3 = Vector3.INF) -> void:
	var on_sphere: bool = Space.adapter(self) != null
	if on_sphere:
		if not point.is_finite(): point = global_position
		if reachable_drink_source(point).is_empty():
			show_gameplay_message(tr("DRINK_NEEDS_FRESHWATER"))
			return
	if not can_perform_action(&"drink"):
		show_gameplay_message(tr("DRINK_UNAVAILABLE"))
		return
	if current_thirst >= maximum_thirst - 0.01:
		show_gameplay_message(tr("DRINK_ALREADY_FULL"))
		return
	var before: float = current_thirst
	restore_thirst(water_drink_amount)
	if on_sphere and current_thirst > before:
		freshwater_drank.emit(point)
	show_gameplay_message(tr("DRINK_SUCCESS"))
	guidance_action.emit("drink", 1.0)


func reachable_drink_source(point: Vector3) -> Dictionary:
	if Space.adapter(self) == null:
		return {"point": point} if global_position.distance_to(point) <= interaction_range and Space.environment(self, point).water else {}
	var water: Node = get_tree().current_scene.get_node_or_null("Water")
	if water == null:
		return {}
	var source: Dictionary = water.freshwater_at(point)
	if source.is_empty() or global_position.distance_to(source.point) > interaction_range:
		return {}
	return source if Space.ground_ready(self, source.point) else {}


func can_perform_action(action: StringName) -> bool:
	return not is_dead and GameState.has_ability(action)


func get_behavior_multiplier(effect_id: String) -> float:
	return float(ProgressionService.get_behavior_effect(effect_id, GameState.current_phase).get("value", 1.0))


func get_bite_damage() -> float:
	# Body attack remains the raw source; purchased effects are never baked into it.
	return clampf(attack_power * bite_damage_scale, 2.0, 80.0) * get_behavior_multiplier("attack_efficiency")


func wildlife_protected() -> bool:
	return recovery != null and (recovery.wildlife_grace > 0.0 or recovery.protected())


func receive_wildlife_bite(damage: float, attacker: Node3D) -> void:
	if wildlife_protected(): return
	var before := current_health
	receive_damage(_behavior.guarded_damage(damage) * (2.0 - get_behavior_multiplier("bite_resistance")))
	if current_health < before and not is_dead: _behavior.struck_by(attacker)


func receive_damage(damage: float) -> void:
	# The village prototype owns civilian group control. Creature-phase combat
	# cannot kill only the former player while its companions are untargetable.
	var tribe := get_tree().get_first_node_in_group(&"tribe_controller")
	if tribe != null and tribe.is_active():
		return
	if is_dead or damage <= 0.0 or get_tree().paused or recovery.protected():
		return
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and flow.loading: return
	var mitigation: float = 1.0 + maxf(defense_rating, 0.0) * 0.12
	var effective_damage: float = maxf(damage / mitigation, damage * 0.25)
	current_health = maxf(current_health - effective_damage, 0.0)
	_update_hud()
	if current_health <= 0.0:
		_die()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_health = minf(current_health + amount, maximum_health)
	_update_hud()


func restore_hunger(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	var previous: float = current_hunger
	current_hunger = minf(current_hunger + amount, maximum_hunger)
	_starvation_damage_timer = 0.0
	_update_hud()
	if current_hunger > previous:
		guidance_action.emit("eat", 1.0)


func restore_thirst(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_thirst = minf(current_thirst + amount, maximum_thirst)
	_dehydration_damage_timer = 0.0
	_update_hud()


func consume_food(food_type: String, base_nutrition: float) -> bool:
	if is_dead or base_nutrition <= 0.0:
		return false
	var affinity: float = get_diet_affinity(food_type)
	if affinity <= 0.05:
		show_gameplay_message(tr("MEAL_UNSUITABLE"))
		return false
	if current_hunger >= maximum_hunger - 0.01:
		show_gameplay_message(tr("MEAL_FULL"))
		return false
	var efficiency: float = clampf(0.35 + affinity * 0.25, 0.35, 1.25)
	var nutrition: float = minf(base_nutrition * efficiency, maximum_hunger - current_hunger)
	restore_hunger(nutrition)
	if affinity >= 2.0:
		heal(base_nutrition * 0.04)
	show_gameplay_message(
		tr("MEAL_NUTRITION") % roundi(nutrition)
	)
	return true


func get_diet_affinity(food_type: String) -> float:
	match food_type:
		"plant": return maxf(diet_plant, 0.0)
		"meat": return maxf(diet_meat, 0.0)
		_: return 0.0


func get_health_ratio() -> float:
	return current_health / maxf(maximum_health, 0.001)


func get_hunger_ratio() -> float:
	return current_hunger / maxf(maximum_hunger, 0.001)


func get_thirst_ratio() -> float:
	return current_thirst / maxf(maximum_thirst, 0.001)


func show_gameplay_message(text: String, duration: float = 3.0) -> void:
	if _message_label == null:
		return
	_message_label.text = text
	_message_label.visible = true
	_message_timer = maxf(duration, 0.2)
	_place_gameplay_message()
	gameplay_message.emit(text)


func export_runtime_state() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"yaw": rotation.y,
		"camera_yaw": camera_pivot.rotation.y,
		"camera_pitch": camera_pivot.rotation.x,
		"health_ratio": get_health_ratio(),
		"hunger_ratio": get_hunger_ratio(),
		"thirst_ratio": get_thirst_ratio(),
		"behavior_runtime": get_node("BehaviorController").export_state(),
	}


func import_runtime_state(data: Dictionary) -> void:
	recovery.wildlife_grace = 0.0
	recovery.reset()
	_reset_step_camera()
	_starvation_damage_timer = 0.0
	_dehydration_damage_timer = 0.0
	_bite_cooldown_timer = 0.0
	is_swimming = false
	_message_label.hide()
	var position_value: Variant = data.get("position", [])
	if position_value is Array and position_value.size() >= 3:
		global_position = Vector3(
			float(position_value[0]),
			float(position_value[1]),
			float(position_value[2])
		)
	rotation.y = float(data.get("yaw", rotation.y))
	camera_pivot.rotation.y = float(data.get("camera_yaw", camera_pivot.rotation.y))
	camera_pivot.rotation.x = clampf(
		float(data.get("camera_pitch", camera_pivot.rotation.x)),
		deg_to_rad(minimum_camera_angle),
		deg_to_rad(maximum_camera_angle)
	)
	current_health = maximum_health * clampf(float(data.get("health_ratio", 1.0)), 0.0, 1.0)
	current_hunger = maximum_hunger * clampf(float(data.get("hunger_ratio", 1.0)), 0.0, 1.0)
	current_thirst = maximum_thirst * clampf(float(data.get("thirst_ratio", 1.0)), 0.0, 1.0)
	velocity = Vector3.ZERO
	is_dead = false
	get_node("BehaviorController").import_state(data.get("behavior_runtime", {}))
	_update_hud()
	if current_health <= 0.0: _die()


func _die() -> void:
	if is_dead:
		return
	is_dead = true
	_reset_step_camera()
	current_health = 0.0
	velocity = Vector3.ZERO
	_update_hud()
	_message_label.hide()
	recovery.begin()
	died.emit()


func _finish_recovery() -> void:
	_reset_step_camera()
	velocity = Vector3.ZERO
	current_health = maximum_health
	current_hunger = maximum_hunger
	current_thirst = maximum_thirst
	_starvation_damage_timer = 0.0
	_dehydration_damage_timer = 0.0
	is_dead = false
	is_swimming = false
	floor_snap_length = maximum_step_height + 0.12
	_bite_cooldown_timer = 0.0
	_update_hud()
	respawned.emit()
	var save_service := get_node_or_null("/root/SaveGameService")
	if save_service != null and save_service.has_method("schedule_autosave"):
		save_service.schedule_autosave(0.1)


func _initialize_hud() -> void:
	health_bar.min_value = 0.0
	health_bar.max_value = maximum_health
	hunger_bar.min_value = 0.0
	hunger_bar.max_value = maximum_hunger
	thirst_bar.min_value = 0.0
	thirst_bar.max_value = maximum_thirst
	health_bar.show_percentage = false
	hunger_bar.show_percentage = false
	thirst_bar.show_percentage = false


func _update_hud() -> void:
	if health_bar == null:
		return
	health_bar.max_value = maximum_health
	health_bar.value = current_health
	hunger_bar.max_value = maximum_hunger
	hunger_bar.value = current_hunger
	thirst_bar.max_value = maximum_thirst
	thirst_bar.value = current_thirst
	health_label.text = "Health: %d / %d" % [roundi(current_health), roundi(maximum_health)]
	hunger_label.text = "Hunger: %d / %d" % [roundi(current_hunger), roundi(maximum_hunger)]
	thirst_label.text = "Thirst: %d / %d" % [roundi(current_thirst), roundi(maximum_thirst)]


func _create_message_label() -> void:
	_message_label = Label.new()
	_message_label.name = "GameplayMessage"
	_message_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_message_label.offset_left = -320.0
	_message_label.offset_top = MESSAGE_BOTTOM - MESSAGE_HEIGHT
	_message_label.offset_right = 320.0
	_message_label.offset_bottom = MESSAGE_BOTTOM
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message_label.add_theme_font_size_override("font_size", 18)
	_message_label.add_theme_color_override("font_color", Color(0.84, 0.95, 0.91, 1.0))
	_message_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_message_label.add_theme_constant_override("shadow_offset_x", 2)
	_message_label.add_theme_constant_override("shadow_offset_y", 2)
	_message_label.add_theme_stylebox_override("normal", HudLayout.surface(10, 6))
	_message_label.visible = false
	hud.add_child(_message_label)


func _place_gameplay_message() -> void:
	var bottom := MESSAGE_BOTTOM
	var card := hud.get_node_or_null("BehaviorActions") as Control
	if is_instance_valid(card) and card.is_visible_in_tree() and card.size.y > 0.0:
		# Both controls use the same canvas. Keep transient feedback clear of
		# the encounter controls, even when the card grows at larger UI scales.
		var bounds := HudLayout.physical_rect(card)
		bottom = minf(bottom, (bounds.position.y - HudLayout.GAP - HudLayout.screen_size(card).y) * HudLayout.canvas_scale(card))
	if not is_equal_approx(_message_label.offset_bottom, bottom):
		_message_label.offset_top = bottom - MESSAGE_HEIGHT
		_message_label.offset_bottom = bottom


func _update_message(delta: float) -> void:
	if _message_label == null or not _message_label.visible:
		return
	_message_timer -= delta
	if _message_timer <= 0.0:
		_message_label.visible = false
	else:
		_place_gameplay_message()
