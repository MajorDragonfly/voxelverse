extends Node

const Space = preload("res://world/surface/gameplay_space.gd")

## Run with isolated user storage; uses real menus and gameplay scenes.
var failures: Array[String] = []
var captures: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	captures = "--frontend-capture" in OS.get_cmdline_user_args()
	call_deferred("_run")

func _run() -> void:
	var tree := get_tree()
	# This acceptance fixture checks German copy. Windows CI otherwise starts
	# in English through the new automatic device-language preference.
	_expect(get_node("/root/LocaleManager").save_preference("de") == OK, "Cannot select the frontend fixture language.")
	var flow := get_node("/root/SessionFlow")
	var saves := get_node("/root/SaveGameService")
	var settings := get_node("/root/DisplaySettings")
	await _frames(4)
	_expect(tree.current_scene.scene_file_path == flow.TITLE_SCENE, "Default entry is not the Voxelverse title.")
	_expect(not saves.session_active and tree.get_first_node_in_group(&"player") == null, "Title has an active campaign/player.")
	var before: Array = saves.list_slots()
	saves._process(999.0)
	_expect(saves.list_slots() == before, "Idling in the menu wrote a save.")
	_expect(not FileAccess.file_exists(saves.DEFAULT_SAVE_PATH), "Title boot wrote the legacy save.")
	await _capture("title")
	_click(tree.current_scene.find_child("Settings", true, false))
	await _frames(2)
	_expect(settings.is_menu_open() and tree.paused, "Title settings did not open.")
	var old_vsync: bool = settings.vsync_enabled
	_click(settings._vsync_option)
	_click(settings._menu_panel.find_child("Apply", true, false))
	await _frames(2)
	_expect(settings.vsync_enabled != old_vsync, "Real settings clicks were ignored.")
	await _capture("settings")
	await _exercise_controls(settings)
	_key(KEY_ESCAPE)
	await _frames(2)
	_expect(not tree.paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Title settings captured the cursor or retained pause.")
	_click(tree.current_scene.find_child("NewGame", true, false))
	await _frames(2)
	tree.current_scene.find_child("AdventureName", true, false).text = "Erste Schritte"
	tree.current_scene.find_child("WorldSeed", true, false).text = "invalid"
	_click(tree.current_scene.find_child("Begin", true, false))
	await _frames(2)
	_expect(not flow.loading and tree.current_scene._status.text.contains("Universums-Seed"), "Invalid seed started or produced no feedback.")
	var seed_input: LineEdit = tree.current_scene.find_child("WorldSeed", true, false)
	seed_input.select_all()
	for character in "15838":
		var typed := InputEventKey.new()
		typed.unicode = character.unicode_at(0)
		typed.pressed = true
		get_viewport().push_input(typed, true)
		typed = typed.duplicate()
		typed.pressed = false
		get_viewport().push_input(typed, true)
	await _frames(2)
	_expect(seed_input.text == "15838" and tree.current_scene._status.text.is_empty(), "Corrected seed kept stale validation feedback.")
	var chart: Node = tree.current_scene._chart
	_expect(chart.system.planets[0].planet_seed == 15838, "Star preview differs from the typed seed")
	_click(chart._buttons.get_child(1))
	await _frames(2)
	_expect(chart.selected == 1 and chart.system.planets[1].name in chart._details.text and seed_input.text == "15838", "Planet selection changed the run or did not update the preview")
	await _capture("new_game")
	_click(tree.current_scene.find_child("Begin", true, false))
	await tree.scene_changed
	await _frames(3)
	_click(tree.current_scene.find_child("PlayCreature", true, false))
	await flow.world_started
	_key(KEY_SPACE)
	await _frames(8)
	var first_path: String = saves.save_path
	var first_id: String = get_node("/root/GameState").campaign.data.id
	_expect(int(get_node("/root/GameState").world_seed) == 15838, "Requested seed was not used.")
	_expect(tree.get_first_node_in_group(&"player") != null, "No player after loading.")
	var player: Node = tree.get_first_node_in_group(&"player")
	_key(KEY_R)
	_expect(player.inspection_mode_enabled, "Remapped inspection key did not reach the player.")
	_key(KEY_R)
	_key(KEY_E)
	_expect(not player.inspection_mode_enabled, "Old inspection key still toggled the player.")
	# The headless display server cannot capture the cursor. The real render
	# acceptance checks the full input path; preferences_test covers the math.
	if DisplayServer.get_name() != "headless":
		var old_rotation: Vector3 = player.camera_pivot.rotation
		var motion := InputEventMouseMotion.new()
		motion.screen_relative = Vector2(8, 4)
		motion.relative = Vector2(8, 4)
		get_viewport().push_input(motion, true)
		_expect(is_equal_approx(player.camera_pivot.rotation.y - old_rotation.y, -8.0 * player.mouse_sensitivity * 1.5) and is_equal_approx(player.camera_pivot.rotation.x - old_rotation.x, 4.0 * player.mouse_sensitivity * 1.5), "Player camera did not use the saved sensitivity/inversion: %s -> %s; mouse mode %d." % [old_rotation, player.camera_pivot.rotation, Input.mouse_mode])
	await _exercise_first_steps(player)
	var feedback := flow.get_node("SaveFeedback")
	_expect(saves.save_now(), "In-game save failed.")
	_expect(feedback.visible and feedback._label.text.contains("Gespeichert"), "In-game commit did not report success.")
	await _frames(2)
	# Restart schedules its own 0.2 s checkpoint. On a slow render it may
	# already own the status bar. Verify both transitions, including its
	# durable result, instead of assuming two frames have a fixed duration.
	if saves.background_save_pending():
		_expect(feedback.visible and feedback._label.text == "Wird gespeichert …", "Pending restart save has no progress indicator.")
		var restart_deadline := Time.get_ticks_msec() + 15000
		while saves.background_save_pending() and Time.get_ticks_msec() < restart_deadline:
			await tree.process_frame
		_expect(not saves.background_save_pending() and saves.last_save_metrics.ok, "Restart checkpoint failed or timed out.")
		print("FRONTEND_RESTART_CHECKPOINT_OBSERVED")
	_expect(feedback.visible and feedback._label.text.contains("Gespeichert"), "In-game save confirmation was not visible.")
	await _capture("save_status")
	_key(KEY_ESCAPE)
	await _frames(2)
	_expect(flow.pause_open and tree.paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc did not pause the world.")
	var elapsed: float = get_node("/root/GameState").campaign.data.elapsed_seconds
	await _frames(5)
	_expect(get_node("/root/GameState").campaign.data.elapsed_seconds == elapsed, "Campaign advanced while paused.")
	await _capture("pause")
	_click(flow._overlay.find_child("PauseSettings", true, false))
	await _frames(2)
	_expect(settings.is_menu_open(), "Esc → Settings did not open the shared settings dialog.")
	var tabs: TabContainer = settings._tabs
	var bar: TabBar = tabs.get_tab_bar()
	for tab in [1, 2, 3, 0]:
		_click_position(bar.get_global_rect().position + bar.get_tab_rect(tab).get_center())
		await _frames(2)
		_expect(tabs.current_tab == tab and tabs.get_tab_control(tab).is_visible_in_tree(), "Settings tab %d is inaccessible from the pause menu." % tab)
	var graphics_keys: Array = settings._graphics_settings.controls.keys()
	var preference_keys: Array = preload("res://core/graphics_preferences.gd").FIELDS.keys()
	graphics_keys.sort()
	preference_keys.sort()
	_expect(graphics_keys == preference_keys, "Pause settings did not include every graphics control.")
	_click(settings._menu_panel.find_child("AudioSettings", true, false))
	await _frames(2)
	var audio := get_node("/root/AudioManager")
	_expect(is_instance_valid(audio._panel) and not settings._menu_panel.visible, "Audio did not acquire the shared menu route.")
	if is_instance_valid(audio._panel):
		_expect(audio._panel._sliders.size() == 5 and audio._panel._preferences.size() == 2, "Pause settings did not include every audio preference.")
	_key(KEY_ESCAPE)
	await _frames(2)
	_expect(not is_instance_valid(audio._panel) and settings.is_menu_open() and settings._menu_panel.visible and tree.paused and flow.pause_open, "Esc from audio did not restore settings and pause.")
	_key(KEY_ESCAPE)
	await _frames(2)
	_expect(not settings.is_menu_open() and tree.paused and flow.pause_open and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Settings close resumed underneath pause.")
	_key(KEY_ESCAPE)
	await _frames(2)
	_expect(not tree.paused and not flow.pause_open, "Esc from the pause menu did not resume the world.")
	_key(KEY_ESCAPE)
	await _frames(2)
	saves.record_design("user://building_designs/frontend_sentinel.json", '{"name":"First campaign only"}')
	var save_button: Button = flow._overlay.find_child("SaveGame", true, false)
	_click(save_button)
	# A fixed two-frame wait can change the target of an unfinished manual
	# save. Check the in-progress UI and the actual commit before injecting
	# the next failure. The timeout must also work while the tree is paused.
	_expect(save_button.disabled and flow._message.text == "Wird gespeichert …", "Manual save skipped its pending state.")
	var save_deadline := Time.get_ticks_msec() + 15000
	var save_frames := 0
	while save_button.disabled and Time.get_ticks_msec() < save_deadline:
		await tree.process_frame
		save_frames += 1
	_expect(save_frames > 0 and not save_button.disabled and not saves.background_save_pending(), "Manual save did not finish in the paused UI.")
	_expect(flow._message.text == "Spielstand gespeichert.", "Save success was not visible.")
	_expect(flow.get_node("SaveFeedback")._label.text.contains("Gespeichert"), "Save status did not reflect the committed snapshot.")
	saves.save_path = "user://missing-frontend-directory/save.json"
	_click(flow._overlay.find_child("ReturnToTitle", true, false))
	await _frames(2)
	_expect(tree.current_scene.scene_file_path == flow.WORLD_SCENE and flow.pause_open, "Failed save left the running world.")
	_expect(flow._message.text.contains("fehlgeschlagen"), "Failed save was not explained.")
	saves.save_path = first_path
	_click(flow._overlay.find_child("ReturnToTitle", true, false))
	await tree.scene_changed
	await _frames(3)
	_expect(tree.get_first_node_in_group(&"player") == null and tree.get_nodes_in_group(&"world_manager").is_empty(), "Return to title retained a world/player.")
	_expect(not tree.paused and not saves.session_active, "Return to title retained an active/paused campaign.")
	var first_bytes: String = FileAccess.get_file_as_string(first_path)
	flow.new_game("Zweite Welt", 23757)
	await flow.world_started
	await _frames(8)
	var second_path: String = saves.save_path
	_expect(second_path != first_path and get_node("/root/GameState").campaign.data.id != first_id, "New game reused campaign identity/path.")
	_expect(not saves._design_files.has("user://building_designs/frontend_sentinel.json"), "New campaign inherited another campaign's design.")
	_expect(FileAccess.get_file_as_string(first_path) == first_bytes, "New game overwrote the previous save.")
	flow.toggle_pause()
	flow.return_to_title()
	await tree.scene_changed
	await _frames(3)
	_click(tree.current_scene.find_child("Saves", true, false))
	await _frames(3)
	await _capture("save_slots")
	await _exercise_save_browser(first_path)
	flow.load_game(first_path)
	await flow.world_started
	_expect(get_node("/root/GameState").campaign.data.id == first_id and int(get_node("/root/GameState").world_seed) == 15838, "Loading did not restore the first campaign.")
	_expect(saves._design_files.has("user://building_designs/frontend_sentinel.json"), "Loading lost the design snapshot.")
	flow.toggle_pause()
	flow.return_to_title()
	await tree.scene_changed
	await _frames(3)
	var original: String = FileAccess.get_file_as_string(first_path)
	var file := FileAccess.open(first_path, FileAccess.WRITE)
	file.store_string("{broken")
	file.close()
	var recovered: Dictionary = saves.inspect_slot(first_path)
	_expect(recovered.valid and recovered.recovered, "Backup-only recovery is not offered.")
	var newer: Dictionary = JSON.parse_string(original)
	newer.schema = 999
	file = FileAccess.open(first_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(newer))
	file.close()
	_expect(not saves.inspect_slot(first_path).valid, "Future save was silently downgraded to backup.")
	var future_bytes: String = FileAccess.get_file_as_string(first_path)
	saves._process(999.0)
	_expect(FileAccess.get_file_as_string(first_path) == future_bytes, "Title autosave overwrote a future save.")
	file = FileAccess.open(first_path, FileAccess.WRITE)
	file.store_string(original)
	file.close()
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("FRONTEND_PASSED: title, settings, seed validation, loading, first-steps actions/help/skip/restart, pause nesting, save status, failed save retention, world teardown, campaign isolation, thumbnails, rename, independent copies, selected history recovery, reload and backup/version handling.")
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)

func _exercise_first_steps(player: Node) -> void:
	var flow: Node = get_node("/root/SessionFlow")
	var saves: Node = get_node("/root/SaveGameService")
	var guide: Node = flow.get_node("FirstSteps")
	_expect(guide.visible and saves.guidance.current_step() == "look", "Fresh adventure did not show the first-steps card.")
	_expect(guide.hint("move").contains("Pfeil ↑"), "Guide did not display the remapped movement key.")
	_expect(guide.hint("inspect").contains("R"), "Guide did not display the remapped inspection key.")
	await _capture("first_steps")
	_key(KEY_ESCAPE)
	await _frames(2)
	_click(flow._overlay.find_child("PauseFirstSteps", true, false))
	await _frames(2)
	var paused_progress: Dictionary = saves.guidance.export_state()
	player.guidance_action.emit("move", 50.0)
	_expect(not guide.visible and saves.guidance.export_state() == paused_progress, "Paused play advanced or showed the guide.")
	await _capture("first_steps_help")
	await _click_first_steps_action(flow, "SkipFirstSteps")
	await _frames(2)
	_expect(not flow.pause_open and not guide.visible and bool(saves.guidance.data.skipped), "Skip did not resume and hide the introduction.")
	await _restart_first_steps(flow)
	_expect(guide.visible and saves.guidance.completed_count() == 0, "Restart did not reset only the introduction.")
	var home_position: Vector3 = player.global_position
	var home_camera: Vector3 = player.camera_pivot.rotation
	# An invisible physics fixture makes movement/jump acceptance independent
	# of terrain streaming and the procedural shoreline around the spawn.
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	shape.shape = box
	ground.add_child(shape)
	get_tree().current_scene.add_child(ground)
	var up: Vector3 = player.up_direction
	ground.global_basis = player.global_basis
	ground.global_position = home_position + up * 4.0
	player.global_position = ground.global_position + up * 1.5
	player.velocity = Vector3.ZERO
	if DisplayServer.get_name() != "headless":
		var motion := InputEventMouseMotion.new()
		motion.screen_relative = Vector2(190, 0)
		motion.relative = motion.screen_relative
		get_viewport().push_input(motion, true)
		_expect(saves.guidance.done("look"), "Actual camera movement did not complete looking around.")
	for frame in range(240):
		if player.is_on_floor():
			break
		await get_tree().physics_frame
	_expect(saves.guidance.amount("move") == 0.0 and not saves.guidance.done("jump"), "Falling/landing completed walking or jumping.")
	_hold_key(KEY_UP, true)
	for frame in range(120):
		await get_tree().physics_frame
		if saves.guidance.done("move"):
			break
	_hold_key(KEY_UP, false)
	_expect(saves.guidance.done("move"), "Real movement on the remapped key did not complete walking.")
	await _frames(2)
	await _capture("first_steps_jump")
	_expect(await _press_grounded_jump(player), "No grounded jump input boundary within 180 physics frames.")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_hold_key(KEY_SPACE, false)
	_expect(saves.guidance.done("jump"), "A real grounded jump did not complete the jump task.")
	var radius: float = player.inspection_radius
	player.inspection_radius = 0.01
	_key(KEY_R)
	await _frames(2)
	_expect(not saves.guidance.done("inspect"), "Opening an empty inspection completed the creature task.")
	player.inspection_radius = radius
	# Aim the real gameplay camera at an actual animal and hold it through
	# the real physics-driven timer. A proximity fixture is insufficient.
	for frame in range(180):
		if player.is_on_floor():
			break
		await get_tree().physics_frame
	var creature := await _scan_subject()
	_expect(creature != null, "No real wildlife available for scanning.")
	if creature != null:
		var creature_home: Vector3 = creature.global_position
		creature.set_physics_process(false)
		creature.global_position = player.global_position + player.global_basis * Vector3(0, 0, -4)
		await _frames(3)
		player._gameplay_camera.look_at(creature.global_position + up * 0.56, up)
		var scanner: Node = player.get_node("CreatureScanner")
		for frame in range(180):
			await get_tree().physics_frame
			if scanner.ratio() >= 0.4:
				break
		_expect(scanner.target == creature and scanner.ratio() >= 0.4 and not scanner.known, "Sustained aimed scan did not show partial progress.")
		_expect(not player.get_node("HUD/CreatureInspectionPanel").visible and not saves.guidance.done("inspect"), "Unknown species exposed stats or completed the introduction early.")
		await _capture("scan_progress")
		for frame in range(180):
			await get_tree().physics_frame
			if scanner.known:
				break
		await _frames(2)
		_expect(scanner.known and player.get_node("HUD/CreatureInspectionPanel").visible and saves.guidance.done("inspect"), "Completed scan did not unlock stats, book and introduction.")
		await _capture("scan_known")
		await _capture("first_steps_complete")
		_key(KEY_J)
		await _frames(3)
		var journal: Node = get_tree().get_first_node_in_group(&"discovery_journal")
		_expect(journal != null and journal.is_open and journal._list.item_count > 0 and get_tree().paused, "J did not open the populated discovery book.")
		await _capture("scan_journal")
		_key(KEY_ESCAPE)
		await _frames(3)
		_expect(not get_tree().paused and scanner.known, "Closing the book did not immediately recognize the known animal.")
		creature.global_position = creature_home
		creature.set_physics_process(true)
	ground.queue_free()
	player.global_position = home_position
	player.velocity = Vector3.ZERO
	player.camera_pivot.rotation = home_camera
	player._gameplay_camera.rotation = Vector3.ZERO
	_key(KEY_R)
	await _restart_first_steps(flow)

func _scan_subject() -> Node3D:
	# Regions, skins and actor creation are published on process frames. Several
	# physics ticks may run per frame on the software renderer. Observe real
	# campaign residents here, then exercise the actual scan timer in physics.
	var scene := get_tree().current_scene
	var population: Node = scene.population
	var started := Time.get_ticks_msec()
	var first_frame := Engine.get_process_frames()
	var deadline := started + (60000 if captures else 25000)
	var subject: Node3D
	while is_instance_valid(population) and scene == get_tree().current_scene:
		for actor: Node3D in population.animals.values():
			if is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() \
					and not actor.is_dead and actor.is_in_group(&"wildlife"):
				subject = actor
				break
		if subject != null or not population.storage_error.is_empty() or Time.get_ticks_msec() >= deadline: break
		await get_tree().process_frame
	print("FRONTEND_WILDLIFE ",JSON.stringify({"ready":subject != null,"wait_ms":Time.get_ticks_msec()-started,
		"process_frames":Engine.get_process_frames()-first_frame}))
	return subject


func _press_grounded_jump(player: Node) -> bool:
	# physics_frame is emitted before player movement. Wait for process_frame,
	# after every physics tick in that main iteration, then press without yielding.
	# Count physics ticks, including catch-up ticks, rather than rendered frames.
	var deadline: int = Engine.get_physics_frames() + 180
	while Engine.get_physics_frames() < deadline:
		await get_tree().physics_frame
		await get_tree().process_frame
		if Engine.get_physics_frames() > deadline:
			break
		if player.is_on_floor() and Space.ground_ready(player, player.global_position):
			_hold_key(KEY_SPACE, true)
			return true
	return false

func _restart_first_steps(flow: Node) -> void:
	_key(KEY_ESCAPE)
	await _frames(2)
	_click(flow._overlay.find_child("PauseFirstSteps", true, false))
	await _frames(2)
	await _click_first_steps_action(flow, "RestartFirstSteps")
	await _frames(2)

func _click_first_steps_action(flow: Node, control_name: String) -> void:
	# The expanded chapter help scrolls. Exercise an actual reachable click,
	# just as the save-browser probe scrolls actions into view before pressing.
	var button: Control = flow._overlay.find_child(control_name, true, false)
	if button == null:
		_expect(false, "Missing guidance control: " + control_name)
		return
	var scroll: ScrollContainer = flow.get_node("FirstSteps")._help_scroll
	scroll.ensure_control_visible(button)
	await _frames(3)
	_expect(scroll.get_global_rect().encloses(button.get_global_rect()), "Guidance action is outside its scroll viewport: " + control_name)
	_click(button)

func _hold_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _exercise_save_browser(original: String) -> void:
	var tree := get_tree()
	var saves: Node = get_node("/root/SaveGameService")
	var flow: Node = get_node("/root/SessionFlow")
	var browser: Node = tree.current_scene.get_node("SaveBrowser")
	await _browser_idle(browser)
	_expect(browser._list.get_child_count() >= 2 and browser._list.get_child(0) is Button, "Missing saved adventure cards")
	if browser._name_input == null: return
	for button: Button in browser._list.get_children():
		if str(button.get_meta("slot_path")) == original:
			browser._list.get_parent().ensure_control_visible(button)
			await _frames(2)
			_click(button)
			break
	await _frames(2)
	_expect(browser.selected_path == original, "Slot card selected the wrong adventure.")
	if DisplayServer.get_name() != "headless":
		_expect(not saves.inspect_slot(original).preview.is_empty(), "Rendered gameplay did not create a stored thumbnail.")
	browser._name_input.text = "Erste Schritte – Basis"
	var rename: Button = browser.find_child("RenameSlot", true, false)
	browser._details.get_parent().ensure_control_visible(rename)
	await _frames(2)
	_click(rename)
	await _browser_idle(browser)
	await _frames(2)
	_expect(saves.inspect_slot(original).name == "Erste Schritte – Basis", "Rename button did not update the selected slot.")
	var original_bytes: String = FileAccess.get_file_as_string(original)
	var copy: Button = browser.find_child("CopySlot", true, false)
	browser._details.get_parent().ensure_control_visible(copy)
	await _frames(2)
	_click(copy)
	await _browser_idle(browser)
	await _frames(2)
	var copied: String = browser.selected_path
	_expect(copied != original and FileAccess.get_file_as_string(original) == original_bytes, "Copy button altered the original slot.")
	await _capture("save_copy")
	var play: Button = browser.find_child("LoadAdventure", true, false)
	browser._details.get_parent().ensure_control_visible(play)
	await _frames(2)
	_click(play)
	await flow.world_started
	await _frames(8)
	_expect(saves.save_path == copied, "Load button did not start the selected copied campaign.")
	saves.record_design("user://building_designs/copy_only.json", '{"name":"Copy only"}')
	flow.toggle_pause()
	flow.return_to_title()
	await tree.scene_changed
	await _frames(3)
	_expect(FileAccess.get_file_as_string(original) == original_bytes, "Playing the copied adventure changed the original.")
	_click(tree.current_scene.find_child("Saves", true, false))
	await _frames(3)
	browser = tree.current_scene.get_node("SaveBrowser")
	await _browser_idle(browser)
	browser.select_slot(original)
	await _browser_idle(browser)
	await _frames(2)
	var source: String = browser._entries[0].source
	var source_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var restore: Button = browser.find_child("RestoreSlot", true, false)
	browser._details.get_parent().ensure_control_visible(restore)
	await _frames(3)
	await _capture("save_history")
	_click(restore)
	await _browser_idle(browser)
	await _frames(3)
	_expect(browser.selected_path not in [original, copied], "Restore button did not select a new adventure.")
	var restored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(browser.selected_path))
	_expect(restored.design_files == source_data.design_files and is_equal_approx(float(restored.game_state.campaign.elapsed_seconds), float(source_data.game_state.campaign.elapsed_seconds)), "Restore button used the wrong snapshot.")
	_expect(FileAccess.get_file_as_string(original) == original_bytes, "Restore button overwrote the original adventure.")
	_key(KEY_ESCAPE)
	await _frames(2)
	_expect(tree.current_scene._page == "home" and not tree.paused, "Esc did not leave the save browser cleanly.")

func _exercise_controls(settings: Node) -> void:
	var panel: Node = settings._control_settings
	var bar: TabBar = settings._tabs.get_tab_bar()
	_click_position(bar.global_position + bar.get_tab_rect(1).get_center())
	await _frames(2)
	_expect(settings._tabs.current_tab == 1, "Real click did not select the controls tab.")
	var slider: HSlider = panel.sensitivity
	slider.grab_focus()
	for step in range(10):
		_key(KEY_RIGHT)
	_click(panel.invert_y)
	panel.fps.select(panel.fps.get_item_index(120))
	await _capture("controls")
	var scroll: ScrollContainer = panel.get_parent()
	var bind: Button = panel.find_child("Bind_move_forward_0", true, false)
	scroll.ensure_control_visible(bind)
	await _frames(2)
	_click(bind)
	_key(KEY_S)
	_expect(panel.listening_action == "move_forward" and panel.message.text.contains("bereits"), "Conflicting key was not rejected in the UI.")
	_key(KEY_ESCAPE)
	_expect(settings.is_menu_open() and get_tree().paused and panel.listening_action.is_empty(), "Escape during capture closed the settings.")
	_click(bind)
	_key(KEY_UP)
	_expect(panel.draft.move_forward[0] == KEY_UP and settings.input_preferences.bindings.move_forward[0] == KEY_W, "Draft key changed the live binding before Apply.")
	bind = panel.find_child("Bind_inspection_mode_0", true, false)
	scroll.ensure_control_visible(bind)
	await _frames(2)
	_click(bind)
	_key(KEY_J)
	_expect(panel.listening_action == "inspection_mode", "Reserved journal key was accepted.")
	_key(KEY_R)
	await _capture("bindings")
	_click(settings._menu_panel.find_child("Apply", true, false))
	await _frames(2)
	_expect(is_equal_approx(settings.input_preferences.sensitivity, 1.5) and settings.input_preferences.invert_y and Engine.max_fps == 120, "GUI camera and FPS settings were not applied.")
	var loaded = load("res://core/input_preferences.gd").new()
	loaded.load_saved()
	_expect(loaded.bindings.inspection_mode[0] == KEY_R and loaded.bindings.move_forward[0] == KEY_UP, "GUI remapping was not persisted.")
	_expect(get_node("/root/SessionFlow").controls_text().contains("R   Scanmodus"), "Help still showed the old binding.")
	# Unsaved reset is discarded on close; confirmed reset must update InputMap.
	var reset: Button = panel.find_child("ResetControls", true, false)
	scroll.ensure_control_visible(reset)
	await _frames(2)
	_click(reset)
	settings.close_menu()
	settings.open_menu()
	_expect(panel.draft.inspection_mode[0] == KEY_R, "Closing settings persisted a draft reset.")
	settings._tabs.current_tab = 1
	scroll.ensure_control_visible(reset)
	await _frames(2)
	_click(reset)
	_click(settings._menu_panel.find_child("Apply", true, false))
	_expect(settings.input_preferences.bindings.inspection_mode[0] == KEY_E and Engine.max_fps == 0, "Confirmed defaults did not restore the original bindings/cap.")
	# Restore the tested settings for the subsequent real-player acceptance.
	var saved: Dictionary = loaded.bindings.duplicate(true)
	_expect(settings.input_preferences.save_and_apply(saved, 1.5, true, 120).is_empty(), "Could not restore the test preferences.")
	panel.refresh()

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame

func _capture(filename: String) -> void:
	if not captures or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var dir: String = OS.get_environment("VOXELVERSE_CAPTURE_DIR")
	if dir.is_empty():
		dir = "user://frontend_captures"
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(filename + ".png"))

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	get_viewport().push_input(event, true)

func _click(control: Control) -> void:
	if control == null:
		_expect(false, "Missing frontend control.")
		return
	var point: Vector2 = control.get_global_rect().get_center()
	_click_position(point)

func _click_position(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = true
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	event.button_mask = 0
	get_viewport().push_input(event, true)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _browser_idle(browser: Node) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while browser.is_loading() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_expect(not browser.is_loading(), "Save browser did not finish loading.")
