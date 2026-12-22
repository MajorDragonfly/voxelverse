extends Node3D
## Jointed pressure suit with a smoked visor, chest controls and two air tanks.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const Hull = preload("res://space/testflight/falcon.gd")
const WHITE = Hull.WHITE
const GREY = Hull.SHELL
const INK = Hull.INK
const METAL = Hull.METAL
const ORANGE = Hull.ORANGE
var torso := Node3D.new()
var helmet := Node3D.new()
var thighs: Array[Node3D] = []
var shins: Array[Node3D] = []
var boots: Array[Node3D] = []
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var _pace := 0.0
var _swim := 0.0
var _tool := 0.0
var _rays := Node3D.new()
var _emitter: Node3D

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	joint.position=at
	parent.add_child(joint)
	return joint

func _ready() -> void:
	add_child(torso)
	_helmet()
	var b := Batch.new()
	var led := Batch.new()
	b.block(Vector3(0,0.07,0),Vector3(0.52,0.22,0.34),METAL)
	b.block(Vector3(0,0.18,0),Vector3(0.56,0.13,0.38),INK)
	b.block(Vector3(0,0.41,0),Vector3(0.566,0.39,0.355),WHITE)
	b.block(Vector3(0,0.55,0),Vector3(0.639,0.17,0.38),ORANGE)
	b.block(Vector3(0,0.39,-0.19),Vector3(0.36,0.21,0.065),METAL)
	b.block(Vector3(0,0.648,0),Vector3(0.44,0.10,0.34),INK)
	b.block(Vector3(0,0.36,0.25),Vector3(0.46,0.565,0.24),INK)
	b.block(Vector3(0,0.355,0.38),Vector3(0.39,0.49,0.085),GREY)
	b.block(Vector3(0,0.408,0.424),Vector3(0.32,0.24,0.058),METAL)
	for i in 3:
		b.block(Vector3(0,0.33+i*0.069,0.458),Vector3(0.256,0.04,0.011),INK)
		led.block(Vector3((i-1)*0.084,0.40,-0.228),Vector3(0.055,0.05,0.016),Hull.LIGHT if i!=0 else Hull.GOLD)
	led.block(Vector3(0,0.207,0.433),Vector3(0.252,0.053,0.033),Hull.LIGHT)
	for side: int in [-1,1]:
		b.block(Vector3(0.20*side,0.152,0),Vector3(0.083,0.097,0.395),ORANGE)
		b.block(Vector3(0.248*side,0.385,0.258),Vector3(0.096,0.412,0.157),ORANGE)
		b.block(Vector3(0.248*side,0.239,0.258),Vector3(0.109,0.052,0.163),WHITE)
		_limbs(side)
	b.bake(torso)
	led.bake(torso,true)
	_emitter=_pivot(elbows[1],Vector3(0.07,-0.27,0.14))
	var device := Batch.new()
	device.block(Vector3.ZERO,Vector3(.126,.255,.128),INK)
	device.block(Vector3(0,0,.065),Vector3(.092,.183,.034),ORANGE)
	device.bake(_emitter)
	var lens := Batch.new()
	lens.block(Vector3(0,-.132,0),Vector3(.102,.022,.097),Hull.LIGHT)
	lens.bake(_emitter,true)
	add_child(_rays)
	_rays.hide()
	var beams := Batch.new()
	for i in 28:
		var s := .012 if i%4 else .033
		beams.block(Vector3(0,0,-(i+.5)/28.0),Vector3(s,s,.026),Color("8efff6"))
	beams.bake(_rays,true)

func trace(hit: Vector3, progress: float) -> void:
	if progress<.09: return
	var origin := _emitter.to_global(Vector3(0,-.139,0))
	var ray := hit-origin
	if ray.length()<.1: return
	var b := Basis.looking_at(ray.normalized(),global_basis.y)
	_rays.global_transform=Transform3D(Basis(b.x,b.y,b.z*ray.length()),origin)
	_rays.show()

func _helmet() -> void:
	torso.add_child(helmet)
	helmet.position.y=0.885
	var b := Batch.new()
	var light := Batch.new()
	b.block(Vector3.ZERO,Vector3(0.56,0.405,0.48),WHITE)
	b.block(Vector3(0,0.212,0),Vector3(0.48,0.1,0.438),WHITE)
	b.block(Vector3(0,0.26,0.025),Vector3(0.39,0.053,0.32),GREY)
	b.block(Vector3(0,0.035,-0.191),Vector3(0.601,0.314,0.198),INK)
	b.block(Vector3(0,0.038,-0.207),Vector3(0.551,0.244,0.209),Color("0a314b"))
	b.block(Vector3(0,0.069,-0.315),Vector3(0.474,0.144,0.026),Color("14638a"))
	b.block(Vector3(0,0.11,-0.331),Vector3(0.382,0.051,0.021),Color("39a8b7"))
	b.block(Vector3(0,-0.169,-0.192),Vector3(0.442,0.088,0.174),GREY)
	light.block(Vector3(0.11,0.113,-0.346),Vector3(0.102,0.034,0.011),Hull.LIGHT)
	b.block(Vector3(0,0.013,0.244),Vector3(0.51,0.097,0.037),ORANGE)
	b.block(Vector3(0,-0.015,0.261),Vector3(0.26,0.127,0.026),METAL)
	light.block(Vector3(0,0.01,0.279),Vector3(0.153,0.026,0.012),Hull.GOLD)
	for side: int in [-1,1]:
		b.block(Vector3(0.296*side,0,0.035),Vector3(0.081,0.222,0.192),METAL)
		b.block(Vector3(0.34*side,0,0.035),Vector3(0.025,0.15,0.13),ORANGE)
	b.bake(helmet)
	light.bake(helmet,true)

func _limbs(s: int) -> void:
	var arm := _pivot(torso,Vector3(0.368*s,0.525,0))
	arms.append(arm)
	var b := Batch.new()
	b.block(Vector3(0,-0.12,0),Vector3(0.166,0.338,0.21),GREY)
	b.block(Vector3(0,0,0),Vector3(0.215,0.203,0.25),ORANGE)
	b.block(Vector3(0,-0.245,0),Vector3(0.18,0.116,0.19),INK)
	b.bake(arm)
	var elbow := _pivot(arm,Vector3(0,-0.282,0))
	elbows.append(elbow)
	b=Batch.new()
	b.block(Vector3(0,-0.137,0),Vector3(0.18,0.268,0.208),WHITE)
	b.block(Vector3(0,-0.22,0),Vector3(0.192,0.073,0.218),ORANGE)
	b.block(Vector3(0,-0.329,0),Vector3(0.152,0.157,0.19),METAL)
	b.bake(elbow)
	var leg := _pivot(self,Vector3(0.157*s,0.82,0))
	thighs.append(leg)
	b=Batch.new()
	b.block(Vector3(0,-0.155,0),Vector3(0.235,0.34,0.254),GREY)
	b.block(Vector3(0,-0.329,0),Vector3(0.24,0.14,0.25),INK)
	b.bake(leg)
	var shin := _pivot(leg,Vector3(0,-0.35,0))
	shins.append(shin)
	b=Batch.new()
	b.block(Vector3(0,-0.161,0),Vector3(0.225,0.31,0.236),WHITE)
	b.block(Vector3(0,-0.04,-0.094),Vector3(0.235,0.126,0.113),ORANGE)
	b.block(Vector3(0,-0.25,0),Vector3(0.249,0.059,0.255),METAL)
	b.bake(shin)
	var boot := _pivot(shin,Vector3(0,-0.33,0))
	boots.append(boot)
	b=Batch.new()
	b.block(Vector3(0,-0.04,-0.041),Vector3(0.245,0.16,0.36),METAL)
	b.block(Vector3(0,-0.103,-0.041),Vector3(0.266,0.068,0.399),INK)
	b.bake(boot)

func pose(w: RefCounted, dt: float, scan := 0.0) -> void:
	_rays.hide()
	_tool=move_toward(_tool,1.0 if scan>0 else 0.0,dt*5.7)
	_pace = lerpf(_pace,clampf(w.speed.length()/5.7,0,1),1.0-exp(-dt*12.0))
	_swim = move_toward(_swim,1.0 if w.wet else 0.0,dt*4.2)
	var airborne: float = smoothstep(0.01,0.27,w.lift)
	var phase: float = w.stride
	var cycle := cos(phase)
	var sway := _pace*(1.0-airborne)
	var shift := -0.035*absf(cycle)*sway
	var breath := 0.009*sin(w.elapsed*2.7)
	torso.position.y=0.811+shift+breath
	torso.rotation=Vector3(-0.15*sway,0.08*cycle*sway,0.043*sin(phase)*sway)
	helmet.rotation=Vector3(w.pitch*0.34+0.12*sway,0.06*sin(w.elapsed*1.4),0)
	for i in 2:
		var s := -1.0 if i==0 else 1.0
		var knee := (0.10+maxf(0.0,s*sin(phase))*0.91)*sway+airborne*(0.6+s*0.26)
		var upper := cycle*s*0.63*sway+0.43*knee+airborne*(0.25+s*0.41)
		thighs[i].position.y=0.82+shift
		thighs[i].rotation.x=upper
		shins[i].rotation.x=-knee
		boots[i].rotation.x=knee-upper
		arms[i].rotation=Vector3(-0.21-s*cycle*sway*0.60,0,s*(0.115+0.44*airborne+_swim*(0.84+0.51*sin(phase))))
		elbows[i].rotation.x=0.29+0.47*sway
	if _tool>0:
		torso.rotation.y-=0.18*_tool
		helmet.rotation.x+=_tool*scan*.22
		arms[1].rotation=arms[1].rotation.lerp(Vector3(1.05+scan*.47,-.25,.27),_tool)
		elbows[1].rotation.x=lerpf(elbows[1].rotation.x,.65,_tool)
	basis = w.frame*Basis(Vector3.UP,w.turn)*Basis(Vector3.RIGHT,-_swim*(0.28+0.47*_pace))
	position = w.foot-w.up*_swim*(0.98-0.18*_pace+0.046*sin(w.elapsed*3.1))
