extends "res://tests/epoch_research_test.gd"
## Real campaign, home, founding, couriers and both chapter dialogs. The long
## economic prerequisites use the same bounded fixtures as epoch_research_test.
const Sites = preload("res://core/diagnostics/settlement_runtime_probe.gd")
const MANIFEST := "user://epoch-supply.json"
var flow: Node
var destination: String
var carrier: String

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	flow = root.get_node("SessionFlow")
	root.get_node("LocaleManager")._apply("de")
	root.size = Vector2i(1280, 800)
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	if "--ore-restart" in OS.get_cmdline_user_args():
		await _restart_supply(true)
	elif "--supply-restart" in OS.get_cmdline_user_args():
		await _restart_supply()
	else:
		await _campaign()
	if failures.is_empty(): print("EPOCH_SUPPLY_OK ", checks)
	await _end()

func _wait(predicate: Callable, label: String, seconds: int = 30) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(predicate.call(), "Timeout " + label + " " + saves.last_error)
	return failures.is_empty()

func _ready_village() -> bool:
	return await _wait(func() -> bool: return host.is_active() and host.navigation.is_ready(), "village")

func _campaign() -> void:
	flow.new_game("Die beiden Ufer", 15838)
	if not await _wait(func() -> bool: return not flow.loading, "new campaign", 150): return
	saves.autosave_enabled = false
	var home := current_scene.get_node("Nest/HomeGroup")
	host = current_scene.get_node("Nest/Tribe")
	if not await _wait(func() -> bool: return home.can_use_panel() and home.has_ground(home.player.global_position), "home"): return
	var species: String = state.campaign.data.player_species_id
	_expect(home.establish_home().get("ok", false), "Found home")
	if not await _wait(func() -> bool: return home.actors.size() == 2, "companions"): return
	_expect(host.panel.open_confirmation(), "Tribal confirmation")
	if not failures.is_empty(): return
	host.panel.confirm.pressed.emit()
	if not await _ready_village(): return
	print("EPOCH_WORLD tribe")
	paused = true
	var point := await Sites.candidate_for(host)
	paused = false
	_expect(point.is_finite(), "Missing second site")
	if not failures.is_empty(): return
	var founder: String = host.village().members[2].id
	host.select_member(founder)
	_expect(host.issue_order("move", point), "Send founder")
	if not await _wait(func() -> bool: return host.member_record(founder).order == "wait", "founder"): return
	_expect(await host.settlements.found(), "Found outpost " + host.status)
	if not failures.is_empty(): return
	var body: Dictionary = host.body()
	destination = _other_site(body, host.village().id).id
	carrier = host.village().members[1].id
	_expect(host.neighbors.contact(), "Make contact " + host.status)
	if not failures.is_empty(): return
	paused = true
	_populate(body, host.village())
	_complete_aid(host.village(), host.neighbors.data())
	host.neighbors.refresh()
	_supply(body, Settlements.ids(body))
	_valid(body)
	paused = false
	_expect(state.campaign.data.player_species_id == species and state.current_phase == 1, "Species or tribe lost")
	if not failures.is_empty(): return
	_expect(host.panel._tabs.find_child("SiteFreight", true, false).prepare(destination, "metal") == null, "Industrial freight unlocked in the tribe")
	if not await _send("water", 2): return
	if not await _change(2): return
	if not await _ready_village(): return
	_expect(not host.camp_plan_available(host.village()), "Home village reopened the tribal guide after the epoch change")
	if not await _receive("water", 2): return
	if not await _return_carrier(): return
	body = host.body()
	paused = true
	_prepare_industry(body, host.village())
	_valid(body)
	paused = false
	if not failures.is_empty(): return
	_expect(host.panel._tabs.find_child("SiteFreight", true, false).prepare(destination, "ore") == null, "Industrial freight unlocked in medieval era")
	if not await _send("wood", 2): return
	if not await _change(3): return
	_checkpoint()
	for mode: String in ["--supply-restart", "--ore-restart"]:
		if not failures.is_empty(): return
		var output: Array = []
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", mode])
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		print(str(output))
		_expect(code == 0 and "EPOCH_SUPPLY_OK" in str(output) and not "ERROR:" in str(output), "Restart failed " + mode)

func _checkpoint() -> void:
	var payload := {"path": saves.save_path, "body": _snapshot(), "species": state.campaign.data.player_species_id, "destination": destination, "carrier": carrier}
	_expect(Atomic.write(MANIFEST, payload, false) == OK, "Save restart manifest")

func _grow(_body: Dictionary, origin: Dictionary) -> void:
	host._grow_residents(90.0)
	_expect(origin.members.size() == 3 and host.actors.size() == 3, "Missing third resident " + host.status)

func _return_carrier() -> bool:
	host.select_member(carrier)
	_expect(host.issue_order("move", host.anchor()), "Return to depot " + host.status)
	var success := await _wait(func() -> bool: return host.site_transport.reason(destination).is_empty(), "return to depot", 45)
	if not success:
		print("EPOCH_WORLD return ", host.site_transport.reason(destination), host.status, host.selected, host.member_record(carrier), Home.distance(host.member_record(carrier).position, host.village().anchor))
	return success

func _send(kind: String, amount: int) -> bool:
	if not host.selected.has(carrier) or not host.site_transport.reason(destination).is_empty():
		if not await _return_carrier(): return false
	var panel: Node = host.panel._tabs.find_child("SiteFreight", true, false)
	_expect(panel.prepare(destination, kind) != null, "Freight form missing " + kind)
	if not failures.is_empty(): return false
	panel._amount.value = amount
	panel._send.pressed.emit()
	_expect(Freight.active(host.body()), "Send " + kind + " " + host.site_transport.message + " " + saves.last_error)
	if not failures.is_empty(): return false
	return await _wait(func() -> bool: return Freight.job(host.body()).status == "moving" and Home.distance(host.member_record(carrier).position, host.village().anchor) > 1.5, "moving " + kind)

func _receive(kind: String, amount: int) -> bool:
	var target := Settlements.village(host.body(), destination)
	var start: int = target.stock[kind]
	var count := Freight.Ledger.amount(target, "imports", kind)
	if not await _wait(func() -> bool: return not Freight.active(host.body()), "arrival " + kind, 50): return false
	_expect(Freight.job(host.body()).status == "delivered" and target.stock[kind] == start + amount and Freight.Ledger.amount(target, "imports", kind) == count + amount, "Delivery " + kind)
	_expect(not Freight.settle(host.body()) and Freight.validate(host.body(), state.campaign.data).is_empty(), "Replay " + kind)
	print("EPOCH_WORLD received ", kind, " ", amount)
	return failures.is_empty()

func _snapshot() -> Dictionary:
	var body: Dictionary = state.get_current_body_record()
	var result := {"campaign": state.campaign.data.id, "species": state.campaign.data.player_species_id, "body": body.id, "job": _fingerprint(body.site_transport)}
	for id: String in Settlements.ids(body):
		var village := Settlements.village(body, id)
		result[id] = _fingerprint({"stock": village.stock, "ledger": village.economy.freight, "people": village.members.map(func(m: Dictionary) -> String: return m.id)})
	return result

func _change(target: int) -> bool:
	var camera_before: Camera3D = host.camera
	var residents: Dictionary = host.actors.duplicate()
	var selected_before: Array = host.selected.duplicate()
	var paths: int = host.navigation.generation
	ui = current_scene.find_child("PlayerProgression", true, false)
	_expect(is_instance_valid(ui) and ui.open_panel(), "Open book")
	if not failures.is_empty(): return false
	ui._show_development()
	page = ui._development
	page.select_chapter("medieval" if target == 2 else "modern")
	page.refresh()
	if target == 3: page._epochs[3].research.choose("power")
	var before := _snapshot()
	_expect(paused and not page._epochs[target].action.disabled, "Locked " + str(state.get_phase_transition_blockers(target)))
	if not failures.is_empty(): return false
	page._epochs[target].action.pressed.emit()
	_expect(page.epoch_confirmation_open() and state.current_phase == target - 1, "No explicit confirmation")
	if not failures.is_empty(): return false
	page._epoch_dialog.confirmed.emit()
	_expect(state.current_phase == target and before == _snapshot() and Freight.active(host.body()), "Transition changed goods " + saves.last_error)
	_expect(host.has_loaded_village() and host.actors == residents and host.selected == selected_before, "Lost residents or selection on confirmation")
	_expect(host.navigation.is_ready() and host.navigation.generation == paths, "Transition discarded the active village paths")
	if not failures.is_empty(): return false
	print("EPOCH_WORLD change ", state.current_phase)
	# Release the book before one shot, leave it open and skip the other.
	if target == 2: ui.close_panel()
	if not await _wait(func() -> bool: return current_scene.has_node("ChapterShot"), "chapter shot"): return false
	var shot: Node = current_scene.get_node("ChapterShot")
	var town: Node3D = shot.get_node_or_null("ChapterSettlement")
	_expect(paused and is_instance_valid(town), "Missing settlement during the paused transition")
	if not failures.is_empty(): return false
	var homes: Array = host.village().housing.homes
	var camera := root.get_camera_3d()
	_expect(not homes.is_empty() and town.sites.size() == homes.size() and camera == shot._camera, "Shot missed the saved settlement")
	_expect(town.find_children("*", "CollisionObject3D", true, false).is_empty() and town.find_children("*", "CollisionShape3D", true, false).is_empty(), "Shot introduced collisions")
	if not failures.is_empty(): return false
	for i in homes.size():
		var point: Vector3 = town.sites[i]
		var site := preload("res://world/surface/gameplay_space.gd").resolve(town, homes[i].position)
		_expect((point - site).slide(town.global_basis.y).length() < 0.05, "Moved a doorway for the shot")
		_expect(not camera.is_position_behind(point) and root.get_visible_rect().has_point(camera.unproject_position(point)), "Home outside the opening frame")
	if target == 3:
		var skip := InputEventKey.new()
		skip.keycode = KEY_SPACE
		skip.pressed = true
		root.push_input(skip, true)
		skip = skip.duplicate()
		skip.pressed = false
		root.push_input(skip, true)
	if not await _wait(func() -> bool: return not current_scene.has_node("ChapterShot"), "shot end"): return false
	_expect(not is_instance_valid(town), "Retained chapter geometry after the shot")
	_expect(is_instance_valid(camera_before) and root.get_camera_3d() == camera_before and host.camera == camera_before, "Chapter did not restore the town camera")
	_expect(host.has_loaded_village() and host.actors == residents and host.selected == selected_before, "Chapter dropped residents or changed selection")
	_expect(host.navigation.is_ready() and host.navigation.generation == paths and host._visuals._drawn_state.phase == target, "Paths or town appearance changed incorrectly")
	if target == 2:
		_expect(not paused and not ui.visible and host.is_active(), "The chapter did not return town control")
	else:
		_expect(paused and ui.visible and before == _snapshot(), "Skip released the book's pause or changed freight")
		ui.close_panel()
		# The book swallows the closing input and releases its pause next frame.
		_expect(paused and not ui.visible, "Closing input leaked into the village")
		await process_frame
		_expect(not paused and not ui.visible and host.is_active(), "No immediate control after closing the book")
	return failures.is_empty()

func _restart_supply(ore_in_flight: bool = false) -> void:
	var record := Atomic.parse_dictionary(FileAccess.get_file_as_string(MANIFEST))
	destination = record.destination
	carrier = record.carrier
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(record.path)
	if not await _wait(func() -> bool: return not flow.loading, "cold load", 150): return
	saves.autosave_enabled = false
	host = current_scene.get_node("Nest/Tribe")
	_expect(paused and state.current_phase == 3 and state.industrial_focus() == "power" and state.campaign.data.player_species_id == record.species, "Cold campaign")
	_expect(_snapshot() == record.body, "Cold load changed order, stocks, held cargo or residents")
	flow.resume()
	if not await _ready_village(): return
	if ore_in_flight:
		await _finish_ore_route()
		return
	if not await _receive("wood", 2): return
	if not await _return_carrier(): return
	if not await _order_from_map("metal", 3, 1): return
	if not await _receive("metal", 3): return
	_expect(saves.save_now(), "Cannot save completed delivery " + saves.last_error)
	await _start_ore_route()

# Use pointer input for the route. A signal alone can pass through a clipped
# panel or a disabled control and would not prove the HUD is usable.
func _click(button: Button) -> void:
	for frame in 6: await process_frame
	if not button.is_visible_in_tree() or button.disabled:
		_expect(false, "Unavailable control " + str(button.name))
		return
	var receipt := {"pressed": false}
	var receive := func() -> void: receipt.pressed = true
	button.pressed.connect(receive, CONNECT_ONE_SHOT)
	var point := button.get_global_transform_with_canvas() * (button.size / 2.0)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)
	if button.pressed.is_connected(receive): button.pressed.disconnect(receive)
	_expect(receipt.pressed, "Click missed " + str(button.name))

func _order_from_map(kind: String, amount: int, suggested: int) -> bool:
	var atlas := get_first_node_in_group(&"world_map")
	if not await _wait(func() -> bool: return not atlas.tracker.snapshot.is_empty(), "map"): return false
	var stock: int = host.village().stock[kind]
	_expect(atlas.open_map(), "Open atlas after restart")
	if not failures.is_empty(): return false
	atlas.toggle_region()
	var region: Node = atlas._region
	var index := 0 if destination == Settlements.origin_id(host.body()) else 1
	region.select(index)
	for frame in 5: await process_frame
	var bounds: Rect2 = region._scroll.get_global_rect().grow(1)
	for button: Button in [region._action, region._supply, region._waypoint]:
		if button.visible: _expect(bounds.encloses(button.get_global_rect()), "Clipped map action " + str(button.name))
	_expect(region._lines[kind].row.is_visible_in_tree() and region._suggested == kind, "Missing shortcut " + kind + " got " + region._suggested)
	if kind == "ore":
		var received: int = Settlements.village(host.body(), destination).stock.ore
		_expect(region._route.text.contains("%d / 12" % received), "Incorrect furnace stock")
	if kind == "metal" and suggested > 1:
		var remaining := 6 if suggested == 4 else 2
		_expect(region._route.text.contains(str(remaining)) and region._supply.text.contains(str(suggested)), "Return total and trip amount")
	if not failures.is_empty(): return false
	await _click(region._supply)
	var form: Node = host.panel._settlement_page._freight
	if not failures.is_empty() or not await _wait(func() -> bool: return not paused and form.is_visible_in_tree(), "freight form"): return false
	# Wait for the shared HUD to finish expanding and scrolling.
	for frame: int in 6: await process_frame
	var scroll: Control = host.panel._scroll
	var visible := scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroll.size)
	for control: Control in [form._resource, form._amount, form._send, form._call, form._plan]:
		if not control.visible: continue
		var rect := control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		_expect(visible.grow(1.0).encloses(rect), "Clipped freight control " + str(control.name))
	_expect(form._destination == destination and form._kinds[form._resource.selected] == kind and int(form._amount.value) == suggested, "Map prepared wrong shipment " + kind)
	_expect(not host.panel._settlement_page._found.visible, "Already settled both sites")
	if kind == "ore":
		_expect(form._plan.visible and not form._plan.text.contains(".0/") and not form._plan.text.ends_with("fehlen 0"), "Unclear batch plan " + form._plan.text)
	if form._send.disabled:
		_expect(form._call.visible and not form._call.disabled, "No action to call the waiting carrier")
		if not failures.is_empty(): return false
		if kind == "ore" and int(host.village().stock.ore) == 4:
			var display := root.get_node("DisplaySettings")
			var scale: float = display.ui_scale
			display.ui_scale = 1.5
			host.panel._layout()
			form._call.grab_focus()
			for frame in 10: await process_frame
			_expect(form._call.has_focus() and scroll.get_global_rect().grow(1).encloses(form._call.get_global_rect()), "Large type hides the focused carrier action")
			display.ui_scale = scale
			host.panel._layout()
			for frame in 8: await process_frame
			form._call.release_focus()
		await _click(form._call)
		if not failures.is_empty() or not await _wait(func() -> bool: return not form._send.disabled, "carrier to depot", 45): return false
	_expect(not Freight.active(host.body()) and host.village().stock[kind] == stock, "Map or carrier call spent stock")
	if not failures.is_empty(): return false
	if amount != suggested: form._amount.value = amount
	await _click(form._send)
	_expect(Freight.active(host.body()) and host.village().stock[kind] == stock - amount, "Send from map " + kind + " " + host.site_transport.message + " " + saves.last_error)
	_expect(Freight.job(host.body()).carrier_id == carrier, "Unexpected carrier")
	print("EPOCH_WORLD sent ", kind, " ", amount)
	return failures.is_empty()

# Only the pre-existing mine output and a paid outpost furnace are staged.
# From the first call for a carrier onward all movement, orders, stock and
# site changes use the active spherical campaign and its normal save path.
func _start_ore_route() -> void:
	root.size = Vector2i(1280, 720)
	paused = true
	var source: Dictionary = host.village()
	var target := Settlements.village(host.body(), destination)
	for kind: String in Tribe.Economy.COSTS.smelter:
		target.stock[kind] -= Tribe.Economy.COSTS.smelter[kind]
	var project := Tribe.Economy.station_project(target, "smelter", Home.offset_place(target.anchor, Vector3(7, 0, 0)))
	Tribe.Economy.complete_station(target, project)
	var miner: Dictionary = source.members[0]
	var place: Dictionary = miner.position.duplicate()
	for unit: int in Industry.INPUT_ORE:
		Tribe.Economy.tick(source, Tribe.Economy.INTERVALS.ore)
		miner.position = source.deposits.ore.position.duplicate()
		miner.order = "ore"
		Work.step(source, miner, 3.0, 1.0, [])
		miner.position = source.anchor.duplicate()
		Work.step(source, miner, 0.25, 1.0, [])
		miner.order = "wait"
	miner.position = place
	_valid(host.body())
	_expect(source.stock.ore == 12 and target.stock.ore == 0 and not target.economy.stations.has("mine"), "Ore fixture")
	paused = false
	if not failures.is_empty() or not await _order_from_map("ore", 4, 4): return
	if not await _on_the_road(): return
	var form: Node = host.panel._settlement_page._freight
	_expect(form._cancel.is_visible_in_tree() and not form._cancel.disabled, "No return control")
	await _click(form._cancel)
	if not await _wait(func() -> bool: return not Freight.active(host.body()), "cancelled trip", 50): return
	_expect(source.stock.ore == 12 and target.stock.ore == 0 and Freight.Ledger.amount(source, "exports", "ore") == 0, "Cancelled trip changed stock or exports")
	_expect(Freight.Ledger.amount(target, "held", "ore") == 0 and Freight.Ledger.amount(source, "held", "ore") == 0 and not host.site_transport.cancel(), "Unreleased or repeated return")
	print("EPOCH_WORLD return settled")
	if not await _order_from_map("ore", 4, 4) or not await _receive("ore", 4): return
	if not await _order_from_map("ore", 4, 4) or not await _on_the_road(): return
	paused = true
	_expect(saves.save_now(), "Save moving ore " + saves.last_error)
	var frozen := _snapshot()
	for frame in 8: await process_frame
	_expect(_snapshot() == frozen and target.stock.ore == 4 and source.stock.ore == 4 and Freight.Ledger.amount(target, "held", "ore") == 4, "Paused cargo or reservations changed")
	_checkpoint()

func _on_the_road() -> bool:
	return await _wait(func() -> bool: return Freight.job(host.body()).status == "moving" and Home.distance(host.member_record(carrier).position, host.village().anchor) > 1.5, "physical ore carrier")

func _finish_ore_route() -> void:
	root.size = Vector2i(1280, 720)
	if not await _receive("ore", 4): return
	var origin: String = host.village().id
	var previous_carrier := carrier
	var prior: int = host.village().stock.metal
	host.select_member(carrier)
	if not await _order_from_map("ore", 4, 4): return
	for frame in 5: await physics_frame
	_expect(Freight.active(host.body()) and await host.settlements.select(destination), "Settlement handoff " + host.status)
	if not failures.is_empty() or not await _ready_village(): return
	if not await _receive("ore", 4): return
	var village: Dictionary = host.village()
	_expect(not host.actors.has(previous_carrier) and village.stock.ore == 12 and Freight.Ledger.amount(village, "imports", "ore") == 12, "Duplicated carrier or incomplete furnace stock")
	# Switch from the freight form and let the tab finish layout before
	# checking visibility, as for the other HUD interactions on this route.
	host.select_member(village.members[0].id)
	host.panel.open_construction()
	for frame in 6: await process_frame
	var camp: Control = host.panel._camp_plan
	_expect(camp.is_visible_in_tree() and host.panel._camp_village == destination,
		"Modern outpost guide: %s" % str([camp.visible, camp.is_visible_in_tree(), host.panel._camp_village, destination,
			host.panel._tabs.current_tab, host.panel._hud.visible, paused, host.camp_plan_available(village), village.project.get("kind", "")]))
	_expect(progression.get_active_settlement_supply().count == village.members.size(), "Modern outpost shows the home residents")
	var initial: int = village.stock.metal
	carrier = village.members[0].id
	host.select_member(carrier)
	host.panel.open_regional_place(false, village.id, "")
	var page: Node = host.panel._settlement_page
	if not await _wait(func() -> bool: return page._smelt.is_visible_in_tree() and not page._smelt.disabled, "smelt shortcut"): return
	await _click(page._smelt)
	_expect(Industry.active(village) and page._smelt.disabled, "Smelting imported ore " + host.status)
	if not failures.is_empty() or not await _wait(func() -> bool: return not Industry.active(host.village()), "smelter", 50): return
	_expect(village.stock.metal == initial + 6 and village.stock.ore == 0, "Incorrect smelting result")
	print("EPOCH_WORLD smelted 12 ore into 6 metal")
	destination = origin
	for amount: int in [4, 2]:
		if not await _order_from_map("metal", amount, amount) or not await _receive("metal", amount): return
	var home := Settlements.village(host.body(), origin)
	_expect(home.stock.metal == prior + 6 and village.stock.metal == initial and Freight.return_metal(village) == 0, "Return shipments consumed unrelated stock")
	_expect(Freight.Ledger.amount(home, "imports", "metal") == 6 and Freight.Ledger.amount(village, "exports", "metal") == 6, "Metal ledger")
	_valid(host.body())
	_expect(saves.save_now(), "Final round trip save " + saves.last_error)
	print("EPOCH_WORLD returned 6 metal")
