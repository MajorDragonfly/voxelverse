extends MultiMeshInstance3D
## Short-lived, local impressions. One draw call, a fixed number of slots and
## no extra stride clock. Only the player's existing physical contacts feed it.
const Cube = preload("res://world/space/cube_sphere.gd")
const CAPACITY := 20
const SOILS := {&"step_grass": 0, &"step_sand": 1, &"step_snow": 2}
const LIFETIMES := [2.4, 4.1, 5.2, 1.14]
var _player: CharacterBody3D
var _terrain: Node3D
var _nest: Node3D
var _probe := PhysicsRayQueryParameters3D.new()
var _marks: Array[Dictionary] = []
var _side := 1.0
var total := 0
var waves := 0

func configure(actor: CharacterBody3D, home: Node3D, terrain: Node3D) -> void:
	_player = actor
	_nest = home
	_terrain = terrain
	name = "FootfallTrail"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 1.2
	_probe.collision_mask = 1
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/surface/visuals/footfall.gdshader")
	material_override = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _impression()
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0

func contact(actor: CharacterBody3D, event: StringName, depth: float) -> void:
	if actor != _player or not is_inside_tree() or not actor.is_inside_tree() or actor.is_dead: return
	if not actor.is_physics_processing() or actor.waiting_for_terrain: return
	var up := actor.up_direction
	var point := actor.global_position
	if event in [&"swim", &"step_water"]:
		if depth <= 0.0 or depth > 1.85: return
		_stamp(Transform3D(Cube.frame(up, actor.forward), point + up * (depth + 0.027)), 3)
		waves += 1
		return
	if not SOILS.has(event) or not actor.is_on_floor(): return
	if point.distance_squared_to(_nest.global_position) < 4.0: return
	var legs := false
	for part: Dictionary in actor.creature_design.get("parts", []):
		if part.get("category") == "legs":
			legs = true
			break
	if not legs: return
	_side *= -1.0
	point += actor.global_basis.x * (0.155 * _side)
	var world := actor.get_world_3d().direct_space_state
	var hit := _floor(world, point, up)
	if hit.is_empty() or not _terrain.active.values().has(hit.collider) or hit.normal.dot(up) < 0.93: return
	# Don't bridge a half-metre drop with a floating paw.
	var frame := Cube.frame(hit.normal, actor.forward)
	for edge: Vector3 in [frame.z * -0.13, frame.x * 0.11 + frame.z * 0.08, frame.x * -0.11 + frame.z * 0.08]:
		var expected: Vector3 = hit.position + edge
		var check := _floor(world, expected, up)
		if check.is_empty() or expected.distance_squared_to(check.position) > 0.000144: return
	_stamp(Transform3D(frame, hit.position + hit.normal * 0.011), SOILS[event])

func _floor(world: PhysicsDirectSpaceState3D, point: Vector3, up: Vector3) -> Dictionary:
	_probe.from = point + up * 0.31
	_probe.to = point - up * 0.48
	return world.intersect_ray(_probe)

func _stamp(pose: Transform3D, kind: int) -> void:
	if _marks.size() == CAPACITY: _marks.pop_front()
	_marks.append({"pose": pose, "kind": kind, "age": 0.0, "phase": fposmod(total * 0.618034, 1.0)})
	total += 1
	_update()

func rebase(shift: Vector3) -> void:
	for mark: Dictionary in _marks:
		mark.pose = mark.pose.translated(shift)
	_update()

func advance(dt: float) -> void:
	if _marks.is_empty() or dt <= 0.0: return
	for i in range(_marks.size() - 1, -1, -1):
		var mark: Dictionary = _marks[i]
		mark.age += dt
		if mark.age >= LIFETIMES[mark.kind]: _marks.remove_at(i)
	_update()

func _update() -> void:
	multimesh.visible_instance_count = _marks.size()
	for i in range(_marks.size()):
		var mark: Dictionary = _marks[i]
		multimesh.set_instance_transform(i, mark.pose)
		multimesh.set_instance_custom_data(i, Color(mark.age / LIFETIMES[mark.kind],
			mark.kind / 3.0, minf(mark.age / 0.40, 1.0), mark.phase))

static func _impression() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ONE, Vector2.DOWN, Vector2.ZERO]:
		mesh.set_uv(p)
		mesh.set_normal(Vector3.UP)
		mesh.add_vertex(Vector3(p.x - 0.5, 0.0, p.y - 0.5))
	# Three faceted fragments, integrated on the GPU with the surface mark.
	var box := BoxMesh.new()
	var arrays := box.get_mesh_arrays()
	for i in range(3):
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			mesh.set_uv(Vector2(i + 2.0, 0.0))
			mesh.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
			mesh.add_vertex(arrays[Mesh.ARRAY_VERTEX][index] * Vector3(0.043, 0.023, 0.033))
	return mesh.commit()
