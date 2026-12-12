extends "res://tests/modern_industry_smelting_test.gd"
## M8 tool slice: one actual smelting batch pays one persistent metal tool.
const EquipmentRuntime = preload("res://world/tribe/resident_equipment_runtime.gd")
const Text = preload("res://core/localization/ui_text.gd")
const METAL_TOOL_CHECKPOINT: String = "user://modern-industry-metal-tool.json"

class DomesticationStub extends Node:
	func current_registry() -> Dictionary: return {"animals": {}}

class PanelStub extends CanvasLayer:
	func refresh() -> void: pass

class EquipmentControllerHost extends ControllerHost:
	func _save_economy(before: Dictionary) -> bool:
		if fail_writes:
			snapshot = before
			return false
		return Ledger.observe(snapshot, before.stock)

func _equipment_request(data: Dictionary, resident: Dictionary, action: String, extra: Dictionary = {}) -> Dictionary:
	return {"village_id": data.id, "resident_id": resident.id, "action": action}.merged(extra)

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--metal-tool-cold" in OS.get_cmdline_user_args():
		await _cold_tool_restart()
		return
	var fixture: Dictionary = _ready_fixture()
	var village: Dictionary = fixture.body.tribe
	var worker: Dictionary = village.members[1]
	for kind: String in {"wood": 18, "stone": 13}:
		_harvest(village, worker, kind, maxi(0, int({"wood": 18, "stone": 13}[kind]) - int(village.stock[kind])))
	_expect(Technology.acquire(village, 2).ok and Technology.acquire_storage(village, 2, true).ok, "M8 tool prerequisites could not be acquired")
	for build: String in ["mine", "smelter"]:
		for resource: String in Tribe.Economy.COSTS[build]: village.stock[resource] -= int(Tribe.Economy.COSTS[build][resource])
		village.project = Tribe.Economy.station_project(village, build, Home.offset_place(village.anchor, Vector3(7 if build == "mine" else -7, 0, 0)))
		worker.order = build
		_arrived_build(village, worker)
	village.economy.produced.ore = 12
	village.stock.ore = 12
	var before_stock: Dictionary = village.stock.duplicate(true)
	_expect(Industry.start(village, str(worker.id)).is_empty(), "Actual stored ore did not start the tool's smelting batch")
	_expect(Ledger.observe(village, before_stock), "Storage ledger omitted the tool batch ore withdrawal")
	before_stock = village.stock.duplicate(true)
	worker.position = village.economy.stations.smelter.position.duplicate(true)
	Work.step(village, worker, Industry.WORK_SECONDS, 1.0, [])
	_expect(Ledger.observe(village, before_stock) and village.stock.metal == 6 and Industry.metal_produced(village) == 6, "One actual batch did not deliver exactly six tool metal")
	_expect(Equipment.KINDS.get("metal_tool") == "tool" and Equipment.recipe("metal_tool").inputs == {"metal": 6} and Text.text("EQUIPMENT_KIND_METAL_TOOL") != "EQUIPMENT_KIND_METAL_TOOL", "Regular equipment UI sources omitted the translated metal recipe")
	worker.position = village.anchor.duplicate(true)
	var capacity: Dictionary = village.duplicate(true)
	capacity.economy.industry.completed_batches = 8
	capacity.economy.industry.next_batch = 9
	capacity.stock.metal = 48
	capacity.stock.ore = 12
	var capacity_worker: Dictionary = capacity.members[1]
	_expect(Equipment.command(capacity, _equipment_request(capacity, capacity_worker, "craft", {"kind": "metal_tool"})).ok and capacity.stock.metal == 42, "Capacity fixture could not reserve refundable metal")
	_expect(not Industry.start_problem(capacity, str(capacity.members[2].id)).is_empty(), "Smelting ignored metal reserved by a refundable tool job")
	capacity.stock.metal = 36
	capacity.members[2].cargo = "metal"
	_expect(not Industry.start_problem(capacity, str(capacity.members[2].id)).is_empty(), "Smelting ignored metal carried outside the warehouse")

	var second: Dictionary = _ready_fixture().body.tribe
	var second_before: Dictionary = second.duplicate(true)
	var host := EquipmentControllerHost.new()
	host.snapshot = village
	host.body_snapshot = fixture.body
	host.selected = [str(worker.id)]
	host._state = StateStub.new()
	host.domestication = DomesticationStub.new()
	host.panel = PanelStub.new()
	host.fail_writes = true
	var failed_before: String = Atomic.stringify(village, "")
	var failed: Dictionary = EquipmentRuntime.command(host, _equipment_request(village, worker, "craft", {"kind": "metal_tool"}))
	_expect(not failed.ok and Atomic.stringify(host.snapshot, "") == failed_before and second == second_before, "Failed save changed metal, work ownership, ledger or the second settlement")
	village = host.snapshot
	worker = village.members[1]
	fixture.body.tribe = village
	host.body_snapshot = fixture.body
	host.fail_writes = false
	var ledger_before: int = int(village.economy.technology.storage.withdrawals.metal)
	var item_count_before: int = Equipment.items(village).size()
	var started: Dictionary = EquipmentRuntime.command(host, _equipment_request(village, worker, "craft", {"kind": "metal_tool"}))
	_expect(started.ok and village.stock.metal == 0 and Equipment.items(village).size() == item_count_before and int(village.economy.technology.storage.withdrawals.metal) == ledger_before + 6, "Regular bench start did not reserve six metal exactly once")
	worker.position = village.anchor.duplicate(true)
	Work.step(village, worker, Equipment.WORK_SECONDS / 2.0, 1.0, [])
	_expect(is_equal_approx(float(Equipment.job(village).progress), Equipment.WORK_SECONDS / 2.0), "Metal tool did not retain partial bench progress")
	_expect(Atomic.write(METAL_TOOL_CHECKPOINT, {"village": village, "body": fixture.body, "campaign": fixture.campaign, "second": second, "second_before": second_before}, false) == OK, "Metal tool checkpoint could not be written")
	var output: Array = []
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--metal-tool-cold"])
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	_expect(code == 0 and str(output).contains("MODERN_INDUSTRY_METAL_TOOL_COLD_PASSED"), "Separate-process metal tool restart failed: " + str(output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(METAL_TOOL_CHECKPOINT))
	host._state.free()
	host.domestication.free()
	host.panel.free()
	host.free()
	if failures.is_empty(): print("MODERN_INDUSTRY_METAL_TOOL_PASSED")
	await _finish()

func _cold_tool_restart() -> void:
	var saved: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(METAL_TOOL_CHECKPOINT))
	var village: Dictionary = saved.village
	var worker: Dictionary = Equipment.member(village, str(Equipment.job(village).resident_id))
	var item_count_before: int = Equipment.items(village).size()
	_expect(village.stock.metal == 0 and is_equal_approx(float(Equipment.job(village).progress), Equipment.WORK_SECONDS / 2.0), "Cold load advanced or lost the partial metal tool")
	Work.step(village, worker, Equipment.WORK_SECONDS / 2.0, 1.0, [])
	_expect(Equipment.items(village).size() == item_count_before + 1 and Equipment.job(village).is_empty(), "Cold continuation did not create exactly one tool")
	var item_id: String = ""
	for identity: String in Equipment.items(village):
		if Equipment.items(village)[identity].kind == "metal_tool": item_id = identity
	_expect(Equipment.command(village, _equipment_request(village, worker, "equip", {"slot": "tool", "item_id": item_id})).ok and Equipment.owned(village, str(worker.id), "tool").kind == "metal_tool", "Completed metal tool was not visibly equippable")
	var baseline: Dictionary = village.duplicate(true)
	Equipment.items(baseline)[item_id].owner_id = ""
	for data: Dictionary in [baseline, village]:
		var resident: Dictionary = Equipment.member(data, str(worker.id))
		Tribe.Economy.tick(data, Tribe.Economy.INTERVALS.ore)
		resident.order = "ore"
		resident.work = 0.0
		resident.position = data.deposits.ore.position.duplicate(true)
		Work.step(data, resident, 1.0, 1.0, [])
	_expect(is_equal_approx(float(baseline.members[1].work), 1.0) and is_equal_approx(float(village.members[1].work), 1.25), "Equipped metal tool did not apply exactly the bounded 25% real resource-work effect")
	var restored: Dictionary = Atomic.parse_dictionary(Atomic.stringify(village, ""))
	_expect(Equipment.owned(restored, str(worker.id), "tool").get("kind") == "metal_tool" and Equipment.work_rate(restored, str(worker.id), "ore") == 1.25, "Equipped metal tool did not survive save and restart")
	_expect(saved.second == saved.second_before, "Metal tool work changed the second settlement")
	_expect(Tribe.validate(village, saved.body, saved.campaign).is_empty(), "Saved metal tool state is invalid: " + Tribe.validate(village, saved.body, saved.campaign))
	var future: Dictionary = village.duplicate(true)
	future.resident_equipment.items[item_id].recipe_revision = 2
	_expect(Equipment.unsupported(future) and not Equipment.validate(future).is_empty(), "Future metal recipe revision was accepted")
	if failures.is_empty(): print("MODERN_INDUSTRY_METAL_TOOL_COLD_PASSED")
	await _finish()
