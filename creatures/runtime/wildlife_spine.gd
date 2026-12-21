extends RefCounted
## A short flexible neck and rib cage for the continuous voxel skin. Only
## an individual material and attachment frames move. Ground contact is
## solved afterwards by the same leg rig as on an unbent creature.
const SkinShader = preload("res://creatures/runtime/wildlife_spine.gdshader")
var _skin: MeshInstance3D
var _material: ShaderMaterial
var _original: StandardMaterial3D
var _margin := 0.0
var _span := 1.0
var _clearance := 0.0
var _bend := 0.0
var _mouth: Node3D
var _lip := Vector3.ZERO
var rest_muzzle := Vector3.INF
var _pivot := Vector3.ZERO
var _chest := Transform3D.IDENTITY
var _neck := Transform3D.IDENTITY

func bind(preview: Node3D, parts: Array[Dictionary]) -> void:
	_skin = preview.get_node("BodyV4/SculptedSkin")
	_original = _skin.material_override
	var bounds := _skin.mesh.get_aabb()
	_span = maxf(0.1, bounds.size.z)
	_clearance = maxf(0.0, bounds.position.y - float(preview.get_meta("ground_y")))
	_bend = minf(0.60, atan2(_clearance, _span * 0.46))
	_pivot = Vector3(0.0, bounds.get_center().y, -_span * 0.09)
	_material = ShaderMaterial.new()
	_material.shader = SkinShader
	_material.set_shader_parameter("span", _span)
	if _original.albedo_texture != null:
		_material.set_shader_parameter("tiling", _original.uv1_scale.x)
		_material.set_shader_parameter("coat", _original.albedo_texture)
	for part in parts:
		if _mouth == null and part.node.get_meta("creature_part_category") == "mouth":
			var jaw := preload("res://creatures/runtime/creature_limb_rig.gd").bounds(part.node)
			if jaw.has_volume():
				_mouth = part.node
				_lip = Vector3(jaw.get_center().x, jaw.position.y, jaw.position.z)
				rest_muzzle = preview.transform * (part.node.transform * _lip)
		part["neck_weight"] = smoothstep(0.0, _span * 0.32, -part.position.z)
	_margin = _skin.extra_cull_margin
	_skin.extra_cull_margin = _margin + 0.38 * _span
	_skin.material_override = _material
	reset()

func reset() -> void:
	_chest = Transform3D.IDENTITY
	_neck = Transform3D.IDENTITY
	_upload()

func unbind() -> void:
	if is_instance_valid(_skin):
		_skin.material_override = _original
		_skin.extra_cull_margin = _margin

func _upload() -> void:
	_material.set_shader_parameter("chest", _chest)
	_material.set_shader_parameter("neck", _neck)

func apply(preview: Node3D, parts: Array[Dictionary], pose: Dictionary, stride: float, moving: float, run: float, flight := 0.0) -> void:
	var lower: float = pose.get("lower", 0.0)
	var curl: float = pose.get("curl", 0.0)
	var breathing: float = pose.get("breathing", 0.0)
	# Roll the weight onto the supporting leg, then counterbalance with
	# the tail. A running animal stretches through the shoulders.
	var transfer := moving * sin(stride + 0.55)
	var spring := moving * sin(2.0 * stride - 0.48)
	var lean := -0.075 * run * moving + spring * (0.020 + run * 0.035)
	var scale_y := preview.scale.y
	preview.rotation.z += 0.028 * transfer + float(pose.get("lean",0.0))
	if pose.has("shift"): preview.position += pose.shift * _span * scale_y
	preview.rotation.x += lean - lower * _bend * 0.36
	preview.position.z -= (lower * 0.067 + moving * run * 0.027) * _span * scale_y
	var sink := minf(0.32, _clearance * 0.68) * curl + _clearance * 0.18 * lower
	# Keep the emotion layer's existing drop except where a low-slung
	# animal needs a shorter tuck or a taller animal can fold further.
	var rest_drop: float = pose.get("body_drop", 0.0)
	var crouch := lerpf(rest_drop, 0.0, curl) + sink
	preview.position.y += (rest_drop - minf(crouch, _clearance * 0.71)) * scale_y
	preview.position.y += flight * scale_y * 0.24
	var meet: float = pose.get("meet", 0.0)
	var incline := 0.0
	if meet > 0.0:
		var dy: float = pose.meet_point.y - rest_muzzle.y
		incline = clampf(atan2(dy, _span * scale_y * 0.59), -_bend, 0.26) * meet
		preview.rotation.x += 0.23 * incline
		preview.position.y -= minf(_clearance * 0.22, maxf(0, -incline) * 0.25) * scale_y
		preview.position.z -= clampf(-pose.meet_point.z + rest_muzzle.z, -0.07 * scale_y, 0.11 * _span * scale_y) * meet
	var nod: float = float(pose.get("neck_nod", 0.0)) - _bend * (0.67 * lower + 0.08 * curl)
	nod += 0.61 * incline + float(pose.get("head_pitch", 0.0)) * 0.26 - lean * 0.70
	var turn: float = float(pose.get("neck_turn", 0.0)) + float(pose.get("look_yaw", 0.0)) * 0.38 - transfer * 0.036
	var neck_basis := Basis.from_euler(Vector3(clampf(nod, -_bend * 0.88, 0.36), turn, pose.get("head_roll", 0.0) * 0.36))
	_chest = Transform3D(Basis.from_scale(Vector3(1.0 + breathing, 1.0 + breathing * 0.72, 1.0)), Vector3.ZERO)
	_neck = Transform3D(neck_basis, _pivot - neck_basis * _pivot)
	if meet > 0.0 and is_instance_valid(_mouth):
		# Correct the posed muzzle, not the capsule. Distribute the reach
		# between the planted torso and the neck before updating sockets.
		var predicted := preview.transform * (_neck * (_mouth.transform * _lip))
		var limit := _span * scale_y
		var error: Vector3 = (pose.meet_point - predicted).limit_length(0.165 * limit) * meet
		preview.position += error * 0.57
		_neck.origin += preview.basis.inverse() * (error * 0.43)
	_upload()
	for part: Dictionary in parts:
		var node: Node3D = part.node
		if not is_instance_valid(node): continue
		var point: Vector3 = _chest * part.position
		var weight: float = part.neck_weight
		node.position = point.lerp(_neck * point, weight)
		if weight > 0.0:
			node.basis = (neck_basis if weight >= 1.0 else Basis.IDENTITY.slerp(neck_basis, weight)) * node.basis
		if node.get_meta("creature_part_category") == "tail":
			node.rotation.y -= 0.21 * transfer
			node.rotation.x += 0.095 * spring - 0.16 * moving * run

	var reach: float = pose.get("drink_reach", 0.0)
	if reach > 0.001 and is_instance_valid(_mouth):
		# Pitch the chest and flex the knees only as far as the actual muzzle
		# needs. A tall bank must not pull the whole body through the ground.
		var local_lip: Vector3 = _mouth.transform * _lip
		var point := preview.transform * local_lip
		var gap: float = point.y - pose.water_height
		var arm := maxf(-local_lip.z * scale_y, 0.12)
		var room := maxf(0.0, _clearance * 0.65 - crouch) * scale_y
		var bend := clampf(gap * 0.82 / arm, -0.17, 0.34)
		preview.rotation.x -= bend * reach
		var residual := (preview.transform * local_lip).y - point.y + gap * reach
		preview.position.y -= clampf(residual, -0.07 * scale_y, room)
