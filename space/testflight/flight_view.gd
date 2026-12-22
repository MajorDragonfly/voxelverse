extends Node3D
const World = preload("res://space/testflight/flight_world.gd")
const Landmark = preload("res://space/testflight/signal_site.gd")
var signals := Node3D.new()
var _signal_world := ""
const Ship = preload("res://space/testflight/falcon.gd")
const AirEffects = preload("res://space/testflight/entry_effects.gd")
const SkyShader = preload("res://space/testflight/deep_sky.gdshader")
const Suit = preload("res://space/testflight/field_suit.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const HUES := ["6858cd", "346bad", "904f9b", "249e98"]
var ship := Ship.new()
var entry := AirEffects.new()
var _landing_view := 0.0
var astronaut := Suit.new()
var sun := DirectionalLight3D.new()
var chart_basis := Basis.IDENTITY
var zoom := 1.18
var _chart := false
var _detailed := -1
var _walking := false
var _walk_distance := 5.3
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
	add_child(signals)
	var space := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky_mat.shader = SkyShader
	env.sky.sky_material = sky_mat
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c5dcf5")
	env.ambient_light_energy = 0.67
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	space.environment = env
	add_child(space)
	add_child(sun)
	sun.look_at(Vector3(-0.65,-0.84,0.46))
	sun.light_color = Color("ffebce")
	sun.light_energy = 1.52
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 57.0
	add_child(ship)
	add_child(entry)
	add_child(astronaut)
	astronaut.hide()
	add_child(camera)
	camera.near = 0.13
	camera.far = 420000.0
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
	_detailed = -1
	sky_mat.set_shader_parameter("accent",Color(HUES[_sector]))
	sky_mat.set_shader_parameter("binary", 1.0 if m.systems[_sector].binary else 0.0)
	_bearing = m.forward()

func _set_map(m: RefCounted, on: bool) -> void:
	_chart = on
	signals.visible=not on
	ship.visible = not on
	for i in m.worlds.size():
		var w := _group.get_child(i)
		w.visible = not on or i==m.local
		if i==m.local:
			w.selecting(on)
			if not on and w.terrain!=null: w.terrain.habitat.show()
	if on:
		chart_basis=Cube.frame(m.pin)
		zoom=1.18
		astronaut.hide()
	else:
		_bearing=m.forward()
	engine.stream_paused = on
	entry.pause(on)

func rotate_globe(delta: Vector2) -> void:
	var gain := minf(1,zoom)*0.0043
	var first := chart_basis.rotated(-chart_basis.z,-delta.x*gain)
	chart_basis = first.rotated(first.x,-delta.y*gain).orthonormalized()

func magnify(amount: float, m: RefCounted) -> void:
	if amount<1.0 and chart_basis.y.dot(m.pin)>0.42:
		chart_basis=Cube.frame(m.pin,-chart_basis.z)
	zoom=clampf(zoom*amount,0.008,1.65)

func select_pixel(m: RefCounted, pixel: Vector2) -> bool:
	var w: Dictionary = m.worlds[m.local]
	var d: Vector3 = w.field.pick(camera.position-w.center,camera.project_ray_normal(pixel))
	if d==Vector3.ZERO: return false
	m.pin=d
	return true

func _globe_map(m: RefCounted, w: Dictionary) -> void:
	var axis := chart_basis.y
	var globe: Node3D = _group.get_child(m.local)
	if zoom*w.radius<880.0:
		_terrain(m,700,axis)
		if globe.terrain!=null:
			globe.terrain.visible=true
			globe.terrain.habitat.hide()
	elif globe.terrain!=null:
		globe.terrain.hide()
		globe.skin.set_shader_parameter("detailed",0.0)
	camera.position=w.center+w.field.point(axis,w.radius*zoom)
	camera.look_at(w.center,-chart_basis.z)
	camera.fov=65.0
	camera.near=0.5
	sky_mat.set_shader_parameter("air",0.0)

func _terrain(m: RefCounted, distance: float, up: Vector3) -> void:
	if _detailed>=0 and (_detailed!=m.local or distance>1450):
		_group.get_child(_detailed).clear_detail()
		_detailed=-1
	if distance>1280: return
	var w: Dictionary = m.worlds[m.local]
	var focus := up
	if m.mode in ["ascend","descend","pad"] and up.distance_to(w.site)*w.radius<120: focus=w.site
	elif m.mode=="walk": focus=m.walk.up
	_detailed=m.local
	_group.get_child(m.local).refine(focus,w.site,m.walk,distance>245.0)

func _landmarks(m: RefCounted, w: Dictionary, up: Vector3, dt: float) -> void:
	var research: RefCounted = m.research
	if _signal_world!=w.id:
		_signal_world=w.id
		for old in signals.get_children():
			signals.remove_child(old)
			old.queue_free()
		signals.position=w.center
		for item: Dictionary in w.field.sites:
			var site := Landmark.new()
			signals.add_child(site)
			site.setup(item,research.records.has(item.id))
	for site in signals.get_children():
		var id: String = site.item.id
		var distance: float = site.item.up.distance_to(up)*w.radius
		site.visible=distance<2600
		if distance>700: continue
		var scan: float=research.progress if id==research._reading else 0
		var pulse: float=maxf(0,research.echo-3.2) if id==research.last else 0
		site.tick(dt,research.records.has(id),scan,pulse)

func _explore(m: RefCounted, dt: float, w: Dictionary) -> void:
	var walker: RefCounted = m.walk
	astronaut.pose(walker,dt,m.research.progress)
	astronaut.position += w.center
	var aim: Vector3 = walker.frame*Vector3(0,sin(walker.pitch),-cos(walker.pitch))
	var pivot: Vector3 = walker.foot+walker.up*(0.68 if walker.wet else 1.43)
	var distance := 5.45
	# Keep the camera in front of rock outcrops and the parked craft.
	for obj: Vector4 in walker.obstacles:
		var relative: Vector3 = Vector3(obj.x,obj.y,obj.z)-walker.up*w.radius
		var length: float = relative.dot(-aim)
		if length<0.7 or length>distance: continue
		var side := absf(relative.dot(walker.frame.x))
		if side<obj.w+0.24: distance=maxf(1.13,length-obj.w-0.18)
	var ship_delta: Vector3 = m.pos-w.center-pivot
	var behind: float = ship_delta.dot(-aim)
	if behind>0.6 and behind<distance+2.6 and absf(ship_delta.dot(walker.frame.x))<2.88:
		distance=minf(distance,maxf(1.22,behind-2.60))
	_walk_distance=lerpf(_walk_distance,distance,1.0-exp(-dt*13.0))
	var eye: Vector3 = pivot-aim*_walk_distance+walker.up*0.42
	var min_altitude: float = w.field.height(eye.normalized())+w.radius+0.55
	if eye.length()<min_altitude: eye=eye.normalized()*min_altitude
	camera.position=w.center+eye
	# Leave room for tall crowns when the camera foot hits the ground.
	var rise := maxf(0.0,walker.pitch-0.18)*2.7
	camera.look_at(w.center+pivot+aim*2.9+walker.up*rise,walker.up)
	var wide := smoothstep(.08,.51,walker.pitch)*10.0
	camera.fov=lerpf(camera.fov,62.0+wide+walker.speed.length()*0.52,1.0-exp(-dt*7.0))
	camera.near=0.073

func frame(m: RefCounted, dt: float) -> void:
	if _sector != m.sector: _open(m)
	var mode: String = m.mode
	var height: float = m.height(m.local)
	var local: Dictionary = m.worlds[m.local]
	if (mode=="survey")!=_chart: _set_map(m,mode=="survey")
	if _chart:
		_globe_map(m,local)
		return
	camera.near=1.25 if mode == "pilot" else 0.12
	# Keep contact shadows under the trees during a low pass. Only the
	# detailed groves cast them, with a tighter range on foot.
	sun.directional_shadow_max_distance = 245.0 if mode=="pilot" and height<245.0 else 57.0
	air = 1.0-smoothstep(6.0,0.107*local.radius,height)
	if local.kind == "moon": air *= 0.065
	var up: Vector3 = (m.pos-local.center).normalized()
	if mode=="walk": up=m.walk.up
	_terrain(m,height,up)
	_landmarks(m,local,up,dt)
	for i in m.worlds.size():
		if i==m.local or (_group.get_child(i).clouds.size()>0 and _group.get_child(i).clouds[0].visible):
			_group.get_child(i).set_altitude(height if i==m.local else 100000.0,false)
	var light_frame := Cube.frame(up)
	var to_sun := light_frame*Vector3(0.65,0.84,-0.46).normalized()
	sun.basis=Basis.looking_at(-to_sun,up)
	sky_mat.set_shader_parameter("sun_frame",light_frame)
	sky_mat.set_shader_parameter("zenith",up)
	sky_mat.set_shader_parameter("air",air)
	var dusk := Color("dee5dc").lerp(Color(World.BIOMES[local.climate][6]),0.37)
	sky_mat.set_shader_parameter("dusk",dusk)
	ship.position = m.pos
	var speed: float = m.velocity.length()
	var power := clampf(speed/202.0,0.0,1.0)
	var warp := sin(PI*clampf(m.clock/m.JUMP,0.0,1.0)) if mode == "jump" else 0.0
	var lift := smoothstep(0.0,0.52,m.clock) if mode in ["ascend","descend"] else 0.0
	if mode=="pilot":
		lift=(1.0-smoothstep(18,55,height))*lerpf(.43,.88,smoothstep(0.,13.,m.helm.vertical))
	_power = lerpf(_power,maxf(power, maxf(0.65*lift,warp)),1.0-exp(-dt*7.0))
	engine.pitch_scale = 0.77+0.69*_power+warp*0.68
	engine.volume_db = lerpf(-36.0,-13.0,_power)
	var direction: Vector3 = m.forward()
	var vertical: Vector3 = m.axis.y
	ship.basis = Basis.looking_at(direction,vertical) * Basis(Vector3.BACK,m.bank*smoothstep(1.1,10.0,height))
	var below: Vector3=up if mode=="pilot" else local.site
	if mode in ["walk","pad","ascend","descend","pilot"] and height<9.0:
		ship.basis=ship.basis.slerp(local.field.floor_frame(below,direction),1.0-smoothstep(1.0,9.0,height))
	ship.floats.visible=height<3.2 and local.field.water(below)
	ship.burn(dt,0.0 if mode in ["walk","pad"] else 0.12+power*0.98+warp*1.52, lift*(1.0-smoothstep(3.0,40.0,height)),1.0-smoothstep(4.0,15.0,height))
	entry.update(m,ship,below,air,height,dt)
	if _walking!=(mode=="walk"):
		_walking=mode=="walk"
		astronaut.visible=_walking
		engine.stream_paused=_walking
		entry.pause(_walking)
		_walk_distance=5.45
	if _walking:
		_explore(m,dt,local)
		if m.research.progress>0:
			var item: Dictionary = m.research.in_reach(m)
			if not item.is_empty():
				var hit: Vector3 = local.center+item.base+item.up*(0.76+10.0*m.research.progress)
				astronaut.trace(hit,m.research.progress)
		return
	# Open the frame beside the hull as the target moves over the horizon.
	var track := smoothstep(56.0*m.SCALE,202.0*m.SCALE,speed) if mode == "course" else 0.0
	_tracking = lerpf(_tracking,track,1.0-exp(-dt*3.1))
	var desired := direction
	if mode == "course" and _tracking > 0.0:
		var to_world: Vector3 = (m.worlds[m.target].center-m.pos).normalized()
		var weight := smoothstep(0.35,0.87,to_world.dot(direction))
		desired = direction.slerp(to_world,weight*_tracking*0.68).normalized()
	if mode == "ascend" or mode == "descend":
		var u: float = m.clock/m.LAUNCH if mode == "ascend" else 1.0-m.clock/m.DESCENT
		desired = m.axis*Vector3(0,-0.93*sin(PI*u)-0.43*smoothstep(0.0,1.0,u),-1).normalized()
	# Tilt the chase view over the landing feet, independently of the nose.
	# Let go of descent to look back towards the horizon during a low pass.
	var low_pass:=0.0
	if mode=="pilot" and not look_back:
		var low:=1.0-smoothstep(21.,115.,height)
		low_pass=low*lerpf(.37,.96,1.0-smoothstep(4.,38.,m.helm.drift))
		if m.helm.lowering: low_pass=maxf(low_pass,1.0-smoothstep(35.,160.,height))
	_landing_view=lerpf(_landing_view,low_pass,1.0-exp(-dt*3.1))
	if _landing_view>.005:
		var flat:=direction.slide(vertical).normalized()
		var angle:=0.72*_landing_view
		if desired.dot(vertical)>-sin(angle): desired=flat*cos(angle)-vertical*sin(angle)
	_rear = move_toward(_rear,1.0 if look_back and mode == "pilot" else 0.0,dt*1.9)
	if _rear > 0.0:
		desired = desired.rotated(vertical,PI*smoothstep(0.0,1.0,_rear))
		desired -= vertical*(desired.dot(vertical)*2.0*_rear)
		desired = desired.normalized()
	# Follow the turn, keeping the tail in frame as the craft banks.
	_bearing = _bearing.slerp(desired,1.0-exp(-dt*7.0)).normalized()
	if absf(_bearing.dot(vertical))>0.996: _bearing = desired
	var side_up := vertical.slide(_bearing).normalized()
	_range = lerpf(_range,10.4+power*1.1+_landing_view*3.7,1.0-exp(-dt*3.0))
	var shoulder := _bearing.cross(side_up)*_tracking
	camera.position = m.pos - _bearing*_range + side_up*3.12 - shoulder*4.8
	# Keep the chase camera above terrain during manual low passes.
	if height < 26.0 and mode not in ["pad","ascend","descend"]:
		var rel: Vector3 = camera.position-local.center
		var floor_r: float = local.radius+local.field.height(rel.normalized())+4.0
		if rel.length() < floor_r:
			camera.position = local.center + rel.normalized()*floor_r
	var landing_bias:=minf(4.8,maxf(0.0,height)*0.43)*_landing_view
	camera.look_at(m.pos + side_up*(1.28+0.74*_tracking-landing_bias) + _bearing*2.7 - shoulder*2.14,vertical)
	camera.fov = lerpf(camera.fov,57.0+power*10.0+warp*26.0,1.0-exp(-dt*4.4))
