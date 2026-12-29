extends "res://tests/field_plow_test.gd"
const Technology = preload("res://world/tribe/medieval_technology.gd")
const Templates = preload("res://civilization/buildings/templates/building_templates.gd")
const Blueprint = preload("res://civilization/buildings/building_blueprint.gd")
const Picker = preload("res://civilization/buildings/templates/building_template_picker.gd")
const SaveParticipants = preload("res://core/persistence/save_participants.gd")
const COLD_FILE: String = "user://medieval-housing-cold.json"
const COLLECTION_FILE: String = "user://medieval-housing-collection-v6.json"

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
	var rebuilds: int = 0
	func rebuild(_village: Dictionary) -> void: rebuilds += 1

class HousingHost extends "res://world/tribe/tribe_controller.gd":
	var snapshot: Dictionary = {}
	func is_active() -> bool: return true
	func has_loaded_village() -> bool: return true
	func village() -> Dictionary: return snapshot
	func replace_village(data: Dictionary) -> void:
		snapshot.clear()
		snapshot.merge(data.duplicate(true), true)

class TribePanelHarness extends "res://ui/tribe/tribe_panel.gd":
	func _ready() -> void:
		pass

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	if "--housing-cold" in OS.get_cmdline_user_args():
		await _cold_restart()
		return
	var fixture: Dictionary = _plow_fixture()
	var village: Dictionary = fixture.body.tribe
	# The productive price is the already shipped hut material contract.
	_expect(Technology.Costs.HUT == Tribe.Housing.COSTS.hut and Technology.Costs.HUT == {"wood": 6, "stone": 3}, "Housing invented a second balance price")
	var migration: Dictionary = village.duplicate(true)
	migration.stock.flint = 2
	var migration_stock: Dictionary = migration.stock.duplicate(true)
	migration.economy.schema = 6
	migration.economy.erase("energy")
	migration.economy.erase("technology")
	_expect(Tribe.Economy.upgrade(migration), "Economy 6 did not migrate")
	_expect(migration.economy.schema == Tribe.Economy.SCHEMA and not Technology.unlocked(migration) and migration.stock == migration_stock, "Migration charged or unlocked housing")
	var malformed_migration: Dictionary = migration.duplicate(true)
	malformed_migration.economy.schema = 6
	malformed_migration.economy.erase("energy")
	malformed_migration.economy.technology.schema = 99
	var malformed_before: Dictionary = malformed_migration.duplicate(true)
	_expect(not Tribe.Economy.upgrade(malformed_migration) and malformed_migration == malformed_before, "Schema migration replaced an unsupported technology contract")
	var paid_legacy: Dictionary = migration.duplicate(true)
	paid_legacy.economy.schema = 6
	paid_legacy.economy.erase("energy")
	paid_legacy.economy.technology.receipts[Technology.HOUSING] = {"schema": 1}
	var paid_legacy_before: Dictionary = paid_legacy.duplicate(true)
	_expect(not Tribe.Economy.upgrade(paid_legacy) and paid_legacy == paid_legacy_before, "Legacy economy accepted a paid housing receipt without the current schema")
	var extended_legacy: Dictionary = migration.duplicate(true)
	extended_legacy.economy.schema = 6
	extended_legacy.economy.erase("energy")
	extended_legacy.economy.technology["unknown"] = true
	var extended_legacy_before: Dictionary = extended_legacy.duplicate(true)
	_expect(not Tribe.Economy.upgrade(extended_legacy) and extended_legacy == extended_legacy_before, "Legacy economy accepted a non-canonical empty technology contract")
	var future: Dictionary = migration.duplicate(true)
	future.economy.schema = Tribe.Economy.SCHEMA + 1
	_expect(Tribe.Economy.has_unsupported_contract(future.economy) and not Tribe.Economy.upgrade(future), "Future technology economy was downgraded")
	_multi_settlement_migration()
	var worker: Dictionary = village.members[1]
	_harvest(village, worker, "wood", maxi(0, 6 - int(village.stock.wood)))
	_harvest(village, worker, "stone", maxi(0, 3 - int(village.stock.stone)))
	_expect(int(village.stock.wood) >= 6 and int(village.stock.stone) >= 3, "Fixture lacks the existing housing materials")
	var before: Dictionary = village.duplicate(true)
	_expect(not Technology.acquire(village, 1).ok and village == before, "Tribal phase acquired medieval housing")
	var acquired: Dictionary = Technology.acquire(village, 2)
	_expect(acquired.ok and Technology.unlocked(village), "Medieval housing was not acquired")
	_expect(village.stock.wood == int(before.stock.wood) - 6 and village.stock.stone == int(before.stock.stone) - 3, "Housing charged the wrong shared materials")
	var village_problem: String = Tribe.validate(village, fixture.body, fixture.campaign)
	_expect(village_problem.is_empty(), "Acquired housing invalidated the village: " + village_problem)
	var paid: Dictionary = village.duplicate(true)
	_expect(not Technology.acquire(village, 2).ok and village == paid, "Repeated acquisition charged twice")
	_expect(Technology.entitlements(village) == [Technology.RESIDENCE], "Housing did not expose exactly the residence template")
	var copy: Dictionary = Templates.create_copy(Technology.RESIDENCE)
	_expect(not copy.is_empty() and copy.metadata.source_template.template_id == Technology.RESIDENCE and copy.design_id != Templates.load_template(Technology.RESIDENCE).design_id, "Residence template did not create an independent editable copy")
	var saved_copy: Dictionary = Templates.save_copy(copy)
	_expect(saved_copy.error == OK and FileAccess.file_exists(saved_copy.path), "Residence template copy was not saved through the design store")
	if saved_copy.error == OK:
		var loaded_copy: Dictionary = Blueprint.load_from_file(saved_copy.path)
		_expect(not loaded_copy.is_empty() and loaded_copy.design_id == copy.design_id and loaded_copy.metadata.source_template.template_id == Technology.RESIDENCE, "Saved residence copy lost identity or entitlement provenance")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(saved_copy.path))
	# The public controller command owns the real write boundary and exact rollback.
	var failed_host := HousingHost.new()
	failed_host.snapshot = before.duplicate(true)
	failed_host._state = StateStub.new()
	var failed_writer := SaveStub.new(false)
	failed_host._saves = failed_writer
	failed_host.panel = PanelStub.new()
	failed_host._visuals = VisualStub.new()
	var failed_before: String = Atomic.stringify(failed_host.snapshot, "")
	_expect(not failed_host.acquire_medieval_housing(), "Controller accepted a forced housing save failure")
	_expect(failed_writer.calls == 1 and Atomic.stringify(failed_host.snapshot, "") == failed_before and not Technology.unlocked(failed_host.snapshot), "Forced controller save failure did not restore exact stock and receipt ledger")
	_free_housing_host(failed_host)
	# Exercise the regular Tribe button signal, not a direct model command.
	var ui_host := HousingHost.new()
	ui_host.snapshot = before.duplicate(true)
	ui_host._state = StateStub.new()
	var successful_writer := SaveStub.new(true)
	ui_host._saves = successful_writer
	ui_host._visuals = VisualStub.new()
	var tribe_panel := TribePanelHarness.new()
	tribe_panel.controller = ui_host
	root.add_child(tribe_panel)
	tribe_panel.call("_build")
	# The production button is wired by TribePanel; the controller's refresh
	# target stays minimal because this contract test does not render a world.
	ui_host.panel = PanelStub.new()
	var acquire_button: Button = tribe_panel.get("_housing_technology_acquire")
	_check_housing_materials(tribe_panel, ui_host, before)
	acquire_button.disabled = false
	acquire_button.pressed.emit()
	_expect(successful_writer.calls == 1 and Technology.unlocked(ui_host.snapshot), "Regular Tribe housing button did not execute the controller transaction")
	_expect(ui_host.snapshot.stock.wood == int(before.stock.wood) - 6 and ui_host.snapshot.stock.stone == int(before.stock.stone) - 3, "Regular Tribe housing button charged the wrong materials")
	_expect(tribe_panel.find_child("OpenMedievalBuildingEditor", true, false) == null and not ui_host.has_method("open_medieval_building_editor"), "Housing reopened the retired editor")
	var checkpoint: Dictionary = {"village": ui_host.snapshot, "wood": ui_host.snapshot.stock.wood, "stone": ui_host.snapshot.stock.stone}
	_expect(Atomic.write(COLD_FILE, checkpoint, false) == OK, "Housing cold-restart checkpoint could not be stored")
	var cold_output: Array = []
	var cold_args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path, "--", "--housing-cold"])
	var cold_code: int = OS.execute(OS.get_executable_path(), cold_args, cold_output, true)
	_expect(cold_code == 0 and str(cold_output).contains("MEDIEVAL_HOUSING_COLD_PASSED"), "Separate-process housing restart failed: " + str(cold_output))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(COLD_FILE))
	tribe_panel.free()
	_free_housing_host(ui_host)
	if failures.is_empty(): print("MEDIEVAL_HOUSING_TECHNOLOGY_PASSED")
	await _finish()

func _check_housing_materials(panel: TribePanelHarness, host: HousingHost, original: Dictionary) -> void:
	var local := original.duplicate(true)
	var member: Dictionary = local.members[0]
	host.selected.assign([member.id])
	local.stock.wood = 5
	local.stock.stone = 1
	var available := Technology.status(local, 2)
	var snapshot := local.duplicate(true)
	panel._refresh_housing_material(local, available)
	_expect(panel._housing_material.visible and not panel._housing_material.disabled and panel._housing_offer.order == "wood", "Missing wood suggestion")
	_expect(local == snapshot and host.village() == original, "Showing a material charged stock or changed an order")
	member.merge({"cargo": "wood", "order": "wood", "stage": "return", "blocked": false}, true)
	panel._refresh_housing_material(local, available)
	_expect(panel._housing_material.disabled, "A final incoming delivery was requested twice")
	member.order = "wait"
	panel._refresh_housing_material(local, available)
	_expect(not panel._housing_material.disabled, "A held delivery covered a shortage")
	local.stock.wood = 6
	panel._refresh_housing_material(local, available)
	_expect(panel._housing_offer.order == "stone" and "2" in panel._housing_material.text, "Wrong second housing material")
	panel._refresh_housing_material(original, Technology.status(original, 2))
	_expect(not panel._housing_material.visible and panel._housing_offer.is_empty() and not Technology.unlocked(original), "Collecting the price spent it automatically")

func _free_housing_host(host: HousingHost) -> void:
	# These collaborators are assigned directly because this contract exercises
	# the controller without instantiating its production scene. The controller
	# therefore does not own them as children and cannot release them itself.
	for collaborator: Node in [host.panel, host._visuals, host._saves, host._state]:
		if is_instance_valid(collaborator):
			collaborator.free()
	host.free()

func _multi_settlement_migration() -> void:
	var fixture: Dictionary = _legacy()
	var campaign: Dictionary = fixture.campaign
	var prepared: Dictionary = Settlements.prepare_legacy(fixture.body, campaign)
	_expect(prepared.ok, "Multi-settlement housing fixture could not migrate to the collection contract")
	if not prepared.ok: return
	var body: Dictionary = prepared.body
	body.erase("tribal_neighbor")
	var secondary: String = _second(body, campaign)
	var secondary_village: Dictionary = Settlements.village(body, secondary)
	for kind: String in Technology.Costs.HUT:
		secondary_village.deposits[kind].remaining -= int(Technology.Costs.HUT[kind])
		secondary_village.stock[kind] += int(Technology.Costs.HUT[kind])
	# Recreate the last released collection payload: every village still owns
	# economy schema 6 and has no medieval technology field.
	for id: String in Settlements.ids(body):
		var old_village: Dictionary = Settlements.village(body, id)
		old_village.economy.erase("technology")
		old_village.economy.schema = 6
		_strip_ore_contract(old_village)
	var old_payloads: Dictionary = {}
	for id: String in Settlements.ids(body): old_payloads[id] = Settlements.village(body, id).duplicate(true)
	var rejected: Dictionary = body.duplicate(true)
	Settlements.village(rejected, secondary).economy["technology"] = {"schema": 99}
	var rejected_before: String = Atomic.stringify(rejected, "")
	_expect(not Settlements.prepare_upgrade(rejected, campaign).ok and Atomic.stringify(rejected, "") == rejected_before, "Failed collection migration partially changed another settlement")
	campaign.bodies[body.id] = body
	_expect(Atomic.write(COLLECTION_FILE, {"campaign": campaign}, false) == OK, "Existing multi-settlement save could not be stored")
	var stored: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(COLLECTION_FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(COLLECTION_FILE))
	_expect(stored.get("campaign") is Dictionary, "Existing multi-settlement save could not be reloaded")
	if not stored.get("campaign") is Dictionary: return
	campaign = stored.campaign
	body = campaign.bodies[body.id]
	old_payloads.clear()
	for id: String in Settlements.ids(body): old_payloads[id] = Settlements.village(body, id).duplicate(true)
	var report: Array[String] = []
	_expect(SaveParticipants.migrate_bodies(campaign, report).is_empty(), "Save participant rejected the supported collection migration")
	body = campaign.bodies[body.id]
	_expect(report.any(func(line: String) -> bool: return line.begins_with("Settlements ->")), "Save migration did not report the multi-settlement economy upgrade")
	for id: String in Settlements.ids(body):
		var migrated: Dictionary = Settlements.village(body, id)
		var normalized: Dictionary = migrated.duplicate(true)
		normalized.economy.erase("technology")
		normalized.economy.schema = old_payloads[id].economy.schema
		_strip_ore_contract(normalized)
		_expect(migrated.economy.schema == Tribe.Economy.SCHEMA and not Technology.unlocked(migrated), "Settlement economy did not receive the locked housing contract: " + id)
		_expect(normalized == old_payloads[id], "Settlement migration changed identities, resources or work state: " + id)
	secondary_village = Settlements.village(body, secondary)
	var stock_before: Dictionary = secondary_village.stock.duplicate(true)
	_expect(Technology.acquire(secondary_village, 2).ok, "Housing could not be acquired in the migrated secondary settlement")
	_expect(secondary_village.stock.wood == int(stock_before.wood) - 6 and secondary_village.stock.stone == int(stock_before.stone) - 3 and Technology.unlocked(secondary_village), "Migrated secondary settlement charged or recorded housing incorrectly")
	_expect(Settlements.validate(body, campaign).is_empty(), "Housing acquisition invalidated the migrated collection: " + Settlements.validate(body, campaign))

func _strip_ore_contract(data: Dictionary) -> void:
	data.stock.erase("ore")
	data.stock.erase("metal")
	data.economy.erase("industry")
	data.economy.erase("energy")
	data.deposits.erase("ore")
	data.economy.clocks.erase("ore")
	data.economy.produced.erase("ore")
	data.economy.stations.erase("mine")
	data.economy.stations.erase("mine:2")
	var storage: Variant = data.economy.get("technology", {}).get("storage")
	if storage is Dictionary and not storage.is_empty():
		storage.deliveries.erase("ore")
		storage.withdrawals.erase("ore")

func _cold_restart() -> void:
	var checkpoint: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(COLD_FILE))
	var persisted: Dictionary = checkpoint.get("village", {})
	_expect(not persisted.is_empty() and Technology.unlocked(persisted), "Cold restart lost the productive housing receipt")
	_expect(persisted.get("stock", {}).get("wood") == checkpoint.get("wood") and persisted.get("stock", {}).get("stone") == checkpoint.get("stone"), "Cold restart changed paid housing stock")
	_expect(Technology.entitlements(persisted) == [Technology.RESIDENCE], "Cold restart lost the residence entitlement")
	var entries: Array[Dictionary] = Picker.filter_entries(Templates.list_templates(), true, Technology.entitlements(persisted))
	_expect(entries.size() == 1 and entries[0].id == Technology.RESIDENCE, "Cold editor picker did not expose only the entitled residence")
	if failures.is_empty(): print("MEDIEVAL_HOUSING_COLD_PASSED")
	await _finish()
