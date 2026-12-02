extends SceneTree
## Calls the actual frozen Field1/schema7 SaveGameService; no copied reader logic.
var failures: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)

func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = args[args.find("--protected-primary") + 1]
	var saves: Node = root.get_node("SaveGameService")
	var state: Node = root.get_node("GameState")
	state.set_process(false)
	saves.autosave_enabled = false
	saves.session_managed = false
	saves._loaded_once = true
	var primary_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var backup_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path + ".bak")
	var primary: Dictionary = saves._read_save(path)
	var backup: Dictionary = saves._read_save(path + ".bak")
	_expect(preload("res://world/tribe/tribe_state.gd").SCHEMA == 7 and preload("res://world/tribe/cultivated_field.gd").SCHEMA == 1, "Probe did not run the actual old Field1/schema7 reader")
	var backup_problem: String = saves._validate_save(backup)
	var backup_unsupported: bool = saves._has_unsupported_contract(backup)
	print("CULTIVATED_FIELD_OLD_BACKUP_DIAGNOSTIC ", JSON.stringify({"validation_problem": backup_problem, "unsupported": backup_unsupported, "top_sections": backup.keys()}))
	var campaign: Dictionary = backup.get("game_state", {}).get("campaign", {})
	for body: Dictionary in campaign.get("bodies", {}).values():
		var population: Dictionary = body.get("surface_population", {})
		var region_root: String = str(population.get("storage", {}).get("root", ""))
		var blob: String = "user://regions/blobs/" + region_root.left(2) + "/" + region_root + ".json"
		var tribe: Dictionary = body.get("tribe", {})
		print("CULTIVATED_FIELD_OLD_BODY_DIAGNOSTIC ", JSON.stringify({"body_id": body.get("id"), "tribe_schema": tribe.get("schema"), "has_field": tribe.has("cultivated_field"), "orders": tribe.get("members", []).map(func(member: Dictionary) -> Array: return [member.get("order"), member.get("paused_order")]), "body_problem": preload("res://core/persistence/save_participants.gd").validate_body(body, campaign, backup.get("progression", {}).get("tribal", {})), "population_schema": population.get("schema"), "storage_root": region_root, "root_blob_path": ProjectSettings.globalize_path(blob), "root_blob_exists": FileAccess.file_exists(blob)}))
	_expect(backup_problem.is_empty() and not backup_unsupported, "Actual pre-plow backup is not compatible with the old reader")
	var field2_found: bool = false
	for body: Dictionary in primary.get("game_state", {}).get("campaign", {}).get("bodies", {}).values():
		if body.get("tribe", {}).get("cultivated_field", {}).get("schema") == 2: field2_found = true
	_expect(field2_found, "Retained actual primary does not contain Field2")
	_expect(saves._has_unsupported_contract(primary), "Actual cultivated primary was not identified as newer")
	var state_before: String = JSON.stringify(state.export_state(), "", true, true)
	var loaded: Dictionary = {"count": 0}
	saves.game_loaded.connect(func(_path: String) -> void: loaded.count += 1)
	saves.save_path = path
	_expect(not saves.load_now(), "Old reader silently loaded a fallback behind the field primary")
	_expect(saves._write_blocked and loaded.count == 0 and JSON.stringify(state.export_state(), "", true, true) == state_before, "Old reader imported backup state or failed to block writes")
	_expect(not saves.save_now(), "Old reader overwrote the newer cultivated primary")
	_expect(FileAccess.get_file_as_bytes(path) == primary_bytes and FileAccess.get_file_as_bytes(path + ".bak") == backup_bytes, "Old reader changed primary or compatible backup bytes")
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("FIELD2_ACTUAL_FIELD1_READER_PASSED")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
