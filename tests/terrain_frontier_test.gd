extends SceneTree

const Cube = preload("res://world/space/cube_sphere.gd")
const Profile = preload("res://world/space/celestial_body_profile.gd")
const Terrain = preload("res://world/surface/surface_terrain.gd")
const Adapter = preload("res://world/surface/radial_surface_adapter.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const DELTA: float = 1.0 / 60.0

class FixtureWorld extends Node3D:
	var world_initialized: bool = false

var failures: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	var world := FixtureWorld.new()
	root.add_child(world)
	current_scene = world
	var body: Dictionary = Profile.create("frontier", "planet", 15838, 6371000.0)
	body.terrain_revision = 4
	body.surface_generation = "living_planet_v2"
	var terrain := Terrain.new()
	world.add_child(terrain)
	terrain.configure(body)
	terrain.set_process(false)
	var adapter := Adapter.new(terrain)
	world.set_meta("campaign_surface", adapter)
	var edge: Dictionary = Cube.address(body.id, 0, 3.0 / 32768.0, -0.8799959)
	edge.height = terrain.surface.sample(edge).height + 0.08
	var center: Array = Cube.cartesian(edge, body.radius)
	var up: Vector3 = adapter.up_at(edge)
	var east: Vector3 = Vector3.FORWARD.slide(up).normalized()
	var start: Array = Cube.global_position(-east * 0.04, center)
	var ahead: Array = Cube.global_position(east * 0.04, center)
	terrain.rebase(start)
	# Recreate the observed approach from the west. Move the collision neighbourhood
	# first, keeping this published mesh cover until we drive its next worker below.
	terrain.stream_at(Cube.vector(Cube.normalized(Cube.global_position(-east * 118.0, center))), true)
	terrain._requested_direction = up
	terrain._update_collisions(up)
	while not terrain._collision_pending.is_empty(): terrain._process(DELTA)
	var before: int = _owner(terrain, ahead).level
	_check(terrain.ground_ready(start) and not terrain.ground_ready(ahead) and before == 17, "Initial cover did not reproduce the fine-to-coarse frontier.")
	var player: CharacterBody3D = load("res://creatures/player/player.tscn").instantiate()
	player.set_script(load("res://creatures/player/spherical_campaign_player.gd"))
	player.terrain = terrain
	player.adapter = adapter
	player.initial_placement = true
	world.add_child(player)
	player.up_direction = up
	player.global_position = Vector3.ZERO
	# The captured cold worker produced 14.47 m of lookahead at normal player speed.
	terrain.last_worker_seconds = 2.25
	var discarded: int = terrain.discarded_jobs
	var first_generation: int = terrain._published_generation
	var turns: int = 0
	var deadline: int = Time.get_ticks_msec() + 25000
	while failures.is_empty() and not terrain.ground_ready(ahead) and Time.get_ticks_msec() < deadline:
		var angle: float = deg_to_rad(65.0) if turns % 2 == 0 else deg_to_rad(-65.0)
		var desired: Vector3 = east.rotated(up, angle) * player.move_speed
		var allowed: Vector3 = player._prepare_surface_movement(desired, DELTA)
		_check(allowed == Vector3.ZERO and player.waiting_for_terrain, "Walk was released before the destination had a physical owner.")
		_check((terrain.lookahead_direction - up).dot(desired) > 0.0, "Floor preparation erased the latest steering direction.")
		terrain._process(DELTA)
		_check(terrain.ground_ready(start), "The previous supporting floor disappeared during preparation.")
		_check(terrain.last_build_count <= 2 and terrain.active.size() <= 24 and terrain.peak_resident_meshes <= 1536, "Frontier repair exceeded the normal publication budgets.")
		turns += 1
		if terrain.discarded_jobs - discarded >= 3: break
		await process_frame
	var released: bool = terrain.ground_ready(ahead) and terrain._published_generation > first_generation
	_check(released, "Repeated steering discarded useful work before the new floor could publish.")
	if released:
		_check(player._prepare_surface_movement(east * player.move_speed, DELTA).dot(east) > 0.0, "Ready frontier did not release normal walking.")
		await physics_frame
		await physics_frame
		var owner: Dictionary = _owner(terrain, ahead)
		var local: Vector3 = Cube.local_position(ahead, terrain.origin)
		var query := PhysicsRayQueryParameters3D.create(local + up * 2.0, local - up * 2.0, 1)
		query.exclude = [player.get_rid()]
		var hit: Dictionary = terrain.get_world_3d().direct_space_state.intersect_ray(query)
		_check(not hit.is_empty() and hit.collider == terrain.active.get(owner.id), "New frontier has no ray intersection with its actual active owner.")
	var result := {"passed": failures.is_empty(), "turns": turns, "discarded": terrain.discarded_jobs - discarded,
		"old_level": before, "new_level": _owner(terrain, ahead).level, "failures": failures}
	adapter.close()
	world.free()
	current_scene = null
	for failure in failures: push_error(failure)
	print("TERRAIN_FRONTIER ", JSON.stringify(result))
	await Shutdown.finish(self, 0 if failures.is_empty() else 1)

func _owner(terrain: Node3D, point: Array) -> Dictionary:
	var place: Dictionary = Cube.from_cartesian(terrain.surface.body.id, point, terrain.surface.body.radius)
	return terrain.layout.find_at(place.face, place.u, place.v, terrain.leaves)

func _check(condition: bool, message: String) -> void:
	if not condition and message not in failures: failures.append(message)
