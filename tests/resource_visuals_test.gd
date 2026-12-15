extends SceneTree
## Native geometry and actual food/home nodes: deterministic restart, streaming
## identity, harvest/regrowth without collider replacement, and exposed faces.
const Visuals = preload("res://world/visuals/scenery/resource_visual_factory.gd")
const Voxels = preload("res://world/visuals/scenery/resource_voxel_mesh.gd")
const Profile = preload("res://world/space/celestial_body_profile.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func fingerprint(mesh: ArrayMesh) -> String:
	return var_to_bytes(mesh.surface_get_arrays(0)).hex_encode().sha256_text()

func _run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	root.get_node("GameState").start_world_with_seed(15838)
	await process_frame
	failures.append_array(VergeChecks.new().run())
	var profile: Dictionary = Profile.terrain_profile(15838)
	var signatures: Array = []
	var shapes: Dictionary = {}
	for seed_value in range(12):
		var a: Dictionary = Visuals.forage(seed_value, 0.75, 1.0, 8, 0.25, 0.12, profile, "forest")
		shapes[a.form] = true
		signatures.append(fingerprint(a.foliage))
		check(a.fruit.get_surface_count() == 1, "Every edible form needs visible fruit: " + str(seed_value))
		var bounds: AABB = a.foliage.get_aabb()
		check(bounds.size.y > 0.15 and bounds.size.y < 1.35 and bounds.size.x < 1.6 and bounds.size.z < 1.6, "Unexpected plant bounds")
		check(a.foliage.surface_get_array_index_len(0) < a.occupied_cells*36, "Hidden faces were not removed")
	check(shapes.size() == 6, "Missing distinct silhouettes")
	var unique: Dictionary = {}
	for signature: String in signatures: unique[signature] = true
	check(unique.size() == 12, "Instances reuse the same geometry")
	var other: Dictionary = Visuals.forage(0, 0.75, 1.0, 8, 0.25, 0.12, Profile.terrain_profile(63352), "savanna")
	check(fingerprint(other.foliage) != signatures[0], "Planet/biome palette is not connected")
	var nest_mesh: ArrayMesh = Visuals.nest(42,1.25,0.25,24,2,0.12,profile,"forest")
	signatures.append(fingerprint(nest_mesh))
	check(nest_mesh.get_aabb().size.y > 0.3 and nest_mesh.get_aabb().size.y < 0.7, "Nest lost its shallow bowl")
	# Two touching cells have ten external faces, not twelve boxes' faces.
	var grid := {Vector3i.ZERO: Color.WHITE, Vector3i.RIGHT: Color.WHITE}
	var mesh: ArrayMesh = Voxels.build(grid, Vector3.ONE)
	check(mesh.surface_get_array_index_len(0) == 60, "Grid includes an internal face")
	var arrays: Array = mesh.surface_get_arrays(0)
	# Anchor the convention in Godot's own primitive, not in this mesher.
	# Godot front faces wind clockwise, opposite to (b-a) cross (c-a).
	var native: Array = BoxMesh.new().get_mesh_arrays()
	var native_indices: PackedInt32Array = native[Mesh.ARRAY_INDEX]
	var native_vertices: PackedVector3Array = native[Mesh.ARRAY_VERTEX]
	var native_a: int = native_indices[0]
	var native_winding: float = (native_vertices[native_indices[1]]-native_vertices[native_a]).cross(native_vertices[native_indices[2]]-native_vertices[native_a]).dot(native[Mesh.ARRAY_NORMAL][native_a])
	check(native_winding < 0.0, "Unexpected Godot primitive front-face convention")
	for i in range(0,arrays[Mesh.ARRAY_INDEX].size(),3):
		var a: int = arrays[Mesh.ARRAY_INDEX][i]
		var b: int = arrays[Mesh.ARRAY_INDEX][i+1]
		var c: int = arrays[Mesh.ARRAY_INDEX][i+2]
		var winding: float = (arrays[Mesh.ARRAY_VERTEX][b]-arrays[Mesh.ARRAY_VERTEX][a]).cross(arrays[Mesh.ARRAY_VERTEX][c]-arrays[Mesh.ARRAY_VERTEX][a]).dot(arrays[Mesh.ARRAY_NORMAL][a])
		check(winding * native_winding > 0.0, "Resource front face disagrees with Godot BoxMesh")
	var holder := Node3D.new()
	root.add_child(holder)
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	bush.persistent_food_key = "visual-test:body-a:plant-1"
	bush.visual_profile = profile
	holder.add_child(bush)
	await process_frame
	await process_frame
	await physics_frame
	var ray := PhysicsRayQueryParameters3D.create(Vector3.LEFT * 2 + Vector3.UP * 0.2, Vector3.RIGHT * 2 + Vector3.UP * 0.2, 1 | 2 | 4)
	var space := bush.get_world_3d().direct_space_state
	check(space.intersect_ray(ray).is_empty() and bush.collision_mask == 0, "A bush blocked movement")
	ray.collision_mask |= 16
	check(space.intersect_ray(ray).get("collider") == bush, "Passable bush lost interaction")
	var original_mesh: ArrayMesh = bush.bush_mesh.mesh
	var original_collision: Shape3D = bush.bush_collision.shape
	var original_fruit: ArrayMesh = bush.fruit_mesh.mesh
	var rng := RandomNumberGenerator.new()
	rng.seed = bush._get_visual_seed()
	var radius: int = maxi(2, bush.bush_radius_voxels+rng.randi_range(-1,1))
	var height: int = maxi(2, bush.bush_height_voxels+rng.randi_range(-1,1))
	check(original_collision.size.is_equal_approx(Vector3(radius*2*0.25*0.72,height*0.25*0.85,radius*2*0.25*0.72)), "Existing saved food collider dimensions changed")
	var food: Dictionary = bush._entry()
	food.remaining = 0.0
	food.regrow_at = root.get_node("GameState").campaign.data.elapsed_seconds + bush.REGROW_SECONDS
	bush._sync_visual()
	check(not bush.fruit_mesh.visible and not bush.has_food_available(), "Depleted stock still shows berries")
	bush.global_position += Vector3(12000,-9000,4000)
	bush._generate_bush()
	check(bush.bush_mesh.mesh == original_mesh and bush.bush_collision.shape == original_collision, "Rebase/harvest rebuilt the plant or collider")
	root.get_node("GameState").campaign.data.elapsed_seconds += bush.REGROW_SECONDS + 1.0
	bush._sync_visual()
	check(bush.fruit_mesh.visible and bush.has_food_available() and bush.fruit_mesh.mesh == original_fruit, "Regrowth rebuilt fruit or lost its stock")
	var nest: Node3D = load("res://world/resources/nests/nest.tscn").instantiate()
	nest.snap_to_terrain = false
	nest.persistent_visual_key = "body-a:nest"
	nest.visual_profile = profile
	# Keep home/tribe gameplay out of this isolated mesh check; real consumers
	# run in the existing spherical campaign and home progression acceptance.
	for child_name in ["HomeGroup","Tribe","PlantFoodStreamer"]: nest.get_node(child_name).free()
	holder.add_child(nest)
	await process_frame
	var before: String = fingerprint(nest.nest_mesh.mesh)
	nest.position = Vector3(12000,4000,-5000)
	nest.basis = Basis(Vector3.FORWARD, PI*0.5)
	nest._generate_nest()
	check(fingerprint(nest.nest_mesh.mesh) == before, "Home appearance changed after radial origin shift")
	check(nest.get_respawn_position().is_equal_approx(nest.to_global(Vector3.UP*nest.respawn_height)), "Respawn marker lost radial orientation")
	nest.persistent_visual_key = "body-b:nest"
	nest._generate_nest()
	check(fingerprint(nest.nest_mesh.mesh) != before, "Different body has the same nest")
	holder.free()
	if "--resource-restart" in OS.get_cmdline_user_args():
		var saved: Array = JSON.parse_string(FileAccess.get_file_as_string("user://resource_visuals.json"))
		check(saved == signatures, "Visuals changed across a fresh Godot process")
	else:
		var file := FileAccess.open("user://resource_visuals.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(signatures))
		file.close()
		var output: Array = []
		var arguments: PackedStringArray = OS.get_cmdline_user_args()
		var pack_index: int = arguments.find("--resource-restart-pack")
		var restart: PackedStringArray = ["--headless"]
		if pack_index >= 0:
			restart.append_array(["--main-pack",arguments[pack_index+1],"--script",get_script().resource_path])
		else:
			restart.append_array(["--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/resource_visuals_test.gd"])
		restart.append_array(["--","--resource-restart"])
		var status: int = OS.execute(OS.get_executable_path(),restart,output,true)
		check(status == 0 and str(output).contains("RESOURCE_VISUALS_PASSED") and not str(output).contains("SCRIPT ERROR"), "Native restart failed: " + str(output))
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("RESOURCE_VISUALS_PASSED: six forms, twelve identities, cold restart, palette, food lifecycle and radial nest")
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

# The export runner copies this probe outside the PCK. Keep all test-only
# dependencies here so the shipping pack can continue to exclude tests/.
class VergeChecks extends RefCounted:
	## Pure geometry and lifetime checks. The public world run also checks
	## collision ownership, worker replacement and a real actor crossing a rebase.
	const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
	const Forms = preload("res://world/surface/visuals/verge_forms.gd")
	const Verge = preload("res://world/surface/visuals/wild_verge.gd")
	const Trail = preload("res://world/surface/visuals/footfall_trail.gd")
	const System = preload("res://world/space/celestial_system.gd")
	const Cube = preload("res://world/space/cube_sphere.gd")
	var failures: Array[String] = []

	# Force the same biome at an arbitrary latitude so the terrain plane can be
	# tested at different orientations and water lines with identical geometry.
	class Plateau extends RefCounted:
		var body := {"radius": 6371000.0, "seed": 15838}
		var level := 0.0
		var biome := "grassland"
		func fields(_direction: Array, _height: float) -> Dictionary:
			return {"biome": biome}
		func water_level_precise(_direction: Array) -> float: return level

	func run() -> Array[String]:
		var body: Dictionary = System.new(false, true).bodies["m1b:terra"].duplicate(true)
		body.surface_generation = "living_planet_v1"
		var job := Scatter.new(body)
		var field := Plateau.new()
		job.surface = field
		for up: Vector3 in [Vector3.RIGHT, Vector3.DOWN, Vector3(1,1,1).normalized()]:
			var apex := Cube.normalized([up.x, up.y, up.z])
			var anchor := [apex[0] * 6371006.0, apex[1] * 6371006.0, apex[2] * 6371006.0]
			var frame := Cube.frame(up)
			var land := PackedVector3Array()
			for x in range(-10, 10):
				for z in range(-10, 10):
					var root := frame * Vector3(x,0,z)
					land.append_array(PackedVector3Array([root, root+frame.x, root+frame.z, root+frame.x+frame.z, root+frame.z, root+frame.x]))
			job.prepare("meadow", anchor, land, true)
			job.run()
			var original: Dictionary = job.batches
			_check(job.count > 30 and job.count <= Scatter.LIMIT, "Empty or unbounded meadow on a solid tile")
			var radius_squared := 0.0
			for kind: int in original:
				var values: PackedFloat32Array = original[kind]
				_check(values.size() % 20 == 0, "Malformed multimesh stride")
				if kind == Scatter.Form.FLIGHT: _check(values.size() <= 20 * Scatter.MAX_FLIGHT, "Too many pollinators")
				for i in range(0,values.size(),20):
					var local := Vector3(values[i+3],values[i+7],values[i+11])
					radius_squared = maxf(radius_squared, local.length_squared())
					_check(absf(up.dot(local)) < 0.001, "Grass left its supporting triangle")
					_check(values.slice(i+12,i+16) == PackedFloat32Array([1,1,1,1]), "Missing vertex tint multiplier")
			_check(is_equal_approx(radius_squared, job.root_radius_squared), "Page bounds missed an outer root")
			var reach := sqrt(Verge.page_reach_squared(job.root_radius_squared))
			_check(Verge.ROOT_FADE_END >= 65.0 and is_equal_approx(reach, sqrt(radius_squared) + Verge.ROOT_FADE_END + 1.0), "Invalid fade margin")
			job.prepare("meadow", anchor, land, true)
			job.run()
			_check(job.batches == original, "Regrowing the same tile changed the meadow")
			field.level = 5.5
			job.prepare("bank", anchor, land, true)
			job.run()
			_check(job.batches.has(Scatter.Form.REEDS) and job.batches.has(Scatter.Form.SCREE), "Missing raised shore")
			_check(job.count <= Scatter.LIMIT, "Unbounded shoreline")
			var bank: Dictionary = job.batches
			job.prepare("bank", anchor, land, true)
			job.run()
			_check(job.batches == bank, "Shore changed after reloading")
			field.level = 7.0
			job.prepare("meadow", anchor, land, true)
			job.run()
			_check(job.batches.is_empty(), "Grass was placed in a lake")
			_check(job.root_radius_squared == 0.0, "A new page kept the previous tile radius")
			field.biome = "rocky_highlands"
			job.prepare("scree", anchor, land, true)
			job.run()
			_check(job.batches.is_empty(), "Scree in a lake")
			field.level = 0.0
			job.prepare("scree", anchor, land, true)
			job.run()
			_check(job.batches.keys() == [Scatter.Form.SCREE] and job.count <= Scatter.LIMIT, "Missing or unbounded scree")
			field.biome = "grassland"
			var wall := PackedVector3Array([Vector3.ZERO, frame.x, up])
			job.prepare("wall", anchor, wall, false)
			job.run()
			_check(job.batches.is_empty(), "A vertical riser sprouted grass")
			# Steep walls receive a thin facing only. The art follows local
			# gravity on each cube face and never gets a separate collider.
			var cliff := PackedVector3Array()
			for x in range(-10, 10):
				for y in range(-4, 4):
					var a := frame * Vector3(x, y, 0)
					var b := a + up
					cliff.append_array(PackedVector3Array([a, b, b + frame.x, a, b + frame.x, a + frame.x]))
			job.prepare("slate", [apex[0] * 6371100.0, apex[1] * 6371100.0, apex[2] * 6371100.0], cliff, false)
			job.run()
			_check(job.batches.keys() == [Scatter.Form.LEDGE] and job.count <= Scatter.MAX_LEDGES, "Missing or unbounded cliff relief")
			var ledges: PackedFloat32Array = job.batches.get(Scatter.Form.LEDGE, PackedFloat32Array())
			for i in range(0, ledges.size(), 20):
				var root := Vector3(ledges[i + 3], ledges[i + 7], ledges[i + 11])
				_check(absf(root.dot(frame.z) + 0.035) < 0.001, "Relief detached from the parent wall")
		for kind: int in Scatter.Form.values():
			var mesh := Forms.new().build(kind)
			_check(mesh.get_surface_count() == 1 and mesh.get_aabb().size.length() > 0.2, "Empty verge silhouette")
			_check(mesh.surface_get_array_len(0) < 720, "Form exceeds the small detail budget")
			if kind == Scatter.Form.LEDGE:
				_check(mesh.surface_get_array_index_len(0) <= 120, "Cliff panel exceeds forty triangles")
				var marker: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
				_check(marker[0].y == 1.0, "Cliff panels move in wind")
			if kind in [Scatter.Form.WINDFALL, Scatter.Form.SCREE]:
				var marker: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
				_check(marker.size() == mesh.surface_get_array_len(0) and marker[0].y == 1.0, "Debris bends with grass")
				_check(mesh.get_aabb().position.y <= 0.0 and mesh.get_aabb().end.y < 0.32, "Debris left the ground")
			if kind in [Scatter.Form.GRASS, Scatter.Form.COPSE]:
				var bounds := mesh.get_aabb()
				var limit := 0.34 if kind == Scatter.Form.GRASS else 0.92
				_check(bounds.position.y <= 0.0 and bounds.end.y < limit, "Ground cover is floating or too tall")
				var data := mesh.surface_get_arrays(0)
				var levels := {}
				for v: Vector3 in data[Mesh.ARRAY_VERTEX]:
					if v.y > 0.0: levels[roundi(v.y * 100)] = true
				_check(levels.size() >= 4 and mesh.surface_get_array_index_len(0) > 0, "Missing stepped, indexed ground cover")
		_check(Scatter.form_for("forest", 0.84, 0.1) == Scatter.Form.COPSE, "No understorey in a forest drift")
		_check(Scatter.form_for("grassland", 0.24, 0.1) == Scatter.Form.GRASS, "Tall cover leaked onto the open meadow")
		_check(Scatter.form_for("coast", 0.84, 0.1) != Scatter.Form.COPSE, "Shrubs displaced the reeds")
		for biome: String in ["snow", "rocky_highlands", "ocean", "desert"]:
			_check(Scatter.form_for(biome, 0.7, 0.2) == -1, "Temperate meadow leaked onto " + biome)
		_check(Scatter.form_for("forest", 0.3, 0.97) == Scatter.Form.WINDFALL, "Missing fallen branches")
		_check(Scatter.form_for("forest",0.15,0.07) == Scatter.Form.FUNGI, "Forest floor lost its fungi")
		_check(Scatter.form_for("savanna",0.44,0.99) == Scatter.Form.OATS, "Dry grass lost its seed heads")
		_check(Verge.flight_activity({"precipitation": 0.8}) == 0.0 and Verge.flight_activity({"wind_mps": 17.0}) == 0.0, "Visitors fly during storms")
		_check(Verge.flight_activity({"atmosphere_present": false}) == 0.0 and Verge.flight_activity({"wind_mps": 3.0}) == 1.0, "Invalid visitor climate")
		_window()
		_moving_window()
		_marks()
		return failures

	func _window() -> void:
		var layer := Verge.new()
		var priorities := {}
		for i in range(Verge.MAX_PAGES):
			var id := str(i)
			layer._wanted[id] = true
			layer._pages[id] = true
			priorities[id] = float(i * i)
		layer._wanted["close"] = true
		layer._wanted["border"] = true
		priorities["close"] = 4.0
		priorities["border"] = pow(Verge.MAX_PAGES - 2, 2.0) - 14.0
		layer._trim(priorities)
		_check(layer._wanted.size() == Verge.MAX_PAGES and layer._wanted.has("close"), "A distant tile blocked the player")
		_check(not layer._wanted.has("border") and layer._wanted.has(str(Verge.MAX_PAGES - 2)), "Boundary hysteresis failed")
		layer.free()

	func _moving_window() -> void:
		var layer := Verge.new()
		var cover := preload("res://world/surface/surface_terrain.gd").new()
		Engine.get_main_loop().root.add_child(cover)
		layer._terrain = cover
		for x in [0, 89, 92, 103, 570]:
			var patch := Node3D.new()
			cover.add_child(patch)
			patch.position.x = x
			cover.leaves[str(x)] = {"id":str(x), "node":patch, "collision_faces":[]}
		for x in [0, 3, 10, 14, 510, 0]:
			layer._last.x = x
			layer._focus()
			for id: String in cover.leaves:
				_check(layer._wanted.has(id) == (absi(int(id) - x) <= Verge.RADIUS), "Meadow shortlist changed the visible radius")
		var replacement := Node3D.new()
		cover.add_child(replacement)
		cover.leaves["570"].node = replacement
		cover.updates += 1
		layer._focus()
		_check(layer._wanted.get("570") == replacement, "A new cover inherited the previous meadow shortlist")
		# A stitch change must retain the old visible holder and shader slot,
		# then release both if the observer leaves before the replacement.
		var old_root := Node3D.new()
		cover.add_child(old_root)
		layer._slots.resize(Verge.MAX_PAGES)
		layer._slots[7] = 1.0
		layer._pages["0"] = {"tile":cover.leaves["0"].node, "root":old_root, "anchor":[0.0,0.0,0.0], "slot":7}
		var stitched := Node3D.new()
		cover.add_child(stitched)
		cover.leaves["0"].node = stitched
		cover.leaves["0"].anchor = [0.0,0.0,0.0]
		cover.updates += 1
		layer._focus()
		_check(layer._restitch.has("0") and not old_root.is_queued_for_deletion() and layer._slots[7] == 1.0, "Restitch exposed an empty meadow")
		layer._last.x = 900
		layer._focus()
		_check(layer._restitch.is_empty() and layer._pages.is_empty() and old_root.is_queued_for_deletion() and layer._slots[7] == 0.0, "Retired meadow leaked a replacement slot")
		layer.free()
		cover.free()

	func _marks() -> void:
		var actor := CharacterBody3D.new()
		var nest := Node3D.new()
		var floor_root := Node3D.new()
		var trail := Trail.new()
		trail.configure(actor,nest,floor_root)
		for i in range(Trail.CAPACITY+6):
			trail._stamp(Transform3D(Basis.IDENTITY, Vector3(i,0,0)), i % 4)
		_check(trail.multimesh.visible_instance_count == Trail.CAPACITY, "Tracks are not bounded")
		trail.advance(0.0)
		_check(trail._marks[0].age == 0.0, "Pause aged a mark")
		var shift := Vector3(5,3,-80)
		trail.rebase(shift)
		_check(trail._marks[0].pose.origin == Vector3(6,0,0) + shift, "Rebase moved an old mark")
		trail.advance(1.3)
		_check(trail._marks.size() == 15, "Wet rings should vanish before dry marks")
		trail.advance(4.0)
		_check(trail.multimesh.visible_instance_count == 0, "An old trail remained visible")
		trail.free()
		actor.free()
		nest.free()
		floor_root.free()

	func _check(ok: bool, message: String) -> void:
		if not ok and message not in failures: failures.append(message)
