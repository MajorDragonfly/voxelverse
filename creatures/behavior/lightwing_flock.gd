extends Node3D
## Short-lived pollinators. Three bodies and their pollen use two opaque
## batches. No individual actors, collisions, saved IDs or wall-clock timers.
const Model = preload("res://world/fauna/lightwing.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const TINT = Model.TINT
const TAIL := 14
enum Flight { GREETING, HOME, TRAIL, POLLEN, RELEASE }
var flight: Flight
var clock := 0.0
var collected := 0
var poses: Array[Transform3D] = [Transform3D.IDENTITY,Transform3D.IDENTITY,Transform3D.IDENTITY]
var _bodies: MultiMesh
var _dust: MultiMesh
var _crumbs: Array[Vector3] = []
var _cursor := 0
var _sample := 0.0
var _origin: Array = []
var _heading := Vector3.ZERO
var _base := Vector3.ZERO
var _rise := 0.0
var _sound_pending := false

func _batch(mesh: Mesh, count: int, bodies: bool) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = bodies
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.extra_cull_margin = 1.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return batch

func _ready() -> void:
	name = "Lightwings"
	_bodies = _batch(Model.mesh(), 3, true)
	# The Compatibility path multiplies vertex color by the instance tint
	# even when only instance custom data is enabled.
	for i in 3: _bodies.set_instance_color(i,Color.WHITE)
	var grain := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	grain.material = material
	_dust = _batch(grain, 3 * TAIL, false)
	_crumbs.resize(3 * TAIL)
	for i in 3 * TAIL:
		_dust.set_instance_color(i, Color("fff3a1") if i%2 else TINT[i / TAIL].lightened(0.35))
	hide()

func begin(mode: Flight, actor: CharacterBody3D) -> void:
	flight = mode
	clock = 0.0
	collected = 0
	_heading = -actor.camera_pivot.global_basis.z
	_rise = 0.0
	_origin = []
	_sound_pending = mode != Flight.POLLEN
	hide()

func release(actor: CharacterBody3D) -> void:
	_sync_origin(actor)
	_base = actor.global_position
	flight = Flight.RELEASE
	clock = 0.0
	_sound_pending = true

# Keep all poses and the short wake relative to one moving local frame. Only
# the origin subtraction uses global coordinates, with scalar double precision.
func _sync_origin(actor: CharacterBody3D) -> void:
	var origin: Array = Space.adapter(actor).terrain.origin
	if _origin.is_empty():
		global_position = actor.global_position
		_base = actor.global_position
	elif origin == _origin:
		return
	else:
		var shift := Cube.local_position(_origin, origin)
		global_position += shift
		_base += shift
	_origin = origin.duplicate()

func _start_frame(actor: CharacterBody3D, dt: float) -> void:
	_sync_origin(actor)
	clock += dt
	_sample += dt
	if _sample >= 0.045:
		_sample = fmod(_sample, 0.045)
		_cursor = (_cursor + 1) % TAIL
	if _sound_pending and clock > 0.38:
		_sound_pending = false
		get_node("/root/AudioManager").play_world(&"creature_chirp_friend", global_position + poses[0].origin, -3.0, 1.55, get_instance_id(), 1)

func _fly(i: int, goal: Vector3, up: Vector3, look: Vector3, size: float, dt: float) -> void:
	var pose := poses[i]
	var to := goal - global_position
	var gap := to - pose.origin
	var snap := not visible or gap.length_squared() > 144.0
	var motion := gap * (1.0 - exp(-6.5 * dt))
	pose.origin = to if snap else pose.origin + motion.limit_length(12.0 * dt)
	var along := gap.slide(up)
	var direction := along.normalized() if along.length_squared() > 0.16 and not snap else look
	var aim := Cube.frame(up, direction)
	if not snap:
		var bank := clampf(pose.basis.x.normalized().dot(direction), -0.5, 0.5)
		aim = aim.rotated(-aim.z, bank)
		aim = pose.basis.orthonormalized().slerp(aim, 1.0-exp(-8.0*dt))
	pose.basis = aim.scaled(Vector3.ONE * maxf(0.001,size))
	poses[i] = pose
	_bodies.set_instance_transform(i,pose)
	var phase := fmod(clock * (10.4 + i * 0.6) + 2.3*i, 2.0*TAU)
	_bodies.set_instance_custom_data(i, Color(TINT[i],phase))
	for j in TAIL:
		var index := i * TAIL + posmod(_cursor-j,TAIL)
		if snap or j == 0:
			_crumbs[index] = pose.origin + aim.z * 0.36 * size
		var age := float(j) / TAIL
		var p := _crumbs[index] + up * age * 0.42 + aim.x * sin(index * 3.8) * age * 0.41
		var width := (1.0 - age) * size * (0.068 if index%3 else 0.105)
		_dust.set_instance_transform(index, Transform3D(Basis(up,clock+index).scaled(Vector3.ONE*width),p))

func pollinate(actor: CharacterBody3D, sites: Array[Vector3], mask: int, dt: float) -> void:
	_start_frame(actor,dt)
	collected = mask
	var up := actor.up_direction
	var f := Cube.frame(up,-actor.camera_pivot.global_basis.z)
	for i in 3:
		var angle := clock * 1.65 + TAU*i/3.0
		var orbit := f.x*cos(angle) + f.z*sin(angle)
		var goal := sites[i+1] + up * (2.12 + 0.28*sin(angle*2.0)) + orbit * 0.84
		var look := orbit.cross(up)
		if mask & (1 << (i+1)):
			# Remain in the player's peripheral view, leaving the aiming line clear.
			var side: float = [-1.0,1.0,0.0][i]
			goal = actor.global_position + f.x*side*1.94 + f.z*(0.6 if i!=2 else -1.65)
			goal += up*((2.05 if i!=2 else 3.60) + 0.26*sin(angle*2.0)) + orbit*0.39
			look = -f.z
		_fly(i,goal,up,look,1.0,dt)
	show()

# A call is a bearing, not a pathfinder. The leader waits a short distance
# ahead, with the two smaller gliders forming a moving chevron behind it.
func guide(actor: CharacterBody3D, target: Vector3, dt: float) -> void:
	_start_frame(actor,dt)
	var up := actor.up_direction
	var home := (target - actor.global_position).slide(up)
	var greeting := flight == Flight.GREETING
	var f := Cube.frame(up,_heading if greeting else home)
	var center := actor.global_position
	var reach := minf(7.5,home.length())
	if not greeting:
		if int(clock*4.0) != int((clock-dt)*4.0) or not visible:
			var hit := Space.floor_hit(actor,center-f.z*reach,6.0,10.0)
			_rise = clampf((hit.position-center).dot(up),-1.0,5.0) if not hit.is_empty() else 0.0
		center -= f.z * reach
	for i in 3:
		var t := maxf(0.0,clock - i*0.16)
		var side := 0.0 if i==0 else -1.0 if i==1 else 1.0
		var goal: Vector3
		var look := -f.z
		if greeting:
			var a := t*0.94 + side*0.72
			var radius := 3.45 + 0.45*side + 4.0*smoothstep(4.0,6.0,t)
			goal = _base + f.x*sin(a-1.2)*radius - f.z*(1.9+cos(a-1.2)*2.1)
			goal += up*(2.45 + side*0.68 + 0.47*sin(a*2.0))
			look = f.x*cos(a-1.2) + f.z*sin(a-1.2)
		else:
			var approach := smoothstep(0.0,1.65,t)
			goal = center + f.x*(side*2.1+sin(t*1.72+i)*0.55) + f.z*absf(side)*2.1
			goal += up*(_rise + 2.6 + 0.4*sin(t*3.1+i) - 0.54*absf(side))
			goal = (actor.global_position + actor.camera_pivot.global_basis.x*(side*2.4-0.8) + up*3.4).lerp(goal,approach)
		_fly(i,goal,up,look,(1.18-absf(side)*0.23)*smoothstep(0.0,0.45,t),dt)
	show()

func depart(actor: CharacterBody3D, dt: float) -> bool:
	_start_frame(actor,dt)
	for i in 3:
		var a := TAU*i/3.0 + clock * 2.3
		var outside := actor.global_basis.x*cos(a) + actor.global_basis.z*sin(a)
		var goal := _base + outside * (1.5+clock*clock) + actor.up_direction*(1.9+clock*clock*1.80)
		_fly(i,goal,actor.up_direction,outside,1.0-smoothstep(1.0,2.4,clock),dt)
	return clock >= 2.4
