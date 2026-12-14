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
	if failures.is_empty(): print("LIVE_STREETS_PASSED")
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
	var start=Time.get_ticks_msec()
	var stamp=-1
	while Time.get_ticks_msec()<start+600000:
		tribe=current_scene.get_node_or_null("Nest/Tribe") if current_scene else null
		if is_instance_valid(tribe) and not flow.loading and tribe.is_active():
			# Drive the unchanged simulation slices consecutively for this still.
			# Retain the game's own graph and the normal startup guard.
			for i in 192:
				if not tribe.navigation.pending:break
				tribe.navigation.advance()
			if not tribe.navigation.pending:break
		if not flow.loading and not is_instance_valid(tribe):
			print("LOAD FAILED ",flow.startup_diagnostics())
			break
		if Time.get_ticks_msec()>stamp:
			print("SETTLING ",Time.get_ticks_msec()-start, " ",current_scene.name if current_scene else "none", " ", flow.loading," ",paused," ",saves.last_error," ",tribe.navigation._cursor if tribe else -1)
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
	var vis=tribe._visuals
	var loc=preload("res://world/surface/gameplay_space.gd").visual_data(vis,tribe.village())
	for key in ["anchor","housing","deposits","economy","project","husbandry"]:
		print("MAP ",key," ",str(loc[key]).substr(0,1700))
	print("COORD ",vis.global_position," ",tribe.navigation.is_ready()," ",tribe.navigation.graph.get_point_count())
	for n in tribe.actors.values(): print("MEMBER ", n.name, " ",vis.to_local(n.global_position))
	var trails = vis.get_node_or_null("VillageTrails")
	var graph = tribe.navigation.graph
	var bench = preload("res://world/tribe/village_street_plan.gd").new()
	bench.begin(graph,trails.global_transform,trails._sites)
	print("ROOT ",trails.to_local(graph.get_point_position(graph.get_closest_point(trails.global_position))), " TARGETS ",bench.goals," SITES ",trails._sites)
	for s in trails._sites:
		var entry: Vector3 = s.get("door",s.at)
		print("NEAR ",entry," ",trails.to_local(graph.get_point_position(graph.get_closest_point(trails.to_global(entry)))))
	print("NAVPHASE ",trails._plan, " ",trails._cursor)
	for building in tribe._shelters.get_children():
		var feet=vis.to_local(building.global_position)
		var floor_=preload("res://world/surface/gameplay_space.gd").floor_hit(vis, building.global_position,0.10,2.4)
		var gap=building.global_position.distance_to(floor_.position) if floor_.has("position") else 100.0
		print("HOUSE ",feet," gap ",gap)
		_expect(gap<0.15,"Floating building")
	print("BENCH ",vis._workshop.position," PLACES ",vis._ground_sites)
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
	await _frames(12)
	# Daylight comparison in this throwaway instance only, after confirmation and save.
	saves.autosave_enabled=false
	state.campaign.data.elapsed_seconds=1270.0
	await _frames(10)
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
	tribe.camera_rig.move_focus(tribe.anchor()-tribe._focus)
	tribe.camera_rig.tilt=68.0
	tribe.camera_rig.yaw=0.0
	tribe.camera_rig.current_zoom=24.0
	tribe.camera_rig.update_camera()
	await _frames(6)
	await _snap("12-Platz")
	var scout := Camera3D.new()
	scout.fov = 62.0
	scout.far = 6000.0
	current_scene.add_child(scout)
	scout.current = true
	for sample in [
		["13-Dorf", Vector3(3.55,0.93,8.35),Vector3(-3.6,0.6,2.1)],
		["14-Wiese",Vector3(10.0,0.8,-1.0),Vector3(18,0.15,10.0)],
		["15-Rand",Vector3(12.5,0.60,11.0),Vector3(5.5,0.25,4.0)],
		["16-Hain",Vector3(-12.0,1.3,-9.6),Vector3(-22.0,0.5,-18.0)],
	]:
		scout.global_position = trails.to_global(sample[1])
		scout.look_at(trails.to_global(sample[2]),trails.global_basis.y)
		await _frames(2)
		await _snap(sample[0])
	print("NAV ",tribe.navigation.is_ready()," ",tribe.navigation.graph.get_point_count())
	for n in vis.find_children("*","MultiMeshInstance3D",true,false):
		if n.multimesh: print("BATCH ",n.name," ",n.multimesh.instance_count)
	var meadow=current_scene.get_node_or_null("Nest/HomeMeadow")
	if meadow: print("MEADOW ",meadow._covered.size()," of ",meadow._roots.size())
	print("ACTIVITY ",tribe.navigation.is_ready(), " ",trails.connections, " lamps ",trails._lamps.size())
	print("FINAL ", state.current_phase," ",state.industrial_focus()," ",saves.last_error)

func _snap(name_: String) -> void:
	var args := OS.get_cmdline_user_args()
	if not "--capture-dir" in args: return
	RenderingServer.render_loop_enabled = true
	await process_frame
	await RenderingServer.frame_post_draw
	var picture: Image = root.get_texture().get_image()
	var fname := args[args.find("--capture-dir")+1].path_join(name_+".png")
	_expect(not picture.is_empty() and picture.save_png(fname)==OK, "No screenshot "+name_)
	print("SAVED ", name_)
	RenderingServer.render_loop_enabled = false
