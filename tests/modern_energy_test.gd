extends "res://tests/modern_industry_smelting_test.gd"
## M8 energy slice: a paid wind generator meters only actual smelter work.
const Energy = preload("res://world/tribe/modern_energy.gd")
const TribalProgression = preload("res://core/progression/tribal_progression.gd")
const Civilization = preload("res://core/progression/civilization_contract.gd")
const Text = preload("res://core/localization/ui_text.gd")
const ENERGY_CHECKPOINT: String = "user://modern-energy.json"

const Ground = preload("res://tests/r32_03_step_fixture.gd")

class OrderHost extends "res://world/tribe/tribe_controller.gd":
	var world_record: Dictionary
	func _ready() -> void: pass
	func is_active() -> bool: return true
	func body() -> Dictionary: return world_record

class BuildPanel extends PanelHarness:
	func refresh() -> void: pass

class SaveProbe extends Node:
	var accept := false
	var calls := 0
	func save_now() -> bool:
		calls += 1
		return accept

class EmptyNeighbor extends Node3D:
	func occupies(_point: Vector3) -> bool: return false

func _build_generator(fixture: Dictionary) -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var terrain := Ground.TerrainFixture.new()
	scene.add_child(terrain)
	var data: Dictionary = fixture.body.tribe
	terrain.surface.body.id = fixture.body.id
	terrain.surface.body.radius = data.anchor.radius
	terrain.origin = Home.Cube.cartesian(data.anchor, data.anchor.radius)
	var adapter := Ground.Adapter.new(terrain)
	scene.set_meta("campaign_surface", adapter)
	var host := OrderHost.new()
	host.world_record = fixture.body
	host.process_mode = Node.PROCESS_MODE_DISABLED
	scene.add_child(host)
	host._state = StateStub.new()
	host.add_child(host._state)
	var saves := SaveProbe.new()
	host._saves = saves
	host.add_child(saves)
	host.neighbors = EmptyNeighbor.new()
	host.add_child(host.neighbors)
	host._visuals = host.Visuals.new()
	host.add_child(host._visuals)
	var panel := BuildPanel.new()
	host.panel = panel
	panel.controller = host
	host.add_child(panel)
	panel._build()
	var worker_id: String = data.members[1].id
	host.selected = [worker_id]
	var actor := Node3D.new()
	scene.add_child(actor)
	host.actors[worker_id] = actor
	host.navigation.home = host
	# A flat, connected building site in the actual spherical adapter.
	var target: Vector3 = Ground.Space.offset(host, Vector3.ZERO, Vector3(0, 0, 8))
	var graph: AStar3D = host.navigation.graph
	graph.add_point(0, Vector3.ZERO)
	graph.add_point(1, target)
	graph.connect_points(0, 1)
	for side in [Vector3(-1,0,-1), Vector3(-1,0,1), Vector3(1,0,-1), Vector3(1,0,1)]:
		var id := graph.get_point_count()
		graph.add_point(id, Ground.Space.offset(host, target, side))
		graph.connect_points(1, id)
	var before := data.duplicate(true)
	panel._buttons[Energy.SOURCE].pressed.emit()
	_expect(host.placement == Energy.SOURCE and saves.calls == 0 and host.village() == before, "Selecting the generator paid before placement")
	host._state.current_phase = 1
	_expect(not host.issue_order(Energy.SOURCE, target) and saves.calls == 0 and host.village() == before, "An early phase placed industrial machinery")
	host._state.current_phase = 2
	_expect(not host.issue_order(Energy.SOURCE, target) and saves.calls == 1 and host.village() == before, "Save failure did not restore the full construction order: " + host.status)
	saves.accept = true
	var accepted := host.issue_order(Energy.SOURCE, target)
	_expect(accepted and saves.calls == 2, "Regular generator placement failed: " + host.status)
	data = host.village()
	if accepted:
		_expect(data.project.kind == Energy.SOURCE and data.project.materials == {"wood": 4, "stone": 4, "metal": 2}, "Generator cost changed")
		for kind: String in data.project.materials:
			_expect(before.stock[kind] - data.stock[kind] == data.project.materials[kind], "Incorrect reservation for " + kind)
		_expect(Tribe.validate(data, fixture.body, fixture.campaign).is_empty(), "Invalid pending generator: " + Tribe.validate(data, fixture.body, fixture.campaign))
		var duplicate := data.duplicate(true)
		duplicate.stock.metal += 1
		_expect(not Tribe.validate(duplicate, fixture.body, fixture.campaign).is_empty(), "Reserved metal remained spendable")
		var cancelled := data.duplicate(true)
		_expect(Tribe.Construction.command(cancelled, "cancel").ok and cancelled.stock == before.stock and cancelled.project.is_empty(), "Cancelled generator did not restore all materials")
		var reserved: Dictionary = data.stock.duplicate()
		_expect(host.issue_order(Energy.SOURCE) and data.stock == reserved, "Resuming a build paid twice")
		var resident: Dictionary = data.members[1]
		var transported_metal := false
		for trip in range(32):
			if data.project.is_empty(): break
			resident.position = Work.target(data, resident).duplicate(true)
			Work.step(data, resident, 15.0, 1.0, [])
			transported_metal = transported_metal or resident.cargo == "metal"
			var issue := Tribe.validate(data, fixture.body, fixture.campaign)
			_expect(issue.is_empty(), "Invalid generator trip %d: %s" % [trip, issue])
		_expect(data.project.is_empty() and transported_metal, "Generator completed without a physical metal trip")
		duplicate = data.duplicate(true)
		duplicate.stock.metal += 1
		_expect(not Tribe.validate(duplicate, fixture.body, fixture.campaign).is_empty(), "Built generator refunded its own metal")
		_expect(not host.issue_order(Energy.SOURCE, target) and data.stock == reserved, "Duplicate generator consumed a second payment")
		_check_motion(host._visuals, panel, data)
	adapter.close()
	scene.free()
	current_scene = null

func _check_motion(visuals: Node3D, panel: BuildPanel, data: Dictionary) -> void:
	var before := data.duplicate(true)
	visuals.rebuild(data)
	var assembly: Node3D = visuals.get_node("VillageIndustry")
	var wheel: MultiMeshInstance3D = assembly.get_node("WindWheel")
	var fire: MultiMeshInstance3D = assembly.get_node("FurnaceGlow")
	_expect(assembly.get_child_count() == 3 and not fire.visible, "Idle industry lost the bounded prop batches")
	visuals.industry_step(0.45, true)
	var angle := wheel.rotation.z
	_expect(fire.visible and not is_zero_approx(angle), "Powered furnace and wheel did not respond")
	visuals.industry_step(0.0, false)
	_expect(wheel.rotation.z == angle and fire.visible, "A paused tick advanced industry animation")
	visuals.rebuild(data)
	_expect(assembly.get_node("WindWheel") == wheel and wheel.rotation.z == angle, "Ordinary refresh reset the wheel")
	visuals.industry_step(1.0, false)
	_expect(not fire.visible, "Furnace stayed alight during idle time")
	panel._refresh_energy(data)
	_expect(panel._buttons[Energy.SOURCE].text.contains("0/30") and panel._buttons[Energy.SOURCE].tooltip_text.contains("\n"), "Generator readout lost the target or energy totals")
	var other: Dictionary = data.duplicate(true)
	other.economy.stations.erase(Energy.SOURCE)
	other.economy.stations.erase(Energy.WORKPLACE)
	visuals.rebuild(other)
	_expect(not visuals.has_node("VillageIndustry"), "Industry leaked into an undeveloped village")
	panel._refresh_energy(other)
	_expect(panel._buttons[Energy.SOURCE].text == Text.text("TRIBE_ORDER_WIND_GENERATOR"), "Placement control kept another village's power readout")
	_expect(data == before, "Readout or animation modified the save state")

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
	var inconsistent: Dictionary = legacy.duplicate(true)
	inconsistent.economy.energy.schema = Energy.SCHEMA + 1
	var untouched: Dictionary = inconsistent.duplicate(true)
	_expect(not Tribe.Economy.upgrade(inconsistent) and inconsistent == untouched, "Older economy replaced a newer energy ledger")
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
	_build_generator(fixture)
	village = fixture.body.tribe
	worker = village.members[1]
	if not failures.is_empty():
		await _finish()
		return
	_expect(village.economy.stations.has(Energy.SOURCE) and paid_before.metal - village.stock.metal == 2 and Text.text("TRIBE_PROJECT_WIND_GENERATOR") != "TRIBE_PROJECT_WIND_GENERATOR", "Paid visible wind generator was not completed")
	var accelerated: Dictionary = village.duplicate(true)
	var accelerated_worker: Dictionary = accelerated.members[1]
	_expect(Industry.start(accelerated, str(accelerated_worker.id)).is_empty(), "Accelerated powered batch did not start")
	accelerated_worker.position = accelerated.economy.stations.smelter.position.duplicate(true)
	Work.step(accelerated, accelerated_worker, Industry.WORK_SECONDS, 1.25, [])
	_expect(is_equal_approx(Energy.progress(accelerated).powered_seconds, Industry.WORK_SECONDS / 1.25), "Work-rate bonus shortened the batch without preserving actual powered seconds")
	var migrated := Settlements.prepare_legacy(fixture.body, fixture.campaign)
	_expect(migrated.ok, "Cannot register generator settlement: " + str(migrated.get("detail", "")))
	if not migrated.ok:
		await _finish()
		return
	var body: Dictionary = migrated.body
	var second_id := _second(body, fixture.campaign)
	village = Settlements.village(body)
	worker = village.members[1]
	var second: Dictionary = Settlements.village(body, second_id)
	var second_before: Dictionary = second.duplicate(true)
	_expect(Industry.start(village, str(worker.id)).is_empty(), "First powered batch did not start")
	worker.position = village.anchor.duplicate(true)
	Work.step(village, worker, 10.0, 1.0, [])
	_expect(Energy.progress(village).powered_seconds == 0.0, "Walking to the smelter earned progress")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, 0.0, 1.0, [])
	Work.step(village, worker, 8.0, 0.0, [])
	_expect(Energy.progress(village).powered_seconds == 0.0, "Paused work earned progress")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS + 8.0, 1.0, [])
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Second powered batch did not start")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS / 2.0, 1.0, [])
	var power: Dictionary = Energy.progress(village)
	_expect(is_equal_approx(power.powered_seconds, 18.0) and is_equal_approx(power.generated, power.consumed), "Actual powered work was not metered exactly once")
	_expect(second == second_before, "Energy work changed a second settlement")
	var validation := Settlements.validate(body, fixture.campaign)
	_expect(validation.is_empty(), "Invalid powered settlement before restart: " + validation)
	_expect(Atomic.write(ENERGY_CHECKPOINT, {"body": body, "campaign": fixture.campaign, "second_id": second_id}, false) == OK, "Energy checkpoint could not be written")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--energy-cold"])
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and str(output).contains("MODERN_ENERGY_COLD_PASSED"), "Separate-process energy restart failed: " + str(output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ENERGY_CHECKPOINT))
	if failures.is_empty(): print("MODERN_ENERGY_PASSED")
	await _finish()

func _cold_energy_restart() -> void:
	var saved: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(ENERGY_CHECKPOINT))
	var village := Settlements.village(saved.body)
	var other := Settlements.village(saved.body, saved.second_id)
	var unchanged := other.duplicate(true)
	_expect(Energy.progress(village).powered_seconds == 18.0, "Loading added, reset or lost powered time")
	var aggregate := TribalProgression.new()
	# Exercise the read-only goal selector with two partial ledgers, then
	# discard the synthetic values before continuing actual work.
	var split_body: Dictionary = saved.body.duplicate(true)
	var split_other := Settlements.village(split_body, saved.second_id)
	split_other.economy.stations[Energy.SOURCE] = {"id": "test_only"}
	for key in ["generated", "consumed", "powered_seconds"]: split_other.economy.energy[key] = 15.0
	var split_result: Dictionary = aggregate.civilization_progress(split_body, saved.campaign).energy
	_expect(not split_result.met and split_result.powered_seconds == 18.0 and split_result.village_id == village.id, "Two settlements pooled their separate powered times")
	var worker: Dictionary = village.members.filter(func(member: Dictionary) -> bool: return str(member.id) == str(village.economy.industry.batch.worker_id))[0]
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS / 2.0, 1.0, [])
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Third powered batch did not start after restart")
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, 5.75, 1.0, [])
	_expect(not aggregate.civilization_progress(saved.body, saved.campaign).energy.met, "Energy goal closed before 30 seconds")
	Work.step(village, worker, 0.25, 1.0, [])
	var on_target: Dictionary = aggregate.civilization_progress(saved.body, saved.campaign).energy
	_expect(on_target.met and on_target.powered_seconds == 30.0 and on_target.generated == on_target.consumed, "30 seconds of metered work did not satisfy the goal")
	Work.step(village, worker, 6.0, 1.0, [])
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
	var problem := Settlements.validate(saved.body, saved.campaign)
	_expect(problem.is_empty(), "Restarted energy state is invalid: " + problem)
	_expect(other == unchanged, "Work or goal selection changed a second settlement")
	var wrong: Dictionary = saved.body.duplicate(true)
	Settlements.village(wrong).economy.energy.consumed += 0.25
	_expect(not Settlements.validate(wrong, saved.campaign).is_empty(), "Unbalanced consumption passed validation")
	var advanced: Dictionary = saved.body.duplicate(true)
	Settlements.village(advanced).economy.energy.schema += 1
	var before := advanced.duplicate(true)
	_expect(Settlements.unsupported(advanced) and not Settlements.prepare_upgrade(advanced, saved.campaign).ok and advanced == before, "Upgrade rewrote a future energy ledger")
	if failures.is_empty(): print("MODERN_ENERGY_COLD_PASSED")
	await _finish()
