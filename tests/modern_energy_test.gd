extends "res://tests/modern_industry_smelting_test.gd"
## M8 energy slice: a paid wind generator meters only actual smelter work.
const Energy = preload("res://world/tribe/modern_energy.gd")
const TribalProgression = preload("res://core/progression/tribal_progression.gd")
const Civilization = preload("res://core/progression/civilization_contract.gd")
const Text = preload("res://core/localization/ui_text.gd")
const ENERGY_CHECKPOINT: String = "user://modern-energy.json"

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--energy-cold" in OS.get_cmdline_user_args():
		await _cold_energy_restart()
		return
	var fixture: Dictionary = _ready_fixture()
	var village: Dictionary = fixture.body.tribe
	var worker: Dictionary = village.members[1]
	var legacy: Dictionary = village.duplicate(true)
	legacy.economy.schema = 10
	legacy.economy.erase("energy")
	var before_upgrade: Dictionary = legacy.duplicate(true)
	_expect(Tribe.validate(legacy, fixture.body, fixture.campaign).is_empty(), "Economy 10 was rejected before energy migration")
	_expect(Tribe.Economy.upgrade(legacy), "Economy 10 did not migrate")
	before_upgrade.economy.schema = Tribe.Economy.SCHEMA
	Energy.install(before_upgrade.economy)
	_expect(legacy == before_upgrade and Energy.progress(legacy).powered_seconds == 0.0, "Energy migration invented a source or work")
	for kind: String in {"wood": 22, "stone": 17}:
		_harvest(village, worker, kind, maxi(0, int({"wood": 22, "stone": 17}[kind]) - int(village.stock[kind])))
	_expect(Technology.acquire(village, 2).ok and Technology.acquire_storage(village, 2, true).ok, "Energy prerequisites could not be acquired")
	for build: String in ["mine", "smelter"]:
		for resource: String in Tribe.Economy.COSTS[build]: village.stock[resource] -= int(Tribe.Economy.COSTS[build][resource])
		village.project = Tribe.Economy.station_project(village, build, Home.offset_place(village.anchor, Vector3(7 if build == "mine" else -7, 0, 0)))
		worker.order = build
		_arrived_build(village, worker)
	village.economy.produced.ore = 48
	village.stock.ore = 48
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Pre-generator smelting did not start")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS + 4.0, 1.0, [])
	_expect(village.stock.metal == 6 and Energy.progress(village).powered_seconds == 0.0, "Unpowered or overflow work changed the energy ledger")
	var paid_before: Dictionary = village.stock.duplicate(true)
	for resource: String in Tribe.Economy.COSTS.wind_generator: village.stock[resource] -= int(Tribe.Economy.COSTS.wind_generator[resource])
	village.project = Tribe.Economy.station_project(village, "wind_generator", Home.offset_place(village.anchor, Vector3(0, 0, 7)))
	worker.order = "wind_generator"
	_arrived_build(village, worker)
	_expect(village.economy.stations.has(Energy.SOURCE) and paid_before.metal - village.stock.metal == 2 and Text.text("TRIBE_PROJECT_WIND_GENERATOR") != "TRIBE_PROJECT_WIND_GENERATOR", "Paid visible wind generator was not completed")
	var accelerated: Dictionary = village.duplicate(true)
	var accelerated_worker: Dictionary = accelerated.members[1]
	_expect(Industry.start(accelerated, str(accelerated_worker.id)).is_empty(), "Accelerated powered batch did not start")
	accelerated_worker.position = accelerated.economy.stations.smelter.position.duplicate(true)
	Work.step(accelerated, accelerated_worker, Industry.WORK_SECONDS, 1.25, [])
	_expect(is_equal_approx(Energy.progress(accelerated).powered_seconds, Industry.WORK_SECONDS / 1.25), "Work-rate bonus shortened the batch without preserving actual powered seconds")
	var second: Dictionary = _ready_fixture().body.tribe
	var second_before: Dictionary = second.duplicate(true)
	_expect(Industry.start(village, str(worker.id)).is_empty(), "First powered batch did not start")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS + 8.0, 1.0, [])
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Second powered batch did not start")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS / 2.0, 1.0, [])
	var power: Dictionary = Energy.progress(village)
	_expect(is_equal_approx(power.powered_seconds, 18.0) and is_equal_approx(power.generated, power.consumed), "Actual powered work was not metered exactly once")
	_expect(second == second_before, "Energy work changed a second settlement")
	_expect(Atomic.write(ENERGY_CHECKPOINT, {"village": village, "body": fixture.body, "campaign": fixture.campaign}, false) == OK, "Energy checkpoint could not be written")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--energy-cold"])
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and str(output).contains("MODERN_ENERGY_COLD_PASSED"), "Separate-process energy restart failed: " + str(output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ENERGY_CHECKPOINT))
	if failures.is_empty(): print("MODERN_ENERGY_PASSED")
	await _finish()

func _cold_energy_restart() -> void:
	var saved: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(ENERGY_CHECKPOINT))
	var village: Dictionary = saved.village
	var worker: Dictionary = village.members.filter(func(member: Dictionary) -> bool: return str(member.id) == str(village.economy.industry.batch.worker_id))[0]
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS / 2.0, 1.0, [])
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Third powered batch did not start after restart")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS, 1.0, [])
	var power: Dictionary = Energy.progress(village)
	_expect(power.met and is_equal_approx(power.powered_seconds, 36.0) and is_equal_approx(power.generated, power.consumed), "Restart did not continue to a balanced 30-second energy proof")
	Work.step(village, worker, Industry.WORK_SECONDS, 1.0, [])
	_expect(Energy.progress(village) == power, "Idle or duplicate completion changed the energy ledger")
	var local: Dictionary = TribalProgression._energy_progress(village)
	_expect(local.met and local.village_id == village.id, "One powered settlement did not close the energy criterion")
	var epoch: Dictionary = Civilization.describe(saved.campaign, str(saved.body.id), 2, 3, {"energy": local}, false)
	var requirement: Dictionary = epoch.requirements.filter(func(row: Dictionary) -> bool: return row.id == "energy")[0]
	_expect(requirement.supported and requirement.met and not epoch.implemented and not epoch.available, "Energy evidence unlocked unsupported M8 requirements")
	var split: Dictionary = village.duplicate(true)
	split.economy.energy.generated = 15.0
	split.economy.energy.consumed = 15.0
	split.economy.energy.powered_seconds = 15.0
	_expect(not TribalProgression._energy_progress(split).met, "Half-powered settlement prematurely met the criterion")
	var future: Dictionary = village.duplicate(true)
	future.economy.energy.schema = Energy.SCHEMA + 1
	_expect(Tribe.Economy.has_unsupported_contract(future.economy) and not Tribe.validate(future, saved.body, saved.campaign).is_empty(), "Future energy schema was accepted")
	_expect(Tribe.validate(village, saved.body, saved.campaign).is_empty(), "Restarted energy state is invalid: " + Tribe.validate(village, saved.body, saved.campaign))
	if failures.is_empty(): print("MODERN_ENERGY_COLD_PASSED")
	await _finish()
