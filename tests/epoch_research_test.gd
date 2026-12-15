extends "res://tests/site_transport_test.gd"
## Isolated radial campaign. Simulated actor/navigation bindings, real economy,
## book, receipt chain, owner checks, save transaction and separate process.
const Modern = preload("res://world/tribe/modern_phase_handoff.gd")
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const Equipment = Tribe.Equipment
const Tech = Tribe.Economy.MedievalTechnology
const Book = preload("res://ui/behavior_skill_tree.gd")
const SLOT := "user://epoch-research.json"
var host: Node
var ui: CanvasLayer
var page: VBoxContainer
var progression: Node
var shots := ""

class Contact extends VBoxContainer:
	var council_button := Button.new()
	func _ready() -> void: add_child(council_button)

class VillagePanel extends CanvasLayer:
	var _neighbors := Contact.new()
	func _ready() -> void: add_child(_neighbors)
	func set_guidance(_caption: String, _detail: String) -> void: pass

class Host extends "res://world/tribe/tribe_controller.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_DISABLED
		_state = get_node("/root/GameState")
		_saves = get_node("/root/SaveGameService")
		_campaign_id = _state.campaign.data.id
		_body_id = _state.active_body_id
		_active = true
		neighbors = Node3D.new()
		field_plow = Node3D.new()
		local_path = Node3D.new()
		site_transport = Node.new()
		settlements = Node.new()
		resource_areas = Node3D.new()
		domestication = Node.new()
		panel = VillagePanel.new()
		for child: Node in [neighbors, field_plow, local_path, site_transport, settlements, resource_areas, domestication, panel]:
			add_child(child)
		for person: Dictionary in village().members: actors[person.id] = self
		navigation.graph.add_point(0, Vector3.ZERO)
		add_to_group(&"tribe_controller")
	func _exit_tree() -> void:
		actors.clear()

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	state.set_process(false)
	saves.autosave_enabled = false
	saves.session_managed = true
	var args := OS.get_cmdline_user_args()
	if "--epoch-restart" in args:
		_cold()
		await _end()
		return
	if "--capture-dir" in args:
		shots = args[args.find("--capture-dir") + 1]
		DirAccess.make_dir_recursive_absolute(shots)
	root.size = Vector2i(1280, 800)
	root.get_node("LocaleManager")._apply("de")
	_expect(not saves.create_slot("Zeitenwende", 15838, Home.Cube.MODE).is_empty(), "Missing slot")
	saves.save_path = SLOT
	state.current_phase = 1
	state.campaign.data.elapsed_seconds = 100.0
	var body: Dictionary = state.get_current_body_record()
	_setup(body, state.campaign.data)
	var ids := Settlements.ids(body)
	var origin := Settlements.village(body, Settlements.origin_id(body))
	_populate(body, origin)
	_establish_contact(body, origin)
	_supply(body, ids)
	_valid(body)
	_expect(saves.save_now(), "Cannot write tribal save " + saves.last_error)
	if not failures.is_empty(): await _end(); return
	host = Host.new()
	root.add_child(host)
	var map := Node.new()
	root.add_child(map)
	map.add_to_group(&"world_map")
	ui = Book.new()
	root.add_child(ui)
	ui.visible = true
	paused = true
	ui._show_development()
	page = ui._development
	page.select_chapter("medieval")
	await _photo("01-Stamm")
	_expect(not page._epochs[2].action.disabled, "Medieval requirements " + str(state.get_phase_transition_blockers(2)))
	_expect(not saves.request_phase_transition(3, "skip"), "Skipped medieval")
	page._epochs[2].action.pressed.emit()
	_expect(page.epoch_confirmation_open() and state.current_phase == 1, "First dialog missing")
	if not failures.is_empty(): await _end(); return
	page._epoch_dialog.confirmed.emit()
	_expect(state.current_phase == 2 and Modern.Medieval.has_committed_handoff(state.campaign.data), "No medieval handoff " + saves.last_error)
	page.select_chapter("modern")
	page.refresh()
	var research: VBoxContainer = page._epochs[3].research
	research.choose("mining")
	_expect(page._epochs[3].action.disabled and not host.prepare_epoch_confirmation(3, "mining").ok, "Premature transition")
	await _photo("02-Forschung")
	if not failures.is_empty(): await _end(); return
	body = state.get_current_body_record()
	origin = Settlements.village(body, Settlements.origin_id(body))
	_prepare_industry(body, origin)
	var before_metal := _fingerprint(body)
	_expect(origin.stock.metal > 0 and _reserve(body, "metal", 1).code == "request" and _fingerprint(body) == before_metal, "Medieval metal shipment leaked through")
	_valid(body)
	_expect(saves.save_now(), "Cannot write industrial village " + saves.last_error)
	if not failures.is_empty(): await _end(); return
	page.refresh()
	# Exercise the other choice on a separate slot, then return to the same
	# medieval campaign. An uncommitted preview cannot leak across loads.
	saves.save_path = "user://epoch-mining.json"
	research.choose("mining")
	page._epochs[3].action.pressed.emit()
	page._epoch_dialog.confirmed.emit()
	_expect(state.current_phase == 3 and state.industrial_focus() == "mining", "Mining focus was not committed")
	_expect(saves.load_now() and state.industrial_focus() == "mining", "Lost mining focus on reload")
	saves.save_path = SLOT
	_expect(saves.load_now() and state.current_phase == 2 and research.selected_focus.is_empty(), "Choice leaked into an earlier campaign")
	if not failures.is_empty(): await _end(); return
	body = state.get_current_body_record()
	page.select_chapter("modern")
	page.refresh()
	_expect(page._epochs[3].action.disabled, "No explicit focus was selected")
	research.choose("power")
	var before := _fingerprint(body)
	var disk := FileAccess.get_file_as_string(SLOT)
	_expect(not page._epochs[3].action.disabled and host.modern_runtime_available(), "Modern requirements " + str(state.get_phase_transition_blockers(3)))
	_expect(not saves.request_phase_transition(3, "invented"), "Forged confirmation")
	if not failures.is_empty(): await _end(); return
	await _photo("03-Neuzeit")
	page._epochs[3].action.pressed.emit()
	var token: String = page._epoch_token
	_expect(not token.is_empty() and page.epoch_confirmation_matches(token), "No live second dialog")
	await _photo("04-Bestaetigung")
	page._epoch_dialog.canceled.emit()
	_expect(paused and not saves.request_phase_transition(3, token) and state.current_phase == 2 and _fingerprint(body) == before, "Cancelled token or pause leaked")
	page._epochs[3].action.pressed.emit()
	state.campaign.data.elapsed_seconds += 1.0
	page._epoch_dialog.confirmed.emit()
	_expect(state.current_phase == 2 and page._epoch_token.is_empty(), "Stale proof accepted")
	state.campaign.data.elapsed_seconds -= 1.0
	page._epoch_dialog.canceled.emit()
	page._epochs[3].action.pressed.emit()
	saves.save_path = "user://missing-epoch-parent/failed.json"
	page._epoch_dialog.confirmed.emit()
	saves.save_path = SLOT
	_expect(state.current_phase == 2 and page._epoch_token.is_empty() and _fingerprint(state.get_current_body_record()) == before and FileAccess.get_file_as_string(SLOT) == disk, "Failed writer did not roll back")
	page._epoch_dialog.canceled.emit()
	if not failures.is_empty(): await _end(); return
	page._epochs[3].action.pressed.emit()
	page._epoch_dialog.confirmed.emit()
	_expect(state.current_phase == 3 and state.industrial_focus() == "power" and _fingerprint(state.get_current_body_record()) == before, "Lost focus, state or identity " + saves.last_error)
	_expect(not saves.request_phase_transition(3, token) and not saves.request_phase_transition(4), "Replay or future era")
	_expect(page._epochs[3].action.disabled and not page.epoch_confirmation_open() and paused, "Confirmation left book in wrong state")
	root.get_node("LocaleManager")._apply("en")
	root.size = Vector2i(800, 600)
	page.refresh()
	await _photo("05-Modern")
	_expect(research._explain.text.contains("smelting") and research.selected_focus == "power", "Lost translated research choice")
	var snapshot := Atomic.parse_dictionary(FileAccess.get_file_as_string(SLOT))
	_expect(snapshot.schema == 11 and saves._validate_save(snapshot).is_empty(), "Invalid modern envelope")
	if failures.is_empty():
		var copy: Dictionary = snapshot.duplicate(true)
		copy.schema = 10
		_expect(not saves._validate_save(copy).is_empty(), "Old envelope can carry modern gameplay")
		copy = snapshot.duplicate(true)
		Modern.Focus.entry(copy.game_state.campaign, "2:3").tribe_id = "foreign"
		_expect(not saves._validate_save(copy).is_empty(), "Foreign receipt")
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--epoch-restart"]), out, true)
		_expect(code == 0 and str(out).contains("MODERN_COLD_OK") and not str(out).contains("ERROR:"), "Cold restart " + str(out))
	await _end()

func _populate(body: Dictionary, origin: Dictionary) -> void:
	for id: String in Settlements.ids(body):
		var village := Settlements.village(body, id)
		for kind: String in ["wood", "stone", "food", "water"]:
			_seed(village, kind, 42 if village == origin else 14)
		village.garden = 1
		village.grown = 1
	origin.huts = 2
	for index: int in 2:
		origin.housing.homes.append(Tribe.Housing.site(origin, "hut", origin.sites[index], index))
	_grow(body, origin)

func _grow(body: Dictionary, origin: Dictionary) -> void:
	_expect(Tribe.Housing.tick(origin, 90.0) and not Tribe.Housing.add_resident(origin, origin.anchor, Settlements.next_resident_id(body)).is_empty(), "Growth failed")

func _supply(body: Dictionary, ids: Array) -> void:
	# Bounded M6 records stand in for the earlier 180 seconds, not a phase flag.
	var model := TribalProgress.new()
	var campaign: Dictionary = state.campaign.data
	model.data.campaign_id = campaign.id
	model.data.species_id = campaign.player_species_id
	model.data.faction_id = campaign.player_faction_id
	for id: String in ids:
		var record := TribalProgress._supply_entry(Settlements.village(body, id))
		for who: String in record.members:
			record.economy.fed[who] = true
			record.economy.drunk[who] = true
		record.economy.healthy_seconds = 180.0
		if id == Settlements.origin_id(body):
			record.economy.jobs = {"provider": {"units": 3, "workers": {record.members[0]: true}}, "mason": {"units": 3, "workers": {record.members[1]: true}}}
		model.data.villages[id] = record
	model.data.awards.sustained_supply = {"village_id": ids[0], "village_ids": ids.duplicate()}
	_expect(progression._tribal.import_state(model.export_state()), "Supply evidence")

func _establish_contact(body: Dictionary, v: Dictionary) -> void:
	var site: Dictionary = Home.offset_place(v.anchor, Vector3(-11, 0, 0))
	var data := Neighbor.create(state.campaign.data, v, site, [Home.offset_place(site, Vector3(1,0,1)), Home.offset_place(site, Vector3(-1,0,1))])
	body.tribal_neighbor = data
	_complete_aid(v, data)

func _complete_aid(v: Dictionary, data: Dictionary) -> void:
	var site: Dictionary = data.anchor
	_expect(Neighbor.begin_result(data, v, [v.members[0].id, v.members[1].id]).ok, "Aid start")
	for m: Dictionary in v.members.slice(0, 2):
		for n: int in 5:
			m.position = v.anchor.duplicate()
			Neighbor.work(data, v, m)
			m.position = site.duplicate()
			Neighbor.work(data, v, m)
		m.position = v.anchor.duplicate()
		Neighbor.work(data, v, m)
	Neighbor.build(data, data.members[0].id, 24.0)
	Neighbor.build(data, data.members[1].id, 0.1)
	_expect(Neighbor.validate(data, v, state.campaign.data).is_empty() and Neighbor.progress(data).met, "Aid did not finish")

func _prepare_industry(body: Dictionary, v: Dictionary) -> void:
	for id: String in Settlements.ids(body):
		var village := Settlements.village(body, id)
		_expect(Tech.acquire(village, 2).ok and Tech.acquire_storage(village, 2, true).ok, "Storage research")
	var m: Dictionary = v.members[1]
	var neighbor: Dictionary = body.tribal_neighbor
	for n: int in 3:
		_expect(Neighbor.begin_trade_result(neighbor, v, [m.id]).ok, "Trade")
		m.position = neighbor.anchor.duplicate()
		Neighbor.work(neighbor, v, m)
		m.position = v.anchor.duplicate()
		Neighbor.work(neighbor, v, m)
	_expect(Neighbor.sign_market_result(neighbor, v, state.campaign.data, 2).ok, "Market signature")
	for n: int in 10:
		var outcome := _reserve(body, "food" if n < 6 else "stone", 3)
		_expect(outcome.ok, "Reserve " + str(outcome))
		if not outcome.ok: return
		_finish_far(body)
		m.position = v.anchor.duplicate()
		m.destination = v.anchor.duplicate()
	for kind: String in ["mine", "smelter", "wind_generator"]:
		if kind == "wind_generator":
			v.economy.produced.ore = 48
			v.stock.ore = 48
			_batch(v, m)
		for cost: String in Tribe.Economy.COSTS[kind]:
			v.stock[cost] -= Tribe.Economy.COSTS[kind][cost]
		var point: Dictionary = Home.offset_place(v.anchor, Vector3(-7, 0, 3 * v.economy.stations.size()))
		var project := Tribe.Economy.station_project(v, kind, point)
		Tribe.Economy.complete_station(v, project)
	for n: int in 3: _batch(v, m)
	m.position = v.anchor.duplicate()
	var request := {"action": "craft", "kind": "metal_tool", "village_id": v.id, "resident_id": m.id}
	_expect(Equipment.command(v, request).ok, "Bench")
	Work.step(v, m, Equipment.WORK_SECONDS, 1.0, [])
	var items: Array = Equipment.items(v).keys()
	_expect(items.size() == 3, "Three tools")
	if items.size() != 3: return
	for i: int in 3:
		var resident: Dictionary = v.members[i]
		resident.position = v.anchor.duplicate()
		_expect(Equipment.command(v, {"action": "equip", "slot": "tool", "village_id": v.id, "resident_id": resident.id, "item_id": items[i]}).ok, "Equip " + str(i))

func _batch(v: Dictionary, m: Dictionary) -> void:
	_expect(Industry.start(v, m.id).is_empty(), "Smelting")
	m.position = Industry.target(v).duplicate()
	Work.step(v, m, Industry.WORK_SECONDS, 1.0, [])

func _valid(body: Dictionary) -> void:
	for id: String in Settlements.ids(body):
		var problem := Tribe.validate_settlement(Settlements.village(body, id), body, state.campaign.data, id)
		_expect(problem.is_empty(), "Settlement " + id + " " + problem)
	var result := Settlements.validate(body, state.campaign.data)
	_expect(result.is_empty(), "Collection " + result)

func _cold() -> void:
	_expect(saves.load_now(SLOT), "Cannot reload modern game " + saves.last_error)
	if not failures.is_empty(): return
	_expect(state.current_phase == 3 and state.industrial_focus() == "power" and Modern.has_committed_handoff(state.campaign.data), "Missing restart choice")
	var v := Settlements.village(state.get_current_body_record())
	var m: Dictionary = v.members[1]
	_expect(Neighbor.council_result(state.get_current_body_record().tribal_neighbor, v, state.campaign.data, 3, [m.id], "food", 1).ok, "Modern council inactive")
	for option: String in ["", "mining", state.industrial_focus()]:
		var data := v.duplicate(true)
		var worker: Dictionary = data.members[2]
		data.economy.produced.ore += 12
		data.stock.ore += 12
		var ledger := Industry.Energy.progress(data)
		_expect(Industry.start(data, worker.id).is_empty(), "Modern batch")
		worker.position = Industry.target(data).duplicate()
		Work.step(data, worker, 12.0, 1.0, [], {"focus": option})
		var duration := 9.6 if option == "power" else 12.0
		_expect(is_equal_approx(Industry.Energy.progress(data).powered_seconds - ledger.powered_seconds, duration) and data.stock.metal == v.stock.metal + 6, "Power production or real seconds")
		Tribe.Economy.tick(data, Tribe.Economy.INTERVALS.ore)
		worker.position = data.deposits.ore.position.duplicate()
		worker.order = "ore"
		worker.work = 0.0
		Work.step(data, worker, 1.0, 1.0, [], {"focus": option})
		_expect(is_equal_approx(worker.work, 1.5625 if option == "mining" else 1.25), "Extraction specialization")
	_remote_batch()
	_expect(saves.load_now(SLOT), "Reload the unmodified slot after council trial")
	saves.session_active = true
	_industrial_freight(state.get_current_body_record())
	if not failures.is_empty(): return
	_expect(saves.save_now(SLOT) and saves.load_now(SLOT), "Reload the industrial ledgers " + saves.last_error)
	if not failures.is_empty(): return
	var future := Atomic.parse_dictionary(FileAccess.get_file_as_string(SLOT))
	Modern.Focus.entry(future.game_state.campaign, "2:3").version = 2
	var prior := FileAccess.get_file_as_string(SLOT)
	_expect(Atomic.write(SLOT, future, true) == OK, "Could not stage future save")
	var newer := FileAccess.get_file_as_string(SLOT)
	_expect(not saves.load_now(SLOT) and not saves.save_now(SLOT) and newer == FileAccess.get_file_as_string(SLOT) and prior == FileAccess.get_file_as_string(SLOT + ".bak"), "Future receipt fallback changed save")
	if failures.is_empty(): print("MODERN_COLD_OK")

func _industrial_freight(body: Dictionary) -> void:
	var source := Settlements.village(body, Settlements.origin_id(body))
	var target := _other_site(body, source.id)
	var courier: Dictionary = source.members[1]
	var original := _fingerprint(body)
	_expect(not _reserve(body, "ore", 4).ok and _fingerprint(body) == original, "Missing ore changed the legacy ledger")
	# The receiver has no mine. Smelt the ore delivered by three trips,
	# then return finished metal to the origin and spend it only once.
	for cost: String in Tribe.Economy.COSTS.smelter:
		target.stock[cost] -= Tribe.Economy.COSTS.smelter[cost]
	var site := Tribe.Economy.station_project(target, "smelter", Home.offset_place(target.anchor, Vector3(7, 0, 0)))
	Tribe.Economy.complete_station(target, site)
	for trip: int in 3:
		for unit: int in 4:
			Tribe.Economy.tick(source, Tribe.Economy.INTERVALS.ore)
			courier.position = source.deposits.ore.position.duplicate()
			courier.order = "ore"
			Work.step(source, courier, 3.0, 1.0, [])
			courier.position = source.anchor.duplicate()
			Work.step(source, courier, 0.25, 1.0, [])
			courier.order = "wait"
		var count: int = target.stock.ore
		var missing: int = 12 - trip * 4
		_expect(Freight.demand(target, "ore") == missing and Freight.planned_amount(body, source.id, target.id, "ore") == 4, "Ore plan did not expose the next bounded load at %d remaining" % missing)
		_expect(_reserve(body, "ore", 4).ok, "Modern ore shipment")
		if not failures.is_empty(): return
		_expect(target.stock.ore == count and source.stock.ore == 0 and Freight.Ledger.amount(target, "held", "ore") == 4, "Ore credited in transit")
		_expect(Freight.validate(body, state.campaign.data).is_empty(), "Invalid industrial route")
		if trip == 0:
			_expect(Freight.cancel(body) and source.stock.ore == 4 and target.stock.ore == 0 and not Freight.cancel(body), "Cancel ore exactly once")
			_expect(_reserve(body, "ore", 4).ok, "Reserve returned ore")
		_finish_far(body)
		_expect(target.stock.ore == count + 4 and not Freight.settle(body), "Arrived ore counted twice")
		_expect(Freight.demand(target, "ore") == missing - 4, "Ore plan did not retain the remaining smelting demand")
		courier.position = source.anchor.duplicate()
		courier.destination = source.anchor.duplicate()
	_expect(Freight.demand(target, "ore") == 0, "Completed ore plan remained open")
	var worker: Dictionary = target.members[0]
	_batch(target, worker)
	worker.position = target.anchor.duplicate()
	_expect(target.stock.ore == 0 and target.stock.metal == 6 and not target.economy.stations.has("mine"), "Imported ore cannot feed a smelter")
	_expect(Freight.Ledger.amount(target, "imports", "ore") == 12 and Freight.Ledger.amount(target, "imports", "food") == 18, "Migration lost old or new deliveries")
	var graph := Freight.graph(body, target.id, source.id, [target.anchor, source.anchor])
	var prior: int = source.stock.metal
	_expect(Freight.return_metal(target) == 6 and Freight.planned_amount(body, target.id, source.id, "metal") == 4, "Missing first return despite pre-existing metal")
	var limited := body.duplicate(true)
	Settlements.village(limited, source.id).stock.metal = 47
	_expect(Freight.planned_amount(limited, target.id, source.id, "metal") == 1, "Backhaul ignored target capacity")
	var result := Freight.reserve(body, state.campaign.data, target.id, source.id, worker.id, "metal", 4, graph)
	_expect(result.ok, "Return metal " + str(result))
	if not failures.is_empty(): return
	_finish_far(body)
	_expect(target.stock.metal == 2 and source.stock.metal == prior + 4 and not Freight.settle(body), "Metal return balance")
	_valid(body)
	_expect(progression._tribal.civilization_progress(body, state.campaign.data).trade.delivered == 46, "Only settled freight counts towards progress")
	_expect(Freight.return_metal(target) == 2 and Freight.planned_amount(body, target.id, source.id, "metal") == 2, "Remaining return hidden")
	worker.position = target.anchor.duplicate()
	worker.destination = target.anchor.duplicate()
	_expect(Freight.reserve(body, state.campaign.data, target.id, source.id, worker.id, "metal", 2, graph).ok, "Reserve remaining metal")
	_expect(Freight.cancel(body) and Freight.return_metal(target) == 2 and source.stock.metal == prior + 4, "Cancelled return did not release its two units")
	_expect(Freight.reserve(body, state.campaign.data, target.id, source.id, worker.id, "metal", 2, graph).ok, "Retry metal")
	_finish_far(body)
	_expect(Freight.return_metal(target) == 0 and target.stock.metal == 0 and source.stock.metal == prior + 6, "Final return did not close the plan")
	_expect(progression._tribal.civilization_progress(body, state.campaign.data).trade.delivered == 48, "Return or cancellation counted twice")
	_valid(body)
	var unconfirmed: Dictionary = state.campaign.data.duplicate(true)
	Modern.Focus.entry(unconfirmed, "2:3").version = 2
	_expect(not Freight.validate(body, unconfirmed).is_empty(), "Industrial shipments accepted without a valid transition")
	# A live batch already owns its six output spaces.
	var crowded := body.duplicate(true)
	var receiver := Settlements.village(crowded, target.id)
	receiver.stock.metal = 42
	receiver.stock.ore = 12
	_expect(Industry.start(receiver, worker.id).is_empty(), "Batch did not start in six remaining spaces")
	var frozen := _fingerprint(crowded)
	_expect(_reserve(crowded, "metal", 1).code == "capacity" and _fingerprint(crowded) == frozen, "Freight used smelter output space")
	var invalid := body.duplicate(true)
	Settlements.village(invalid, target.id).economy.freight.imports.ore -= 1
	_expect(not Freight.validate(invalid, state.campaign.data).is_empty(), "Unbalanced imports accepted")
	invalid = body.duplicate(true)
	Settlements.village(invalid, source.id).economy.freight.schema = 99
	_expect(Settlements.unsupported(invalid), "Future industrial ledger unsupported guard")
	print("EPOCH_INDUSTRY ore=12 metal=6 returned=6")

func _remote_batch() -> void:
	# A fractional last step in an unattended village must settle once, even
	# if subtracting two campaign timestamps loses a few decimal places.
	var remote := Settlements.view(state.get_current_body_record()).duplicate(true)
	var v: Dictionary = remote.tribe
	var worker: Dictionary = v.members[2]
	var start := 100.0
	remote.village_simulation = Simulation.create(remote.id, start, {}, [], state.campaign.data.player_object_id)
	var metal: int = v.stock.metal
	var ore: int = v.stock.ore
	var energy: float = Industry.Energy.progress(v).powered_seconds
	v.economy.produced.ore += 12
	v.stock.ore += 12
	_expect(Industry.start(v, worker.id).is_empty(), "Remote wind batch")
	worker.blocked = false
	worker.position = Industry.target(v).duplicate()
	var focus: String = state.industrial_focus()
	for step: int in 38:
		Simulation.advance(remote, start + 9.6, 1.0, Callable(), false, focus)
	var early := remote.duplicate(true)
	Simulation.advance(early, start + 9.59999, 1.0, Callable(), false, focus)
	_expect(early.tribe.stock.metal == metal and Industry.active(early.tribe), "Early remote metal")
	Simulation.advance(remote, start + 9.6, 1.0, Callable(), false, focus)
	_expect(v.stock.metal == metal + 6 and v.stock.ore == ore and not Industry.active(v), "Missing remote metal at 9.6 seconds")
	_expect(is_equal_approx(Industry.Energy.progress(v).powered_seconds - energy, 9.6), "Incorrect remote energy")
	var final_stock: Dictionary = v.stock.duplicate()
	_expect(not Simulation.advance(remote, start + 9.6, 1.0, Callable(), false, focus) and v.stock == final_stock, "Duplicate output while frozen")

func _photo(label: String) -> void:
	if shots.is_empty(): return
	ui._layout()
	for i: int in 5: await process_frame
	if label != "04-Bestaetigung": ui._scroll.ensure_control_visible(page._epochs[2 if label.begins_with("01") else 3].action)
	for i: int in 4: await process_frame
	await RenderingServer.frame_post_draw
	_expect(root.get_texture().get_image().save_png(shots.path_join(label + ".png")) == OK, "Screenshot " + label)

func _end() -> void:
	paused = false
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("EPOCH_RESEARCH_PASSED ", checks)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)
