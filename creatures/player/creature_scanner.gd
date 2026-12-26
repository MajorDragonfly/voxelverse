extends Node

signal scan_completed(species_key: String)
const Tracker = preload("res://core/discovery/scan_tracker.gd")
const Silhouette = preload("res://core/discovery/scan_silhouette.gd")
# A rock, another animal or a terrain triangle is not a convex box.
# Thousands of adjacent hidden triangles must not each fire a physics query.
const HIDDEN_CONTACTS := 24
var tracker := Tracker.new()
var silhouette := Silhouette.new()
var target_pixel := Vector2.ZERO
var last_query_usec: int = 0
var last_scan_rays: int = 0
var last_obstruction_candidates: int = 0
var last_reticle_obstructions: int = 0
var _fully_occluded: Dictionary = {}
var _visual_obstructions: Dictionary[Node3D, AABB] = {}
var target: Node3D
var known: bool = false
var _player: Node
var _progression: Node
var _world_seed: int = 0
var _campaign_id: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent()
	_progression = get_node("/root/ProgressionService")
	_player.inspection_mode_changed.connect(func(_enabled: bool): reset())

func prepare_actor(actor: Node3D) -> void:
	silhouette.prepare_actor(actor)
	set_process(true)

func _process(_delta: float) -> void:
	if not get_tree().paused and not silhouette.prepare_step(): set_process(false)

func _exit_tree() -> void:
	silhouette.close()

func active() -> bool:
	if not is_inside_tree() or is_queued_for_deletion(): return false
	var flow := get_node_or_null("/root/SessionFlow")
	return is_instance_valid(_player) and _player.is_physics_processing() and _player.inspection_mode_enabled and not _player.is_dead and not get_tree().paused and (flow == null or not flow.loading) and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless")

func reset() -> void:
	tracker.reset()
	target = null
	known = false
	target_pixel = Vector2.ZERO

func get_scan_target() -> Node3D:
	var started: int = Time.get_ticks_usec()
	last_scan_rays = 0
	_fully_occluded.clear()
	target_pixel = Vector2.ZERO
	if is_instance_valid(_player) and is_instance_valid(_player._gameplay_camera):
		silhouette.begin_query(_player._gameplay_camera)
	var result: Node3D = _choose_target()
	last_reticle_obstructions = _visual_obstructions.size()
	silhouette.end_query()
	# No strong actor references survive a query or hold unloaded colonies alive.
	_visual_obstructions.clear()
	last_query_usec = Time.get_ticks_usec() - started
	return result

func _choose_target() -> Node3D:
	_visual_obstructions.clear()
	last_obstruction_candidates = 0
	if not is_instance_valid(_player) or not is_instance_valid(_player._gameplay_camera): return null
	var circle: Dictionary = _player._scan_circle()
	var previous: Node3D = target if is_instance_valid(target) else null
	var candidates: Array[Dictionary] = []
	var loaded: Dictionary[Node3D, AABB] = {}
	# Every camera-to-contact segment for an eligible actor stays inside a
	# sphere that contains the camera and that actor's complete visual bounds.
	# Derive that sphere before filtering foreign occluders: an animated limb
	# can be outside the origin-selection radius and still be the real contact.
	var obstruction_radius: float = maxf(_player.inspection_radius,
		_player.global_position.distance_to(_player._gameplay_camera.global_position))
	for group_name: StringName in [&"wildlife", &"wildlife_nest"]:
		for value: Node in get_tree().get_nodes_in_group(group_name):
			var candidate := value as Node3D
			if candidate == null or candidate.is_queued_for_deletion(): continue
			if loaded.has(candidate): continue
			var bounds := silhouette.world_bounds(candidate, true)
			if bounds.size == Vector3.ZERO: continue
			loaded[candidate] = bounds
			var distance: float = _player.global_position.distance_to(candidate.global_position)
			var nest: bool = candidate.is_in_group(&"wildlife_nest")
			if not nest and (not candidate.has_method("get_inspection_data") or bool(candidate.get("is_dead"))): continue
			if distance > _player.inspection_radius: continue
			# A separated box cannot touch the disc or any ray through it.
			# Check the current pose before capsule projection and ranking.
			if not silhouette.bounds_in_reticle(_player._gameplay_camera, bounds, circle): continue
			var far_corner: Vector3 = (bounds.get_center() - _player.global_position).abs() + bounds.size * 0.5
			obstruction_radius = maxf(obstruction_radius, far_corner.length())
			# Proximity orders visibility work; it never establishes eligibility.
			var rank: Dictionary = _player._scan_contact(candidate, circle)
			var score: float = float(rank.score) if not rank.is_empty() else _player._gameplay_camera.unproject_position(candidate.global_position).distance_to(circle.center) / float(circle.radius)
			candidates.append({"target": candidate, "rank": rank, "score": score + distance * 0.001, "nest": nest})
	# Keep the range and the reticle stages distinct. A giant or a carcass
	# can still occlude the contact despite being ineligible for selection.
	for obstruction: Node3D in loaded:
		var bounds := loaded[obstruction]
		if not Silhouette.overlaps_sphere(bounds, _player.global_position, obstruction_radius): continue
		last_obstruction_candidates += 1
		if silhouette.bounds_in_reticle(_player._gameplay_camera, bounds, circle):
			_visual_obstructions[obstruction] = bounds
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score < b.score)
	# The existing hysteresis retains the previous visible target whenever it
	# is within 0.12 of the best visible score. Prove that case first using the
	# lowest candidate score as a conservative bound; do not exhaust thousands
	# of hidden surfaces just to arrive at the same retained target afterward.
	var previous_checked := false
	if previous != null and not candidates.is_empty():
		for entry: Dictionary in candidates:
			if entry.target != previous or float(entry.score) > float(candidates.front().score) + 0.12: continue
			previous_checked = true
			var retained: Dictionary = _visible_contact(entry, circle)
			if not retained.is_empty():
				target_pixel = retained.pixel
				return retained.target
			break
	var best: Dictionary = {}
	for entry: Dictionary in candidates:
		if previous_checked and entry.target == previous: continue
		var visible: Dictionary = _visible_contact(entry, circle)
		if visible.is_empty(): continue
		best = visible
		break
	if best.is_empty(): return null
	# Only the former target can override the nearest visible result. Other,
	# lower-ranked animals cannot change this choice and need no triangle query.
	var chosen: Dictionary = best
	if best.target != previous:
		for entry: Dictionary in candidates:
			if previous_checked and entry.target == previous: continue
			if entry.target != previous or float(entry.score) > float(best.score) + 0.12: continue
			var retained: Dictionary = _visible_contact(entry, circle)
			if not retained.is_empty(): chosen = retained
			break
	target_pixel = chosen.pixel
	return chosen.target

func _visible_contact(entry: Dictionary, circle: Dictionary) -> Dictionary:
	var candidate: Node3D = entry.target
	var camera: Camera3D = _player._gameplay_camera
	for offset: Vector2 in [Vector2.ZERO, Vector2(0.9, 0), Vector2(-0.9, 0), Vector2(0, 0.9), Vector2(0, -0.9)]:
		var direct: Dictionary = silhouette.ray_contact(camera, candidate, circle.center + offset * float(circle.radius), circle)
		if not direct.is_empty() and _mesh_visible(candidate, direct):
			direct.score = entry.score
			direct.target = candidate
			return direct
		if _fully_occluded.has(candidate.get_instance_id()): return {}
	# Nests share the same visual predicate. Their query cylinder also contains
	# empty space and cannot prove that the nest mesh overlaps the drawn disc.
	# Keep exact subpixel and thin-limb contacts. Count only real contacts
	# that fail line of sight, not broad phase misses or test triangles.
	var hidden: Array[int] = [0]
	var visible: Array[Dictionary] = silhouette.contacts(camera, candidate, circle,
		func(point: Dictionary) -> int:
			if _mesh_visible(candidate, point): return 1
			hidden[0] += 1
			return -1 if hidden[0] >= HIDDEN_CONTACTS or _fully_occluded.has(candidate.get_instance_id()) else 0)
	if visible.is_empty():
		if hidden[0] < HIDDEN_CONTACTS or _fully_occluded.has(candidate.get_instance_id()): return {}
		# A run of blocked contacts often belongs to the same body part.
		# Probe the whole disc before giving up, retaining only an exact
		# visible triangle from the current pose. No cached visibility.
		for index in 16:
			var radius := 0.46 if index < 8 else 0.88
			var angle := index*TAU/8.0 + (0.0 if index < 8 else PI/8.0)
			var pixel: Vector2 = circle.center + Vector2.from_angle(angle)*radius*float(circle.radius)
			var direct: Dictionary = silhouette.ray_contact(camera, candidate, pixel, circle)
			if not direct.is_empty() and _mesh_visible(candidate, direct):
				direct.score = entry.score
				direct.target = candidate
				return direct
		return {}
	var contact: Dictionary = visible.front()
	contact.score = entry.score
	contact.target = candidate
	return contact

func _mesh_visible(candidate: Node3D, contact: Dictionary) -> bool:
	last_scan_rays += 1
	var camera: Camera3D = _player._gameplay_camera
	var origin: Vector3 = camera.project_ray_origin(contact.pixel)
	# The endpoint is on a real visual triangle; the animal's movement capsule
	# must not reject a tail/foot outside that capsule or invent an invisible hit.
	var exclude: Array[RID] = [_player.get_rid()]
	if candidate is CollisionObject3D: exclude.append(candidate.get_rid())
	if candidate.is_in_group(&"wildlife_nest"):
		for child: Node in candidate.get_children():
			if child is CollisionObject3D: exclude.append(child.get_rid())
	var query := PhysicsRayQueryParameters3D.create(origin, contact.point, 5, exclude)
	query.collide_with_areas = true
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	var checked: Dictionary = {}
	# A movement capsule can intersect this ray in an empty gap between body
	# parts. Only actual visible foreign geometry at this pixel blocks scanning.
	while not hit.is_empty():
		var obstruction: Node3D = _player._resolve_interaction_target(hit.collider) as Node3D
		if obstruction == null or not (obstruction.is_in_group(&"wildlife") or obstruction.is_in_group(&"wildlife_nest")): break
		checked[obstruction.get_instance_id()] = true
		if silhouette.occludes(camera, obstruction, contact.pixel, contact.point): return false
		exclude.append(hit.collider.get_rid())
		query.exclude = exclude
		last_scan_rays += 1
		hit = _player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		# Animated tails/limbs can lie outside a foreign movement capsule too.
		# A physics miss therefore cannot prove that this pixel is unobstructed.
		for obstruction: Node3D in _visual_obstructions:
			if obstruction == candidate or checked.has(obstruction.get_instance_id()): continue
			if _visual_obstructions[obstruction].intersects_segment(origin, contact.point) == null: continue
			if silhouette.occludes(camera, obstruction, contact.pixel, contact.point): return false
		return true
	# A solid convex box that covers every corner of the actual visual bounds
	# covers every point inside those bounds. Stop exhaustive surface probing.
	# Wildlife colliders cannot prove visual occlusion and never use this path.
	var blocker: CollisionObject3D = hit.collider as CollisionObject3D
	if blocker != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE and not blocker.is_in_group(&"wildlife"):
		var owner_id: int = blocker.shape_find_owner(int(hit.shape))
		var shape_node: Node = blocker.shape_owner_get_owner(owner_id)
		if shape_node is CollisionShape3D and shape_node.shape is BoxShape3D:
			var transform: Transform3D = shape_node.global_transform.affine_inverse()
			var bounds: AABB = silhouette.world_bounds(candidate)
			var box := AABB(-shape_node.shape.size * 0.5, shape_node.shape.size)
			var covered: bool = bounds.size != Vector3.ZERO
			for index in range(8):
				var corner: Vector3 = bounds.get_endpoint(index)
				if camera.is_position_behind(corner) or box.intersects_segment(transform * origin, transform * corner) == null:
					covered = false
					break
			if covered: _fully_occluded[candidate.get_instance_id()] = true
	return false

func _physics_process(delta: float) -> void:
	if not active():
		reset()
		return
	var state: Node = get_node("/root/GameState")
	var seed_value: int = state.get_world_seed()
	var identity: String = state.campaign.data.id
	if seed_value != _world_seed or identity != _campaign_id:
		reset()
		_world_seed = seed_value
		_campaign_id = identity
	var aimed: Node3D = get_scan_target()
	var changed: bool = aimed != target
	target = aimed
	known = false
	if target == null:
		tracker.reset()
		return
	var scan_delta := delta
	if _progression.creature_talent("creature.exploration.focus"):
		scan_delta *= float(_player.get_behavior_multiplier("scan_speed"))
	if target.is_in_group(&"wildlife_nest"):
		var nest_id: String = str(target.colony.get("id", ""))
		var body_id: String = str(state.get_current_body_record().get("id", ""))
		known = _progression.has_nest_scan(nest_id, body_id, _world_seed)
		if known:
			tracker.reset()
		elif tracker.advance(target.get_instance_id(), scan_delta):
			known = _progression.register_nest_scan(nest_id, body_id, _world_seed)
			if known:
				_player.guidance_action.emit("inspect", 1.0)
				scan_completed.emit(body_id + ":" + nest_id)
		return
	var species_seed: int = int(target.get("species_seed"))
	known = _progression.has_species_scan(species_seed, _world_seed)
	if known:
		tracker.reset()
		if changed:
			_progression.register_species_scan(species_seed, target.get("blueprint"), _world_seed)
		_player.guidance_action.emit("inspect", 1.0)
		return
	if tracker.advance(target.get_instance_id(), scan_delta):
		var result: Dictionary = _progression.register_species_scan(species_seed, target.get("blueprint"), _world_seed)
		known = _progression.has_species_scan(species_seed, _world_seed)
		if known:
			_player.guidance_action.emit("inspect", 1.0)
			scan_completed.emit(str(result.get("species_key", "")))

func ratio() -> float:
	return 1.0 if known else tracker.ratio()
