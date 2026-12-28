extends RefCounted
## Shared two-segment posing for the workshop, wildlife and terrain animator.
const Surface = preload("res://creatures/editor/creature_sculpt_surface.gd")


static func bounds(node: Node3D, transform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var result := AABB()
	var initialized: bool = false
	for child in node.get_children():
		if not (child is Node3D) or child is CollisionObject3D or child.get_meta("editor_guide", false):
			continue
		var local: Transform3D = transform * child.transform
		var box := AABB()
		if child is MeshInstance3D and child.mesh != null:
			box = local * child.mesh.get_aabb()
		else:
			box = bounds(child, local)
		if box.has_volume():
			result = result.merge(box) if initialized else box
			initialized = true
	return result


static func configure(root: Node3D, upper: MeshInstance3D, lower: MeshInstance3D, knee: Node3D, joint: MeshInstance3D, socket: Node3D, width: float, end_rotation: Vector3) -> void:
	var ankle: Vector3 = knee.position + socket.position
	# Keep the sole level while the hip can be rotated freely. End-piece
	# rotation remains independent and is included in its contact height.
	var foot_basis: Basis = Basis.from_euler(Vector3(0, root.rotation.y, 0)) * Basis.from_euler(end_rotation)
	socket.basis = root.basis.inverse() * foot_basis.scaled(Vector3.ONE * root.scale.x)
	var sole: AABB = bounds(socket, Transform3D(root.basis * socket.basis, Vector3.ZERO))
	var offset: float = sole.position.y
	var foot := Marker3D.new()
	foot.name = "RuntimeFootContact"
	foot.position = (root.basis * socket.basis).inverse() * Vector3(sole.get_center().x, offset, sole.get_center().z)
	socket.add_child(foot)
	var record: Dictionary = {"root": root, "upper": upper, "lower": lower, "knee": knee, "joint": joint, "socket": socket, "foot": foot,
		"base_rotation": root.rotation, "base_position": root.position, "knee_base_rotation": Vector3.ZERO,
		"rest_ankle": ankle, "rest_ankle_preview": root.transform * ankle, "sole_offset": offset,
		"foot_basis": foot_basis, "width": width, "sculpt_rig": true}
	record["authored_upper_length"] = maxf(knee.position.length(), 0.025)
	record["authored_lower_length"] = maxf(ankle.distance_to(knee.position), 0.025)
	record["authored_sole_y"] = record.rest_ankle_preview.y + offset
	var axis: Vector3 = ankle.normalized()
	var pole: Vector3 = knee.position - axis * knee.position.dot(axis)
	if pole.length_squared() < 0.000001:
		pole = Vector3.FORWARD if str(root.get_meta("creature_part_id", "")) in ["legs_sprinter", "legs_hoof"] else Vector3.BACK
	record["pole"] = pole.normalized()
	root.set_meta("sculpt_limb_rig", record)
	remesh(record, ankle)
	if str(root.get_meta("creature_part_category", "")) == "arms":
		# Rotating this pivot carries both the lower mesh and the entire
		# hand socket. A straight elbow still has an authored bend plane.
		var hinge := Vector3(record.pole).cross(axis)
		record["hinge"] = hinge.normalized() if hinge.length_squared() > 0.000001 else Vector3.RIGHT
		record["rest_flex"] = knee.position.angle_to(socket.position)
		if str(socket.get_meta("geometry_id", "")).begins_with("hands_"):
			var hand := bounds(socket)
			if hand.has_volume():
				record["wrist_rest"] = socket.basis
				record["grasp"] = Vector3(hand.get_center().x, hand.position.y * 0.72, hand.get_center().z)


static func reset_wrist(rig: Dictionary) -> void:
	if rig.erase("aimed"):
		rig.socket.basis = rig.wrist_rest


static func swing_arm(root: Node3D, phase: float, movement: float, run: float, time: float) -> float:
	var side: float = root.get_meta("creature_part_side", 1.0)
	var cycle := phase + (PI if side < 0.0 else 0.0)
	# Shoulder counterbalances the supporting foot. The forearm follows
	# slightly later. Always sample from rest so scrubbing cannot drift.
	var shoulder := -cos(cycle - 0.24) * lerpf(0.30, 0.53, run) * movement
	var rig: Dictionary = root.get_meta("sculpt_limb_rig")
	reset_wrist(rig)
	var rest: float = rig.rest_flex
	var wave := -cos(cycle - 0.65)
	var idle := deg_to_rad(1.6) * sin(time * 2.0 + 0.28 * side)
	var flex := deg_to_rad(lerpf(6.0, 20.0, run) + lerpf(13.0, 21.0, run) * wave)
	var change := clampf(lerpf(idle, flex, movement), -rest, maxf(0.0, deg_to_rad(142.0) - rest))
	rig.knee.quaternion = Quaternion(rig.hinge, change)
	return shoulder


static func remesh(record: Dictionary, ankle: Vector3) -> void:
	var knee: Node3D = record["knee"]
	var root: Node3D = record["root"]
	var upper_length: float = record["authored_upper_length"]
	var lower_length: float = record["authored_lower_length"]
	# Authored collinear segments must stay straight in edit mode. The
	# soft reach margin is only needed for moving terrain contacts.
	var stretch := 1.0
	if record.get("custom_reach", 0.0) > 0.05 and ankle.length() > 0.05:
		# A shorter pair still meets the common ground. Scale both segments
		# together so the chosen angle survives the initial ground fit.
		stretch = ankle.length() / record.custom_reach
	elif ankle.length() > upper_length + lower_length + 0.00001 or ankle.length() < absf(upper_length - lower_length):
		stretch = _reach_scale(ankle.length(), upper_length, lower_length)
	upper_length *= stretch
	lower_length *= stretch
	knee.position = _knee_point(ankle, upper_length, lower_length, record["pole"])
	var width: float = record["width"]
	var upper: MeshInstance3D = record["upper"]
	var lower: MeshInstance3D = record["lower"]
	upper.mesh = Surface.Voxels.primitive(Vector3(width, upper_length + width, width), "capsule")
	lower.mesh = Surface.Voxels.primitive(Vector3(width * 0.82, lower_length + width * 0.82, width * 0.82), "capsule")
	record["upper_length"] = upper_length
	record["lower_length"] = lower_length
	record["rest_ankle"] = ankle
	var slack := 1.0 - ankle.length() / (upper_length + lower_length)
	record["soft_reach"] = lerpf(0.009, 0.105, smoothstep(0.0, 0.075, slack))
	record["rest_ankle_preview"] = root.transform * ankle
	_set_bone(upper, Vector3.ZERO, knee.position, 1.0)
	_set_bone(lower, Vector3.ZERO, ankle - knee.position, 1.0)
	record["joint"].position = knee.position
	record["socket"].position = ankle - knee.position
	record["rest_contact_preview"] = root.transform * (ankle + record["socket"].basis * record["foot"].position)


# While dragging, transform the existing meshes. Rebuild exact voxel caps
# and ground all pairs together only when the editor commits the gesture.
static func preview_shape(record: Dictionary, pivot: Vector3, end: Vector3, ground: float) -> void:
	if is_finite(ground) and end.length() > 0.05:
		var root: Node3D = record.root
		var point := root.transform * end
		if not is_equal_approx(point.y + record.sole_offset, ground):
			point.y = ground - record.sole_offset
			var fitted := root.transform.affine_inverse() * point
			var stretch := fitted.length() / end.length()
			var pole := pivot.slide(end.normalized())
			pivot = _knee_point(fitted, pivot.length() * stretch, (end - pivot).length() * stretch, pole)
			end = fitted
	record.knee.position = pivot
	record.joint.position = pivot
	record.socket.position = end - pivot
	_set_bone(record.upper, Vector3.ZERO, pivot, maxf(0.001, pivot.length() / record.upper_length))
	_set_bone(record.lower, Vector3.ZERO, end - pivot, maxf(0.001, (end - pivot).length() / record.lower_length))


static func level_legs(preview: Node3D, body_bottom: float) -> float:
	var legs: Array[Dictionary] = []
	var ground: float = body_bottom - 0.08
	for child in preview.get_children():
		if child is Node3D and child.has_meta("sculpt_limb_rig") and str(child.get_meta("creature_part_category", "")) == "legs":
			var record: Dictionary = child.get_meta("sculpt_limb_rig")
			legs.append(record)
			ground = minf(ground, record["rest_ankle_preview"].y + float(record["sole_offset"]))
	for record in legs:
		var root: Node3D = record["root"]
		var point: Vector3 = record["rest_ankle_preview"]
		point.y = ground - float(record["sole_offset"])
		remesh(record, root.transform.affine_inverse() * point)
	preview.set_meta("ground_y", ground)
	return ground


static func pose(record: Dictionary, ankle_world: Vector3, dynamic := false) -> void:
	var root: Node3D = record["root"]
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var preview: Node3D = root.get_parent() as Node3D
	if preview == null:
		return
	var ankle: Vector3 = root.to_local(ankle_world)
	var distance: float = maxf(ankle.length(), 0.001)
	var first: float = record["upper_length"]
	var second: float = record["lower_length"]
	# Small reach changes (breathing, terrain) preserve the contact rather
	# than lifting an entire leg. Large authoring changes rebuild the mesh.
	var stretch: float = 1.0 if not dynamic and ankle.is_equal_approx(record.rest_ankle) else _reach_scale(distance, first, second)
	if dynamic:
		# The exact two-link solution has an infinite derivative at full
		# extension. Begin a small, smooth stretch before the knee locks.
		# Keep the endpoint exact and the authored rest lengths immutable.
		var excess := distance / (first + second) - 1.0
		var margin: float = record.soft_reach
		if excess > -margin:
			var u := excess + margin
			stretch = 1.0 + u * u / (u + margin)
	first *= stretch
	second *= stretch
	var knee_position: Vector3 = _knee_point(ankle, first, second, record["pole"])
	var knee: Node3D = record["knee"]
	knee.position = knee_position
	knee.rotation = Vector3.ZERO
	_set_bone(record["upper"], Vector3.ZERO, knee_position, stretch)
	_set_bone(record["lower"], Vector3.ZERO, ankle - knee_position, stretch)
	record["joint"].position = knee_position
	var socket: Node3D = record["socket"]
	socket.position = ankle - knee_position
	socket.basis = root.global_basis.inverse() * preview.global_basis * record["foot_basis"] * Basis.from_scale(Vector3.ONE * root.scale.x)


static func plant(record: Dictionary, contact_world: Vector3, normal_world: Vector3, frame_basis: Basis, roll := 0.0, forward := Vector3.FORWARD, dynamic := false) -> void:
	var root: Node3D = record["root"]
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	var up: Vector3 = frame_basis.y.normalized()
	var normal: Vector3 = normal_world.normalized()
	if normal.length_squared() < 0.1:
		normal = up
	var alignment := Basis(Quaternion(up, normal))
	if not is_zero_approx(roll):
		var axle := (frame_basis * forward).cross(up).normalized()
		if not axle.is_zero_approx(): alignment *= Basis(axle, roll)
	var end_basis: Basis = alignment * frame_basis * record["foot_basis"] * Basis.from_scale(Vector3.ONE * root.scale.x)
	var foot: Node3D = record["foot"]
	pose(record, contact_world - end_basis * foot.position, dynamic)
	var socket: Node3D = record["socket"]
	socket.basis = socket.get_parent_node_3d().global_basis.inverse() * end_basis


static func _reach_scale(distance: float, first: float, second: float) -> float:
	var scale: float = maxf(1.0, distance / maxf(first + second - 0.001, 0.001))
	if distance < absf(first - second) + 0.001:
		scale = maxf(0.001, distance / (absf(first - second) + 0.001))
	return scale


static func _knee_point(ankle: Vector3, first: float, second: float, pole: Vector3) -> Vector3:
	var distance: float = maxf(ankle.length(), 0.001)
	var axis: Vector3 = ankle / distance
	var bend: Vector3 = pole - axis * pole.dot(axis)
	if bend.length_squared() < 0.000001:
		bend = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP)
	var along: float = clampf((first * first - second * second + distance * distance) / (2.0 * distance), -first, first)
	return axis * along + bend.normalized() * sqrt(maxf(0.0, first * first - along * along))


static func _set_bone(mesh: MeshInstance3D, start: Vector3, end: Vector3, stretch: float) -> void:
	mesh.position = (start + end) * 0.5
	mesh.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	mesh.scale = Vector3(1, stretch, 1)
