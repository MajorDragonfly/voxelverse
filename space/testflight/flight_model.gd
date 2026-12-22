extends RefCounted
## The chart keeps its compact orbital layout, now at 64 times the original
## linear scale. Every body keeps an independent landing direction in this run.
const Cube = preload("res://world/space/cube_sphere.gd")
const Landform = preload("res://space/testflight/landform.gd")
const Manual = preload("res://space/testflight/atmospheric_flight.gd")
const Walker = preload("res://space/testflight/ground_walk.gd")
const SCALE := 64.0
const Solar = preload("res://world/space/celestial_system.gd")
const Catalog = preload("res://world/space/galaxy_catalog.gd")
const SpaceCatalog = preload("res://core/campaign/space_catalog_contract.gd")
const LAUNCH := 6.6
const DESCENT := 7.4
const JUMP := 3.2
const BORDER := 2950.0*SCALE
const FLOOR := 15.0
const PADS := [Vector3.ZERO, Vector3(172, 249, -1160), Vector3(-296, 251, -515), Vector3(1190, -80, 250)]
const RADII := [198.0, 162.0, 78.0, 236.0]
var systems: Array[Dictionary] = []
var sector := 0
var worlds: Array[Dictionary] = []
var campaign_problem := ""
var target := 1
var local := 0
var home_sector := 0
var home_local := 0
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
var to_land := Vector3.ZERO
var walk := Walker.new()
var research := preload("res://space/testflight/expedition.gd").new()
var helm := Manual.new()
var axis := Basis.IDENTITY
var pin := Vector3.UP
var _origin_mode := "pilot"
var _arc_from := Vector3.UP
var _arc_to := Vector3.UP
var _arc_axis := Vector3.UP
var _arc_angle := 0.0
var _arc_time := 0.0
var _arc_radius := 0.0
var _arc_start := Basis.IDENTITY
var _slowing := false
var _points: Array[Vector3] = []

func _init(campaign_contract: Dictionary = {}, active_body: Dictionary = {}, home_body: Dictionary = {}) -> void:
	if not campaign_contract.is_empty() and not active_body.is_empty():
		_register_campaign(campaign_contract, active_body, home_body if not home_body.is_empty() else active_body)
	else:
		_register_trial()
	if systems.is_empty():
		return
	var start_system := 0
	var start_world := 0
	if not campaign_contract.is_empty():
		var start := _campaign_coordinates(str(active_body.id))
		if start != Vector2i(-1, -1):
			start_system = start.x
			start_world = start.y
		var home := _campaign_coordinates(str(campaign_contract.home_body_id))
		if home != Vector2i(-1, -1):
			home_sector = home.x
			home_local = home.y
	sector = start_system
	worlds = systems[sector].worlds
	local = start_world
	target = (local + 1) % worlds.size()
	pos = pad(local)
	stamps[worlds[local].id] = true


func _campaign_coordinates(body_id: String) -> Vector2i:
	for system_index: int in systems.size():
		for world_index: int in systems[system_index].worlds.size():
			if str(systems[system_index].worlds[world_index].campaign_body_id) == body_id:
				return Vector2i(system_index, world_index)
	return Vector2i(-1, -1)


func home_label() -> String:
	if home_sector < 0 or home_sector >= systems.size(): return ""
	var home_worlds: Array = systems[home_sector].worlds
	if home_local < 0 or home_local >= home_worlds.size(): return ""
	return str(home_worlds[home_local].title)


func _register_trial() -> void:
	var home := Solar.new()
	_register("m1", "Solis", home, ["m1:haven", "m1:ember", "m1:lune", "m1:aster"], 15838)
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
		_register(entry.id, entry.name, solar, [planets[0], planets[1], moon, planets[2]], _trial_system_seed(entry.id))
		if systems.size() == 4: break


func _register_campaign(contract: Dictionary, active_body: Dictionary, home_body: Dictionary) -> void:
	var catalog := Catalog.new(str(contract.universe_seed), int(contract.galaxy_index))
	var entries: Array = catalog.sector_at([0, 0, 0]).systems
	var used: Dictionary = {}
	var active_address: Dictionary = active_body.get("space_catalog_address", {})
	if not SpaceCatalog.validate_address(active_address).is_empty():
		campaign_problem = "unmapped_departure"
		return
	var campaign_by_system: Dictionary = {str(active_address.catalog_system_id): [active_body]}
	if active_body.id != home_body.id:
		var home_address: Dictionary = home_body.get("space_catalog_address", {})
		if SpaceCatalog.validate_address(home_address).is_empty():
			var home_system_id := str(home_address.catalog_system_id)
			if not campaign_by_system.has(home_system_id): campaign_by_system[home_system_id] = []
			campaign_by_system[home_system_id].append(home_body)
	for catalog_system_id: String in campaign_by_system:
		_register_campaign_system(catalog, campaign_by_system[catalog_system_id], contract)
		used[catalog_system_id] = true
	for entry: Dictionary in entries:
		if systems.size() >= 4: break
		if used.has(entry.id): continue
		var solar := Solar.from_catalog(catalog.system(entry.id))
		var destinations := _four_landables(solar)
		if destinations.size() < 4: continue
		_register(entry.id, entry.name, solar, destinations, SpaceCatalog.system_seed(contract, entry.id))
	if systems.is_empty(): campaign_problem = "unavailable_catalog"


func _register_campaign_system(catalog: RefCounted, bodies: Array, contract: Dictionary) -> void:
	if bodies.is_empty(): return
	var first_address: Dictionary = bodies[0].get("space_catalog_address", {})
	var catalog_system_id := str(first_address.catalog_system_id)
	var solar := Solar.from_catalog(catalog.system(catalog_system_id))
	var destinations := _four_landables(solar)
	if destinations.size() < 4: return
	var ids: Array = destinations.duplicate()
	var campaign_ids: Dictionary = {}
	var catalog_aliases: Dictionary = {}
	var registry_system_id := catalog_system_id
	for body: Dictionary in bodies:
		var address: Dictionary = body.get("space_catalog_address", {})
		var catalog_body_id := str(address.catalog_body_id)
		var slot := ids.find(catalog_body_id)
		if slot < 0: continue
		var original: Dictionary = solar.bodies.get(catalog_body_id, {})
		if original.is_empty(): continue
		solar.bodies.erase(catalog_body_id)
		var campaign_body := original.duplicate(true)
		var is_home: bool = str(body.id) == str(contract.home_body_id)
		campaign_body.merge({"id": body.id, "name": TranslationServer.translate("SPACE_CAMPAIGN_HOME") if is_home else str(original.name),
			"seed": int(body.seed)}, true)
		solar.bodies[body.id] = campaign_body
		ids[slot] = str(body.id)
		campaign_ids[str(body.id)] = true
		catalog_aliases[str(body.id)] = catalog_body_id
		if is_home or registry_system_id == catalog_system_id: registry_system_id = str(body.system_id)
	if campaign_ids.is_empty(): return
	var is_home_system: bool = catalog_system_id == str(contract.home_catalog_system_id)
	var seed_value: int = int(contract.home_system_seed) if is_home_system else SpaceCatalog.system_seed(contract, catalog_system_id)
	_register(registry_system_id, TranslationServer.translate("SPACE_CAMPAIGN_HOME_SYSTEM") if is_home_system else str(catalog.system(catalog_system_id).name),
		solar, ids, seed_value, campaign_ids, catalog_aliases)


func _four_landables(solar: RefCounted) -> Array[String]:
	var planets: Array[String] = []
	var moon := ""
	for id: String in solar.landable_ids():
		if solar.bodies[id].kind == "planet": planets.append(id)
		elif moon.is_empty(): moon = id
	if planets.size() < 3 or moon.is_empty(): return []
	return [planets[0], planets[1], moon, planets[2]]


func _trial_system_seed(id: String) -> int:
	return 1 + int(id.sha256_text().substr(0, 8).hex_to_int() % 2147483646)


func _register(id: String, title: String, solar: RefCounted, ids: Array, campaign_system_seed: int,
		campaign_body_ids: Dictionary = {}, catalog_aliases: Dictionary = {}) -> void:
	var list: Array[Dictionary] = []
	var n := systems.size()
	for i in ids.size():
		var obj: Dictionary = solar.bodies[ids[i]]
		var center: Vector3 = SCALE*PADS[i].rotated(Vector3.UP, 0.27 * n)
		var r := float(RADII[i]) * SCALE * (1.0 if n == 0 else 0.88 + posmod(int(obj.seed), 28) * 0.01)
		var entry := {"id":obj.id, "title":obj.name, "kind":obj.kind, "seed":obj.seed,
			"radius":r, "center":center, "climate":2 if i == 2 else posmod(i + n * 3, 6),
			"rings":i == 3 or (i == 1 and n == 0),"site":Vector3.UP,"nose":Vector3.FORWARD,
			"campaign_system_seed":campaign_system_seed,"planet_index":i,
			"campaign_body_id":str(obj.id) if campaign_body_ids.has(str(obj.id)) else "",
			"catalog_system_id":solar.catalog_id if not solar.catalog_id.is_empty() else id,
			"catalog_body_id":str(catalog_aliases.get(str(obj.id), obj.id))}
		entry.field = Landform.new(entry)
		research.total+=entry.field.sites.size()
		list.append(entry)
	systems.append({"id":id, "title":title, "binary":solar.binary, "worlds":list,
		"campaign_system_seed":campaign_system_seed})


func campaign_destination() -> Dictionary:
	if sector < 0 or sector >= systems.size() or local < 0 or local >= worlds.size(): return {}
	var world: Dictionary = worlds[local]
	return {"system_seed": int(world.campaign_system_seed), "planet_index": int(world.planet_index),
		"world_seed": int(world.seed), "body_id": str(world.campaign_body_id),
		"catalog_system_id": str(world.catalog_system_id), "catalog_body_id": str(world.catalog_body_id)}

func pad(index: int) -> Vector3:
	var w := worlds[index]
	return w.center+w.field.point(w.site,0.905)

func site_frame(index: int) -> Basis:
	return Cube.frame(worlds[index].site,worlds[index].nose)

func approach(index: int) -> Vector3:
	var r := float(worlds[index].radius)
	return pad(index) + site_frame(index)*Vector3(0, r*0.215+86.0,r*0.38)

func height(index: int) -> float:
	var w := worlds[index]
	var diff: Vector3 = pos-w.center
	return diff.length()-float(w.radius)-w.field.height(diff.normalized())

func near_port() -> bool:
	return height(local) <= float(worlds[local].radius) * 1.3 + 70.0

func forward() -> Vector3:
	var c := cos(pitch)
	return axis*Vector3(sin(yaw) * c, sin(pitch), -cos(yaw) * c)

func board() -> bool:
	if mode=="pad":
		walk.begin(worlds[local].field,worlds[local].site,site_frame(local))
		mode = "walk"
		return true
	if mode=="walk" and walk.can_board():
		mode = "pad"
		return true
	return false

func touchdown(up: Vector3) -> void:
	var w:=worlds[local]
	w.site=up
	w.nose=-Cube.frame(up,forward()).z
	axis=site_frame(local)
	pos=pad(local)
	velocity=Vector3.ZERO
	yaw=0
	pitch=0
	bank=0
	clock=0
	safety=0
	mode="pad"
	stamps[w.id]=true
	if target==local: select_next()

func survey() -> bool:
	if mode not in ["pad","pilot","course"] or not near_port(): return false
	cancel()
	_origin_mode = mode
	mode = "survey"
	pin = worlds[local].site
	if _origin_mode=="pilot" and pos.distance_to(approach(local))>2:
		pin = (pos-worlds[local].center).normalized()
	var goal := research.tracked(worlds[local])
	if not goal.is_empty(): pin=goal.landing
	return true

# Only the optional chart moves a pin off a physical landmark.
# The manual pilot can hover over it and steer to either side.
func chart_landing(d: Vector3) -> Vector3:
	var w := worlds[local]
	var item := research.nearest(w,d)
	if d.distance_to(item.up)*w.radius < research.WINGS: return item.landing
	return d

func confirm() -> bool:
	if mode!="survey": return false
	mode = _origin_mode
	return land(chart_landing(pin))

func land(selected := Vector3.ZERO) -> bool:
	if mode not in ["pad","pilot","course"] or not near_port(): return false
	if not selected.is_finite() or (selected!=Vector3.ZERO and not selected.is_normalized()): return false
	var d: Vector3 = worlds[local].site if selected==Vector3.ZERO else selected
	if mode=="pad":
		if d.distance_to(worlds[local].site)*worlds[local].radius < 1.0: return false
		launch()
		target = local
		_pending = "landing"
		to_land = d
	else:
		cancel()
		_start_arc(d)
	return true

func _start_arc(d: Vector3) -> void:
	target = local
	_slot = local
	if worlds[local].site!=d: worlds[local].nose=Vector3.FORWARD
	worlds[local].site = d
	velocity = Vector3.ZERO
	var w := worlds[local]
	var end := approach(local)
	var start: Vector3 = pos-w.center
	_arc_from = start.normalized()
	_arc_radius = start.length()
	_arc_to = (end-w.center).normalized()
	_arc_angle = _arc_from.angle_to(_arc_to)
	_arc_axis = _arc_from.cross(_arc_to)
	if _arc_axis.length_squared()<1e-10: _arc_axis = Cube.frame(_arc_from).x
	_arc_axis = _arc_axis.normalized()
	_arc_start = Basis.looking_at(forward(),axis.y)
	_arc_time = 1.05+_arc_angle*1.72+minf(1.7,pos.distance_to(end)/float(w.radius))
	clock = 0.0
	mode = "align"
	if pos.distance_to(end)<0.6 and axis.y.dot(d)>0.999 and absf(yaw)<0.02 and absf(pitch+0.52)<0.02:
		mode = "descend"

# Follow a great circle to a site even on the opposite hemisphere. Interpolate
# the whole frame so rolling across a pole cannot invert the camera.
func _align(dt: float) -> void:
	var w := worlds[_slot]
	var t := smoothstep(0.0,1.0,clock/_arc_time)
	var old := pos
	var end: Vector3 = approach(_slot)-w.center
	var normal := _arc_from.rotated(_arc_axis,_arc_angle*t)
	var radius := lerpf(_arc_radius,end.length(),t)+float(w.radius)*0.18*sin(t*PI)*minf(_arc_angle,1.0)
	radius = maxf(radius,w.radius+w.field.height(normal)+FLOOR)
	pos = w.center+normal*radius
	velocity = (pos-old)/dt
	yaw = 0
	pitch = 0
	axis = _arc_start.slerp(site_frame(_slot)*Basis(Vector3.RIGHT,-0.52),t).orthonormalized()
	if t>=1:
		pos = approach(_slot)
		axis = site_frame(_slot)
		pitch = -0.52
		velocity = Vector3.ZERO
		mode = "descend"
		clock = 0

func select_next() -> void:
	if mode not in ["pad", "pilot", "course"]: return
	if mode == "course": cancel()
	target = (target + 1) % worlds.size()
	if mode == "pad" and target == local: target = (target + 1) % worlds.size()

func cancel() -> void:
	if mode == "survey":
		mode = _origin_mode
	elif mode == "course":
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
	return not _pending.is_empty()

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
		_set_course(target)

# Move through the intervening space. A tangent waypoint keeps the flight
# out of a globe even when the pilot starts behind or beneath another world.
func _set_course(index: int) -> void:
	_course = index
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
		_points.append(center + tangent * (float(worlds[hit].radius) + 66.0*SCALE))
	mode = "course"

func _obstacle(a: Vector3, b: Vector3) -> int:
	var hit := -1
	var d := INF
	for i in worlds.size():
		var center: Vector3 = worlds[i].center
		var nearest := Geometry3D.get_closest_point_to_segment(center, a, b)
		var limit := minf(a.distance_to(center) - 0.05, float(worlds[i].radius) *1.055 + FLOOR)
		if nearest.distance_to(center) < limit and nearest.distance_squared_to(a) < d:
			d = nearest.distance_squared_to(a)
			hit = i
	return hit

func _aim(direction: Vector3, dt: float) -> void:
	direction = axis.transposed()*direction
	var rate := 1.0 - exp(-dt * 4.2)
	if absf(direction.x) + absf(direction.z) > 0.001:
		yaw = lerp_angle(yaw, atan2(direction.x, -direction.z), rate)
	pitch = lerpf(pitch, clampf(asin(clampf(direction.y, -1.0, 1.0)), -1.28, 1.28), rate)

func _fly_route(dt: float) -> void:
	if _slowing:
		velocity = velocity.move_toward(Vector3.ZERO,dt*420.0*SCALE)
		pos += velocity*dt
		if velocity.is_zero_approx(): _set_course(_course)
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
				_set_course(_course)
			else:
				_points = [goal]
			return
		local = _course
		_course = -1
		mode = "pilot"
		yaw = 0.0
		axis = site_frame(local)
		pitch = -0.52
		return
	var landing_axis := site_frame(_course)
	if _points.size()==1 and dist<220.0*SCALE:
		axis = axis.slerp(landing_axis,1.0-exp(-dt*5.5)).orthonormalized()
	var face := (pad(_course) - approach(_course)).normalized()
	var weight := smoothstep(0.0, 180.0*SCALE, dist) if _points.size() == 1 else 1.0
	_aim(face.lerp(direction, weight).normalized(), dt)
	var speed := minf(228.0*SCALE, sqrt(dist * 175.0*SCALE))
	var aligned := smoothstep(-0.15, 0.95, direction.dot(forward()))
	speed *= lerpf(1.0, lerpf(0.16, 1.0, aligned), weight)
	velocity = direction * minf(dist / dt, move_toward(velocity.length(), speed, 108.0 * SCALE * dt))
	pos += velocity * dt

func _clearance(manual := false) -> void:
	var best := INF
	for i in worlds.size():
		var h := height(i)
		if h < best:
			local = i
			best = h
		if h < FLOOR and not manual:
			var normal: Vector3 = (pos - worlds[i].center).normalized()
			pos += normal*(FLOOR-h)
			velocity = velocity.slide(normal)
			safety = 0.75
	if pos.length() > BORDER:
		var normal := pos.normalized()
		pos = normal * BORDER
		velocity = velocity.slide(normal)
		safety = 0.75

func _vertical(dt: float) -> void:
	var up := mode=="ascend"
	var t := clampf(clock/(LAUNCH if up else DESCENT),0.0,1.0)
	var u := t if up else 1.0-t
	var old := pos
	var ramp := smoothstep(0.0,1.0,u)
	var r := float(worlds[_slot].radius)
	axis = site_frame(_slot)
	# Low-speed final metres followed by the high orbital arc.
	pos = pad(_slot)+axis*Vector3(0,86.0*ramp+r*0.215*pow(ramp,3.0),r*0.38*pow(ramp,4.0))
	pitch = -0.52*ramp+(0.27 if up else 0.04)*sin(ramp*PI)
	yaw = 0
	velocity = (pos-old)/dt
	if t<1: return
	velocity = Vector3.ZERO
	mode = "pilot" if up else "pad"
	local = _slot
	if up:
		if _pending=="route": _depart()
		elif _pending=="landing":
			_pending = ""
			_start_arc(to_land)
	else:
		stamps[worlds[_slot].id]=true
		select_next()

func _warp() -> void:
	if clock >= JUMP * 0.5 and sector != _to_system:
		sector = _to_system
		worlds = systems[sector].worlds
		local = _to_world
		target = local
		pos = approach(local)
		yaw = 0.0
		axis = site_frame(local)
		pitch = -0.52
		jumps += 1
	if clock >= JUMP: mode = "pilot"

func advance(dt: float, stick := Vector2.ZERO, thrust := 0.0, lift := 0.0, boost := false, brake := false, mouse := Vector2.ZERO) -> void:
	if dt <= 0.0 or mode in ["survey","walk"]: return
	var old_yaw := yaw
	clock += dt
	safety = maxf(0.0, safety - dt)
	if mode!="pilot": helm.reset()
	# A tap keeps the long launch. Holding lift or steering lets the pilot
	# take control as soon as the landing struts leave the ground.
	if mode=="ascend" and not route_queued() and clock>=0.32 and (lift!=0 or thrust!=0 or stick!=Vector2.ZERO or brake):
		mode="pilot"
		velocity=velocity.limit_length(12.0)
		clock=0
	match mode:
		"ascend", "descend": _vertical(dt)
		"jump": _warp()
		"align": _align(dt)
		"course":
			_fly_route(dt)
			if mode != "descend": _clearance()
		"pilot":
			helm.fly(self,dt,stick,thrust,lift,boost,brake,mouse)
			if mode=="pilot": _clearance(true)
	var roll := clampf(angle_difference(old_yaw, yaw) / dt * -0.27, -0.66, 0.66)
	bank = lerpf(bank, roll, 1.0 - exp(-dt * 4.5)) if mode!="pad" else 0.0
