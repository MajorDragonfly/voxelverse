extends "res://tests/regional_market_world_test.gd"
func _run() -> void:
	RenderingServer.render_loop_enabled = false
	root.size = Vector2i(1600,900)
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
	root.size = Vector2i(1600,900)
	await _frames(5)
	tribe.panel._collapsed = true
	tribe.panel.refresh()
	var ui: CanvasLayer = current_scene.find_child("PlayerProgression",true,false)
	_key(KEY_K)
	await _frames(4)
	print("K ", ui!=null and ui.visible," paused ",paused)
	if not ui or not ui.visible or not paused:
		_expect(false,"K failed")
		return
	await _snap("00-Buch")
	await _click(ui._development_tab)
	var page: VBoxContainer = ui._development
	ui._index.ensure_control_visible(page._chapter_buttons["modern"])
	await _frames(3)
	await _click(page._chapter_buttons["modern"])
	await _frames(4)
	var research: VBoxContainer = page._epochs[3].research
	await _snap("01-Auswahl")
	print("RESEARCH ",research._heading.text," ",research._explain.text)
	if not restart and state.current_phase == 2:
		print("REQUIREMENTS ",state.get_phase_transition_blockers(3))
		var power: Button = research._options["power"]
		ui._scroll.ensure_control_visible(power)
		await _click(power)
		_expect(research.selected_focus == "power", "Power not chosen by pointer")
		_expect(not page._epochs[3].action.disabled, "Locked live")
		if not failures.is_empty(): return
		var advance: Button = page._epochs[3].action
		ui._scroll.ensure_control_visible(advance)
		await _frames(5)
		await _snap("06-Forschung-in-der-Welt")
		await _click(advance)
		await _frames(4)
		_expect(page.epoch_confirmation_open() and not page._epoch_dialog.get_ok_button().disabled, "No live confirmation")
		if not failures.is_empty(): return
		await _snap("07-Epochenwechsel")
		await _frames(4)
		var modal: Window = page._epoch_dialog
		var ok: Button = modal.get_ok_button()
		var pointer: Vector2 = ok.get_global_rect().get_center()
		print("MODAL ",pointer," size ",modal.size," rect ",ok.get_global_rect()," content ",modal.get_visible_rect()," transform ",ok.get_global_transform_with_canvas()," screen ",ok.get_screen_position()," local ",modal.position)
		var motion := InputEventMouseMotion.new()
		motion.position = pointer + Vector2(modal.position)
		motion.global_position = pointer + Vector2(modal.position)
		root.push_input(motion,true)
		await process_frame
		print("HOVER ",modal.gui_get_hovered_control()," OK ",ok)
		for down: bool in [true,false]:
			var press := InputEventMouseButton.new()
			press.position = motion.position
			press.global_position = motion.global_position
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = down
			root.push_input(press,true)
			await process_frame
		await _frames(4)
		print("CONFIRMED ",state.current_phase," ",state.industrial_focus()," ",saves.last_error," ",page.epoch_confirmation_open())
	_expect(state.current_phase==3 and state.industrial_focus()=="power","No committed focus")
	if not failures.is_empty(): return
	ui._scroll.ensure_control_visible(research._explain)
	await _frames(4)
	await _snap("08-Neuzeit")
	ui.close_panel()
	await _frames(10)
	if not await _wait_for_village(false): return
	tribe.panel.refresh()
	print("AFTER ",tribe.is_active()," ",tribe.actors.size()," ",tribe.panel._buttons.ore.visible," ",tribe.panel._buttons.ore.tooltip_text," ",tribe.panel._buttons.smelt.tooltip_text)
	_expect(tribe.actors.size()==tribe.village().members.size() and tribe.panel._buttons.ore.visible and tribe.panel._buttons.smelt.visible,"Workshops or residents missing")
	_expect(saves.save_now(),"Live save failed "+saves.last_error)
	await _snap("09-Siedlung")
	# Daylight comparison in this throwaway instance only, after confirmation and save.
	saves.autosave_enabled=false
	state.campaign.data.elapsed_seconds=1270.0
	await _frames(18)
	await _snap("10-Tag")
	var homes=tribe._shelters
	var mid=Vector3.ZERO
	for building in homes.get_children(): mid+=building.global_position
	mid=mid/homes.get_child_count()
	print("HOMES ",mid, " ",homes.get_child(0).get_child(-1).text, " ",tribe.camera_rig.tilt)
	tribe.camera_rig.move_focus(mid-tribe._focus)
	tribe.camera_rig.tilt=29.0
	tribe.camera_rig.yaw=-28.0
	tribe.camera_rig.current_zoom=18.0
	tribe.camera_rig.update_camera()
	await _frames(6)
	await _snap("10-Zeile")
	tribe.camera_rig.tilt=39.0
	tribe.camera_rig.yaw=18.0
	tribe.camera_rig.current_zoom=13.0
	tribe.camera_rig.move_focus(tribe.camera_rig.view_frame().z * -3.1)
	tribe.camera_rig.update_camera()
	await _frames(5)
	await _snap("11-Nah")
	print("FINAL ", state.current_phase," ",state.industrial_focus()," ",saves.last_error)

func _snap(name_: String) -> void:
	var args := OS.get_cmdline_user_args()
	if not "--capture-dir" in args: return
	RenderingServer.render_loop_enabled = true
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	var fname := args[args.find("--capture-dir")+1].path_join(name_+".png")
	_expect(not picture.is_empty() and picture.save_png(fname)==OK, "No screenshot "+name_)
	print("SAVED ", name_)
	RenderingServer.render_loop_enabled = false
