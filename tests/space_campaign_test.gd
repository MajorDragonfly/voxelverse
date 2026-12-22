extends SceneTree

const Contract = preload("res://core/campaign/space_catalog_contract.gd")
const Model = preload("res://space/testflight/flight_model.gd")
const Atomic = preload("res://core/persistence/atomic_json.gd")
const FIXTURE := "user://space_campaign_restart.json"
const FLIGHT_SCENE := "res://space/testflight/test_flight.tscn"
const SPHERE_SCENE := "res://main/spherical_campaign.tscn"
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
	if "--space-campaign-input-landing" in OS.get_cmdline_user_args():
		await _input_landing(saves, state)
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
	_same_home_system(model, contract, home)
	var unmapped: Dictionary = home.duplicate(true)
	unmapped.id = "legacy-unmapped-body"
	unmapped.erase(Contract.ADDRESS_FIELD)
	var unmapped_model := Model.new(contract, unmapped, home)
	_expect(unmapped_model.campaign_problem == "unmapped_departure" and unmapped_model.systems.is_empty(), "Unmapped departure silently fell back to the homeworld chart.")
	var original_address: Variant = home.get(Contract.ADDRESS_FIELD)
	home.erase(Contract.ADDRESS_FIELD)
	_expect(not root.get_node("SessionFlow").campaign_flight_departure_problem().is_empty(), "Session flow did not expose the unmapped departure state.")
	home[Contract.ADDRESS_FIELD] = original_address
	var fingerprint := _fingerprint(model)
	var target: Dictionary = model.systems[1].worlds[0]
	_expect(await saves.prepare_body_departure(null), "Campaign departure was not durably prepared.")
	var transfer_before := JSON.stringify(saves._body_transfer)
	saves._write_blocked = true
	_expect(not root.get_node("SessionFlow").cancel_campaign_flight_to_title() and JSON.stringify(saves._body_transfer) == transfer_before,
		"Failed cancellation save consumed the retryable body-transfer checkpoint.")
	saves._write_blocked = false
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
	_expect(str(return_model.systems[return_model.home_sector].worlds[return_model.home_local].campaign_body_id) == str(home.id),
		"The campaign home shortcut did not point to the saved home body.")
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
	output.clear()
	args = PackedStringArray(["--headless", "--verbose", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--space-campaign-input-landing"])
	code = OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and "SPACE_CAMPAIGN_INPUT_LANDING_PASSED" in str(output) and "GDScriptFunctionState" not in str(output),
		"KEY_E campaign landing did not survive outbound and return scene removal without coroutine leaks: " + str(output))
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
	ok = ok and _future_catalog_guard(saves, state, str(expected.path), "schema", Contract.SCHEMA + 1)
	ok = ok and _future_catalog_guard(saves, state, str(expected.path), "catalog_version", "galaxy_catalog_v999")
	ok = ok and _future_address_guard(saves, state, str(expected.path))
	ok = ok and _older_catalog_uses_backup(saves, state, str(expected.path))
	print("SPACE_CAMPAIGN_REOPEN_PASSED" if ok else "SPACE_CAMPAIGN_REOPEN_FAILED")
	quit(0 if ok else 1)


func _input_landing(saves: Node, state: Node) -> void:
	var path: String = str(saves.create_slot("Input landing", 30435))
	var home_id := str(state.active_body_id)
	var species_id := str(state.campaign.data.player_species_id)
	var ok: bool = not path.is_empty() and bool(await saves.prepare_body_departure(null))
	if ok:
		ok = change_scene_to_file(FLIGHT_SCENE) == OK
	if ok:
		await scene_changed
		await process_frame
		var flight: Node = current_scene
		var transfer_before := JSON.stringify(saves._body_transfer)
		saves._write_blocked = true
		flight.hud.find_child("ReturnToTitle", true, false).pressed.emit()
		await process_frame
		ok = current_scene == flight and not flight._leaving and saves.session_active and JSON.stringify(saves._body_transfer) == transfer_before
		saves._write_blocked = false
		var target_system := 1 if flight.model.systems.size() > 1 else 0
		flight.model.sector = target_system
		flight.model.worlds = flight.model.systems[target_system].worlds
		flight.model.local = 0
		flight.model.target = 0
		flight.model.mode = "pad"
		flight.model.pos = flight.model.pad(0)
		_tap_input(KEY_E)
		ok = await _wait_for_campaign_world(saves)
	var visited_id := str(state.active_body_id)
	ok = ok and visited_id != home_id and str(state.campaign.data.player_species_id) == species_id
	if ok:
		ok = await saves.prepare_body_departure(null)
		if ok: ok = change_scene_to_file(FLIGHT_SCENE) == OK
	if ok:
		await scene_changed
		await process_frame
		var return_flight: Node = current_scene
		return_flight.hud.open_chart()
		ok = ok and return_flight.model.home_label() in return_flight.hud._tips[2].text
		return_flight.hud.resume.emit()
		await process_frame
		_tap_input(KEY_H)
		await process_frame
		ok = ok and return_flight.model.route_queued()
		ok = ok and return_flight.model._to_system == return_flight.model.home_sector
		ok = ok and return_flight.model._to_world == return_flight.model.home_local
		var found := false
		for system_index: int in return_flight.model.systems.size():
			for world_index: int in return_flight.model.systems[system_index].worlds.size():
				if str(return_flight.model.systems[system_index].worlds[world_index].campaign_body_id) != home_id: continue
				return_flight.model.sector = system_index
				return_flight.model.worlds = return_flight.model.systems[system_index].worlds
				return_flight.model.local = world_index
				return_flight.model.target = world_index
				return_flight.model.mode = "pad"
				return_flight.model.pos = return_flight.model.pad(world_index)
				found = true
				break
			if found: break
		ok = found
		if ok:
			_tap_input(KEY_E)
			ok = await _wait_for_campaign_world(saves)
	ok = ok and str(state.active_body_id) == home_id and state.campaign.data.bodies.has(visited_id)
	ok = ok and str(state.campaign.data.player_species_id) == species_id and saves._body_transfer.is_empty()
	print("SPACE_CAMPAIGN_INPUT_LANDING_PASSED" if ok else "SPACE_CAMPAIGN_INPUT_LANDING_FAILED")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if ok else 1)


func _tap_input(key: Key) -> void:
	var pressed := InputEventKey.new()
	pressed.physical_keycode = key
	pressed.keycode = key
	pressed.pressed = true
	Input.parse_input_event(pressed)
	Input.flush_buffered_events()
	var released := pressed.duplicate()
	released.pressed = false
	Input.parse_input_event(released)
	Input.flush_buffered_events()


func _wait_for_campaign_world(saves: Node) -> bool:
	for _frame in 7200:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == SPHERE_SCENE and not root.get_node("SessionFlow").loading and saves._body_transfer.is_empty():
			return true
	return false


func _same_home_system(model: RefCounted, contract: Dictionary, home: Dictionary) -> void:
	var sibling: Dictionary = home.duplicate(true)
	sibling.id = "campaign-home-sibling"
	sibling.name = "Sibling"
	var other: Dictionary = model.worlds[1]
	sibling.seed = int(other.seed)
	sibling[Contract.ADDRESS_FIELD] = {"schema": Contract.SCHEMA,
		"catalog_system_id": str(contract.home_catalog_system_id),
		"catalog_body_id": str(other.catalog_body_id)}
	var joined := Model.new(contract, sibling, home)
	var matching_systems := 0
	var ids: Dictionary = {}
	for system: Dictionary in joined.systems:
		if system.worlds.any(func(world: Dictionary) -> bool: return str(world.catalog_system_id) == str(contract.home_catalog_system_id)):
			matching_systems += 1
			_expect(int(system.campaign_system_seed) == int(contract.home_system_seed), "Home-system sibling changed the stable home seed.")
			for world: Dictionary in system.worlds:
				_expect(int(world.campaign_system_seed) == int(contract.home_system_seed), "Home-system world received a derived duplicate seed.")
				if not str(world.campaign_body_id).is_empty(): ids[str(world.campaign_body_id)] = int(ids.get(str(world.campaign_body_id), 0)) + 1
	_expect(matching_systems == 1, "Home system was registered more than once for two campaign bodies.")
	_expect(ids.get(str(home.id), 0) == 1 and ids.get(str(sibling.id), 0) == 1, "Home and sibling campaign bodies were not mapped exactly once.")
	_expect(str(joined.worlds[joined.local].campaign_body_id) == str(sibling.id) and joined.pos == joined.pad(joined.local),
		"Flight from a second home-system body started on the homeworld slot instead of the active body.")


func _future_catalog_guard(saves: Node, state: Node, path: String, field: String, value: Variant) -> bool:
	var current: Dictionary = saves._read_save(path)
	var future: Dictionary = current.duplicate(true)
	future.game_state.campaign[Contract.FIELD][field] = value
	var live_before := JSON.stringify(state.export_state())
	if Atomic.write(path + ".bak", current, false) != OK or Atomic.write(path, future, false) != OK: return false
	var primary_bytes := FileAccess.get_file_as_bytes(path)
	var backup_bytes := FileAccess.get_file_as_bytes(path + ".bak")
	var protected: bool = saves._has_unsupported_contract(future) and not saves.load_now(path) and not saves.save_now(path)
	protected = protected and FileAccess.get_file_as_bytes(path) == primary_bytes and FileAccess.get_file_as_bytes(path + ".bak") == backup_bytes
	protected = protected and JSON.stringify(state.export_state()) == live_before
	if Atomic.write(path, current, false) != OK: return false
	saves._write_blocked = false
	return protected and saves.load_now(path)


func _future_address_guard(saves: Node, state: Node, path: String) -> bool:
	var current: Dictionary = saves._read_save(path)
	var future: Dictionary = current.duplicate(true)
	var body: Dictionary = future.game_state.campaign.bodies[str(future.game_state.body_id)]
	body[Contract.ADDRESS_FIELD].schema = Contract.SCHEMA + 1
	var live_before := JSON.stringify(state.export_state())
	if Atomic.write(path + ".bak", current, false) != OK or Atomic.write(path, future, false) != OK: return false
	var primary_bytes := FileAccess.get_file_as_bytes(path)
	var backup_bytes := FileAccess.get_file_as_bytes(path + ".bak")
	var protected: bool = saves._has_unsupported_contract(future) and not saves.load_now(path) and not saves.save_now(path)
	protected = protected and FileAccess.get_file_as_bytes(path) == primary_bytes and FileAccess.get_file_as_bytes(path + ".bak") == backup_bytes
	protected = protected and JSON.stringify(state.export_state()) == live_before
	if Atomic.write(path, current, false) != OK: return false
	saves._write_blocked = false
	return protected and saves.load_now(path)


func _older_catalog_uses_backup(saves: Node, state: Node, path: String) -> bool:
	var current: Dictionary = saves._read_save(path)
	var older: Dictionary = current.duplicate(true)
	older.game_state.campaign[Contract.FIELD].schema = 0
	if saves._has_unsupported_contract(older): return false
	if Atomic.write(path + ".bak", current, false) != OK or Atomic.write(path, older, false) != OK: return false
	var recovered: bool = saves.load_now(path)
	recovered = recovered and Contract.validate(state.campaign.data.get(Contract.FIELD, {})).is_empty()
	if Atomic.write(path, current, false) != OK: return false
	return recovered and saves.load_now(path)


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
