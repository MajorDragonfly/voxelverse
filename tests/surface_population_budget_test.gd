extends SceneTree

const Ecosystem = preload("res://world/surface/surface_ecosystem.gd")
const System = preload("res://world/space/celestial_system.gd")
const Factory = preload("res://world/surface/planet_surface_factory.gd")
const Adapter = preload("res://world/surface/radial_surface_adapter.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const SkinJob = preload("res://world/surface/wildlife_skin_job.gd")
const Job = preload("res://world/surface/surface_population_job.gd")
const Groups = preload("res://world/surface/woodland_groups.gd")
const Flora = preload("res://world/visuals/scenery/flora_species_factory_v9.gd")
const Assets = preload("res://world/visuals/scenery/authored_environment_assets.gd")

class TerrainFixture:
	extends Node3D
	signal origin_changed(previous: Array, current: Array)
	var surface: RefCounted
	var origin: Array
	func rebase(value: Array) -> void:
		var old: Array = origin
		origin = value
		origin_changed.emit(old, value)


var failures: Array[String] = []
var host: Node3D
var terrain: TerrainFixture
var adapter: RefCounted
var player: CharacterBody3D
var eco: Node
var descriptor: Dictionary
var center: Dictionary
var cells: Dictionary

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	_setup()
	_stand_limits()
	await _publication_contract()
	await _cancel_and_reenter()
	await _worker_pause_and_close()
	_spawn_fairness()
	await _skin_streaming()
	await _nest_streaming()
	await _nest_approach()
	await _blocked_saved_animal()
	for failure: String in preload("res://tests/r32_02_readiness_cases.gd").new().run(self):
		_expect(false, failure)
	adapter.close()
	host.free()
	await process_frame
	for message in failures: push_error(message)
	print("SURFACE_POPULATION_BUDGET_PASSED ", failures.is_empty())
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _stand_limits() -> void:
	var record := descriptor.duplicate(true)
	record.surface_generation = "living_planet_v2"
	record.seed = 15838
	record.radius = 6371000.0
	var surface := Factory.create(record)
	var level := Job.level_for(record.radius)
	var step := 2.0 / (1 << level)
	# Verify the fast dry-ground path against full climate samples at the
	# coast, a raised lake, a cliff, a grove and a highland outcrop.
	var accepted := 0
	var rejected := 0
	for site in [[0, 90827, 54690], [0, 49577, 208686], [0, 109914, 119175], [2, 51980, 112750], [0, 173639, 147850]]:
		for f in [0.1, 0.5, 0.9]:
			var d := Cube.direction(site[0], -1.0 + (site[1] + f) * step, -1.0 + (site[2] + f) * step)
			var up := Cube.vector(d)
			var sample: Dictionary = surface._sample(d)
			for slope in [0.87, 0.9]:
				var actual := Groups.root_height(surface, d, up, slope)
				if sample.water or sample.height < sample.water_level + 0.6 or sample.normal.dot(up) < slope:
					rejected += 1
					_expect(is_nan(actual), "Wet or steep scenery root accepted")
				else:
					accepted += 1
					_expect(actual == snappedf(sample.height, 0.5) - 0.1, "Scenery left its original terrace")
	_expect(accepted > 0 and rejected > 0, "Missing wet or dry placement cases")
	var peak_meshes := 0
	var peak_shapes := 0
	for site in [[2, 51980, 112750], [0, 173639, 147850]]:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var job := Job.new()
				job.body = record
				job.surface = surface
				job.cell = {"id": "stand", "face": site[0], "x": site[1]+dx, "y": site[2]+dy, "level": level, "step": step}
				job.run()
				var shapes := 0
				var total := 0
				for batch: Dictionary in job.result.batches:
					if batch.asset_id == "layered_rock_v2":
						var normal := Vector3(job.result.anchor[0],job.result.anchor[1],job.result.anchor[2]).normalized()
						for rock: Transform3D in batch.transforms:
							_expect(rock.origin.slide(normal).length() >= 5.19, "Rock inside colony clearing")
					var count: int = batch.transforms.size()
					total += count
					_expect(count == batch.custom.size(), "Stand tint count diverged")
					if batch.asset_id in ["ancient_oak_v2", "tall_pine_v2", "dense_bush_v2", "layered_rock_v2"]:
						shapes += count
				peak_meshes = maxi(peak_meshes, job.result.batches.size())
				peak_shapes = maxi(peak_shapes, shapes)
				_expect(job.result.instances == total, "Stand packing lost or duplicated roots")
				_expect(shapes <= 24 and job.result.batches.size() <= 7, "Compound scenery exceeded its cell budget")
	_expect(peak_meshes == 7 and peak_shapes > 12, "Stand budget cases did not exercise dense cells")
	print("STAND_LIMITS ", JSON.stringify({"cells": 18, "peak_meshes": peak_meshes, "peak_shapes": peak_shapes}))


func _setup() -> void:
	host = Node3D.new()
	root.add_child(host)
	terrain = TerrainFixture.new()
	descriptor = System.new(false, true).bodies["m1b:terra"].duplicate(true)
	descriptor.surface_generation = "living_planet_v1"
	terrain.surface = Factory.create(descriptor)
	# Exercise a canonical cube seam on a real-radius body.
	center = Cube.address(descriptor.id, 0, 1.0 - 0.000001, 0.25)
	terrain.origin = Cube.cartesian(center, descriptor.radius)
	host.add_child(terrain)
	adapter = Adapter.new(terrain)
	player = CharacterBody3D.new()
	host.add_child(player)
	adapter.bind("observer", player, center)
	eco = Ecosystem.new()
	eco.adapter = adapter
	eco.player = player
	eco.spawn = adapter.offset(center, adapter.frame_at(center).x * 1000.0)
	eco.wildlife_enabled = false
	host.add_child(eco)
	eco.set_process(false)
	cells = eco.wanted.duplicate(true)

func _payload() -> Dictionary:
	var data: Dictionary = {"cell": cells.values()[0].duplicate(true), "anchor": Cube.cartesian(center, descriptor.radius),
		"center": center.duplicate(true), "actor": {}, "instances": 0, "batches": []}
	for asset in ["ancient_oak_v2", "layered_rock_v2", "grass_tuft_v2"]:
		var species: Dictionary = Flora.create_species_variant(terrain.surface.terrain, "forest", asset, 0)
		var batch: Dictionary = {"asset_id": asset, "species": species, "transforms": [], "custom": []}
		for index in range(3):
			batch.transforms.append(Transform3D(Basis.IDENTITY, Vector3(index * 5.0, 0, data.batches.size() * 6.0)))
			batch.custom.append(Color(0.97, index * 0.1, 0.5, 1.0))
		data.batches.append(batch)
	return data

func _publication_contract() -> void:
	var data: Dictionary = _payload()
	var expected: Dictionary = data.duplicate(true)
	for batch: Dictionary in data.batches:
		while not Assets.prepare_lods(batch.asset_id, batch.species.geometry_variant): await process_frame
	eco._begin_publication(data)
	var root_id: int = eco._publication.root.get_instance_id()
	_expect(not eco.has_woodland_at(adapter.to_local(center)), "A detached or pending tree batch counted as woodland")
	var steps: int = 0
	while not eco._publication.is_empty() and steps < 100:
		_expect(not eco.patches.has(data.cell.id) and not adapter.attached.has(data.cell.id), "Partial patch escaped into active world")
		_expect(not eco._publication.root.is_inside_tree(), "Incomplete collider entered physics world")
		var shape_count: int = eco._publication.root.shape_count
		var meshes: int = eco._publication.root.get_child_count()
		if steps == 2:
			terrain.rebase([terrain.origin[0]+91.0, terrain.origin[1]-53.0, terrain.origin[2]+27.0])
		eco._step_publication()
		var node: Node = instance_from_id(root_id)
		_expect(node.shape_count - shape_count <= 1 and node.get_child_count() - meshes <= 1, "A step built multiple meshes or shapes")
		_expect(node.shape_count == shape_count or node.get_child_count() == meshes, "A step built a mesh AND a collision")
		steps += 1
		await process_frame
	_expect(eco.patches.has(data.cell.id), "Publication did not finish")
	if not eco.patches.has(data.cell.id): return
	var patch: Dictionary = eco.patches[data.cell.id]
	_expect(patch.instances == 9 and patch.node.shape_count == 6, "Publication lost or duplicated vegetation/collision")
	_expect(patch.node.position.distance_to(adapter.to_local(center)) < 0.001, "Staged patch used an obsolete floating origin")
	_expect(patch.node.basis.is_equal_approx(Basis.IDENTITY), "Patch double-rotated radial instance frames")
	_expect(eco.has_woodland_at(adapter.to_local(center)) and not eco.has_woodland_at(patch.node.to_global(Vector3(32, 0, 0)))
		and not eco.has_woodland_at(patch.node.to_global(Vector3(0, 0, 70))),
		"Woodland observation did not require two local, published trunks")
	patch.coverage = 0.0
	_expect(not eco.has_woodland_at(patch.node.global_position), "An invisible tree patch earned woodland")
	patch.erase("coverage")
	for index in range(3):
		var visual: MultiMeshInstance3D = patch.node.get_child(index)
		var batch: Dictionary = expected.batches[index]
		_expect(visual.multimesh.instance_count == 3, "Batch lost instances")
		_expect(visual.multimesh.mesh == Assets.get_mesh(batch.asset_id, 0, batch.species.geometry_variant), "Visual/collider geometry variant diverged")
		var buffer: PackedFloat32Array = visual.multimesh.buffer
		_expect(buffer.size() == 48, "Submitted instance buffer is incomplete")
		for instance in range(3):
			var offset: int = instance * 16
			var submitted_position := Vector3(buffer[offset+3], buffer[offset+7], buffer[offset+11])
			_expect(submitted_position.is_equal_approx(batch.transforms[instance].origin), "Instance position changed during publication")
			var submitted_color := Color(buffer[offset+12], buffer[offset+13], buffer[offset+14], buffer[offset+15])
			_expect(submitted_color.is_equal_approx(batch.custom[instance]), "Instance attributes changed during publication")
	terrain.rebase([terrain.origin[0]-32.0, terrain.origin[1]+17.0, terrain.origin[2]-5.0])
	_expect(patch.node.position.distance_to(adapter.to_local(center)) < 0.001, "Published patch lost origin tracking")
	_expect(eco.has_woodland_at(adapter.to_local(center)), "Published woodland stayed at an obsolete floating origin")
	print("SURFACE_PUBLICATION_CONTRACT ", JSON.stringify({"steps":steps,"instances":patch.instances,"shapes":patch.node.shape_count,"diagnostics":eco.streaming_diagnostics()}))
	_zoom_contract(patch, expected.batches)
	_remove_patch(data.cell.id)
	_zoom_budget()

func _zoom_contract(patch: Dictionary, batches: Array) -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var tree: MultiMeshInstance3D = patch.node.get_child(0)
	var grass: MultiMeshInstance3D = patch.node.get_child(2)
	var transforms := tree.multimesh.buffer
	var plants := grass.multimesh.buffer
	_expect(patch.has("plant_bounds"), "No bounds for published ground cover")
	for pose: Transform3D in batches[2].transforms:
		_expect(Ecosystem._plant_distance(patch.plant_bounds, pose.origin) == 0.0, "Cropped a plant near the cell edge")
	_expect(Ecosystem._plant_tier(35.0, 1) == 0 and Ecosystem._plant_tier(45.0, 0) == 1
		and Ecosystem._plant_tier(40.0, 0) == 0 and Ecosystem._plant_tier(40.0, 1) == 1, "Unstable walking detail band")
	var layer: int = patch.node.collision_layer
	var close_tree := tree.multimesh.mesh
	var close_grass := grass.multimesh.mesh
	var mid_tree := Assets.get_mesh(batches[0].asset_id, 1, batches[0].species.geometry_variant)
	var mid_grass := Assets.get_mesh(batches[2].asset_id, 1, batches[2].species.geometry_variant)
	var far_grass := Assets.get_mesh(batches[2].asset_id, 2, batches[2].species.geometry_variant)
	patch.ground_tier = 1
	eco._apply_view(patch)
	_expect(grass.multimesh.mesh == mid_grass and tree.multimesh.mesh == close_tree
		and grass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		and grass.multimesh.buffer == plants and patch.node.collision_layer == layer, "Ground detail changed placements or physics")
	patch.ground_tier = 0
	eco._apply_view(patch)
	camera.size = 32.0
	eco._update_view(camera)
	_expect(tree.multimesh.mesh == close_tree and grass.multimesh.mesh == mid_grass, "Zoom lost crowns too early")
	camera.size = 72.0
	eco._update_view(camera)
	_expect(tree.multimesh.mesh == mid_tree and grass.multimesh.mesh == far_grass, "Plan view kept excessive detail")
	_expect(grass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Plan view kept tiny shadows")
	_expect(tree.multimesh.buffer == transforms and patch.node.collision_layer == layer and patch.node.shape_count == 6,
		"Changing the lens changed placement or physics")
	camera.size = 52.0
	eco._update_view(camera)
	_expect(grass.multimesh.mesh == far_grass, "Oscillation near a zoom threshold")
	camera.size = 49.0
	eco._update_view(camera)
	_expect(grass.multimesh.mesh == mid_grass and tree.multimesh.mesh == mid_tree, "Return to medium failed")
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	eco._update_view(camera)
	_expect(tree.multimesh.mesh == close_tree and grass.multimesh.mesh == close_grass
		and grass.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Walk camera kept simplified assets")
	# A reversing walk can reclaim a retiring patch after the zoom has settled.
	var id: String = patch.cell.id
	eco._retiring_patches[id] = patch
	eco.patches.erase(id)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 72.0
	eco._update_view(camera)
	eco._refresh()
	eco._update_view(camera)
	_expect(eco.patches.has(id) and tree.multimesh.mesh == mid_tree, "Reclaimed a stale level of detail")
	eco._update_view(null)
	_expect(tree.multimesh.mesh == close_tree, "Lost camera stranded a simplified patch")
	camera.free()

func _zoom_budget() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 72.0
	for i in range(Ecosystem.MAX_PATCHES):
		eco.patches[str(i)] = {"node": Node3D.new(), "view_level": 0, "walk_tier": 0}
	eco._update_view(camera)
	var changed := 0
	for data: Dictionary in eco.patches.values():
		if data.view_level == 3: changed += 1
	_expect(changed == Ecosystem.VIEW_PATCHES_PER_FRAME, "Zoom exceeded or stalled its patch budget")
	camera.size = 18.5
	eco._update_view(camera)
	for data: Dictionary in eco.patches.values():
		_expect(data.view_level == 0, "Zoom reversal committed stale work")
		data.node.free()
	eco.patches.clear()
	eco._update_view(null)
	camera.free()

func _cancel_and_reenter() -> void:
	var data: Dictionary = _payload()
	eco.wanted = cells.duplicate(true)
	eco._begin_publication(data)
	eco._step_publication()
	var stale_id: int = eco._publication.root.get_instance_id()
	adapter.place(player, adapter.offset(center, adapter.frame_at(center).x * 1000.0))
	eco._refresh()
	_expect(eco._publication.is_empty() and not is_instance_id_valid(stale_id), "Leaving a region retained staged nodes")
	adapter.place(player, center)
	eco._refresh()
	_expect(not eco.patches.has(data.cell.id), "Re-entry resurrected a cancelled publication")
	# A descriptor change must fail closed before submitting another mesh.
	eco._begin_publication(_payload())
	terrain.surface.body.id = "different-body"
	eco._step_publication()
	_expect(eco._publication.is_empty() and not eco.patches.has(data.cell.id), "Foreign body accepted an old result")
	terrain.surface.body.id = "m1b:terra"

func _worker_pause_and_close() -> void:
	eco.wanted = cells.duplicate(true)
	eco._tick(0.0)
	_expect(eco._task >= 0, "CPU placement worker did not start")
	var generation: int = eco._generation
	adapter.place(player, adapter.offset(center, adapter.frame_at(center).x * 1000.0))
	eco._refresh()
	adapter.place(player, center)
	eco._refresh()
	_expect(eco._generation > generation, "A -> B -> A did not invalidate the old request generation")
	while not WorkerThreadPool.is_task_completed(eco._task): await process_frame
	eco._tick(0.0)
	_expect(eco.patches.is_empty() and eco._publication.is_empty(), "Stale worker published after re-entry")
	# The loop may immediately schedule a fresh request, but never more than one.
	_expect(eco.streaming_diagnostics().workers <= 1 and eco.streaming_diagnostics().prepared <= 1, "Worker/queue bound exceeded")
	if eco._task >= 0:
		while not WorkerThreadPool.is_task_completed(eco._task): await process_frame
		eco._tick(0.0)
	var before: Dictionary = eco.streaming_diagnostics()
	eco.set_process(true)
	paused = true
	for frame in range(4): await process_frame
	_expect(eco.streaming_diagnostics() == before, "Paused scene advanced streaming publication")
	paused = false
	eco.set_process(false)
	# Explicitly close during partially constructed publication.
	eco.close()
	_expect(eco._task == -1 and eco._job == null and eco._publication.is_empty() and eco._prepared.is_empty(), "Close left a worker/result/staged patch")
	eco._tick(1.0)
	_expect(eco._task == -1 and eco.patches.is_empty(), "Closed host restarted streaming")
	eco.close() # Teardown is safe when invoked twice.
	var next := Ecosystem.new()
	next.adapter = adapter
	next.player = player
	next.spawn = eco.spawn
	next.wildlife_enabled = false
	host.add_child(next)
	next.set_process(false)
	next._tick(0.0)
	_expect(next._task >= 0, "Teardown fixture did not start a worker")
	host.remove_child(next)
	_expect(next._task == -1 and next._job == null, "Tree exit did not join and release its running worker")
	next.free()

func _spawn_fairness() -> void:
	var population: Node = load("res://tests/fixtures/surface_spawn_budget_fixture.gd").new()
	var animals: Array[Dictionary] = []
	var plants: Array[Dictionary] = [{"id":"food", "blocked":false}]
	for index in range(20): animals.append({"id":"animal" + str(index), "blocked":index < 19})
	for tick in range(22):
		var old: int = population.attempts.size()
		population._spawn_candidates(animals, plants)
		_expect(population.attempts.size() - old <= population.MAX_SPAWN_ATTEMPTS, "Blocked candidates exceeded attempt budget")
		if "animal19" in population.successes: break
	_expect("animal19" in population.successes, "Blocked first candidates starved reachable animal")
	_expect(population.successes.count("food") > 0, "Animal work starved plants")
	population.attempts.clear()
	var empty: Array[Dictionary] = []
	population._spawn_candidates(empty, empty)
	_expect(population.attempts.is_empty() and population.last_spawn_attempts == 0, "Empty queue reused obsolete candidates")
	population.free()

func _remove_patch(id: String) -> void:
	adapter.unbind(id)
	eco.patches[id].node.free()
	eco.patches.erase(id)

func _receive_geometry(job: RefCounted) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		if job.receive(): return true
		await process_frame
	return false


func _skin_streaming() -> void:
	var job := SkinJob.new()
	var factory = preload("res://creatures/wildlife/species_assembly_factory_v7.gd")
	var first: Dictionary = factory.create_species(981371)
	var other: Dictionary = factory.create_species(981372)
	SkinJob.Voxels._primitive_cache.clear()
	var missing := SkinJob.Preview.PartGeometry.missing_primitives(first)
	_expect(not missing.is_empty() and SkinJob.Voxels._primitive_cache.is_empty(), "Recipe capture rendered parts synchronously")
	var input := first.duplicate(true)
	var expected: ArrayMesh = SkinJob.Sculpt.build_skin(first.duplicate(true))
	_expect(not job.request(input), "A new wildlife surface was built synchronously")
	var task: int = job._task
	input.body.scale = 0.6
	_expect(not job.request(other) and job._task == task, "Skin job queue exceeded one detached design")
	_expect(await _receive_geometry(job), "Bounded wildlife skin job did not finish")
	_expect(SkinJob.Preview.PartGeometry.missing_primitives(first).is_empty(), "Skin was ready before its voxel pieces")
	for key: String in missing:
		var part: Dictionary = missing[key]
		var built: ArrayMesh = SkinJob.Voxels.primitive(part.size, part.kind)
		SkinJob.Voxels._primitive_cache.erase(key)
		var direct: ArrayMesh = SkinJob.Voxels.primitive(part.size, part.kind)
		_expect(built.surface_get_arrays(0) == direct.surface_get_arrays(0), "Prepared part changed its surface")
		for field: String in ["voxel_grid", "voxel_grid_origin", "voxel_occupancy"]:
			_expect(built.get_meta(field) == direct.get_meta(field), "Prepared part changed " + field)
	var actual: ArrayMesh = SkinJob.Preview.cached_skin(first)
	_expect(actual != null and job.request(first) and job._task == -1, "The original design did not reuse its prepared mesh")
	if actual != null:
		_expect(actual.surface_get_arrays(0) == expected.surface_get_arrays(0), "Prepared skin changed vertices, colors or normals")
		for key: String in ["voxel_cells", "voxel_count", "voxel_size"]:
			_expect(actual.get_meta(key) == expected.get_meta(key), "Prepared skin changed " + key)
	_expect(not job.request(other), "A second design reused the wrong skin")
	job.close()
	_expect(not job.receive() and job._task == -1 and SkinJob.Preview.cached_skin(other) == null, "Closed job published a stale skin")
	_expect(not job.request(other) and await _receive_geometry(job), "Skin job could not restart after cancellation")
	job.close()


func _nest_streaming() -> void:
	var nesting = preload("res://world/resources/nests/wildlife_nest.gd")
	var job: RefCounted = nesting.Preparation.new()
	var profile: Dictionary = terrain.surface.terrain
	var expected: ArrayMesh = nesting.Visuals.nest(185, 1.7, 0.25, 32, 2, 0.12, profile, "forest")
	_expect(job.request("nest-a", 185, profile, "forest") == null and not job.accepts("nest-b"), "Concurrent nest preparation exceeded its bound")
	_expect(await _receive_geometry(job), "The nest surface did not finish")
	_expect(job.request("nest-b", 185, profile, "forest") == null, "Another colony received a stale mesh")
	var actual: ArrayMesh = job.request("nest-a", 185, profile, "forest")
	_expect(actual != null and actual.surface_get_arrays(0) == expected.surface_get_arrays(0), "Nest geometry changed while preparing it")
	job.request("nest-c", 27, profile, "forest")
	_expect(await _receive_geometry(job), "Unloaded nest did not finish")
	job.discard_unused()
	_expect(job.accepts("nest-d") and job._mesh == null, "An unloaded colony left a prepared mesh behind")
	job.request("nest-d", 86, profile, "forest")
	job.close()
	_expect(not job.receive() and job._task == -1 and job._mesh == null, "Closing a nest published stale geometry")


# Force the old six-slot failure with real floor rays. Seven visible nests
# keep their mesh when the observer passes the row and turns around.
func _nest_approach() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var population: Node = load("res://tests/fixtures/surface_restore_population_fixture.gd").new()
	var observer := CharacterBody3D.new()
	fixture.add_child(observer)
	fixture.add_child(population)
	population.player = observer
	population.adapter = adapter
	population._nest_job = population.WildNest.Preparation.new()
	var nearby: Array[Dictionary] = []
	for index in 7:
		var id := "test-colony-" + str(index)
		var point := Vector3(8.0 * index, 1000, 0)
		var colony := {"id":id, "name":"Test", "anchor":center, "members":[], "seed":100+index}
		nearby.append({"colony":colony, "point":point, "distance":point.distance_squared_to(Vector3(0, 1000, 0))})
	observer.position = Vector3(0, 1000, 0)
	population._stream_nest_views(nearby)
	for index in 7:
		if not await _receive_geometry(population._nest_job):
			_expect(false, "Landmark worker stalled before the floor loaded")
			fixture.free()
			return
		population._stream_nest_views(nearby)
	population._update_nest_scans(nearby)
	_expect(population.nest_views.size() == 7 and population.nests.is_empty(), "Distant nest depended on a live floor or became scannable in mid-air")
	var front: Node3D = population.nest_views.get("test-colony-6")
	if front == null:
		fixture.free()
		return
	var mesh: Mesh = front.get_child(0).mesh
	_expect(mesh != null and front.is_visible_in_tree() and not front.is_in_group(&"wildlife_nest"), "Forward nest is invisible or already a scan target")
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 8)
	shape.shape = box
	floor_body.add_child(shape)
	fixture.add_child(floor_body)
	floor_body.position = Vector3(24, 999.5, 0)
	await physics_frame
	await physics_frame
	population._update_nest_scans(nearby)
	_expect(population.nests.size() == 6 and not population.nests.has(front.colony.id), "Incorrect near scan budget")
	nearby.reverse()
	observer.position = nearby[0].point
	for entry: Dictionary in nearby: entry.distance = entry.point.distance_squared_to(observer.position)
	population._update_nest_scans(nearby)
	_expect(population.nests.size() == 6 and population.nests.get(front.colony.id) == front and front.is_in_group(&"wildlife_nest"), "Six old scanner targets behind the observer blocked the approach")
	_expect(front.get_child(0).mesh == mesh and front._hitbox.collision_layer == 4, "Promotion rebuilt or detached the visible nest")
	floor_body.free()
	await physics_frame
	population._update_nest_scans(nearby)
	_expect(population.nests.is_empty() and not front.is_in_group(&"wildlife_nest") and front._hitbox.collision_layer == 0 and front.is_visible_in_tree(), "Retiring a collision tile left a stale scan target or hid the nest")
	observer.position.x += 200.0
	population._retire_nest_views({})
	_expect(population.nest_views.is_empty(), "A distant old nest kept a visual slot")
	fixture.free()


func _blocked_saved_animal() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	var barrier: BoxShape3D
	# A saved position can be occupied when scenery/buildings return first.
	for obstacle: bool in [false, true]:
		var solid := StaticBody3D.new()
		solid.collision_layer = 2 if obstacle else 1
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2, 4, 2) if obstacle else Vector3(30, 1, 30)
		if obstacle: barrier = shape
		collider.shape = shape
		solid.position = Vector3(0, 1001.8 if obstacle else 999.5, 0)
		solid.add_child(collider)
		fixture.add_child(solid)
	var observer := CharacterBody3D.new()
	fixture.add_child(observer)
	observer.position = Vector3(0, 1000, 8)
	var population: Node = load("res://tests/fixtures/surface_restore_population_fixture.gd").new()
	population.player = observer
	fixture.add_child(population)
	var design: Dictionary = population.Species.create_species(15838, Vector2i.ZERO, "grazer")
	var record := {"id": "restore-fixture", "identity": {"object_id": "restore-fixture", "species_id": "restore-species", "body_id": "restore-body"},
		"species_seed": 15838, "individual_seed": 13, "role": "grazer", "blueprint": population.Encoding.encode(design),
		"location": [0.0, 1000.0, 0.0], "home": [0.0, 1000.0, 0.0]}
	var original: String = JSON.stringify(record)
	_expect(population.wild_origin(record).is_empty(), "A Cartesian home acquired a spherical lineage")
	await physics_frame
	await process_frame
	var candidates: Array[Dictionary] = [record]
	var no_plants: Array[Dictionary] = []
	population._skin_job = SkinJob.new()
	population._spawn_candidates(candidates, no_plants)
	_expect(population.animals.is_empty() and population._spawn_offsets.is_empty() and population._skin_job._task >= 0,
		"Preparing a skin should not reserve a location or create an actor")
	_expect(await _receive_geometry(population._skin_job), "Restoration skin never reached the main thread")
	for attempt in range(20):
		population._spawn_candidates(candidates, no_plants)
		_expect(population.last_spawn_attempts <= population.MAX_SPAWN_ATTEMPTS, "Blocked restoration exceeded the existing spawn budget")
		if population.animals.has(record.id): break
		await physics_frame
		await process_frame
	_expect(population.animals.has(record.id), "A blocked saved position permanently hid a living individual")
	if population.animals.has(record.id):
		var actor: CharacterBody3D = population.animals[record.id]
		actor.set_physics_process(false)
		var distance: float = actor.position.distance_to(Vector3(0, 1000, 0))
		_expect(distance > 1.3 and distance <= 4.1, "Restoration intersected the obstacle or left the saved neighborhood")
		_expect(actor.get_campaign_identity().object_id == record.id and is_same(population.records[record.id], record), "Restoration replaced the saved individual")
		_expect(actor._anchor.is_equal_approx(Vector3(0, 1000, 0)), "Restoration moved the animal's home")
	_expect(JSON.stringify(record) == original, "Finding a free position rewrote saved identity, body, home or state")
	if population.animals.has(record.id): population._remove(population.animals, record.id)
	# A moved saved record starts from its new location, even if its previous
	# blocked location already has a pending neighbor attempt. The old +2 m
	# retry would move this known-clear point straight back into the obstacle.
	_expect(not population._restore_position(record, {}).is_finite(), "Retry fixture did not start at the blocked original point")
	record.location = [-2.0, 1000.0, 0.0]
	_expect(population._spawn_position(Vector3(-2, 1000, 0)).is_finite(), "Moved-record fixture is not physically clear")
	_expect(population._spawn_animal(record), "A relocated record reused the blocked location's stale spawn attempt")
	if population.animals.has(record.id):
		var relocated: CharacterBody3D = population.animals[record.id]
		relocated.set_physics_process(false)
		_expect(relocated.global_position.distance_to(Vector3(-2, 1000.03, 0)) < 0.01, "A relocated record skipped its clear exact location")
		var preview: Node3D = relocated._preview
		population.distant.retire(population, record, relocated)
		population._remove(population.animals, record.id)
		await physics_frame
		await process_frame
		var walker: Node3D = population.distant.views.get(record.id)
		_expect(walker != null, "Released actor lost its visible model")
		if walker != null:
			walker.global_position = Vector3(0, 1000.03, 0)
			_expect(not population._spawn_animal(record) and walker.model == preview, "Blocked admission lost the live walker")
			walker.global_position = Vector3(4, 1000.03, 4)
			_expect(population._spawn_animal(record), "Clear walking position could not rejoin physics")
			if population.animals.has(record.id):
				var back: CharacterBody3D = population.animals[record.id]
				back.set_physics_process(false)
				_expect(not population.distant.views.has(record.id) and back._preview == preview and preview.is_processing(), "Admission duplicated or reset the animated body")
				_expect(back.position.distance_to(Vector3(4, 1000.03, 4)) < 0.01 and back._anchor.is_equal_approx(Vector3(0, 1000, 0)), "Admission jumped to the saved location or moved home")
				population.distant.retire(population, record, back)
				population._remove(population.animals, record.id)
				await physics_frame
				await process_frame
				record.location = [0.0, 1000.0, 0.0]
				await _blocked_walker(population, record, preview, fixture)
	record.location = [0.0, 1000.0, 0.0]
	await physics_frame
	await process_frame
	# Every nearby point blocked: keep the saved record and retry later. Never
	# bypass collision or widen the search until an animal appears somewhere.
	barrier.size = Vector3(20, 4, 20)
	await physics_frame
	await process_frame
	for attempt in range(20):
		population._spawn_candidates(candidates, no_plants)
		_expect(population.last_spawn_attempts <= population.MAX_SPAWN_ATTEMPTS, "Fully blocked restoration exceeded the spawn budget")
		if population.animals.has(record.id): break
	_expect(not population.animals.has(record.id) and JSON.stringify(record) == original, "Fully blocked restoration escaped its neighborhood or changed the save")
	population._spawn_candidates(no_plants, no_plants)
	_expect(population._spawn_offsets.is_empty() and population._spawn_origins.is_empty(), "Leaving a region retained obsolete restoration retries")
	fixture.free()
	await process_frame

func _blocked_walker(population: Node, record: Dictionary, preview: Node3D, fixture: Node3D) -> void:
	var walker: Node3D = population.distant.views.get(record.id)
	_expect(walker != null, "Lost the returning walker")
	if walker == null: return
	walker.global_position = Vector3(0, 1000.03, 0)
	var camera := Camera3D.new()
	fixture.add_child(camera)
	camera.position = Vector3(0, 1001, 13)
	camera.make_current()
	await process_frame
	var candidates: Array[Dictionary] = [record]
	var empty: Array[Dictionary] = []
	for i in 4:
		population._spawn_candidates(candidates, empty)
		if population.animals.has(record.id): break
	_expect(not population.animals.has(record.id) and walker.model == preview, "A visible blocked walker jumped to an adjacent site")
	camera.rotate_y(PI)
	await process_frame
	for i in population.RESTORE_POINTS:
		if population.animals.has(record.id): break
		population._spawn_candidates(candidates, empty)
		_expect(population.last_spawn_attempts == 1, "Hidden restoration exceeded one attempt per resident")
	_expect(population.animals.has(record.id), "Off-screen walker stayed frozen inside a blocked footprint")
	if population.animals.has(record.id):
		var actor: CharacterBody3D = population.animals[record.id]
		actor.set_physics_process(false)
		var distance := actor.position.distance_to(Vector3(0, 1000, 0))
		_expect(distance > 1.3 and distance <= 4.1 and not camera.is_position_in_frustum(actor.position), "Hidden restoration left the safe neighborhood")
		_expect(not population.distant.views.has(record.id) and actor._preview == preview and actor.get_campaign_identity().object_id == record.id, "Hidden restoration duplicated or replaced the animal")
		population._remove(population.animals, record.id)
	camera.free()

func _expect(value: bool, message: String) -> void:
	if not value and message not in failures: failures.append(message)
