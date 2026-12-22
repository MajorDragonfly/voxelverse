extends RefCounted
## Local surface navigation. Parallel transport keeps yaw continuous over
## cube seams and both poles. The parked craft stays at its original address.
const Cube = preload("res://world/space/cube_sphere.gd")
const REACH := 6.8
const RETURN_TIME := 1.35
var field: RefCounted
var anchor := Vector3.UP
var up := Vector3.UP
var frame := Basis.IDENTITY
var foot := Vector3.ZERO
var pitch := -0.22
var speed := Vector3.ZERO
var stride := 0.0
var lift := 0.0
var vertical := 0.0
var wet := false
var recall := 0.0
var turn := 0.0
var elapsed := 0.0
var obstacles: Array[Vector4] = []
var _bearing := Vector3.FORWARD

func begin(terrain: RefCounted, site: Vector3, aligned: Basis) -> void:
	field = terrain
	anchor = site
	_bearing = -aligned.z
	turn = 0.0
	pitch = -0.22
	stride = 0.0
	elapsed = 0.0
	teleport_to_ship()

func teleport_to_ship() -> void:
	var right := _bearing.cross(anchor)
	up = (anchor * field.radius + right*4.25 + _bearing*0.68).normalized()
	frame = Cube.frame(up,_bearing.rotated(anchor,0.44))
	lift = 0.0
	vertical = 0.0
	recall = 0.0
	speed = Vector3.ZERO
	_place()

func distance() -> float:
	return 2.0*float(field.radius)*asin(minf(1,up.distance_to(anchor)*0.5))

func can_board() -> bool:
	return distance() <= REACH and lift <= 0.4

func jump() -> void:
	if not wet and lift<=0.001: vertical = 6.4

func _place() -> void:
	wet = field.water(up)
	foot = field.point(up,lift)

func _avoid(dir: Vector3) -> Vector3:
	var r: float = field.radius
	var point := dir*r
	var rel := point-anchor*r
	# Hull and wings. The player can walk around either end of the ship.
	if rel.length_squared() < 33.0:
		var b := Cube.frame(anchor,_bearing)
		var p := b.transposed()*rel
		var nose := Vector2(p.x/3.07,p.z/2.5)
		if nose.length_squared()<1.0:
			nose = nose.normalized()
			point = anchor*r+b.x*nose.x*3.07+b.z*nose.y*2.5
	for obj: Vector4 in obstacles:
		var delta := point - Vector3(obj.x,obj.y,obj.z)
		if delta.length_squared()<obj.w*obj.w:
			point += delta.normalized()*(obj.w-delta.length())
	return point.normalized()

func move(dt: float, stick: Vector2, axis: float, fast: bool, mouse: Vector2, holding: bool) -> void:
	recall = minf(RETURN_TIME,recall+dt) if holding and not can_board() else 0.0
	if recall >= RETURN_TIME:
		teleport_to_ship()
		return
	elapsed += dt
	var rotation := clampf(mouse.x,-0.65,0.65)
	frame = frame.rotated(up,-rotation).orthonormalized()
	pitch = clampf(pitch - mouse.y + stick.y*dt*1.25,-1.03,0.37)
	var input := Vector2(stick.x,axis).limit_length()
	var wish := frame.x*input.x-frame.z*input.y
	var pace := (8.4 if fast else 4.1) * (0.53 if wet else 1.0)
	speed = speed.move_toward(wish*pace,dt*(19.0 if wet else 32.0))
	vertical -= dt*15.0
	lift = maxf(0.0,lift+vertical*dt)
	if lift==0: vertical = 0.0
	if speed.length_squared()>0.0001:
		var next := _avoid((up*field.radius+speed*dt).normalized())
		var travelled: float = up.distance_to(next)*field.radius
		frame = Cube.frame(next,-frame.z)
		up = next
		speed = speed.slide(up)
		stride += travelled*(1.9 if fast else 2.75)
		if input.length_squared()>0.01:
			turn = lerp_angle(turn,atan2(-input.x,input.y),1.0-exp(-dt*13))
	_place()
