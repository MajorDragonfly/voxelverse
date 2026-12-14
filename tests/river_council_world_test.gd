extends "res://tests/regional_market_world_test.gd"
## Play from first contact through two orders. The same isolated phase handoff
## as the market test, followed by a real new process on trip two of three.
const Council = Neighbor.Barter.Council

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--capture-dir" in args:
		capture_dir = args[args.find("--capture-dir") + 1]
		DirAccess.make_dir_recursive_absolute(capture_dir)
		capture_on_demand = true
		RenderingServer.render_loop_enabled = false
		root.disable_3d = true
	await super._run()

func _snapshot(label: String) -> void:
	if capture_dir.is_empty(): return
	await _frames(4)
	RenderingServer.force_draw(false, 0.016)
	RenderingServer.force_draw(false, 0.016)
	await _capture(label)

func _open() -> Node:
	var page: Node = tribe.panel._neighbors
	tribe.panel.refresh()
	await _click(page.council_button)
	await _frames(5)
	var panel: Node = page.council
	_expect(is_instance_valid(panel) and panel.is_open and paused, "Council failed to pause")
	return panel

func _choose(panel: Node, id: String) -> void:
	var button: Button = panel.find_child(id, true, false)
	_expect(is_instance_valid(button) and not button.disabled, "Unavailable command " + id)
	if not failures.is_empty(): return
	await _show_in_scroll(panel._scroll, button)
	await _click(button)
	await _frames(4)

func _reject_save(action: String, trips: int, id: String) -> void:
	var original: Dictionary = tribe.neighbors.data().duplicate(true)
	var village: Dictionary = tribe.village().duplicate(true)
	var path: String = saves.save_path
	var disk := FileAccess.get_file_as_string(path)
	saves.save_path = "user://missing-council-parent/rejected.json"
	var result: Dictionary = tribe.neighbors.council_result(action, trips, id)
	saves.save_path = path
	_expect(not result.ok and result.code.ends_with("save_failed") and tribe.neighbors.data() == original and tribe.village() == village and FileAccess.get_file_as_string(path) == disk, "Council save was not atomic " + str(result))

func _first_market() -> void:
	await _prepare_market()
	if not failures.is_empty(): return
	var page: Node = tribe.panel._neighbors
	var courier: String = tribe.village().members[1].id
	_expect(not page.council_button.visible, "Unsigned market exposed the council")
	await _click(page.market_button)
	_expect(Neighbor.Barter.signed(tribe.neighbors.data()) and not tribe.neighbors.council_result("ally").ok, "Premature alliance")
	_reject_save("food", 2, courier)
	if not failures.is_empty(): return
	var panel := await _open()
	if not failures.is_empty(): return
	var before: Dictionary = tribe.neighbors.data().duplicate(true)
	_expect(panel._chosen_id() == courier and not tribe.neighbors.council_result("food", 2, courier).ok, "Selection or pause not respected")
	await _choose(panel, "CouncilWood")
	_expect(panel._submit.disabled, "Last trade unit left unprotected")
	await _choose(panel, "CouncilFood")
	await _choose(panel, "CouncilMore")
	_expect(panel._trips == 2 and panel._plus.disabled and tribe.neighbors.data() == before, "Preview changed the market")
	root.get_node("LocaleManager")._apply("en")
	await _frames(5)
	_expect("courier" in panel._submit.text and panel._trips == 2 and panel._chosen_id() == courier and paused, "Translation reset the live choice")
	root.get_node("LocaleManager")._apply("de")
	await _frames(5)
	_expect("Auftrag" in panel._submit.text and panel._trips == 2 and panel._chosen_id() == courier and paused, "Cannot switch back without leaving the council")
	await _snapshot("01-Flussrat")
	await _key(KEY_ESCAPE)
	await _frames(5)
	_expect(not paused and not panel.is_open and tribe.neighbors.data().barter == before.barter, "Esc dispatched an order")
	if not failures.is_empty(): return
	# Slow only this short outbound leg to make mouse navigation deterministic.
	Engine.time_scale = 0.1
	panel = await _open()
	if not failures.is_empty(): return
	await _choose(panel, "CouncilMore")
	await _choose(panel, "CouncilSend")
	if not failures.is_empty(): return
	panel = await _open()
	if not failures.is_empty(): return
	await _snapshot("02-Bote")
	var selection: Array = tribe.selected.duplicate()
	await _choose(panel, "CouncilLocate")
	_expect(tribe.panel.get_node("VillageMarkers").route_ids == [courier] and tribe.selected == selection, "Cannot find active courier without changing selection")
	if not failures.is_empty(): return
	panel = await _open()
	if not failures.is_empty(): return
	await _choose(panel, "CouncilRecall")
	Engine.time_scale = 3.0
	if not failures.is_empty(): return
	await _until(func() -> bool: return not Neighbor.Barter.active(tribe.neighbors.data()), 650)
	_expect(tribe.neighbors.data().stock == before.stock and not Council.facts(tribe.neighbors.data().barter).food and tribe.member_record(courier).cargo == "", "Real outbound recall failed")
	if not failures.is_empty(): return
	var counter: int = tribe.neighbors.props.get_node("RiverMarket").get_instance_id()
	for reverse in [false, true]:
		panel = await _open()
		if not failures.is_empty(): return
		await _choose(panel, "CouncilWood" if reverse else "CouncilFood")
		await _choose(panel, "CouncilMore")
		if reverse: await _snapshot("02-Gegenhandel")
		await _choose(panel, "CouncilSend")
		if not failures.is_empty(): return
		var data: Dictionary = tribe.neighbors.data()
		_expect(not paused and data.barter.carrier == courier and Council.facts(data.barter).amount == 2, "Contract did not start " + tribe.status + saves.last_error)
		if not failures.is_empty(): return
		await _until(func() -> bool: return Council.facts(data.barter).done == 1, 950)
		_expect(Council.facts(data.barter).done == 1 and not Council.facts(data.barter)["wood" if reverse else "food"], "Partial order was sealed")
		await _until(func() -> bool: return not Neighbor.Barter.active(data), 950)
		_expect(Council.facts(data.barter)["wood" if reverse else "food"] and tribe.member_record(courier).cargo == "", "Real order stalled " + str(data.barter))
		if not failures.is_empty(): return
		_check_stalls()
		_expect(tribe.neighbors.props.get_node("RiverMarket").get_instance_id() == counter, "Trade rebuilt the counter")
		print("COUNCIL_WORLD delivered ", data.stock)
	_reject_save("ally", 0, "")
	if not failures.is_empty(): return
	panel = await _open()
	if not failures.is_empty(): return
	await _snapshot("03-Abkommen")
	await _choose(panel, "CouncilAlly")
	var neighbor: Dictionary = tribe.neighbors.data()
	var stage := Medieval.Civilization.describe(state.campaign.data, tribe.village().body_id, 2, 3)
	var treaty: Dictionary = stage.requirements.filter(func(r: Dictionary) -> bool: return r.id == "institutions")[0]
	_expect(treaty.met and "Flussbund" in treaty.progress.text and not stage.available, "Alliance advanced or invalidated the era")
	_expect(Council.allied(neighbor.barter) and tribe.neighbors.props.get_child_count() == 1, "Flags missing or unbatched")
	_expect(tribe.neighbors.props.has_node("RiverMarket/Lanterns"), "Alliance not visible at night")
	if not failures.is_empty(): return
	root.get_node("LocaleManager")._apply("en")
	panel = await _open()
	if not failures.is_empty(): return
	var settings: Node = root.get_node("DisplaySettings")
	var previous_scale: float = settings.ui_scale
	settings.ui_scale = 1.5
	root.size = Vector2i(800, 600)
	await _frames(10)
	_expect("courier" in panel._submit.text and _physical_rect(panel._frame).size.x <= 800 and panel._split.vertical, "English or compact layout failed")
	await _show_in_scroll(panel._scroll, panel._submit)
	_expect(_physical_rect(panel._scroll).grow(1.0).encloses(_physical_rect(panel._submit)), "Small screen cannot reach submit")
	await _snapshot("04-Compact")
	settings.ui_scale = previous_scale
	await _frames(8)
	panel._scroll.scroll_vertical = 0
	await _snapshot("04-English")
	await _click(panel._close)
	await _frames(6)
	root.size = Vector2i(1280, 800)
	root.get_node("LocaleManager")._apply("de")
	await _frames(8)
	if not failures.is_empty(): return
	panel = await _open()
	if not failures.is_empty(): return
	await _choose(panel, "CouncilFood")
	await _choose(panel, "CouncilMore")
	await _choose(panel, "CouncilMore")
	_expect(panel._trips == 3 and panel._plus.disabled, "Alliance did not unlock the final unit")
	await _snapshot("05-Flussbund")
	var wood: int = tribe.village().stock.wood
	var food: int = tribe.village().stock.food
	await _choose(panel, "CouncilSend")
	if not failures.is_empty(): return
	await _until(func() -> bool: return neighbor.barter.leg == "inbound" and Council.facts(neighbor.barter).done == 1, 1600)
	paused = true
	_expect(Council.facts(neighbor.barter).done == 1 and tribe.member_record(courier).cargo == "food" and tribe.village().stock.food == food + 1, "Trip two has no cargo or was paid early")
	_expect(saves.save_now(), "Cannot save during second trip " + saves.last_error)
	_expect(Atomic.write(EXPECTED, {"path":saves.save_path, "id":Council.record(neighbor.barter).id, "wood":wood, "food":food, "courier":courier, "campaign":state.campaign.data.id}, false) == OK, "Could not write cold expectation")
	if not failures.is_empty(): return
	flow.return_to_title()
	await scene_changed
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--market-restart"])
	var exit_code := OS.execute(OS.get_executable_path(), args, output, true)
	_expect(exit_code == 0 and str(output).contains("COUNCIL_COLD_PASSED") and not str(output).contains("SCRIPT ERROR"), "Council cold process " + str(output))
	if failures.is_empty(): print("RIVER_COUNCIL_PASSED")

func _check_stalls() -> void:
	var partner: Node = tribe.neighbors
	var allied := Council.allied(partner.data().barter)
	_expect(partner.props.has_node("RiverMarket/Lanterns") == allied, "Expected lanterns only on allied market")
	var frame: Transform3D = partner.props.global_transform.affine_inverse()
	for index in 2:
		var id: String = partner.data().members[index].id
		var actual: Vector3 = frame * partner.actors[id].global_position
		var side := -1.0 if index == 0 else 1.0
		_expect(actual.x * side > 2.0 and not partner.data().members[index].blocked, "Trader clipped through counter or stalled " + str(actual))
	_expect(Neighbor.validate(partner.data(), tribe.village(), state.campaign.data).is_empty(), "Invalid trader positions")

func _restart_market() -> void:
	var expected := Atomic.parse_dictionary(FileAccess.get_file_as_string(EXPECTED))
	await flow.load_game(expected.path)
	if not await _wait_for_village(false): return
	_expect(state.current_phase == 2 and state.campaign.data.id == expected.campaign, "Restart replaced phase or campaign")
	var neighbor: Dictionary = tribe.neighbors.data()
	await _until(func() -> bool: return not Neighbor.Barter.active(neighbor), 1800)
	_expect(Council.record(neighbor.barter).id == expected.id and Council.allied(neighbor.barter) and Council.order(neighbor.barter).is_empty(), "Restart lost alliance or left a queued order")
	_expect(tribe.village().stock.wood == expected.wood - 3 and tribe.village().stock.food == expected.food + 3 and tribe.member_record(expected.courier).cargo == "", "Restart lost or duplicated a trip")
	_expect(neighbor.stock.wood == 4 and neighbor.stock.food == 0, "Incorrect stock " + str(neighbor.stock))
	_expect(Neighbor.Barter.signed(neighbor) and tribe.neighbors.props.has_node("RiverMarket"), "Signed stall missing on reload")
	_check_stalls()
	_expect(saves.save_now(), "Final delivery invalidated the campaign " + saves.last_error)
	if failures.is_empty(): print("COUNCIL_COLD_PASSED")
