extends "tribal_playtest_test.gd"
## The public sphere entry, with a real camera ray and radial building frame.
const Space = preload("res://world/surface/gameplay_space.gd")

func _run() -> void:
	flow = root.get_node("SessionFlow")
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1920, 1080)
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	_expect(Playtest.start(flow), "Cannot start sphere preview test.")
	await _until(func() -> bool:
		var t: Node = current_scene.get_node_or_null("Nest/Tribe")
		return t != null and t.panel.confirmation_open, 90000)
	var tribe: Node = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null or not tribe.panel.confirmation_open:
		_expect(false, "Sphere tribal setup did not complete.")
		await _finish()
		return
	saves.autosave_enabled = false
	tribe.panel.confirm.pressed.emit()
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 20000)
	_expect(tribe.is_active(), "Sphere tribe did not activate.")
	if not tribe.is_active():
		await _finish()
		return
	tribe.set_process(false)
	tribe.set_physics_process(false)
	var data: Dictionary = tribe.village()
	tribe.select_all()
	var panel: Node = tribe.panel
	_check_stale_break(tribe, data, panel)
	panel.open_construction()
	for frame in 5: await process_frame
	_expect(panel._camp_plan.is_visible_in_tree() and not panel._housing_technology_status.visible and not panel._storage_technology_status.visible, "Early camp shows later technologies or lacks its guide")
	panel._camp_choices.tent.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	root.push_input(key, true)
	var release := key.duplicate()
	release.pressed = false
	root.push_input(release, true)
	await process_frame
	_expect(panel._camp_choices.tent.button_pressed and panel._camp_kind == "tent", "Keyboard did not select the tent")
	_expect(panel._camp_order == "wood" and data.project.is_empty(), "Planning a tent placed a building or skipped early tools")
	var plan: Dictionary = data.duplicate(true)
	var housing = preload("res://world/tribe/village_housing.gd")
	var recipes: Dictionary = preload("res://world/tribe/tribe_state.gd").order_costs(data)
	_expect(panel._camp_switch.is_visible_in_tree() and not panel._camp_switch.disabled, "No well or garden guide before the fourth bed")
	panel._camp_switch.grab_focus()
	root.push_input(key.duplicate(), true)
	root.push_input(release.duplicate(), true)
	for frame in 5: await process_frame
	_expect(panel._camp_choices.well.is_visible_in_tree() and panel._camp_choices.well.button_pressed and not panel._camp_provision.visible and panel._camp_order == "wood", "Early water plan skipped tools or offered automatic supply")
	plan.tools = 1
	plan.stock.wood = 3
	plan.stock.stone = 2
	panel._refresh_camp_plan(plan)
	_expect(panel._camp_order == "well" and not panel._camp_step.disabled, "Well construction still gated on beds")
	panel._refresh_camp_plan(data)
	panel._camp_choices.garden.pressed.emit()
	_expect(panel._camp_choices.garden.button_pressed and panel._camp_order == "wood", "Garden plan did not start with the actual recipe")
	panel._scroll.ensure_control_visible(panel._camp_switch)
	for frame in 4: await process_frame
	await _click_camp(panel._camp_switch)
	_expect(panel._camp_choices.tent.button_pressed and panel._camp_choices.tent.is_visible_in_tree() and not panel._camp_choices.well.visible, "Returning to shelters lost the tent plan")
	plan = data.duplicate(true)
	plan.stock.wood = 1.0 # JSON saves load numeric stock as floats.
	for m: Dictionary in plan.members:
		m.merge({"cargo": "wood", "stage": "return", "order": "wood", "blocked": false}, true)
	plan.members[0].order = "wait"
	plan.members[1].blocked = true
	panel._refresh_camp_plan(plan)
	_expect(housing.camp_incoming(plan, "wood") == 1 and not panel._camp_step.disabled, "Stopped or blocked carriers hid a real shortage")
	plan.members[1].blocked = false
	var pending: Dictionary = plan.duplicate(true)
	panel._refresh_camp_plan(plan)
	_expect(panel._camp_order == "wood" and panel._camp_step.disabled and "1" in panel._camp_step.text and "3" in panel._camp_step.text and "1.0" not in panel._camp_step.text and plan == pending, "Returns spent before arrival or duplicated")
	plan.members[1].construction_id = "other"
	_expect(housing.camp_incoming(plan, "wood") == 1, "Reserved material was counted as a delivery to storage")
	plan = data.duplicate(true)
	plan.stock.wood = 3
	_expect(housing.camp_order(plan, "tent", recipes).order == "flint", "Tool guide skipped flint")
	var sources = preload("res://world/tribe/local_resource_source_model.gd")
	var areas: Node = tribe.resource_areas
	plan.economy.erase(sources.FIELD)
	var before_search: Dictionary = plan.duplicate(true)
	var prior := [areas._source_village, areas._source_cursor, areas._source_failed]
	areas._source_village = plan.id
	areas._source_cursor = 28
	areas._source_failed = false
	panel._refresh_camp_plan(plan)
	_expect(panel._camp_order == "flint" and panel._camp_step.disabled and "28/81" in panel._camp_step.text and plan == before_search, "Camp offered an uncommitted flint route")
	areas._source_failed = true
	panel._refresh_camp_plan(plan)
	_expect(panel._camp_order == "retry_search" and not panel._camp_step.disabled, "Failed source save left a permanently locked plan")
	var other: Dictionary = plan.duplicate(true)
	other.id += "_different"
	_expect(not areas.source_search(other).failed and areas.source_search(other).checked == 0, "Village switch inherited a failed scan")
	sources.install(plan)
	panel._refresh_camp_plan(plan)
	_expect(areas.source_search(plan).is_empty() and panel._camp_order == "flint" and "28/81" not in panel._camp_step.text, "Completed source bank still shows an old scan")
	areas._source_village = prior[0]
	areas._source_cursor = prior[1]
	areas._source_failed = prior[2]
	var lone: Dictionary = plan.duplicate(true)
	var first: Dictionary = lone.members[0]
	first.merge({"order": "flint", "stage": "return", "cargo": "flint"}, true)
	tribe.select_member(first.id)
	panel._refresh_camp_plan(lone)
	_expect(panel._camp_step.disabled and panel._camp_step.text.contains("0"), "The lone carrier was offered a second trip before the first delivery")
	tribe.select_all()
	panel._refresh_camp_plan(lone)
	_expect(not panel._camp_step.disabled, "A separate resident cannot take the second trip")
	tribe.select_member(first.id)
	first.order = "wait"
	panel._refresh_camp_plan(lone)
	_expect(not panel._camp_step.disabled, "An interrupted delivery cannot be resumed")
	first.merge({"order": "flint", "stage": "outbound", "cargo": ""}, true)
	lone.stock.flint = 1.0
	panel._refresh_camp_plan(lone)
	_expect(not panel._camp_step.disabled and panel._camp_step.text == panel.Text.text("CAMP_FLINT_SECOND"), "No follow-up for a single collector after delivery")
	tribe.select_all()
	plan.stock.flint = 2
	_expect(housing.camp_order(plan, "tent", recipes).order == "tool", "Tool guide missed a complete recipe")
	plan.tools = 1
	plan.stock.stone = 1
	_expect(housing.camp_order(plan, "tent", recipes).order == "fiberbed", "Tent guide skipped the fiber bed")
	plan.economy.stations.fiberbed = {}
	_expect(housing.camp_order(plan, "tent", recipes).order == "fiber", "Tent guide missed fiber gathering")
	plan.stock.fiber = 2
	_expect(housing.camp_order(plan, "tent", recipes).order == "tent", "Tent order did not become ready")
	plan.stock.wood = 4
	plan.stock.stone = 2
	_expect(housing.camp_order(plan, "garden", recipes).order == "garden" and housing.camp_order(plan, "well", recipes).order == "well", "Garden or well skipped")
	plan.garden = 1
	plan.economy.stations.well = {}
	_expect(housing.camp_order(plan, "forester", recipes).order == "forester" and housing.camp_order(plan, "quarry", recipes).order == "quarry", "Trade plan missed affordable workplaces")
	_expect(housing.camp_order(plan, "fiberbed", recipes).is_empty(), "Trade plan offered a duplicate fiber bed")
	plan.stock.wood = 2
	var work_step: Dictionary = housing.camp_order(plan, "forester", recipes)
	_expect(work_step.order == "wood" and work_step.missing == 2, "Trade plan skipped missing wood")
	plan.stock.wood = 4
	_expect(housing.camp_order(plan, "garden", recipes).order == "food" and housing.camp_order(plan, "well", recipes).order == "water", "Finished supply sites still offered construction")
	plan.housing.homes = [{"kind": "hut"}, {"kind": "tent"}, {"kind": "tent"}]
	panel._refresh_camp_plan(plan)
	_expect(panel._camp_choices.garden.visible and not panel._camp_choices.hut.visible and panel._camp_order == "food", "After four beds the guide did not switch to supply")
	_expect(panel._camp_provision.visible and "41" in panel._camp_beds.text, "No combined order or first harvest count")
	plan.deposits.food.remaining = 7
	panel._refresh_camp_plan(plan)
	_expect("20" in panel._camp_beds.text, "Camp did not show time until first growth")
	plan.grown = 1
	panel._refresh_camp_plan(plan)
	_expect("180" in panel._camp_beds.text, "Camp did not return to measured supply")
	_expect(panel._camp_switch.visible and panel._camp_growth.visible and "8" in panel._camp_growth.text, "Fourth bed hid the shelter plan or the next resident's reserve")
	var ready: Dictionary = plan.duplicate(true)
	ready.stock.food = 8
	ready.stock.water = 8
	for resident: Dictionary in ready.members:
		resident.hunger = 60.0
		resident.hydration = 60.0
	ready.housing.clock = 61.2
	var pending_growth: Dictionary = ready.duplicate(true)
	panel._refresh_camp_plan(ready)
	_expect("29" in panel._camp_growth.text and ready == pending_growth, "Growth hint changed the simulation or rounded down")
	_expect(housing.growth_blocker(ready, 6) == "Dein Stamm zählt sechs Bewohner.", "Displayed local growth despite a full population across settlements")
	ready.housing.clock = housing.GROW_SECONDS
	_expect(tribe.growth_blocker(ready) == tribe.GROWTH_ENTRANCE, "Blocked entrance left the timer at zero")
	tribe._growth_retry = 1.0
	_expect(tribe.growth_blocker(ready) == tribe.ECONOMY_SAVE_FAILURE, "Failed resident save reported an obstructed entrance")
	tribe._growth_retry = 0.0
	# The real button reads the active village. Keep this view-only fixture
	# synchronous and restore the original homes before simulation resumes.
	var homes: Array = data.housing.homes
	data.housing.homes = ready.housing.homes
	var at_four: Dictionary = data.duplicate(true)
	panel._camp_switch.pressed.emit()
	panel._refresh_camp_plan(data)
	_expect(panel._camp_choices.tent.visible and "4" in panel._camp_beds.text and "6" in panel._camp_beds.text and data == at_four, "Could not return to housing after the fourth bed")
	data.housing.homes.append({"kind": "tent"})
	panel._refresh_camp_plan(data)
	_expect(panel._camp_choices.tent.visible and "5" in panel._camp_beds.text, "Fifth bed reset the chosen plan")
	data.housing.homes.append({"kind": "tent"})
	panel._refresh_camp_plan(data)
	_expect(not panel._camp_switch.visible and panel._camp_choices.well.visible and not panel._camp_choices.hut.visible, "Camp still proposed more beds after six")
	data.housing.homes = homes
	panel._refresh_camp_plan(data)
	plan.members[1].order = "wait"
	plan.members[1].hydration = 22.0
	var waiting: Dictionary = plan.duplicate(true)
	panel._refresh_camp_plan(plan)
	_expect(panel._camp_need.visible and panel._waiting_id == plan.members[1].id and plan.members[1].name in panel._camp_need.text and plan == waiting, "Thirsty waiting resident was not identified without issuing orders")
	panel._refresh_camp_plan(data)
	_expect(not panel._camp_need.visible, "Stale resident hint after switching villages")
	_expect(not panel._camp_provision.visible, "Automatic provisioning shown before the village was ready")
	plan.project = {"kind": "garden"}
	_expect(housing.camp_order(plan, "tent", recipes).is_empty(), "Guide replaced an active project")
	data.tools = 1
	for resource: String in ["wood", "stone"]:
		data.deposits[resource].remaining = 0
		data.stock[resource] = 16
	_expect(saves.save_now(), "Sphere preview fixture does not conserve resources: " + saves.last_error)
	var before: Dictionary = data.duplicate(true)
	var bytes: String = FileAccess.get_file_as_string(saves.save_path)
	tribe.select_all()
	panel._scroll.ensure_control_visible(panel._camp_choices.hut)
	for frame in 4: await process_frame
	await _click_camp(panel._camp_choices.hut)
	_expect(panel._camp_order == "hut", "Changing shelter did not recompute costs")
	panel._scroll.ensure_control_visible(panel._camp_step)
	for frame in 4: await process_frame
	await _click_camp(panel._camp_step)
	_expect(tribe.placement == "hut", "Camp button did not start ordinary sphere hut placement")
	var point: Vector3 = Vector3.INF
	for saved_site: Variant in data.sites:
		var candidate: Vector3 = Space.resolve(tribe, saved_site)
		var hit: Dictionary = tribe.ground_hit(tribe.camera.unproject_position(candidate))
		if not hit.is_empty() and tribe.placement_check("hut", hit.position).ok:
			point = hit.position
			break
	_expect(point.is_finite(), "No reachable sphere site found through the camera ray.")
	if point.is_finite():
		var motion := InputEventMouseMotion.new()
		motion.position = tribe.camera.unproject_position(point)
		root.push_input(motion, true)
		for frame in range(12):
			await physics_frame
			await process_frame
		var ghost: Node3D = tribe.building_preview
		_expect(ghost.visible and ghost.result.get("ok", false), "Sphere pointer has no valid preview: " + str(ghost.result))
		_expect(ghost.global_basis.y.dot(Space.up(tribe, ghost.global_position)) > 0.9999, "Ghost does not follow the planetary surface normal.")
		_expect(ghost.global_position.distance_to(tribe.navigation.snap(point)) < 0.02, "Sphere ghost differs from actual placement snapping.")
		_expect(data == before and FileAccess.get_file_as_string(saves.save_path) == bytes, "Sphere preview mutated the campaign.")
		var args: PackedStringArray = OS.get_cmdline_user_args()
		if "--capture" in args:
			var directory: String = args[args.find("--capture") + 1]
			DirAccess.make_dir_recursive_absolute(directory)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(directory.path_join("placement-sphere-free.png"))
	if failures.is_empty(): print("TRIBAL_PREVIEW_WORLD_PASSED")
	await _finish()

func _check_stale_break(host: Node, data: Dictionary, panel: Node) -> void:
	var members: Array = data.members
	var stock: Dictionary = data.stock
	data.members = members.duplicate(true)
	data.stock = stock.duplicate()
	data.stock.water = 1
	for member: Dictionary in data.members: member.hydration = 90.0
	var thirsty: Dictionary = data.members[1]
	thirsty.hydration = 15.0
	panel._collapsed = false
	panel._tabs.current_tab = panel._tabs.get_tab_idx_from_control(panel._orders_page)
	panel.refresh()
	var button: Button = panel._waiting_buttons.drink
	_expect(button.is_visible_in_tree() and not button.disabled and button.get_meta("residents") == [thirsty.id], "Missing break for the waiting resident")
	button.button_down.emit()
	thirsty.hydration = 90.0
	data.members[2].hydration = 15.0
	var original := data.duplicate(true)
	button.pressed.emit()
	_expect(data == original and button.get_meta("residents") == [data.members[2].id], "Stale button sent a different resident")
	data.members = members
	data.stock = stock
	panel.refresh()

func _click_camp(button: Button) -> void:
	var center := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = center
	root.push_input(move, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = center
		click.pressed = pressed
		root.push_input(click, true)
		await process_frame
