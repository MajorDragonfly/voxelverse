extends SceneTree
const Tribal = preload("res://core/progression/tribal_progression.gd")
const Evidence = preload("res://core/progression/tribal_economy_progress.gd")
const Tribe = preload("res://world/tribe/tribe_state.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Epoch = preload("res://core/progression/civilization_contract.gd")
const PhasePlan = preload("res://core/progression/phase_progression_plan.gd")
var failures: Array[String] = []
var campaign: Dictionary
var body: Dictionary
var village: Dictionary
var model = Tribal.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	campaign = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/home_group_pr20.json"))["campaign"]
	body = campaign["bodies"]["15838"]
	var anchor: Array = body["home_group"]["anchor"]
	village = Tribe.create(body["home_group"], campaign, {"position": anchor}, {"wood": anchor, "stone": anchor, "food": anchor, "huts": [anchor, anchor]})
	body["tribe"] = village
	village["tools"] = 1
	village["garden"] = 1
	village["grown"] = 24
	village["stock"]["food"] = 18
	village["stock"]["water"] = 12
	for station: String in Economy.STATIONS:
		var resource: String = Economy.STATIONS[station]
		village["economy"]["stations"][station] = {"id": Ids.scoped("workplace", village["id"], station), "position": anchor.duplicate()}
		village["economy"]["produced"][resource] = 24
		village["deposits"][resource]["remaining"] = 8
	_expect(Tribe.validate(village, body, campaign).is_empty(), "Invalid renewable fixture")
	_assign(0, "forester")
	_observe(village.duplicate(true), 0)
	_expect(model.wallet()["earned"]["social"] == 0 and _evidence()["jobs"].is_empty(), "Job assignment invented an achievement")
	# Cargo already present when this contract first loads has no witnessed pickup.
	village["members"][0]["cargo"] = "wood"
	village["deposits"]["wood"]["remaining"] -= 1
	_deliver(0)
	_expect(_evidence()["jobs"].is_empty(), "Legacy cargo counted as a full work cycle")
	for cycle in range(3):
		_cycle(0, "forester", "wood")
	for cycle in range(3):
		_cycle(0, "mason", "stone")
	var solo: Dictionary = model.economy_progress(village).professions
	_expect(not solo.met and solo.completed == 2 and solo.workers == 1, "One resident cycling professions counted as community work")
	_expect(solo.deliveries.forester == 3 and solo.deliveries.mason == 3 and solo.deliveries.weaver == 0, "Workplace counters did not follow actual deliveries")
	var page := preload("res://ui/epoch_research.gd").new()
	_expect(page._count({"id": "professions", "progress": solo}) == "1/2", "Development book showed a finished group before a second resident helped")
	solo.deliveries.weaver = 3
	_expect(model.economy_progress(village).professions.deliveries.weaver == 0, "Viewing work edited the saved receipts")
	# Pause and reload while carrying: retain the profession that did the work.
	_assign(1, "mason")
	_pickup(1, "stone")
	village["members"][1]["order"] = "wait"
	village["members"][1]["paused_order"] = "stone"
	var paused_state: Dictionary = JSON.parse_string(JSON.stringify(model.export_state()))
	_expect(model.import_state(paused_state), "In-flight work did not deserialize")
	_observe(village.duplicate(true), 1)
	_expect(JSON.parse_string(JSON.stringify(model.export_state())) == paused_state, "Waiting completed the saved transport")
	_assign(1, "weaver")
	_deliver(1)
	_expect(model.economy_progress(village)["professions"]["met"] and model.export_state()["awards"].has("working_professions"), "Completed shared professions were not rewarded")
	var shared: Dictionary = model.economy_progress(village).professions
	_expect(shared.workers == 2 and page._count({"id": "professions", "progress": shared}) == "2/2", "The second worker did not complete the book objective")
	page.free()
	_expect(not _evidence()["jobs"].has("weaver"), "Changing the title reassigned previous work")
	var earned: int = model.wallet()["earned"]["social"]
	_cycle(1, "mason", "stone")
	_expect(model.wallet()["earned"]["social"] == earned, "Completed professions paid twice")
	# A timer and stored resources alone never establish actual resident consumption.
	model.observe_supply(village, body, campaign, 1, 180.0)
	_expect(not model.economy_progress(village)["supply"]["met"], "Timer or stock alone fulfilled supply")
	_check_breaks()
	_check_waiting_breaks()
	var clock: Dictionary = model.export_state()
	for delta: float in [0.0, -1.0, NAN, INF]:
		model.observe_supply(village, body, campaign, 1, delta)
	_expect(model.export_state() == clock, "Pause or invalid time advanced evidence")
	for index in range(3):
		_consume(index, false)
		_consume(index, true)
	model.observe_supply(village, body, campaign, 1, 0.1)
	_expect(model.economy_progress(village)["supply"]["met"] and model.export_state()["awards"].has("sustained_supply"), "Actual meals, drinks and sustained reserves did not count")
	var paid: Dictionary = model.export_state()["awards"]
	var full: Dictionary = model.export_state()
	_expect(Evidence.supply_unchanged(_evidence(), village), "Full and healthy window was not recognized.")
	var unchanged: Dictionary = model.observe_live_supply(village, body, campaign, 1, 0.25)
	_expect(not unchanged.changed and unchanged.rewards.is_empty() and model.export_state() == full, "A full healthy window paid twice or changed.")
	var hungry := village.duplicate(true)
	hungry.members[0].hunger = 19.0
	_expect(not Evidence.supply_unchanged(_evidence(), hungry), "The first hungry resident must invalidate a healthy window.")
	hungry.members[0].hunger = 20.0
	hungry.members[1].hydration = 19.0
	_expect(not Evidence.supply_unchanged(_evidence(), hungry), "The first thirsty resident must invalidate a healthy window.")
	var home := village.duplicate(true)
	var before_move: Dictionary = model.export_state()
	home.members.pop_back()
	var current: Dictionary = model.economy_progress(home).supply
	_expect(current.met and current.fed == 2 and current.drunk == 2 and current.count == 2, "Founder still counted in the home village")
	var replacement: Dictionary = village.members[2].duplicate(true)
	replacement.id = "new_resident"
	home.members.append(replacement)
	current = model.economy_progress(home).supply
	_expect(not current.met and current.fed == 2 and current.drunk == 2 and current.count == 3, "The new resident inherited a founder's receipts")
	_expect(model.export_state() == before_move, "Inspecting the current residents erased earned progress")
	village["stock"]["water"] = 0
	_expect(not Evidence.supply_unchanged(_evidence(), village), "Water loss did not invalidate a full window.")
	model.observe_live_supply(village, body, campaign, 1, 1.0)
	_expect(_evidence()["healthy_seconds"] == 0.0 and _evidence()["fed"].is_empty() and _evidence()["drunk"].is_empty(), "Shortage did not reset the current supply window")
	_expect(model.export_state()["awards"] == paid, "Shortage revoked historical earned points")
	_expect(Evidence.supply_unchanged(_evidence(), village), "Repeated empty window was not recognized.")
	var empty: Dictionary = model.export_state()
	_expect(not model.observe_live_supply(village, body, campaign, 1, 0.25).changed and model.export_state() == empty, "Empty window was processed twice.")
	village["stock"]["water"] = 6
	_expect(not Evidence.supply_unchanged(_evidence(), village), "Restoring supply did not restart observation.")
	model.observe_live_supply(village, body, campaign, 1, 0.25)
	_expect(_evidence().healthy_seconds == 0.25, "Recovery skipped the first valid quarter second.")
	model.observe_live_supply(village, body, campaign, 1, 179.75)
	_expect(not model.economy_progress(village)["supply"]["met"], "Previous-window consumption counted after a shortage")
	var description: Dictionary = Epoch.describe(campaign, "15838", 1, 2, {"supply": {"met": true, "text": ""}, "professions": {"met": true, "text": ""}})
	_expect(not description["available"] and not description["implemented"], "All economy goals bypassed the missing medieval runtime")
	_expect(PhasePlan.phase(2).implemented and PhasePlan.phase(3).implemented and not PhasePlan.phase(4).implemented, "Playable eras or locked space age mislabeled")
	var gateway: Dictionary = {"settlements": {"met": true, "text": "2/2"}, "trade": {"met": false, "text": "29/30"}}
	var modern: Dictionary = Epoch.describe(campaign, "15838", 2, 3, gateway, false)
	_expect(not modern.available and not modern.implemented and modern.requirements[0].supported and modern.requirements[0].met and modern.requirements[1].supported and not modern.requirements[1].met, "M8 gateway did not expose the two supported M7 prerequisites")
	gateway.trade.met = true
	modern = Epoch.describe(campaign, "15838", 2, 3, gateway, false)
	_expect(modern.requirements[1].met and not modern.available, "Thirty delivered goods unlocked the unfinished M8 runtime")
	_phase_two_supply_receipts()
	# Future nested schemas must reach the save service's overwrite protection.
	var future: Dictionary = model.export_state()
	future["villages"][village["id"]]["economy"]["schema"] = Evidence.SCHEMA + 1
	_expect(Tribal.has_unsupported_contract(future) and not model.import_state(future), "Future nested evidence was silently downgraded")
	# Migration retains old paid progress and buys, but starts no economic history.
	var legacy: Dictionary = model.export_state()
	legacy["schema"] = 1
	legacy["awards"].erase("working_professions")
	legacy["awards"].erase("sustained_supply")
	legacy["villages"][village["id"]].erase("economy")
	_expect(model.import_state(legacy), "Tribal schema 1 cannot migrate")
	_expect(model.export_state()["schema"] == Tribal.SCHEMA and _evidence().is_empty() and model.export_state()["awards"] == legacy["awards"], "Migration lost points or invented economic work")
	print(JSON.stringify({"test": "tribal_economy_progress", "passed": failures.is_empty(), "failures": failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _check_waiting_breaks() -> void:
	var Work = preload("res://world/tribe/village_work.gd")
	var local := village.duplicate(true)
	var a: Dictionary = local.members[0]
	var b: Dictionary = local.members[1]
	var c: Dictionary = local.members[2]
	for member: Dictionary in local.members:
		member.merge({"order": "wait", "cargo": "", "stage": "outbound", "paused_order": "", "hunger": 40.0, "hydration": 40.0}, true)
	a.hunger = 3.0
	b.hydration = 2.0
	c.order = "wood"
	local.stock.merge({"water": 1, "food": 0, "milk": 0, "eggs": 1}, true)
	var original := local.duplicate(true)
	_expect(Work.waiting_breaks(local, []) == {"feed": [a.id], "drink": [b.id]} and local == original, "Idle care spent supplies or missed the most urgent needs")
	_expect(Work.waiting_breaks(local, [a.id]) == {"feed": [b.id], "drink": [b.id]}, "Unavailable courier included")
	b.paused_order = "wood"
	a.cargo = "wood"
	_expect(Work.waiting_breaks(local, []) == {"feed": [], "drink": []}, "Paused assignment or cargo was redirected")
	b.paused_order = ""
	a.cargo = ""
	a.order = "drink"
	c.stage = "meal"
	_expect(Work.waiting_breaks(local, []) == {"feed": [], "drink": []}, "Promised a portion already in use")
	a.position = local.anchor.duplicate()
	Work.step(local, a, 0.1, 1.0, [])
	_expect(a.order == "wait" and local.stock.water == 0 and a.hydration > 40.0, "The drink did not finish in one debited portion")
	c.stage = "outbound"
	Work.begin_care(local, "feed", [b.id])
	b.position = local.anchor.duplicate()
	Work.step(local, b, 0.1, 1.0, [])
	_expect(b.order == "wait" and local.stock.eggs == 0 and b.hunger > 40.0 and c.order == "wood", "The waiting meal changed a worker or skipped the egg")

func _check_breaks() -> void:
	var Work = preload("res://world/tribe/village_work.gd")
	var home := village.duplicate(true)
	var record: Dictionary = _evidence().duplicate(true)
	var worker: Dictionary = home.members[0]
	var idle: Dictionary = home.members[1]
	var busy: Dictionary = home.members[2]
	for m: Dictionary in home.members:
		m.stage = "outbound"
		m.cargo = ""
		m.paused_order = ""
		m.hunger = 75.0
		m.hydration = 80.0
	worker.order = "wood"
	worker.work = 1.1
	idle.order = "wait"
	busy.order = "water"
	busy.cargo = "water"
	busy.stage = "return"
	record.fed[worker.id] = true
	record.drunk[idle.id] = true
	var view := Evidence.progress(record, home)
	_expect(view.supply.care.drink == [worker.id] and view.supply.care.feed == [idle.id], "Help includes a receipt or a carrier")
	view.supply.care.drink.clear()
	_expect(Evidence.progress(record, home).supply.care.drink == [worker.id], "Reading the card consumed a drink")
	var before := home.duplicate(true)
	Work.begin_care(home, "drink", [worker.id])
	Work.begin_care(home, "feed", [idle.id])
	_expect(worker.stage == "drink" and worker.order == "wood" and idle.order == "feed" and busy == before.members[2], "Request replaced work or touched cargo")
	_expect(home.stock == before.stock and not record.drunk.has(worker.id), "Credited a meal before arrival")
	_expect(Evidence.progress(record, home).supply.care.drink.is_empty(), "A second order repeated the drink")
	worker.position = home.anchor.duplicate()
	idle.position = home.anchor.duplicate()
	var effects := []
	Work.step(home, worker, 0.1, 1.0, effects)
	Work.step(home, idle, 0.1, 1.0, effects)
	_expect(worker.order == "wood" and worker.stage == "outbound" and worker.work == before.members[0].work and idle.order == "wait", "A break discarded partial work or changed an idle role")
	_expect(home.stock.water == before.stock.water - 1 and home.meals == before.meals + 1 and home.economy.drinks == before.economy.drinks + 1, "Wrong food or drink debit")
	worker.hydration = 95.0
	idle.paused_order = "wood"
	_expect(Evidence.progress(record, home).supply.care == {"feed": [], "drink": []}, "Sent a full or paused worker")
	record.healthy_seconds = 179.0
	_expect(Evidence.progress(record, home).supply.care.is_empty(), "Suggested a final break before the supply window")

func _phase_two_supply_receipts() -> void:
	var late := Tribal.new()
	var first: Dictionary = village.duplicate(true)
	first.stock.water += 3
	first.economy.produced.water += 3
	var first_body: Dictionary = body.duplicate(true)
	first_body.tribe = first
	late.observe_supply(first, first_body, campaign, 2, 0.1)
	_supply_everyone(late, first, first_body)
	var first_result: Dictionary = late.observe_supply(first, first_body, campaign, 2, 180.0)
	_expect(first_result.rewards.size() == 1 and late.has_milestone("sustained_supply", first.id), "Phase-two settlement could not finish its real sustained-supply prerequisite: %s" % str(late.export_state()))
	var second: Dictionary = first.duplicate(true)
	second.id = str(first.id) + ":second"
	for kind: String in second.deposits:
		second.deposits[kind].id = Ids.scoped("resource", second.id, kind)
	for station: String in second.economy.stations:
		second.economy.stations[station].id = Ids.scoped("workplace", second.id, station)
	second.stock["food"] = int(second.stock.get("food", 0)) + 3
	second.economy.produced["food"] = int(second.economy.produced.get("food", 0)) + 3
	second.stock["water"] = int(second.stock.get("water", 0)) + 3
	second.economy.produced["water"] = int(second.economy.produced.get("water", 0)) + 3
	var second_body: Dictionary = body.duplicate(true)
	second_body.tribe = second
	second_body["_settlement_id"] = second.id
	late.observe_supply(second, second_body, campaign, 2, 0.1)
	_supply_everyone(late, second, second_body)
	var second_result: Dictionary = late.observe_live_supply(second, second_body, campaign, 2, 180.0)
	_expect(second_result.rewards.is_empty() and late.has_milestone("sustained_supply", second.id) and late.wallet().earned.social == 3, "Second supplied settlement lacked its own prerequisite or repaid campaign points: %s" % str(late.export_state()))
	_expect(Tribal.validate(late.export_state()).is_empty(), "Multiple settlement supply receipts produced an invalid save")
	if not late.export_state().awards.has("sustained_supply"):
		return
	var legacy: Dictionary = late.export_state()
	legacy.schema = 3
	legacy.awards.sustained_supply.erase("village_ids")
	var restored := Tribal.new()
	_expect(restored.import_state(legacy) and restored.has_milestone("sustained_supply", first.id) and not restored.has_milestone("sustained_supply", second.id), "Legacy supply receipt did not migrate without inventing a second settlement")

func _supply_everyone(progress: Variant, target: Dictionary, target_body: Dictionary) -> void:
	for index: int in range(target.members.size()):
		target.members[index].profession = "provider"
		target.members[index].order = Economy.JOB_ORDER.provider
		target.members[index].paused_order = ""
		target.members[index].hunger = 39.0
		var before: Dictionary = target.duplicate(true)
		target.members[index].hunger = 70.0
		target.stock.food -= 1
		target.meals += 1
		progress.observe(before, target, target.members[index].id, target_body, campaign, 2)
		target.members[index].hydration = 39.0
		before = target.duplicate(true)
		target.members[index].hydration = 70.0
		target.stock.water -= 1
		target.economy.drinks += 1
		progress.observe(before, target, target.members[index].id, target_body, campaign, 2)

func _evidence() -> Dictionary:
	return model.export_state()["villages"][village["id"]]["economy"]

func _assign(index: int, profession: String) -> void:
	village["members"][index]["profession"] = profession
	village["members"][index]["order"] = Economy.JOB_ORDER[profession]
	village["members"][index]["paused_order"] = ""

func _cycle(index: int, profession: String, resource: String) -> void:
	_assign(index, profession)
	var before: Dictionary = village.duplicate(true)
	_pickup(index, resource)
	var picked: Dictionary = village.duplicate(true)
	_deliver(index)
	var once: Dictionary = model.export_state()
	model.observe(before, picked, village["members"][index]["id"], body, campaign, 1)
	_expect(model.export_state() == once, "Replayed old pickup reopened delivered cargo")

func _pickup(index: int, resource: String) -> void:
	var before: Dictionary = village.duplicate(true)
	village["members"][index]["cargo"] = resource
	village["deposits"][resource]["remaining"] -= 1
	_observe(before, index)

func _deliver(index: int) -> void:
	var before: Dictionary = village.duplicate(true)
	var resource: String = village["members"][index]["cargo"]
	village["stock"][resource] += 1
	village["delivered"] += 1
	village["members"][index]["cargo"] = ""
	_observe(before, index)
	var once: Dictionary = model.export_state()
	_observe(before, index)
	_expect(model.export_state() == once, "Delivery replay changed evidence")

func _consume(index: int, water: bool) -> void:
	_assign(index, "provider")
	var need: String = "hydration" if water else "hunger"
	village["members"][index][need] = 39.0
	var before: Dictionary = village.duplicate(true)
	village["members"][index][need] = 70.0
	village["stock"]["water" if water else "food"] -= 1
	if water:
		village["economy"]["drinks"] += 1
	else:
		village["meals"] += 1
	_observe(before, index)

func _observe(before: Dictionary, index: int) -> void:
	_expect(Tribe.validate(before, body, campaign).is_empty() and Tribe.validate(village, body, campaign).is_empty(), "Invalid work fixture")
	model.observe(before, village, village["members"][index]["id"], body, campaign, 1)
	_expect(Tribal.validate(model.export_state()).is_empty(), "Work produced an invalid save")

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
