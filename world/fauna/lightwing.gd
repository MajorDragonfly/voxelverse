extends RefCounted
## A shared swallowtail silhouette. Each letter in the wing pattern is a solid
## voxel. Its alpha channel selects dyed scales or the light-bearing patches.
const Voxels = preload("res://world/visuals/scenery/resource_voxel_mesh.gd")
const TINT := [Color("22e6e2"), Color("ff717f"), Color("af89ff")]
const CELL := Vector3(0.054, 0.051, 0.054)
const INK := Color("182544")
const DEEP := Color("314777")
const CREAM := Color("fff3cf")
const LAMP := Color("fff4ab", 0.0)
const DYE := Color(1.0, 1.0, 1.0, 0.5)
const WING := [
	"           xx",
	"         xxtx",
	"      xxxttlx",
	"   xxxttllltx",
	" xxdtllttttx",
	"xdtllttdwdtx",
	"xtttttdwlwdx",
	"xttddttdwdx",
	"xddlltttdx",
	"xtttddxxx",
	"xlltttdx",
	"xdttlltdx",
	" xdttttlx",
	"  xxdtlx",
	"    xxx",
]
static var _mesh: ArrayMesh

static func mesh() -> ArrayMesh:
	if _mesh != null: return _mesh
	var cells := {}
	var palette := {"x":INK, "d":DEEP, "t":DYE, "l":LAMP, "w":CREAM}
	# The head looks down -Z. Stocky thorax, ivory belly and two tapering tails.
	for z in range(-6, 8):
		var radius := 3 if z >= -5 and z <= 1 else 2 if z <= 4 else 1
		var height := 3 if z >= -5 and z <= -2 else 2 if z <= 3 else 1
		for x in range(-radius, radius+1):
			for y in range(-height, height+1):
				if absi(x) + absi(y) >= radius + height and radius > 1: continue
				var tint := CREAM if y < 0 else DEEP
				if y > 0 and absi(x) <= 1: tint = DYE
				if z in [2,5] and y >= 0: tint = LAMP
				cells[Vector3i(x,y,z)] = tint
	for side in [-1,1]:
		for row in WING.size():
			for col in WING[row].length():
				var mark: String = WING[row][col]
				if mark != " ":
					cells[Vector3i((3+col)*side,0,row-6)] = palette[mark]
		for y in range(0,3):
			for z in range(-5,-3):
				cells[Vector3i(3*side,y,z)] = INK
			cells[Vector3i(2*side,y,-6)] = INK
		cells[Vector3i(3*side,2,-5)] = Color.WHITE
		cells[Vector3i(2*side,2,-6)] = Color.WHITE
		for i in 4:
			cells[Vector3i((2+i)*side,3+i,-3+i)] = DEEP if i < 3 else LAMP
		for i in 10:
			var x: int = 1 + floori(i*0.42)
			cells[Vector3i(x*side,0,8+i)] = DEEP if i < 7 else DYE
			cells[Vector3i((x+1)*side,0,8+i)] = LAMP if i >= 7 else DYE
	cells[Vector3i(0,0,-7)] = Color("ff9856")
	_mesh = Voxels.materialize(Voxels.surface_data(cells, CELL))
	var pigment := ShaderMaterial.new()
	pigment.shader = preload("res://world/fauna/lightwing.gdshader")
	_mesh.surface_set_material(0,pigment)
	return _mesh
