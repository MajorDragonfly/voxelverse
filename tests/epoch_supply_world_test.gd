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
	if "--supply-restart" in OS.get_cmdline_user_args():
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
	var payload := {"path": saves.save_path, "body": _snapshot(), "species": species, "destination": destination, "carrier": carrier}
	_expect(Atomic.write(MANIFEST, payload, false) == OK, "Save restart manifest")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--supply-restart"])
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	print(str(output))
	_expect(code == 0 and "EPOCH_SUPPLY_OK" in str(output) and not "ERROR:" in str(output), "Restart failed")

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
	print("EPOCH_WORLD change ", state.current_phase)
	if target == 2:
		ui.close_panel()
		await process_frame
	return failures.is_empty()

func _restart_supply() -> void:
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
	if not await _receive("wood", 2): return
	if not await _return_carrier(): return
	if not await _order_from_map(): return
	if not await _receive("metal", 3): return
	_expect(saves.save_now(), "Cannot save completed delivery " + saves.last_error)

func _order_from_map() -> bool:
	var atlas := get_first_node_in_group(&"world_map")
	if not await _wait(func() -> bool: return not atlas.tracker.snapshot.is_empty(), "map"): return false
	var stock: int = host.village().stock.metal
	_expect(atlas.open_map(), "Open atlas after restart")
	if not failures.is_empty(): return false
	atlas.toggle_region()
	var region: Node = atlas._region
	region.select(1)
	await process_frame
	_expect(region._lines.metal.row.is_visible_in_tree() and region._suggested == "metal", "Missing metal shortcut " + region._suggested)
	if not failures.is_empty(): return false
	region._supply.pressed.emit()
	var form: Node = host.panel._settlement_page._freight
	if not await _wait(func() -> bool: return not paused and form.is_visible_in_tree(), "freight form"): return false
	# Wait for the shared HUD to finish expanding and scrolling.
	for frame: int in 6: await process_frame
	var scroll: Control = host.panel._scroll
	var visible := scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroll.size)
	for control: Control in [form._resource, form._amount, form._send]:
		var rect := control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		_expect(visible.grow(1.0).encloses(rect), "Clipped freight control " + str(control.name))
	_expect(form._destination == destination and form._kinds[form._resource.selected] == "metal", "Map prepared wrong shipment")
	_expect(not Freight.active(host.body()) and host.village().stock.metal == stock, "Opening the map spent stock")
	if not failures.is_empty(): return false
	form._amount.value = 3
	form._send.pressed.emit()
	_expect(Freight.active(host.body()) and host.village().stock.metal == stock - 3, "Send metal from map " + host.site_transport.message)
	return failures.is_empty()
