extends "res://core/diagnostics/spherical_campaign_probe.gd"
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")

func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	var path: String = saves.create_slot("Kreaturen auf der Kugel", 15838, Cube.MODE)
	await _open(path)
	if not _expect_world(): await _finish(); return
	var scene: Node3D = tree.current_scene
	# Terrain readiness can precede the first animal by many rendered frames.
	# Software Forward+ may spend the entire headless budget compiling shaders.
	# Observe regular streaming, without spawning actors or advancing it by hand.
	var capture := "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var started := Time.get_ticks_msec()
	await _until(func() -> bool: return scene.population.animals.size() >= 2, 120000 if capture else 25000)
	print("SPHERE_WILDLIFE ", JSON.stringify({"actors": scene.population.animals.size(), "wait_ms": Time.get_ticks_msec() - started}))
	if scene.population.animals.is_empty():
		_expect(false, "No wildlife streamed before the camera check.")
		await _finish()
		return
	var player: CharacterBody3D = scene.player
	var scanner: Node = player.get_node("CreatureScanner")
	var progression: Node = tree.root.get_node("ProgressionService")
	var home_location: Dictionary = player.location()
	var home_heading: Vector3 = player.forward
	var rest: Basis = player.camera.basis
	var aimed: Node3D = await _aim_at_wildlife(scene)
	player.toggle_inspection_mode()
	_expect(aimed != null, "Shared radial camera could not aim at actual wildlife.")
	if aimed != null:
		var points: int = progression.discovery_points
		var survey: int = progression.get_behavior_wallet(0).earned.exploration
		for i in range(30): scanner._physics_process(0.1)
		_expect(scanner.known and progression.has_species_scan(aimed.species_seed), "Radial aimed scan did not finish.")
		for i in range(30): scanner._physics_process(0.1)
		_expect(progression.discovery_points == points + progression.SPECIES_DISCOVERY_POINTS, "Radial scan paid twice or lost its reward.")
		_expect(progression.get_behavior_wallet(0).earned.exploration == survey + 2, "Radial species scan must grant exploration exactly once.")
	player.toggle_inspection_mode()
	await _capture("creature-and-wildlife")
	# Home/editor acceptance keeps its original, known buildable site after
	# the scan's independent camera/range setup.
	# The scanner probe turns the lens directly to verify a mesh hit. Restore
	# its mount before the next scene uses the player's normal spring arm.
	player.camera.basis = rest
	player.place(home_location, home_heading)
	await tree.physics_frame
	await tree.physics_frame
	await _until(func() -> bool: return Space.ground_ready(self, player.global_position) and player.is_on_floor(), 10000)
	var home: Node = scene.get_node("Nest/HomeGroup")
	if not home.establish_home().get("ok", false):
		_expect(false, "Cannot establish radial home before editing.")
		await _finish()
		return
	await _until(func() -> bool: return home.actors.size() == 2, 10000)
	await preload("res://core/diagnostics/nest_chorus_review.gd").new().run(self,home,capture)
	var identity: String = state.campaign.data.id
	var original_home: Dictionary = state.get_current_body_record().home_group.duplicate(true)
	var away: Dictionary = scene.adapter.offset(home_location, scene.adapter.frame_at(home_location) * Vector3(12.0, 0, 0))
	away.height = scene.adapter.sample(away).height + 0.1
	player.place(away, home_heading)
	await _until(func() -> bool: return player.is_on_floor() and Space.ground_ready(self, player.global_position), 10000)
	player.current_health = player.maximum_health * 0.73
	player.current_hunger = player.maximum_hunger * 0.56
	player.current_thirst = player.maximum_thirst * 0.68
	var needs: Dictionary = player.export_runtime_state()
	var location: Dictionary = player.location()
	var visual: Node = player.get_node("CreatureRuntimeVisual")
	var editor_path: String = visual.CREATURE_EDITOR_SCENE
	var key := InputEventKey.new()
	key.keycode = KEY_F2
	key.pressed = true
	visual._unhandled_input(key)
	_expect(flow.nest_studio == null and tree.current_scene == scene, "F2 opened away from home.")
	player.place(home_location, home_heading)
	await _until(func() -> bool: return player.is_on_floor() and Space.ground_ready(self, player.global_position), 10000)
	location = player.location()
	needs = player.export_runtime_state()
	var residents: Dictionary = scene.population.animals.duplicate()
	visual._unhandled_input(key)
	await tree.process_frame
	var editor: Node = flow.nest_studio
	if editor == null:
		_expect(false, "Home studio missing")
		await _finish()
		return
	_expect(editor.scene_file_path == editor_path, "F2 did not open the normal creature editor.")
	await _capture("normal-creature-editor")
	var design_id: String = editor.blueprint.design_id
	editor._creature_name_edit.text = "Kugelheimat erhalten"
	editor._creature_name_edit.text_changed.emit("Kugelheimat erhalten")
	editor._change_color(Color("844026"), "base_color")
	editor._play_test_placeholder()
	await _until(func() -> bool: return flow.nest_studio == null, 5000)
	_expect(scene == tree.current_scene and scene.population.animals == residents, "Nest edit rebuilt wildlife.")
	var shot := scene.get_node_or_null("ChapterShot")
	_expect(shot != null, "Missing hatching after redesign")
	if shot != null:
		shot.set_process(false)
		shot._elapsed = 0.6
		shot._pose(0.6 / 3.4)
		_expect(not visual.visible and tree.paused, "Hatch did not cover the changed creature")
		await _capture("shell")
		shot._elapsed = 1.41
		shot._pose(1.41 / 3.4)
		_expect(visual.visible, "Hatch did not reveal the creature")
		await _capture("hatch")
		shot.finish()
	await tree.process_frame
	if not _expect_world(): await _finish(); return
	scene = tree.current_scene
	player = scene.player
	_expect(state.campaign.data.id == identity and Blueprint.load_best_available().design_id == design_id and Blueprint.load_best_available().name == "Kugelheimat erhalten", "Editor switched campaign or lost the revised design.")
	_expect(state.get_current_body_record().home_group.id == original_home.id and Home.distance(state.get_current_body_record().home_group.anchor, original_home.anchor) < 0.005, "Editor moved home or replaced companions.")
	var returned: Dictionary = Space.encode(self, player.global_position)
	_expect(Home.distance(returned, _radius(location)) < 1.5, "Editor returned player to a different place: " + JSON.stringify({"before": _radius(location), "after": returned, "saved": saves._last_player_state.get("surface_address")}))
	var restored: Dictionary = player.export_runtime_state()
	for ratio_name: String in ["health_ratio", "hunger_ratio", "thirst_ratio"]:
		_expect(absf(restored[ratio_name] - needs[ratio_name]) < 0.015, "Editor changed " + ratio_name + ": " + str([needs[ratio_name], restored[ratio_name]]))
	# Recovery must not reset the local population. A legal handoff can
	# retire the physics wrapper, but must keep the same rendered body.
	var nearby: Dictionary = {}
	for id in scene.population.animals:
		var actor: Node3D = scene.population.animals[id]
		if actor.is_dead or actor.global_position.distance_to(player.global_position) >= 56.0: continue
		nearby[id] = {"actor": actor, "visual": actor._visual_root,
			"identity": actor.get_campaign_identity().duplicate(true),
			"blueprint": scene.population.records[id].blueprint.duplicate(true),
			"before_m": actor.global_position.distance_to(player.global_position)}
	player.respawn_delay = 0.15
	player.recovery.end_protection()
	player.receive_damage(100000.0)
	_expect(player.is_dead, "Local recovery never began")
	await _until(func() -> bool: return not player.is_dead, 15000)
	_expect(not player.is_dead and tree.current_scene == scene, "Local recovery lost the world")
	_expect(not nearby.is_empty(), "Local recovery probe captured no live residents")
	for id in nearby:
		var prior: Dictionary = nearby[id]
		var live: Node3D = scene.population.animals.get(id)
		var walk: Node3D = scene.population.distant.views.get(id)
		var live_ok := is_instance_valid(live) and not live.is_queued_for_deletion()
		var walk_ok := is_instance_valid(walk) and not walk.is_queued_for_deletion()
		var record: Dictionary = scene.population.storage.record(id)
		var body_kept: bool = is_instance_valid(prior.visual) and (
			(live_ok and live._visual_root == prior.visual) or
			(walk_ok and walk.visual == prior.visual))
		var identity_kept: bool = not record.is_empty() and record.get("identity", {}) == prior.identity and record.get("blueprint") == prior.blueprint
		if live_ok: identity_kept = identity_kept and live.get_campaign_identity() == prior.identity
		_expect(body_kept and identity_kept and (live_ok != walk_ok),
			"Local death replaced or duplicated a nearby individual: " + str({
				"id": id, "before_m": prior.before_m, "live": live_ok, "distant": walk_ok,
				"same_body": body_kept, "same_identity": identity_kept}))
	await _water(scene)
	_expect(saves.save_now(), "Radial creature/water state did not save: " + saves.last_error)
	flow.return_to_title()
	await tree.scene_changed
	await _finish()

func _aim_at_wildlife(scene: Node3D, candidates: Array = []) -> Node3D:
	# A live population can change while the ground settles. Try the current
	# view first. After each move, reacquire real actors in the loaded ring.
	# Explicit reward candidates belong to the expedition fixture and must
	# never be replaced with an unrelated species.
	var player: CharacterBody3D = scene.player
	var staged: Array = scene.population.animals.values() if candidates.is_empty() else candidates
	var aimed := _visible_subject(player, staged)
	if aimed != null: return aimed
	var moves := 0
	for animal in staged:
		if not is_instance_valid(animal) or animal.is_dead: continue
		for index in range(4):
			if not is_instance_valid(animal) or animal.is_dead or animal.is_queued_for_deletion(): break
			var location: Dictionary = Space.address(self, animal.global_position)
			var angle: float = index * TAU / 4.0
			var offset: Vector3 = scene.adapter.frame_at(location) * Vector3(cos(angle) * 6.0, 0, sin(angle) * 6.0)
			var place: Dictionary = scene.adapter.offset(location, offset)
			var ground: Dictionary = scene.adapter.sample(place)
			if ground.water: continue
			place.height = ground.height + 0.1
			player.place(place, -offset)
			moves += 1
			await tree.physics_frame
			await tree.physics_frame
			await _until(func() -> bool: return Space.ground_ready(self, player.global_position) and player.is_on_floor(), 10000)
			if player.is_on_floor() and Space.ground_ready(self, player.global_position):
				var live: Array = scene.population.animals.values() if candidates.is_empty() else candidates
				aimed = _visible_subject(player, live)
				if aimed != null: return aimed
			if moves >= 4 * (2 if candidates.is_empty() else candidates.size()): return null
	return null


func _visible_subject(player: CharacterBody3D, candidates: Array) -> Node3D:
	var scanner := player.get_node("CreatureScanner")
	for animal in candidates:
		if not is_instance_valid(animal) or animal.is_queued_for_deletion() or animal.is_dead: continue
		if player.global_position.distance_to(animal.global_position) > player.inspection_radius: continue
		var collision: CollisionShape3D = animal.get_node_or_null("CollisionShape3D")
		if collision == null: continue
		# The movement capsule can point through empty space on a long-legged
		# animal. The real scanner still proves visibility on the actual mesh.
		var bounds: AABB = scanner.silhouette.world_bounds(animal)
		if bounds.size == Vector3.ZERO: continue
		for focus: Vector3 in [bounds.get_center(), collision.global_position]:
			if player.camera.global_position.is_equal_approx(focus): continue
			player.camera.look_at(focus, player.up_direction)
			if player.get_scan_target() == animal: return animal
	return null


func _water(scene: Node3D) -> void:
	var surface: RefCounted = scene.terrain.surface
	var start: Dictionary = scene.player.location()
	var lake: Dictionary = {}
	for distance in [64.0, 128.0, 256.0, 512.0, 1024.0]:
		for index in range(16):
			var angle: float = index * TAU / 16.0
			var place: Dictionary = scene.adapter.offset(start, scene.adapter.frame_at(start) * Vector3(cos(angle) * distance, 0, sin(angle) * distance))
			var candidates: Dictionary = surface._feature(Cube.direction(place.face, place.u, place.v))
			if not candidates.is_empty(): lake = candidates; break
			for candidate: Dictionary in surface._lakes.values():
				if not candidate.is_empty(): lake = candidate; break
			if not lake.is_empty(): break
		if not lake.is_empty(): break
	_expect(not lake.is_empty(), "No versioned freshwater basin found.")
	if lake.is_empty(): return
	var address: Dictionary = Cube.from_cartesian(surface.body.id, [lake.direction[0] * surface.body.radius, lake.direction[1] * surface.body.radius, lake.direction[2] * surface.body.radius], surface.body.radius)
	# The source head may have drained to a lower escape saddle. Place the
	# creature relative to the canonical surface used by mesh/view/audio.
	address.height = surface.water_level_precise(lake.direction) - 0.5
	scene.player.place(address)
	await _until(func() -> bool: return Space.ground_ready(self, scene.player.global_position), 25000)
	var water: Node = scene.get_node("Water")
	var point: Vector3 = scene.adapter.to_local(address)
	_expect(not water.freshwater_at(point).is_empty() and water.view_sample(point).depth > 0.4, "Freshwater and underwater view disagree on canonical depth.")
	var before: float = scene.player.maximum_thirst * 0.3
	scene.player.current_thirst = before
	scene.player._try_drink_water(point)
	_expect(scene.player.current_thirst > before, "Loaded reachable freshwater could not be drunk.")
	var sample: Dictionary = water.audio_sample(point)
	_expect(sample.water_present and absf((sample.water_point - point).dot(sample.up) - 0.5) < 0.005, "Radial audio uses another water surface.")
	await _capture("freshwater-on-sphere")

func _capture(name: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if not "--capture" in args or DisplayServer.get_name() == "headless": return
	var directory: String = args[args.find("--capture") + 1]
	DirAccess.make_dir_recursive_absolute(directory)
	await tree.process_frame
	await RenderingServer.frame_post_draw
	_expect(get_viewport().get_texture().get_image().save_png(directory.path_join(name + ".png")) == OK, "Screenshot could not be saved.")

func _radius(place: Dictionary) -> Dictionary:
	var result: Dictionary = place.duplicate(true)
	result.radius = Surface.DEFAULT_RADIUS
	return result

func _load_timeout_ms() -> int:
	# CPU-rendered cold shader compilation on CI can exceed the headless 50 s
	# budget (PR #142 failed once, then passed with the identical source tree).
	# Let SessionFlow's existing 180 s world-preparation deadline report failure.
	# This only changes graphical capture allowance, never production or headless.
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		return 190000
	return super._load_timeout_ms()

func _until(predicate: Callable, milliseconds: int) -> void:
	var started: int = Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < milliseconds: await tree.process_frame

func _finish() -> void:
	tree.paused = false
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("SPHERICAL_CREATURE_PASSED: real camera scan, one reward, normal editor return, original home and body-bound freshwater/view/audio.")
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)
