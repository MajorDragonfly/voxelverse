extends RefCounted
## Small, shared silhouettes. UV.x selects the petals or the articulated wings.
## All forms use a single opaque surface. Tips have real width in profile.
const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
const Voxels = preload("res://world/visuals/scenery/resource_voxel_mesh.gd")
const V := Vector3.UP
# Height in half steps. The gaps leave small pools of visible soil between
# the two fans, rather than giving every clump the same round silhouette.
const SEDGE := [
	[0, 0, 1, 0, 0, 0, 0],
	[1, 2, 4, 3, 0, 1, 0],
	[0, 3, 5, 2, 1, 3, 2],
	[0, 1, 2, 0, 3, 4, 1],
	[0, 0, 0, 0, 1, 2, 0],
]
const FAN := [
	[0, 0, 2, 0, 1],
	[0, 2, 5, 3, 0],
	[2, 3, 4, 2, 1],
	[0, 0, 2, 0, 0],
	[0, 2, 0, 0, 0],
]
const DRIFT := [
	[0, 1, 0, 2, 0, 0, 0, 0, 0],
	[1, 3, 2, 4, 2, 0, 1, 0, 0],
	[0, 2, 0, 2, 3, 1, 4, 2, 1],
	[0, 0, 0, 0, 0, 2, 1, 0, 0],
]
const TURFS := [SEDGE, FAN, DRIFT]
const EDGES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
var _tool: SurfaceTool

func build(kind: int) -> ArrayMesh:
	if kind == Scatter.Form.REEDS: return _reeds()
	if kind == Scatter.Form.LEDGE: return _ledge()
	if kind == Scatter.Form.COPSE: return _copse()
	if kind == Scatter.Form.WINDFALL: return _debris(true)
	if kind == Scatter.Form.SCREE: return _debris(false)
	_tool = SurfaceTool.new()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		Scatter.Form.GRASS: sward(_tool)
		Scatter.Form.OATS: _oats()
		Scatter.Form.BLOOM: _flowers()
		Scatter.Form.FERN: _fern()
		Scatter.Form.FUNGI: _mushrooms()
		Scatter.Form.FLIGHT: _insect()
	_tool.index()
	return _tool.commit()

# Shared with the home meadow. A single top per stalk, with sides only
# above its neighbour. The short, shaded roots flex with the existing wind.
static func sward(tool: SurfaceTool, span: float = 0.122, shape: Array = SEDGE) -> void:
	tool.set_uv(Vector2.ZERO)
	var half := span * 0.5
	var center := Vector3((shape[0].size() - 1) * half, 0, (shape.size() - 1) * half)
	var rise := span * 0.135
	for z in shape.size():
		for x: int in shape[z].size():
			var level: int = shape[z][x]
			if level == 0: continue
			var top := Vector3(x * span, level * rise, z * span) - center
			var sun := Color("55722b").lerp(Color("8daa43"), level * 0.16 + ((x + 3*z) % 4) * 0.056)
			var shade := Color("334d28").lerp(sun, 0.25)
			var a := Vector3(half, 0, half)
			var b := Vector3(half, 0, -half)
			tool.set_normal(V)
			tool.set_color(sun)
			for offset: Vector3 in [-a, b, a, -a, a, -b]:
				tool.add_vertex(top + offset)
			for edge: Vector2i in EDGES:
				var cell := Vector2i(x, z) + edge
				var low := 0
				if cell.y >= 0 and cell.y < shape.size() and cell.x >= 0 and cell.x < shape[cell.y].size():
					low = shape[cell.y][cell.x]
				if low >= level: continue
				var side := Vector3(edge.x, 0, edge.y)
				var tangent := side.cross(V) * half
				var lip := top + side * half
				var foot := Vector3(lip.x, low * rise if low else -0.035, lip.z)
				tool.set_normal((side + V * 0.72).normalized())
				for point: Vector3 in [lip-tangent, foot-tangent, foot+tangent, lip-tangent, foot+tangent, lip+tangent]:
					tool.set_color(shade if point.y < lip.y else sun.darkened(0.13))
					tool.add_vertex(point)
			# Short, square-ended blades above the connected sod. Stagger
			# the two planes so they read as leaves from the side and above.
			var lift: float = span * (0.42 + level * 0.21 + ((3*x + z) % 5) * 0.12)
			var tip := sun.lerp(Color("c2d25d"), 0.38)
			for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				var across := axis * span * 0.17
				var outward := V.cross(axis) * (-1.0 if (x + z) % 2 else 1.0)
				var root := top + outward * span * 0.14 - V * 0.01
				var end: Vector3 = root + outward * span * 0.30 + V * lift
				tool.set_normal((V - outward * 0.4).normalized())
				for point: Vector3 in [root-across, root+across, end+across, end+across, end-across, root-across]:
					tool.set_color(shade if point.y < top.y else tip)
					tool.add_vertex(point)
				lift *= 0.68

# The broken branch and flaked stone share the solid ground channel.
# UV.y distinguishes them from flexible grass and flowers in the wind.
# Two dark seed heads, a pale tip and a fan of short, broken leaves. The
# lowest half voxel sinks into the actual terrace, including on an incline.
static func _reeds() -> ArrayMesh:
	var cells := {}
	for stalk: Vector3i in [Vector3i(-2, 7, 0), Vector3i(2, 6, 1)]:
		for y in range(stalk.y):
			var pigment := Color("637637") if y < 3 else Color("98a14c")
			if y >= stalk.y - 2: pigment = Color("7f4326") if y < stalk.y - 1 else Color("d6994c")
			cells[Vector3i(stalk.x, y, stalk.z)] = pigment
	# Join leaves at the two stem bases. Shared voxels eliminate hidden
	# side faces, and the elbow keeps each stepped tip attached.
	for blade: Vector3i in [Vector3i(-3, 3, 0), Vector3i(-1, 4, 0), Vector3i(1, 3, 1),
			Vector3i(3, 4, 1), Vector3i(-2, 4, -1), Vector3i(2, 3, 0)]:
		for y in blade.y:
			var x := blade.x + (signi(blade.x) if y >= blade.y - 2 else 0)
			var tint := Color("425b35").lerp(Color("b2be54"), float(y) / blade.y)
			cells[Vector3i(x, y, blade.z)] = tint
			if y == blade.y - 2: cells[Vector3i(blade.x, y, blade.z)] = tint
	return Voxels.materialize(Voxels.surface_data(cells, Vector3(0.065, 0.14, 0.06)))


# One quad per exposed panel, no buried back faces. Four stepped blocks
# share the same 11 cm grid. Z points out of the parent wall.
static func _ledge() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for slab: Array in [
		[Vector3(-4, 0, 0), Vector3(10, 4, 3), Color("79736b")],
		[Vector3(4, -1, 0), Vector3(6, 4, 2), Color("716f6d")],
		[Vector3(-1, 2.5, 0), Vector3(8, 1, 2), Color("89827a")],
		[Vector3(7, 1, 0), Vector3(4, 2, 1), Color("625e5a")],
	]:
		for side in 5: # +X, -X, +Y, -Y, +Z
			tool.set_normal(Vector3(Voxels.DIRECTIONS[side]))
			tool.set_color(slab[2])
			tool.set_uv(Vector2(0, 1))
			for index in [0, 2, 1, 0, 3, 2]:
				var unit: Vector3 = slab[0] + Voxels.CORNERS[side][index] * slab[1] * 0.5
				tool.add_vertex(unit * 0.11)
	tool.index()
	return tool.commit()


static func _debris(wood: bool) -> ArrayMesh:
	var cells := {}
	var size := Vector3(0.13, 0.081, 0.112)
	if wood:
		for x in range(-4, 5):
			var z := 0 if x < 2 else -1
			cells[Vector3i(x, 0, z)] = Color("513526")
			cells[Vector3i(x, 1, z)] = Color("c38a50") if absi(x) == 4 else Color("754928")
			if x in [-3, -2, 0, 1, 2]: cells[Vector3i(x, 2, z)] = Color("718039") if x else Color("925d32")
		for i in 3:
			cells[Vector3i(i-1, 0, i+1)] = Color("73482d")
		cells[Vector3i(0, 1, 2)] = Color("965e34")
		cells[Vector3i(-2, 1, -1)] = Color("e6bb73")
		cells[Vector3i(-3, 0, 2)] = Color("ad692c")
		cells[Vector3i(3, 0, 1)] = Color("ab8039")
	else:
		# Low broken slab, a dark seam, and two individual slivers.
		for dx in range(-2, 3):
			for dz in range(-1, 2):
				if absi(dx - dz) >= 3: continue
				cells[Vector3i(dx, 0, dz)] = Color("555252") if dz != 1 else Color("716963")
				if dx + dz < 1:
					cells[Vector3i(dx, 1, dz)] = Color("766f69") if dx else Color("85796a")
		cells[Vector3i(-1, 2, 0)] = Color("988a74")
		cells[Vector3i(-2, 2, -1)] = Color("988a74")
		cells[Vector3i(-3, 0, 2)] = Color("857a6b")
		cells[Vector3i(2, 0, -2)] = Color("5f5958")
		cells[Vector3i(3, 0, -2)] = Color("736b64")
	var arrays := Voxels.surface_data(cells, size)
	var uv := PackedVector2Array()
	uv.resize(arrays[Mesh.ARRAY_VERTEX].size())
	uv.fill(Vector2(0, 1))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	return Voxels.materialize(arrays)

# A low, forked shrub. Occupied cells remove hidden faces across all
# three leaf clusters. One mesh per layer, never a scene node per plant.
static func _copse() -> ArrayMesh:
	var cells := {}
	var size := Vector3(0.158, 0.134, 0.158)
	for root: Vector3i in [Vector3i(0, 4, 0), Vector3i(-2, 2, 1), Vector3i(2, 3, -1)]:
		Voxels.line(cells, Vector3.ZERO, Vector3(root) * size, size, Color("604228"))
		for x in range(-1, 2):
			for z in range(-1, 2):
				var crown := root + Vector3i(x, 0, z)
				var distance := absi(x) + absi(z)
				if distance == 2 and x == z: continue
				cells[crown] = Color("315222") if x else Color("48671c")
				if distance < 2:
					cells[crown + Vector3i.DOWN] = Color("1f3a20")
					cells[crown + Vector3i.UP] = Color("547526") if z else Color("688629")
		cells[root + Vector3i.UP * 2] = Color("7c932e")
		cells[root + Vector3i(0, 2, -1)] = Color("668324")
	# Tilt only the vertical leaf normals a little towards the sky so
	# a small bush still has readable faces against a larger tree's shade.
	var arrays := Voxels.surface_data(cells, size)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		if normals[i].y == 0.0: normals[i] = (normals[i] + V * 0.43).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	return Voxels.materialize(arrays)

func _corner(point: Vector3, normal: Vector3, tint: Color, marker: float = 0.0) -> void:
	_tool.set_normal(normal)
	_tool.set_color(tint)
	_tool.set_uv(Vector2(marker, 0.0))
	_tool.add_vertex(point)

func _triangle(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, tint: Color, mark: float = 0.0) -> void:
	_corner(a, normal, tint, mark)
	_corner(b, normal, tint, mark)
	_corner(c, normal, tint, mark)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, tint: Color, mark: float = 0.0) -> void:
	_triangle(a, b, c, normal, tint, mark)
	_triangle(c, d, a, normal, tint, mark)

static func _ray(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))

func _tuft(total: int) -> void:
	for i in range(total):
		var dir := _ray(i * 2.4)
		var across := V.cross(dir) * (0.023 + 0.007 * (i % 3))
		var a := dir * (0.016 * i) - V * 0.027
		var b := a + V * (0.095 + (i % 5) * 0.031) + dir * (0.02 + i * 0.005)
		var c := b + V * (0.074 + (i % 4) * 0.014) + dir * (0.05 + i * 0.005)
		var normal := (V - dir * 0.26).normalized()
		var base := Color("3c7344")
		var mid := Color("81b749") if i % 2 else Color("609d47")
		_corner(a - across, normal, base)
		_corner(a + across, normal, base)
		_corner(b + across, normal, mid)
		_corner(b + across, normal, mid)
		_corner(b - across, normal, mid)
		_corner(a - across, normal, base)
		_corner(b - across, normal, mid)
		_corner(b + across, normal, mid)
		_corner(c, normal, Color("c2d764"))

func _stem(root: Vector3, tip: Vector3, width: float, tint: Color) -> void:
	for axis: Vector3 in [Vector3.RIGHT, Vector3.FORWARD]:
		var d := axis * width
		_quad(root - d, root + d, tip + d, tip - d, V, tint)

func _oats() -> void:
	_tuft(6)
	for i in range(4):
		var dir := _ray(i * 2.4)
		var a := dir * (0.035 * i) - V * 0.035
		var b := a + V * (0.32 + 0.063 * i) + dir * 0.082
		_stem(a, b, 0.009, Color("89913a"))
		for j in range(3):
			var base := b + (V + dir * 0.42) * (0.043 * j)
			var radius := 0.028 - 0.004 * j
			var edge := V.cross(dir) * radius
			var tip := base + V * 0.079 + dir * 0.026
			_quad(base - edge, base + edge, tip + edge * 0.55, tip - edge * 0.55, V, Color("e6ad46").lerp(Color("fff2a1"), j * 0.48))
			_triangle(base, tip + dir * radius, tip - dir * radius, V, Color("f5cd71"))

func _flowers() -> void:
	_tuft(7)
	for i in range(2):
		var dir := _ray(i * 2.4)
		var a := dir * 0.06 - V * 0.025
		var head := a + dir * 0.105 + V * (0.365 + 0.16 * i)
		_stem(a, head, 0.013, Color("478340"))
		var lean := (V + dir * 0.52).normalized()
		var side := V.cross(dir)
		var forward := side.cross(lean)
		for j in range(5):
			var spin := TAU * j / 5.0
			var radial := side * cos(spin) + forward * sin(spin)
			var width := radial.cross(lean) * 0.043
			var tip := head + radial * 0.101 + lean * (0.035 if j % 2 else 0.047)
			_quad(head-width*0.49, head+width*0.49, tip+width, tip-width, lean, Color.WHITE, 1.0)
			_triangle(head + lean * 0.033, head + width + radial * 0.025, head - width + radial * 0.025, lean, Color("ffac2d"))

func _fern() -> void:
	for i in range(6):
		var dir := _ray(i * 2.4)
		var side := V.cross(dir)
		var length := 0.32 + i * 0.03
		var a := Vector3.DOWN * 0.035
		for j in range(5):
			var t := (j + 1.0) / 5.0
			var b := dir * length * t + V * length * (1.66 * t - 1.12 * t * t)
			var tint := Color("276348").lerp(Color("97bc50"), t * 0.94)
			_quad(a-side*0.012, a+side*0.012, b+side*0.012, b-side*0.012, V, tint)
			for sign_value: float in [-1.0, 1.0]:
				var pinna := a.lerp(b, 0.52) + side*sign_value*(0.113-0.052*t) + dir*0.064 + V*0.027
				_triangle(a, b, pinna, (V+side*sign_value*0.25).normalized(), tint)
			a = b

func _mushrooms() -> void:
	_tuft(5)
	for i in range(3):
		var foot := _ray(2.4 * i) * 0.137 - V * 0.032
		var h := 0.16 + 0.043 * i
		var head := foot + V * h
		var cap := Color("ed693d") if i != 1 else Color("d24c32")
		for j in range(6):
			var dir := _ray(j * TAU / 6.0)
			var next := _ray((j + 1) * TAU / 6.0)
			var normal := (dir + next + V * 0.4).normalized()
			_quad(foot+dir*h*0.17, foot+next*h*0.17, head+next*h*0.12, head+dir*h*0.12, normal, Color("ffdfaa"))
			var low := head + dir * h * 0.55
			var high := head + dir * h * 0.32 + V * h * 0.33
			_quad(low, head+next*h*0.55, head+next*h*0.32+V*h*0.33, high, normal, cap)
			_triangle(high, head+next*h*0.32+V*h*0.33, head+V*h*0.39, V, cap.lightened(0.17))
			_triangle(head-V*h*0.09, head+next*h*0.55, low, V, Color("f0c894"))
			if j % 2 == 0:
				var p := high.lerp(low, 0.5) + dir * 0.004
				var w := V.cross(dir) * h * 0.082
				_triangle(p-w, p+w, p+(V-dir*0.61)*h*0.12, V, Color("fff5cb"))

func _insect() -> void:
	# Two forewings with a dark margin, two rounded hindwings, eyespots,
	# a separate abdomen and feelers. Only the wings hinge in the shader.
	var ink := Color("281d39")
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s*0.008, 0, -0.035)
		var b := Vector3(s*0.141, 0, -0.106)
		var c := Vector3(s*0.124, 0, -0.004)
		var d := Vector3(s*0.009, 0, 0.031)
		var e := Vector3(s*0.081, 0, 0.092)
		_quad(a,b,c,d,V,ink,1.0)
		_triangle(d,c,e,V,ink,1.0)
		_quad(a, b*0.79+V*0.002, c*0.90+V*0.002, d*0.60,V,Color.WHITE,2.0)
		_triangle(d,c*0.84+V*0.002,e*0.82+V*0.002,V,Color.WHITE,2.0)
		_triangle(b*0.89+V*0.003, b*0.83+V*0.003, c.lerp(b,0.64)+V*0.003,V,Color("fff1bc"),1.0)
		_triangle(a, Vector3(s*0.043,0.032,-0.096), Vector3(0,0,-0.049), V, ink)
	_quad(Vector3(-0.012,0,-0.058),Vector3(0.012,0,-0.058),Vector3(0.009,0,0.062),Vector3(-0.009,0,0.062),V,ink)
	_triangle(Vector3(0,0.014,-0.051),Vector3(0,-0.012,-0.051),Vector3(0,0,0.061),V,ink)
