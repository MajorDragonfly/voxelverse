extends CharacterBody3D
## Own-species nest resident. Deliberately separate from streamed wild animals
## and the social encounter ledger; it never grants points or recruits wildlife.

const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Animator = preload("res://creatures/runtime/adaptive_locomotion_animator.gd")
const State = preload("res://world/home_group/home_group_state.gd")
const Space = preload("res://world/surface/gameplay_space.gd")

var controller: Node
var member_id: String
var move_speed: float = 5.4
var maximum_health: float = 100.0
var current_health: float = 100.0
var is_dead: bool = false
var _visual: Node3D
var _label: Label3D
var name_height: float = 1.55
var personality := ""
const STATUS_TEXT := {
	"waiting": "Wartet", "at_home": "Am Heimatplatz", "near_player": "Bei dir",
	"following": "Folgt dir", "returning": "Kehrt heim",
	"blocked": "Weg blockiert", "unloaded": "Außerhalb der geladenen Umgebung",
}
var status: String = "Wartet"
var status_code: String = "waiting"
var _turn_sign: float = 1.0

func setup(owner_node: Node, member: Dictionary, blueprint: Dictionary, index: int) -> void:
	controller = owner_node
	member_id = str(member["id"])
	global_position = Space.resolve(self, member["position"])
	_turn_sign = -1.0 if index % 2 == 0 else 1.0
	name = "HomeCompanion%d" % index
	collision_layer = 0
	collision_mask = 1 | 2
	floor_snap_length = 0.65
	floor_max_angle = deg_to_rad(45.0)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.35
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.shape = shape
	collider.position.y = 0.68
	add_child(collider)
	_visual = Node3D.new()
	_visual.name = "CreatureRuntimeVisual"
	add_child(_visual)
	var preview := Preview.new()
	preview.name = "BlueprintCreatureVisual"
	preview.position.y = 0.65
	preview.scale = Vector3.ONE * 0.68 * build_scale()
	_visual.add_child(preview)
	preview.set_editor_state(blueprint.duplicate(true), -1, -1, false)
	_ground_preview(preview)
	var bounds := preload("res://creatures/runtime/creature_limb_rig.gd").bounds(preview)
	preview.set_meta(&"face_extent", maxf(0.0, -bounds.position.z))
	name_height = maxf(1.0, preview.position.y + bounds.end.y * preview.scale.y + 0.18)
	_disable_collisions(preview)
	var animator := _make_animator()
	animator.name = "AdaptiveLocomotionAnimator"
	add_child(animator)
	_label = Label3D.new()
	_label.text = str(member["name"])
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_label.position.y = 2.0
	# The tribe HUD projects names at a constant, readable pixel size.
	_label.visible = not controller.has_signal(&"order_resolved")
	_label.font_size = 28
	_label.pixel_size = 0.007
	_label.modulate = Color(0.98, 0.87, 0.57)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_label)
	Space.track(self, member_id)

func _make_animator() -> Node:
	return Animator.new()

func build_scale() -> float:
	match personality:
		"guardian": return 1.06
		"scout": return 0.94
	return 1.0

func _ground_preview(preview: Node3D) -> void:
	# Match CreatureRuntimeVisual, including after individual size changes.
	if preview.has_meta("ground_y"):
		preview.position.y = -float(preview.get_meta("ground_y")) * preview.scale.y + 0.015

func _disable_collisions(node: Node) -> void:
	if node is CollisionObject3D:
		node.collision_layer = 0
		node.collision_mask = 0
	for child in node.get_children():
		_disable_collisions(child)

var _stride := 0.0

func _physics_process(delta: float) -> void:
	if not is_instance_valid(controller) or not controller.is_active():
		return
	Space.orient(self)
	var member: Dictionary = controller.member_record(member_id)
	if member.is_empty():
		return
	var player: Node3D = controller.player
	if player == null or player.global_position.distance_to(global_position) > 90.0 or not controller.has_ground(global_position):
		visible = false
		_stride = 0.0
		velocity = Vector3.ZERO
		_set_status("unloaded")
		return
	visible = true
	var target: Vector3 = global_position
	var order: String = str(member["order"])
	if order == "follow":
		target = controller.follow_target(_turn_sign < 0.0)
	elif order == "home":
		target = Space.offset(self, controller.home_position(), Vector3(_turn_sign * 2.3, 0.0, 2.3))
	var behavior: Dictionary = _activity(delta, member, target)
	target = behavior.target
	var activity_speed: float = float(behavior.get("speed", move_speed))
	var offset: Vector3 = target - global_position
	offset = offset.slide(up_direction)
	var direction := Vector3.ZERO
	_set_status(behavior.idle)
	if behavior.move and offset.length() > float(behavior.get("stop_distance", 1.1)):
		direction = offset.normalized()
		_set_status(behavior.moving)
		# Small local avoidance, not global pathfinding. Never cross unknown floor,
		# a steep drop or deep water; waiting is preferable to teleporting a member.
		var chosen := Vector3.ZERO
		for angle in [0.0, _turn_sign * 0.65, -_turn_sign * 0.65, _turn_sign * 1.1]:
			var candidate: Vector3 = direction.rotated(up_direction, angle)
			if controller.safe_step(self, candidate):
				chosen = candidate
				break
		direction = chosen
		if direction == Vector3.ZERO:
			_set_status("blocked")
	if not status_code.begins_with("play_") and status_code not in ["defending", "assisting", "retreating"]:
		var left := offset.length() - float(behavior.get("stop_distance", 1.1))
		activity_speed *= lerpf(0.28, 1.0, smoothstep(0.0, 0.95, left))
	_stride = preload("res://creatures/ai/wildlife_steering.gd").stride(_stride, activity_speed, -_visual.global_basis.z, direction, delta, status_code in ["defending", "assisting", "retreating", "following"])
	activity_speed = _stride
	velocity = direction * activity_speed + up_direction * (-0.5 if is_on_floor() else maxf(-12.0, velocity.dot(up_direction) - 20.0 * delta))
	if is_on_floor() and direction != Vector3.ZERO:
		_step_up(direction * activity_speed * delta)
	move_and_slide()
	if is_on_floor():
		apply_floor_snap()
	if direction != Vector3.ZERO:
		var local_direction: Vector3 = global_basis.inverse() * direction
		_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-local_direction.x, -local_direction.z), minf(delta * 7.0, 1.0))
	controller.record_position(member_id, global_position)

func _activity(_delta: float, member: Dictionary, target: Vector3) -> Dictionary:
	var order: String = member.order
	return {"target": target, "move": order != "wait",
		"idle": "waiting" if order == "wait" else "at_home" if order == "home" else "near_player",
		"moving": "following" if order == "follow" else "returning"}

func _step_up(motion: Vector3) -> void:
	Space.step(self, motion, 0.55, 0.15)

func surface_origin_shifted(shift: Vector3) -> void:
	get_node("AdaptiveLocomotionAnimator").surface_origin_shifted(shift)

func _set_status(code: String) -> void:
	status_code = code
	status = STATUS_TEXT[code]
