extends Node3D
## A compact drawing of each catalog body in the test range. Reuse its
## continental field. Pads and scenery exist here only, never in campaign data.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Surface = preload("res://world/space/planet_surface.gd")
const Land = preload("res://space/testflight/world_shell.gdshader")
const N := 44
const BIOMES := [
	["103872","13a9b5","ecd58b","83ba5d","28735c","e8eeed","5fc8ff"],
	["4f263c","bb5442","ffcd84","de874b","984136","ffdeb5","ff9d59"],
	["303047","53546e","797c9b","9292ae","605b81","f0e2da","9d9cdb"],
	["184c83","46a5c4","f1faf9","a5dee7","437898","f8feff","9cdafa"],
	["262559","8f4e91","f29b89","be6193","563c81","f7bac0","ed80ba"],
	["13435c","159884","efbd75","db9a4f","955634","fff1c8","ffbb84"]
]
var model: Dictionary
var field: RefCounted
var shades: Array
var cloud := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()

func build(body: Dictionary) -> void:
	model = body
	position = body.center
	rng.seed = int(model.seed)
	field = Surface.new({"radius":body.radius,"seed":body.seed,"terrain_revision":1})
	cloud.seed = int(body.seed)+111
	cloud.frequency = 4.1
	cloud.fractal_octaves = 3
	shades = BIOMES[body.climate]
	_globe()
	if body.rings: _rings()
	_outpost()

func _value(d: Vector3) -> float:
	var rough: float = field.height_at(d) / (float(model.radius) * 0.065)
	var range_m := (d - Vector3.UP).length()*float(model.radius)
	var mix_in := smoothstep(13.0,43.0,range_m)
	return lerpf(0.60, clampf(0.48+rough*0.28, 0.02, 0.98), mix_in)

func _rise(d: Vector3, v: float) -> float:
	var ground := clampf((v-0.50)*17.0,0.0,6.9)
	var gap := (d-Vector3.UP).length()*float(model.radius)
	if gap >= 26.0: return ground
	var flat := (float(model.radius)+2.32)/d.y - float(model.radius)
	return lerpf(flat,ground,smoothstep(12.0,26.0,gap))

func _globe() -> void:
	var land := Batch.new()
	var r: float = model.radius
	for face in 6:
		var offset := land.points.size()
		for y in N+1:
			for x in N+1:
				var up := Cube.vector(Cube.direction(face, -1.0+2.0*x/N, -1.0+2.0*y/N))
				var v := _value(up)
				land.points.append(up*(r+_rise(up,v)))
				land.colors.append(Color(v,clampf(cloud.get_noise_3dv(up)*0.46+0.52,0.0,1.0),0))
				land.normals.append(up)
		for y in N:
			for x in N:
				var i := offset+y*(N+1)+x
				land.indices.append_array([i,i+N+1,i+1,i+1,i+N+1,i+N+2])
	var shell := land.bake(self)
	var skin := ShaderMaterial.new()
	skin.shader = Land
	var names := ["deep","shallows","coast","plains","hills","peak","haze"]
	for idx in names.size(): skin.set_shader_parameter(names[idx], Color(shades[idx]))
	skin.set_shader_parameter("clouds", 0.0 if model.kind=="moon" else 0.93)
	shell.material_override = skin
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _rings() -> void:
	var dust := Batch.new()
	var tilt := Basis(Vector3.BACK, -0.29) * Basis(Vector3.RIGHT,0.15)
	for row in 24:
		if row in [2,3,7,10,16,17,21]: continue
		var radius := float(model.radius) * (1.22 + row*0.027)
		var tint := Color(shades[2]).lerp(Color(shades[6]),rng.randf_range(0.04,0.51)).darkened(rng.randf_range(0.06,0.58))
		var off := dust.points.size()
		for i in 121:
			var ray := tilt * Vector3(cos(TAU*i/120.0),0,sin(TAU*i/120.0))
			for j in 2:
				dust.points.append(ray*(radius + j*float(model.radius)*0.026))
				dust.normals.append(tilt.y)
				dust.colors.append(tint)
			if i != 120:
				var k := off + i*2
				dust.indices.append_array([k,k+1,k+2,k+1,k+3,k+2])
	dust.bake(self, true, true)

func _outpost() -> void:
	var base := Node3D.new()
	add_child(base)
	base.position.y = float(model.radius)+2.7
	var ground := Batch.new()
	var beacon := Batch.new()
	var metal := Color("364962")
	var pale := Color("e4e6d9")
	var brass := Color("ffac3a")
	var light := Color("95f8ff")
	for j in range(-7,8):
		var length := 15.0 - maxf(0.0,absf(j)-4.0)*2.0
		ground.block(Vector3(0,-0.41,j),Vector3(length,0.78,0.99),metal.lightened(0.14 if j%2==0 else 0.17))
		for s: int in [-1,1]:
			ground.block(Vector3((length*0.5-0.22)*s,-0.01,j),Vector3(0.43,0.05,0.99),brass if j%3!=0 else pale)
			if absi(j)<5:
				ground.block(Vector3(3.9*s,0,j),Vector3(0.16,0.025,0.94),pale)
				ground.block(Vector3(3.2*s,0,j),Vector3(0.38,0.025,0.48),brass if absi(j)==4 else metal)
			if j%3==0:
				beacon.block(Vector3((length*0.5-0.71)*s,0,j),Vector3(0.28,0.08,0.58),light)
	for j: int in [-1,1]:
		ground.block(Vector3(0,0,4.5*j),Vector3(7.92,0.05,0.22),pale)
		for k in 6:
			ground.block(Vector3((0.2+0.29*k)*j,0, -3.76+k*0.21),Vector3(0.34,0.058,0.42),brass)
		# Two beacons flank the approach. Nothing protrudes into its corridor.
		var pole := Vector3(6.6*j,0,-3.6)
		ground.block(pole+Vector3.UP*0.49,Vector3(0.48,1.16,0.48),metal)
		ground.block(pole+Vector3.UP*1.65,Vector3(0.19,1.42,0.19),brass)
		beacon.block(pole+Vector3.UP*2.39,Vector3(0.28,0.54,0.28),light)
	ground.bake(base)
	beacon.bake(base,true)
	_scatter()

func _scatter() -> void:
	var growth := Batch.new()
	var r := float(model.radius)
	for i in 380:
		var a := rng.randf_range(0,TAU)
		var gap := rng.randf_range(10.2,54.0)
		var up := Vector3(sin(a)*gap,r,cos(a)*gap).normalized()
		var value := _value(up)
		if value < 0.506: continue
		var pos := up*(r+_rise(up,value)-0.58)
		var frame := Basis.looking_at(Vector3.FORWARD.slide(up).normalized(),up)
		var h := rng.randf_range(0.35,1.0)
		if model.climate == 0 and i%3==0:
			growth.block(pos+up*h, Vector3(0.46,3.8,0.46)*h, Color("754a34"),frame)
			for k in 4:
				var size := Vector3(2.4-k*0.47,1.15,2.4-k*0.47)*h
				growth.block(pos+up*(2.2+k*0.88)*h,size,Color(shades[4]).lerp(Color(shades[3]),k*0.20),frame)
		else:
			var tint := Color(shades[4]).lerp(Color(shades[2]),rng.randf_range(0.08,0.70))
			var tall := 1.65 if i%7 else 3.78
			growth.block(pos+up*(0.46*tall*h),Vector3(1.48,tall,1.26)*h,tint,frame)
			if i%7==0:
				growth.block(pos+up*(tall*h),Vector3(0.89,0.57,0.88)*h,tint.lightened(0.21),frame)
	growth.bake(self)
