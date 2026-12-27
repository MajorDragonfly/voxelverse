extends "res://creatures/editor/creature_preview_v4.gd"
class_name CreatureRuntimePreview

const RUNTIME_VOXEL_TARGET_SIZE: float = 0.16
const RUNTIME_VOXEL_OVERLAP_XY: float = 1.04
const RUNTIME_VOXEL_OVERLAP_Z: float = 1.10
const InstanceBuffer = preload("res://core/multimesh_buffer.gd")
const SculptSurface = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Anatomy = preload("res://creatures/editor/creature_anatomy.gd")
const Motion = preload("res://creatures/runtime/creature_sculpt_motion.gd")
const PartGeometry = preload("res://creatures/editor/creature_part_geometry.gd")
const LimbRig = preload("res://creatures/runtime/creature_limb_rig.gd")
const BodyContract = preload("res://creatures/runtime/creature_body_contract.gd")
const BodyGuides = preload("res://creatures/runtime/creature_body_attachment_guides.gd")
const PartArticulation = preload("res://creatures/runtime/creature_part_articulation.gd")

# Kept for compatibility: true selects the editable, cubic surface; false
# selects the original independently batched slice renderer.
var sculpted_surface: bool = true
var motion_mode: String = "edit"
var motion_speed_scale: float = 1.0
var show_center_axis: bool = false
var editing_terminal: bool = false
var show_body_attachments: bool = false
var body_attachment_errors: Array[String] = []
var _motion := Motion.new()
var _motion_time: float = 0.0
var _locomotion_speed_ratio: float = -1.0
var _articulation := PartArticulation.new()

# Runtime-only batching preserves body-slice and attachment roots. Leg meshes
# remain individual because the adaptive animator reparents them into knee rigs.
var batch_runtime_boxes: bool = true
var build_part_pickers: bool = true
var _pending_boxes: Dictionary = {}
var _render_design: Dictionary = {}
var juvenile: bool = false
static var _shared_box: BoxMesh
static var _shared_box_material: StandardMaterial3D
# A species can have several individuals and can re-enter the streamed area.
# The sculpted body is immutable after creation; cache only a few exact designs.
const SKIN_CACHE_LIMIT: int = 8
static var _skin_cache: Array[Dictionary] = []


static func cached_skin(design: Dictionary) -> ArrayMesh:
	for index in range(_skin_cache.size()):
		if _skin_cache[index].design == design:
			var entry: Dictionary = _skin_cache.pop_at(index)
			_skin_cache.append(entry)
			return entry.mesh
	return null


static func _species_skin(design: Dictionary) -> ArrayMesh:
	var cached := cached_skin(design)
	if cached != null: return cached
	return remember_skin(design, SculptSurface.build_skin(design))


static func remember_skin(design: Dictionary, mesh: ArrayMesh) -> ArrayMesh:
	_skin_cache.append({"design": design.duplicate(true), "mesh": mesh})
	if _skin_cache.size() > SKIN_CACHE_LIMIT: _skin_cache.pop_front()
	return mesh


func _prepare_render_design() -> void:
	_render_design = SculptSurface.WildForm.model(blueprint) if sculpted_surface else blueprint
	if juvenile and _render_design.has("_wild_coat"):
		# Change root scales only. Retain the shared skin and prepared meshes.
		for part: Dictionary in _render_design.parts:
			match part.category:
				"horns": part.scale *= 0.24
				"ears": part.scale *= 1.14
				"eyes": part.scale *= 1.09


func rebuild() -> void:
	if not Blueprint.Contract.version_error(blueprint, "creature").is_empty(): return
	_articulation.unbind()
	_motion.unbind()
	_pending_boxes.clear()
	_prepare_render_design()
	super.rebuild()
	_finish_render_design()


func _finish_render_design() -> void:
	for parent: Node3D in _pending_boxes:
		var boxes: Array = _pending_boxes[parent]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		if _shared_box == null:
			_shared_box = BoxMesh.new()
			_shared_box.size = Vector3.ONE
		mm.mesh = _shared_box
		mm.instance_count = boxes.size()
		var bounds: AABB
		var transforms: Array[Transform3D] = []
		var colors: Array[Color] = []
		for index in range(boxes.size()):
			var box: Dictionary = boxes[index]
			var transform := Transform3D(Basis.from_scale(box["size"]), box["position"])
			transforms.append(transform)
			colors.append(box["color"])
			var box_bounds: AABB = transform * _shared_box.get_aabb()
			bounds = box_bounds if index == 0 else bounds.merge(box_bounds)
		mm.custom_aabb = bounds
		mm.buffer = InstanceBuffer.pack(transforms, colors)
		var node := MultiMeshInstance3D.new()
		node.name = "RuntimeVoxelBatch"
		# Retain the immutable CPU pose for scans. Reading back the uploaded
		# MultiMesh buffer on first inspection stalls the render thread.
		node.set_meta("scan_pose", transforms)
		node.multimesh = mm
		if _shared_box_material == null:
			_shared_box_material = StandardMaterial3D.new()
			_shared_box_material.vertex_color_use_as_albedo = true
			_shared_box_material.vertex_color_is_srgb = true
			_shared_box_material.roughness = 1.0
			_shared_box_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		node.material_override = _shared_box_material
		parent.add_child(node)
	_pending_boxes.clear()
	_rebuild_body_sockets()
	_articulation.bind(self)
	if motion_mode != "edit":
		_motion.bind(self)
	set_process(motion_mode != "edit")


func _rebuild_body_sockets() -> void:
	body_attachment_errors.clear()
	var skin: MeshInstance3D = get_node_or_null("BodyV4/SculptedSkin")
	if skin == null:
		return
	var resolved: Dictionary = BodyContract.resolve(_render_design, skin.mesh)
	body_attachment_errors.assign(resolved["errors"])
	var mounts := Node3D.new()
	mounts.name = "BodyAttachments"
	mounts.set_meta("editor_guide", true)
	skin.get_parent().add_child(mounts)
	for id in resolved["sockets"]:
		var marker := Marker3D.new()
		marker.name = id.replace(".", "_")
		marker.transform = resolved["sockets"][id]
		mounts.add_child(marker)
		if show_body_attachments:
			BodyGuides.install(marker, id, Blueprint.get_body_scale(blueprint), BodyGuides.Shapes.Rider.read(blueprint))


func body_socket(id: String) -> Dictionary:
	# Resolve a fixed ID; arbitrary NodePaths and stale markers are not accepted.
	if id not in BodyContract.Data.IDS:
		return {}
	var marker: Node3D = get_node_or_null("BodyV4/BodyAttachments/" + id.replace(".", "_"))
	if marker == null or not marker.is_inside_tree():
		return {}
	return {"id": id, "schema": BodyContract.SCHEMA, "body_transform": marker.transform,
		"world_transform": marker.global_transform}


func set_motion(mode: String) -> void:
	var next: String = mode if mode in ["edit", "idle", "walk", "run"] else "edit"
	if next == motion_mode:
		return
	if motion_mode != "edit" and next != "edit":
		motion_mode = next
		set_process(true)
		return
	_motion.unbind()
	_motion.expression_pose = {}
	motion_mode = next
	_motion_time = 0.0
	_articulation.reset()
	if motion_mode != "edit":
		_motion.bind(self)
	set_process(motion_mode != "edit")


func set_expression_pose(pose: Dictionary) -> void:
	# Editors/player avatars opt out unless a live animal explicitly supplies it.
	_motion.expression_pose = pose if motion_mode != "edit" else {}


func _process(delta: float) -> void:
	var step: float = delta * maxf(motion_speed_scale, 0.0)
	if not is_finite(step) or step <= 0.0: return
	_motion_time += step
	if motion_mode != "edit":
		_motion.advance(motion_mode, _motion_time, step, _locomotion_speed_ratio)
	_articulation.ambient_ear = _motion.expression_pose.get("ear", 0.0)
	_articulation.set_ambient_mouth(float(_motion.expression_pose.get("mouth_open", 0.0)))
	_articulation.advance(step, _motion_time if motion_mode == "idle" else -1.0)
	if motion_mode == "edit" and not _articulation.is_active(): set_process(false)


func play_part_action(action: String, duration: float = -1.0) -> bool:
	var accepted: bool = _articulation.play(action, duration)
	if accepted: set_process(true)
	return accepted


func set_articulation_pose(mouth: float, grip: float) -> void:
	_articulation.set_pose(mouth, grip)


func set_hand_hold(socket: Node3D, amount: float) -> void:
	_articulation.set_hold(socket, amount)


func reset_part_actions() -> void:
	_articulation.reset()
	set_process(motion_mode != "edit")


func resting_muzzle() -> Vector3:
	return _motion._spine.rest_muzzle if _motion._spine != null else Vector3.INF


# Read the rendered paw or lip, not the capsule centre. Cosmetic feedback
# never feeds back into the food, drinking or tracking records.
func wildlife_contact() -> Dictionary:
	var pose := _motion.expression_pose
	var spine := _motion._spine
	if spine == null: return {}
	if pose.has("scatter") and _motion.land_speed < 0.12:
		for leg in _motion._legs:
			if leg.get("fore_side",0) == pose.paw_side and is_instance_valid(leg.get("foot")):
				return {"at":leg.foot.global_position, "side":0.0}
	if pose.has("spray") and is_instance_valid(spine._mouth):
		return {"at":spine._mouth.to_global(spine._lip), "side":pose.spray}
	return {}


func set_locomotion_speed(speed: float, reference_speed: float) -> void:
	_motion.land_speed = maxf(0.0, speed)
	_locomotion_speed_ratio = clampf(speed / maxf(reference_speed, 0.1), 0.0, 1.0)


func _body_mesh() -> ArrayMesh:
	return _species_skin(blueprint)


func _create_body() -> void:
	if not sculpted_surface:
		super._create_body()
		return
	var root := Node3D.new()
	root.name = "BodyV4"
	add_child(root)
	var skin := MeshInstance3D.new()
	skin.name = "SculptedSkin"
	skin.mesh = _body_mesh()
	skin.material_override = SculptSurface.material(Color.WHITE, true, _render_design)
	root.add_child(skin)
	if show_center_axis:
		_create_center_axis(root)
	if show_spine_handles:
		for index in range(SpineProfile.SEGMENT_COUNT):
			var segment: Dictionary = SpineProfile.get_segment(blueprint, index)
			var section: Dictionary = SculptSurface.section(blueprint, float(segment["t"]))
			var handle := StaticBody3D.new()
			handle.name = "SpineHandleV4_%d" % index
			handle.set_meta("creature_spine_index", index)
			handle.collision_layer = HANDLE_COLLISION_LAYER
			handle.collision_mask = 0
			handle.position = section["center"] + Vector3.UP * (section["radius"].y + 0.13)
			root.add_child(handle)
			var color := Color("fff1bd") if index == selected_body_segment else Color("8ae3ce")
			var cube := MeshInstance3D.new()
			cube.name = "Handle"
			var box := BoxMesh.new()
			box.size = Vector3.ONE * 0.13
			cube.mesh = box
			cube.material_override = SculptSurface.material(color)
			cube.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cube.material_override.no_depth_test = true
			handle.add_child(cube)
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3.ONE * 0.20
			collision.shape = shape
			handle.add_child(collision)


func _create_all_parts() -> void:
	if not sculpted_surface:
		super._create_all_parts()
		return
	Anatomy.ensure_anchors(_render_design, true)
	Anatomy.rebind_all_parts(_render_design)
	var parts: Array = _render_design.get("parts", [])
	for index in range(parts.size()):
		if parts[index] is Dictionary:
			# Anchor positions already include spine width, height and length.
			# V4's extra display transform applied those factors a second time.
			_create_part_instance(parts[index], index)
	var body: MeshInstance3D = get_node("BodyV4/SculptedSkin")
	LimbRig.level_legs(self, body.mesh.get_aabb().position.y)
	if not build_part_pickers: return
	for child in get_children():
		if child is Node3D and child.has_meta("creature_part_index"):
			var box: AABB = LimbRig.bounds(child)
			_setup_part_root_collider(child, [{"position": box.get_center(), "size": box.size}], 1.0)


func _create_part_instance(placement: Dictionary, part_index: int) -> void:
	var data: Dictionary = placement.duplicate(true)
	var point: Vector3 = Blueprint._as_vector3(data.get("position", Vector3.ZERO))
	if sculpted_surface and (bool(data.get("center_locked", false)) or absf(point.x) < 0.005):
		data["mirrored"] = false
		if bool(data.get("center_locked", false)):
			point.x = 0.0
			data["position"] = point
	super._create_part_instance(data, part_index)


func _create_single_part_side(placement: Dictionary, definition: Dictionary, category: String, index: int, side: float, point: Vector3, angles: Vector3, size: float, selected: bool) -> void:
	if not sculpted_surface:
		super._create_single_part_side(placement, definition, category, index, side, point, angles, size, selected)
		return
	var root := Node3D.new()
	root.name = "%s_%s_%d" % [category, str(placement.get("uid", "part")), int(side)]
	root.position = point
	# Reflection across X changes yaw and roll signs, including asymmetric
	# fingers, side spikes and antler branches inside the mirrored root.
	root.rotation_degrees = angles * Vector3(1, side, side)
	root.scale = Vector3.ONE * size
	root.set_meta("creature_part_index", index)
	root.set_meta("creature_part_category", category)
	root.set_meta("creature_part_side", side)
	root.set_meta("creature_part_id", str(definition["id"]))
	root.set_meta("creature_part_uid", str(placement.get("uid", "")))
	add_child(root)
	PartGeometry.build(root, definition, placement, _render_design, true)
	if selected:
		var target: Node3D = root
		if editing_terminal and root.has_meta("sculpt_limb_rig"):
			target = root.get_meta("sculpt_limb_rig")["socket"]
		_create_selection_marker(target)
		for axis in range(3):
			var end := Vector3.ZERO
			end[axis] = 0.42 / maxf(size, 0.25)
			var line: MeshInstance3D = SculptSurface.bone(target, "LocalAxis%d" % axis, Vector3.ZERO, end, 0.012 / maxf(size, 0.25), [Color("ef7d79"), Color("aee4aa"), Color("83beef")][axis])
			line.set_meta("editor_guide", true)
			line.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			line.material_override.no_depth_test = true
			line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func center_socket(index: int) -> Dictionary:
	var t: float = lerpf(0.04, 0.96, float(index) / 6.0)
	var cross: Dictionary = SculptSurface.section(blueprint, t)
	var skin: MeshInstance3D = get_node("BodyV4/SculptedSkin")
	var origin: Vector3 = cross["center"] + Vector3.UP * (cross["radius"].y + 0.25)
	var hit: Dictionary = SculptSurface.Voxels.raycast(skin.mesh, origin, Vector3.DOWN)
	if hit.is_empty():
		return {"position": origin - Vector3.UP * 0.25, "t": t, "center": true}
	hit["t"] = t
	hit["center"] = true
	return hit


func _create_center_axis(parent: Node3D) -> void:
	var axis := Node3D.new()
	axis.name = "CenterAxis"
	axis.set_meta("editor_guide", true)
	parent.add_child(axis)
	var previous := Vector3.ZERO
	for index in range(7):
		var point: Vector3 = center_socket(index)["position"] + Vector3.UP * 0.025
		var dot: MeshInstance3D = SculptSurface.ellipsoid(axis, "CenterSocket%d" % index, point, Vector3.ONE * 0.075, Color("f4d98e"))
		dot.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dot.material_override.no_depth_test = true
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if index > 0:
			var line: MeshInstance3D = SculptSurface.bone(axis, "CenterLine%d" % index, previous, point, 0.014, Color("f4d98e"))
			line.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			line.material_override.no_depth_test = true
			line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		previous = point


func _create_detail_box(parent: Node3D, box_name: String, local_position: Vector3,
	box_size: Vector3, box_color: Color, is_highlighted: bool) -> void:
	if sculpted_surface:
		SculptSurface.make_part_piece(parent, box_name, local_position, box_size, box_color, blueprint)
	else:
		super._create_detail_box(parent, box_name, local_position, box_size, box_color, is_highlighted)


func _get_part_color(color: Color, is_selected: bool) -> Color:
	return color if sculpted_surface else super._get_part_color(color, is_selected)


func _create_selection_marker(part_root: Node3D) -> void:
	if not sculpted_surface:
		super._create_selection_marker(part_root)
		return
	var marker := MeshInstance3D.new()
	marker.name = "SelectionRing"
	marker.set_meta("editor_guide", true)
	var frame: Dictionary = {}
	for x in range(-5, 5):
		for z in range(-5, 5):
			if x in [-5, 4] or z in [-5, 4]:
				frame[Vector3i(x, 0, z)] = Color.WHITE
	marker.mesh = SculptSurface.Voxels.from_cells(frame, 0.035)
	marker.material_override = SculptSurface.material(Color("9affd9"))
	marker.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override.no_depth_test = true
	part_root.add_child(marker)


func _clear_preview() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


func _create_box(parent: Node3D, box_name: String, local_position: Vector3,
	box_size: Vector3, box_color: Color, is_highlighted: bool) -> MeshInstance3D:
	if not batch_runtime_boxes or is_highlighted or str(parent.get_meta("creature_part_category", "")) == "legs":
		return super._create_box(parent, box_name, local_position, box_size, box_color, is_highlighted)
	if not _pending_boxes.has(parent):
		_pending_boxes[parent] = []
	_pending_boxes[parent].append({"position": local_position, "size": box_size, "color": box_color})
	# The inherited body/attachment builders do not retain individual box nodes.
	return null


func _create_seamless_body_slice(
	slice_root: Node3D,
	segment_index: int,
	z_position: float,
	width: float,
	height: float,
	segment_length: float,
	base_color: Color
) -> void:
	var columns_x: int = clampi(
		ceili(width / RUNTIME_VOXEL_TARGET_SIZE),
		5,
		14
	)
	var rows_y: int = clampi(
		ceili(height / RUNTIME_VOXEL_TARGET_SIZE),
		4,
		12
	)
	var cell_width: float = width / float(columns_x)
	var cell_height: float = height / float(rows_y)
	var voxel_size := Vector3(
		cell_width * RUNTIME_VOXEL_OVERLAP_XY,
		cell_height * RUNTIME_VOXEL_OVERLAP_XY,
		segment_length * RUNTIME_VOXEL_OVERLAP_Z
	)

	for y_index in range(rows_y):
		for x_index in range(columns_x):
			var normalized_x: float = (
				(float(x_index) + 0.5)
				/ float(columns_x)
				* 2.0
				- 1.0
			)
			var normalized_y: float = (
				(float(y_index) + 0.5)
				/ float(rows_y)
				* 2.0
				- 1.0
			)
			var ellipse_distance: float = (
				normalized_x * normalized_x
				+ normalized_y * normalized_y
			)

			if ellipse_distance > 1.04:
				continue

			var x_position: float = (
				-float(columns_x) * 0.5
				+ float(x_index)
				+ 0.5
			) * cell_width
			var y_position: float = (
				-float(rows_y) * 0.5
				+ float(y_index)
				+ 0.5
			) * cell_height
			var color_index: int = (
				segment_index
				+ x_index * 2
				+ y_index * 3
			) % 5
			var color_variation: float = float(color_index) * 0.012
			var voxel_color: Color = base_color

			if color_index % 2 == 0:
				voxel_color = base_color.lightened(color_variation)
			else:
				voxel_color = base_color.darkened(
					color_variation * 0.55
				)

			_create_box(
				slice_root,
				"RuntimeBodyVoxel_%02d_%02d_%02d" % [
					segment_index,
					x_index,
					y_index,
				],
				Vector3(x_position, y_position, z_position),
				voxel_size,
				voxel_color,
				false
			)
