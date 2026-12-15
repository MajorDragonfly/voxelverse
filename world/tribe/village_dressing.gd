extends RefCounted
## Render-only timber, planting beds and stone outcrops in the village's own
## tangent frame. No collision, resource count, nav cell or settlement record.
const Buffer = preload("res://core/multimesh_buffer.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const SAND := Color("bd9557")
const MARL := Color("d1ac77")
var _frames: Array[Transform3D] = []
var _colors: Array[Color] = []

## Older settlements can have an elevated common construction plane.
## Keep horizontal save coordinates. Lower the scene instance and its
## children together only when there is a solid, dry tread below it.
static func ground_site(parent: Node3D, site: Vector3) -> Vector3:
	if not parent.is_inside_tree(): return site
	var hit := Space.floor_hit(parent, site, 0.10, 2.4)
	if hit.is_empty(): return site
	var up := Space.up(parent, site)
	var drop := (site - Vector3(hit.position)).dot(up)
	if drop <= 0.14 or hit.normal.dot(up) < 0.9: return site
	if Space.adapter(parent) != null and not Space.dry(parent, hit.position): return site
	return site - up * drop

func box(center: Vector3, extent: Vector3, tint: Color, yaw: float = 0.0, lean: float = 0.0) -> void:
	var basis := Basis.from_euler(Vector3(0, yaw, lean)).scaled_local(extent)
	_frames.append(Transform3D(basis, center))
	_colors.append(tint)

func _batch() -> MultiMesh:
	if _frames.is_empty(): return null
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	batch.mesh = unit
	batch.instance_count = _frames.size()
	batch.buffer = Buffer.pack(_frames, _colors)
	_frames.clear()
	_colors.clear()
	return batch

static func instance(parent: Node3D, label: String, batch: MultiMesh, shadows: bool = true) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = batch
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.vertex_color_is_srgb = true
	surface.roughness = 0.95
	node.material_override = surface
	if not shadows: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func finish(parent: Node3D, label: String, shadows: bool = true) -> MultiMeshInstance3D:
	if _frames.is_empty(): return null
	return instance(parent, label, _batch(), shadows)

func carrier_load(kind: String, tint: Color) -> MultiMesh:
	# A bound stack is recognisable from overhead even when facing away.
	if kind == "wood":
		for i in 3:
			var center := Vector3((i - 1) * 0.195, 0.08 if i == 1 else 0.0, 0)
			box(center, Vector3(0.185, 0.21, 0.86), Color("b76231") if i == 1 else Color("8c462a"))
			for side in [-1, 1]:
				box(center + Vector3(0, 0, side * 0.43), Vector3(0.16, 0.17, 0.04), Color("ffc47a"))
		for side in [-1, 1]:
			box(Vector3(0, 0.04, side * 0.23), Vector3(0.62, 0.32, 0.08), Color("ffd784"))
		return _batch()
	# Shallow split willow pannier. Contents give each cargo its own silhouette.
	box(Vector3(0, -0.07, 0), Vector3(0.52, 0.22, 0.53), Color("965333"))
	for i in 2:
		box(Vector3(0, -0.12 + i * 0.125, 0), Vector3(0.57, 0.065, 0.58), Color("ebb65d"))
	match kind:
		"stone":
			for i in 4:
				box(Vector3(0.24 * (i % 2 - 0.5), 0.105, 0.24 * (i / 2 - 0.5)),
					Vector3(0.24, 0.24, 0.25), Color("9cb5cf").lightened(0.09 * i), 0.29 * i, 0.13)
		"food":
			for i in 3:
				var turn := TAU * i / 3.0
				var root := Vector3(cos(turn) * 0.15, 0.10, -sin(turn) * 0.15)
				box(root, Vector3(0.23, 0.22, 0.20), Color("ff7735"), turn)
				box(root + Vector3.UP * 0.16, Vector3(0.29, 0.13, 0.15), Color("b8eb3b"), turn, 0.58)
		"water":
			box(Vector3(0, 0.063, 0), Vector3(0.495, 0.05, 0.495), Color("40ceff"))
			box(Vector3(-0.09, 0.095, 0.12), Vector3(0.18, 0.02, 0.05), Color("defafa"))
		_:
			box(Vector3(0, 0.11, 0), Vector3(0.46, 0.21, 0.46), tint)
	return _batch()

func timber(at: Vector3, amount: int) -> void:
	var count := clampi(ceili(amount / 6.0), 1, 9)
	for i in count:
		var layer := 0 if i < 4 else (1 if i < 7 else 2)
		var x: float = i - [0.0, 4.0, 7.0][layer] - 1.5 + layer * 0.5
		var point := at + Vector3(x * 0.37, 0.20 + layer * 0.34, 0.09 * (i % 3 - 1))
		var bark := Color("87452d") if i % 2 else Color("ad5930")
		box(point, Vector3(0.35, 0.34, 1.60), bark)
		box(point + Vector3(-0.02, 0.17, 0), Vector3(0.21, 0.04, 1.60), bark.lightened(0.18))
		for sign_z in [-1, 1]:
			box(point + Vector3(0, 0, sign_z * 0.81), Vector3(0.28, 0.28, 0.045), Color("ffce83"))
			box(point + Vector3(0, 0, sign_z * 0.84), Vector3(0.14, 0.14, 0.019), Color("cb7a3d"))
			box(point + Vector3(0, 0, sign_z * 0.46), Vector3(0.362, 0.412, 0.06), Color("e0a55b"))
	for side in [-1, 1]:
		box(at + Vector3(0, 0.045, side * 0.6), Vector3(1.71, 0.12, 0.19), Color("5a382a"))

func roots(at: Vector3, amount: int) -> void:
	for i in range(-2, 3):
		box(at + Vector3(0.34 * i, 0.045, 0), Vector3(0.34, 0.14, 1.72 - absf(i) * 0.18), Color("76513a") if i % 2 else Color("90633d"))
	for i in clampi(ceili(amount / 6.0), 1, 8):
		var spot := at + Vector3((i % 3 - 1) * 0.50 + sin(i) * 0.05, 0.19, (i / 3 - 1) * 0.49)
		box(spot, Vector3(0.28, 0.33, 0.27), Color("ff852f") if i % 2 else Color("d94729"))
		for j in 3:
			var angle := i + TAU * j / 3.0
			var leaf := spot + Vector3(cos(angle) * 0.12, 0.26 + j * 0.037, -sin(angle) * 0.12)
			box(leaf, Vector3(0.31, 0.10, 0.13), Color("abd040") if j == 2 else Color("488a36"), angle, 0.78)

func rocks(at: Vector3, amount: int) -> void:
	for i in clampi(ceili(amount / 4.0), 1, 11):
		var a := i * 2.4
		var r := sqrt(i) * 0.27
		var height := 1.14 - 0.78 * r + 0.06 * sin(i * 7.3)
		var w := 0.7 - 0.46 * r
		var point := at + Vector3(cos(a) * r, height * 0.42, sin(a) * r)
		var shade := Color("8193b0").lightened(0.11 * (i % 3))
		box(point, Vector3(w, height, w * 0.81), shade, a, sin(i * 3.2) * 0.22)
		box(point + Vector3(0.03, height * 0.47, 0), Vector3(w * 0.79, 0.16, w * 0.63), shade.lightened(0.17), a)

func footpaths(parent: Node3D, center: Vector3, deposits: Dictionary) -> void:
	# Bounded once per village. Keep real gaps at steps or where no floor
	# exists. The projected order dots continue to show the actual route.
	for kind in ["wood", "food", "stone"]:
		if not deposits.has(kind): continue
		var end := Home.vector(deposits[kind].position)
		var direction := end - center
		var distance := direction.length()
		if distance < 3.8 or distance > 14: continue
		var side := direction.cross(Vector3.UP).normalized()
		var angle := atan2(direction.x, direction.z)
		var count := clampi(ceili((distance - 3.5) / 0.53), 1, 16)
		for j in count:
			var progress := (j + 0.5) / count
			var t := lerpf(2.42 / distance, 1.0 - 1.08 / distance, progress)
			var pos := center.lerp(end, t) + side * (0.32 * sin(progress * PI) + 0.07 * sin(j * 7.9))
			var hit := Space.floor_hit(parent, parent.to_global(pos), 0.55, 0.85)
			if hit.is_empty(): continue
			var floor_point := parent.to_local(hit.position)
			if absf(floor_point.y - pos.y) > 0.43: continue
			var yaw := angle + cos(PI * progress) * 0.15
			box(floor_point + Vector3.UP * 0.007, Vector3(0.67 + 0.16 * sin(j), 0.024, 0.53), SAND.lerp(MARL, 0.18 * (j % 4)), yaw)
			for k in range(2):
				var dust := side * (0.4 + k * 0.09) * (1 if (k+j) % 2 else -1)
				box(floor_point + dust + Vector3.UP * 0.01, Vector3(0.10, 0.037, 0.13 + 0.05 * cos(j)), MARL if k else SAND, yaw)

# A few drifting ash voxels, advanced only with the owning settlement clock.
func chimney(parent: Node3D, at: Vector3) -> MultiMeshInstance3D:
	for i in 5: box(Vector3.ZERO, Vector3.ONE, Color("dbdfdf") if i % 2 else Color("bfc7cc"))
	var plume := finish(parent, "ChimneySmoke", false)
	plume.position = at
	plume.visible = false
	plume.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	plume.material_override.albedo_color = Color(1, 1, 1, 0.56)
	return plume

static func drift(plume: MultiMeshInstance3D, clock: float, heat: float) -> void:
	plume.visible = heat > 0.01
	if not plume.visible: return
	for i in 5:
		var t := fposmod(clock * 0.36 + i * 0.2, 1.0)
		var w := (0.17 + 0.18 * sin(PI * t)) * (1.0 - smoothstep(0.70, 1.0, t)) * heat
		var pos := Vector3(1.13 * t * t + 0.065 * sin(t * TAU + i), 2.45 * t + 0.09, 0.12 * sin(i * 5.0 + t))
		plume.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(w, 0.001)), pos))
