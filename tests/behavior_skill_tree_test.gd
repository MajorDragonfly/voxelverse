extends SceneTree

const Event = preload("res://core/campaign/game_event.gd")
const Atomic = preload("res://core/persistence/atomic_json.gd")
const SAVE_PATH := "user://progression_ui_test.json"

class InputProbe extends Node:
	var actions: int = 0
	func _physics_process(_delta: float) -> void:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (Input.is_action_just_pressed("primary_action") or Input.is_action_just_pressed("jump")):
			actions += 1

var failures: Array[String] = []
var ui: CanvasLayer
var player: Node3D
var scene: Node3D
var progression: Node
var saves: Node
var state: Node
var probe: InputProbe


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# This historical GUI fixture asserts German wording. The separate
	# localization suites exercise DE/EN; never depend on the runner OS locale.
	_expect(root.get_node("LocaleManager").save_preference("de") == OK, "Cannot select the German GUI fixture locale.")
	root.size = Vector2i(1920, 1080)
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves.save_path = SAVE_PATH
	saves._loaded_once = true
	progression = root.get_node("ProgressionService")
	state = root.get_node("GameState")
	state.start_world_with_seed(15838)
	scene = Node3D.new()
	root.add_child(scene)
	current_scene = scene
	player = load("res://creatures/player/player.tscn").instantiate()
	player.position = Vector3(0, 100, 0)
	scene.add_child(player)
	probe = InputProbe.new()
	scene.add_child(probe)
	await _frames()
	ui = scene.find_child("PlayerProgression", true, false)
	_expect(ui != null, "Real player scene did not install progression UI.")
	if ui == null:
		_finish()
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var initial_mouse_mode: int = Input.mouse_mode
	await _key(KEY_K)
	_expect(ui.visible and paused, "K did not open and pause the game.")
	_expect(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Opening did not release the mouse.")
	_expect(ui._cards.values().filter(func(card: Dictionary) -> bool: return card["button"].is_visible_in_tree()).size() == 15, "Not all fifteen creature nodes are visible in the creature view.")
	_expect(ui._purchase.disabled, "Empty wallet permits a purchase.")
	# First opening must already fit: language/resize events must not be needed
	# to recover from the initial narrow-label layout seen in the player report.
	_expect(ui._panel.size.x <= 1180 and ui._panel.size.y <= 680, "Development book is not bounded on desktop.")
	_expect(root.get_visible_rect().encloses(ui._panel.get_global_rect()), "Book opened outside the viewport.")
	for card: Dictionary in ui._cards.values():
		if card.button.visible:
			_expect(card.button.size.y <= 110, "A skill card grew into a giant panel.")
			_expect(ui._scroll.get_global_rect().encloses(card.button.get_global_rect()), "Desktop skill overview requires scrolling.")
	_expect(ui._scroll.get_global_rect().encloses(ui._purchase.get_global_rect()), "Unlock action is not visible beside the skill overview.")
	await _screenshot("skilltree_empty.png")
	var time_before: float = state.campaign.data["elapsed_seconds"]
	var position_before := player.position
	await _key(KEY_W)
	await _key(KEY_Q)
	for key in [KEY_F2, KEY_F4, KEY_F7, KEY_F8, KEY_F10, KEY_P]:
		await _key(key)
	_expect(current_scene == scene and paused and ui.visible, "A world/editor/menu shortcut escaped the modal.")
	var display := root.get_node("DisplaySettings")
	_expect(not is_instance_valid(root.get_node("AudioManager")._panel), "F7 opened audio over the progression modal.")
	_expect(not display._menu_layer.visible, "F8 opened a second menu under the skilltree.")
	_expect(player.position == position_before and float(state.campaign.data["elapsed_seconds"]) == time_before, "Player or campaign advanced while paused.")
	_expect(probe.actions == 0, "Gameplay consumed UI input.")
	for index in range(3):
		_reward("friend_%d" % index)
		_reward("conflict_%d" % index, true)
	await _frames()
	await _screenshot("skilltree_available.png")
	var tracked := scene.find_child("NextTalent", true, false)
	var before_goal: Dictionary = progression.export_state()
	var route = preload("res://ui/instinct_route.gd")
	_expect(route.example("exploration", 5).contains("1 × neue Art + 1 × neues Nest"), "Discovery recommendation did not use both 2 and 3 point rewards")
	_expect(route.example("social", 4).contains("2 × helfen") and route.example("aggression", 4).contains("2 × Sieg"), "Suggested rewards do not cover the goal")
	await _click(ui._cards["creature.social.harmony"].button)
	await _click(ui._pin)
	_expect(ui.goal.get("next") == "creature.social.approach" and ui.goal.get("missing") == 1, "Goal counted only the end node, or used another wallet.")
	_expect(tracked.visible and tracked.text.contains("Offenheit") and ui._instincts.goal == ui.goal and ui._example.visible, "Pinned goal missing from HUD or map.")
	_expect(progression.export_state() == before_goal, "Pinning a goal spent points.")
	await _click(ui._previous_node)
	_expect(ui._selected == "creature.social.approach", "Path skipped the first unlearned step.")
	await _click(ui._cards["creature.social.harmony"].button)
	await _click(ui._pin)
	_expect(ui.goal.is_empty() and not tracked.visible, "Clearing a goal left a stale marker.")
	await _click(ui._pin)
	await _key(KEY_ESCAPE)
	await _key(KEY_K)
	_expect(ui.visible and ui._selected == "creature.social.approach", "Reopening did not select the next step.")
	await _click(ui._cards["creature.social.support"]["button"])
	_expect(ui._purchase.disabled and ui._requirements.text.contains("Offenheit"), "Missing prerequisite is not explained.")
	await _click(ui._cards["creature.social.approach"]["button"])
	var before: Dictionary = progression.export_state()
	saves.save_path = "user://missing_ui_directory/save.json"
	await _click(ui._purchase)
	_expect(progression.export_state() == before, "UI save failure consumed points or kept purchase.")
	_expect(ui.goal.get("next") == "creature.social.approach", "Failed save advanced the goal.")
	_expect(ui._message.text.contains("zurückgesetzt") and not ui._purchase.disabled, "Failed purchase cannot be understood or retried.")
	saves.save_path = SAVE_PATH
	await _click(ui._purchase)
	_expect(ui._message.text.contains("gespeichert"), "Successful mouse purchase did not confirm persisted success.")
	_expect(_wallet()["available"]["social"] == 7 and ui._purchase.disabled, "Purchase not reflected in wallet/button.")
	_expect(ui.goal.get("next") == "creature.social.duet" and ui.goal.get("cost") == 8 and ui.goal.get("missing") == 1, "Bought steps still counted against the total.")
	var checkpoint: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(SAVE_PATH))
	_expect(checkpoint.get("progression", {}).get("behavior", {}).get("purchased_nodes", {}).has("creature.social.approach"), "Displayed success is not in the saved snapshot.")
	# Keyboard selection and activation, using the same GUI event dispatch.
	ui._cards["creature.social.support"]["button"].grab_focus()
	await _key(KEY_ENTER)
	ui._purchase.grab_focus()
	await _key(KEY_ENTER)
	_expect(_wallet()["available"]["social"] == 4, "Keyboard purchase did not work.")
	_expect(ui.goal.get("missing") == 4, "Goal missed an off-path purchase.")
	await _click(ui._cards["creature.aggression.legacy"].button)
	await _click(ui._pin)
	for id in ["creature.aggression.hunter", "creature.aggression.endurance", "creature.aggression.legacy"]:
		await _click(ui._cards[id]["button"])
		await _click(ui._purchase)
	_expect(_wallet()["available"]["aggression"] == 0, "Aggression purchases affected wrong wallet or failed.")
	_expect(ui.goal.is_empty() and not tracked.visible, "Completed goal was not retired.")
	# Exercise the existing late-creature-purchase contract without a phase rewrite.
	state.current_phase = 1
	state.phase_changed.emit(1)
	await _click(ui._cards["creature.social.legacy"]["button"])
	await _click(ui._purchase)
	_expect(_wallet()["available"]["social"] == 0 and ui._phase_label.text.contains("Stamm"), "Late legacy purchase or phase refresh failed.")
	_expect(ui._effect.text.contains("dieser Phase"), "Late legacy timing is not explained.")
	# Return fixture to a serializable normal campaign phase; transitions are tested in M2A.
	state.current_phase = 0
	state.phase_changed.emit(0)
	_expect(saves.save_now(), "Could not save UI fixture.")
	progression.reset_for_new_game()
	_expect(ui._wallet_labels["social"].text.begins_with("0 Punkte"), "Reset did not refresh open view.")
	_expect(saves.load_now(), "Could not reload UI purchases.")
	_expect(ui._purchase.disabled and ui._purchase.text == "Freigeschaltet", "Reload did not refresh selected purchase.")
	await _journal_checks()
	await _capture_if_requested()
	await _key(KEY_ESCAPE)
	_expect(not paused and not ui.visible and Input.mouse_mode == initial_mouse_mode, "Escape did not restore gameplay/mouse: pause=%s visible=%s mouse=%s prior=%s." % [paused, ui.visible, Input.mouse_mode, ui._previous_mouse_mode])
	_expect(probe.actions == 0, "Closing leaked a gameplay action.")
	# Another menu owns the pause: progression must not steal or release it.
	paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_expect(not ui.open_panel() and paused, "Progression stole an existing pause.")
	paused = false
	await _click(scene.find_child("OpenPlayerProgression", true, false))
	_expect(ui.visible, "HUD button did not open the panel with a free cursor.")
	await _click(ui._close)
	_expect(not paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "HUD close did not restore prior free cursor.")
	# Unloading an open scene must release its owned pause.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ui.open_panel()
	# Reproduce a locale callback already suspended on container layout, plus
	# queued translation notifications, when the old scene is detached first.
	TranslationServer.set_locale("en")
	ui._refresh_language()
	scene.get_parent().remove_child(scene)
	await _frames()
	_expect(not paused, "Unloading the scene stranded the global pause.")
	_expect(not ui.is_inside_tree() and not ui._development.is_inside_tree(), "Locale teardown fixture retained active skill/development UI.")
	scene.free()
	_finish()


func _journal_checks() -> void:
	progression.discovered_species["ui_fixture"] = {"name": "Kieselrücken", "role": "grazer", "world_seed": 15838}
	progression.discovered_regions["ui_region"] = {"world_seed": 15838, "x": -2, "z": 7}
	var before: Dictionary = progression.export_state()
	await _click(ui._journal_tab)
	var journal: CanvasLayer = ui.journal
	_expect(journal.is_open and not ui.visible and paused, "Skilltree did not transfer to the shared journal.")
	_expect(get_nodes_in_group(&"discovery_journal").size() == 1, "Player installed more than one discovery book.")
	journal._search.grab_focus()
	await _key(KEY_K, 107)
	_expect(journal.is_open and journal._search.text.to_lower() == "k", "K closed the book while typing a search.")
	_expect(journal._list.item_count == 1, "Journal search did not filter saved species.")
	journal._search.text = "no-result"
	journal._search.text_changed.emit("no-result")
	_expect(journal._title.text.contains("Keine passenden"), "Search has no clear empty state.")
	journal._tabs.current_tab = 2
	_expect(journal._rows[0]["name"] == "Region -2 / 7", "Region coordinates are not from the saved discovery.")
	journal._tabs.current_tab = 1
	journal._status.select(1)
	journal._status.item_selected.emit(1)
	_expect(journal._rows.size() == progression.get_unlocked_count(), "Journal does not reflect actual unlocked parts.")
	_expect(progression.export_state() == before, "Menu transfer or browsing changed progress or rewards.")
	for index in range(220):
		progression.discovered_species["page_%d" % index] = {"name": "Testart %d" % index, "role": "unknown", "world_seed": 15838}
	journal._tabs.current_tab = 0
	journal.refresh()
	_expect(journal._list.item_count == journal.PAGE_SIZE and not journal._next_page.disabled, "Large journal is not paginated.")
	await _click(journal._next_page)
	_expect(journal._page == 1 and journal._list.item_count == journal.PAGE_SIZE, "Journal page advance failed.")
	for index in range(220):
		progression.discovered_species.erase("page_%d" % index)
	journal.refresh()
	progression.reset_for_new_game()
	await _frames()
	_expect(journal._rows.is_empty(), "New game left old discoveries visible in the journal.")
	_expect(saves.load_now(), "Could not restore journal fixture after reset.")
	progression.discovered_species["ui_fixture"] = {"name": "Kieselrücken", "role": "grazer", "world_seed": 15838}
	journal.refresh()
	await _click(journal._close)
	await _key(KEY_J)
	_expect(journal.is_open and get_nodes_in_group(&"discovery_journal")[0] == journal, "J did not open the same journal instance.")
	await _key(KEY_ESCAPE)
	await _key(KEY_K)
	_expect(ui.visible and paused, "Skilltree did not reopen after the journal.")


func _capture_if_requested() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--capture" in args:
		return
	var directory: String = args[args.find("--capture") + 1]
	DirAccess.make_dir_recursive_absolute(directory)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	for size_value in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(800, 900)]:
		root.content_scale_size = Vector2i.ZERO
		root.content_scale_factor = 1.0
		root.size = size_value
		await _frames()
		ui._layout()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(directory.path_join("skilltree_%dx%d.png" % [size_value.x, size_value.y]))
	root.size = Vector2i(1600, 900)
	await _frames()
	await _click(ui._journal_tab)
	await _frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join("journal.png"))
	await _click(ui.journal._close)
	await _key(KEY_K)


func _screenshot(filename: String) -> void:
	var args := OS.get_cmdline_user_args()
	if not "--capture" in args:
		return
	var directory: String = args[args.find("--capture") + 1]
	DirAccess.make_dir_recursive_absolute(directory)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join(filename))


func _reward(target: String, aggressive: bool = false) -> void:
	var event = state.campaign.next_event(Event.Kind.CONFLICT_RESULT if aggressive else Event.Kind.INTERACTION, target, 0, "won" if aggressive else "befriended")
	event.encounter_id = "ui_encounter_" + target
	event.behavior_context = {"target_relation": "hostile" if aggressive else "neutral", "conflict_reason": "self_defense"}
	_expect(state.record_campaign_event(event), "Fixture event rejected.")


func _wallet() -> Dictionary:
	return progression.get_behavior_wallet(0)


func _click(control: Control) -> void:
	_expect(control.is_visible_in_tree(), "Attempted click on hidden control.")
	if ui._scroll.is_ancestor_of(control):
		ui._scroll.ensure_control_visible(control)
	await _frames()
	var position: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed_value in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed_value
		root.push_input(event, true)
		await process_frame
	await _frames()


func _key(code: int, unicode_value: int = 0) -> void:
	for pressed_value in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode_value
		event.pressed = pressed_value
		Input.parse_input_event(event)
		await process_frame
	await _frames()


func _frames() -> void:
	await process_frame
	await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if failures.is_empty():
		print("PROGRESSION_UI_OK: GUI mouse/keyboard, owned pause, purchases, rollback, reload, phases, journal and teardown")
	else:
		for message in failures:
			push_error(message)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
