extends "res://creatures/runtime/adaptive_locomotion_animator.gd"

const Reach = preload("res://creatures/runtime/creature_reach.gd")
const Pickup = preload("res://creatures/runtime/berry_pickup.gd")
var _pickup: Pickup

@export_category("Attack Animation")
@export_range(0.08, 0.60, 0.01) var bite_duration: float = 0.42
@export_range(0.02, 0.60, 0.01) var bite_lunge_distance: float = 0.32
@export_range(0.0, 25.0, 1.0) var bite_body_pitch_degrees: float = 11.0
@export_range(0.0, 0.20, 0.01) var bite_body_drop: float = 0.055

var _gesture := ""
var _remaining := 0.0
var _duration := 0.0
var _focus: WeakRef
var _bend := 0.0
var _shift := Vector3.ZERO


func trigger_bite(target: Node3D = null) -> void:
	trigger_gesture("bite", target)


func trigger_gesture(action: String, target: Node3D = null) -> void:
	if _gesture == "bite" and _remaining > 0.0 and action != "bite": return
	if _pickup != null: _pickup.cancel()
	_duration = {"bite": maxf(0.40, bite_duration), "eat": 0.95, "greet": 0.78, "bow": 1.0, "cheer": 1.15}[action]
	_remaining = _duration
	_gesture = action
	_focus = weakref(target) if is_instance_valid(target) else null
	if is_instance_valid(_preview):
		if action == "eat" and is_instance_valid(target):
			if _pickup == null: _pickup = Pickup.new()
			_pickup.start(_preview, _part_roots, target)
		_preview.play_part_action("ear_perk" if action in ["greet", "bow", "cheer"] else action, _duration)


func _clear_binding() -> void:
	if _pickup != null: _pickup.cancel()
	super._clear_binding()


func _bind_runtime_visual() -> void:
	if _pickup != null: _pickup.cancel()
	super._bind_runtime_visual()


func _animate_non_leg_parts() -> void:
	super._animate_non_leg_parts()
	if _gesture.is_empty(): return
	var t := 1.0 - _remaining / _duration
	if _gesture == "eat" and _pickup != null:
		_pickup.apply(t)
	elif _gesture in ["greet", "cheer", "bow"]:
		var ranks := Vector2i.ZERO
		for part in _part_roots:
			if is_instance_valid(part) and part.get_meta("creature_part_category") == "arms":
				var row := 0 if float(part.get_meta("creature_part_side", 1.0)) < 0.0 else 1
				Reach.gesture(part, _gesture, t, ranks[row])
				ranks[row] += 1


# Compose each gesture with the complete skin and its sockets before planting
# feet. Remove the preceding frame's additive transform before locomotion.
func _animate_body(delta: float) -> void:
	_preview.position -= _shift
	_preview.rotation.x -= _bend
	_shift = Vector3.ZERO
	_bend = 0.0
	super._animate_body(delta)
	if _remaining <= 0.0: return
	_remaining = maxf(0.0, _remaining - delta)
	var t := 1.0 - _remaining / _duration
	var envelope := pow(sin(t * PI), 2.0)
	var visual := _preview.get_parent_node_3d()
	var target: Node3D = _focus.get_ref() if _focus != null else null
	if is_instance_valid(target) and target.is_inside_tree() and not target.is_queued_for_deletion() and _movement_blend < 0.2:
		var local := _player.global_basis.inverse() * (target.global_position - _player.global_position)
		if local.length_squared() < 49.0 and Vector2(local.x, local.z).length() > 0.1:
			visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-local.x, -local.z), 1.0 - exp(-10.0 * delta))
	match _gesture:
		"bite":
			var snap := smoothstep(0.12, 0.46, t) * (1.0 - smoothstep(0.49, 1.0, t))
			_shift = Vector3(0, -bite_body_drop * envelope, -bite_lunge_distance * snap)
			_bend = deg_to_rad(bite_body_pitch_degrees) * (0.48 * envelope - snap)
		"eat":
			var chew := sin(t * TAU * 3.0)
			_bend = (-0.23 + 0.055 * chew) * envelope
			_shift = Vector3(0, -0.10, -0.12) * envelope
		"bow":
			var dip := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.54, 1.0, t))
			_bend = -0.31 * dip
			_shift = Vector3(0, -0.13, -0.12) * dip
		"cheer":
			var bounce := sin(t * TAU * 2.0)
			_bend = (0.13 - 0.15 * bounce) * envelope
			_shift = Vector3(0.09 * sin(t * TAU), 0.09 * bounce, 0.0) * envelope
		"greet":
			_bend = -0.22 * sin(t * TAU) * envelope
			_shift.y = (-0.07 * sin(t * TAU) + 0.045) * envelope
	_preview.position += _shift
	_preview.rotation.x += _bend
	if _remaining <= 0.0:
		if _pickup != null: _pickup.cancel()
		_gesture = ""
		_focus = null
