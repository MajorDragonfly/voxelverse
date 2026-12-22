extends Node3D
## A short-lived bow of incandescent voxels, two wingtip streams and
## surface wash. All three are local meshes. No trails left in orbit.
const Batch = preload("res://space/testflight/voxel_batch.gd")
var hot := Node3D.new()
var wash := Node3D.new()
var _time := 0.0
var _sparks: Array[Node3D] = []
var _dust: Array[Node3D] = []
var _wind := AudioStreamPlayer.new()

func _ready() -> void:
	add_child(hot)
	add_child(wash)
	for i in 4:
		var b:=Batch.new()
		for j in 17:
			var left:=(-1.0 if j%2==0 else 1.0)
			var k:=float(floori(j/2.0))/8.
			var p:=Vector3(left*(0.39+2.55*k),-0.42+0.25*k,-2.36+3.1*k)
			var c:=Color("ff782e").lerp(Color("fff3ac"),k*0.73)
			if i==0:
				b.block(p,Vector3(.34,.14,.53),c,Basis(Vector3.UP,left*.72))
			else:
				var factor:=fmod(float(j)*0.419+float(i)*0.341,1.0)
				var rise:=Vector3(left*(.28+factor*.33),-.22+factor*.47,1.13)
				var tint:=c.lerp(Color("ff4b18"),factor*.54)
				b.block(p+rise*(.62+factor+i*.22),Vector3(.048,.038,.15+factor*.53),tint,
					Basis(Vector3.UP,left*.28))
		_sparks.append(b.bake(hot,true))
	for i in 3:
		var b:=Batch.new()
		for j in 19:
			var a:=TAU*(j+i*0.33)/19.0
			var width:=0.08+fmod(j*.171,0.12)
			var p:=Vector3(cos(a),0.015+0.05*sin(17*a),sin(a))
			b.block(p,Vector3(width,.042,.032),Color("ffedc8") if j%3!=1 else Color("fffbed"),Basis(Vector3.UP,-a))
		_dust.append(b.bake(wash,true))
	var sound:=AudioStreamWAV.new()
	var bytes:=PackedByteArray()
	const RATE:=22050
	bytes.resize(RATE*2)
	var rng:=RandomNumberGenerator.new()
	rng.seed=83
	var low:=0.0
	var high:=0.0
	for i in RATE:
		var sample:=rng.randf_range(-1,1)
		low=lerpf(low,sample,.022)
		high=lerpf(high,sample,.25)
		var pulse:=sin(TAU*i/RATE*3.0)*.06+.94
		bytes.encode_s16(i*2,roundi(clampf((low*2.7+high*.43)*pulse,-1.,1.)*29500))
	sound.format=AudioStreamWAV.FORMAT_16_BITS
	sound.data=bytes
	sound.mix_rate=RATE
	sound.loop_mode=AudioStreamWAV.LOOP_FORWARD
	sound.loop_end=RATE
	_wind.stream=sound
	_wind.bus=&"VV Effects"
	_wind.volume_db=-65
	add_child(_wind)
	_wind.play()

func pause(on: bool) -> void:
	_wind.stream_paused=on

func stop() -> void:
	_wind.stop()

func _exit_tree() -> void:
	stop()

func update(m: RefCounted, ship: Node3D, up: Vector3, air: float, h: float, dt: float) -> void:
	_time+=dt
	var w: Dictionary=m.worlds[m.local]
	var heat: float=m.helm.heat if m.mode=="pilot" else 0
	hot.visible=heat>0.04
	if hot.visible:
		hot.transform=ship.transform
		for i in _sparks.size():
			var z:=heat*(0.84+0.16*cos(_time*27+i*3.03))
			_sparks[i].visible=i==0 or heat>i*0.14
			_sparks[i].scale=Vector3(1.+heat*.036,1.,1.+z*(0.04 if i==0 else .7))
			_sparks[i].position.y=-heat*.15+(1.-heat)*.45
			_sparks[i].position.z=0.0 if i==0 else fmod(float(i)/3.+_time*(1.9+i*.21),1.)*.92
	wash.visible=h<10.0 and m.mode in ["pilot","ascend","descend"]
	if wash.visible:
		wash.basis=w.field.floor_frame(up,m.forward())
		wash.position=w.center+w.field.point(up,0.19)
		for j in _dust.size():
			var t:=fmod(_time*1.26+float(j)/3.0,1.0)
			var s:=1.52+2.8*t
			_dust[j].scale=Vector3(s,1.+t*2,s)
			_dust[j].visible=t<0.92*(1.0-smoothstep(3,10,h))
	var intensity:=maxf(heat,air*smoothstep(12.,190.,m.velocity.length())*.67)
	_wind.volume_db=lerpf(-56.0,-10.0,sqrt(intensity))
	_wind.pitch_scale=0.59+intensity*0.76
