extends SceneTree
const Navigation = preload("res://world/tribe/village_navigation.gd")
var failures: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var state: Node = root.get_node("GameState")
	state.start_world_with_seed(15838)
	root.get_node("SaveGameService").autosave_enabled = false
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	_box(scene, Vector3(50, 1, 50), Vector3(0, 99.5, 0))
	_box(scene, Vector3(2, 6, 50), Vector3(0, 102, 0))
	var player := CharacterBody3D.new()
	scene.add_child(player)
	player.position = Vector3(-5, 100, 0)
	var home: Node = preload("res://world/home_group/home_group_controller.gd").new()
	scene.add_child(home)
	home.set_process(false)
	home.player = player
	await physics_frame
	var navigation := Navigation.new()
	navigation.begin(home, Vector3(0, 100, 0))
	navigation.advance(1)
	_expect(navigation.pending and navigation.last_slice_cells == 1 and navigation.route(player.position, Vector3(5, 100, 0)).is_empty(), "Partial graph was published or slice exceeded its cell budget.")
	var slices: int = 1
	while navigation.pending and slices < 3000:
		navigation.advance()
		_expect(navigation.last_slice_cells <= Navigation.MAX_CELLS_PER_SLICE, "Navigation exceeded its hard work limit.")
		slices += 1
	_expect(not navigation.pending and navigation.graph.get_point_count() > 100, "Incremental physical graph did not finish.")
	_expect(navigation.route(Vector3(-5, 100, 0), Vector3(-3, 100, 0)).size() > 0, "Clear local ground was disconnected.")
	_expect(navigation.route(Vector3(-5, 100, 0), Vector3(5, 100, 0)).is_empty(), "A complete wall produced a traversable path.")
	_check_streets(scene, navigation)
	_check_occupied_square()
	var previous_graph: AStar3D = navigation.graph
	var previous_route: PackedVector3Array = navigation.route(Vector3(-5, 100, 0), Vector3(-3, 100, 0))
	_box(scene, Vector3(0.5, 6, 50), Vector3(-4, 102, 0))
	await physics_frame
	navigation.begin(home, Vector3(0, 100, 0), {}, Navigation.RADIUS, true)
	navigation.advance(1)
	_expect(navigation.pending and navigation.is_ready() and navigation.graph == previous_graph and navigation.route(Vector3(-5, 100, 0), Vector3(-3, 100, 0)) == previous_route, "Soft retry removed a complete graph or exposed partial replacement routes.")
	_expect(not home._clear_space(Vector3(-4, 100.75, 0)), "New physical obstacle disappeared during background path checks.")
	slices = 0
	while navigation.pending and slices < 3000:
		navigation.advance()
		_expect(navigation.last_slice_cells <= Navigation.MAX_CELLS_PER_SLICE, "Soft retry exceeded its work budget.")
		slices += 1
	_expect(not navigation.pending and navigation.graph != previous_graph and navigation.route(Vector3(-5, 100, 0), Vector3(-3, 100, 0)).is_empty(), "Complete replacement failed to publish the new obstacle atomically.")
	# Both completed and staged geometry follow a local origin shift.
	navigation.begin(home, Vector3(0, 100, 0), {}, Navigation.RADIUS, true)
	navigation.advance(1)
	var published_id: int = navigation.graph.get_point_ids()[0]
	var staged_id: int = navigation._building_graph.get_point_ids()[0]
	var published_point: Vector3 = navigation.graph.get_point_position(published_id)
	var staged_point: Vector3 = navigation._building_graph.get_point_position(staged_id)
	var shift := Vector3(7, -2, 4)
	navigation.surface_origin_shifted(shift)
	_expect(navigation.graph.get_point_position(published_id).is_equal_approx(published_point + shift) and navigation._building_graph.get_point_position(staged_id).is_equal_approx(staged_point + shift), "Origin shift missed a published or staged graph.")
	# Hard topology changes still hide every old route immediately.
	navigation.begin(home, Vector3(0, 100, 0))
	_expect(not navigation.is_ready() and navigation.graph.get_point_count() == 0, "Hard rebuild retained stale routes.")
	navigation.rebuild(home, Vector3(0, 100, 0))
	navigation.begin(home, Vector3(0, 100, 0), {}, Navigation.RADIUS, true)
	var generation: int = navigation.generation
	navigation.advance(1)
	var next: Dictionary = state.campaign.ensure_body(15838, 23757)
	state.activate_body(next.id, 23757, 0, false)
	_expect(not navigation.advance() and not navigation.pending and navigation.generation != generation and navigation.graph.get_point_count() == 0, "Old-body job published into the new generation.")
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("NAVIGATION_BUDGET_PASSED: real floor/walls, bounded slices, retained complete routes during soft retries, atomic replacement, rebase and canceled body generation.")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _check_occupied_square() -> void:
	# Observed in the spherical campaign. The plaza centre is occupied and
	# the nearest accessible point is 1.5 m away, below the saved plane.
	var graph := AStar3D.new()
	graph.add_point(40, Vector3(0, -0.85, -1.5)) # bench, deliberately isolated
	for i in 11:
		graph.add_point(i, Vector3(0.5 * i, -0.85, 1.5))
		if i: graph.connect_points(i - 1, i)
	# The mine's near-side stop exists but is cut off from the road.
	graph.add_point(50, Vector3(-3.5, -0.85, 3.0))
	for i in range(1, 11):
		graph.add_point(20 + i, Vector3(-0.5 * i, -0.85, 1.5))
		graph.connect_points(0 if i == 1 else 19 + i, 20 + i)
	var planner := preload("res://world/tribe/village_street_plan.gd").new()
	planner.begin(graph, Transform3D.IDENTITY, [
		{"kind": "well", "at": Vector3.ZERO},
		{"kind": "mine", "at": Vector3(-5, 0, 3)},
		{"kind": "hut", "at": Vector3(5, 0, -0.5), "door": Vector3(5, 0, 1.5)}])
	for i in 30:
		if planner.advance(graph, Transform3D.IDENTITY): break
	var paving := planner.paving(3)
	_expect(planner.connected.has(Vector2i(-10, 3)) and not planner.heights.has(Vector2i(-7, 6)), "No reachable alternative at the mine.")
	_expect(planner.connected.size() == 2 and paving.has(Vector2i(10, 3)), "Well blocked every street in the settlement.")
	_expect(paving.has(Vector2i(0, 3)) and not paving.has(Vector2i.ZERO) and not paving.has(Vector2i(0, -3)), "Approach cuts through the well or bench.")

func _check_streets(scene: Node3D, nav: RefCounted) -> void:
	var streets := preload("res://world/tribe/village_streets.gd").new()
	scene.add_child(streets)
	var data := {"anchor": [-5, 100, 0],
		"housing": {"homes": [{"kind": "hut", "position": [-6, 100, 5], "entrance": [-6, 100, 7]}]},
		"husbandry": {"pens": []}, "project": {},
		"deposits": {"food": {"position": [-9, 100, -4], "remaining": 10}},
		"economy": {"stations": {"mine": {"position": [5, 100, 3]}, "wind_generator": {"position": [-11, 100, 3]}}}}
	var original := data.duplicate(true)
	var graph: AStar3D = nav.graph
	var node_count := graph.get_point_count()
	var past: Node
	for phase in [1, 2, 3]:
		streets.sync(data, phase)
		var frames := 0
		while streets._plan != null and frames < 500:
			streets.advance(nav)
			frames += 1
		var ground: MultiMeshInstance3D = streets.get_node_or_null("Ground")
		_expect(ground != null and ground != past and frames > 2 and frames < 500, "Missing, unsliced or stale streets.")
		_expect(streets.connections == 3, "The mine behind the solid wall must stay disconnected, three other paths expected.")
		if ground == null: continue
		var found_door := false
		var buffer := ground.multimesh.buffer
		for i in ground.multimesh.instance_count:
			var p := Vector3(buffer[16 * i + 3], buffer[16 * i + 7], buffer[16 * i + 11])
			_expect(streets.to_global(p).x < -1.0, "Street crossed the real wall.")
			if p.distance_to(Vector3(-1, 0, 7)) < 0.1: found_door = true
		_expect(found_door, "Paving missed the dwelling entrance.")
		_expect(streets.has_node("Lanterns") == (phase >= 2), "Lighting did not follow the age.")
		_expect(streets.find_children("*", "CollisionObject3D", true, false).is_empty(), "Decoration blocks movement.")
		past = ground
	_expect(data == original and graph == nav.graph and graph.get_point_count() == node_count, "Street drawing mutated village or navigation.")
	data.deposits.food.remaining -= 1
	streets.sync(data, 3)
	_expect(streets._plan == null and streets.get_node_or_null("Ground") == past, "Stock churn rebuilt streets.")
	data.housing.homes.clear()
	streets.sync(data, 3)
	_expect(streets._plan != null, "Removing a home did not invalidate its path.")
	# A loaded settlement's saved plane may sit above all walkable points.
	# Paving belongs on the sampled terrain, including the front doorstep.
	original.anchor[1] += 1.75
	for entry in original.housing.homes + original.deposits.values() + original.economy.stations.values():
		entry.position[1] += 1.75
		if entry.has("entrance"): entry.entrance[1] += 1.75
	streets.sync(original, 3)
	for step in 500:
		if streets._plan == null: break
		streets.advance(nav)
	var rebuilt: MultiMeshInstance3D = streets.get_node_or_null("Ground")
	_expect(streets._plan == null and rebuilt != null and streets.connections == 3, "Lost paths below saved construction plane.")
	if rebuilt != null:
		var instances := rebuilt.multimesh.buffer
		var reached := false
		for i in rebuilt.multimesh.instance_count:
			var p := Vector3(instances[16 * i + 3], instances[16 * i + 7], instances[16 * i + 11])
			var world := streets.to_global(p)
			_expect(absf(world.y - 100.0) < 0.09 and world.x < -1.0, "Street floats or crosses wall.")
			if world.distance_to(Vector3(-6, 100, 7)) < 0.1: reached = true
		_expect(reached, "Disconnected elevated doorstep.")
	var meadow := preload("res://world/surface/visuals/home_meadow.gd").new()
	scene.add_child(meadow)
	meadow._setup()
	var outlines := {}
	for index in meadow.SHRUB:
		var turf: Mesh = meadow._groups[index].mesh
		outlines[turf.get_aabb().size] = true
		_expect(turf.surface_get_array_len(0) < 720, "Home grass exceeds the wild mesh budget.")
	_expect(outlines.size() == 3, "The village repeats a single silhouette.")
	meadow._roots.assign([Transform3D(Basis.IDENTITY, Vector3(-6, 100, 7)), Transform3D(Basis.IDENTITY, Vector3(5, 100, 3))])
	meadow._slots.assign([Vector2i(0, 0), Vector2i(1, 0)])
	meadow.street_cover(streets, true)
	meadow._trim_edges()
	_expect(meadow._covered.has(0) and not meadow._covered.has(1), "Grass on the doorstep or plants hidden behind the wall.")
	meadow.street_cover(streets, false)
	meadow._trim_edges()
	_expect(meadow._covered.is_empty(), "Grass was not restored when the street disappeared.")
	# Measure the edge of a single half-metre paving stone in the street
	# frame. At a diagonal corner only the wider leaf canopy reaches it.
	var corner := streets.to_global(Vector3(0.55, 0, 0.55))
	streets._laid = {Vector2i.ZERO: 0.0}
	_expect(not streets.covers_plant(corner, 0.40) and streets.covers_plant(corner, 0.45), "Verge lost the diagonal kerb distance.")
	_expect(streets.covers_plant(streets.to_global(Vector3(0.8, 0, 0)), 0.59), "Wide canopy crosses a second paving cell.")
	meadow.free()
	var homes := preload("res://world/tribe/village_shelters.gd").new()
	scene.add_child(homes)
	original.housing.homes[0]["id"] = "raised"
	homes.sync(original, {})
	_expect(homes.get_child(0).global_position.is_equal_approx(Vector3(-6, 100, 5)), "House floats above the street.")
	_expect(original.housing.homes[0].position[1] == 101.75, "House grounding changed the save.")
	homes.free()
	streets.free()

func _box(parent: Node3D, size: Vector3, position: Vector3) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	body.position = position

func _expect(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
