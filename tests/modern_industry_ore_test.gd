extends "res://tests/field_plow_test.gd"
## First productive M8 slice: an ordinary village mine and physical ore freight.
const Technology = preload("res://world/tribe/medieval_technology.gd")
const StorageLedger = preload("res://world/tribe/medieval_storage_ledger.gd")
const Text = preload("res://core/localization/ui_text.gd")
const ORE_CHECKPOINT: String = "user://modern-industry-ore.json"

class StateStub extends Node:
	var current_phase: int = 2

class ControllerHost extends "res://world/tribe/tribe_controller.gd":
	var snapshot: Dictionary = {}
	func _ready() -> void: pass
	func is_active() -> bool: return true
	func village() -> Dictionary: return snapshot
	func has_loaded_village() -> bool: return true

class PanelHarness extends "res://ui/tribe/tribe_panel.gd":
	func _ready() -> void: pass

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--ore-cold" in OS.get_cmdline_user_args():
		await _cold_restart()
		return
	var fixture: Dictionary = _ready_fixture()
	var village: Dictionary = fixture.body.tribe
	var worker: Dictionary = village.members[1]
	var host := ControllerHost.new()
	host.snapshot = village
	host._state = StateStub.new()
	_expect(not str(host.call("_construction_problem", "mine", village)).is_empty(), "Mine bypassed its medieval storage prerequisite")
	_expect(not str(host.call("_industry_problem", "ore", village)).is_empty(), "Ore order bypassed its medieval storage prerequisite")
	var panel := PanelHarness.new()
	panel.controller = host
	root.add_child(panel)
	panel.call("_build")
	_expect(panel.get("_buttons").has("mine") and panel.get("_buttons").has("ore") and panel.get("_stock_labels").has("ore"), "Regular village UI omitted mine, ore order or ore stock")

	# The immediately preceding save format gains only empty, inert ore state.
	var legacy: Dictionary = village.duplicate(true)
	legacy.economy.schema = 8
	legacy.stock.erase("ore")
	legacy.stock.erase("metal")
	legacy.economy.erase("industry")
	legacy.economy.erase("energy")
	legacy.deposits.erase("ore")
	legacy.economy.clocks.erase("ore")
	legacy.economy.produced.erase("ore")
	var legacy_before: Dictionary = legacy.duplicate(true)
	_expect(Tribe.validate(legacy, fixture.body, fixture.campaign).is_empty(), "Economy 8 save was rejected before migration")
	_expect(Tribe.Economy.upgrade(legacy), "Economy 8 did not migrate to the ore contract")
	legacy_before.economy.schema = Tribe.Economy.SCHEMA
	legacy_before.stock["ore"] = 0
	legacy_before.stock["metal"] = 0
	Tribe.Economy.Industry.install(legacy_before.economy)
	Tribe.Economy.Energy.install(legacy_before.economy)
	legacy_before.deposits["ore"] = {"id": Tribe.Ids.scoped("resource", legacy.home_group_id, "ore"), "position": legacy.anchor.duplicate(), "remaining": 0}
	legacy_before.economy.clocks["ore"] = 0.0
	legacy_before.economy.produced["ore"] = 0
	_expect(legacy == legacy_before, "Ore migration changed existing stock, jobs or identities")

	# Use the shipped medieval prerequisites and shared material economy.
	for kind: String in {"wood": 12, "stone": 7}:
		_harvest(village, worker, kind, maxi(0, int({"wood": 12, "stone": 7}[kind]) - int(village.stock[kind])))
	_expect(Technology.acquire(village, 2).ok, "Housing prerequisite could not be acquired")
	_expect(Technology.acquire_storage(village, 2, true).ok, "Storage prerequisite could not be acquired")
	_expect(str(host.call("_construction_problem", "mine", village)) != Text.text("M8_MINE_LOCKED"), "Unlocked medieval storage did not admit mine construction")
	_expect(str(host.call("_industry_problem", "ore", village)).is_empty(), "Unlocked ore order still entered construction preflight")
	var storage_legacy: Dictionary = village.duplicate(true)
	storage_legacy.economy.schema = 8
	storage_legacy.stock.erase("ore")
	storage_legacy.stock.erase("metal")
	storage_legacy.economy.erase("industry")
	storage_legacy.economy.erase("energy")
	storage_legacy.deposits.erase("ore")
	storage_legacy.economy.clocks.erase("ore")
	storage_legacy.economy.produced.erase("ore")
	storage_legacy.economy.technology.storage.deliveries.erase("ore")
	storage_legacy.economy.technology.storage.withdrawals.erase("ore")
	storage_legacy.economy.technology.storage.deliveries.erase("metal")
	storage_legacy.economy.technology.storage.withdrawals.erase("metal")
	_expect(Tribe.validate(storage_legacy, fixture.body, fixture.campaign).is_empty(), "Economy 8 storage ledger was rejected before migration")
	_expect(Tribe.Economy.upgrade(storage_legacy), "Economy 8 storage ledger did not migrate")
	_expect(storage_legacy.economy.technology.storage.deliveries.ore == 0 and storage_legacy.economy.technology.storage.withdrawals.ore == 0, "Storage migration invented ore history")
	var secondary: Dictionary = legacy.duplicate(true)
	secondary.id = Tribe.Ids.scoped("settlement", secondary.home_group_id, "secondary")
	secondary.economy.schema = 8
	secondary.stock.erase("ore")
	secondary.stock.erase("metal")
	secondary.economy.erase("industry")
	secondary.economy.erase("energy")
	secondary.deposits.erase("ore")
	secondary.economy.clocks.erase("ore")
	secondary.economy.produced.erase("ore")
	_expect(Tribe.Economy.upgrade(secondary), "Secondary settlement economy did not migrate")
	_expect(secondary.deposits.ore.id == Tribe.Ids.scoped("resource", secondary.id, "ore"), "Secondary settlement ore source used the origin owner")
	var stock_before: Dictionary = village.stock.duplicate(true)
	for kind: String in Tribe.Economy.COSTS.mine: village.stock[kind] -= int(Tribe.Economy.COSTS.mine[kind])
	village.project = Tribe.Economy.station_project(village, "mine", Home.offset_place(village.anchor, Vector3(7, 0, 0)))
	worker.order = "mine"
	_arrived_build(village, worker)
	_expect(village.economy.stations.has("mine") and village.deposits.ore.remaining == 0, "Ordinary mine construction did not create an empty source")
	_expect(village.stock.wood == int(stock_before.wood) - 6 and village.stock.stone == int(stock_before.stone) - 4, "Mine charged the wrong shared materials")

	# Every ore unit is produced at the mine, carried, and delivered at storage.
	for unit in range(12):
		Tribe.Economy.tick(village, Tribe.Economy.INTERVALS.ore)
		worker.order = "ore"
		worker.position = village.deposits.ore.position.duplicate(true)
		Work.step(village, worker, 3.0, 1.0, [])
		_expect(worker.cargo == "ore", "Miner did not pick up produced ore")
		var delivery_before: Dictionary = village.stock.duplicate(true)
		worker.position = village.anchor.duplicate(true)
		Work.step(village, worker, 0.25, 1.0, [])
		StorageLedger.observe(village, delivery_before)
	_expect(village.stock.ore == 12 and village.economy.produced.ore == 12, "Mine did not deliver the first twelve ore units")
	_expect(village.economy.technology.storage.deliveries.ore == 12, "Storage ledger omitted physical ore deliveries")
	_expect(Tribe.validate(village, fixture.body, fixture.campaign).is_empty(), "M8 ore village is invalid: " + Tribe.validate(village, fixture.body, fixture.campaign))

	# Save a partial production clock; a separate process must continue it once.
	Tribe.Economy.tick(village, Tribe.Economy.INTERVALS.ore / 2.0)
	_expect(Atomic.write(ORE_CHECKPOINT, {"village": village, "body": fixture.body, "campaign": fixture.campaign}, false) == OK, "Ore checkpoint could not be written")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--ore-cold"])
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and str(output).contains("MODERN_INDUSTRY_ORE_COLD_PASSED"), "Separate-process ore restart failed: " + str(output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ORE_CHECKPOINT))
	panel.free()
	host._state.free()
	host.free()
	if failures.is_empty(): print("MODERN_INDUSTRY_ORE_PASSED")
	await _finish()

func _cold_restart() -> void:
	var saved: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(ORE_CHECKPOINT))
	var village: Dictionary = saved.get("village", {})
	var before: int = int(village.economy.produced.ore)
	_expect(village.stock.ore == 12 and village.economy.stations.has("mine"), "Restart lost the mine or stored ore")
	_expect(is_equal_approx(float(village.economy.clocks.ore), Tribe.Economy.INTERVALS.ore / 2.0), "Restart changed partial mine work")
	Tribe.Economy.tick(village, Tribe.Economy.INTERVALS.ore / 2.0)
	_expect(village.economy.produced.ore == before + 1 and village.deposits.ore.remaining == 1, "Restart did not continue mine production")
	_expect(Tribe.validate(village, saved.body, saved.campaign).is_empty(), "Restarted ore state is invalid")
	if failures.is_empty(): print("MODERN_INDUSTRY_ORE_COLD_PASSED")
	await _finish()
