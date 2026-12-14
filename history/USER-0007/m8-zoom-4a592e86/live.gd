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
	if failures.is_empty(): print("LIVE_ZOOM_PASSED")
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _load_and_try() -> void:
	var restart := "--reload" in OS.get_cmdline_user_args()
	var path := "user://saves/slot_zeit.json"
	if "--prebuilt" in OS.get_cmdline_user_args(): path = "user://saves/slot_neu.json"
	print("LOAD ",path)
	flow.menu_error.connect(func(error):print("MENU ERROR ",error))
	var scene_source = load("res://main/spherical_campaign.tscn")
	print("PREPARED ", scene_source.resource_path)
	await flow.load_game(path)
	print("REQUEST ",flow.loading, " ",saves.last_error)
	Engine.max_physics_steps_per_frame=2
	var start=Time.get_ticks_msec()
	var stamp=-1
	while Time.get_ticks_msec()<start+1200000:
		tribe=current_scene.get_node_or_null("Nest/Tribe") if current_scene else null
		if is_instance_valid(tribe) and not flow.loading and tribe.is_active():
			# Drive the unchanged simulation slices consecutively for this still.
			# Retain the game's own graph and the normal startup guard.
			for i in 400:
				if not tribe.navigation.pending:break
				tribe.navigation.advance()
			if not tribe.navigation.pending:break
		if not flow.loading and not is_instance_valid(tribe):
			print("LOAD FAILED ",flow.startup_diagnostics())
			break
		if Time.get_ticks_msec()>stamp:
			print("SETTLING ",Time.get_ticks_msec()-start, " ",current_scene.name if current_scene else "none", " ", flow.loading," ",paused," ",saves.last_error," ",tribe.navigation._cursor if tribe else -1, " phase ",tribe.navigation._phase if tribe else -1)
			stamp=Time.get_ticks_msec()+12000
		await physics_frame
		await process_frame
	if not is_instance_valid(tribe) or not tribe.is_active() or tribe.navigation.pending:
		_expect(false,"Village did not settle")
		return
	saves.autosave_enabled = false
	print("SCENE ",current_scene.name, " ",state.current_phase, " ",tribe.actors.size()," ready ",tribe.modern_runtime_available()," ",tribe.status," focus ",state.industrial_focus())
	_expect(tribe.modern_runtime_available(),"No live runtime")
	root.size = Vector2i(1600,900)
	await _frames(5)
	tribe.panel._collapsed = true
	tribe.panel.refresh()
	var trails = tribe._visuals.get_node_or_null("VillageTrails")
	for frame in 360:
		if not trails or not "_plan" in trails or trails._plan == null: break
		for i in 50:
			if trails._plan==null: break
			trails.advance(tribe.navigation)
		await physics_frame
		await process_frame
	if trails and "connections" in trails:
		print("ROADS ",trails.connections," ",trails._lamps.size()," ",trails._cursor," ",trails._plan)
		_expect(trails.connections == 8 and trails.get_node_or_null("Ground")!=null, "Missing streets")
	await _frames(16)
	# Daylight comparison in this throwaway instance only, after confirmation and save.
	saves.autosave_enabled=false
	state.campaign.data.elapsed_seconds=1270.0
	await _frames(10)
	var eco=current_scene.flora
	var verge=current_scene.get_node_or_null("WildVerge")
	for tick in 240:
		if eco.patches.size()>=24 and (verge==null or verge._pages.size()>=18):break
		await process_frame
	print("SITE ",eco.patches.size()," patches / ",verge._pages.size() if verge else -1, " pages ")
	tribe.camera.make_current()
	tribe.camera_rig.focus_home()
	tribe.camera_rig.tilt=58.0
	tribe.camera_rig.yaw=23.0
	tribe._zoom=18.5
	tribe.camera_rig.current_zoom=18.5
	tribe.camera_rig.update_camera()
	await _frames(8)
	paused=true
	for entry in [["Nah",18.5,false],["MittelAlt",42.0,true],["MittelNeu",42.0,false],["FernAlt",72.0,true],["FernNeu",72.0,false],["Zurueck",18.5,false]]:
		tribe._zoom=entry[1]
		tribe.camera_rig.current_zoom=entry[1]
		tribe.camera_rig.update_camera()
		await _frames(2)
		for i in 12:
			eco._update_view(null if entry[2] else tribe.camera)
		var count=0
		if verge:
			verge._animate(0.0)
			for page in verge._pages.values():
				if entry[2]:page.root.visible=true
				if page.root.visible:count+=1
		RenderingServer.force_draw(false)
		await _snap(entry[0])
		print("SNAP ",entry[0]," ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)," ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)," ",eco.patches.size()," ",count," ",eco._view_level," ",tribe.camera.size," ",tribe.camera.global_position, " ",tribe.camera.is_current())
	paused=false

func _snap(name_: String) -> void:
	var args := OS.get_cmdline_user_args()
	if not "--capture-dir" in args: return
	RenderingServer.force_draw(false)
	var picture: Image = root.get_texture().get_image()
	var fname := args[args.find("--capture-dir")+1].path_join(name_+".png")
	_expect(not picture.is_empty() and picture.save_png(fname)==OK, "No screenshot "+name_)
	print("SAVED ", name_)
	RenderingServer.render_loop_enabled = false
