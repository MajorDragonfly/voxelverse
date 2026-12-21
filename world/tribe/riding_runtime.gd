extends Node3D
## Near simulation alone moves the two actors. Only the trip and canonical
## feet are persisted. Routes, aim, camera and the saddle are reconstructed.
const Ride = preload("res://world/tribe/riding_order.gd")
const Seat = preload("res://world/tribe/riding_seat.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Text = preload("res://core/localization/ui_text.gd")
var controller: Node
var seat: Node3D
var following := false
var _animal := ""
var _handler := ""
var _route := PackedVector3Array()
var _generation := -1
var _speed := 0.0
var _stall := 0.0
var _last_check := Vector3.INF
var lens := preload("res://world/tribe/riding_camera.gd").new()
var aim_preview: Dictionary = {}
var _pointer := Vector2.ZERO
var _interval := 0.0
var _close_on_start := false
var _pace := 0.0

func _input(event: InputEvent) -> void:
	if event is InputEventMouse: _pointer = event.position

func _physics_process(delta: float) -> void:
	if controller.placement != Ride.KIND or not controller.is_active() or get_viewport().gui_get_hovered_control() != null:
		aim_preview.clear()
		_interval = 0.0
		return
	_interval -= delta
	if _interval > 0.0: return
	_interval = 0.065
	var hit: Dictionary = controller.ground_hit(_pointer)
	var mount: CharacterBody3D = controller.domestication.animals.get(_animal)
	if hit.is_empty() or not is_instance_valid(mount):
		aim_preview.clear()
		return
	var route := path_to(mount,hit.position)
	aim_preview = {"start":mount.global_position,"path":route,"goal":route[-1] if route.size() else hit.position}

func job() -> Dictionary:
	return Ride.trip(controller.village())

func owns(id: String) -> bool:
	return Ride.owns(controller.village(),id)

func expression(animal: Node3D) -> Dictionary:
	var trip := job()
	var actor: Node3D = controller.actors.get(trip.resident_id)
	var near: bool = is_instance_valid(actor) and trip.phase != "travel"
	var offset: Vector3 = animal._visual_root.global_basis.inverse() * (actor.global_position-animal.global_position) if near else Vector3.ZERO
	return {"active":true,"intent":"rest" if near else "herd","friendly_near":near,
		"look_target":actor,"look_yaw":clampf(atan2(-offset.x,-offset.z),-0.7,0.7) if near else 0.0}

func invalidate_route() -> void:
	_generation = -1
	_route.clear()
	_last_check = Vector3.INF

func clear_runtime() -> void:
	if is_instance_valid(seat): seat.release()
	seat = null
	lens.restore(controller)
	aim_preview.clear()
	_pace = 0.0
	_animal = ""
	_handler = ""
	following = false
	_stall = 0.0
	_speed = 0.0
	invalidate_route()

func after_registry_commit() -> void:
	if not is_instance_valid(seat) or not job().is_empty(): return
	if is_instance_valid(seat.resident):
		var member: Dictionary = controller.member_record(seat.resident_id)
		if not member.is_empty(): seat.resident.global_position = Space.resolve(self,member.position)
	clear_runtime()

func _notice(key: String) -> bool:
	controller.status = Text.text(key)
	controller.domestication.status = controller.status
	return false

func problem(handler: String, animal: String) -> String:
	var data: Dictionary = controller.village()
	var host: Node = controller.domestication
	if not job().is_empty() or not host.is_active(): return "RIDE_BUSY"
	var record: Dictionary = host.controller.record(animal)
	var member: Dictionary = controller.member_record(handler)
	if member.is_empty() or not is_instance_valid(host.handler_actor(handler)): return "RIDE_RESIDENT"
	if record.is_empty() or not host.animals.has(animal) or not is_instance_valid(host.animals[animal]): return "RIDE_MOUNT"
	if not host.animal_is_near(animal): return "RIDE_RESERVED"
	if not Ride.Home.local_place(record.position,data.anchor,Ride.RADIUS+1.5): return "RIDE_INVALID"
	var issue := Ride.available(data,member,record,host.resolve_suitability(record.species_id))
	if issue != "": return issue
	if host.frightened(animal): return "RIDE_REST"
	var view: Dictionary = controller.body().duplicate()
	view.domesticated_animals = {"registry":host.current_registry(),"sources":host.sources}
	if Ride.Plow._reserved(view,data,handler,animal): return "RIDE_RESERVED"
	if not host.animals[animal]._preview.body_socket("saddle.primary").has("world_transform"): return "RIDE_MOUNT"
	return ""

func aim(animal: String, close_view := false) -> bool:
	var handler: String = controller.domestication.chosen_handler()
	var reason := problem(handler,animal)
	if reason != "": return _notice(reason)
	_close_on_start = close_view
	_pointer = get_viewport().get_mouse_position()
	_handler = handler
	_animal = animal
	controller.placement = Ride.KIND
	_notice("RIDE_AIM")
	controller.panel.refresh()
	return true

func path_to(mount: CharacterBody3D, target: Vector3) -> PackedVector3Array:
	var empty := PackedVector3Array()
	if not target.is_finite() or controller.anchor().distance_to(target) > Ride.RADIUS or not Space.dry(mount,target): return empty
	var end: Vector3 = controller.navigation.snap(target)
	if not end.is_finite() or end.distance_to(target)>1.65 or controller.anchor().distance_to(end)>Ride.RADIUS \
			or mount.global_position.distance_to(end)<1.7 or not Space.dry(mount,end) or not _headroom(mount,end): return empty
	return _smooth(mount,controller.navigation.route(mount.global_position,end))

## A village graph uses cardinal edges. Join nearby waypoints only after
## sampling the intervening floor, cover, slope and the mounted envelope.
func _line_open(mount: CharacterBody3D, a: Vector3, b: Vector3) -> bool:
	var steps := ceili(a.distance_to(b)/0.42)
	var foot := a
	var up := mount.up_direction
	for i in range(1,steps+1):
		var sample := a.lerp(b,float(i)/steps)
		var hit := Space.floor_hit(mount,sample,0.82,1.64)
		if hit.is_empty() or hit.normal.dot(up)<0.89 or not Space.dry(mount,hit.position): return false
		if absf((hit.position-foot).dot(up))>0.53 or not _headroom(mount,hit.position): return false
		if controller.navigation._occupied(hit.position) or not controller.home._clear_space(hit.position+up*0.74): return false
		foot = hit.position
	return true

func _smooth(mount: CharacterBody3D, route: PackedVector3Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	var origin := mount.global_position
	var index := 0
	while index<route.size():
		var end := mini(index+5,route.size()-1)
		while end>index:
			if _line_open(mount,origin,route[end]): break
			end -= 1
		origin = route[end]
		result.append(origin)
		index = end+1
	return result

func confirm(point: Vector3) -> bool:
	var host: Node = controller.domestication
	if controller.placement != Ride.KIND or _handler != host.chosen_handler(): return _notice("RIDE_RESIDENT")
	var reason := problem(_handler,_animal)
	if reason != "": return _notice(reason)
	var mount: CharacterBody3D = host.actor_for(_animal)
	var route := path_to(mount,point)
	if route.is_empty() or not _headroom(mount,mount.global_position): return _notice("RIDE_INVALID")
	var actor: CharacterBody3D = controller.actors[_handler]
	var near := _flank(mount,actor)
	if not near.is_finite(): return _notice("RIDE_NO_SPACE")
	var data: Dictionary = controller.village()
	var before := data.duplicate(true)
	Ride.start(data, controller.member_record(_handler), _animal, Space.encode(self,route[-1]), Space.encode(self,near))
	if not controller._save_economy(before): return _notice("RIDE_SAVE")
	controller.placement = ""
	clear_runtime()
	following = _close_on_start
	_notice("RIDE_APPROACH")
	controller.panel.refresh()
	return true

func stop() -> bool:
	var trip := job()
	if trip.is_empty() or trip.stop or not controller.domestication.is_active(): return false
	var before: Dictionary = controller.village().duplicate(true)
	if trip.phase == "approach": Ride.finish(controller.village())
	else: trip.stop = true
	if not controller._save_economy(before): return _notice("RIDE_SAVE")
	if job().is_empty(): clear_runtime()
	_notice("RIDE_STOPPED")
	return true

func follow_camera(delta: float) -> void:
	if not following or job().is_empty() or not controller.camera_rig.held.is_empty() or controller.camera_rig.orbiting:
		following = false
		lens.restore(controller)
		return
	var mount: CharacterBody3D = controller.domestication.animals.get(job().animal_id)
	if is_instance_valid(mount):
		controller._focus = mount.global_position
		lens.track(controller,mount,delta)
	else: lens.restore(controller)

func _headroom(mount: CharacterBody3D, point: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.46
	shape.height = 2.45
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Space.frame(mount,point),point + mount.up_direction*1.67)
	query.collision_mask = 1 | 2
	query.exclude = [mount.get_rid(),controller.player.get_rid()]
	return mount.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _safe(mount: CharacterBody3D, point: Vector3) -> bool:
	var up := mount.up_direction
	if absf((point-mount.global_position).dot(up)) > 0.57 or not Space.dry(mount,point): return false
	var floor_hit := Space.floor_hit(mount,point,0.76,1.42)
	if floor_hit.is_empty() or floor_hit.position.distance_to(point)>0.26 or floor_hit.normal.dot(up)<0.7: return false
	if controller.anchor().distance_to(point)>21.95 or not controller.home._clear_space(point+up*0.79): return false
	var ray := PhysicsRayQueryParameters3D.create(mount.global_position+up*1.4,point+up*0.72,1|2,[mount.get_rid(),controller.player.get_rid()])
	if not mount.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): return false
	for id: String in controller.actors:
		var actor: Node3D = controller.actors[id]
		if id != _handler and not owns(id) and is_instance_valid(actor) and actor.global_position.distance_to(point) < 0.95: return false
	return true

func _flank(mount: CharacterBody3D, walker: CharacterBody3D = null) -> Vector3:
	var up := mount.up_direction
	var front: Vector3 = -mount.plow_rear_direction()
	var side := front.cross(up)
	if walker and side.dot(walker.global_position-mount.global_position)<0: side = -side
	for along: float in [0.0, -0.75, 0.75, -1.32, 1.32]:
		for sign_dir: int in [1,-1]:
			var test := mount.global_position + side*sign_dir*1.36 + front*along
			var floor_hit := Space.floor_hit(mount,test,0.78,1.58)
			if floor_hit.is_empty() or floor_hit.normal.dot(up)<0.7 or not _safe(mount,floor_hit.position): continue
			if walker and controller.navigation.route(walker.global_position,floor_hit.position).is_empty(): continue
			return floor_hit.position
	return Vector3.INF

func _sit(actor: CharacterBody3D, mount: CharacterBody3D) -> void:
	if is_instance_valid(seat) and seat.mount == mount and seat.resident == actor: return
	if is_instance_valid(seat): seat.release()
	seat = Seat.new()
	add_child(seat)
	seat.bind(controller,actor,mount)

func _finish(actor: CharacterBody3D, member: Dictionary, key: String) -> void:
	actor.velocity = Vector3.ZERO
	member.position = Space.encode(self,actor.global_position)
	Ride.finish(controller.village())
	controller._goals.erase(member.id)
	controller._routes.erase(member.id)
	controller._stalls.erase(member.id)
	clear_runtime()
	_notice(key)
	controller._saves.schedule_autosave(1.0)

func tick(member: Dictionary, actor: CharacterBody3D, delta: float, dt: float) -> void:
	_advance(member,actor,delta,dt)
	# Several physics intervals can precede one render. Refresh both endpoints
	# together here, then let the render pass include the preview's latest gait.
	if is_instance_valid(seat):
		seat.saddle.sync_pose()
		seat.pose(0.0)

func _advance(member: Dictionary, actor: CharacterBody3D, delta: float, dt: float) -> void:
	var trip := job()
	if trip.is_empty(): return
	var host: Node = controller.domestication
	var mount: CharacterBody3D = host.animals.get(trip.animal_id)
	if not is_instance_valid(mount) or not host.animal_is_near(trip.animal_id): return
	if host.frightened(trip.animal_id) or host.controller.record(trip.animal_id).health < 50.0 \
			or minf(member.hunger,member.hydration)<10.0: trip.stop = true
	var flank := Space.resolve(self,trip.flank)
	if trip.phase != "travel":
		mount.ride_drive(mount.global_position,delta,0.0,-mount.plow_rear_direction())
	if trip.phase == "approach":
		if trip.stop:
			_finish(actor,member,"RIDE_STOPPED")
			return
		var reached: bool = controller._walk(actor,member.id,flank,delta,minf(member.hunger,member.hydration),member,3.8,0.21)
		member.position = Space.encode(self,actor.global_position)
		if not reached: return
		if not _safe(mount,actor.global_position) or not _headroom(mount,mount.global_position):
			_finish(actor,member,"RIDE_NO_SPACE")
			return
		trip.flank = member.position.duplicate()
		member.blocked = false
		Ride.enter(trip,"mount")
		_notice("RIDE_MOUNTING")
		mount._preview.play_part_action("ear_perk",0.7)
		mount.get_node("ExpressionBehavior").react("friend")
	actor.velocity = Vector3.ZERO
	_sit(actor,mount)
	if trip.phase == "mount":
		trip.elapsed = clampf(trip.elapsed+(-dt if trip.stop else dt),0.0,Ride.UP_TIME)
		if trip.stop:
			if trip.elapsed<=0.0: _finish(actor,member,"RIDE_STOPPED")
			return
		if trip.elapsed < Ride.UP_TIME: return
		Ride.enter(trip,"travel")
		_notice("RIDE_TRAVEL")
	actor.global_position = mount.global_position
	Space.orient(actor)
	if trip.phase == "travel": _travel(member,mount,trip,delta,dt)
	actor.global_position = mount.global_position
	member.position = Space.encode(self,actor.global_position)
	if trip.phase != "dismount": return
	trip.elapsed = minf(trip.elapsed+dt,Ride.DOWN_TIME)
	if trip.elapsed<Ride.DOWN_TIME: return
	var floor_point := Space.resolve(self,trip.flank)
	if not _safe(mount,floor_point):
		Ride.enter(trip,"travel")
		trip.stop = true
		return
	actor.global_position = floor_point
	_finish(actor,member,"RIDE_STOPPED" if trip.stop else "RIDE_DONE")

func _travel(member: Dictionary, mount: CharacterBody3D, trip: Dictionary, delta: float, dt: float) -> void:
	var goal := Space.resolve(self,member.destination)
	var here := mount.global_position
	var remaining := (goal-here).slide(mount.up_direction).length()
	if trip.stop or remaining<0.24:
		mount.ride_drive(here,delta,0.0,-mount.plow_rear_direction())
		var dry := _flank(mount)
		if not dry.is_finite():
			var fallback := Space.resolve(self,trip.flank)
			if here.distance_to(fallback)>1.0 and _safe(mount,fallback): dry = fallback
		member.blocked = not dry.is_finite()
		if member.blocked: return
		trip.flank = Space.encode(self,dry)
		Ride.enter(trip,"dismount")
		_notice("RIDE_DOWN")
		mount._preview.play_part_action("ear_perk",0.55)
		return
	if controller.navigation.completed_generation != _generation:
		_generation = controller.navigation.completed_generation
		_route = controller.navigation.route(here,goal)
		if not _route.is_empty() and _route[-1].distance_to(goal)<1.65:
			if _route[-1].distance_to(goal)>0.05: _route.append(goal)
			_route = _smooth(mount,_route)
		else: _route.clear()
	while _route.size()>1 and (here-_route[0]).slide(mount.up_direction).length()<0.42: _route.remove_at(0)
	if _last_check.distance_to(here)>0.3:
		var safe := _flank(mount)
		if safe.is_finite():
			trip.flank = Space.encode(self,safe)
			_last_check = here
		else:
			trip.stop = true
			return
	var point := here if _route.is_empty() else _route[0]
	var forward := (point-here).slide(mount.up_direction).normalized()
	if forward.is_zero_approx() or not _headroom(mount,here+forward*0.48): point = here
	if _pace <= 0.0:
		var host: Node = controller.domestication
		var traits: Dictionary = host.resolve_suitability(host.controller.record(trip.animal_id).species_id)
		_pace = clampf(traits.movement_speed*2.0,2.0,6.2)
	_speed = move_toward(_speed,minf(_pace,sqrt(15.0*remaining)),dt*8.0)
	var alignment: float = -mount.plow_rear_direction().dot(forward)
	if alignment<0.24 and not forward.is_zero_approx() and point != here:
		_speed = 0.0
		mount.ride_drive(here,delta,0.0,forward)
		return
	mount.ride_drive(point,delta,_speed*clampf(alignment,0.3,1.0),-mount.plow_rear_direction())
	_stall = _stall+dt if here.distance_to(mount.global_position)<0.002 else 0.0
	member.blocked = _stall>0.6
	if _stall>2.0: trip.stop = true
