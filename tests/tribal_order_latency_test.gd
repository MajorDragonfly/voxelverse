extends "tribal_age_test.gd"
## Actual writer/controller/GUI. Timings are observations, not a CI speed gate.
var samples: Array = []

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = SAVE
	var args := OS.get_cmdline_user_args()
	if "--capture" in args:
		capture_dir = args[args.find("--capture") + 1]
		DirAccess.make_dir_recursive_absolute(capture_dir)
	state.start_world_with_seed(15838)
	await process_frame
	_build_fixture()
	tribe = scene.get_node("Nest/Tribe")
	await _frames(25)
	_expect(home.establish_home().ok, "Cannot prepare command fixture.")
	await _frames(15)
	tribe.panel.open_confirmation()
	tribe.panel._confirm()
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 1200)
	if not tribe.is_active():
		_expect(false, "Tribe did not activate.")
		await _cleanup()
		_finish()
		return
	tribe.set_process(false)
	tribe.set_physics_process(false)
	tribe.select_all()
	var markers: Control = tribe.panel.get_node("VillageMarkers")
	_expect(markers.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Order feedback intercepts gameplay clicks.")
	# A label covered by the stock bar needs a new, visible click target.
	markers._scale = tribe.panel._scale_factor
	var bar := Rect2(18, 18, 430, 50)
	markers._used.assign([bar])
	var request := Rect2(180, 39, 130, 26)
	var resolved: Rect2 = markers._place_tag(request, true)
	_expect(resolved.has_area() and not resolved.intersects(bar), "A supply target is behind the stock bar.")
	_expect(not markers._place_tag(request, false).has_area(), "Resident labels cover the stock bar.")
	_expect(not markers._place_tag(Rect2(-300, 30, 90, 26), true).has_area(), "An offscreen resource keeps a hotspot.")
	markers._used.clear()
	var nodes: Array = tribe._visuals.get_children()
	var batch: MultiMeshInstance3D = tribe._visuals.get_node_or_null("VillageSupplies")
	_expect(batch != null and batch.multimesh.instance_count > 60, "Timber, stone and roots are not batched.")
	var trails: Node = tribe._visuals.get_node_or_null("VillageTrails")
	var revision: int = tribe._visuals.rebuild_count
	for index in range(100):
		tribe.select_member(str(tribe.village().members[0].id)) if index % 2 == 0 else tribe.select_all()
		var order: String = ["wood", "stone", "food", "wait", "resume"][index % 5]
		_expect(tribe.issue_order(order), "Command rejected: " + order)
		_expect(markers.route_ids == tribe.selected and markers.feedback_time > 0.0, "Order route and selection disagree.")
		samples.append({"order": tribe.last_order_metrics.duplicate(true), "save": saves.last_save_metrics.duplicate(true)})
		_expect(tribe.last_order_metrics.ok and saves.last_save_metrics.ok, "Successful command has failed timing receipt.")
		_expect(tribe.last_order_metrics.total_ms >= tribe.last_order_metrics.save_ms, "Command timing misses save work.")
		_expect(tribe._visuals.rebuild_count == revision and tribe._visuals.get_children() == nodes, "Pure assignment rebuilt unchanged village props.")
		var on_disk: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		var persisted: Array = Registry.active(on_disk.game_state).tribe.members
		for member_index in range(persisted.size()):
			for field: String in ["id", "order", "paused_order", "cargo", "stage", "construction_id", "profession", "workplace_id"]:
				_expect(persisted[member_index].get(field) == tribe.village().members[member_index].get(field), "Acknowledged command was not persisted: " + field)
		await process_frame
	# Source amounts remain visual inputs, even though commands no longer rebuild.
	tribe.village().deposits.wood.remaining -= 1
	tribe._visuals.rebuild(tribe.village())
	_expect(tribe._visuals.get_node_or_null("VillageTrails") == trails, "Resource change rebuilt the hamlet paths.")
	_expect(tribe._visuals.rebuild_count == revision + 1 and tribe._visuals.get_children() != nodes, "Changed resource amount did not refresh props.")
	var row: Dictionary = tribe.village().members[0]
	var shapes: Array = []
	for kind in ["wood", "stone", "water", "food"]:
		row.cargo = kind
		tribe._update_selection()
		var load_node: MultiMeshInstance3D = tribe.actors[row.id].get_node("TribeCargo")
		_expect(load_node.visible and load_node.multimesh.instance_count > 1 and not load_node.multimesh in shapes,
				"Carried resource lacks a distinct load: " + kind)
		shapes.append(load_node.multimesh)
	row.cargo = ""
	tribe._update_selection()
	_expect(not tribe.actors[row.id].get_node("TribeCargo").visible, "Delivered cargo remains visible.")
	row.cargo = "wood"
	row.stage = "return"
	tribe._update_selection()
	_expect(tribe.actors[row.id].get_node("TribeCargo").multimesh == shapes[0], "Carrier geometry rebuilt for the same load.")
	_expect(saves.save_now(), "Cannot save transport fixture.")
	var before: Dictionary = tribe.village().duplicate(true)
	var bytes: String = FileAccess.get_file_as_string(SAVE)
	var blocked := FileAccess.open("user://orders-blocked", FileAccess.WRITE)
	blocked.store_string("file, not directory")
	blocked.close()
	saves.save_path = "user://orders-blocked/save.json"
	markers.feedback_time = 0.0
	_expect(not tribe.issue_order("stone"), "Blocked save accepted a command.")
	_expect(markers.feedback_time == 0.0 and markers.receipts.is_empty(), "Failed order received a route or delivery receipt.")
	_expect(tribe.village() == before and FileAccess.get_file_as_string(SAVE) == bytes, "Failed command changed state, cargo or saved bytes.")
	_expect(not tribe.last_order_metrics.ok and not saves.last_save_metrics.ok, "Failed write reported successful timing receipt.")
	# The real panel uses the worker only in an active game session. Force
	# an error after dispatch, then click during a prior autosave.
	var was_active: bool = saves.session_active
	saves.session_active = true
	var sequence: int = tribe._order_sequence
	tribe.panel._buttons.stone.pressed.emit()
	_expect(tribe.gathering_pending and saves.background_save_pending() and tribe._order_sequence == sequence, "Click blocked or acknowledged the write early.")
	_expect(not tribe.is_active() and tribe.can_move_camera(), "Pending write left workers active or blocked camera input.")
	var live_map: Node = get_first_node_in_group(&"minimap_hud")
	_expect(live_map != null and live_map._tribe_rig() == tribe.camera_rig, "The camera toolbar disappears during a pending order.")
	var zoom_before: float = tribe._zoom
	tribe.zoom(-2.0)
	_expect(tribe._zoom < zoom_before, "Wheel did not respond during write.")
	tribe.zoom(2.0)
	await _until(func() -> bool: return not tribe.gathering_pending, 300)
	_expect(tribe._order_sequence == sequence + 1 and not tribe.last_order_metrics.ok and tribe.is_active(), "Asynchronous rejection did not finish once.")
	_expect(tribe.village() == before and FileAccess.get_file_as_string(SAVE) == bytes and markers.feedback_time == 0.0, "Failed write lost cargo, changed disk or displayed success.")
	saves.save_path = SAVE
	_expect(saves.request_background_save(), "Could not start earlier save.")
	tribe.panel._buttons.stone.pressed.emit()
	_expect(tribe.gathering_pending and tribe.village() == before, "Panel raced the existing writer.")
	await _until(func() -> bool: return not tribe.gathering_pending, 300)
	_expect(tribe.last_order_metrics.ok and not saves.background_save_pending() and tribe._order_sequence == sequence + 2, "Queued panel action did not finish exactly once.")
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	var saved: Array = Registry.active(file.game_state).tribe.members
	_expect(saved.all(func(m: Dictionary) -> bool: return m.order == "stone") and saved[0].cargo == "wood" and markers.feedback_time > 0.0, "Confirmed action not durable or transport cargo lost.")
	# Both compact and map controls share the existing durable command path.
	await _click(tribe.panel._collapse)
	var quick: Control = tribe.panel._quick
	await _frames(4)
	_expect(quick.is_visible_in_tree() and not tribe.panel._hud_content.visible, "Quick orders did not replace the expanded controls.")
	_expect(quick.residents.size() == saved.size() and quick.buttons.size() == 6, "Quick bar is missing controls.")
	for key: int in [KEY_1, KEY_2, KEY_0]:
		var press := InputEventKey.new()
		press.pressed = true
		press.keycode = key
		press.physical_keycode = key
		press.shift_pressed = key == KEY_2
		root.push_input(press, true)
		press = press.duplicate()
		press.pressed = false
		root.push_input(press, true)
		await _frames(3)
		_expect(tribe.selected.size() == (saved.size() if key == KEY_0 else key - KEY_0), "Number selection failed: " + str(key))
	await _click(quick.residents[saved[0].id])
	_expect(tribe.selected == [saved[0].id], "Quick bar selected the wrong resident.")
	_expect(quick._meters.is_visible_in_tree() and quick._amounts.food.text == "%d%%" % roundi(saved[0].hunger) and tribe.panel._compact_title.text == saved[0].name, "Quick orders lost live needs or the individual name.")
	var title: Label = tribe.panel._compact_title
	_expect(title.is_visible_in_tree() and title.get_visible_line_count() > 0 and title.size.x > 45.0, "Quick title contains text but has no painted line.")
	await _click(quick.buttons.wood)
	await _until(func() -> bool: return not tribe.gathering_pending, 900)
	file = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	saved = Registry.active(file.game_state).tribe.members
	_expect(tribe.last_order_metrics.ok and saved[0].order == "wood" and saved[1].order == "stone", "Quick order changed unselected residents or was lost.")
	for action: String in ["wait", "resume"]:
		await _click(quick.buttons[action])
		await _until(func() -> bool: return not tribe.gathering_pending, 900)
		file = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		saved = Registry.active(file.game_state).tribe.members
		_expect(tribe.last_order_metrics.ok and saved[0].order == ("wait" if action == "wait" else "wood") and saved[0].cargo == "wood", "Wait / resume interrupted the carrier.")
	var previous := saved.duplicate(true)
	saves.save_path = "user://orders-blocked/save.json"
	tribe.request_panel_order("move", tribe.anchor() + Vector3(1, 0, 0))
	await _until(func() -> bool: return not tribe.gathering_pending, 900)
	_expect(not tribe.gathering_pending and not tribe.last_order_metrics.ok and tribe.member_record(saved[0].id).order == "wood", "Failed movement was accepted or not restored.")
	saves.save_path = SAVE
	tribe.request_panel_order("move", tribe.anchor() + Vector3(1, 0, 0))
	_expect(tribe.gathering_pending and tribe.can_move_camera(), "Movement blocked input until write completion.")
	_expect(quick.buttons.wood.disabled, "A second order is possible during a pending move.")
	await _until(func() -> bool: return not tribe.gathering_pending, 900)
	file = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	saved = Registry.active(file.game_state).tribe.members
	_expect(tribe.last_order_metrics.ok and saved[0].order == "move" and saved[0].cargo == "wood" and saved[1] == previous[1], "Moving a carrier changed cargo or neighbours.")
	await _click(tribe.panel._collapse)
	_expect(not quick.visible and tribe.panel._hud_content.visible, "Could not return from compact orders.")
	saves.session_active = was_active
	_expect(saves.load_now(), "Saved command cannot reload.")
	tribe.set_process(true)
	tribe.set_physics_process(true)
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 1200)
	_expect(tribe.is_active(), "Reloaded command did not reactivate the controller.")
	tribe.set_process(false)
	tribe.set_physics_process(false)
	_expect(tribe.village().members[0].cargo == "wood", "Reload lost carried material.")
	tribe.select_all()
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1920, 1080)
	root.get_node("DisplaySettings").ui_scale = 1.0
	tribe.panel._tabs.current_tab = 0
	tribe.panel.refresh()
	await _frames(8)
	print("TRIBAL_COMPACT_HUD ", JSON.stringify({"resolution": [1920, 1080], "height": _physical_rect(tribe.panel._hud).size.y, "ui_scale": 1.0}))
	_expect(_physical_rect(tribe.panel._hud).size.y <= 324, "Standard commands exceed 30% of the 1080p screen.")
	_expect(_physical_rect(tribe.panel._hud).size.x <= 660, "Everyday commands fill the whole screen width.")
	var map: Node = get_first_node_in_group(&"minimap_hud")
	var vitals: Control = player.find_child("CompactVitals", true, false)
	var progression: Control = player.find_child("ProgressionDock", true, false)
	var occupied := _physical_rect(tribe.panel._hud).get_area() + _physical_rect(map._panel).get_area() + _physical_rect(vitals).get_area() + _physical_rect(progression).get_area()
	_expect(occupied <= 1920.0 * 1080.0 * 0.30, "Default HUD leaves less than 70% of the 1080p view unobstructed.")
	for kind: String in ["wood", "stone", "food", "water"]:
		var action: Button = tribe.panel._buttons[kind]
		_expect(action.is_visible_in_tree() and _physical_rect(tribe.panel._scroll).grow(1).encloses(_physical_rect(action)),
			"Everyday order needs scrolling on first open: " + kind)
		var label: Label = tribe.panel._stock_labels[kind]
		_expect(label.visible and label.text.contains(str(int(tribe.village().stock[kind]))) and label.tooltip_text.contains("/"), "Stored resource or available/reserved detail missing: " + kind)
	_expect(not tribe.panel._construction.is_visible_in_tree(), "Construction details occupy the everyday command view.")
	_expect(not tribe.panel._buttons.tool.is_visible_in_tree(), "Build actions were not separated from everyday orders.")
	await _capture("m6-compact-orders")
	for resource: String in ["wood", "stone"]:
		tribe.village().deposits[resource].remaining -= 10 - tribe.village().stock[resource]
		tribe.village().stock[resource] = 10
	await _click(tribe.panel._buttons.tool)
	_expect(tribe.village().project.get("kind") == "tool", "Build tab failed to issue a real command.")
	_expect(tribe.panel._construction.is_visible_in_tree(), "Active construction details are inaccessible.")
	await _capture("m6-construction-details")
	print("TRIBAL_ORDER_METRICS ", JSON.stringify({"target_pc_acceptance": false, "samples": samples}))
	await _cleanup()
	_finish()
