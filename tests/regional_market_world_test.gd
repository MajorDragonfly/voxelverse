extends "res://tests/tribal_age_test.gd"
## Real sphere, residents, menu, writer and cold resume. The phase-2 receipt
## and initial stock are isolated scenario setup, not an epoch acceptance test.
const Playtest = preload("res://ui/frontend/tribal_playtest.gd")
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Medieval = preload("res://world/tribe/medieval_phase_handoff.gd")
const Atomic = preload("res://core/persistence/atomic_json.gd")
const EXPECTED := "user://river-market-expected.json"
var flow: Node

func _run() -> void:
	root.size = Vector2i(1280, 800)
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	flow = root.get_node("SessionFlow")
	saves.autosave_enabled = false
	root.get_node("LocaleManager")._apply("de")
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	Engine.time_scale = 3.0
	if "--market-restart" in OS.get_cmdline_user_args():
		await _restart_market()
	else:
		await _first_market()
	paused = false
	if failures.is_empty(): print("RIVER_MARKET_PASSED")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _wait_for_village(confirming: bool) -> bool:
	var deadline := Time.get_ticks_msec() + (90000 if confirming else 150000)
	while Time.get_ticks_msec() < deadline:
		tribe = current_scene.get_node_or_null("Nest/Tribe") if current_scene else null
		if is_instance_valid(tribe) and (tribe.panel.confirmation_open if confirming else (not flow.loading and tribe.is_active() and not tribe.navigation.pending)):
			return true
		await physics_frame
		await process_frame
	_expect(false, "Timed out waiting for the market village")
	return false

func _prepare_market() -> void:
	_expect(Playtest.start(flow), "Sphere village could not start")
	if not await _wait_for_village(true): return
	saves.autosave_enabled = false
	tribe.panel.confirm.pressed.emit()
	if not await _wait_for_village(false): return
	root.size = Vector2i(1280, 800)
	await _frames(8)
	var village: Dictionary = tribe.village()
	var page: Node = tribe.panel._neighbors
	tribe.panel._collapsed = false
	tribe.panel._tabs.current_tab = page.get_index()
	for kind: String in ["wood", "food"]:
		village.stock[kind] += 18
		village.deposits[kind].remaining -= 18
	tribe.panel.refresh()
	await _frames(6)
	print("MARKET_WORLD contact ",root.size," ",_physical_rect(tribe.panel._scroll)," ",_physical_rect(page.contact_button)," ",page.contact_button.is_visible_in_tree())
	await _click(page.contact_button)
	if tribe.neighbors.data().is_empty():
		_expect(false, "Cannot open a radial trade route: " + tribe.status + " " + saves.last_error)
		return
	tribe.select_all()
	await _click(page.aid_button)
	await _until(func() -> bool: return tribe.neighbors.data().aid.status == "completed" and tribe.neighbors.data().aid.shipments.is_empty(), 3000)
	if tribe.neighbors.data().aid.status != "completed":
		_expect(false, "The neighbors never received their supplies: " + str(tribe.neighbors.data().aid))
		return
	var courier: String = village.members[1].id
	tribe.select_member(courier)
	tribe.select_member(village.members[0].id, true)
	tribe.panel.refresh()
	var wood_before: int = village.stock.wood
	_expect(page.courier_button.visible and not page.courier_button.disabled and not page.trade_button.visible, "No trader choice for a group")
	await _click(page.courier_button)
	_expect(tribe.selected == [courier] and village.stock.wood == wood_before and not tribe.neighbors.data().has("barter"), "Choosing a trader charged stock or selected the wrong resident")
	print("MARKET_WORLD shelter ready ",tribe.neighbors.data().stock)
	for trip in range(1, 4):
		tribe.panel.refresh()
		await _click(page.trade_button)
		await _until(func() -> bool: return int(tribe.neighbors.data().get("barter", {}).get("food_home",0)) == trip, 700)
		if tribe.neighbors.data().get("barter",{}).get("food_home") != trip:
			_expect(false, "Physical delivery stalled at %d: %s %s" % [trip, tribe.status, str(tribe.member_record(courier))])
			return
		print("MARKET_WORLD food returned ",trip)
	_expect(not page.market_card.visible and not tribe.neighbors.sign_market_result().ok, "Tribal phase allowed a medieval agreement")
	# Preserve the same village and all earned records in the medieval fixture.
	var campaign: Dictionary = state.campaign.data
	var handoff := {"body_id": village.body_id, "tribe_id": village.id, "species_id": village.species_id, "faction_id": village.faction_id}
	_expect(Medieval.install(campaign, village.body_id, handoff).is_empty(), "Invalid origin village")
	var key := Medieval.Ids.scoped("transition", str(campaign.id), "1:2")
	campaign.completed_transitions[key] = Medieval.receipt(handoff).merged({"id": key, "from": 1, "to": 2, "confirmed": true})
	state.current_phase = 2
	_expect(saves.save_now(), "Cannot write market setup: " + saves.last_error)
	if not failures.is_empty(): return
	tribe.panel.refresh()
	_expect(page.market_button.visible and not page.wood_button.visible, "Signed actions appeared before confirming")
	page.market_button.grab_focus()
	var offer: Dictionary = tribe.neighbors.data().barter.duplicate(true)
	for language: String in ["en", "de"]:
		root.get_node("LocaleManager")._apply(language)
		tribe.panel.refresh()
		await _frames(3)
		_expect(page.market_button.has_focus() and not page.market_button.disabled and
			("Sign market pact" if language == "en" else "Marktpakt schließen") in page.market_button.text and
			tribe.neighbors.data().barter == offer, "Refresh or locale change lost the focused pact or changed its terms")

func _first_market() -> void:
	await _prepare_market()
	if not failures.is_empty(): return
	var campaign: Dictionary = state.campaign.data
	var village: Dictionary = tribe.village()
	var page: Node = tribe.panel._neighbors
	var courier: String = village.members[1].id
	var before: Dictionary = tribe.neighbors.data().duplicate(true)
	var path: String = saves.save_path
	var disk := FileAccess.get_file_as_string(path)
	saves.save_path = "user://missing-market-parent/rejected.json"
	_expect(not tribe.neighbors.sign_market_result().ok and tribe.neighbors.data() == before and FileAccess.get_file_as_string(path) == disk, "Failed market save lost timber or the offer")
	saves.save_path = path
	tribe.panel.refresh()
	await _click(page.market_button)
	if not Neighbor.Barter.signed(tribe.neighbors.data()):
		_expect(false, "Market signature failed: " + tribe.status + " " + saves.last_error)
		return
	var pact: Dictionary = tribe.neighbors.data().barter.market
	_expect(tribe.neighbors.data().stock.wood == 1 and not tribe.neighbors.sign_market_result().ok, "Stall was not paid exactly once")
	_expect(tribe.neighbors.props.has_node("RiverMarket") and tribe.neighbors.props.get_child_count() == 1, "Missing or unbatched market")
	var epoch := Medieval.Civilization.describe(campaign, village.body_id, 2, 3)
	var goal: Dictionary = epoch.requirements.filter(func(r: Dictionary) -> bool: return r.id == "institutions")[0]
	_expect(goal.met and goal.progress.agreement_id == pact.id and not epoch.available, "Pact did not satisfy its own requirement or advanced the era")
	root.get_node("LocaleManager")._apply("en")
	tribe.panel.refresh()
	_expect(page.wood_button.visible and "wood" in page.wood_button.text and not page.market_button.visible, "English reverse action missing")
	var wood: int = village.stock.wood
	var food: int = village.stock.food
	var previous := village.duplicate(true)
	before = tribe.neighbors.data().duplicate(true)
	saves.save_path = "user://missing-market-parent/rejected.json"
	_expect(not tribe.neighbors.start_trade_result(true).ok and tribe.neighbors.data() == before and tribe.village() == previous, "Rejected reverse trade retained cargo")
	saves.save_path = path
	tribe.panel.refresh()
	await _click(page.wood_button)
	await _until(func() -> bool: return tribe.neighbors.data().barter.leg == "inbound", 700)
	paused = true
	if tribe.neighbors.data().barter.leg != "inbound":
		_expect(false, "No physical market pickup: " + tribe.status)
		return
	_expect(tribe.member_record(courier).cargo == "wood" and tribe.village().stock.wood == wood, "Wood was paid before reaching home")
	_expect(saves.save_now(), "Cannot save on return: " + saves.last_error)
	_expect(Atomic.write(EXPECTED, {"path":path, "agreement":pact.id, "wood":wood, "food":food, "courier":courier, "campaign":campaign.id}, false) == OK, "Could not write cold expectation")
	if not failures.is_empty(): return
	print("MARKET_WORLD restarting with wood in transit")
	flow.return_to_title()
	await scene_changed
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--market-restart"])
	var exit_code := OS.execute(OS.get_executable_path(), args, output, true)
	_expect(exit_code == 0 and str(output).contains("MARKET_COLD_PASSED") and not str(output).contains("SCRIPT ERROR"), "Market cold process: " + str(output))

func _restart_market() -> void:
	var expected := Atomic.parse_dictionary(FileAccess.get_file_as_string(EXPECTED))
	await flow.load_game(expected.path)
	if not await _wait_for_village(false): return
	_expect(state.current_phase == 2 and state.campaign.data.id == expected.campaign, "Restart replaced phase or campaign")
	await _until(func() -> bool: return tribe.neighbors.data().barter.leg == "completed", 900)
	var neighbor: Dictionary = tribe.neighbors.data()
	_expect(neighbor.barter.market.id == expected.agreement and neighbor.barter.market.wood_home == 1, "Wrong agreement or repeated delivery")
	_expect(tribe.village().stock.wood == expected.wood + 1 and tribe.village().stock.food == expected.food - 1 and tribe.member_record(expected.courier).cargo == "", "Return trip failed conservation")
	_expect(neighbor.stock.wood == 0 and neighbor.stock.food == 4 and tribe.neighbors.props.has_node("RiverMarket"), "Market stock or props were not retained")
	_expect(saves.save_now(), "Delivered wood invalidated the campaign: " + saves.last_error)
	if failures.is_empty(): print("MARKET_COLD_PASSED")
