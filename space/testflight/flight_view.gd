extends Node3D
const World = preload("res://space/testflight/flight_world.gd")
const Ship = preload("res://space/testflight/falcon.gd")
const SkyShader = preload("res://space/testflight/deep_sky.gdshader")
const HUES := ["6858cd", "346bad", "904f9b", "249e98"]
var ship := Ship.new()
var camera := Camera3D.new()
var sky_mat := ShaderMaterial.new()
var engine := AudioStreamPlayer.new()
var _group: Node3D
var _sector := -1
var _bearing := Vector3.FORWARD
var _range := 10.4
var _power := 0.0
var _tracking := 0.0
var look_back := false
var _rear := 0.0
var air := 1.0

func _ready() -> void:
	var space := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky_mat.shader = SkyShader
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c5dcf5")
	env.ambient_light_energy = 0.67
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	space.environment = env
	add_child(space)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.look_at(Vector3(-0.65,-0.84,0.46))
	sun.light_color = Color("ffebce")
	sun.light_energy = 1.52
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 57.0
	add_child(ship)
	add_child(camera)
	camera.near = 0.13
	camera.far = 6700.0
	camera.fov = 58.0
	camera.make_current()
	_motor()

func _motor() -> void:
	var wave := AudioStreamWAV.new()
	var samples := PackedByteArray()
	const RATE := 22050
	samples.resize(RATE*2)
	for i in RATE:
		var t := TAU*i/RATE
		var hum := sin(52*t)*0.45 + sin(107*t+sin(5*t))*0.22 + sin(211*t+2*sin(17*t))*0.08
		hum += sin(71*t+sin(t*3))*0.14 + sin(357*t+sin(54*t)*3.0)*0.04
		samples.encode_s16(i*2,roundi(hum*27800))
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.mix_rate = RATE
	wave.loop_end = RATE
	wave.data = samples
	engine.stream = wave
	engine.bus = &"VV Effects"
	engine.volume_db = -36.0
	add_child(engine)
	engine.play()

func _open(m: RefCounted) -> void:
	if _group != null:
		_group.visible = false
		_group.queue_free()
	_group = Node3D.new()
	add_child(_group)
	for world: Dictionary in m.worlds:
		var globe := World.new()
		_group.add_child(globe)
		globe.build(world)
	_sector = m.sector
	sky_mat.set_shader_parameter("accent",Color(HUES[_sector]))
	sky_mat.set_shader_parameter("binary", 1.0 if m.systems[_sector].binary else 0.0)
	_bearing = m.forward()

func frame(m: RefCounted, dt: float) -> void:
	if _sector != m.sector: _open(m)
	var mode: String = m.mode
	var height: float = m.height(m.local)
	var local: Dictionary = m.worlds[m.local]
	air = 1.0-smoothstep(3.0,86.0,height)
	if local.kind == "moon": air *= 0.065
	var up: Vector3 = (m.pos-local.center).normalized()
	sky_mat.set_shader_parameter("zenith",up)
	sky_mat.set_shader_parameter("air",air)
	var dusk := Color("ffe4ac").lerp(Color(World.BIOMES[local.climate][6]),0.32)
	sky_mat.set_shader_parameter("dusk",dusk)
	ship.position = m.pos
	var speed: float = m.velocity.length()
	var power := clampf(speed/202.0,0.0,1.0)
	var warp := sin(PI*clampf(m.clock/m.JUMP,0.0,1.0)) if mode == "jump" else 0.0
	var lift := smoothstep(0.0,0.52,m.clock) if mode in ["ascend","descend"] else 0.0
	_power = lerpf(_power,maxf(power, maxf(0.65*lift,warp)),1.0-exp(-dt*7.0))
	engine.pitch_scale = 0.77+0.69*_power+warp*0.68
	engine.volume_db = lerpf(-36.0,-13.0,_power)
	var direction: Vector3 = m.forward()
	ship.basis = Basis.looking_at(direction,Vector3.UP) * Basis(Vector3.BACK,m.bank)
	ship.burn(dt,0.12+power*0.98+warp*1.52, lift*(1.0-smoothstep(3.0,40.0,height)),1.0-smoothstep(4.0,15.0,height))
	# Open the frame beside the hull as the target moves over the horizon.
	var track := smoothstep(56.0,215.0,speed) if mode == "course" else 0.0
	_tracking = lerpf(_tracking,track,1.0-exp(-dt*3.1))
	var desired := direction
	if mode == "course" and _tracking > 0.0:
		var to_world: Vector3 = (m.worlds[m.target].center-m.pos).normalized()
		var weight := smoothstep(0.35,0.87,to_world.dot(direction))
		desired = direction.slerp(to_world,weight*_tracking*0.79).normalized()
	if mode == "ascend" or mode == "descend":
		var u: float = m.clock/m.LAUNCH if mode == "ascend" else 1.0-m.clock/m.DESCENT
		desired = Vector3(0,-0.47*sin(PI*u)-0.25*smoothstep(0.0,1.0,u),-1).normalized()
	_rear = move_toward(_rear,1.0 if look_back and mode == "pilot" else 0.0,dt*1.9)
	if _rear > 0.0:
		desired = desired.rotated(Vector3.UP,PI*smoothstep(0.0,1.0,_rear))
		desired.y *= 1.0 - 2.0*_rear
		desired = desired.normalized()
	# Follow the turn, keeping the tail in frame as the craft banks.
	_bearing = _bearing.slerp(desired,1.0-exp(-dt*7.0)).normalized()
	if absf(_bearing.y)>0.996: _bearing = desired
	var side_up := Vector3.UP.slide(_bearing).normalized()
	_range = lerpf(_range,10.4+power*1.1,1.0-exp(-dt*3.0))
	var shoulder := _bearing.cross(side_up)*_tracking
	camera.position = m.pos - _bearing*_range + side_up*3.12 - shoulder*4.8
	# Keep the chase camera above terrain during manual low passes.
	if height < 26.0 and mode not in ["pad","ascend","descend"]:
		var rel: Vector3 = camera.position-local.center
		if rel.length() < float(local.radius)+8.0:
			camera.position = local.center + rel.normalized()*(float(local.radius)+8.0)
	camera.look_at(m.pos + side_up*(1.28+0.74*_tracking) + _bearing*2.7 - shoulder*2.14,Vector3.UP)
	camera.fov = lerpf(camera.fov,57.0+power*10.0+warp*26.0,1.0-exp(-dt*4.4))
