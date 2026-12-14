extends "res://tests/regional_market_world_test.gd"
func _run() -> void:
	root.size = Vector2i(1280,800)
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	flow = root.get_node("SessionFlow")
	saves.autosave_enabled = false
	root.get_node("LocaleManager")._apply("de")
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	await _load_and_try()
	paused = false
	if failures.is_empty(): print("LIVE_EPOCH_PASSED")
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _load_and_try() -> void:
	var restart := "--reload" in OS.get_cmdline_user_args()
	var path := "user://saves/slot_zeit.json"
	if "--prebuilt" in OS.get_cmdline_user_args(): path = "user://saves/slot_neu.json"
	print("LOAD ",path)
	await flow.load_game(path)
	print("REQUEST ",flow.loading, " ",saves.last_error)
	if not await _wait_for_village(false): return
	saves.autosave_enabled = false
	print("SCENE ",current_scene.name, " ",state.current_phase, " ",tribe.actors.size()," ready ",tribe.modern_runtime_available()," ",tribe.status," focus ",state.industrial_focus())
	_expect(tribe.modern_runtime_available(),"No live runtime")
	tribe.panel._collapsed = false
	tribe.panel.refresh()
	var ui: CanvasLayer = current_scene.find_child("PlayerProgression",true,false)
	_key(KEY_K)
	await _frames(4)
	print("K ", ui!=null and ui.visible," paused ",paused)
	if not ui or not ui.visible or not paused:
		_expect(false,"K failed")
		return
	ui._development_tab.pressed.emit()
	var page: VBoxContainer = ui._development
	page._chapter_buttons["modern"].pressed.emit()
	await _frames(4)
	var research: VBoxContainer = page._epochs[3].research
	print("RESEARCH ",research._heading.text," ",research._explain.text)
	if not restart and state.current_phase == 2:
		print("REQUIREMENTS ",state.get_phase_transition_blockers(3))
		research._options["mining"].pressed.emit()
		_expect(not page._epochs[3].action.disabled, "Locked live")
		if not failures.is_empty(): return
		page._epochs[3].action.pressed.emit()
		await _frames(4)
		_expect(page.epoch_confirmation_open() and not page._epoch_dialog.get_ok_button().disabled, "No live confirmation")
		if not failures.is_empty(): return
		page._epoch_dialog.get_ok_button().pressed.emit()
		await _frames(4)
		print("CONFIRMED ",state.current_phase," ",state.industrial_focus()," ",saves.last_error," ",page.epoch_confirmation_open())
	_expect(state.current_phase==3 and state.industrial_focus()==("power" if "--prebuilt" in OS.get_cmdline_user_args() else "mining"),"No committed focus")
	if not failures.is_empty(): return
	ui.close_panel()
	await _frames(10)
	if not await _wait_for_village(false): return
	tribe.panel.refresh()
	print("AFTER ",tribe.is_active()," ",tribe.actors.size()," ",tribe.panel._buttons.ore.visible," ",tribe.panel._buttons.ore.tooltip_text," ",tribe.panel._buttons.smelt.tooltip_text)
	_expect(tribe.actors.size()==tribe.village().members.size() and tribe.panel._buttons.ore.visible and tribe.panel._buttons.smelt.visible,"Workshops or residents missing")
	_expect(saves.save_now(),"Live save failed "+saves.last_error)
	print("FINAL ", state.current_phase," ",state.industrial_focus()," ",saves.last_error)
