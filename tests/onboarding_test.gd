extends SceneTree

const Progress = preload("res://core/onboarding_progress.gd")
const Atomic = preload("res://core/persistence/atomic_json.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var model := Progress.new()
	_expect(model.current_step().is_empty(), "Legacy/default progress unexpectedly starts a tutorial.")
	model.reset(true)
	_expect(not model.record("unknown") and not model.record("move", NAN) and not model.record("move", -1), "Invalid evidence completed a step.")
	model.record("move", 1.25)
	model.record("jump")
	model.record("look", 0.2)
	var restored := Progress.new()
	restored.import_state(Atomic.parse_dictionary(JSON.stringify(model.export_state())))
	_expect(is_equal_approx(restored.amount("move"), 1.25) and restored.done("jump") and restored.current_step() == "look", "Partial and out-of-order progress was not restored.")
	restored.record("look", 0.4)
	_expect(restored.current_step() == "move" and not restored.done("move"), "Partial walking was treated as completed.")
	restored.skip()
	var skipped: Dictionary = restored.export_state()
	_expect(not restored.record("inspect") and restored.export_state() == skipped, "Skipped tutorial accepted new evidence.")
	restored.reset(true)
	for step in Progress.STEPS:
		restored.record(step, 1000)
	_expect(restored.completed_count() == Progress.STEPS.size() and restored.current_step().is_empty(), "Finished tutorial is still active.")
	# Supported v1 migration keeps partial work, but never reopens completed help.
	restored.import_state({"schema": 1, "skipped": false, "progress": {"look": 0.25, "move": 4, "jump": 1, "inspect": 1}})
	_expect(restored.current_step() == "look" and restored.done("move") and not restored.done("eat"), "Partial v1 guide migration lost progress.")
	restored.import_state({"schema": 1, "skipped": false, "progress": {"look": 0.55, "move": 4, "jump": 1, "inspect": 1, "tribe": 1}})
	_expect(restored.current_step().is_empty() and not restored.done("tribe"), "Finished v1 guide restarted or imported unknown milestones.")
	_expect(restored.select_chapter("home") and restored.current_step() == "home", "Opt-in chapter selection did not enable expanded help.")
	var chosen := Progress.new()
	chosen.import_state(restored.export_state())
	_expect(chosen.current_step() == "home" and not chosen.select_chapter("invalid"), "Chapter selection did not round-trip.")
	chosen.record("eat")
	_expect(chosen.done("eat") and chosen.current_step() == "home", "Out-of-order action changed chosen chapter.")
	chosen.record("tribe")
	_expect(chosen.current_step().is_empty() and not chosen.done("drink"), "Tribal handoff did not end optional exercises honestly.")
	var future: Dictionary = {"schema": 99, "future_steps": ["preserve me"]}
	restored.import_state(future)
	restored.skip()
	_expect(not restored.supported() and not restored.record("jump") and restored.export_state() == future, "Future optional progress was modified.")
	restored.import_state({"schema": 1, "skipped": false, "progress": {"look": "invalid", "move": INF, "jump": -3}})
	_expect(restored.completed_count() == 0, "Malformed progress incorrectly completed tasks.")
	restored.import_state({"schema": 2.5, "skipped": false, "progress": {"jump": 1}})
	_expect(not restored.supported() and restored.export_state().schema == 2.5, "Fractional future version was downgraded.")
	restored.import_state({"schema": [], "progress": {}})
	_expect(restored.current_step().is_empty(), "Malformed optional version started an introduction.")
	var saves: Node = root.get_node("SaveGameService")
	saves.session_managed = true
	saves.autosave_enabled = false
	var original: String = saves.create_slot("Einführung", 15838, "legacy_plane_v9")
	_expect(saves.guidance.current_step() == "look", "New adventure did not enable the guide.")
	saves.guidance.record("look", 0.25)
	saves.guidance.record("move", 1.75)
	saves.guidance.record("jump")
	_expect(saves.save_now(), "Could not save partial tutorial progress.")
	var partial: Dictionary = saves.guidance.export_state()
	var original_bytes: String = FileAccess.get_file_as_string(original)
	saves.guidance.reset(true)
	_expect(saves.load_now() and saves.guidance.export_state() == partial, "Save/load did not resume partial tutorial progress.")
	saves.session_active = false
	var copied: String = saves.duplicate_slot(original)
	_expect(saves.select_slot(copied) and saves.guidance.export_state() == partial, "Copy lost tutorial progress.")
	saves.guidance.skip()
	_expect(saves.save_now(), "Could not save skipped introduction.")
	_expect(FileAccess.get_file_as_string(original) == original_bytes, "Skipping in a copy changed the original.")
	_expect(saves.load_now() and saves.guidance.current_step().is_empty(), "Skipped state reappeared after loading.")
	saves.session_active = false
	var history: Array = saves.list_slot_history(copied)
	var recovered: String = saves.restore_slot_copy(copied, history[0].source)
	_expect(saves.select_slot(recovered) and saves.guidance.export_state() == partial, "Recovery did not restore the selected tutorial state.")
	var legacy: Dictionary = Atomic.parse_dictionary(original_bytes)
	legacy.erase("onboarding")
	Atomic.write(original, legacy, false)
	_expect(saves.select_slot(original) and saves.guidance.current_step().is_empty(), "Old save was forced through the tutorial.")
	legacy.onboarding = future
	Atomic.write(original, legacy, false)
	_expect(saves.load_now() and saves.save_now(), "Future optional guide data blocked the campaign.")
	_expect(Atomic.parse_dictionary(FileAccess.get_file_as_string(original)).onboarding == Atomic.parse_dictionary(JSON.stringify(future)), "Saving discarded future guide data.")
	var next: String = saves.create_slot("Neues Abenteuer", 23757, "legacy_plane_v9")
	_expect(not next.is_empty() and saves.guidance.completed_count() == 0 and saves.guidance.current_step() == "look", "New adventure inherited old tutorial progress.")
	_check_expedition_model()
	_check_expedition_slots(saves, next)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("ONBOARDING_PASSED: partial progress, any order, skip, restart, save/load, independent copies, selected recovery, legacy and future guide data.")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _check_expedition_model() -> void:
	var guide := Progress.new()
	for version: int in [1, 2, 3]:
		guide.import_state({"schema": version, "progress": {"look": 0.25}})
		_expect(not guide.expedition_active() and guide.amount("look") == 0.25, "Ordinary save opted in or lost legacy progress")
	guide.begin_expedition()
	_expect(guide.expedition_step() == "design" and not guide.complete_expedition_step("gather"), "Invalid starting expedition objective")
	_expect(guide.complete_expedition_step("water") and not guide.complete_expedition_step("water") and not guide.complete_expedition_step("bogus"), "Visited place should count exactly once")
	guide.restart_creature()
	guide.begin_expedition()
	_expect(guide.expedition_done("water") and guide.expedition_step() == "design", "Help restart or repeated opt-in erased a visit")
	for step: String in Progress.EXPEDITION_STEPS:
		if step != "water":
			_expect(guide.expedition_step() == step and guide.complete_expedition_step(step), "Missing ordered expedition prompt: " + step)
	_expect(guide.expedition_step().is_empty() and guide.expedition_active() and guide.completed_count() == 0, "Finishing the route changed generic progress")
	var saved: Dictionary = guide.export_state()
	guide.reset(true)
	guide.begin_expedition()
	guide.complete_expedition_step("nest")
	guide.set_expedition_hints(false)
	guide.import_state(Atomic.parse_dictionary(JSON.stringify(guide.export_state())))
	_expect(not guide.expedition_guiding() and guide.tribal_step() == "tribe_camera" and guide.expedition_done("nest"),
		"Leaving the route must survive reloading without suppressing ordinary tribal help")
	guide.complete_expedition_step("tribe")
	_expect(not guide.expedition_guiding() and guide.unfinished_creature_stops() == ["design", "forest", "water", "develop", "home"],
		"Early handoff reopened disabled hints or marked missing creature goals as achieved")
	guide.set_expedition_hints(true)
	_expect(guide.expedition_guiding(), "Could not resume guided gathering")
	_expect(guide.expedition_step() == "gather" and guide.complete_expedition_step("gather"), "Early confirmed tribe lost the handoff")
	_expect(not guide.expedition_guiding() and guide.expedition_step().is_empty() and not guide.expedition_done("home")
		and guide.tribal_step() == "tribe_camera", "First delivery failed to return ordinary help or fabricated earlier work")
	for future: Dictionary in [{"schema": 5, "progress": {}, "unfamiliar": [8]}, {"schema": 4, "progress": {}, "expedition": {"schema": 2, "completed": ["alien"]}}]:
		guide.import_state(future)
		guide.begin_expedition()
		guide.restart_creature()
		_expect(not guide.expedition_active() and not guide.complete_expedition_step("nest") and guide.export_state() == future, "Unrecognized future guide changed")
	guide.import_state(Atomic.parse_dictionary(JSON.stringify(saved)))
	_expect(guide.expedition_done("gather") and guide.expedition_step().is_empty(), "Completed route did not survive JSON reload")

func _check_expedition_slots(saves: Node, ordinary: String) -> void:
	var ordinary_bytes: String = FileAccess.get_file_as_string(ordinary)
	var templates = preload("res://assembly/exchange/creature_start_templates.gd")
	var chosen: Dictionary = templates.packages()[0]
	var path: String = saves.create_slot("Geführte Runde", 42, "cube_sphere_m1_v1", chosen, true)
	_expect(not path.is_empty(), "Could not create expedition slot: " + saves.last_error)
	if path.is_empty(): return
	var first: Dictionary = saves._read_save(path)
	_expect(first.game_state.world_seed == Progress.EXPEDITION_SEED and first.onboarding.expedition.completed == ["design"], "First slot write lost fixed seed or selected design receipt")
	var start_design: Dictionary = Atomic.parse_dictionary(first.design_files[templates.Creature.SAVE_PATH])
	_expect(start_design.appearance.base_color == chosen.blueprint.appearance.base_color and first.game_state.campaign.design_refs[templates.Creature.SAVE_PATH].design_id == start_design.design_id, "Selected starting design not present in the campaign snapshot")
	_expect(saves.guidance.complete_expedition_step("nest") and saves.save_now(), "Could not persist nest visit")
	saves.guidance.reset(true)
	_expect(saves.load_now() and saves.guidance.expedition_step() == "forest", "Resuming did not restore expedition objectives")
	var committed: String = FileAccess.get_file_as_string(path)
	var previous: Dictionary = saves.guidance.export_state()
	saves.save_started.connect(func(_target: String): saves._write_blocked = true, CONNECT_ONE_SHOT)
	var failed: String = saves.create_slot("Failed guided start", 0, "cube_sphere_m1_v1", {}, true)
	_expect(failed.is_empty() and not saves.session_active and saves.guidance.export_state() == previous, "Rejected slot creation left a new active expedition")
	_expect(FileAccess.get_file_as_string(ordinary) == ordinary_bytes and FileAccess.get_file_as_string(path) == committed, "Starting another expedition changed an existing slot")
