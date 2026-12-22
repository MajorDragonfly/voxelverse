extends SceneTree

const Contract = preload("res://core/campaign/space_catalog_contract.gd")
const Model = preload("res://space/testflight/flight_model.gd")
const Atomic = preload("res://core/persistence/atomic_json.gd")
const FIXTURE := "user://space_campaign_restart.json"
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var saves := root.get_node("SaveGameService")
	var state := root.get_node("GameState")
	saves.autosave_enabled = false
	if "--space-campaign-reopen" in OS.get_cmdline_user_args():
		_reopen(saves, state)
		return
	var path: String = saves.create_slot("Space campaign A", 10435)
	_expect(not path.is_empty(), "Public new game did not create a slot.")
	var home: Dictionary = state.get_current_body_record()
	var species: String = state.campaign.data.player_species_id
	var object_id: String = state.campaign.data.player_object_id
	var contract: Dictionary = state.campaign.data.get(Contract.FIELD, {})
	_expect(Contract.validate(contract).is_empty(), "New game has no valid space catalog contract.")
	_expect(contract.universe_seed == "10435" and contract.home_body_id == home.id, "New game did not bind its universe to the real homeworld.")
	var model := Model.new(contract, home, home)
	_expect(model.systems.size() == 4 and model.worlds[0].campaign_body_id == home.id, "Campaign flight does not start at the real homeworld.")
	var fingerprint := _fingerprint(model)
	var target: Dictionary = model.systems[1].worlds[0]
	_expect(await saves.prepare_body_departure(null), "Campaign departure was not durably prepared.")
	_expect(await saves.prepare_body_target(int(target.campaign_system_seed), int(target.planet_index), int(target.seed)), "Generated destination was not accepted by the campaign travel contract.")
	var visited: Dictionary = state.get_current_body_record()
	visited["space_catalog_address"] = {"schema": 1, "catalog_system_id": target.catalog_system_id,
		"catalog_body_id": target.catalog_body_id}
	_expect(visited.id != home.id and visited.seed == target.seed, "Flight destination did not become the active campaign body.")
	_expect(state.campaign.data.player_species_id == species and state.campaign.data.player_object_id == object_id, "Landing replaced the player's species or creature identity.")
	_expect(saves.complete_body_arrival(), "Generated-world arrival was not committed.")
	var return_model := Model.new(contract, visited, home)
	var home_target := _destination_for_body(return_model, str(home.id))
	_expect(not home_target.is_empty(), "The flight chart on the generated world did not offer the homeworld.")
	_expect(await saves.prepare_body_departure(null), "Return departure was not prepared.")
	_expect(await saves.prepare_body_target(int(home_target.system_seed), int(home_target.planet_index), int(home_target.world_seed), str(home_target.body_id)), "Homeworld return was not accepted.")
	_expect(state.active_body_id == home.id and state.campaign.data.bodies.has(visited.id), "Return lost the homeworld or visited world.")
	_expect(saves.complete_body_arrival(), "Homeworld return was not committed.")
	_expect(saves.save_now(), "Returned campaign was not saved.")
	var expected := {"path": path, "universe_seed": contract.universe_seed, "fingerprint": fingerprint,
		"home_body_id": home.id, "visited_body_id": visited.id, "species_id": species, "object_id": object_id}
	_expect(Atomic.write(FIXTURE, expected, false) == OK, "Restart fixture could not be written.")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--space-campaign-reopen"])
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and "SPACE_CAMPAIGN_REOPEN_PASSED" in str(output), "Fresh process did not recover the same campaign universe: " + str(output))
	var second: String = saves.create_slot("Space campaign B", 20435)
	_expect(not second.is_empty(), "Second new game was not created.")
	var second_contract: Dictionary = state.campaign.data.get(Contract.FIELD, {})
	var second_model := Model.new(second_contract, state.get_current_body_record())
	_expect(second_contract.universe_seed != contract.universe_seed and _fingerprint(second_model) != fingerprint, "Another new game reused the first universe.")
	print("SPACE_CAMPAIGN_PASSED ", failures.is_empty(), " checks=", checks, " errors=", failures)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)


func _reopen(saves: Node, state: Node) -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(FIXTURE))
	saves.save_path = str(expected.path)
	if not saves.load_now():
		push_error("Fresh process could not load the campaign slot.")
		quit(1)
		return
	var contract: Dictionary = state.campaign.data.get(Contract.FIELD, {})
	var model := Model.new(contract, state.get_current_body_record())
	var ok: bool = contract.universe_seed == expected.universe_seed and _fingerprint(model) == expected.fingerprint
	ok = ok and state.active_body_id == expected.home_body_id and state.campaign.data.bodies.has(expected.visited_body_id)
	ok = ok and state.campaign.data.player_species_id == expected.species_id and state.campaign.data.player_object_id == expected.object_id
	print("SPACE_CAMPAIGN_REOPEN_PASSED" if ok else "SPACE_CAMPAIGN_REOPEN_FAILED")
	quit(0 if ok else 1)


func _fingerprint(model: RefCounted) -> String:
	var rows: Array[Dictionary] = []
	for system: Dictionary in model.systems:
		var worlds: Array[Dictionary] = []
		for world: Dictionary in system.worlds:
			worlds.append({"id": world.id, "seed": world.seed, "system_seed": world.campaign_system_seed})
		rows.append({"id": system.id, "seed": system.campaign_system_seed, "worlds": worlds})
	return JSON.stringify(rows).sha256_text()


func _destination_for_body(model: RefCounted, body_id: String) -> Dictionary:
	for system: Dictionary in model.systems:
		for index: int in system.worlds.size():
			var world: Dictionary = system.worlds[index]
			if world.campaign_body_id == body_id:
				return {"system_seed": world.campaign_system_seed, "planet_index": world.planet_index,
					"world_seed": world.seed, "body_id": body_id}
	return {}


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition: failures.append(message)
