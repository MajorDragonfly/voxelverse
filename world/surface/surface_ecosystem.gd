extends Node

signal patches_changed

const Job = preload("res://world/surface/surface_population_job.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Assets = preload("res://world/visuals/scenery/authored_environment_assets.gd")
const Obstacles = preload("res://world/visuals/scenery/environment_obstacles.gd")
const Buffer = preload("res://core/multimesh_buffer.gd")
const Creature = preload("res://world/surface/surface_creature.gd")
const Species = preload("res://creatures/wildlife/species_assembly_factory_v7.gd")
const MAX_PATCHES: int = 25
const MAX_ANIMALS: int = 4
const Fauna = preload("res://world/surface/living_fauna_archive.gd")
const SceneryShader = preload("res://world/surface/visuals/surface_scenery.gdshader")
const SCENERY_FADE_SECONDS: float = 0.35
const WOODLAND_RANGE: float = 24.0
const GROUND_ASSETS := ["grass_tuft_v2", "flower_cluster_v2", "fern_cluster_v2"]
# Only the authored small-plant mesh changes. Density, shadows, occupancy
# masks and the continuous meadow / distant-scenery ranges are independent.
const GROUND_DETAIL_IN := 36.0
const GROUND_DETAIL_OUT := 44.0
# Vertical world span in the settlement's orthographic projection. Keep the
# normal walk/low orbit path and stagger small and large silhouette changes.
const ZOOM_OUT := [30.0, 40.0, 56.0]
const ZOOM_IN := [26.0, 36.0, 50.0]
const VIEW_PATCHES_PER_FRAME := 4
var _view_level := 0
var _view_pending := false
var scenery_transitions_enabled: bool = false
# Retiring visuals have no collisions, workers or simulation. At most one
# previous near set survives a teleport; normal movement retires a narrow row.
var _retiring_patches: Dictionary = {}
var domestic: RefCounted
var wildlife_enabled: bool = true
var adapter: RefCounted
var player: CharacterBody3D
var spawn: Dictionary
var _arrival: Dictionary = {}
var patches: Dictionary = {}
var animals: Dictionary = {}
var fauna: RefCounted
var wanted: Dictionary = {}
var loaded: int = 0
var unloaded: int = 0
var max_publish_ms: float = 0.0
var max_worker_ms: float = 0.0
var max_asset_prepare_ms: float = 0.0
var max_frame_work_ms: float = 0.0
var max_animal_build_ms: float = 0.0
var peak_instances: int = 0
var paused: bool = false
var _job: RefCounted
var _task: int = -1
var _prepared: Dictionary = {}
var _timer: float = 0.0
# One CPU worker, one prepared result, one detached patch under construction.
# Each process call submits at most one MultiMesh or one collision shape.
var _publication: Dictionary = {}
var _generation: int = 0
var _job_ticket: Dictionary = {}
var _closed: bool = false
var discarded_results: int = 0
var last_publish_units: int = 0
var max_publish_units: int = 0
var publication_steps: int = 0
var _scenery_frame: int = -1


func _ready() -> void:
	# A saved player may be far from the original spawning point. Take this
	# address once so that a clearing never travels around with the camera.
	_arrival = adapter.location(player)
	RenderingServer.frame_pre_draw.connect(_sync_transition_motion)
	_refresh()


func _process(delta: float) -> void:
	last_publish_units = 0
	if _closed: return
	var started: int = Time.get_ticks_usec()
	_advance_scenery_transitions(delta)
	_update_view(get_viewport().get_camera_3d())
	if _scenery_frame != Engine.get_process_frames(): _tick(delta)
	var elapsed := Time.get_ticks_usec() - started
	max_frame_work_ms = maxf(max_frame_work_ms, elapsed / 1000.0)
	# Actor admission shares the existing bounded terrain deferral.
	if elapsed >= 1000 and "heavy_stream_frame" in adapter.terrain:
		adapter.terrain.heavy_stream_frame = Engine.get_process_frames()


func reserve_scenery_frame() -> void:
	_scenery_frame = Engine.get_process_frames()


func _tick(delta: float) -> void:
	last_publish_units = 0
	if _closed: return
	_timer += delta
	if _timer > 0.25:
		_timer = 0.0
		var started := Time.get_ticks_usec()
		_refresh()
		_update_animals()
		# Creature meshes share the main thread with flora publication.
		# Never submit both kinds in the same streaming step.
		if last_publish_units > 0 or Time.get_ticks_usec() - started >= 1000: return
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		max_worker_ms = maxf(max_worker_ms, _job.elapsed_usec / 1000.0)
		if _ticket_current(_job_ticket):
			Job.Factory.reuse_nearby_water(adapter.terrain.surface, _job.surface, adapter.up_at(adapter.location(player)))
			_prepared = _job.result
		else:
			discarded_results += 1
		_job = null
	if not _publication.is_empty():
		_step_publication()
		return
	if not _prepared.is_empty():
		_begin_publication(_prepared)
		_prepared = {}
		return
	for id: String in wanted:
		if patches.has(id): continue
		_job = Job.new()
		_job.body = adapter.terrain.surface.body.duplicate(true)
		_job.cell = wanted[id].duplicate(true)
		_job_ticket = _ticket(id)
		_job.prepare()
		_task = WorkerThreadPool.add_task(_job.run, false, "Radial flora placement")
		break


func _ticket(id: String) -> Dictionary:
	return {"body_id": adapter.terrain.surface.body.id, "cell_id": id, "generation": _generation}


func _ticket_current(ticket: Dictionary) -> bool:
	return not _closed and ticket.get("generation", -1) == _generation \
		and ticket.get("body_id", "") == adapter.terrain.surface.body.id \
		and wanted.has(ticket.get("cell_id", ""))


func _refresh() -> void:
	var observer: Dictionary = adapter.location(player)
	wanted = Job.nearby(adapter.terrain.surface.body, observer)
	# Sorting by projected distance used to convert the same addresses
	# hundreds of times per refresh, especially around cell boundaries.
	var ordered: Array = wanted.keys()
	var distances := {}
	for id: String in ordered: distances[id] = _cell_distance(wanted[id], observer.height)
	ordered.sort_custom(func(a: String, b: String): return distances[a] < distances[b])
	var sorted: Dictionary = {}
	for id in ordered:
		sorted[id] = wanted[id]
	wanted = sorted
	var changed := false
	for id: String in _retiring_patches.keys():
		if wanted.has(id):
			changed = true
			# Reversal resumes the same canonical patch and the current blend.
			patches[id] = _retiring_patches[id]
			if patches[id].view_level != _view_level: _view_pending = true
			_retiring_patches.erase(id)
	# Invalidate when leaving the requested region, including A -> B -> A
	# while its worker is still running. Re-entry cannot revive the old job.
	if (_task >= 0 or not _prepared.is_empty()) and not _ticket_current(_job_ticket):
		_generation += 1
		_prepared = {}
	if not _publication.is_empty() and not _ticket_current(_publication.ticket):
		_discard_publication()
	for id in patches.keys():
		if not wanted.has(id):
			if scenery_transitions_enabled:
				while _retiring_patches.size() >= MAX_PATCHES:
					_release_patch(_retiring_patches, _retiring_patches.keys()[0])
				patches[id].node.collision_layer = 0
				_retiring_patches[id] = patches[id]
			else:
				_release_patch(patches, id)
			patches.erase(id)
			unloaded += 1
			changed = true
	for data: Dictionary in patches.values():
		_update_distance(data)
	if changed: patches_changed.emit()


func _update_distance(data: Dictionary) -> void:
	# Player distance still owns physics, loading and the walk LOD. Camera
	# motion cannot create a path through a tree or move a wildlife cell.
	var distance: float = data.node.position.distance_to(player.position)
	var layer := 2 if distance < 90.0 else 0
	if data.node.collision_layer != layer: data.node.collision_layer = layer
	var tier := 0 if distance < 80.0 else 1
	var ground: int = tier
	if tier == 0 and data.has("plant_bounds"):
		# Origins are cell-local even across rebases. The nearest point on
		# their box is conservative for irregular or off-centre batches.
		var eye: Vector3 = player.position
		var camera := get_viewport().get_camera_3d()
		if camera != null: eye = camera.get_camera_transform().origin
		var closest := minf(_plant_distance(data.plant_bounds, player.position - data.node.position),
			_plant_distance(data.plant_bounds, eye - data.node.global_position))
		ground = _plant_tier(closest, data.get("ground_tier", 0))
	var initial := not data.has("walk_tier")
	if not initial and data.walk_tier == tier and data.get("ground_tier", -1) == ground: return
	data.walk_tier = tier
	data.ground_tier = ground
	if initial:
		_apply_view(data)
	else:
		# A cell crossing can change several batches at once. Consume them
		# through the same bounded queue as a camera zoom.
		data.view_level = -1
		_view_pending = true


static func _plant_distance(bounds: AABB, local: Vector3) -> float:
	return local.distance_to(local.clamp(bounds.position, bounds.end))


static func _plant_tier(distance: float, previous: int) -> int:
	if distance < GROUND_DETAIL_IN: return 0
	if distance > GROUND_DETAIL_OUT: return 1
	return previous


func _update_view(camera: Camera3D) -> void:
	var span := 0.0
	if camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		span = camera.size
	var previous := _view_level
	while _view_level < ZOOM_OUT.size() and span >= ZOOM_OUT[_view_level]:
		_view_level += 1
	while _view_level > 0 and span <= ZOOM_IN[_view_level - 1]:
		_view_level -= 1
	if previous != _view_level: _view_pending = true
	if not _view_pending: return
	# A reversal always reads the latest level. No queued node references
	# survive retirement, teleportation or a camera handoff.
	var remaining := VIEW_PATCHES_PER_FRAME
	for data: Dictionary in patches.values():
		if data.get("view_level", -1) == _view_level: continue
		_apply_view(data)
		remaining -= 1
		if remaining == 0: return
	_view_pending = false


func _apply_view(data: Dictionary) -> void:
	data.view_level = _view_level
	for visual: MultiMeshInstance3D in data.node.get_children():
		var asset: String = visual.get_meta("asset")
		var tier: int = data.walk_tier
		# Keep crowns, rock outlines and their shadows at medium even in
		# the widest plan view. The distant model is for ground cover only.
		var ground := asset in GROUND_ASSETS
		if ground: tier = data.get("ground_tier", tier)
		if _view_level >= 2 or (ground and _view_level >= 1): tier = 1
		if ground and _view_level == 3: tier = 2
		if ground:
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tier == 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var mesh := Assets.get_mesh(asset, tier, visual.get_meta("variant", 0))
		if visual.multimesh.mesh != mesh: visual.multimesh.mesh = mesh


func has_woodland_at(point: Vector3) -> bool:
	# Active 64 m cells only. These trunks are published together with their
	# authored meshes, after spawn and home clearings have been applied.
	var trees: int = 0
	for patch: Dictionary in patches.values():
		var root: Obstacles = patch.node
		if not root.is_visible_in_tree() or patch.get("coverage", 1.0) < 0.75: continue
		var local_point: Vector3 = root.to_local(point)
		for instance: Dictionary in root.instances:
			if not Obstacles.STEMS.has(instance.asset_id): continue
			var trunk: Transform3D = instance.transform
			if trunk.origin.distance_squared_to(local_point) > WOODLAND_RANGE * WOODLAND_RANGE: continue
			trees += 1
			if trees >= 2: return true
	return false


func scenery_coverage() -> Dictionary:
	var result: Dictionary = {}
	for collection: Dictionary in [patches, _retiring_patches]:
		for id: String in collection:
			# R8 quantization must match the detailed material at every phase.
			result[id] = roundf(float(collection[id].get("coverage", 1.0)) * 255.0) / 255.0
	return result


func _advance_scenery_transitions(delta: float) -> void:
	if not scenery_transitions_enabled: return
	var changed: bool = false
	for collection: Dictionary in [patches, _retiring_patches]:
		for id: String in collection.keys():
			var data: Dictionary = collection[id]
			var target: float = 1.0 if patches.has(id) else 0.0
			var previous: float = float(data.get("coverage", 1.0))
			var phase: float = move_toward(previous, target, maxf(delta, 0.0) / SCENERY_FADE_SECONDS)
			if phase == 0.0 and target == 0.0:
				_release_patch(_retiring_patches, id)
				changed = true
				continue
			if phase == previous: continue
			data.coverage = phase
			_set_patch_coverage(data, phase)
			changed = true
	if changed: patches_changed.emit()


func _set_patch_coverage(data: Dictionary, phase: float) -> void:
	for visual: MultiMeshInstance3D in data.node.get_children():
		# A discard-capable shader can prevent early depth rejection even at
		# 100% coverage. Pay for the blend only during its 0.35-second lifetime;
		# settled vegetation keeps the original shared opaque material/fast path.
		var transition: ShaderMaterial = visual.get_meta("scenery_transition_material")
		_copy_transition_motion(visual, transition)
		transition.set_shader_parameter("patch_coverage", roundf(phase * 255.0) / 255.0)
		visual.material_override = visual.get_meta("scenery_settled_material") if phase >= 1.0 else transition


func _copy_transition_motion(visual: MultiMeshInstance3D, transition: ShaderMaterial) -> void:
	var settled: ShaderMaterial = visual.get_meta("scenery_settled_material")
	for key: String in ["wind_strength", "motion_time", "wind_speed", "wind_direction"]:
		transition.set_shader_parameter(key, settled.get_shader_parameter(key))


func _sync_transition_motion() -> void:
	# Weather runs after this streaming node. Copy only active blend uniforms
	# immediately before rendering, including when coverage/time is paused.
	# No simulation or scenery publication is added to this callback.
	if _closed: return
	for collection: Dictionary in [patches, _retiring_patches]:
		for data: Dictionary in collection.values():
			if float(data.get("coverage", 1.0)) >= 1.0: continue
			for visual: MultiMeshInstance3D in data.node.get_children():
				_copy_transition_motion(visual, visual.get_meta("scenery_transition_material"))


func _release_patch(collection: Dictionary, id: String) -> void:
	adapter.unbind(id)
	collection[id].node.get_parent().remove_child(collection[id].node)
	collection[id].node.queue_free()
	collection.erase(id)


func _cell_distance(cell: Dictionary, height: float) -> float:
	var location: Dictionary = Cube.address(adapter.terrain.surface.body.id, cell.face,
		-1.0 + (cell.x + 0.5) * cell.step, -1.0 + (cell.y + 0.5) * cell.step)
	location.height = height
	return adapter.to_local(location).distance_squared_to(player.position)


func _begin_publication(data: Dictionary) -> void:
	if _closed or not wanted.has(data.cell.id) or patches.has(data.cell.id) or patches.size() >= MAX_PATCHES:
		return
	var center: Dictionary = Cube.from_cartesian(adapter.terrain.surface.body.id, data.anchor, adapter.terrain.surface.body.radius)
	# Detached until every visual and shape exists. No half-built collider or
	# origin binding can become visible to navigation, actors or save consumers.
	data.instances = 0
	_publication = {"data": data, "root": Obstacles.new(), "center": center,
		"ticket": _ticket(data.cell.id), "batch_index": 0, "shape_index": 0, "phase": "mesh"}


func _step_publication() -> void:
	last_publish_units = 0
	if _publication.is_empty(): return
	if not _ticket_current(_publication.ticket):
		_discard_publication()
		return
	var started: int = Time.get_ticks_usec()
	var data: Dictionary = _publication.data
	var patch_root: StaticBody3D = _publication.root
	if _publication.batch_index >= data.batches.size():
		# Resolve the canonical anchor NOW: origin shifts during preparation
		# must not publish a patch at yesterday's local coordinates.
		get_parent().add_child(patch_root)
		adapter.bind(data.cell.id, patch_root, _publication.center)
		patch_root.basis = Basis.IDENTITY
		data.node = patch_root
		_update_distance(data)
		if scenery_transitions_enabled:
			data.coverage = 0.0
			_set_patch_coverage(data, 0.0)
		data.erase("batches")
		patches[data.cell.id] = data
		patches_changed.emit()
		loaded += 1
		peak_instances = maxi(peak_instances, instance_count())
		_publication = {}
	else:
		var batch: Dictionary = data.batches[_publication.batch_index]
		if _publication.phase == "mesh":
			var assets_ready: bool = Assets.prepare_lods(batch.asset_id, batch.species.geometry_variant)
			max_asset_prepare_ms = maxf(max_asset_prepare_ms, (Time.get_ticks_usec() - started) / 1000.0)
			if not assets_ready: return
			var transforms: Array[Transform3D] = []
			var colors: Array[Color] = []
			var origin: Vector3 = adapter.to_local(_publication.center)
			var exclusions: Array[Dictionary] = _campaign_exclusions()
			var ground: bool = batch.asset_id in GROUND_ASSETS
			for index in range(batch.transforms.size()):
				var transform: Transform3D = batch.transforms[index]
				var point: Vector3 = origin + transform.origin
				if Job.reserved(point, batch.get("secondary", false), exclusions): continue
				if ground:
					if not data.has("plant_bounds"): data.plant_bounds = AABB(transform.origin, Vector3.ZERO)
					data.plant_bounds = data.plant_bounds.expand(transform.origin)
				transforms.append(transform)
				colors.append(batch.custom[index])
			batch.transforms = transforms
			data.instances += transforms.size()
			var multimesh := MultiMesh.new()
			multimesh.transform_format = MultiMesh.TRANSFORM_3D
			multimesh.use_custom_data = true
			multimesh.mesh = Assets.get_mesh(batch.asset_id, 0, batch.species.geometry_variant)
			multimesh.instance_count = transforms.size()
			multimesh.buffer = Buffer.pack(transforms, colors)
			var visual := MultiMeshInstance3D.new()
			visual.multimesh = multimesh
			visual.material_override = Assets.get_material(adapter.terrain.surface.terrain, batch.species)
			if scenery_transitions_enabled:
				# Shared authored materials remain untouched for other worlds/assets.
				visual.set_meta("scenery_settled_material", visual.material_override)
				visual.material_override = visual.material_override.duplicate()
				visual.material_override.shader = SceneryShader
				visual.material_override.set_shader_parameter("detailed_patch", true)
				visual.set_meta("scenery_transition_material", visual.material_override)
			visual.set_meta("asset", batch.asset_id)
			visual.set_meta("variant", batch.species.geometry_variant)
			patch_root.add_child(visual)
			_publication.phase = "shapes"
			_publication.shape_index = 0
		elif Obstacles.has_collision(batch.asset_id) and _publication.shape_index < batch.transforms.size():
			var single: Dictionary = batch.duplicate()
			single.transforms = [batch.transforms[_publication.shape_index]]
			patch_root.add_batch(single)
			_publication.shape_index += 1
		else:
			_publication.batch_index += 1
			_publication.phase = "mesh"
	last_publish_units = 1
	max_publish_units = maxi(max_publish_units, last_publish_units)
	publication_steps += 1
	max_publish_ms = maxf(max_publish_ms, (Time.get_ticks_usec() - started) / 1000.0)


func _discard_publication() -> void:
	if _publication.is_empty(): return
	_publication.root.free()
	_publication = {}
	discarded_results += 1


func streaming_diagnostics() -> Dictionary:
	return {"workers": int(_task >= 0), "prepared": int(not _prepared.is_empty()),
		"staged_patches": int(not _publication.is_empty()), "patches": patches.size(),
		"last_publish_units": last_publish_units, "max_publish_units": max_publish_units,
		"publication_steps": publication_steps, "generation": _generation,
		"discarded_results": discarded_results, "max_asset_prepare_ms": max_asset_prepare_ms, "closed": _closed}

func _campaign_exclusions() -> Array[Dictionary]:
	var result: Array[Dictionary] = [{"point": adapter.to_local(spawn), "radius": 8.0}]
	if not _arrival.is_empty():
		result.append({"point": adapter.to_local(_arrival), "radius": 0.0, "secondary_radius": 3.5})
	if preload("res://world/surface/gameplay_space.gd").adapter(self) == null: return result
	var body: Dictionary = get_node("/root/GameState").get_current_body_record()
	if body.has("home_group"): result.append({"point": adapter.to_local(body.home_group.anchor), "radius": 4.0})
	var Settlements = preload("res://world/tribe/settlement_collection.gd")
	var structures: Array = []
	for id: String in Settlements.ids(body):
		var village: Dictionary = Settlements.village(body, id)
		result.append({"point": adapter.to_local(village.anchor), "radius": 4.0})
		structures.append_array(village.get("housing", {}).get("homes", []))
		structures.append_array(village.get("husbandry", {}).get("pens", []))
		structures.append_array(village.get("economy", {}).get("stations", {}).values())
		if village.get("project", {}).has("position"): structures.append(village.project)
	for object: Dictionary in structures: result.append({"point": adapter.to_local(object.position), "radius": 3.0})
	if body.has("tribal_neighbor"): result.append({"point": adapter.to_local(body.tribal_neighbor.anchor), "radius": 4.0})
	return result


func configure_fauna(body_id: String, record: Dictionary) -> bool:
	fauna = Fauna.new()
	return fauna.open(body_id, record)


func _pin_animals() -> void:
	fauna.store.pinned.clear()
	for id: String in animals:
		if domestic == null or not domestic.owns(id): fauna.store.pinned[id] = true


func _update_animals() -> void:
	if not wildlife_enabled or fauna == null: return
	if not fauna.problem().is_empty():
		for animal: Node in animals.values(): animal.enabled = false
		return
	_pin_animals()
	if domestic != null:
		domestic.update(self)
		if domestic.built_this_update:
			last_publish_units = 1
			return
	for id in animals.keys():
		if domestic != null and domestic.owns(id): continue
		var animal: CharacterBody3D = animals[id]
		animal.enabled = not paused
		if animal.position.distance_to(player.position) > 105.0 or not wanted.has(id.trim_suffix(":animal")):
			if not _capture_animal(id): return
			fauna.store.pinned.erase(id)
			adapter.unbind(id)
			animal.get_parent().remove_child(animal)
			animal.queue_free()
			animals.erase(id)
	if paused or animals.size() >= MAX_ANIMALS:
		return
	for patch: Dictionary in patches.values():
		var actor: Dictionary = patch.actor
		if actor.is_empty() or animals.has(actor.id):
			continue
		var state: Dictionary = fauna.get_state(actor.id)
		if not fauna.problem().is_empty(): return
		var here: Dictionary = actor.location if state.is_empty() else state.location
		if adapter.to_local(here).distance_to(player.position) > 70.0 or not adapter.collision_ready(here):
			continue
		var started: int = Time.get_ticks_usec()
		if state.is_empty():
			var design: Dictionary = Species.create_species(actor.species_seed, Vector2i(patch.cell.x / 8, patch.cell.y / 8), actor.role)
			var frame: Basis = adapter.frame_at(here)
			state = {"location": here.duplicate(true), "forward": [-frame.z.x, -frame.z.y, -frame.z.z], "velocity": [0.0, 0.0, 0.0],
				"traveled": 0.0, "home": here.duplicate(true), "goal": adapter.offset(here, frame.x * 7.0, 1.1),
				"returning": false, "design": JSON.from_native(design)}
			if not fauna.put_state(actor.id, state): return
		var animal := Creature.new()
		animal.adapter = adapter
		animal.home = state.home.duplicate(true)
		animal.goal = state.goal.duplicate(true)
		animal.forward = Cube.vector(state.forward)
		animal.velocity = Cube.vector(state.velocity)
		animal.traveled = state.traveled
		animal.returning = state.returning
		# Preserve Vector3/Color anatomy fields through JSON, not their lossy
		# printed strings. Object decoding stays disabled.
		animal.design = JSON.to_native(state.design, false)
		get_parent().add_child(animal)
		adapter.bind(actor.id, animal, here, animal.forward)
		animals[actor.id] = animal
		fauna.store.pinned[actor.id] = true
		last_publish_units = 1
		max_animal_build_ms = maxf(max_animal_build_ms, (Time.get_ticks_usec() - started) / 1000.0)
		# One creature build per update; all others remain pending.
		break


func _capture_animal(id: String) -> bool:
	if domestic != null and domestic.owns(id):
		domestic.capture_one(self, id)
		return true
	if fauna == null or not fauna.problem().is_empty(): return false
	var state: Dictionary = fauna.get_state(id)
	if state.is_empty(): return false
	var animal: CharacterBody3D = animals[id]
	state.merge({"location": adapter.location(animal), "forward": [animal.forward.x, animal.forward.y, animal.forward.z],
		"velocity": [animal.velocity.x, animal.velocity.y, animal.velocity.z], "traveled": animal.traveled, "returning": animal.returning}, true)
	return fauna.put_state(id, state)


func capture() -> Dictionary:
	for id: String in animals:
		if not _capture_animal(id): return {}
	return fauna.checkpoint() if fauna != null else {}


func instance_count() -> int:
	var count: int = 0
	for patch: Dictionary in patches.values():
		count += patch.instances
	return count


func close() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_sync_transition_motion):
		RenderingServer.frame_pre_draw.disconnect(_sync_transition_motion)
	_closed = true
	_generation += 1
	_discard_publication()
	wanted.clear()
	if domestic != null: domestic.close(self)
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_job = null
	_prepared = {}
	for id: String in animals:
		adapter.unbind(id)
		animals[id].get_parent().remove_child(animals[id])
		animals[id].queue_free()
	animals.clear()
	for collection: Dictionary in [patches, _retiring_patches]:
		for id: String in collection.keys(): _release_patch(collection, id)


func _exit_tree() -> void:
	_closed = true
	_generation += 1
	_discard_publication()
	_prepared = {}
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_job = null
