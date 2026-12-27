extends RefCounted
## Body-relative goals for articulated hands. No blueprint indices, physics
## writes or changes to the lengths of the arm segments.
const MAX_FLEX := 142.0 * PI / 180.0


static func hand(node: Node3D) -> Dictionary:
	if not is_instance_valid(node) or not node.has_meta("sculpt_limb_rig"): return {}
	var arm: Dictionary = node.get_meta("sculpt_limb_rig")
	return arm if arm.has("grasp") else {}


static func position(arm: Dictionary) -> Vector3:
	return arm.socket.to_global(arm.grasp)


static func radius(arm: Dictionary) -> float:
	return (arm.upper_length + arm.lower_length + arm.grasp.length()) * arm.root.scale.x


# Distance outside the reachable interval in preview units. Bending the
# elbow has a limit too, e.g. for a very short forearm on a long upper arm.
static func miss(arm: Dictionary, point: Vector3) -> float:
	var a: float = arm.upper_length
	var b: float = arm.lower_length
	var d: float = arm.root.position.distance_to(point) / arm.root.scale.x - arm.grasp.length()
	var nearest := sqrt(a * a + b * b + 2.0 * a * b * cos(MAX_FLEX))
	return absf(d - clampf(d, nearest, a + b)) * arm.root.scale.x


# Work in the preview frame so even a tilted, non-uniformly scaled world
# parent cannot distort the hinge triangle. Rotate the actual authored
# elbow, then aim the bent chain and the hand's contact point separately.
static func aim(arm: Dictionary, point: Vector3, weight: float) -> void:
	if weight <= 0.0 or not point.is_finite(): return
	var root: Node3D = arm.root
	var elbow: Node3D = arm.knee
	var wrist: Node3D = arm.socket
	var ray := point - root.position
	var direction := ray.normalized() if not ray.is_zero_approx() else Vector3.FORWARD
	var a: float = arm.upper_length
	var b: float = arm.lower_length
	var d := maxf(0.0, ray.length() / root.scale.x - arm.grasp.length())
	var flex := acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), cos(MAX_FLEX), 1.0))
	var bend := Quaternion(arm.hinge, flex - arm.rest_flex)
	var axis := (elbow.position + bend * wrist.position).normalized()
	var rest := Quaternion.from_euler(arm.base_rotation)
	var side: float = root.get_meta("creature_part_side", 1.0)
	# Transport the rest plane through a forward guide. This keeps the
	# elbow on its own side as the goal sweeps past the zenith.
	var guide := Vector3(0.44 * side, -0.15, -1.0).normalized()
	var turn := Quaternion(guide, direction)
	var shoulder := turn * Quaternion(rest * axis, guide) * rest
	var palm: Quaternion = rest * arm.wrist_rest.get_rotation_quaternion()
	var grip_axis: Vector3 = palm * arm.grasp.normalized()
	var hand_in_body := turn * Quaternion(grip_axis, guide) * palm
	var hand_local := (shoulder * bend).inverse() * hand_in_body
	root.quaternion = root.quaternion.slerp(shoulder.normalized(), weight)
	elbow.quaternion = elbow.quaternion.slerp(bend, weight)
	wrist.quaternion = wrist.quaternion.slerp(hand_local.normalized(), weight)
	arm.aimed = true


# One motion curve for any number of hands. Normalized offsets are measured
# from each shoulder, with a delay between successive arm pairs.
static func gesture(node: Node3D, action: String, t: float, rank: int) -> void:
	var arm := hand(node)
	if arm.is_empty(): return
	var side: float = node.get_meta("creature_part_side", 1.0)
	var beat := TAU * t - minf(rank, 4) * 0.38
	var weight := smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.68, 1.0, t))
	var offset: Vector3
	match action:
		"greet":
			var wave := sin(beat * 2.0)
			offset = Vector3(side * (0.46 + 0.24 * wave), 0.36 + 0.13 * cos(beat * 2.0), -0.44)
			if side < 0.0: offset = Vector3(-0.25, -0.35, -0.60)
		"cheer":
			var accent := sin(2.0 * beat) * side
			offset = Vector3(side * (0.55 + 0.16 * cos(2.0 * beat)), 0.43 + 0.32 * accent, -0.30)
		"bow":
			offset = Vector3(side * 0.32, -0.30, -0.70)
		_: return
	# Separate successive pairs in silhouette as well as in time. Later
	# shoulders sweep outward below the leading pair rather than through it.
	if rank % 2:
		offset.x = side * (0.74 + 0.12 * sin(beat * 2.0))
		offset.y = -0.29 + 0.23 * cos(beat * 2.0)
		offset.z *= 0.58
	aim(arm, node.position + offset * radius(arm), weight)
