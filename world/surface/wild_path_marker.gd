extends Node3D
## Instanced pieces, one draw per landmark plus a moving glint. No collisions.
const PETALS := ["ffb64d","59d6cf","f07e9e","ab95fc"]
const COLORS := ["64eabb","72d8ef","ffc456","efa1b1","6ab4ff","b397f2","ff8b67","70dcc7","e9aa4a","79acea","fa8275","ffe18a"]
var pieces: Array = []
var lamp: MeshInstance3D
var ripple: MultiMeshInstance3D
var light_color: Color
var top := 2.45
var kind := ""
var pad := 0
var _open := 1.0
var _crown: MultiMeshInstance3D

func _piece(at: Vector3, size: Vector3, tint: Color, yaw := 0.0, lean := 0.0) -> void:
	pieces.append([Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, lean) * Basis.from_scale(size), at), tint])

func _finish() -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var cube := BoxMesh.new()
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.roughness = 0.93
	cube.material = surface
	batch.mesh = cube
	batch.instance_count = pieces.size()
	for i in pieces.size():
		batch.set_instance_transform(i, pieces[i][0])
		batch.set_instance_color(i, pieces[i][1])
	var model := MultiMeshInstance3D.new()
	model.multimesh = batch
	add_child(model)
	pieces.clear()
	return model

func build(code: String, slot: int, chapter: int) -> void:
	kind = code
	pad = slot
	light_color = Color(COLORS[chapter] if pad == 0 else PETALS[slot])
	if code == "P":
		_flower()
		return
	var stone := Color("38485e").lerp(light_color, 0.12)
	var wood := Color("86543e")
	var ivory := Color("ffe6ad")
	var leaf := Color("418462")
	for i in 12:
		var angle := i * TAU / 12
		var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
		_piece(axis * 1.53 + Vector3.UP*0.09, Vector3(0.35,0.22,0.48), stone.lightened(0.06*(i%3)), angle)
		if i % 2 == 0: _piece(axis * 1.53 + Vector3.UP*0.23, Vector3(0.24,0.09,0.32), light_color, angle)
	if pad != 0:
		# Distinguish the petals by count as well as tint.
		top = 1.9 + 0.27 * slot
		_piece(Vector3.UP*0.5, Vector3(0.18,1.8,0.19), leaf)
		for i in 6:
			var angle := i*TAU/6
			var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
			_piece(axis*0.38 + Vector3.UP*(1.12 + (i%2)*0.1), Vector3(0.56,0.18,0.42), light_color, angle, -0.3)
		for i in slot:
			_piece(Vector3.UP*(1.5+i*0.32),Vector3(0.58,0.18,0.58),ivory,0.78)
	elif code in ["H","L","G","D","K","F"]:
		top = 1.95
		for i in 9:
			var angle := i*TAU/9
			var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
			for j in 3:
				_piece(axis*(0.6+j*0.1) + Vector3.UP*(0.09 + j*0.19),Vector3(0.33,0.26,0.70), wood.lightened(0.09*j) if code in ["H","K"] else leaf.lightened(0.08*j),angle)
		if code == "H":
			for i in 5:
				var r: float = [0.52,0.78,0.83,0.66,0.4][i]
				_piece(Vector3.UP*(0.42+i*0.22),Vector3(r,0.24,r),ivory if i!=2 else light_color,0.3)
		elif code != "K":
			for i in 8:
				var angle := i*TAU/8
				var axis := Vector3.RIGHT.rotated(Vector3.UP, angle)
				_piece(axis*0.45+Vector3.UP*0.8,Vector3(0.85,0.29,0.35),light_color.lightened(i%2*0.18),angle,-0.65)
			_piece(Vector3.UP*1.05,Vector3(0.62,0.48,0.62),ivory,0.78)
	elif code in ["B","J","V","S","W","N"]:
		top = 2.95
		for side in [-1,1]:
			for i in 5:
				_piece(Vector3(side * (0.50 + i*0.16),0.26+i*0.48,0),Vector3(0.52,0.56,0.45),stone.lightened(0.07*i))
			_piece(Vector3(side*1.29,2.52,0),Vector3(0.29,0.89,0.33),ivory,0,side*0.28)
		_piece(Vector3.UP*1.18,Vector3(1.45,0.83,0.66),wood)
		_piece(Vector3.UP*1.29,Vector3(0.91,0.58,0.80),light_color)
		_piece(Vector3.UP*1.29,Vector3(0.29,0.57,0.85),stone.darkened(0.5))
	else:
		top = 3.18
		for side in [-1,1]:
			for i in 6:
				_piece(Vector3(side*(1.18-maxi(i-3,0)*0.26),0.15+0.45*i,0),Vector3(0.49,0.49,0.67),stone.lightened((i%3)*0.08))
			_piece(Vector3(side,0.52,0),Vector3(0.76,0.19,0.82),light_color)
			_piece(Vector3(side*0.85,2.03,0),Vector3(0.14,0.76,0.19),ivory)
		_piece(Vector3.UP*2.65,Vector3(1.54,0.45,0.65),wood)
		_piece(Vector3.UP*2.65,Vector3(0.48,0.48,0.68),light_color)
	_finish()
	lamp = MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = light_color
	mesh.material = mat
	lamp.mesh = mesh
	lamp.rotation.z = PI/4
	add_child(lamp)

# Side blossoms share their pigments with the three pollinators. Recessed
# leaves stay planted when the bloom folds. Only the crown changes shape.
func _flower() -> void:
	var center := pad == 0
	light_color = Color("ff993c") if center else preload("res://world/fauna/lightwing.gd").TINT[pad-1]
	var n := 11 if center else 7
	var radius := 1.46 if center else 0.87
	var height := 1.28 if center else 1.05
	var up := Vector3.UP
	var leaf := Color("22715a")
	_piece(up*height*0.49,Vector3(0.18,height,0.18),leaf)
	for i in n:
		var angle := i*TAU/n
		var axis := Vector3.RIGHT.rotated(up,angle)
		for j in 3:
			var spot := axis * radius*(0.19+j*0.25) + up*(0.12+0.07*j+0.12*(i%2))
			_piece(spot,Vector3(0.39,0.14,0.44 if j==1 else 0.29)*radius,leaf.lightened(j*0.09),angle,-0.23)
	_finish()
	for i in n:
		var angle := i*TAU/n + 0.25
		var axis := Vector3.RIGHT.rotated(up,angle)
		var petal := light_color.lightened(0.09 * (i%2))
		var y := 0.085*(i%2)
		for j in 4:
			var tint := petal.darkened(0.32) if j==0 else petal.lightened(0.19*(j-1))
			var width := 0.41 if j in [1,2] else 0.24
			var spot: Vector3 = axis*(0.25+0.21*j) + up*(y + [0.0,0.09,0.23,0.29][j])
			_piece(spot*radius,Vector3(0.27,0.14,width)*radius,tint,angle,-0.32)
		_piece(axis*radius*0.30+up*0.16,Vector3(0.13,0.33,0.13),Color("ffc244"),angle,-0.2)
		_piece(axis*radius*0.33+up*0.34,Vector3.ONE*0.16,Color("fff9bd"),angle)
	_piece(up*0.09,Vector3(0.59,0.31,0.59)*radius,Color("ffc554"),0.77)
	_crown = _finish()
	_crown.position.y = height
	_open = 0.72 if center else 1.0
	top = height + 0.76
	lamp = MeshInstance3D.new()
	var pollen := BoxMesh.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("ffefac")
	pollen.material = glow
	lamp.mesh = pollen
	lamp.rotation.z = PI/4.0
	add_child(lamp)

func bloom(dt: float, clock: float, visited: int, circuit: bool) -> void:
	var center := pad == 0
	var picked := not center and (visited & (1 << pad)) != 0
	var count := int(bool(visited & 2)) + int(bool(visited & 4)) + int(bool(visited & 8))
	var target := (0.72 + 0.18*count) if center else (0.26 if picked else 1.0)
	_open = move_toward(_open,target,dt*1.95)
	_crown.scale = Vector3(_open,1.0+0.03*sin(clock*2.9),_open)
	_crown.rotation.y = 0.21*sin(clock*0.87+pad)
	scale.y = minf(1.0,0.13+_open)
	lamp.visible = center and (not circuit or count == 3)
	lamp.position.y = top + sin(clock*2.8)*0.13
	lamp.rotation.y = clock*1.3
	lamp.scale = Vector3.ONE*0.34

func animate(t: float, color: Color, lit: bool, scale_factor: float = 1.0) -> void:
	if ripple != null and scale_factor == 1.0: ripple.hide()
	lamp.position.y = top + sin(t*3.0)*0.15
	lamp.rotation.y = t*1.8
	lamp.scale = Vector3.ONE * (0.52 if lit else 0.22) * scale_factor
	var mat: StandardMaterial3D = lamp.mesh.material
	if mat.albedo_color != color: mat.albedo_color = color

func wave(progress: float, tint: Color) -> void:
	if ripple == null:
		ripple = MultiMeshInstance3D.new()
		var ring := MultiMesh.new()
		ring.transform_format = MultiMesh.TRANSFORM_3D
		var pebble := BoxMesh.new()
		var surface := StandardMaterial3D.new()
		surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pebble.material = surface
		ring.mesh = pebble
		ring.instance_count = 24
		for i in 24:
			var angle := i*TAU/24
			var axis := Vector3.RIGHT.rotated(Vector3.UP,angle)
			ring.set_instance_transform(i, Transform3D(Basis(Vector3.UP,angle)*Basis.from_scale(Vector3(0.045,0.12,0.17)),axis))
		ripple.multimesh = ring
		add_child(ripple)
	var radius := 0.65+(1.0-progress)*4.0
	ripple.scale = Vector3(radius,1.0,radius)
	ripple.position.y = 0.36
	ripple.multimesh.mesh.material.albedo_color = tint
	ripple.visible = progress>0.0

func hatchling() -> void:
	_piece(Vector3.UP*0.31,Vector3(0.62,0.53,0.84),Color("ffc068"))
	_piece(Vector3(0,0.66,-0.30),Vector3(0.64,0.57,0.54),Color("ffe49d"))
	for side in [-1,1]:
		_piece(Vector3(0.27*side,0.74,-0.55),Vector3(0.13,0.19,0.12),Color("312039"))
		_piece(Vector3(side*0.35,0.33,0.08),Vector3(0.17,0.35,0.54),Color("e27450"))
		_piece(Vector3(side*0.20,0.052,-0.13),Vector3(0.22,0.15,0.3),Color("df704a"))
	_piece(Vector3(0,0.58,-0.67),Vector3(0.26,0.15,0.22),Color("fa8141"))
	_piece(Vector3(0,1.0,-0.29),Vector3(0.16,0.26,0.32),Color("ff9060"))
	_finish()
