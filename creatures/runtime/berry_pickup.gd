extends RefCounted
## A visual response to an already accepted harvest. The plant owns the
## stock and its regrowth. The cosmetic fruit has no collision or save data.
const Reach = preload("res://creatures/runtime/creature_reach.gd")
const Rig = preload("res://creatures/runtime/creature_limb_rig.gd")
const Voxels = preload("res://world/visuals/scenery/resource_voxel_mesh.gd")
var arm: Dictionary = {}
var _fruit: MeshInstance3D
var _source: MeshInstance3D
var _center := Vector3.ZERO
var _start := Vector3.ZERO
var _mouth: Node3D
var _lip := Vector3.ZERO
var _owner: Node3D


func cancel() -> void:
	if is_instance_valid(_fruit): _fruit.hide()
	if is_instance_valid(_owner): _owner.set_hand_hold(null, 0.0)
	arm = {}
	_source = null
	_mouth = null
	_owner = null


func start(preview: Node3D, parts: Array[Node3D], bush: Node3D) -> void:
	if not is_instance_valid(bush) or not bush.is_inside_tree(): return
	var source := bush.get_node_or_null("FruitMesh") as MeshInstance3D
	if source == null or source.mesh == null or not source.mesh.has_meta("fruit_centers"): return
	var centers: PackedVector3Array = source.mesh.get_meta("fruit_centers")
	if centers.is_empty(): return
	var hands: Array[Dictionary] = []
	for part in parts:
		if not is_instance_valid(part): continue
		var candidate := Reach.hand(part)
		if not candidate.is_empty(): hands.append(candidate)
		if part.get_meta("creature_part_category", "") == "mouth" and _mouth == null:
			var jaw := Rig.bounds(part)
			_mouth = part
			_lip = Vector3(jaw.get_center().x, jaw.get_center().y, jaw.position.z)
	if not is_instance_valid(_mouth): return
	# Choose once per action. Prefer a reachable cluster on the same side.
	# Crossing the midline during a turn must never switch hands.
	var muzzle := _mouth.transform * _lip
	var best := INF
	var nearest := INF
	var local := preview.global_transform.affine_inverse() * source.global_transform
	for center in centers:
		var point := local * center
		var distance := point.distance_to(muzzle)
		if distance < nearest and arm.is_empty():
			_center = center
			nearest = distance
		for candidate in hands:
			var miss := Reach.miss(candidate, point)
			var span := Reach.radius(candidate)
			if miss > span * 0.17: continue
			var cost := miss * 8.0 + point.distance_to(candidate.root.position) / span + 0.2 * distance
			if cost < best:
				best = cost
				_center = center
				arm = candidate
	_start = local * _center
	_owner = preview
	_source = source
	if is_instance_valid(_fruit) and _fruit.get_parent() != preview:
		_fruit.queue_free()
		_fruit = null
	if not is_instance_valid(_fruit):
		_fruit = MeshInstance3D.new()
		_fruit.name = "PickedBerry"
		_fruit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		preview.add_child(_fruit)
	var color: Color = source.mesh.get_meta("fruit_color")
	var cells := {Vector3i.ZERO: color.lightened(0.26), Vector3i.RIGHT: color,
		Vector3i.DOWN: color.darkened(0.16), Vector3i.UP: Color("95c961")}
	_fruit.mesh = Voxels.build(cells, Vector3.ONE * 0.085)
	_fruit.position = _start
	_fruit.scale = Vector3.ONE
	_fruit.show()


func apply(t: float) -> void:
	if not is_instance_valid(_owner) or not is_instance_valid(_mouth) or not is_instance_valid(_fruit):
		cancel()
		return
	if t >= 1.0:
		cancel()
		return
	# Track the chosen point until contact. After that all offsets travel
	# with the body, even if the bush streams out or the world rebases.
	if t <= 0.32 and is_instance_valid(_source) and _source.is_inside_tree():
		_start = _owner.to_local(_source.to_global(_center))
	var mouth := _mouth.transform * _lip
	var carry := smoothstep(0.32, 0.72, t)
	var point := _start.lerp(mouth, carry) + Vector3.UP * 0.60 * carry * (1.0 - carry)
	if not arm.is_empty() and is_instance_valid(arm.root):
		var weight := smoothstep(0.0, 0.26, t) * (1.0 - smoothstep(0.72, 1.0, t))
		Reach.aim(arm, point, weight)
		var hold := smoothstep(0.23, 0.32, t) * (1.0 - smoothstep(0.57, 0.72, t))
		_owner.set_hand_hold(arm.socket, hold)
		# If the muzzle lies beyond the fingertips, finish with a short toss.
		point = point.lerp(_owner.to_local(Reach.position(arm)), hold)
	_fruit.position = point
	_fruit.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(0.68, 0.83, t))
	_fruit.visible = t < 0.83
