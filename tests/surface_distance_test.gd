extends SceneTree
const Cube = preload("res://world/space/cube_sphere.gd")
const Context = preload("res://core/campaign/surface_context.gd")
const Factory = preload("res://world/surface/planet_surface_factory.gd")
const Layout = preload("res://world/planet_lab/planet_tile_layout.gd")
const Patch = preload("res://world/planet_lab/planet_patch_mesh.gd")
const Job = preload("res://world/surface/surface_scenery_job.gd")
const Scenery = preload("res://world/surface/surface_distant_scenery.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var campaign: Dictionary = Context.create({"id": "distance-fixture", "seed": 15838})
	var body: Dictionary = Context.descriptor(campaign)
	var surface: RefCounted = Factory.create(body)
	_check_stands(body, surface)
	var max_top_normal_error: float = 0.0
	for face in range(6):
		var level: int = Layout.new(body.radius).max_level - 2
		var side: int = 1 << level
		var tile: Dictionary = Layout.patch(face, level, side / 2, side / 2)
		tile.mask = 5
		tile.anchor = surface.point(face, tile.uv.x + tile.width * 0.5, tile.uv.y + tile.width * 0.5)
		var mesh: Array = Patch.build_arrays(tile, surface).land_arrays
		# The first 256 quads are column tops, including the stitched perimeter.
		# Walls keep their geometric normals; collision uses unchanged positions.
		for y in range(16):
			for x in range(16):
				var up: Vector3 = Cube.vector(Cube.direction(face, tile.uv.x + (x + 0.5) * tile.width / 16.0, tile.uv.y + (y + 0.5) * tile.width / 16.0))
				var normal: Vector3 = mesh[Mesh.ARRAY_NORMAL][mesh[Mesh.ARRAY_INDEX][(y * 16 + x) * 6]]
				max_top_normal_error = maxf(max_top_normal_error, normal.distance_to(up))
	_expect(max_top_normal_error < 0.00001, "Stitched column tops introduce artificial slope lighting / patch grid")
	# All six cube orientations: the sun above a coarse slope must light its
	# outside, just as it lights the nearby voxel tops.
	for face in range(6):
		var tile: Dictionary = Layout.patch(face, Layout.new(body.radius).max_level - 4, 10, 10)
		tile.mask = 0
		tile.anchor = surface.point(face, tile.uv.x + tile.width * 0.5, tile.uv.y + tile.width * 0.5)
		var arrays: Array = Patch.build_arrays(tile, surface).land_arrays
		for i in range(arrays[Mesh.ARRAY_VERTEX].size()):
			var up: Vector3 = Cube.vector(Cube.global_position(arrays[Mesh.ARRAY_VERTEX][i], tile.anchor)).normalized()
			_expect(arrays[Mesh.ARRAY_NORMAL][i].dot(up) > 0.8, "Distant terrain normals point into the planet")
	var max_cells: int = 0
	# Just above a level boundary gives the smallest cells and largest cell set.
	for radius in [50000.0, 4194305.0, 6371000.0, 100000000.0]:
		body.radius = radius
		var layout := Layout.new(radius)
		for uv in [Vector2.ZERO, Vector2(1.0, 0.3), Vector2(1.0, 1.0)]:
			var center: Dictionary = Cube.address(body.id, 0, uv.x, uv.y)
			var cells: Dictionary = Job.cells_within(body, center)
			max_cells = maxi(max_cells, cells.size())
			_expect(cells.size() <= Job.MAX_CELLS, "Distant scenery exceeded its cell budget")
			var cover: Dictionary = layout.choose(Cube.vector(Cube.direction(center.face, center.u, center.v)))
			var frame: Basis = Cube.frame(Cube.vector(Cube.direction(center.face, center.u, center.v)))
			var absolute: Array = Cube.cartesian(center, radius)
			for i in range(24):
				var tangent: Vector3 = frame * Vector3(cos(i * TAU / 24.0) * 200.0, 0, sin(i * TAU / 24.0) * 200.0)
				var point: Dictionary = Cube.from_cartesian(body.id, Cube.global_position(tangent, absolute), radius)
				var target: String = _cell_id(body, point)
				_expect(cells.has(target), "Scenery misses a direction at 200 metres, including cube seams")
				var tile: Dictionary = layout.find_at(point.face, point.u, point.v, cover)
				_expect(not tile.is_empty() and tile.width * radius / Patch.CELLS <= 8.0, "Terrain loses its voxel silhouette inside 200 metres")
	body = Context.descriptor(campaign)
	var job := Job.new()
	job.body = body
	job.focus = campaign.surface_context.spawn
	job.prepare()
	job.run()
	_expect(not job.result.has("error") and job.result.instances > 40, "Real starting landscape has no distant scenery")
	_expect(job.result.slots.size() == job.result.cell_ids.size(), "Missing distant ownership slots")
	for slot in job.result.cell_ids.size():
		_expect(job.result.slots.get(job.result.cell_ids[slot], -1) == slot, "Worker and shader disagree on coverage slot")
	var distant: int = 0
	var maximum_error: float = 0.0
	var cells: Dictionary = Job.cells_within(body, job.focus)
	var exact: Dictionary = {}
	for batch: Dictionary in job.result.batches:
		for i in range(batch.transforms.size()):
			var far: Transform3D = batch.transforms[i]
			if far.origin.length() >= 150.0 and far.origin.length() <= 224.0: distant += 1
			var index: int = floori(batch.custom[i].b * Job.MAX_CELLS)
			var id: String = job.result.cell_ids[index]
			if not exact.has(id):
				var full := Job.Placement.new()
				full.body = body
				full.cell = cells[id]
				full.surface = job.surface
				full.run()
				exact[id] = full.result
			var data: Dictionary = exact[id]
			var nearest: float = INF
			for near: Dictionary in data.batches:
				if near.asset_id != batch.asset_id or near.species.species_id != batch.species.species_id: continue
				for transform: Transform3D in near.transforms:
					var error: float = far.origin.distance_to(transform.origin + Cube.local_position(data.anchor, job.result.anchor))
					if error < nearest and transform.basis.is_equal_approx(far.basis): nearest = error
			maximum_error = maxf(maximum_error, nearest)
	_expect(maximum_error < 0.002, "Approaching a distant tree changes its position or shape")
	_expect(distant > 20, "No actual trees, bushes or rocks populate the 150–224 metre ring")
	_check_camera_turn(job.result)
	print("SURFACE_DISTANCE ", JSON.stringify({"checks": checks, "max_cells": max_cells, "instances": job.result.instances,
		"distant_instances": distant, "batches": job.result.batches.size(), "worker_ms": job.elapsed_usec / 1000.0, "near_far_error_m": maximum_error,
		"max_top_normal_error": max_top_normal_error}))
	# Cross a cell boundary with a new clearing. Even the packed GPU bytes
	# and ownership indices must agree with a full regeneration.
	var shifted: Dictionary = Cube.from_cartesian(body.id, Cube.global_position(Vector3(38, 0, 29), job.result.anchor), body.radius)
	var cleared: Array = Cube.global_position(job.result.batches[0].transforms[0].origin, job.result.anchor)
	var fresh := Job.new()
	fresh.body = body
	fresh.focus = shifted
	fresh.exclusions.append({"point": cleared, "radius": 42.0})
	fresh.prepare()
	fresh.run()
	job.focus = shifted
	job.exclusions = fresh.exclusions
	job.run()
	_expect(job.reused_cells > 0 and job.placements.size() == job.result.cell_ids.size() and job.placements.size() <= Job.MAX_CELLS, "Moving scenery lost or leaked cached cells")
	_expect(job.result == fresh.result, "Cached scenery changed placement, clearings or render buffers")
	for failure in failures: push_error(failure)
	print("SURFACE_DISTANCE_PASSED ", failures.is_empty())
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _check_camera_turn(data: Dictionary) -> void:
	var original := {}
	var draws := []
	var instance_count := 0
	for batch: Dictionary in data.batches:
		var count: int = batch.transforms.size()
		_expect(count > 0 and batch.custom.size() == count and batch.buffer.size() == count * 16,
			"Spatial split detached an instance from its packed attributes")
		instance_count += count
		var mesh := Scenery.Assets.get_mesh(batch.asset_id, 2, batch.species.geometry_variant)
		var local := mesh.get_aabb()
		var bounds := Scenery.draw_bounds(local, batch.transforms)
		var items: Array[AABB] = []
		for pose: Transform3D in batch.transforms:
			var item := pose * local
			_expect(bounds.encloses(item), "Spatial batch clips a scaled or rotated mesh")
			items.append(item)
		draws.append({"bounds": bounds, "items": items})
		var id: String = batch.species.species_id
		if not original.has(id): original[id] = {"bounds": bounds, "count": 0}
		original[id].bounds = original[id].bounds.merge(bounds)
		original[id].count += count
	_expect(instance_count == data.instances and draws.size() <= Job.MAX_DRAW_BATCHES
		and draws.size() <= original.size() + Job.EXTRA_DRAW_BATCHES, "Instance or publication budget changed")
	var focus: Dictionary = data.focus
	var frame := Cube.frame(Cube.vector(Cube.direction(focus.face, focus.u, focus.v)))
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 66.0
	camera.position = frame.y * 1.5
	var before := 0
	var after := 0
	for i in 24:
		camera.look_at(camera.position + frame * Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24.0), frame.y)
		var planes := camera.get_frustum()
		for draw: Dictionary in original.values():
			if _in_view(draw.bounds, planes): before += draw.count
		for draw: Dictionary in draws:
			if _in_view(draw.bounds, planes):
				after += draw.items.size()
			else:
				for item: AABB in draw.items:
					_expect(not _in_view(item, planes), "A camera turn rejected a potentially visible crown")
	_expect(after < before and after > 0, "Spatial batching did not remove work on a full turn")
	print("SCENERY_TURN ", JSON.stringify({"views": 24, "species": original.size(), "groups": draws.size(),
		"instance_candidates_before": before, "instance_candidates_after": after}))
	camera.free()


func _in_view(bounds: AABB, planes: Array[Plane]) -> bool:
	for plane: Plane in planes:
		if plane.distance_to(bounds.get_center()) > plane.normal.abs().dot(bounds.size * 0.5): return false
	return true


func _check_stands(body: Dictionary, surface: RefCounted) -> void:
	var zones: Array[Dictionary] = [{"point": Vector3.ZERO, "radius": 4.0}]
	_expect(Job.Placement.reserved(Vector3(11, 0, 0), true, zones), "Secondary growth blocks a settlement")
	_expect(not Job.Placement.reserved(Vector3(11, 0, 0), false, zones), "Old settlement border moved")
	_expect(not Job.Placement.reserved(Vector3(19, 0, 0), true, zones), "Clearing spread past the settlement")
	zones[0] = {"point": Vector3.ZERO, "radius": 0.0, "secondary_radius": 3.5}
	_expect(Job.Placement.reserved(Vector3.RIGHT, true, zones) and not Job.Placement.reserved(Vector3.ZERO, false, zones),
		"Resume protection should only exclude extra solids")
	var level := Job.Placement.level_for(body.radius)
	var step := 2.0 / (1 << level)
	# Real dense forest and highland on different faces of this seed.
	for site in [[2, 51980, 112750, "ancient_oak_v2"], [0, 173639, 147850, "layered_rock_v2"]]:
		var expected := {}
		var total := 0
		var found := false
		for distant in [false, true]:
			var job := Job.Placement.new()
			job.body = body
			job.cell = {"id": "fixture", "level": level, "face": site[0], "x": site[1], "y": site[2], "step": step}
			job.scenery_only = distant
			job.surface = surface
			job.run()
			for batch: Dictionary in job.result.batches:
				if not batch.get("secondary", false): continue
				var key: String = batch.species.species_id
				if distant:
					_expect(expected.get(key) == batch, "Skipping cover changed secondary transforms or pigment")
					expected.erase(key)
					continue
				expected[key] = batch
				total += batch.transforms.size()
				found = found or batch.asset_id == site[3]
				_expect(batch.species.geometry_variant in [1, 2], "A group repeats the parent silhouette")
				for pose: Transform3D in batch.transforms:
					var absolute := Cube.global_position(pose.origin, job.result.anchor)
					var point := Cube.from_cartesian(body.id, absolute, body.radius)
					var ground: Dictionary = surface.sample(point)
					_expect(point.face == site[0] and floori((point.u + 1.0) / step) == site[1]
						and floori((point.v + 1.0) / step) == site[2], "Stand crossed its owning cell")
					_expect(not ground.water and absf(point.height - snappedf(ground.height, 0.5) + 0.1) < 0.002,
						"New geometry missed its dry terrace")
		_expect(found and total <= Job.Placement.Groups.MAX_ADDITIONS, "Missing or unbounded biome detail")
		_expect(expected.is_empty(), "A secondary group disappeared at distance")

func _cell_id(body: Dictionary, address: Dictionary) -> String:
	var level: int = Job.Placement.level_for(body.radius)
	var side: int = 1 << level
	return "%s:land1:%d:%d:%d:%d" % [body.id, level, address.face,
		clampi(floori((address.u + 1.0) * 0.5 * side), 0, side - 1), clampi(floori((address.v + 1.0) * 0.5 * side), 0, side - 1)]

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok and message not in failures: failures.append(message)
