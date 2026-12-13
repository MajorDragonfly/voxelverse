extends SceneTree
## Exercise publication order using actual slot, history, regional root and cold reader.
const Storage = preload("res://world/surface/campaign_region_storage.gd")
const Snapshot = preload("res://world/surface/population_snapshot.gd")
const Store = preload("res://core/persistence/region_store.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const Model = preload("res://world/surface/campaign_population_state.gd")
const Surface = preload("res://core/campaign/surface_context.gd")
var problems: Array[String] = []
var acknowledged: Array[String] = []
var rejected: Array[String] = []
var saves: Node
var state: Node

func _initialize() -> void: call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition: problems.append(message)

func _run() -> void:
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	saves.session_managed = true
	saves.session_active = true
	saves.autosave_enabled = false
	state.set_process(false)
	var args := OS.get_cmdline_user_args()
	if "--cold-slot" in args:
		var ok: bool = saves.select_slot(args[-1])
		_expect(ok and saves.slot_name == "Second", "Fresh process lost latest slot.")
		if ok:
			var body: Dictionary = state.get_current_body_record()
			var reader := Store.new()
			_expect(reader.open(body.surface_population.storage), "Fresh process could not open regional root.")
			_expect(reader.get_value("i:watch").get("id") == "before", "Region snapshot followed a later live mutation.")
		await _finish()
		return
	_check_population_snapshot()
	var path: String = saves.create_slot("First", 15838)
	if path.is_empty():
		problems.append(saves.last_error)
		await _finish()
		return
	var body: Dictionary = state.get_current_body_record()
	var pool := Storage.new()
	pool.descriptor = Surface.descriptor(body)
	body.surface_population = {"schema": Model.PAGED_SCHEMA, "body_id": body.id, "storage": pool.store.manifest()}
	pool.store.put("i:watch", {"id": "before", "region": "local"})
	saves.game_saved.connect(func(_path: String): acknowledged.append(saves._read_save(path).slot_name))
	saves.save_failed.connect(func(problem: String): rejected.append(problem))
	saves.save_started.connect(func(_target: String):
		_expect(saves.stage_population_checkpoint(pool, body), "Did not detach a region batch."), CONNECT_ONE_SHOT)
	saves.slot_name = "Captured"
	_expect(saves.request_background_save(), "Worker could not start.")
	_expect(saves.background_save_pending() and acknowledged.is_empty(), "Save was acknowledged before publication.")
	_expect(not saves.request_background_save(), "Two writers overlapped.")
	pool.store.cache["i:watch"].id = "after"
	saves.slot_name = "Second"
	_expect(saves.save_now(), "Ordered synchronous save failed.")
	_expect(acknowledged == ["Captured", "Second"], "Synchronous order raced an older save.")
	_expect(pool.store.cache["i:watch"].id == "after" and pool.store.dirty.has("i:watch"), "Later live changes were discarded.")
	_expect(saves._read_save(path + ".bak").slot_name == "Captured", "Backup lost its predecessor.")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", get_script().resource_path, "--", "--cold-slot", path], output, true)
	_expect(code == 0 and str(output).contains("BACKGROUND_SAVE_PASSED") and not str(output).contains("SCRIPT ERROR"), "Restart failed: " + str(output))
	saves.slot_name = "Reload"
	_expect(saves.request_background_save(), "Pre-load capture failed.")
	saves.slot_name = "Uncommitted"
	_expect(saves.load_now() and saves.slot_name == "Reload", "Load did not wait for the pending snapshot.")
	saves.autosave_enabled = true
	saves.slot_name = "Timer"
	saves.schedule_autosave(0.1)
	var deadline := Time.get_ticks_msec() + 5000
	while acknowledged.back() != "Timer" and Time.get_ticks_msec() < deadline: await process_frame
	saves.autosave_enabled = false
	_expect(acknowledged.back() == "Timer" and saves.last_autosave_metrics.get("ok", false), "Timer failed to publish.")
	var history: Array = saves.History.paths(path)
	_expect(not history.is_empty() and saves._read_save(history[0]).slot_history.reason == "automatic", "Automatic history reason was lost.")
	var before := FileAccess.get_file_as_bytes(path)
	var backup := FileAccess.get_file_as_bytes(path + ".bak")
	var count := acknowledged.size()
	_expect(DirAccess.make_dir_absolute(path + ".tmp") == OK, "Could not create failure fixture.")
	_expect(saves.request_background_save(), "Write error not dispatched.")
	saves._finish_autosave()
	DirAccess.remove_absolute(path + ".tmp")
	_expect(rejected.size() == 1 and acknowledged.size() == count and FileAccess.get_file_as_bytes(path) == before and FileAccess.get_file_as_bytes(path + ".bak") == backup, "Failed write committed or acknowledged.")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"schema": 9999}))
	file.close()
	before = FileAccess.get_file_as_bytes(path)
	_expect(saves.request_background_save(), "Future slot check not dispatched.")
	saves._finish_autosave()
	_expect(saves._write_blocked and rejected.size() == 2 and acknowledged.size() == count and FileAccess.get_file_as_bytes(path) == before and FileAccess.get_file_as_bytes(path + ".bak") == backup, "Future version or its backup was changed.")
	await _finish()

func _check_population_snapshot() -> void:
	var record := {"identity": {"species_id": "shared"}, "blueprint": {"parts": [{"size": 1.0}]}, "health": 10}
	var other := record.duplicate(true)
	var future := {"extension": [9], "blueprint": 2}
	var region := {"objects": {"a": record, "b": other, "opaque": future}, "plants": {"p": {"growth": 0.1}}}
	var live := {"r:here": region, "i:a": {"region": "here", "id": "a"}}
	var codec := Snapshot.new()
	var original := live.duplicate(true)
	var first: Dictionary = codec.pack(live)
	var detached_region: Dictionary = Snapshot.unpack(first)["r:here"]
	Snapshot.remember_region(detached_region, {}, codec.previous_designs)
	var warm: Dictionary = codec.pack(live)
	_expect(warm.bodies.get("r:here", {}).size() == 2, "Unchanged complete designs were not reused.")
	record.blueprint.parts[0].size = 2.0
	other.health = 8
	region.plants.p.growth = 0.2
	var changed := live.duplicate(true)
	var second: Dictionary = codec.pack(live)
	var reused: Dictionary = second.bodies.get("r:here", {})
	_expect(not reused.has("a") and reused.has("b"), "Changed and unchanged designs used the same cached body.")
	record.blueprint.parts.append({"size": 3.0})
	future.extension.append(10)
	_expect(Snapshot.unpack(warm) == original, "A later live edit changed reused packed bodies.")
	_expect(Snapshot.unpack(first) == original, "Later edits changed a captured shape, plant or unknown field.")
	_expect(Snapshot.unpack(second) == changed, "Individuals sharing a species lost their differing shape or health.")
	_expect(Snapshot.unpack(codec.pack(live)) == live, "A nested change reused a stale body from the previous checkpoint.")


func _finish() -> void:
	for problem in problems: push_error(problem)
	if problems.is_empty(): print("BACKGROUND_SAVE_PASSED")
	await Shutdown.finish(self, 0 if problems.is_empty() else 1)
