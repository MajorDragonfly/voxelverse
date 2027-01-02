extends "res://tests/field_plow_test.gd"
## M8 processor slice: paid smelter, one reserved batch and cold continuation.
const Technology = preload("res://world/tribe/medieval_technology.gd")
const Ledger = preload("res://world/tribe/medieval_storage_ledger.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const SmelterPlan = preload("res://ui/tribe/smelter_plan.gd")
const Areas = preload("res://world/tribe/resource_area_model.gd")
const LocalSources = preload("res://world/tribe/local_resource_source_model.gd")
const SMELTING_CHECKPOINT: String = "user://modern-industry-smelting.json"

class StateStub extends Node:
	var current_phase: int = 2

class ControllerHost extends "res://world/tribe/tribe_controller.gd":
	var snapshot: Dictionary = {}
	var body_snapshot: Dictionary = {}
	var fail_writes: bool = false
	func _ready() -> void: pass
	func is_active() -> bool: return true
	func village() -> Dictionary: return snapshot
	func body() -> Dictionary: return body_snapshot
	func has_loaded_village() -> bool: return true
	func _save_economy(before: Dictionary) -> bool:
		if fail_writes:
			snapshot = before
			return false
		return true

class PanelHarness extends "res://ui/tribe/tribe_panel.gd":
	func _ready() -> void: pass

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--smelting-cold" in OS.get_cmdline_user_args():
		await _cold_restart()
		return
	var fixture: Dictionary = _ready_fixture()
	var village: Dictionary = fixture.body.tribe
	var worker: Dictionary = village.members[1]
	var host := ControllerHost.new()
	host.snapshot = village
	host.body_snapshot = fixture.body
	host._state = StateStub.new()
	var panel := PanelHarness.new()
	panel.controller = host
	root.add_child(panel)
	panel.call("_build")
	_expect(panel.get("_buttons").has("smelter") and panel.get("_buttons").has("smelt") and panel.get("_stock_labels").has("metal"), "Regular village UI omitted smelter, smelting or metal stock")

	# Economy 9 is admitted only without post-version state and migrates inertly.
	var legacy: Dictionary = village.duplicate(true)
	legacy.economy.schema = 9
	legacy.stock.erase("metal")
	legacy.economy.erase("industry")
	legacy.economy.erase("energy")
	var loose: Dictionary = LocalSources.candidate(legacy.anchor, 0, 0)
	_expect(LocalSources.admit(legacy, loose), "Economy 9 could not admit its saved local source")
	_expect(not Areas.create(legacy, legacy.anchor, 2.0, "wood").is_empty(), "Economy 9 could not create its saved gathering area")
	var legacy_before: Dictionary = legacy.duplicate(true)
	_expect(Tribe.validate(legacy, fixture.body, fixture.campaign).is_empty(), "Economy 9 was rejected before migration")
	_expect(Tribe.Economy.upgrade(legacy), "Economy 9 did not migrate")
	legacy_before.economy.schema = Tribe.Economy.SCHEMA
	legacy_before.stock.metal = 0
	Industry.install(legacy_before.economy)
	Tribe.Economy.Energy.install(legacy_before.economy)
	_expect(legacy == legacy_before, "Smelting migration invented metal, work or identities")

	for kind: String in {"wood": 18, "stone": 13}:
		_harvest(village, worker, kind, maxi(0, int({"wood": 18, "stone": 13}[kind]) - int(village.stock[kind])))
	_expect(Technology.acquire(village, 2).ok, "Housing prerequisite could not be acquired")
	_expect(SmelterPlan.next_step(village, 2).is_empty(), "Plan bypassed this village's ledger")
	_expect(Technology.acquire_storage(village, 2, true).ok, "Storage prerequisite could not be acquired")
	host.selected = [str(worker.id)]
	host.snapshot = village.duplicate(true)
	_expect(not host.assign_profession("miner") and host.snapshot == village, "Profession list started mining before the mine was built")
	_expect(not host.call("_commit_order", "ore") and host.snapshot == village, "Direct order started work without a mine")
	host.snapshot.members[1].profession = "miner"
	var old_job := host.snapshot.duplicate(true)
	_expect(not host.call("_commit_order", "profession") and host.snapshot == old_job, "Legacy profession resumed without a mine")
	host.snapshot = village
	_expect(SmelterPlan.next_step(village, 1).is_empty(), "Tribal village offered industry")
	var shortage := village.duplicate(true)
	shortage.stock.stone = 1
	shortage.members[1].cargo = "stone"
	shortage.members[1].stage = "return"
	var plan := SmelterPlan.next_step(shortage, 2)
	_expect(plan.target == "mine" and plan.order == "stone" and plan.missing == 3, "Mine price counted a stone that had not arrived")
	shortage.project = {"kind": "garden"}
	_expect(SmelterPlan.next_step(shortage, 2).is_empty(), "Plan replaced an active project")
	# Build the mine and the smelter through the common paid construction path.
	for build: String in ["mine", "smelter"]:
		var before_plan := village.duplicate(true)
		_expect(SmelterPlan.next_step(village, 2).order == build and village == before_plan, "Construction suggestion was out of order or spent the price")
		for kind: String in Tribe.Economy.COSTS[build]: village.stock[kind] -= int(Tribe.Economy.COSTS[build][kind])
		village.project = Tribe.Economy.station_project(village, build, Home.offset_place(village.anchor, Vector3(7 if build == "mine" else -7, 0, 0)))
		worker.order = build
		_arrived_build(village, worker)
	_expect(village.economy.stations.has("mine") and village.economy.stations.has("smelter"), "Ordinary construction did not create both M8 workplaces")
	_expect(SmelterPlan.next_step(village, 2).order == "ore" and SmelterPlan.next_step(village, 2).missing == 12, "No first batch instruction")
	_check_ore_reserve(host, village)
	village.economy.produced.ore = 12
	village.stock.ore = 12
	_expect(SmelterPlan.next_step(village, 2).order == "smelt", "Did not offer a paid batch")
	var imported := village.duplicate(true)
	imported.economy.stations.erase("mine")
	_expect(SmelterPlan.next_step(imported, 3).order == "smelt", "Imported ore required a redundant mine")
	_expect(SmelterPlan.partner_step(imported, village).is_empty(), "Offered a village its own mine as a partner")
	_expect(Industry.start(imported, str(worker.id)).is_empty() and imported.stock.ore == 0, "Furnace did not reserve the imported load without a mine")
	var furnace_worker: Dictionary = imported.members[1]
	furnace_worker.position = Industry.target(imported).duplicate(true)
	Work.step(imported, furnace_worker, Industry.WORK_SECONDS, 1.0, [])
	_expect(imported.stock.metal == 6 and furnace_worker.order == "wait", "Using imported ore required a local mining job")
	var gathering: String = Areas.create(village, Home.offset_place(village.anchor, Vector3(1, 0, 0)), 2.0, "wood")
	_expect(not gathering.is_empty() and Areas.assign(village, gathering, [worker]), "Gathering fixture could not assign the future smelter worker")
	host.selected = [str(worker.id)]
	host.fail_writes = true
	var failed_before: Dictionary = village.duplicate(true)
	_expect(not host.call("_commit_order", "smelt"), "Failed save reported a successful smelting start")
	_expect(host.snapshot == failed_before, "Failed save changed ore, batch, worker or ledger")
	village = host.snapshot
	worker = village.members[1]
	host.fail_writes = false
	var before_stock: Dictionary = village.stock.duplicate(true)
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Stored ore could not start a smelting batch")
	_expect(worker.get("resource_area_id", "") == "" and worker.get("resource_source_id", "") == "" and int(Areas.get_area(village, gathering).workers) == 0, "Smelting assignment retained a gathering binding")
	Ledger.observe(village, before_stock)
	_expect(village.stock.ore == 0 and village.stock.metal == 0 and village.economy.technology.storage.withdrawals.ore == 12, "Batch start did not reserve exactly 12 ore once")
	var reserved: Dictionary = village.economy.industry.batch.duplicate(true)
	var ongoing := SmelterPlan.next_step(village, 2)
	_expect(ongoing.target == "batch" and ongoing.batch == reserved.id and ongoing.worker == worker.id, "Plan ignored a paid batch")
	_expect(not host.call("_commit_order", "wait") and village.economy.industry.batch == reserved, "Ordinary reassignment interrupted the reserved smelting batch")
	host.snapshot = village.duplicate(true)
	_expect(not host.assign_profession("miner") and host.snapshot == village, "Changing profession stole the worker from a paid batch")
	host.selected = [str(village.members[0].id), str(worker.id)]
	_expect(not host.assign_profession("forester") and host.snapshot == village, "Group assignment partially changed a paid crew")
	host.selected = [str(worker.id)]
	host.snapshot = village
	worker.order = "wait"
	worker.erase("workplace_id")
	var interrupted := village.duplicate(true)
	_expect(not host.assign_profession("none") and village == interrupted, "Interrupted batch lost its reserved worker to a profession change")
	_expect(Industry.start(village, str(worker.id)).is_empty() and village.economy.industry.batch == reserved and worker.order == Industry.ORDER, "Interrupted batch could not regain its original worker without a second reservation")
	before_stock = village.stock.duplicate(true)
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	var effects: Array = []
	Work.step(village, worker, Industry.WORK_SECONDS / 2.0, 1.0, effects)
	Ledger.observe(village, before_stock)
	_expect(is_equal_approx(float(village.economy.industry.batch.progress), Industry.WORK_SECONDS / 2.0) and village.stock.metal == 0, "Partial smelting progress completed or lost its batch")
	var timed := village.duplicate(true)
	_expect(is_equal_approx(SmelterPlan.work_seconds(timed, "power", 1.0), 6.0), "Power accelerated a furnace without local wind")
	timed.economy.stations.wind_generator = {}
	_expect(is_equal_approx(SmelterPlan.work_seconds(timed, "power", 1.0), 4.8), "Preview ignored the active batch's progress or specialization")
	_expect(Atomic.write(SMELTING_CHECKPOINT, {"village": village, "body": fixture.body, "campaign": fixture.campaign}, false) == OK, "Smelting checkpoint could not be written")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--smelting-cold"])
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and str(output).contains("MODERN_INDUSTRY_SMELTING_COLD_PASSED"), "Separate-process smelting restart failed: " + str(output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SMELTING_CHECKPOINT))
	panel.free()
	host._state.free()
	host.free()
	if failures.is_empty(): print("MODERN_INDUSTRY_SMELTING_PASSED")
	await _finish()

func _check_ore_reserve(host: ControllerHost, village: Dictionary) -> void:
	var data := village.duplicate(true)
	host.snapshot = data
	var first: Dictionary = data.members[1]
	var second: Dictionary = data.members[0]
	host.selected = [str(first.id), str(second.id)]
	for person: Dictionary in [first, second]:
		person.order = "wait"
		person.profession = "none"
		person.paused_order = ""
		person.position = data.deposits.ore.position.duplicate(true)
	_expect(SmelterPlan.reserve_order(first) == "miner", "Idle worker cannot take a mining job")
	_expect(host.assign_profession("miner") and first.order == "ore" and second.order == "ore", "Miners did not take their regular jobs")
	data.stock.ore = 11
	data.deposits.ore.remaining = 2
	Work.step(data, first, 3.0, 1.0, [])
	Work.step(data, second, 3.0, 1.0, [])
	_expect(first.cargo == "ore" and second.cargo == "" and data.deposits.ore.remaining == 1, "Two miners took the last unit twice")
	data.stock.ore = float(data.stock.ore)
	_expect(SmelterPlan.reserve_status(data, 2).contains("11/12"), "Reloaded stock displayed fractional ore")
	_expect(SmelterPlan.reserve_order(first).is_empty(), "Reserve button would strand cargo")
	first.position = data.anchor.duplicate(true)
	Work.step(data, first, 0.25, 1.0, [])
	Work.step(data, second, 3.0, 1.0, [])
	_expect(data.stock.ore == 12 and second.cargo == "" and SmelterPlan.reserve_order(first) == "none", "Full stock did not stop the shift")
	var idle := data.duplicate(true)
	idle.members[1].order = "wait"
	idle.members[1].paused_order = "ore"
	idle.members[1].position = Industry.target(idle).duplicate(true)
	_expect(Industry.start(idle, first.id).is_empty(), "An idle miner could not take a single batch")
	Work.step(idle, idle.members[1], Industry.WORK_SECONDS, 1.0, [])
	_expect(idle.members[1].order == "wait" and idle.stock.metal == 6, "A paused job restarted without an active shift")
	_expect(Industry.start(data, first.id).is_empty(), "Could not spend the reserved load")
	_expect(data.economy.industry.batch.get("resume_mining", false), "A running shift was not recorded")
	var prior := data.duplicate(true)
	prior.economy.industry.batch.erase("resume_mining")
	prior.members[1].position = Industry.target(prior).duplicate(true)
	Work.step(prior, prior.members[1], Industry.WORK_SECONDS, 1.0, [])
	_expect(prior.members[1].order == "wait" and prior.stock.metal == 6, "Legacy batch unexpectedly started mining")
	var invalid := data.duplicate(true)
	invalid.economy.industry.batch.resume_mining = 1
	_expect(not Industry.validate(invalid).is_empty(), "Non-boolean return order was accepted")
	invalid.economy.industry.batch.resume_mining = true
	invalid.economy.stations.erase("mine")
	_expect(not Industry.validate(invalid).is_empty(), "Return to a missing mine was accepted")
	invalid = data.duplicate(true)
	invalid.members[1].profession = "forester"
	_expect(not Industry.validate(invalid).is_empty(), "Return to a different profession was accepted")
	Work.step(data, second, 3.0, 1.0, [])
	_expect(second.cargo == "ore" and data.stock.ore == 0, "Miner did not resume after the batch was paid for")
	_expect(is_equal_approx(SmelterPlan.work_seconds(data, "mining", 1.0), 12.0), "Mining focus accelerated a furnace")
	data.economy.stations.wind_generator = {}
	_expect(is_equal_approx(SmelterPlan.work_seconds(data, "power", 0.5), 19.2), "Preview lost the worker's reduced speed")
	data.economy.stations.erase("wind_generator")
	first.position = Industry.target(data).duplicate(true)
	Work.step(data, first, Industry.WORK_SECONDS, 1.0, [])
	_expect(first.order == "ore" and first.profession == "miner" and first.workplace_id == "" and data.stock.metal == 6, "The miner forgot the active reserve after smelting a load")
	host.snapshot = village
	host.selected = [str(first.id)]

func _cold_restart() -> void:
	var saved: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(SMELTING_CHECKPOINT))
	var village: Dictionary = saved.village
	var worker: Dictionary = village.members.filter(func(member: Dictionary) -> bool: return str(member.id) == str(village.economy.industry.batch.worker_id))[0]
	var before_stock: Dictionary = village.stock.duplicate(true)
	var effects: Array = []
	Work.step(village, worker, Industry.WORK_SECONDS / 2.0, 1.0, effects)
	Ledger.observe(village, before_stock)
	_expect(village.stock.ore == 0 and village.stock.metal == 6 and village.economy.industry.batch.is_empty() and village.economy.industry.completed_batches == 1, "Restart did not finish exactly one 12-to-6 batch")
	_expect(SmelterPlan.next_step(village, 2).target == "wind_generator", "First metal did not lead to power after restart")
	_expect(village.economy.technology.storage.withdrawals.ore == 12 and village.economy.technology.storage.deliveries.metal == 6, "Storage ledger omitted the smelting boundaries")
	Work.step(village, worker, Industry.WORK_SECONDS, 1.0, effects)
	_expect(village.stock.metal == 6 and village.economy.industry.completed_batches == 1, "Completed batch produced metal twice")
	_expect(Tribe.validate(village, saved.body, saved.campaign).is_empty(), "Restarted smelting state is invalid: " + Tribe.validate(village, saved.body, saved.campaign))
	if failures.is_empty(): print("MODERN_INDUSTRY_SMELTING_COLD_PASSED")
	await _finish()
