extends Node3D
## One landmark per persistent address. Scenery is batched once per local
## world. Only nearby constellations move, in their own surface frame.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const TINT := {"BLOOM":"ffdf63","VENT":"ff8738","HARP":"df9dff","FROST":"71faff","SAIL":"ff9ac6","TIDE":"43ffcd"}
var item: Dictionary
var ornament: MeshInstance3D
var lights: MeshInstance3D
var pollen: MeshInstance3D
var wave: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _body := Batch.new()
var _rim := Batch.new()
var _moving := Batch.new()
var _spark := Batch.new()
var _lift := 0.0
var _time := 0.0
var _opened := 0.0
var _color: Color

func setup(site: Dictionary, known: bool) -> void:
	item=site
	name="Signal"+site.kind
	basis=Cube.frame(site.up).rotated(site.up,(site.variant-0.5)*0.75)
	position=site.base
	_rng.seed=hash(site.id)
	_color=Color(TINT[site.kind])
	_opened=1.0 if known else 0.0
	_time=site.variant*TAU
	match site.kind:
		"BLOOM": _bloom()
		"VENT": _vent()
		"HARP": _harp()
		"FROST": _frost()
		"SAIL": _sails()
		"TIDE": _reef()
	_body.bake(self)
	_rim.bake(self,true)
	ornament=_moving.bake(self)
	lights=_spark.bake(self,true)
	var motes := Batch.new()
	var rings := Batch.new()
	for i in 58:
		var s := _rng.randf_range(0.048,0.158)
		var rot := Basis(Vector3.UP,i*2.4)
		var p := rot*Vector3(_rng.randf_range(2.1,7.3),_rng.randf_range(0.9,10.6),0)
		motes.block(p,Vector3(s,s*1.6,s),_color.lerp(Color.WHITE,_rng.randf()),rot)
		if i<36:
			var b := Basis(Vector3.UP,TAU*i/36)
			rings.block(b.x,Vector3(0.018,0.015,0.133),Color("94ffed"),b)
	pollen=motes.bake(self,true)
	wave=rings.bake(self,true)
	tick(0,known,0,0)
	_body=null
	_rim=null
	_moving=null
	_spark=null

func tick(dt: float, known: bool, scan: float, pulse: float) -> void:
	_time+=dt
	_opened=move_toward(_opened,1.0 if known else 0.0,dt*0.81)
	var open := smoothstep(0,1,_opened)
	var a := _time*0.38
	var h := _lift+open*1.9+0.19*sin(3*a)
	var rot := a*0.31+open*1.42
	match item.kind:
		"BLOOM","SAIL":
			ornament.scale=Vector3(1+open*.36,1.0+sin(2.2*a)*0.047,1+open*.36)
		"HARP":
			rot=sin(a)*0.51+open*PI
			ornament.rotation.z=a+open*TAU
		"VENT":
			h+=0.7*sin(a*7)
			ornament.scale.y=1.25+open*1.28+0.32*sin(a*8)
		"FROST","TIDE":
			rot=-a+open*2.36
			ornament.rotation.x=sin(a*1.26)*0.19
	ornament.position.y=h
	ornament.rotation.y=rot
	lights.transform=ornament.transform
	pollen.rotation.y=-a*0.61-2.0*open
	pollen.position.y=sin(a*2.7)*0.53+open
	wave.visible=scan>0 or pulse>0
	if not wave.visible: return
	var radius := 2.7+scan*3.1 if scan>0 else 4.0+(1-pulse)*14.0
	wave.scale=Vector3(radius,3.8,radius)
	wave.position.y=0.76+scan*10.0 if scan>0 else 0.7+pulse*5.0

func _bloom() -> void:
	_lift=10.4
	# Interlocking bark ridges, buttresses and two broken whorls of leaves.
	for i in 11:
		var t := TAU*i/11
		var b := Basis(Vector3.UP,t)
		var trunk := Color("503449").lerp(Color("b7643b"),_rng.randf())
		for j in 9:
			var twist := Basis(Vector3.UP,t+j*0.094)
			var radius := 0.88+0.046*(j-4)*(j-4)
			var p := twist*Vector3(radius,j*1.12-0.26,0)
			_body.block(p,Vector3(1.13,1.48,0.93),trunk,twist)
			if i%2==0 and j>1:
				_rim.block(p+twist.x*.57,Vector3(.09,.95,.084),Color("ffb440"),twist)
		_body.block(b.x*2.12-Vector3.UP*.43,Vector3(2.38,2.1,1.11),trunk,b)
	for i in 18:
		var b := Basis(Vector3.UP,i*2.4)
		var leaf := Color("007579").lerp(Color("67d879"),_rng.randf())
		var h := 4.5+float(i%3)*1.78
		var length := _rng.randf_range(0.77,1.04)
		for j in 6:
			var y := h+sin(j*0.62)*1.1
			var p := b*Vector3((1.67+j*1.08)*length,y,0)
			var width := 0.56+sin(j*.61)*1.83
			_body.block(p,Vector3(1.39,.53,width),leaf.lightened(.034*j),b)
			_body.block(p+Vector3.UP*.29,Vector3(1.22,.13,.21),Color("9ce680"),b)
			if j==5 and i%3!=0:
				var fall := _rng.randf_range(0.77,2.18)
				_body.block(p-Vector3.UP*fall*.5,Vector3(.12,fall,.12),Color("317a50"),b)
				_rim.block(p-Vector3.UP*fall,Vector3(.36,.61,.36),_color,b)
	for i in 16:
		var b := Basis(Vector3.UP,i*TAU/16)
		var tint := Color("f54340") if i%2 else Color("ff9226")
		for j in 5:
			var p := b*Vector3(0.76+j*(0.78 if i%2 else 1.07),0.18*j*j+float(i%2)*j*0.45,0)
			_moving.block(p,Vector3(1.3,1.28,1.04+sin(j*.73)*.86),tint.lerp(_color,j*.205),b)
			_spark.block(p+Vector3.UP*.66,Vector3(1.01,.14,.26),_color,b)
		_spark.block(b.x*1.41+Vector3.UP*2.2,Vector3(.26,4,.26),Color("fff0a7"),b)
		_moving.block(b.x*1.41+Vector3.UP*4.34,Vector3(.58,.68,.58),Color("ff6a24"),b)

func _vent() -> void:
	_lift=8.24
	for i in 14:
		var b := Basis(Vector3.UP,i*TAU/14)
		var h := _rng.randf_range(5.2,9.3)
		var dark := Color("39263d").lerp(Color("8e4150"),_rng.randf())
		_body.block(b.x*2.1+Vector3.UP*(h*.5-1),Vector3(1.57,h+2,1.18),dark,b)
		_rim.block(b.x*2.92+Vector3.UP*h*.61,Vector3(.1,h*.68,.18),_color,b)
		for j in 3:
			var q := b.x*(2.66+j*.68)+Vector3.UP*(h*.74-j*.79)
			_body.block(q,Vector3(.96,1.01,1.04),dark,b)
			_rim.block(q+Vector3.UP*.53,Vector3(.84,.16,.71),Color("ff5935"),b)
		var col := b.x*_rng.randf_range(.33,1.25)
		_moving.block(col,Vector3(.7,3.24,.67),Color("ff5927"),b)
		_spark.block(col+Vector3.UP*.71,Vector3(.63,_rng.randf_range(2.1,4.6),.65),Color("ffda63"),b)
		_spark.block(col*1.27+Vector3.UP*_rng.randf_range(2.3,3.7),Vector3.ONE*.28,_color,b)

func _harp() -> void:
	_lift=8.6
	for i in 9:
		var b := Basis(Vector3.UP,i*TAU/9)
		var h := _rng.randf_range(2.1,4.0)
		_body.block(b.x*1.69+Vector3.UP*(h*.5-.8),Vector3(1.7,h+2,1.24),Color("524778"),b)
		_rim.block(b.x*1.69+Vector3.UP*(h+.2),Vector3(1.3,.24,.93),_color,b)
	for i in 36:
		var b := Basis(Vector3.BACK,i*TAU/36)
		if i%9 in [0,1]: continue
		var p := Vector3.UP*8.6+b.x*6.38
		_body.block(p,Vector3(1.22,1.13,1.57),Color("44355e") if i%2 else Color("686099"),b)
		_rim.block(p+Vector3.BACK*.8,Vector3(.18,.93,.12),_color,b)
		_rim.block(p-b.x*.65,Vector3(.14,1.07,1.4),Color("ffdb88"),b)
		var q := b.x*3.98
		_moving.block(q,Vector3(.73,.65,.82),Color("ab92da"),b)
		_spark.block(q+Vector3.BACK*.46,Vector3(.46,.51,.12),Color("8affff"),b)
	for i in range(-2,3):
		_moving.block(Vector3.UP*i*.72,Vector3(3.35-absf(i),.84,3.35-absf(i)),Color("7d5497"),Basis(Vector3.UP,.76))
		_spark.block(Vector3(i*.65,0,1.87-absf(i)*.45),Vector3(.24,2.54-absf(i)*.55,.25),_color)

func _frost() -> void:
	_lift=10.2
	for i in 16:
		var b := Basis(Vector3.UP,i*2.4)
		var tilt := b*Basis(Vector3.FORWARD,_rng.randf_range(.14,.46))
		var h := _rng.randf_range(5.6,13)
		var p := b.x*1.23
		var blue := Color("1c539c").lerp(Color("46d8ef"),_rng.randf())
		_body.block(p+tilt.y*(h*.5-1),Vector3(1.62,h+2,1.51),blue,tilt)
		_rim.block(p+tilt.y*h*.73+tilt.x*.84,Vector3(.1,h*.48,.18),_color,tilt)
		for j in 3:
			_body.block(p+tilt.y*(h+.48*j),Vector3(1.34-j*.41,.59,1.26-j*.35),blue.lerp(Color.WHITE,.54+j*.2),tilt)
		_moving.block(b.x*5,Vector3(1,.74,.72),Color("2d9be4"),b)
		_spark.block(b.x*5.1+Vector3.UP*.62,Vector3(.44,.8,.44),_color,b)

func _sails() -> void:
	_lift=9.4
	for i in 7:
		var b := Basis(Vector3.UP,i*TAU/7)
		_body.block(b.x*1.31+Vector3.UP*3.52,Vector3(1.52,10.2,1.34),Color("5a274e"),b)
		for j in 8:
			var p := b.x*(1.79+.41*j)+Vector3.UP*(2+j*.81)
			_body.block(p,Vector3(.76,1.18,.66),Color("ab386a"),b)
			_rim.block(p+b.x*.42,Vector3(.15,.83,.21),_color,b)
		for j in 9:
			var p := b.x*(1.4+.46*j)+Vector3.UP*(.74*j-1.42)
			var width := .36+sin(j*.38)*2.12
			_moving.block(p,Vector3(.92,1.06,width),Color("cf2e7a").lerp(Color("ffcea2"),.113*j),b)
			_spark.block(p+b.x*.49,Vector3(.17,.8,.19),_color,b)

func _reef() -> void:
	_lift=7.6
	for i in 12:
		var b := Basis(Vector3.UP,i*2.4)
		var h := _rng.randf_range(3.0,8.0)
		var coral := Color("d54652").lerp(Color("ff9258"),_rng.randf())
		var pos := b.x*1.37
		_body.block(pos+Vector3.UP*(h*.5-.85),Vector3(1,h+1.93,1),coral,b)
		for j in 4:
			var tip := pos+b.x*(.58+j*.67)+Vector3.UP*(h*.82+j*.82)
			_body.block(tip,Vector3(1.03,1.27,.83),coral,b)
			var end := tip+b.z*(1 if j%2 else -1)
			_body.block(end,Vector3(.65,.76,1.6),coral,b)
			_rim.block(end+Vector3.UP*.62,Vector3(.61,.79,.64),_color,b)
		var q := b.x*4.65+Vector3.UP*sin(i*1.5)
		_moving.block(q,Vector3(.62,.54,1.31),Color("047487"),b)
		_spark.block(q+b.z*.68,Vector3(.91,.42,.4),_color,b)
