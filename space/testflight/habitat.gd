extends Node3D
## Surface props are seeded by a body-fixed grid, never by frame or ship speed.
## A few instanced meshes cover the moving neighbourhood. Only sturdy objects
## in walking range enter the collision list.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const Horizon = preload("res://space/testflight/horizon_props.gd")
const Clearance = preload("res://space/testflight/landing_clearance.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
var field: RefCounted
var climate: int
var shades: Array
var streams: Array[MultiMesh] = []
var last := Vector3.ZERO
var parked := Vector3.ZERO
var rng := RandomNumberGenerator.new()
var rows: Array = []
var obstacles: Array[Vector4] = []
var _dense := false
var _far := Horizon.new()
var _close := Node3D.new()

func setup(body: Dictionary, colors: Array) -> void:
	add_child(_far)
	add_child(_close)
	_far.setup(body,colors)
	field=body.field
	climate=body.climate
	shades=colors
	rng.seed=field.seed
	for mesh in [_tree(false),_tree(true),_boulder(false),_boulder(true),_tuft(),_arch(),_reef()]:
		var source: MeshInstance3D = mesh.bake(self)
		var draw := MultiMeshInstance3D.new()
		var stream := MultiMesh.new()
		stream.transform_format=MultiMesh.TRANSFORM_3D
		stream.mesh=source.mesh
		draw.material_override=source.material_override
		draw.multimesh=stream
		_close.add_child(draw)
		source.free()
		streams.append(stream)
		rows.append([])

func refresh(focus: Vector3, vessel: Vector3, walk: RefCounted, high: bool) -> void:
	if not visible: return
	_far.update(focus,high)
	_close.visible=not high
	if high: return
	if not _dense or focus.distance_to(last)*field.radius>18 or parked!=vessel:
		_dense = true
		last=focus
		parked=vessel
		obstacles.clear()
		for row: Array in rows: row.clear()
		var loc := Cube.from_direction("",[focus.x,focus.y,focus.z])
		_cells(loc,Clearance.STEP,17,false)
		_cells(loc,3.3,15,true)
		for item: Dictionary in field.sites:
			var p: Vector3 = item.up*field.radius
			obstacles.append(Vector4(p.x,p.y,p.z,field.Expedition.CORE))
		for i in streams.size():
			var stream := streams[i]
			var xs: Array = rows[i]
			stream.instance_count=xs.size()
			for k in xs.size(): stream.set_instance_transform(k,xs[k])
	walk.obstacles=obstacles

func _cells(loc: Dictionary, spacing: float, half: int, small: bool) -> void:
	var r: float = field.radius
	var u := roundi(loc.u*r/spacing)
	var v := roundi(loc.v*r/spacing)
	for y in range(v-half,v+half+1):
		for x in range(u-half,u+half+1):
			rng.seed = hash(Vector4i(x,y,int(loc.face)+int(small)*6,field.seed))
			var chance := rng.randf()
			if chance>(0.62 if small else 0.53): continue
			var dir := Cube.vector(Cube.direction(loc.face,(x+rng.randf_range(-0.4,0.4))*spacing/r,
				(y+rng.randf_range(-0.4,0.4))*spacing/r))
			var dist := dir.distance_to(last)*r
			var here := dir.distance_to(parked)*r
			if dist>(48.0 if small else 157.0) or dir.distance_to(Vector3.UP)*r<10.7: continue
			if here<(3.6 if small else 7.2): continue
			if not small and field.reserved(dir): continue
			var value: float = field.value(dir)
			var wet: bool = value < 0.486 and not field.dry
			var kind := 2
			var scale := rng.randf_range(0.64,1.43)
			if small:
				if wet: continue
				if field.dry or value>0.72 or chance<0.109:
					kind=2 if chance>0.067 else 3
					scale *= 0.16
				else: kind=4
			else:
				kind=Clearance.large_kind(field.dry,climate,value,chance,here)
				if kind<0: continue
				if kind==6: scale*=0.66
				elif kind==2 and chance>0.32: scale*=0.58
			var basis := Cube.frame(dir).rotated(dir,rng.randf()*TAU).scaled(Vector3.ONE*scale)
			var pos: Vector3 = dir*(r+field.height(dir,value)-(0.069 if small else 0.23)*scale)
			rows[kind].append(Transform3D(basis,pos))
			if not small and dist<42.0 and not wet:
				var p := dir*r
				if kind==5:
					for side in [-1,1]:
						var q: Vector3 = p+basis.x*3.35*side
						obstacles.append(Vector4(q.x,q.y,q.z,scale+0.29))
				else:
					var rad := (0.46 if kind<2 else 1.12)*scale+0.30
					obstacles.append(Vector4(p.x,p.y,p.z,rad))

func _tree(wide: bool) -> RefCounted:
	var b := Batch.new()
	var trunk := Color("754633") if climate!=3 else Color("4a4b67")
	var leaf := Color(shades[4])
	var tips := Color(shades[3])
	b.block(Vector3(0,2.1,0),Vector3(0.67,5.1,0.69),trunk)
	for j in 4:
		var frame := Basis(Vector3.UP,PI*0.5*j)
		b.block(frame*Vector3(0.49,0.37,0),Vector3(0.86,1.76,0.35),trunk.darkened(0.14),frame*Basis(Vector3.BACK,0.35))
	if not wide:
		for i in 6:
			var width := 4.45-i*0.626
			var tone := leaf.lerp(tips,0.05+0.071*i)
			if climate==3: tone = tone.lerp(Color("e5faff"),0.6)
			b.block(Vector3(0,2.5+i*0.86,0),Vector3(width,1.22,width*0.84),tone)
			b.block(Vector3(0,2.78+i*0.86,0),Vector3(width*0.73,1.17,width*1.14),tone.lightened(0.04))
	else:
		for i in 5:
			var f := Basis(Vector3.UP,i*TAU/5.0)
			var p := f*Vector3(1.46,4.4+0.7*(i%2),0)
			b.block(f*Vector3(0.83,3.45,0),Vector3(2.11,0.41,0.49),trunk,f*Basis(Vector3.BACK,0.49))
			b.block(p,Vector3(2.84,1.48,2.65),leaf.lerp(tips,0.2+i*0.048))
			b.block(p+Vector3.UP*0.91,Vector3(2.17,0.73,2.3),tips.lerp(leaf,0.44))
		b.block(Vector3(0,5.99,0),Vector3(2.95,1.48,2.75),tips.lerp(leaf,0.29))
	return b

func _boulder(crystal: bool) -> RefCounted:
	var b := Batch.new()
	for i in 5:
		var a := i*TAU/5.0
		var p := Vector3(cos(a),0,sin(a))*0.61
		var frame := Basis(Vector3.UP,-a)
		var stone := Color(shades[4]).lerp(Color("64545c"),0.48)
		if crystal:
			var tint := Color(shades[6]).lerp(Color("81ffe4"),0.22+0.07*i)
			frame = frame*Basis(Vector3.BACK,-0.16-0.09*(i%3))
			var h := 1.9+(i%3)*1.12
			b.block(p+frame.y*(h*0.39),Vector3(0.64,h,0.69),tint.darkened(0.14*i),frame)
			b.block(p+frame.y*(h*0.89),Vector3(0.44,0.47,0.46),tint.lightened(0.42),frame)
		else:
			var h := 1.45+(i%3)*0.68
			b.block(p+Vector3.UP*(h*0.21),Vector3(1.45,h,1.47),stone.lightened(0.035*i),frame)
			b.block(p+Vector3.UP*(h*0.74),Vector3(1.23,0.27,1.2),stone.lightened(0.19),frame)
	return b

func _tuft() -> RefCounted:
	var b:=Batch.new()
	for i in 7:
		var f:=Basis(Vector3.UP,i*2.39)
		var p:=f*Vector3(0.45,0,0)
		var h:=0.31+float(i%4)*0.13
		b.block(p+Vector3.UP*h*0.38,Vector3(0.16,h,0.15),Color(shades[4]).lerp(Color(shades[3]),0.19+i*0.1),f*Basis(Vector3.BACK,-0.21))
		if i<2: b.block(p+Vector3.UP*h*0.93,Vector3(0.25,0.19,0.27),Color("ffb955") if climate!=1 else Color("79ffed"))
	return b

func _arch() -> RefCounted:
	var b := Batch.new()
	for side in [-1,1]:
		for i in 10:
			var shade := Color(shades[4]).lerp(Color("b16857"),0.39).lightened(float(i%4)*0.048)
			var offset := 3.35-0.30*maxf(0,i-5)
			b.block(Vector3(side*offset,i*1.23-0.24,0),Vector3(2.23+0.32*cos(i),1.53,2.65+0.49*sin(i)),shade)
	b.block(Vector3(0,11.45,0),Vector3(6.11,1.24,2.81),Color(shades[2]).darkened(0.24))
	b.block(Vector3(0,12.25,0),Vector3(5.43,0.57,2.44),Color(shades[3]))
	return b

func _reef() -> RefCounted:
	var b := Batch.new()
	for i in 3:
		var p := Vector3(i*0.63-0.64,0,0.68*sin(i*1.82))
		b.block(p,Vector3(1.15,1.67+i*0.37,1.23),Color(shades[1]).darkened(0.44))
		b.block(p+Vector3.UP*(0.89+i*0.19),Vector3(0.98,0.38,1.17),Color(shades[2]))
	return b
