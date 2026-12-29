extends "res://tests/population_register_test.gd"
const Memory = preload("res://creatures/ai/wildlife_social_memory.gd")
const Colonies = preload("res://world/surface/wildlife_colony.gd")
const Adapter = preload("res://world/surface/radial_surface_adapter.gd")
const Factory = preload("res://world/surface/planet_surface_factory.gd")
class TerrainFixture:
	extends Node3D
	signal origin_changed(previous: Array, current: Array)
	var surface: RefCounted
	var origin: Array
var terrain: TerrainFixture
var colony_key: String
var solitary_key: String

func _terrain() -> void:
	terrain = TerrainFixture.new()
	terrain.surface = Factory.create(host.descriptor)
	var start: Dictionary = state.get_current_body_record().surface_context.spawn
	terrain.origin = Cube.cartesian(start, host.descriptor.radius)
	root.add_child(terrain)
	host.adapter = Adapter.new(terrain)

func _phenotype(record: Dictionary) -> String:
	var display: Dictionary = host.Wildlife.visual_design(host.Encoding.decode(record.blueprint),
		host.wild_rank(record),host.wild_origin(record))
	var model := preload("res://creatures/wildlife/species_appearance.gd").model(display)
	return JSON.stringify([model._wild_variant,model._lineage,model._mantle,model.appearance,model.body.spine])


func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://wildlife_colony.json"
	if "--colony-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Fresh process failed to load colonies")
		_bind()
		_terrain()
		colony_key = FileAccess.get_file_as_string("user://colony-key.txt")
		solitary_key = FileAccess.get_file_as_string("user://solitary-key.txt")
		_check_colony()
		_check_solitary()
		host.adapter.close()
		terrain.free()
		await _finish()
		return
	state.start_world_with_seed(15838, Cube.MODE)
	saves._pending_player_state = {"surface_address": state.get_current_body_record().surface_context.spawn.duplicate(true), "surface_forward": [0.0, 0.0, 1.0], "surface_velocity": [0.0, 0.0, 0.0], "surface_pitch": -0.18, "health": 100.0, "hunger": 100.0, "thirst": 100.0}
	_bind()
	_terrain()
	var start: Dictionary = state.get_current_body_record().surface_context.spawn
	_check_density()
	var nearby: Dictionary = Model.Cells.nearby(host.descriptor, start)
	host.storage.pin(nearby.keys())
	var discarded := false
	for cell: Dictionary in nearby.values():
		host._generate(cell, true)
		var region: Dictionary = host.storage.region(cell.id)
		if host._resident != null:
			_expect(not region.generated, "An incomplete worker result leaked into the region")
			if not discarded:
				while host._resident != null:
					host._receive_resident({})
					await process_frame
				_expect(not region.generated and region.objects.is_empty(), "Retired cell received a late family")
				discarded = true
				host._generate(cell, true)
			var plan = host._resident
			while host._resident != null:
				host._receive_resident(nearby)
				await process_frame
			var expected = host.Encoding.encode(host.Species.create_species(plan.seed_value, Vector2i.ZERO, plan.role))
			_expect(region.generated and plan.blueprint == expected, "Detached generation changed the frozen species")
		if region.has("colony") and region.colony.members.size() >= 3:
			colony_key = cell.id
		if not Colonies.nest_site(cell, int(host.descriptor.seed)) and not region.objects.is_empty():
			solitary_key = cell.id
			host._generate(cell)
			_check_solitary()
		if not solitary_key.is_empty() and not colony_key.is_empty(): break
	_expect(not solitary_key.is_empty(), "No ordinary animal occupied a clearing")
	_expect(not colony_key.is_empty(), "Real planet produced no populated nest")
	if not colony_key.is_empty():
		var region: Dictionary = host.storage.region(colony_key)
		var first: Dictionary = host.storage.record(region.colony.members[0])
		# A legacy upgrade must preserve the original resident exactly except
		# for its additive colony membership, even if its encounter is wounded.
		var saved: Dictionary = first.duplicate(true)
		var ids: Array = region.colony.members.duplicate()
		var original_blueprint: Dictionary = first.blueprint.duplicate(true)
		region.erase("colony")
		first.erase("colony_id")
		Colonies.ensure(host, region, first)
		_expect(first == saved and region.colony.members == ids, "Upgrade replaced resident data or duplicated family members")
		for id: String in ids:
			var resident: Dictionary = host.storage.record(id)
			_expect(resident.identity.species_id == first.identity.species_id and resident.blueprint == original_blueprint, "Nest residents have unrelated species/bodies")
		var moved: Dictionary = host.storage.record(ids[1])
		# Exercise the exact record borrowed by a live resident. It must
		# remain with this animal across region migration and a cold restart.
		var phenotype := _phenotype(moved)
		_expect(host.wild_origin(moved) == host.wild_origin(first), "Family does not share a birthplace")
		var memory := Memory.new()
		memory.remember(first.id, "groom")
		memory.remember(first.id, "vigil")
		memory.persist(host.needs(moved.id, "foraging", 84.0), moved.id)
		var far: Dictionary = host.adapter.offset(start, host.adapter.frame_at(start).x * 180.0)
		far.radius = host.descriptor.radius
		_expect(host.storage.move(moved, far), "Could not move a resident across regions")
		region.erase("colony")
		Colonies.ensure(host, region, first)
		_expect(host.storage.record(ids[1]).location == far and not region.objects.has(ids[1]), "Colony upgrade cloned or teleported a migrated resident")
		_expect(Colonies.living_members(host, region.colony) == ids.size(), "Unloaded/migrated member was omitted from nest count")
		var old_label: Dictionary = region.colony.duplicate()
		old_label.name = "Grazer"
		_expect(Colonies.display_name(host, old_label) == region.colony.name and Colonies.display_name(host, old_label) != "Grazer", "Old role text was not replaced by the frozen species name")
		moved.encounter = {"dead": true}
		_expect(Colonies.living_members(host, region.colony) == ids.size() - 1, "Dead member remained in nest count")
		moved.erase("encounter")
		var future: Dictionary = region.colony.duplicate(true)
		future.schema = 99
		_expect(not Colonies.problem(future, host.descriptor).is_empty(), "Future nest schema accepted")
		_expect(Model.validate_region(region, host.descriptor).is_empty(), "Production colony validation failed")
		var file := FileAccess.open("user://colony-key.txt", FileAccess.WRITE)
		file.store_string(colony_key)
		file.close()
		file = FileAccess.open("user://solitary-key.txt", FileAccess.WRITE)
		file.store_string(solitary_key)
		file.close()
		file = FileAccess.open("user://colony-phenotype.txt",FileAccess.WRITE)
		file.store_string(phenotype)
		file.close()
		_expect(saves.save_now(), "Colony snapshot failed: " + saves.last_error)
		_check_colony()
		var output: Array = []
		var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--colony-restart"], output, true)
		_expect(code == 0 and not str(output).contains("ERROR"), "Fresh-process colony check failed: " + str(output).right(1800))
	host.adapter.close()
	terrain.free()
	await _finish()

func _check_density() -> void:
	for face in 6:
		for seed_value in [1, 15838, 2147483647]:
			for block in 8:
				var families := 0
				var occupied := 0
				for corner in 4:
					var cell := {"face":face, "level":4, "x":2 * block + (corner & 1), "y":corner >> 1}
					var site := Colonies.site(cell, seed_value)
					if site != Colonies.Site.OPEN: occupied += 1
					if Colonies.nest_site(cell, seed_value): families += 1
					_expect(Colonies.nest_site(cell, seed_value) == (site == Colonies.Site.FAMILY), "Site and nest plans disagree")
				_expect(occupied == 1 and families <= 1, "A complete block needs three open cells and one range")


func _check_solitary() -> void:
	var region: Dictionary = host.storage.region(solitary_key, false)
	_expect(region.get("generated", false) and not region.has("colony") and region.get("objects", {}).size() == 1, "Maintenance or reload filled an intended clearing")
	for resident: Dictionary in region.get("objects", {}).values():
		_expect(not resident.has("colony_id") and not resident.blueprint.is_empty(), "Solitary resident lost its own body")


func _check_colony() -> void:
	var region: Dictionary = host.storage.region(colony_key)
	_expect(region.has("colony"), "Saved nest is missing")
	if not region.has("colony"): return
	var memory := Memory.new()
	var member: String = region.colony.members[1]
	var phenotype := FileAccess.get_file_as_string("user://colony-phenotype.txt")
	_expect(_phenotype(host.storage.record(member)) == phenotype, "Migration or reload changed the wild body")
	memory.restore(host.needs(member, "foraging", 30.0), member)
	_expect(memory.visits(region.colony.members[0]) == 2 and memory.last == "vigil", "Region move or restart lost individual playmates")
	_expect(not host.storage.record(region.colony.members[2]).get("foraging", {}).has("playmates"), "Unrelated resident inherited memory")
	_expect(region.colony.members.size() >= 3 and region.colony.members.size() <= Colonies.MAX_MEMBERS, "Population changed across save/reload")
	_expect(Colonies.living_members(host, region.colony) == region.colony.members.size(), "Restart omitted unloaded residents from nest count")
	for id: String in region.colony.members:
		var resident: Dictionary = host.storage.record(id)
		_expect(not resident.is_empty() and resident.colony_id == region.colony.id, "Nest membership missing after restart")

func _finish() -> void:
	if host != null: host.free()
	print(JSON.stringify({"test": "wildlife_colony", "passed": failures.is_empty(), "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
