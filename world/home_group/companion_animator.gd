extends "res://creatures/runtime/adaptive_locomotion_animator.gd"
## One gait and one set of feet. The preview stays in manual mode while the
## shared expression sockets are posed between the gait and ground contact.
const ExpressionPose = preload("res://creatures/runtime/creature_expression_pose.gd")
const Eyes = preload("res://creatures/runtime/creature_eye_expression.gd")
var _eyes := Eyes.new()
var _parts: Array[Dictionary] = []
var _pose: Dictionary = {}
var _lift := 0.0
var _pitch := 0.0

func _bind_runtime_visual() -> void:
	super._bind_runtime_visual()
	_parts.clear()
	_lift = 0.0
	_pitch = 0.0
	if not is_instance_valid(_preview): return
	_eyes.bind(_preview)
	for root in _part_roots:
		if root.get_meta("creature_part_category") != "legs":
			_parts.append({"node": root, "position": root.position, "rotation": root.rotation})

func set_expression_pose(pose: Dictionary) -> void:
	_pose = pose

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player) or not _player.visible or not _player.is_physics_processing(): return
	var dt: float = get_node("/root/GameState").simulation_delta(delta)
	if dt > 0.0: super._physics_process(dt)

func _meal_delta(delta: float) -> float:
	# The companion already passed simulation time to the base animator.
	return delta

func _animate_body(delta: float) -> void:
	# Remove the previous additive offset before the gait interpolates.
	_preview.position.y -= _lift
	_preview.rotation.x -= _pitch
	super._animate_body(delta)

func _animate_non_leg_parts() -> void:
	super._animate_non_leg_parts()
	var y := _preview.position.y
	var pitch := _preview.rotation.x
	var pose := _pose
	if _player.response != "":
		pose = _pose.duplicate()
		_greeting(pose, _player.response_progress())
	ExpressionPose.apply(_preview, _parts, pose)
	_eyes.apply(pose)
	_lift = _preview.position.y - y
	_pitch = _preview.rotation.x - pitch

func _greeting(pose: Dictionary, t: float) -> void:
	var guard: bool = _player.personality == "guardian"
	var reunion: bool = _player.response == "reunion"
	var weight := sin(PI * t)
	var beat := weight * sin(TAU * t * (1.0 if guard else 2.0))
	var still := 1.0 - 0.78 * _movement_blend
	# The guardian gives one deliberate nod. The scout pricks up its ears
	# and rocks twice, with a much faster tail on seeing the player again.
	var dip := smoothstep(0.10, 0.36, t) * (1.0 - smoothstep(0.46, 0.90, t))
	var pitch := (-0.25 * dip + 0.13 * weight) if guard else 0.17 * beat
	pose.body_pitch = (pitch + (0.0 if reunion else 0.15 * weight)) * still
	pose.body_drop = (0.11 * dip if guard else 0.075 * beat) * still
	pose.head_pitch = pitch + 0.14 * weight
	pose.head_roll = -0.07 * weight if guard else 0.23 * beat
	pose.tail_pitch = -0.44 * weight
	pose.tail_yaw = float(pose.get("tail_yaw", 0.0)) + beat * (0.55 if reunion else 0.32)
	pose.gesture = "bow" if guard else "greet"
	pose.gesture_phase = t
	pose.arm_pitch = -weight * (0.22 if guard else 0.48)
	for part in _parts:
		var node: Node3D = part.node
		if is_instance_valid(node) and node.get_meta("creature_part_category") == "ears":
			node.rotation.z += float(node.get_meta("creature_part_side", 1.0)) * (0.32 * beat - 0.24 * weight)
