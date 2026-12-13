extends MultiMeshInstance3D
## A single batch for the existing workbench. Nothing here is an inventory
## item, a stock counter, a building footprint or an obstacle.
const Buffer = preload("res://core/multimesh_buffer.gd")
const TIMBER := Color("75422e")
const BEAM := Color("ac6637")
const REED := Color("edb663")
const LINEN := Color("fff0bf")
const DYE := Color("198884")
var _frames: Array[Transform3D] = []
var _colors: Array[Color] = []

func _init() -> void:
	name = "VillageWorkshop"
	for side in [-1.0, 1.0]:
		var x: float = side * 1.19
		_piece(Vector3(x, 1.27, 0), Vector3(0.15, 2.64, 0.15), TIMBER)
		_piece(Vector3(x, 2.66, 0), Vector3(0.18, 0.17, 0.18), REED)
		for y in [0.18, 1.78, 2.17]:
			_piece(Vector3(x, y, 0), Vector3(0.21, 0.11, 0.21), REED)
		for end in [-1.0, 1.0]:
			_piece(Vector3(x, 1.95, end * 0.36), Vector3(0.12, 0.10, 0.90), BEAM, end * 0.61)
			_piece(Vector3(x * 0.75, 0.29, end * 0.29), Vector3(0.17, 0.68, 0.15), TIMBER)
		# Two hanging pennants, tipped with the same warm edge as the cloth.
		_piece(Vector3(x * 1.32, 1.57, 0.04), Vector3(0.49, 0.91, 0.07), DYE)
		_piece(Vector3(x * 1.32, 1.14, 0.04), Vector3(0.51, 0.11, 0.09), LINEN)
		_piece(Vector3(x * 1.32, 1.49, 0.04), Vector3(0.18, 0.18, 0.10), REED, 0.0, PI / 4.0)
		# Ridged fabric, alternating red panels and a narrow woven border.
		for column in range(-5, 6):
			var cloth := Color("cf5535") if column % 2 == 0 else Color("ea7040")
			if absi(column) == 4: cloth = LINEN
			var offset: float = column * 0.29
			_piece(Vector3(offset, 2.03, side * 0.41), Vector3(0.292, 0.11, 1.04), cloth, side * 0.61)
			_piece(Vector3(offset, 1.68, side * 0.83), Vector3(0.288, 0.16, 0.10), cloth.darkened(0.09))
			_piece(Vector3(offset, 1.59, side * 0.83), Vector3(0.288, 0.06, 0.11), REED)
	_piece(Vector3(0, 2.36, 0), Vector3(3.49, 0.13, 0.14), TIMBER)
	_piece(Vector3(0, 2.0, 0), Vector3(3.78, 0.10, 0.12), BEAM)
	for i in range(-1, 2):
		_piece(Vector3(0, 0.62, i * 0.296), Vector3(2.28, 0.14, 0.284), REED if i == 0 else BEAM)
	_piece(Vector3(-0.49, 0.70, 0.08), Vector3(0.65, 0.04, 0.80), DYE)
	_piece(Vector3(-0.49, 0.53, 0.46), Vector3(0.65, 0.34, 0.04), DYE)
	_piece(Vector3(-0.49, 0.40, 0.46), Vector3(0.67, 0.05, 0.05), LINEN)
	# A dyed mat, two tall standards and a carved sun in the gable
	# distinguish the community workbench from loose supplies.
	for i in range(-5, 6):
		var x := i * 0.31
		_piece(Vector3(x, 0.04, 0.24), Vector3(0.31, 0.07, 1.77), BEAM if i % 2 else BEAM.darkened(0.16))
		_piece(Vector3(x, 0.09, 0.64), Vector3(0.31, 0.035, 0.72), DYE if absi(i) != 4 else REED)
		_piece(Vector3(x, 0.12, 0.95), Vector3(0.15, 0.03, 0.14), LINEN)
	for side in [-1, 1]:
		var x: float = side * 1.81
		_piece(Vector3(x, 1.65, -0.54), Vector3(0.12, 3.32, 0.12), TIMBER)
		_piece(Vector3(x, 3.35, -0.54), Vector3(0.19, 0.19, 0.19), REED)
		for j in 5:
			var offset: float = x + side * (0.17 + j * 0.225)
			var height := 0.75 - j * 0.09
			_piece(Vector3(offset, 3.16 - 0.5 * height - j * 0.068, -0.54 + 0.10 * sin(j * 1.65)),
				Vector3(0.24, height, 0.14), LINEN if j == 1 else DYE)
		_piece(Vector3(x, 0.22, -0.54), Vector3(0.36, 0.42, 0.36), Color("705040"))
		_piece(Vector3(x, 0.40, -0.54), Vector3(0.27, 0.15, 0.27), REED)
	_piece(Vector3(0, 2.09, 0.52), Vector3(0.55, 0.55, 0.14), DYE, 0, PI / 4.0)
	_piece(Vector3(0, 2.11, 0.61), Vector3(0.32, 0.32, 0.13), LINEN, 0, PI / 4.0)
	_piece(Vector3(0, 2.11, 0.69), Vector3(0.17, 0.17, 0.10), REED)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	multimesh.mesh = unit
	multimesh.instance_count = _frames.size()
	multimesh.buffer = Buffer.pack(_frames, _colors)
	_frames.clear()
	_colors.clear()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.91
	material_override = finish

func _piece(center: Vector3, extent: Vector3, tint: Color, pitch: float = 0.0, roll: float = 0.0) -> void:
	var pose := Basis.from_euler(Vector3(pitch, 0.0, roll)).scaled_local(extent)
	_frames.append(Transform3D(pose, center))
	_colors.append(tint)
