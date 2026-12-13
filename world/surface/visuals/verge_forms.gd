extends RefCounted
## Small, shared silhouettes. UV.x selects the petals or the articulated wings.
## All forms use a single opaque surface. Tips have real width in profile.
const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
const V := Vector3.UP
var _tool: SurfaceTool

func build(kind: int) -> ArrayMesh:
	_tool = SurfaceTool.new()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		Scatter.Form.GRASS: _tuft(12)
		Scatter.Form.OATS: _oats()
		Scatter.Form.BLOOM: _flowers()
		Scatter.Form.FERN: _fern()
		Scatter.Form.FUNGI: _mushrooms()
		Scatter.Form.FLIGHT: _insect()
	return _tool.commit()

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
