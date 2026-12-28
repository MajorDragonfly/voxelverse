extends "res://tests/wildlife_colony_test.gd"
## Real population cells, a migration across pages and a fresh engine process.
const NOTE := "user://herd-restart.json"

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://herd-save.json"
	if "--herd-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Could not reload herd pages")
		_bind()
		_verify_trip(preload("res://core/persistence/atomic_json.gd").parse_dictionary(FileAccess.get_file_as_string(NOTE)))
		await _finish()
		return
	# Species rolls include the body ID. The terrain seed alone can leave
	# all three family sites settled in a new, randomly named campaign.
	state.campaign.reset("herd-route-save")
	state.campaign.data.surface_policy = Cube.MODE
	state.initialize_world_seed(15838, true)
	state.campaign.ensure_space_catalog(state.system_seed, state.active_body_id)
	saves._pending_player_state = {"surface_address": state.get_current_body_record().surface_context.spawn.duplicate(true), "surface_forward": [0.0, 0.0, 1.0], "surface_velocity": [0.0, 0.0, 0.0], "surface_pitch": -0.18, "health": 100.0, "hunger": 100.0, "thirst": 100.0}
	_bind()
	terrain = TerrainFixture.new()
	terrain.surface = Factory.create(host.descriptor)
	var start: Dictionary = state.get_current_body_record().surface_context.spawn
	terrain.origin = Cube.cartesian(start, host.descriptor.radius)
	root.add_child(terrain)
	host.adapter = Adapter.new(terrain)
	var nearby: Dictionary = Model.Cells.nearby(host.descriptor, start)
	host.storage.pin(nearby.keys())
	var camp := ""
	var nest := ""
	for cell: Dictionary in nearby.values():
		if not Colonies.nest_site(cell, int(host.descriptor.seed)): continue
		host._generate(cell)
		var page: Dictionary = host.storage.region(cell.id)
		if not page.has("colony") or page.colony.members.size() < 2: continue
		if page.colony.get("wandering", false): camp = cell.id
		else: nest = cell.id
		if not camp.is_empty() and not nest.is_empty(): break
	_expect(not camp.is_empty(), "No wandering herd generated for " + host.descriptor.id)
	_expect(not nest.is_empty(), "No fixed nest generated for " + host.descriptor.id)
	if not camp.is_empty() and not nest.is_empty():
		_save_trip(camp, nest, start)
	host.adapter.close()
	terrain.free()
	await _finish()

func _save_trip(camp: String, nest: String, start: Dictionary) -> void:
	var page: Dictionary = host.storage.region(camp)
	var ids: Array = page.colony.members.duplicate()
	var first: Dictionary = host.storage.record(ids[0])
	var far: Dictionary = host.adapter.offset(start, host.adapter.frame_at(start).x * 180.0)
	far.radius = host.descriptor.radius
	var route := {"schema":1,"leg":7,"kind":"rest","target":far,"settled":false,"left":12.5}
	for id: String in ids:
		var record: Dictionary = host.storage.record(id)
		_expect(record.has("herd_route") and record.colony_id == page.colony.id, "Family member did not inherit herd status")
		record.herd_route = route.duplicate(true)
	_expect(Model.validate_region(page, host.descriptor).is_empty(), "Valid destination rejected")
	first.herd_route.target.body_id = "foreign"
	_expect(not Model.validate_region(page, host.descriptor).is_empty(), "Foreign destination accepted")
	first.herd_route = route.duplicate(true)
	first.herd_route.schema = 99
	_expect(not Model.validate_region(page, host.descriptor).is_empty(), "Future itinerary accepted")
	first.herd_route = route.duplicate(true)
	_expect(host.storage.move(first, far) and not page.objects.has(first.id), "Resident did not migrate")
	var note := {"ids":ids, "route":route, "camp":camp, "nest":nest}
	var handle := FileAccess.open(NOTE, FileAccess.WRITE)
	handle.store_string(JSON.stringify(note, "", true, true))
	handle.close()
	_expect(saves.save_now(), "Herd snapshot failed " + saves.last_error)
	_verify_trip(note)
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--herd-restart"], output, true)
	_expect(code == 0 and not str(output).contains("ERROR"), "Fresh-process check failed " + str(output).right(1200))

func _verify_trip(note: Dictionary) -> void:
	var page: Dictionary = host.storage.region(note.camp)
	var fixed: Dictionary = host.storage.region(note.nest)
	_expect(page.colony.get("wandering", false) and page.colony.members == note.ids, "Family replaced on load")
	_expect(not fixed.colony.get("wandering", false), "Nest became a herd")
	for id: String in fixed.colony.members:
		_expect(not host.storage.record(id).has("herd_route"), "Nest resident migrated")
	for id: String in note.ids:
		var record: Dictionary = host.storage.record(id)
		_expect(record.get("herd_route") == note.route and record.colony_id == page.colony.id, "Route lost after page migration")
	_expect(not page.objects.has(note.ids[0]) and host.storage.record(note.ids[0]).location == note.route.target, "Animal teleported or duplicated")

func _finish() -> void:
	if host != null: host.free()
	print(JSON.stringify({"test": "herd_route_save", "passed": failures.is_empty(), "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
