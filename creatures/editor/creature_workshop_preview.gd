extends "res://creatures/runtime/creature_runtime_preview.gd"
## Full builds still use the same surface, articulation and placement as play.
## During a gesture only the edited transforms and (for body edits) skin move.

var _last_input: Dictionary = {}
var _last_skin: ArrayMesh
var transient := false


func _body_mesh() -> ArrayMesh:
	# A rotation, selection, name or attachment edit doesn't change a single
	# skin voxel. Keep one exact surface locally, out of the wildlife cache.
	var data := SculptSurface.capture_skin(blueprint)
	if _last_skin == null or _last_input != data:
		_last_input = data
		_last_skin = SculptSurface.Voxels.materialize(SculptSurface.skin_data(data))
	return _last_skin


func rebuild() -> void:
	transient = false
	super.rebuild()
	# The canvas draws constant-size handles. Keep the 3D nodes for picking.
	if show_spine_handles:
		for handle in find_children("SpineHandleV4_*", "StaticBody3D", true, false):
			handle.get_node("Handle").hide()


func reshape_in_place() -> bool:
	if not show_spine_handles or show_body_attachments or motion_mode != "edit":
		return false
	var body := get_node_or_null("BodyV4")
	if body == null: return false
	var data := SculptSurface.capture_skin(blueprint)
	data.drag_preview = true
	body.get_node("SculptedSkin").mesh = SculptSurface.Voxels.materialize(SculptSurface.skin_data(data))
	for i in SpineProfile.SEGMENT_COUNT:
		var handle := body.get_node("SpineHandleV4_%d" % i)
		var section := SculptSurface.section(blueprint, data.segments[i].t)
		handle.position = section.center + Vector3.UP * (section.radius.y + 0.13)
	for i in blueprint.parts.size():
		if not transform_in_place(i): return false
	transient = true
	return true


func joint_in_place(index: int) -> bool:
	if motion_mode != "edit" or index < 0 or index >= blueprint.parts.size(): return false
	var part: Dictionary = blueprint.parts[index]
	var shape := Blueprint.get_part_shape(part)
	# Keep every sole on the current stage until the exact rebuild on release.
	var ground: float = get_meta("ground_y", INF) if part.category == "legs" else INF
	var count := 0
	for node in get_children():
		if node.get_meta("creature_part_index", -1) != index: continue
		if not node.has_meta("sculpt_limb_rig") or node.get_meta("creature_part_uid") != part.uid: return false
		var side: float = node.get_meta("creature_part_side")
		var ankle := Blueprint.JointProfile.rest_vector(part.part_id, shape, side)
		var pose := Blueprint.JointProfile.layout(ankle, part.part_id, part.joint, side)
		LimbRig.preview_shape(node.get_meta("sculpt_limb_rig"), pose.knee, pose.ankle, ground)
		count += 1
	if count == 0: return false
	transient = true
	return true


func transform_in_place(index: int) -> bool:
	if motion_mode != "edit" or index < 0 or index >= blueprint.parts.size(): return false
	var part: Dictionary = blueprint.parts[index]
	var point := Blueprint._as_vector3(part.position)
	var paired: bool = bool(part.get("mirrored", false)) and absf(point.x) >= 0.005 and not part.get("center_locked", false)
	var angles := Blueprint._as_vector3(part.get("rotation", Vector3.ZERO))
	var count := 0
	for node in get_children():
		if node.get_meta("creature_part_index", -1) != index: continue
		if node.get_meta("creature_part_uid") != part.uid: return false
		var side: float = node.get_meta("creature_part_side")
		node.position = Vector3(absf(point.x) * side, point.y, point.z) if paired else point
		node.rotation_degrees = angles * Vector3(1, side, side)
		node.scale = Vector3.ONE * float(part.get("scale", 1.0))
		if part.category == "legs" and node.has_meta("sculpt_limb_rig") and has_meta("ground_y"):
			var rig: Dictionary = node.get_meta("sculpt_limb_rig")
			var contact: Vector3 = node.transform * rig.rest_ankle
			contact.y = get_meta("ground_y")
			var yaw_change: float = node.rotation.y - rig.base_rotation.y
			var facing := global_basis * Basis(Vector3.UP, yaw_change)
			LimbRig.plant(rig, to_global(contact), global_basis.y, facing)
		count += 1
	# Switching between one and two sides requires a real scene rebuild.
	if count != (2 if paired else 1): return false
	transient = true
	return true
