extends RefCounted
## A pilot always owns the horizontal position. Thrust on the local vertical
## controls the final metres, with a speed envelope for the landing struts.
const Cube = preload("res://world/space/cube_sphere.gd")
const Clearance = preload("res://space/testflight/landing_clearance.gd")
const LEG := 0.905
const CONTACT := 0.035
const TAXI := 4.2
var _terrain := Clearance.new()
var blocked := false
var lowering := false
var vertical := 0.0
var drift := 0.0
var heat := 0.0

func reset() -> void:
	blocked=false
	lowering=false
	vertical=0
	drift=0
	heat=0

# Parallel transport near the ground. On initial capture preserve the
# incoming sight line while rolling the horizon into the local tangent.
func _orient(m: RefCounted, up: Vector3, h: float, dt: float) -> void:
	var r: float=m.worlds[m.local].radius
	var gain:=1.0-smoothstep(0.44*r,0.82*r,h)
	if gain<=0: return
	var old: Vector3=m.axis.y
	var arc:=old.angle_to(up)
	if arc<0.000001: return
	var pole:=old.cross(up)
	if pole.length_squared()<1e-12: pole=m.axis.x
	var step:=minf(arc,dt*(3.3+6.0*(1.0-smoothstep(100,820,h)))*gain)
	if arc<0.007:
		m.axis=m.axis.rotated(pole.normalized(),step).orthonormalized()
	else:
		var next:=old.rotated(pole.normalized(),step)
		var aim: Vector3=m.forward()
		var face: Vector3=aim if absf(aim.dot(next))<0.99999 else -m.axis.z
		m.axis=Cube.frame(next,face)*Basis(Vector3.UP,m.yaw)
		m.pitch=clampf(asin(clampf(aim.dot(next),-1,1)),-1.47,1.47)

func fly(m: RefCounted, dt: float, stick: Vector2, thrust: float, lift: float,
		boost: bool, brake: bool, mouse: Vector2) -> void:
	var w: Dictionary=m.worlds[m.local]
	var pos: Vector3=m.pos-w.center
	var up:=pos.normalized()
	var h: float=m.height(m.local)-LEG
	_orient(m,up,h,dt)
	var altitude:=maxf(0.0,h)
	var near:=1.0-smoothstep(55.0,210.0,altitude)
	lowering=lift<0 and not brake
	m.yaw+=stick.x*dt*1.68+clampf(mouse.x,-0.65,0.65)
	m.pitch=clampf(m.pitch+stick.y*dt*1.32-clampf(mouse.y,-0.65,0.65),-1.47,1.47)
	# Flare progressively, leaving the pilot free to turn and overshoot.
	var nose:=lerpf(0.06,1.47,smoothstep(0.0,97.0,altitude))
	if near>0:
		m.pitch=clampf(m.pitch,-nose,nose)
		if lowering or (absf(mouse.y)<0.0001 and stick.y==0):
			m.pitch*=exp(-dt*near*(3.9 if lowering else 0.84))
	var speed:=minf(86.0*m.SCALE,94.0+altitude*0.49+altitude*altitude*0.000055)
	speed=lerpf(9.0,speed,smoothstep(0,49,altitude))
	if boost: speed*=lerpf(1.7,2.77,smoothstep(15,1000,altitude))
	var facing: Vector3=m.forward()
	var radial: Vector3=up if altitude<w.radius*0.65 else m.axis.y
	var request: Vector3=(facing*thrust+radial*lift).limit_length()*speed
	var planar:=request.slide(up)
	var rise:=request.dot(up)
	if lowering and altitude<w.radius*0.65:
		# Fine placement remains live even a hand's breadth above ground.
		planar=planar.limit_length(lerpf(TAXI,speed,smoothstep(1.0,52.0,altitude)))
		rise=-minf(speed,1.1+0.69*altitude)
	elif lift>0 and altitude<w.radius*0.65:
		rise=minf(speed,6.6+0.82*altitude)
	elif altitude<75 and rise<0:
		rise=maxf(rise,-maxf(0.0,altitude-8.0)*1.2)
	var previous: Vector3=m.velocity
	var rate:=maxf(32+1.15*speed,previous.length()*3.8)
	var slow:=maxf(82.0+speed*2.7,sqrt(previous.length()*146000.0))
	var v:=previous.move_toward(Vector3.ZERO if brake else planar+up*rise,dt*(slow if brake else rate))
	var tangent:=v.slide(up)
	vertical=v.dot(up)
	# Cap sink rate continuously, even after a high-speed interplanetary dive.
	if altitude<9000:
		vertical=maxf(vertical,-(1.15+altitude*0.82))
	if altitude<85:
		if not lowering: vertical=maxf(vertical,-maxf(0,altitude-4.0)*1.65)
		if lowering: vertical=maxf(vertical,-1.1-altitude*0.69)
		if lift==0 and thrust==0 and altitude<16.0: vertical=0.0
		if lift>0 and altitude<12: vertical=maxf(vertical,0.0)
	drift=tangent.length()
	if drift<0.001: tangent=Vector3.ZERO
	if absf(vertical)<0.001: vertical=0.0
	var motion:=tangent+up*vertical
	var candidate: Vector3=m.pos+motion*dt
	var nxt: Vector3=(candidate-w.center).normalized()
	var limit:=0.0
	blocked=false
	# At speed the pilot has time to clear an approaching tree line.
	# Never lift away from a deliberate descent or a stationary hover.
	if altitude<26.0 and drift>9.0 and thrust!=0 and not lowering and not brake and lift==0:
		var ahead: Vector3=(pos+tangent.normalized()*minf(13.0,drift*.51)).normalized()
		var canopy: float=_terrain.clearance(w,ahead)
		if canopy>0.0:
			var margin: float=w.radius+w.field.height(ahead)+LEG+canopy+1.4-pos.length()
			if margin>0.0:
				vertical=maxf(vertical,minf(11.0,margin*2.7))
				candidate=m.pos+(tangent+up*vertical)*dt
				nxt=(candidate-w.center).normalized()
	if altitude<36.0:
		limit=_terrain.clearance(w,nxt)
		blocked=limit>0
		if limit>altitude+0.18 and h>=0:
			# Stop at an obstruction instead of popping over it or deleting it.
			if _terrain.clearance(w,up)<limit-0.18:
				candidate=m.pos+up*vertical*dt
				nxt=up
				tangent=Vector3.ZERO
				drift=0
				limit=maxf(_terrain.clearance(w,up),minf(altitude,1.4))
	var ground: float=w.radius+w.field.height(nxt)+LEG
	var gap: float=(candidate-w.center).length()-ground
	var fast:=drift>5.0 or vertical < -1.65
	var floor_gap:=limit
	if not lowering or fast or blocked:
		floor_gap=maxf(limit,minf(altitude,0.62+smoothstep(4,42,drift)*5.5))
	# Existing invalid positions and overspeed collisions require recovery.
	if h < -0.07 or (altitude<m.FLOOR and previous.dot(up)<-90.0):
		floor_gap=m.FLOOR
		m.safety=0.75
	if gap<floor_gap:
		candidate=w.center+nxt*(ground+floor_gap)
		gap=floor_gap
		vertical=maxf(vertical,0.0)
	if lowering and not blocked and not fast and gap<=CONTACT and vertical<=0.0:
		m.touchdown(nxt)
		reset()
		return
	m.pos=candidate
	m.velocity=tangent+up*vertical
	var density:=smoothstep(0.0,0.088*w.radius,altitude)*(1.0-smoothstep(0.096*w.radius,0.215*w.radius,altitude))
	var intensity:=density*smoothstep(145.0,655.0,-vertical) if w.kind!="moon" else 0.0
	heat=lerpf(heat,intensity,1.0-exp(-dt*4.2))
