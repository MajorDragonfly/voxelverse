extends RefCounted
## Full models of existing residents. Only the near actor owns physics,
## scan groups, needs and saves. Keep a warm ring for a rapid camera turn.
const Space = preload("res://world/surface/gameplay_space.gd")
const Encoding = preload("res://world/fauna/domestication/domestication_contract.gd")
const SkinJob = preload("res://world/surface/wildlife_skin_job.gd")
const Wildlife = preload("res://creatures/wildlife/procedural_wildlife_v7.gd")
# Four residents per cell in the 5 x 5 window plus catalog / border slots.
const MAX_VIEWS := 112
var views := {}
var _waiting: Array[Dictionary] = []
var _skin := SkinJob.new()
var _pending := ""
var _design := {}
var _camera_direction := Vector3.ZERO
var _assembly: Assembly
var _source := {}


# Construct a hidden, detached model over multiple spare frames. No partial
# figure can be rendered. All parts use the same builders as the live actor.
class Assembly extends "res://creatures/runtime/creature_runtime_preview.gd":
	var cursor := 0

	func begin(design: Dictionary, young: bool) -> void:
		blueprint = design
		juvenile = young
		build_part_pickers = false
		_prepare_render_design()
		_create_body()
		Anatomy.ensure_anchors(_render_design, true)
		Anatomy.rebind_all_parts(_render_design)

	func assemble(deadline: int) -> bool:
		var parts: Array = _render_design.parts
		while cursor < parts.size():
			_create_part_instance(parts[cursor], cursor)
			cursor += 1
			if Time.get_ticks_usec() >= deadline: return false
		if cursor == parts.size():
			LimbRig.level_legs(self, get_node("BodyV4/SculptedSkin").mesh.get_aabb().position.y)
			cursor += 1
			if Time.get_ticks_usec() >= deadline: return false
		_finish_render_design()
		return true

	func _ready() -> void:
		# Already assembled off-tree. Do not discard it on attachment.
		set_process(false)


class Walker extends Node3D:
	var visual: Node3D
	var model: Node3D
	var home: Vector3
	var remaining := Vector3.ZERO
	var facing := 0.0
	var speed := 0.0
	var turn := 1.0
	var clock := 0.0
	var retry := 0.0
	var radius := 1.0
	var rank := ""
	var rng := RandomNumberGenerator.new()

	func surface_origin_shifted(shift: Vector3) -> void:
		home += shift

	# Route segments are short, tangent to the planet and confined to the
	# resident's patch. Sample terrain only at a new segment, never per leg.
	func _route() -> void:
		var up := global_basis.y
		var inward := (home - global_position).slide(up)
		var heading := -visual.global_basis.z
		if inward.length_squared() > 5.76:
			heading = heading.lerp(inward.normalized().rotated(up, turn * 0.6), 0.76).normalized()
		else:
			heading = heading.rotated(up, rng.randf_range(-0.49, 0.49))
		for angle in [0.0, turn * 1.22, -turn * 1.22, PI]:
			var step := heading.rotated(up, angle) * rng.randf_range(0.85, 1.35)
			if (inward - step).length_squared() > 15.21: continue
			var target := global_position + step
			var environment := Space.environment(self, target)
			if float(environment.height) <= float(environment.get("water_level", 0.0)) + 0.16: continue
			target += up * (float(environment.height) - float(environment.altitude) + 0.03)
			var floor_hit := Space.floor_hit(self, target)
			if not floor_hit.is_empty():
				if floor_hit.normal.dot(up) < 0.88: continue
				target = floor_hit.position + up * 0.03
			if absf((target - global_position).dot(up)) > 0.38: continue
			var lift := up * clampf(model.scale.x * 0.68, 0.32, 1.05)
			var ray := PhysicsRayQueryParameters3D.create(global_position + lift, target + lift, 1 | 2)
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
			remaining = target - global_position
			var local := global_basis.inverse() * step
			facing = atan2(-local.x, -local.z)
			return
		retry = rng.randf_range(0.20, 0.48)
		turn = -turn

	func advance(dt: float, eye: Vector3) -> void:
		retry -= dt
		if remaining.is_zero_approx() and retry <= 0.0: _route()
		visual.rotation.y = lerp_angle(visual.rotation.y, facing, 1.0 - exp(-7.0 * dt))
		var pace := speed * clampf(cos(facing - visual.rotation.y), 0.0, 1.0)
		var motion := remaining.limit_length(pace * dt)
		remaining -= motion
		global_position += motion
		var rate := motion.length() / dt
		model.set_motion("walk" if rate > 0.08 else "idle")
		model.set_process(false)
		# Translation follows every frame. Stagger more distant joint solves.
		clock += dt
		var near := global_position.distance_squared_to(eye) < 28.0 * 28.0
		var interval := 1.0 / 30.0
		if clock >= interval or near:
			model.set_locomotion_speed(rate, speed)
			var step := clock
			clock = 0.0 if near else fmod(clock, interval)
			model._process(step - clock)


func _inside(planes: Array[Plane], point: Vector3, radius: float) -> bool:
	for plane in planes:
		if plane.distance_to(point) > radius: return false
	return true


func can_restore_nearby(draw: Walker, point: Vector3) -> bool:
	# Only unseen walkers stop moving. Never move a visible body or make
	# a replacement appear inside the view, including its outstretched limbs.
	var camera := draw.get_viewport().get_camera_3d()
	if camera == null: return false
	var planes := camera.get_frustum()
	return not _inside(planes, draw.global_position, draw.radius) and not _inside(planes, point, draw.radius)


func advance(host: Node, delta: float) -> void:
	if delta <= 0.0 or views.is_empty(): return
	var camera: Camera3D = host.get_viewport().get_camera_3d()
	var planes: Array[Plane] = []
	if camera != null: planes = camera.get_frustum()
	var eye: Vector3 = host.player.global_position
	for draw: Walker in views.values():
		if _inside(planes, draw.global_position, draw.radius):
			draw.advance(minf(delta, 0.1), eye)


func sync(host: Node, wanted: Dictionary, owned: Dictionary, arriving := false) -> void:
	var candidates: Array[Dictionary] = []
	var eye: Vector3 = host.player.global_position
	var camera: Camera3D = host.get_viewport().get_camera_3d()
	var planes: Array[Plane] = []
	if camera != null:
		_camera_direction = camera.global_basis.z
		planes = camera.get_frustum()
	for key: String in wanted:
		var region: Dictionary = host.storage.loaded_region(key)
		for record: Dictionary in region.get("objects", {}).values():
			if host.animals.has(record.id) or owned.has(record.id) or record.get("encounter", {}).get("dead", false): continue
			var point: Vector3 = host.adapter.to_local(record.location)
			var dist := point.distance_squared_to(eye)
			# The old six-metre exclusion hid visible residents right in
			# front of the player. Reserve just the arrival capsule.
			if arriving and dist < 1.5 * 1.5: continue
			# The loaded window is the range. On crowded legacy saves prioritise
			# the camera before distance, including limbs near the screen edge.
			var priority := dist if _inside(planes, point, 3.0) else dist + 1000000.0
			candidates.append({"record":record, "priority":priority})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.priority < b.priority)
	var keep := {}
	_waiting.clear()
	for i in mini(candidates.size(), MAX_VIEWS):
		var record: Dictionary = candidates[i].record
		keep[record.id] = true
		if not views.has(record.id) and (_assembly == null or record.id != _pending): _waiting.append(record)
	if not _pending.is_empty() and not keep.has(_pending): _discard()
	for id: String in views.keys():
		if not keep.has(id): remove(id)


func pending() -> bool:
	return _assembly != null or not _waiting.is_empty()


func prepare(host: Node, loading := false) -> void:
	var deadline := Time.get_ticks_usec() + (11500 if loading else 2450)
	_prepare_one(host, deadline)
	# Behind the loading screen drain inexpensive cached parts together.
	# Never wait for a worker or monopolise a live frame.
	while loading and Time.get_ticks_usec() < deadline and pending():
		if _skin.worker_busy() or views.size() >= MAX_VIEWS: break
		_prepare_one(host, deadline)


func _prepare_one(host: Node, deadline: int) -> void:
	if _assembly != null:
		_publish(host, deadline)
		return
	if _skin.receive() or _skin.published_part: return
	if _waiting.is_empty() or views.size() >= MAX_VIEWS: return
	var camera: Camera3D = host.get_viewport().get_camera_3d()
	if camera != null and _camera_direction.dot(camera.global_basis.z) < 0.96:
		_camera_direction = camera.global_basis.z
		var front: Array[Dictionary] = []
		var back: Array[Dictionary] = []
		for row: Dictionary in _waiting:
			if camera.is_position_in_frustum(host.adapter.to_local(row.location)): front.append(row)
			else: back.append(row)
		_waiting = front + back
	var record: Dictionary = _waiting.front()
	var id: String = record.id
	if views.has(id) or host.animals.has(id) or host._reserved(id) or record.get("encounter", {}).get("dead", false):
		_waiting.pop_front()
		return
	if _pending != id:
		_pending = id
		_design = Wildlife.visual_design(Encoding.decode(record.blueprint), host.wild_rank(record), host.wild_origin(record))
	if not _skin.request(_design): return
	_waiting.pop_front()
	_source = record
	_assembly = Assembly.new()
	_assembly.begin(_design, host.wild_rank(record) == "young")
	if Time.get_ticks_usec() < deadline: _publish(host, deadline)


func _publish(host: Node, deadline: int) -> void:
	var record := _source
	var id: String = record.id
	if views.has(id) or host.animals.has(id) or host._reserved(id) or record.get("encounter", {}).get("dead", false):
		_discard()
		return
	if not _assembly.assemble(deadline): return
	var draw := _add(host, record, host.adapter.to_local(record.location))
	var species: Dictionary = host.Catalog.species_for(host.body().fauna_catalog, str(record.get("catalog_species_id", "")))
	var size := Wildlife.individual_size(record.species_seed, record.individual_seed, species, draw.rank)
	var floor_offset := -0.015 if species.is_empty() and draw.rank.is_empty() else 0.0
	draw.visual = Wildlife.build_visual(draw, _design, draw.rank, size, floor_offset, _assembly)
	_assembly = null
	draw.visual.rotation.y = draw.rng.randf_range(-PI, PI)
	_start(draw)
	_discard()


func _discard() -> void:
	if _assembly != null: _assembly.free()
	_assembly = null
	_source = {}
	_design = {}
	_pending = ""


func _add(host: Node, record: Dictionary, point: Vector3) -> Walker:
	var draw := Walker.new()
	draw.rank = host.wild_rank(record)
	draw.rng.seed = int(record.individual_seed) + 31 * int(record.species_seed)
	host.get_parent().add_child(draw)
	draw.global_position = point
	Space.orient(draw)
	Space.track(draw, "distant:" + record.id)
	draw.home = draw.global_position
	views[record.id] = draw
	return draw


func _start(draw: Walker) -> void:
	draw.model = draw.visual.get_node("ModularWildlifeCreature")
	draw.model.set_process(false)
	draw.model.set_expression_pose({})
	draw.radius = maxf(2.4, draw.model.scale.x * 4.5)
	draw.facing = draw.visual.rotation.y
	draw.speed = draw.rng.randf_range(1.35, 2.1) * clampf(draw.model.scale.x, 0.45, 1.0)
	draw.turn = 1.0 if draw.rng.randf() > 0.5 else -1.0
	draw.clock = draw.rng.randf_range(0.0, 0.033)


func retire(host: Node, record: Dictionary, actor: Node3D) -> void:
	if actor.is_dead or views.size() >= MAX_VIEWS or views.has(record.id) or host._reserved(record.id): return
	var draw := _add(host, record, actor.global_position)
	draw.visual = actor._visual_root
	draw.visual.reparent(draw, false)
	_start(draw)


func remove(id: String) -> void:
	if id == _pending: _discard()
	var draw: Node3D = views.get(id)
	views.erase(id)
	if not is_instance_valid(draw): return
	Space.untrack(draw)
	draw.hide()
	draw.queue_free()


func clear() -> void:
	_skin.close()
	_waiting.clear()
	_discard()
	for id: String in views.keys(): remove(id)
