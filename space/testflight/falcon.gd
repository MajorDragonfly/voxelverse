extends Node3D
## Single loan ship. The nose points down local -Z. Fold the landing gear
## and shift thrust between the lift jets and the twin main engines.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const WHITE := Color("edf1e8")
const SHELL := Color("afc8cf")
const INK := Color("172438")
const METAL := Color("405365")
const ORANGE := Color("ff6726")
const GOLD := Color("ffc24a")
const GLASS := Color("135070")
const LIGHT := Color("b8ffff")
var gear := Node3D.new()
var floats := Node3D.new()
var jets: Array[Node3D] = []
var lifts: Array[Node3D] = []
var _time := 0.0

func _ready() -> void:
	var hull := Batch.new()
	var hot := Batch.new()
	var feet := Batch.new()
	add_child(gear)
	# Armoured keel and faceted canopy.
	hull.block(Vector3(0,-0.13,0), Vector3(1.28,0.66,3.46), INK)
	hull.block(Vector3(0,0.04,-0.32), Vector3(1.46,0.58,2.95), SHELL)
	hull.block(Vector3(0,0.20,0.34), Vector3(1.37,0.54,2.38), WHITE)
	for i in 6:
		var w := 1.24 - i * 0.141
		var z := -1.35 - i * 0.21
		hull.block(Vector3(0,0.017,z),Vector3(w,0.59-i*0.055,0.25), ORANGE if i == 4 else WHITE)
		hull.block(Vector3(0,0.32-i*0.027,z),Vector3(0.19,0.04,0.21), INK)
	for i in 9:
		var glass := sin(PI * (i+0.4) / 9.0)
		var y := 0.52 + glass * 0.42
		var z := -1.53 + 0.215 * i
		var w := 0.46 + glass * 0.45
		hull.block(Vector3(0,0.46,z),Vector3(w+0.10,0.32,0.22),INK)
		hull.block(Vector3(0,y-0.155,z),Vector3(w,0.33,0.22),METAL if i in [3,8] else GLASS)
		hull.block(Vector3(-0.25*w,y+0.013,z),Vector3(0.10,0.025,0.22),Color("68ccd6") if i in [1,2,4,5] else METAL)
	hull.block(Vector3(0,0.54,0.83),Vector3(0.79,0.23,1.15),ORANGE)
	hull.block(Vector3(0,0.38,1.46),Vector3(0.63,0.18,0.32),METAL)
	for i in 5: hull.block(Vector3(0,0.67,0.66+i*0.15),Vector3(0.48,0.046,0.067),INK)
	hull.block(Vector3(0,0.03,1.67),Vector3(1.07,0.53,0.32),METAL)
	hull.block(Vector3(0,0.03,1.85),Vector3(0.82,0.35,0.10),INK)
	for i in 4: hot.block(Vector3((i-1.5)*0.156,0.07,1.91),Vector3(0.106,0.061,0.035),GOLD)
	for side: int in [-1,1]:
		# Swept, stepped wings with navigation lights and outboard fins.
		for i in 13:
			var x := (0.53+i*0.17)*side
			var y := -0.02-i*0.012
			var z := 0.15+i*0.091
			var span := 2.58-i*0.13
			hull.block(Vector3(x,y,z),Vector3(0.18,0.24,span), METAL)
			hull.block(Vector3(x,y+0.128,z-0.066),Vector3(0.18,0.099,span-0.13),ORANGE if i in [7,8,11,12] else WHITE)
			hull.block(Vector3(x,y+0.14,z-span*0.5),Vector3(0.18,0.11,0.12),GOLD if i>9 else SHELL)
		var edge := Vector3(side*2.65,-0.07,1.47)
		hull.block(edge,Vector3(0.18,0.3,1.19),INK)
		hot.block(edge+Vector3(0,0,0.61),Vector3(0.115,0.14,0.04),Color("ff4d35") if side<0 else Color("4dffbb"))
		var pod := Vector3(side*1.14,0.06,0.68)
		hull.block(pod,Vector3(0.73,0.72,2.44),INK)
		hull.block(pod,Vector3(0.88,0.52,2.29),METAL)
		hull.block(pod+Vector3(0,0.29,-0.31),Vector3(0.69,0.29,1.99),WHITE)
		hull.block(pod+Vector3(0,0.41,-0.074),Vector3(0.71,0.11,0.35),ORANGE)
		hull.block(pod+Vector3(0,0.25,0.7),Vector3(0.62,0.3,0.45),SHELL)
		for j in 4:
			hull.block(pod+Vector3(0,0.45,-1.05+j*0.14),Vector3(0.5,0.06,0.08),METAL)
		for j in 7:
			var tip := pod+Vector3(side*(0.25+0.045*j),0.41+0.116*j,0.24+0.084*j)
			hull.block(tip,Vector3(0.128,0.121,0.88-0.073*j), ORANGE if j in [3,4,6] else WHITE)
			hull.block(tip+Vector3(0,0,-0.44+0.036*j),Vector3(0.13,0.12,0.09),INK)
		var exhaust := pod+Vector3(0,0,1.26)
		hull.block(exhaust,Vector3(0.71,0.63,0.45),METAL)
		hull.block(exhaust,Vector3(0.61,0.53,0.52),INK)
		hot.block(exhaust+Vector3(0,0,0.268), Vector3(0.48,0.4,0.06), Color("26cffa"))
		hot.block(exhaust+Vector3(0,0,0.312), Vector3(0.37,0.29,0.058),LIGHT)
		jets.append(_flame(exhaust+Vector3(0,0,0.34),false))
		for z in [-0.62,1.19]:
			var p := Vector3(0.59*side,-0.57,z)
			feet.block(p,Vector3(0.12,0.55,0.16),METAL)
			feet.block(p+Vector3(0,-0.28,0),Vector3(0.39,0.106,0.51),INK)
			feet.block(p+Vector3(0,-0.2,0),Vector3(0.22,0.07,0.23),ORANGE)
			lifts.append(_flame(Vector3(1.13*side,-0.25,z+0.25),true))
	hull.bake(self)
	hot.bake(self,true)
	feet.bake(gear)
	add_child(floats)
	floats.hide()
	var pontoons := Batch.new()
	for side: int in [-1,1]:
		var at:=Vector3(1.33*side,-0.79,0.12)
		pontoons.block(at,Vector3(0.74,0.46,3.43),INK)
		pontoons.block(at+Vector3.UP*0.11,Vector3(0.79,0.26,3.29),ORANGE)
		pontoons.block(at+Vector3.UP*0.24,Vector3(0.57,0.15,3.0),SHELL)
		for j: int in [-1,1]:
			pontoons.block(at+Vector3(-0.49*side,0.21,0.88*j),Vector3(1.35,0.16,0.18),METAL)
	pontoons.bake(floats)

func _flame(where: Vector3, vertical: bool) -> Node3D:
	var plume := Batch.new()
	for i in 5:
		var size := 0.34 - i * 0.053
		plume.block(Vector3(0,0,0.16+0.27*i),Vector3(size,size,0.29),[LIGHT,LIGHT,Color("65effa"),Color("35caff"),Color("368aff")][i])
	var jet := plume.bake(self,true)
	jet.position = where
	if vertical: jet.rotation.x = PI * 0.5
	return jet

func burn(dt: float, power: float, lift: float, wheels: float) -> void:
	_time += dt
	gear.position.y = (1.0-wheels) * 0.61
	gear.visible = wheels > 0.08
	for i in jets.size():
		jets[i].scale.z = maxf(0.004,power * (1.1 + sin(_time*46 + i)*0.09))
		jets[i].visible = power > 0.01
	for jet in lifts:
		jet.visible = lift > 0.02
		jet.scale.z = maxf(0.01,lift*(0.95+sin(_time*41)*0.12))
