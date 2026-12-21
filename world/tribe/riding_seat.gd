extends Node3D
## Payload poses only. The existing resident remains the sole actor and save owner.
const Attachment = preload("res://creatures/runtime/creature_body_attachment.gd")
const Ride = preload("res://world/tribe/riding_order.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
var saddle := Attachment.new()
var resident_id := ""
var resident: CharacterBody3D
var mount: CharacterBody3D
var visual: Node3D
var animator: Node
var village: Node
var _belly := 0.16
var _yaw := 0.0
var _lean := 0.0
var _bank := 0.0
var _direction := Vector3.ZERO

func _ready() -> void:
	process_priority = 110
	add_child(saddle)
	# Terracotta piping, two woven drops and a brass stirrup on each side.
	_block(Vector3(0,-0.032,0), Vector3(1.16,0.16,0.75), Color("9b502d"))
	_block(Vector3(0,0.044,0), Vector3(1.03,0.068,0.68), Color("207677"))
	_block(Vector3(0,0.10,0.09), Vector3(0.59,0.09,0.64), Color("633323"))
	for side: int in [-1,1]:
		_block(Vector3(side*0.583,-0.193,0), Vector3(0.126,0.43,0.72), Color("176b71"))
		_block(Vector3(side*0.585,-0.366,0), Vector3(0.133,0.052,0.74), Color("ffc362"))
		_block(Vector3(side*0.625,-0.202,-0.086), Vector3(0.076,0.49,0.126), Color("6b3724"))
		_block(Vector3(side*0.655,-0.444,-0.086), Vector3(0.12,0.058,0.21), Color("ffbf52"))
		_block(Vector3(side*0.658,-0.176,0.164), Vector3(0.03,0.125,0.125), Color("ffe6a5")).rotation.x = PI/4.0

func _block(offset: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	box.material = mat
	model.mesh = box
	model.position = offset
	saddle.add_child(model)
	return model

func bind(owner_node: Node, actor: CharacterBody3D, animal: CharacterBody3D) -> void:
	village = owner_node
	mount = animal
	resident_id = Ride.trip(village.village()).resident_id
	resident = actor
	visual = actor.get_node("CreatureRuntimeVisual")
	animator = actor.get_node_or_null("AdaptiveLocomotionAnimator")
	var skin: MeshInstance3D = visual.get_node_or_null("BlueprintCreatureVisual/BodyV4/SculptedSkin")
	if is_instance_valid(skin) and skin.mesh:
		var bounds: AABB = (visual.global_transform.affine_inverse() * skin.global_transform) * skin.mesh.get_aabb()
		_belly = bounds.position.y + 0.025
	_yaw = visual.rotation.y
	saddle.bind(animal._preview, "saddle.primary")
	pose(0.0)

func release() -> void:
	set_process(false)
	hide()
	if is_instance_valid(animator): animator.saddle_weight = 0.0
	if is_instance_valid(visual):
		visual.transform = Transform3D(Basis(Vector3.UP,_yaw),Vector3.ZERO)
	queue_free()

func _process(delta: float) -> void:
	pose(delta)

func pose(delta: float) -> void:
	if not is_instance_valid(visual) or not is_instance_valid(mount) or not is_instance_valid(village): return
	var job := Ride.trip(village.village())
	if job.is_empty() or job.phase == "approach" or not saddle.available: return
	var t := 1.0
	if job.phase == "mount": t = job.elapsed / Ride.UP_TIME
	if job.phase == "dismount": t = 1.0 - job.elapsed / Ride.DOWN_TIME
	var lift := smoothstep(0.08,0.91,t)
	var slide := smoothstep(0.16,1.0,t)
	var socket := saddle.global_transform
	var up := mount.up_direction
	var flank := Space.resolve(mount,job.flank)
	var target := socket.origin + socket.basis.y * 0.145 + socket.basis.z * 0.13 - up * _belly
	var moving := clampf(mount.velocity.slide(up).length() / 5.5, 0.0, 1.0)
	_lean = lerpf(_lean,moving,1.0-exp(-7.0*delta))
	var axis := socket.basis.orthonormalized()
	var facing := Basis.looking_at(-mount.plow_rear_direction(),up)
	var on_ground := facing if job.phase == "dismount" else resident.global_basis * Basis(Vector3.UP,_yaw)
	# Anticipate a turn with the shoulders. The pelvis stays on the socket.
	var front := -facing.z
	if not _direction.is_zero_approx() and delta>0.0:
		var turn_rate := _direction.signed_angle_to(front,up)/delta
		_bank = lerpf(_bank,clampf(turn_rate*0.045,-0.12,0.12)*moving,1.0-exp(-8.0*delta))
	if delta>0.0: _direction = front
	var attitude := on_ground.slerp(axis,smoothstep(0.0,0.84,t))
	attitude = attitude * Basis(Vector3.RIGHT,-0.082*_lean) * Basis(Vector3.BACK,_bank*slide)
	var offset := target - flank
	var origin := flank + offset.slide(up)*slide + up*(offset.dot(up)*lift + 0.16*sin(PI*t))
	visual.global_transform = Transform3D(attitude,origin)
	if is_instance_valid(animator): animator.saddle_weight = smoothstep(0.05,0.86,t)
	if job.phase == "dismount": _yaw = (resident.global_basis.inverse()*facing).get_euler().y
