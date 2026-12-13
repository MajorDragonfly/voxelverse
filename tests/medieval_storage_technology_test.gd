extends "res://tests/field_plow_test.gd"
const Technology = preload("res://world/tribe/medieval_technology.gd")
const StorageLedger = preload("res://world/tribe/medieval_storage_ledger.gd")
const TribalProgression = preload("res://core/progression/tribal_progression.gd")
const NeighborRuntime = preload("res://world/tribe/neighbors/neighbor_runtime.gd")
const COLD_FILE: String = "user://medieval-storage-cold.json"

class StateStub extends Node:
	var current_phase: int = 2

class SaveStub extends Node:
	var result: bool
	var calls: int = 0
	func _init(value: bool) -> void: result = value
	func save_now(_path: String = "") -> bool:
		calls += 1
		return result

class PanelStub extends CanvasLayer:
	var refreshes: int = 0
	func refresh() -> void: refreshes += 1

class VisualStub extends Node3D:
	func rebuild(_village: Dictionary) -> void: pass

class StorageHost extends "res://world/tribe/tribe_controller.gd":
	var snapshot: Dictionary = {}
	func is_active() -> bool: return true
	func has_loaded_village() -> bool: return true
	func body() -> Dictionary: return {}
	func village() -> Dictionary: return snapshot
	func medieval_storage_supply_ready() -> bool: return true
	func replace_village(data: Dictionary) -> void:
		snapshot.clear()
		snapshot.merge(data.duplicate(true), true)

class TribePanelHarness extends "res://ui/tribe/tribe_panel.gd":
	func _ready() -> void:
		pass

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--storage-cold" in OS.get_cmdline_user_args():
		await _cold_restart()
		return
	var fixture: Dictionary = _plow_fixture()
	var village: Dictionary = fixture.body.tribe
	var worker: Dictionary = village.members[1]
	_harvest(village, worker, "wood", maxi(0, 6 - int(village.stock.wood)))
	_harvest(village, worker, "stone", maxi(0, 3 - int(village.stock.stone)))
	_expect(Technology.acquire(village, 2).ok, "Storage fixture could not acquire its housing prerequisite")
	var housing_only: Dictionary = village.duplicate(true)
	var untouched: String = Atomic.stringify(housing_only, "")
	_expect(not Technology.acquire_storage(village, 1, true).ok and Atomic.stringify(village, "") == untouched, "Tribal phase changed storage state")
	_expect(not Technology.acquire_storage(village, 2, false).ok and Atomic.stringify(village, "") == untouched, "Storage ignored the sustained-supply prerequisite")

	# The exact schema-7 Housing payload migrates without granting Storage or
	# fabricating historical movements.
	var migration: Dictionary = housing_only.duplicate(true)
	migration.stock.erase("ore")
	migration.stock.erase("metal")
	migration.economy.erase("industry")
	migration.economy.erase("energy")
	migration.deposits.erase("ore")
	migration.economy.clocks.erase("ore")
	migration.economy.produced.erase("ore")
	var migration_stock: Dictionary = migration.stock.duplicate(true)
	migration.economy.schema = 7
	migration.economy.technology.schema = 1
	migration.economy.technology.erase("storage")
	var extended: Dictionary = migration.duplicate(true)
	extended.economy.technology["unknown"] = true
	var extended_before: String = Atomic.stringify(extended, "")
	_expect(not Tribe.Economy.upgrade(extended) and Atomic.stringify(extended, "") == extended_before, "Schema-7 migration replaced unknown technology data")
	var legacy_before: String = Atomic.stringify(migration, "")
	_expect(Tribe.validate(migration, fixture.body, fixture.campaign).is_empty(), "Supported Housing snapshot was rejected before migration: " + Tribe.validate(migration, fixture.body, fixture.campaign))
	_expect(Atomic.stringify(migration, "") == legacy_before, "Pre-migration validation changed the Housing snapshot")
	_expect(Tribe.Economy.upgrade(migration), "Housing economy schema 7 did not migrate")
	_expect(migration.economy.schema == Tribe.Economy.SCHEMA and Technology.unlocked(migration) and not Technology.unlocked(migration, Technology.STORAGE), "Housing migration granted or lost a technology")
	_expect(migration.stock == migration_stock.merged({"ore": 0, "metal": 0}) and migration.economy.technology.storage.is_empty(), "Housing migration changed stock or invented ledger history")
	var second: Dictionary = _plow_fixture().body.tribe
	_expect(Technology.validate(second).is_empty(), "Secondary settlement fixture is invalid")
	worker = migration.members[1]
	_harvest(migration, worker, "food", maxi(0, 1 - int(migration.stock.food)))
	var acquisition_stock: Dictionary = migration.stock.duplicate(true)
	_expect(Technology.acquire_storage(migration, 2, true).ok, "Storage could not be acquired after both prerequisites")
	_expect(Technology.unlocked(migration, Technology.STORAGE) and not Technology.unlocked(second, Technology.STORAGE), "Storage ownership leaked between settlements")
	_expect(migration.stock == acquisition_stock and StorageLedger.totals(migration) == {"deliveries": 0, "withdrawals": 0}, "Storage unlock created goods, cost or history")
	var overflow_before: Dictionary = migration.duplicate(true)
	migration.economy.technology.storage.deliveries.flint = 1000000000
	var overflow_stock: Dictionary = migration.stock.duplicate()
	migration.stock.wood += 1
	migration.stock.flint += 1
	var overflow_ledger: Dictionary = migration.economy.technology.storage.duplicate(true)
	_expect(not StorageLedger.observe(migration, overflow_stock) and migration.economy.technology.storage == overflow_ledger, "Ledger overflow partially changed an earlier resource counter")
	migration.clear()
	migration.merge(overflow_before)
	var acquired: String = Atomic.stringify(migration, "")
	_expect(not Technology.acquire_storage(migration, 2, true).ok and Atomic.stringify(migration, "") == acquired, "Repeated storage acquisition changed the ledger")

	# Starting and cancelling ordinary construction are real warehouse
	# boundaries. Both ledger changes share the controller's save rollback.
	var transaction: Dictionary = migration.duplicate(true)
	transaction.tools = 0
	transaction.garden = 0
	transaction.project = {}
	transaction.erase(Tribe.Field.FIELD)
	transaction.stock.wood = maxi(int(transaction.stock.wood), int(Tribe.Housing.TOOL_COSTS.wood))
	transaction.stock.flint = maxi(int(transaction.stock.flint), int(Tribe.Housing.TOOL_COSTS.flint))
	var host := StorageHost.new()
	host.snapshot = transaction
	host.selected = [str(transaction.members[1].id)]
	host._saves = SaveStub.new(true)
	host.panel = PanelStub.new()
	host._visuals = VisualStub.new()
	var ledger_before: Dictionary = StorageLedger.totals(transaction)
	_expect(host.call("_commit_order", "tool"), "Controller could not start the paid tool construction")
	var paid: int = 0
	for amount: int in Tribe.Housing.TOOL_COSTS.values(): paid += amount
	_expect(StorageLedger.totals(transaction).withdrawals == int(ledger_before.withdrawals) + paid, "Construction payment was omitted from the storage ledger")
	var paid_checkpoint: String = Atomic.stringify(transaction, "")
	host._saves.free()
	host._saves = SaveStub.new(false)
	_expect(not host.control_construction("cancel").ok and Atomic.stringify(transaction, "") == paid_checkpoint, "Failed cancellation save did not restore stock, project and ledger")
	host._saves.free()
	host._saves = SaveStub.new(true)
	_expect(host.control_construction("cancel").ok and transaction.project.is_empty(), "Controller could not cancel the paid construction")
	_expect(StorageLedger.totals(transaction).deliveries == int(ledger_before.deliveries) + paid, "Construction refund was omitted from the storage ledger")
	var recovered: String = Atomic.stringify(transaction, "")
	host._saves.free()
	host._saves = SaveStub.new(false)
	_expect(not host.call("_commit_order", "tool") and Atomic.stringify(transaction, "") == recovered, "Failed construction save did not restore stock, project and ledger")
	_free_storage_host(host)

	# Exercise one real arrived cargo delivery and one regular meal withdrawal.
	worker = migration.members[1]
	worker.position = migration.anchor.duplicate(true)
	worker.order = "wood"
	worker.cargo = "wood"
	worker.stage = "return"
	var before_delivery: Dictionary = Work.snapshot(migration, worker)
	Work.step(migration, worker, 0.25, 1.0, [])
	StorageLedger.observe(migration, before_delivery.stock)
	worker.hunger = 50.0
	var before_meal: Dictionary = Work.snapshot(migration, worker)
	_expect(Work.eat(migration, worker, []), "Regular meal path did not consume stocked food")
	StorageLedger.observe(migration, before_meal.stock)
	_expect(StorageLedger.totals(migration) == {"deliveries": 1, "withdrawals": 1}, "Real delivery and withdrawal were not each recorded once")
	var trade_before: Dictionary = migration.duplicate(true)
	var trade_stock: Dictionary = migration.stock.duplicate(true)
	migration.stock.wood -= 1
	NeighborRuntime.record_trade_withdrawal(migration, trade_stock)
	_expect(migration.economy.technology.storage.withdrawals.wood == 1 and StorageLedger.totals(migration) == {"deliveries": 1, "withdrawals": 2}, "Neighbor trade pickup did not record its real wood withdrawal")
	migration.clear()
	migration.merge(trade_before, true)
	_expect(StorageLedger.totals(migration) == {"deliveries": 1, "withdrawals": 1}, "Failed trade rollback retained a Storage ledger withdrawal")
	var progress := TribalProgression.new()
	progress.data.awards["sustained_supply"] = {"village_id": migration.id}
	_expect(progress.has_milestone("sustained_supply", migration.id) and not progress.has_milestone("sustained_supply", "different-settlement"), "Durable supply prerequisite was not settlement-bound")

	# The public controller command owns persistence and exact rollback.
	var failed_host := StorageHost.new()
	failed_host.snapshot = housing_only.duplicate(true)
	failed_host._state = StateStub.new()
	var failed_writer := SaveStub.new(false)
	failed_host._saves = failed_writer
	failed_host.panel = PanelStub.new()
	failed_host._visuals = VisualStub.new()
	var failed_before: String = Atomic.stringify(failed_host.snapshot, "")
	_expect(not failed_host.acquire_medieval_storage(), "Controller accepted a forced storage save failure")
	_expect(failed_writer.calls == 1 and Atomic.stringify(failed_host.snapshot, "") == failed_before, "Failed storage save did not restore the exact village")
	_free_storage_host(failed_host)

	# Exercise the regular Bauen button signal.
	var ui_host := StorageHost.new()
	ui_host.snapshot = housing_only.duplicate(true)
	ui_host._state = StateStub.new()
	var successful_writer := SaveStub.new(true)
	ui_host._saves = successful_writer
	ui_host._visuals = VisualStub.new()
	var panel := TribePanelHarness.new()
	panel.controller = ui_host
	root.add_child(panel)
	panel.call("_build")
	ui_host.panel = PanelStub.new()
	var button: Button = panel.get("_storage_technology_acquire")
	button.disabled = false
	button.pressed.emit()
	_expect(successful_writer.calls == 1 and Technology.unlocked(ui_host.snapshot, Technology.STORAGE), "Regular Tribe storage button did not execute the transaction")
	panel.free()
	_free_storage_host(ui_host)

	# Future nested ledger versions must be rejected, never downgraded.
	var future: Dictionary = migration.duplicate(true)
	future.economy.technology.storage.schema = StorageLedger.SCHEMA + 1
	_expect(Tribe.Economy.has_unsupported_contract(future.economy) and not Technology.validate(future).is_empty(), "Future storage ledger was accepted")

	var checkpoint: Dictionary = {"village": migration, "totals": StorageLedger.totals(migration)}
	_expect(Atomic.write(COLD_FILE, checkpoint, false) == OK, "Storage cold-restart checkpoint could not be stored")
	var cold_output: Array = []
	var cold_args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--storage-cold"])
	var cold_code: int = OS.execute(OS.get_executable_path(), cold_args, cold_output, true)
	_expect(cold_code == 0 and str(cold_output).contains("MEDIEVAL_STORAGE_COLD_PASSED"), "Separate-process storage restart failed: " + str(cold_output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(COLD_FILE))
	if failures.is_empty(): print("MEDIEVAL_STORAGE_TECHNOLOGY_PASSED")
	await _finish()

func _free_storage_host(host: StorageHost) -> void:
	# These collaborators are assigned directly because this contract exercises
	# the controller without instantiating its production scene. The controller
	# therefore does not own them as children and cannot release them itself.
	for collaborator: Node in [host.panel, host._visuals, host._saves, host._state]:
		if is_instance_valid(collaborator):
			collaborator.free()
	host.free()

func _cold_restart() -> void:
	var checkpoint: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(COLD_FILE))
	var persisted: Dictionary = checkpoint.get("village", {})
	_expect(Technology.unlocked(persisted, Technology.STORAGE), "Cold restart lost the storage receipt")
	var totals: Dictionary = StorageLedger.totals(persisted)
	var expected: Dictionary = checkpoint.get("totals", {})
	_expect(int(totals.deliveries) == int(expected.get("deliveries", -1)) and int(totals.withdrawals) == int(expected.get("withdrawals", -1)), "Cold restart changed the storage counters")
	var before: Dictionary = persisted.stock.duplicate()
	persisted.stock.water += 1
	StorageLedger.observe(persisted, before)
	_expect(StorageLedger.totals(persisted).deliveries == int(expected.deliveries) + 1, "Cold restart did not continue the ledger")
	if failures.is_empty(): print("MEDIEVAL_STORAGE_COLD_PASSED")
	await _finish()
