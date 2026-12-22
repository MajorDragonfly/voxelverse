extends RefCounted
## Compact flight range. Catalog identities and terrain seeds are real. Orbital
## phases are frozen and distances compressed for a short piloting session.
const Solar = preload("res://world/space/celestial_system.gd")
const Catalog = preload("res://world/space/galaxy_catalog.gd")
const LAUNCH := 4.2
const DESCENT := 5.4
const JUMP := 3.2
const BORDER := 2950.0
const FLOOR := 12.0
const PADS := [Vector3.ZERO, Vector3(172, 249, -1160), Vector3(-296, 251, -515), Vector3(1190, -80, 250)]
const RADII := [198.0, 162.0, 78.0, 236.0]
var systems: Array[Dictionary] = []
var sector := 0
var worlds: Array[Dictionary]
var target := 1
var local := 0
var pos := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var bank := 0.0
var mode := "pad"
var clock := 0.0
var stamps := {}
var jumps := 0
var safety := 0.0
var _pending := ""
var _to_system := 0
var _to_world := 0
var _slot := 0
var _course := -1
var _autoland := false
var _slowing := false
var _points: Array[Vector3] = []

func _init() -> void:
	var home := Solar.new()
	_register("m1", "Solis", home, ["m1:haven", "m1:ember", "m1:lune", "m1:aster"])
	var catalog := Catalog.new()
	# Two planets, one satellite and a third planet, in three distinct
	# catalog systems. Do not put unsupported gas or stellar surfaces on the chart.
	for entry: Dictionary in catalog.sector_at([0, 0, 0]).systems:
		var solar := Solar.from_catalog(catalog.system(entry.id))
		var bodies: Array[String] = solar.landable_ids()
		var planets: Array[String] = []
		var moon := ""
		for id in bodies:
			if solar.bodies[id].kind == "planet": planets.append(id)
			elif moon.is_empty(): moon = id
		if planets.size() < 3 or moon.is_empty(): continue
		if systems.size() == 2 and not solar.binary: continue
		_register(entry.id, entry.name, solar, [planets[0], planets[1], moon, planets[2]])
		if systems.size() == 4: break
	worlds = systems[0].worlds
	pos = pad(0)
	stamps[worlds[0].id] = true

func _register(id: String, title: String, solar: RefCounted, ids: Array) -> void:
	var list: Array[Dictionary] = []
	var n := systems.size()
	for i in ids.size():
		var obj: Dictionary = solar.bodies[ids[i]]
		var center: Vector3 = PADS[i].rotated(Vector3.UP, 0.27 * n)
		var r := float(RADII[i]) * (1.0 if n == 0 else 0.88 + posmod(int(obj.seed), 28) * 0.01)
		list.append({"id":obj.id, "title":obj.name, "kind":obj.kind, "seed":obj.seed,
			"radius":r, "center":center, "climate":2 if i == 2 else posmod(i + n * 3, 6),
			"rings":i == 3 or (i == 1 and n == 0)})
	systems.append({"id":id, "title":title, "binary":solar.binary, "worlds":list})

func pad(index: int) -> Vector3:
	return worlds[index].center + Vector3.UP * (float(worlds[index].radius) + 3.6)

func approach(index: int) -> Vector3:
	var r := float(worlds[index].radius)
	return pad(index) + Vector3(0, r * 0.34 + 32, r * 1.22)

func height(index: int) -> float:
	return pos.distance_to(worlds[index].center) - float(worlds[index].radius)

func near_port() -> bool:
	return height(local) <= float(worlds[local].radius) * 1.3 + 70.0

func forward() -> Vector3:
	var c := cos(pitch)
	return Vector3(sin(yaw) * c, sin(pitch), -cos(yaw) * c)

func select_next() -> void:
	if mode not in ["pad", "pilot", "course"]: return
	if mode == "course": cancel()
	target = (target + 1) % worlds.size()
	if mode == "pad" and target == local: target = (target + 1) % worlds.size()

func cancel() -> void:
	if mode == "course":
		_points.clear()
		_course = -1
		mode = "pilot"
	elif mode == "ascend":
		_pending = ""

func launch() -> void:
	if mode != "pad": return
	_slot = local
	_pending = ""
	mode = "ascend"
	clock = 0.0

func route_queued() -> bool:
	return _pending == "route"

func route_label() -> String:
	if mode == "jump" or _pending == "route":
		return systems[_to_system].title + "  /  " + systems[_to_system].worlds[_to_world].title
	return worlds[target].title

func travel(system_index: int, index: int) -> bool:
	if mode not in ["pad", "ascend", "pilot", "course"] or system_index < 0 or system_index >= systems.size(): return false
	if index < 0 or index >= systems[system_index].worlds.size(): return false
	if mode == "pad" and system_index == sector and index == local: return false
	cancel()
	_to_system = system_index
	_to_world = index
	if sector == system_index: target = index
	if mode in ["pad","ascend"]:
		if mode == "pad": launch()
		_pending = "route"
	else:
		_depart()
	return true

func _depart() -> void:
	_pending = ""
	if sector != _to_system:
		mode = "jump"
		clock = 0.0
		velocity = Vector3.ZERO
		_slowing = false
	else:
		_set_course(target, false)

func land() -> bool:
	if mode not in ["pilot", "course"] or not near_port(): return false
	target = local
	_set_course(local, true)
	return true

# Move through the intervening space. A tangent waypoint keeps the flight
# out of a globe even when the pilot starts behind or beneath another world.
func _set_course(index: int, docking: bool) -> void:
	_course = index
	_autoland = docking
	_slowing = velocity.length() > 0.01
	var goal := approach(index)
	_points.clear()
	_points.append(goal)
	var current := pos
	for attempt in 26:
		var point := _points.back() as Vector3
		var hit := _obstacle(current, point)
		if hit < 0: break
		var center: Vector3 = worlds[hit].center
		var v := (current - center).normalized()
		var end := (point - center).normalized()
		var tangent := (v + end).normalized()
		if v.dot(end) < -0.98:
			tangent = (Vector3.UP if absf(v.y) < 0.92 else Vector3.RIGHT).slide(v).normalized()
		_points.append(center + tangent * (float(worlds[hit].radius) + 66.0))
	mode = "course"

func _obstacle(a: Vector3, b: Vector3) -> int:
	var hit := -1
	var d := INF
	for i in worlds.size():
		var center: Vector3 = worlds[i].center
		var nearest := Geometry3D.get_closest_point_to_segment(center, a, b)
		var limit := minf(a.distance_to(center) - 0.05, float(worlds[i].radius) + FLOOR + 6.0)
		if nearest.distance_to(center) < limit and nearest.distance_squared_to(a) < d:
			d = nearest.distance_squared_to(a)
			hit = i
	return hit

func _aim(direction: Vector3, dt: float) -> void:
	var rate := 1.0 - exp(-dt * 4.2)
	if absf(direction.x) + absf(direction.z) > 0.001:
		yaw = lerp_angle(yaw, atan2(direction.x, -direction.z), rate)
	pitch = lerpf(pitch, clampf(asin(clampf(direction.y, -1.0, 1.0)), -1.28, 1.28), rate)

func _fly_route(dt: float) -> void:
	if _slowing:
		velocity = velocity.move_toward(Vector3.ZERO,dt*320.0)
		pos += velocity*dt
		if velocity.is_zero_approx(): _set_course(_course,_autoland)
		return
	var gap: Vector3 = _points.back() - pos
	var dist := gap.length()
	var direction := gap.normalized()
	if dist < 0.55:
		pos = _points.pop_back()
		velocity = Vector3.ZERO
		if not _points.is_empty():
			# Re-check every new leg, including the hidden half of a detour.
			var goal: Vector3 = _points[0]
			if _obstacle(pos, goal) >= 0:
				_set_course(_course, _autoland)
			else:
				_points = [goal]
			return
		local = _course
		_course = -1
		mode = "pilot"
		yaw = 0.0
		pitch = -0.33
		if _autoland:
			_slot = local
			mode = "descend"
			clock = 0.0
		return
	var face := (pad(_course) - approach(_course)).normalized()
	var weight := smoothstep(0.0, 155.0, dist) if _points.size() == 1 else 1.0
	_aim(face.lerp(direction, weight).normalized(), dt)
	var speed := minf(282.0, sqrt(dist * 245.0))
	var aligned := smoothstep(-0.15, 0.95, direction.dot(forward()))
	speed *= lerpf(1.0, lerpf(0.16, 1.0, aligned), weight)
	velocity = direction * minf(dist / dt, move_toward(velocity.length(), speed, 120.0 * dt))
	pos += velocity * dt

func _clearance() -> void:
	var best := INF
	for i in worlds.size():
		var h := height(i)
		if h < best:
			local = i
			best = h
		if h < FLOOR:
			var normal: Vector3 = (pos - worlds[i].center).normalized()
			pos = worlds[i].center + normal * (float(worlds[i].radius) + FLOOR)
			velocity = velocity.slide(normal)
			safety = 0.75
	if pos.length() > BORDER:
		var normal := pos.normalized()
		pos = normal * BORDER
		velocity = velocity.slide(normal)
		safety = 0.75

func _vertical(dt: float) -> void:
	var up := mode == "ascend"
	var t := clampf(clock / (LAUNCH if up else DESCENT), 0.0, 1.0)
	var u := t if up else 1.0 - t
	var old := pos
	var ramp := smoothstep(0.0, 1.0, u)
	var arc := sin(ramp * PI)
	pos = pad(_slot).lerp(approach(_slot), ramp * ramp) + Vector3.UP * (42.0 + worlds[_slot].radius * 0.29) * arc
	pitch = -0.33 * ramp + (0.25 if up else -0.04) * arc
	yaw = 0.0
	velocity = (pos - old) / dt
	if t < 1.0: return
	velocity = Vector3.ZERO
	mode = "pilot" if up else "pad"
	if up:
		if _pending == "route": _depart()
	else:
		stamps[worlds[_slot].id] = true
		select_next()

func _warp() -> void:
	if clock >= JUMP * 0.5 and sector != _to_system:
		sector = _to_system
		worlds = systems[sector].worlds
		local = _to_world
		target = local
		pos = approach(local)
		yaw = 0.0
		pitch = -0.33
		jumps += 1
	if clock >= JUMP: mode = "pilot"

func advance(dt: float, stick := Vector2.ZERO, thrust := 0.0, lift := 0.0, boost := false, brake := false, mouse := Vector2.ZERO) -> void:
	if dt <= 0.0: return
	var old_yaw := yaw
	clock += dt
	safety = maxf(0.0, safety - dt)
	match mode:
		"ascend", "descend": _vertical(dt)
		"jump": _warp()
		"course":
			_fly_route(dt)
			if mode != "descend": _clearance()
		"pilot":
			yaw += stick.x * dt * 1.68 + clampf(mouse.x,-0.65,0.65)
			pitch = clampf(pitch + stick.y * dt * 1.32 - clampf(mouse.y,-0.65,0.65), -1.39, 1.39)
			var speed := 238.0 if boost else 86.0
			var desired := (forward() * thrust + Vector3.UP * lift).limit_length() * speed
			velocity = velocity.move_toward(Vector3.ZERO if brake else desired, dt * (274.0 if brake else 126.0))
			pos += velocity * dt
			_clearance()
	var roll := clampf(angle_difference(old_yaw, yaw) / dt * -0.27, -0.66, 0.66)
	bank = lerpf(bank, roll, 1.0 - exp(-dt * 4.5))
