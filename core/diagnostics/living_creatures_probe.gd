extends "res://core/diagnostics/spherical_campaign_probe.gd"
const Space = preload("res://world/surface/gameplay_space.gd")

func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	# Two dry family sites inside arrival clearance stay settled for every
	# campaign ID. A more distant grazer can instead become a roaming herd.
	var path: String = saves.create_slot("Lebendige Kreaturen", 23757, Cube.MODE)
	_stage("living_creatures_open")
	await _open(path)
	if not _expect_world(): await _finish(); return
	var scene: Node3D = tree.current_scene
	var population: Node = scene.population
	var health: float = scene.player.current_health
	_expect(scene.player.wildlife_protected(), "Arrival left the player open to an immediate attack")
	scene.player.receive_wildlife_bite(15.0, null)
	_expect(scene.player.current_health == health, "Arrival bite reduced health")
	_expect(population._arrival_zone(scene.player.location()), "Arrival exclusion misses the actual start")
	scene.player.recovery.end_protection()
	_expect(not scene.player.wildlife_protected(), "Voluntary combat retained arrival immunity")
	scene.player.recovery.begin_arrival()
	await _until(func() -> bool: return population.nests.size() >= 2, 25000)
	_expect(population.nests.size() >= 2, "Public spherical campaign did not stream multiple nests")
	var members: Dictionary = {}
	await _until(func() -> bool:
		members.clear()
		for actor: Node3D in population.animals.values():
			if not actor.colony_id.is_empty(): members[actor.colony_id] = int(members.get(actor.colony_id, 0)) + 1
		return members.values().any(func(count: int) -> bool: return count >= 3), 25000)
	_expect(members.values().any(func(count: int) -> bool: return count >= 3), "No nest had three physical residents: " + str(members))
	print("LIVING_CREATURES_RESIDENTS ", JSON.stringify({"members":members, "animals":population.animals.size(),
		"plants":population.plants.size(), "nests":population.nests.size(), "peak_attempts":population.peak_spawn_attempts}))
	_stage("living_creatures_colonies")
	_expect(population.animals.size() <= population.MAX_ANIMALS and population.nests.size() <= population.MAX_NESTS, "Family generation exceeded live simulation budgets")
	_expect(population.peak_spawn_attempts <= population.MAX_SPAWN_ATTEMPTS, "Population exceeded the bounded spawn-attempt budget")
	for record: Dictionary in population.records.values():
		if not record.has("catalog_species_id") and population._arrival_zone(record.home):
			_expect(record.role != "predator", "New hostile family appeared inside arrival clearance")
			_expect(not record.has("herd_route"), "A new arrival nest became a wandering herd")
	await _until(func() -> bool: return population.distant.views.size() >= 4, 12000)
	_expect(not population.distant.views.is_empty(), "No distant residents to inspect")
	for id: String in population.distant.views:
		var view: Node3D = population.distant.views[id]
		_expect(not population.animals.has(id) and not view.is_in_group(&"wildlife") and not view is CollisionObject3D, "Visual animal duplicated an actor or a scan target")
		var skin := view.get_node_or_null("SpeciesVisual/ModularWildlifeCreature/BodyV4/SculptedSkin") as MeshInstance3D
		_expect(skin != null and skin.mesh != null and skin.is_visible_in_tree(), "Missing distant sculpted body")
		_expect(view.find_children("*", "CollisionObject3D", true, false).is_empty(), "Distant body has gameplay collision")
	_check_distant_gait(population)
	var resting := _poses(population)
	_expect(population.distant.views.size() <= population.distant.MAX_VIEWS, "Distant herd budget exceeded")
	var paused_counts: Array = [population.animals.keys(), population.plants.keys(), population.nests.keys(), population._generation_cursor]
	flow.toggle_pause()
	for frame in range(20): await tree.process_frame
	_expect(_poses(population) == resting, "Distant translation or gait changed while paused")
	_expect(paused_counts == [population.animals.keys(), population.plants.keys(), population.nests.keys(), population._generation_cursor], "Paused population generated or published objects")
	flow.toggle_pause()
	for nest: Node3D in population.nests.values():
		_expect(not nest.is_in_group(&"player_nest") and not nest.has_node("HomeGroup"), "Wild nest claimed player respawn/group ownership")
		_expect(nest.global_basis.y.dot(Space.up(self, nest.global_position)) > 0.99, "Nest is not aligned to the spherical surface")
		var ground: Dictionary = Space.floor_hit(scene.player, nest.global_position)
		if not ground.is_empty(): _expect(nest.global_position.distance_to(ground.position) < 0.12, "Wild nest is floating above the ground")
	var counts: Dictionary = {}
	for nest: Node3D in population.nests.values(): counts[nest.colony.id] = nest.colony.members.duplicate()
	_expect(saves.save_now(), "Real populated world could not save: " + saves.last_error)
	# Origin changes are presentation changes, never canonical nest relocation.
	var before: Dictionary = {}
	for id: String in population.nests: before[id] = Space.encode(self, population.nests[id].global_position)
	var offsets := {}
	for id: String in population.distant.views:
		var resident: Node3D = population.distant.views[id]
		offsets[id] = resident.global_position - resident.home
	var origin: Array = scene.terrain.origin.duplicate()
	scene.terrain.rebase([origin[0] + 32.0, origin[1] - 12.0, origin[2] + 24.0])
	for id: String in offsets:
		var resident: Node3D = population.distant.views[id]
		_expect((resident.global_position - resident.home).distance_to(offsets[id]) < 0.002, "Origin shift displaced distant route")
	for id: String in before:
		var after: Dictionary = Space.encode(self, population.nests[id].global_position)
		_expect(preload("res://world/home_group/home_group_state.gd").distance(before[id], after) < 0.02, "Origin shift moved a nest on the planet")
	flow.return_to_title()
	await tree.scene_changed
	_stage("living_creatures_reload")
	await _open(path)
	if _expect_world():
		population = tree.current_scene.population
		await _until(func() -> bool: return not population.nests.is_empty(), 20000)
		await _until(func() -> bool:
			members.clear()
			for actor: Node3D in population.animals.values():
				if not actor.colony_id.is_empty(): members[actor.colony_id] = int(members.get(actor.colony_id, 0)) + 1
			return members.values().any(func(count: int) -> bool: return count >= 3), 25000)
		_expect(members.values().any(func(count: int) -> bool: return count >= 3), "Reload did not restore three physical nest residents: " + str(members))
		print("LIVING_CREATURES_RELOADED_RESIDENTS ", JSON.stringify(members))
		for nest: Node3D in population.nests.values():
			if counts.has(nest.colony.id): _expect(counts[nest.colony.id] == nest.colony.members, "World reload changed nest identities")
		flow.return_to_title()
		await tree.scene_changed
	_stage("living_creatures_complete")
	await _finish()

func _poses(population: Node) -> Dictionary:
	var result := {}
	for id: String in population.distant.views:
		var resident: Node3D = population.distant.views[id]
		result[id] = [resident.global_transform, resident.model._motion_time]
	return result


func _check_distant_gait(population: Node) -> void:
	var camera := get_viewport().get_camera_3d()
	var initial := camera.global_transform
	var checked := 0
	var moving := 0
	for view: Node3D in population.distant.views.values():
		var marker := view.find_child("RuntimeFootContact", true, false) as Node3D
		if marker == null or camera.global_position.distance_to(view.global_position) < 24.0: continue
		var point := view.global_position
		var sole: Vector3 = view.model.to_local(marker.global_position)
		var up := Space.up(view, point)
		camera.look_at(point, up)
		var stride := 0.0
		for i in 24:
			population.distant.advance(population, 1.0 / 60.0)
			stride = maxf(stride, sole.distance_to(view.model.to_local(marker.global_position)))
		checked += 1
		if point.distance_to(view.global_position) > 0.04 and stride > 0.01: moving += 1
		if moving >= 2 or checked >= 6: break
	camera.global_transform = initial
	_expect(moving > 0, "Camera turn found no full-body movement with articulated footsteps")
	print("LIVING_DISTANT_GAIT ", JSON.stringify({"checked":checked, "moving":moving, "residents":population.distant.views.size()}))


func _until(predicate: Callable, milliseconds: int) -> void:
	var started: int = Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < milliseconds:
		await tree.process_frame

func _stage(label: String) -> void:
	print("LIVING_CREATURES_STAGE ", label, " elapsed_seconds=", Time.get_ticks_msec() / 1000.0)

func _finish() -> void:
	tree.paused = false
	print(JSON.stringify({"test": "living_creatures_world", "passed": failures.is_empty(), "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)
