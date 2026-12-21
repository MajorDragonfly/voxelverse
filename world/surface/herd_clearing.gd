extends MultiMeshInstance3D
## A common resting place belongs to the terrain stream, never to a family.
## Low flattened grass and small pale flowers leave the sleeping area open.
const Space = preload("res://world/surface/gameplay_space.gd")
const COLORS := ["a2a758", "c6ad58", "d2c474", "889c4f"]

static func place(bush: Node3D, key: String) -> void:
	var seed_value := key.sha256_text().left(7).hex_to_int()
	var angle := (seed_value % 47) * TAU / 47.0
	for turn: float in [0.0, 2.4, -2.4]:
		var aim := Vector3.RIGHT.rotated(Vector3.UP, angle + turn) * 11.0
		var point := Space.offset(bush, bush.global_position, aim)
		var floor := Space.floor_hit(bush, point, 3.5, 6.0)
		if floor.is_empty(): continue
		var up := Space.up(bush, floor.position)
		if floor.normal.dot(up) < 0.974 or not Space.dry(bush, floor.position, 0.45): continue
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = CylinderShape3D.new()
		query.shape.radius = 2.1
		query.shape.height = 1.4
		query.transform = Transform3D(Space.frame(bush, point), floor.position + up * 0.85)
		query.collision_mask = 2
		if not bush.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty(): continue
		var site := new()
		bush.add_child(site)
		site.global_transform = Transform3D(Space.frame(bush, floor.position), floor.position)
		if site._build(seed_value):
			site.add_to_group(&"wildlife_rest_site")
			return
		site.queue_free()

func _build(seed_value: int) -> bool:
	var poses: Array[Transform3D] = []
	var colors: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in 8:
		var theta := TAU * i / 8.0
		var radial := Vector3(cos(theta), 0, sin(theta))
		var hit := Space.floor_hit(self, to_global(radial * 1.9))
		if hit.is_empty() or not Space.dry(self, hit.position) or absf(to_local(hit.position).y) > 0.44:
			return false
		var edge := to_local(hit.position)
		for j in 5:
			var blade := edge.lerp(Vector3.ZERO, rng.randf_range(0.05, 0.76))
			blade += Vector3(rng.randf_range(-0.3,0.3),0,rng.randf_range(-0.3,0.3))
			var size := Vector3(rng.randf_range(0.37,0.7),0.078,0.13)
			poses.append(Transform3D(Basis(Vector3.UP, -theta + 0.6).scaled_local(size), blade))
			colors.append(Color(COLORS[rng.randi_range(0,3)]))
		if i % 3 == 1: continue
		for j in 3:
			var stem := edge + Vector3(rng.randf_range(-0.25,0.25),0,rng.randf_range(-0.25,0.25))
			var height := rng.randf_range(0.23,0.46)
			poses.append(Transform3D(Basis.from_scale(Vector3(0.051,height+0.12,0.051)),stem+Vector3.UP*(height-0.12)*0.5))
			colors.append(Color("719143"))
			poses.append(Transform3D(Basis.from_scale(Vector3(0.17,0.11,0.17)),stem+Vector3.UP*height))
			colors.append(Color("fff3d4") if j else Color("ffcb58"))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var cube := BoxMesh.new()
	cube.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = cube
	batch.instance_count = poses.size()
	for i in poses.size():
		batch.set_instance_transform(i, poses[i])
		batch.set_instance_color(i, colors[i])
	multimesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true
