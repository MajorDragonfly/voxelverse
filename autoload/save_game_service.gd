extends Node
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")

signal game_saved(path: String)
signal game_loaded(path: String)
signal save_failed(message: String)
signal save_started(path: String)
signal slots_changed

const Participants = preload("res://core/persistence/save_participants.gd")
const Registry = preload("res://core/campaign/body_registry.gd")
const SAVE_SCHEMA: int = Registry.SAVE_SCHEMA
const Surface = preload("res://core/campaign/surface_context.gd")
const Migration = preload("res://core/campaign/spherical_migration.gd")
const GameModel = preload("res://autoload/game_state.gd")
const PlayerBlueprint = preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const Animals = preload("res://world/domestication/campaign_animal_state.gd")
const Atomic = preload("res://core/persistence/atomic_json.gd")
const Designs = preload("res://core/persistence/design_store.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Campaign = preload("res://core/campaign/campaign_state.gd")
const SpaceCatalog = preload("res://core/campaign/space_catalog_contract.gd")
const GameEvent = preload("res://core/campaign/game_event.gd")
const Modern = preload("res://world/tribe/modern_phase_handoff.gd")
const PhaseHandoff = preload("res://core/campaign/phase_handoff.gd")
const DEFAULT_SAVE_PATH: String = "user://voxelverse_save.json"
const SLOT_DIRECTORY: String = "user://saves"
const Access = preload("res://core/persistence/userdata_access.gd")
var _userdata_lease: RefCounted
const SlotScan = preload("res://core/persistence/slot_scan.gd")
const History = preload("res://core/persistence/slot_history.gd")

@export_range(5.0, 300.0, 5.0) var autosave_interval: float = 45.0
@export var autosave_enabled: bool = true

var save_path: String = DEFAULT_SAVE_PATH
var _autosave_timer: float = 0.0
var _pending_player_state: Dictionary = {}
var _pending_region_state: Dictionary = {}
var _last_player_state: Dictionary = {}
var _regions_by_body: Dictionary = {}
var _loaded_once: bool = false
var _design_snapshot_active: bool = false
var _design_files: Dictionary = {}
var _write_blocked: bool = false
var last_migration_report: Array[String] = []
var last_error: String = ""
var _body_transfer: Dictionary = {}
const Settlements = preload("res://world/tribe/settlement_collection.gd")
const VillageSimulation = preload("res://world/tribe/village_simulation.gd")
var _saving: bool = false
var _transition_busy: bool = false
var session_managed: bool = false
var session_active: bool = false
var slot_name: String = ""
var _slot_preview: Dictionary = {}
var _slot_origin: Dictionary = {}
var _save_reason: String = "manual"
var last_saved_unix_time: int = 0
## Receipts are published only after the actual commit, never persisted.
var last_save_metrics: Dictionary = {}
var last_autosave_metrics: Dictionary = {}
signal background_save_finished(ok: bool)
var _autosave_thread: Thread
var _collecting_regions := false
var _region_batches: Array[Dictionary] = []
var _region_hosts: Array[Dictionary] = []
var _design_revision := 0
var _foreground_us: int = 0
const RegionStorage = preload("res://world/surface/campaign_region_storage.gd")
var guidance := preload("res://core/onboarding_progress.gd").new()


func _ready() -> void:
	_userdata_lease = Access.acquire()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_autosave_timer = autosave_interval
	call_deferred("load_if_present")


func _exit_tree() -> void:
	_finish_autosave()
	if _userdata_lease != null:
		_userdata_lease.release()
		_userdata_lease = null


func _process(delta: float) -> void:
	if _autosave_thread != null and not _autosave_thread.is_alive():
		_finish_autosave()
	if session_managed and not session_active:
		return
	_apply_pending_runtime_state()
	if not autosave_enabled or (session_managed and get_tree().paused):
		return
	if session_managed:
		var flow: Node = get_node_or_null("/root/SessionFlow")
		# Returning from the lab restores its previous autosave preference before
		# terrain is ready. Preserve the checkpoint until arrival resets the timer.
		if flow != null and flow.loading:
			return
	_autosave_timer -= delta
	if _autosave_timer > 0.0 or _autosave_thread != null or _saving or _transition_busy:
		return
	_autosave_timer = autosave_interval
	_save_reason = "automatic"
	if session_managed and session_active:
		request_background_save()
	elif not session_managed:
		save_now()
	_save_reason = "manual"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not session_managed:
		save_now()


func load_if_present() -> bool:
	if session_managed:
		return false
	if _loaded_once:
		return false
	_loaded_once = true
	if not FileAccess.file_exists(save_path) and not FileAccess.file_exists(save_path + ".bak"):
		return false
	return load_now()


func _acquire_userdata() -> bool:
	if _userdata_lease == null: _userdata_lease = Access.acquire()
	if _userdata_lease == null:
		_report_failure("User data is in use by an archive tool. Close it and retry saving.")
		return false
	return true


# Transactional commands must still return the actual durable result. A load,
# manual save, slot change or shutdown joins the previous writer first.
func save_now(custom_path: String = "") -> bool:
	if _saving: return false
	_finish_autosave()
	if not _acquire_userdata(): return false
	_saving = true
	var result := _save_snapshot(custom_path)
	_saving = false
	return result


func background_save_pending() -> bool:
	return _autosave_thread != null


# Unlike save_now, this only accepts a request. Callers need the completion
# signal before they can acknowledge it. Synchronous commands stay ordered.
func request_background_save() -> bool:
	if _saving or background_save_pending() or _transition_busy or not session_active or not _acquire_userdata(): return false
	_saving = true
	var accepted := _save_snapshot("", true)
	_saving = false
	return accepted


func stage_population_checkpoint(storage: RefCounted, body: Dictionary) -> bool:
	if not _collecting_regions: return false
	var batch: Dictionary = storage.detached_checkpoint()
	if batch.is_empty(): return false # Legacy ownership moves stay synchronous.
	batch.body_id = body.id
	_region_batches.append(batch)
	_region_hosts.append({"storage": storage, "body": body, "root": batch.manifest.root})
	return true


func _save_snapshot(custom_path: String = "", background: bool = false) -> bool:
	var start := Time.get_ticks_usec()
	last_save_metrics = {"ok": false}
	if session_managed and not session_active: return false
	if _write_blocked:
		_report_failure("Saving is blocked after an unreadable or newer save. Load a compatible save first.")
		return false
	var target_path: String = save_path if custom_path.is_empty() else custom_path
	_collecting_regions = background
	_region_batches = []
	_region_hosts = []
	save_started.emit(target_path)
	_collecting_regions = false
	if _write_blocked:
		_region_batches.clear()
		_region_hosts.clear()
		_report_failure("Die Regionssicherung ist fehlgeschlagen. Der bisherige Spielstand bleibt erhalten.")
		return false
	_capture_current_region_state()
	var captured := Time.get_ticks_usec()
	var files: Dictionary = Designs.capture()
	_upgrade_design_ids(files)
	_update_design_references(files)
	var snapshot: Dictionary = Participants.snapshot(self, files)
	if not snapshot.ok:
		_region_batches.clear()
		_region_hosts.clear()
		_report_failure(snapshot.error)
		return false
	var save_data: Dictionary = snapshot.data
	_annotate_world_state(save_data)
	# No Nodes, live caches or mutable participant references cross this boundary.
	var job := {"path": target_path, "data": save_data, "batches": _region_batches,
		"reason": _save_reason, "start": start, "revision": _design_revision,
		"metrics": {"capture_ms": (captured - start) / 1000.0,
			"snapshot_ms": (Time.get_ticks_usec() - captured) / 1000.0}}
	_region_batches = []
	if background:
		var worker := Thread.new()
		if worker.start(_commit_snapshot.bind(job)) == OK:
			_autosave_thread = worker
			_foreground_us = Time.get_ticks_usec() - start
			return true # Scheduled only. No success signal until joined.
	return _publish_save(_commit_snapshot(job))


func _finish_autosave() -> void:
	if _autosave_thread == null: return
	_saving = true
	var started := Time.get_ticks_usec()
	var receipt: Variant = _autosave_thread.wait_to_finish()
	_autosave_thread = null
	if receipt is Dictionary and receipt.has("ok"):
		_publish_save(receipt)
		last_save_metrics["main_thread_ms"] = (_foreground_us + Time.get_ticks_usec() - started) / 1000.0
		last_autosave_metrics = last_save_metrics.duplicate()
	else:
		_region_hosts.clear()
		last_save_metrics = {"ok": false}
		_report_failure("Automatisches Speichern fehlgeschlagen.")
	_saving = false
	background_save_finished.emit(bool(last_save_metrics.get("ok", false)))


static func _stage(metrics: Dictionary, key: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	metrics[key + "_ms"] = (now - since) / 1000.0
	return now


static func _rejected(job: Dictionary, message: String, blocked: bool = false) -> Dictionary:
	job.ok = false
	job.message = message
	job.blocked = blocked
	return job


# Same immutable payload and validation/rotation path for both save modes.
# Detached stores publish only content-addressed blobs; the slot is written last.
static func _commit_snapshot(job: Dictionary) -> Dictionary:
	var stage := Time.get_ticks_usec()
	var metrics: Dictionary = job.metrics
	var save_data: Dictionary = job.data
	var target_path: String = job.path
	for batch in job.batches:
		var region := RegionStorage.new()
		var result := region.write_detached(batch)
		var body: Dictionary = Registry.by_id(save_data.game_state.campaign, batch.body_id)
		if result.is_empty() or body.is_empty() or not body.has("surface_population"):
			return _rejected(job, "Die Regionssicherung ist fehlgeschlagen. " + region.store.last_error, true)
		body.surface_population.storage = result
		batch.result = result
	stage = _stage(metrics, "regions", stage)
	var serialized: String = Atomic.stringify(save_data)
	var readback: Dictionary = Atomic.parse_dictionary(serialized)
	stage = _stage(metrics, "serialize", stage)
	var readback_problem: String = _validate_save(readback)
	if not readback_problem.is_empty():
		return _rejected(job, "Serialized save failed validation; previous snapshot retained: " + readback_problem)
	stage = _stage(metrics, "validate_serialized", stage)
	var previous: Dictionary = _read_save(target_path)
	if _has_unsupported_contract(previous):
		return _rejected(job, "Der vorhandene Spielstand benötigt eine neuere Version und bleibt unverändert.", true)
	var keep_previous: bool = _validate_save(previous).is_empty()
	stage = _stage(metrics, "previous", stage)
	if keep_previous and is_slot_path(target_path):
		if History.capture(target_path, previous, job.reason) != OK:
			return _rejected(job, "Sicherungshistorie konnte nicht geschrieben werden. Der bisherige Spielstand bleibt erhalten.")
	stage = _stage(metrics, "history", stage)
	if keep_previous and int(previous.get("schema", 0)) < SAVE_SCHEMA:
		if Atomic.write_serialized(target_path + ".bak", serialized, false) != OK:
			return _rejected(job, "Could not commit complete migration recovery snapshot.")
		keep_previous = false
	var error: Error = Atomic.write_serialized(target_path, serialized, keep_previous)
	if error != OK:
		return _rejected(job, "Could not commit save: %s (%s)" % [target_path, error_string(error)])
	if is_slot_path(target_path): History.trim(target_path)
	_stage(metrics, "write", stage)
	job.ok = true
	return job


func _publish_save(job: Dictionary) -> bool:
	var started := Time.get_ticks_usec()
	last_save_metrics = job.metrics
	last_save_metrics.ok = job.ok
	if job.ok:
		for i in _region_hosts.size():
			var host: Dictionary = _region_hosts[i]
			host.storage.accept_detached(job.batches[i], host.root, host.body)
		if _design_revision == job.revision:
			_design_files = job.data.design_files
			_design_snapshot_active = true
		last_error = ""
		last_saved_unix_time = int(job.data.saved_unix_time)
		game_saved.emit(job.path)
	else:
		if job.blocked: _write_blocked = true
		_report_failure(job.message)
	_region_hosts.clear()
	_stage(last_save_metrics, "notify", started)
	_stage(last_save_metrics, "total", job.start)
	return job.ok


func load_now(custom_path: String = "") -> bool:
	_finish_autosave()
	if not _acquire_userdata(): return false
	if _transition_busy or _saving:
		return false
	var registration_problem: String = Participants.registration_problem(self)
	if not registration_problem.is_empty():
		_write_blocked = true
		_report_failure(registration_problem)
		return false
	var target_path: String = save_path if custom_path.is_empty() else custom_path
	var source_path: String = target_path
	var data: Dictionary = _read_save(source_path)
	if _ambiguous_bodies(data):
		_write_blocked = true
		_report_failure("Mehrdeutige Körperidentitäten. Quelle und Sicherung bleiben unverändert; bitte eine eindeutige ältere Version auswählen.")
		return false
	# Never silently downgrade a valid future schema to an old backup.
	if _has_unsupported_contract(data):
		_write_blocked = true
		_report_failure("Unsupported save, campaign, progression or generator version.")
		return false
	var primary_problem: String = _validate_save(data)
	if not primary_problem.is_empty():
		source_path = target_path + ".bak"
		data = _read_save(source_path)
		if _has_unsupported_contract(data):
			_write_blocked = true
			_report_failure("Unsupported backup contract; saving remains blocked.")
			return false
	if not _validate_save(data).is_empty():
		_write_blocked = true
		_report_failure("No valid campaign snapshot or backup: " + target_path + " · Primary: " + primary_problem + " · Backup: " + _validate_save(data))
		return false
	last_migration_report.clear()
	var schema: int = int(data["schema"])
	if schema < SAVE_SCHEMA:
		# Schema 3 already owns campaign identity and the authoritative editor bytes.
		var files: Dictionary = _capture_disk_designs() if schema < 3 else _dict(data["design_files"])
		if not _backup_migration(target_path, source_path, schema, files):
			return false
		if schema < 3:
			var model := Campaign.new()
			model.reset(Ids.scoped("campaign", "legacy-save", FileAccess.get_file_as_string(source_path)))
			var system_seed: int = int(data.game_state.get("system_seed", data.game_state.world_seed))
			var active: Dictionary = model.ensure_body(int(data.game_state.world_seed), system_seed)
			# These records are evidence of old visits, not a read-time allocation.
			for seed_key in data.get("regions_by_world", {}): model.ensure_body(int(seed_key), system_seed)
			for section in ["discovered_species", "discovered_regions"]:
				for entry: Dictionary in data.progression.get(section, {}).values():
					model.ensure_body(int(entry.get("world_seed", data.game_state.world_seed)), system_seed)
			# Pre-campaign saves have no historical origin evidence either.
			model.data.erase(Registry.Climate.POLICY)
			Registry.Climate.migrate(model.data)
			data["game_state"]["campaign"] = model.export_state()
			data.game_state.body_id = active.id
			data.game_state.system_id = active.system_id
			_upgrade_design_ids(files)
			data["design_files"] = files
		else:
			last_migration_report.assign(data.get("migration_report", []))
		last_migration_report.append("Schema %d -> %d; campaign, location, designs, behavior and encounters retained; surface mode unchanged." % [schema, SAVE_SCHEMA])
	else:
		last_migration_report.assign(data.get("migration_report", []))
	if schema < SAVE_SCHEMA:
		var converted: Dictionary = Registry.upgrade_save(data)
		if not converted.ok:
			_write_blocked = true
			_report_failure(converted.error)
			return false
		data = converted.data
		last_migration_report.append("Körperregister -> 3; IDs und Bestände erhalten, Regionen nach Körper-ID zugeordnet.")
	if source_path != target_path:
		last_migration_report.append("Recovered the previous complete snapshot from .bak.")
	var body_migration_problem: String = Participants.migrate_bodies(data.game_state.campaign, last_migration_report)
	if not body_migration_problem.is_empty():
		_write_blocked = true
		_report_failure(body_migration_problem)
		return false
	_design_snapshot_active = true
	_write_blocked = false
	Participants.restore(self, data)
	_pending_region_state = _get_saved_region_state_for_current_world()
	_update_design_references(_design_files)
	_apply_pending_runtime_state()
	if not resume_phase_transition(target_path):
		return false
	game_loaded.emit(target_path)
	last_error = ""
	return true


## Listing is read-only: validation and backup inspection never import a world.
func begin_slot_scan() -> RefCounted:
	return SlotScan.new(self)

func begin_history_scan(path: String) -> RefCounted:
	return SlotScan.new(self, path, true)

## Synchronous adapter for existing callers and tools. Interactive browsers
## advance the same job across frames and cancel it on leaving the view.
func list_slots() -> Array[Dictionary]:
	var scan := begin_slot_scan()
	while scan.pending: scan.advance()
	return scan.result


func inspect_slot(path: String) -> Dictionary:
	var data: Dictionary = _read_save(path)
	var recovered: bool = false
	var newer: bool = _has_unsupported_contract(data)
	if not newer and not _ambiguous_bodies(data) and not _validate_save(data).is_empty():
		var backup: Dictionary = _read_save(path + ".bak")
		newer = _has_unsupported_contract(backup)
		if not newer and _validate_save(backup).is_empty():
			data = backup
			recovered = true
	var valid: bool = not newer and _validate_save(data).is_empty()
	return _slot_summary(path, data, valid, recovered, newer)


func _slot_summary(path: String, data: Dictionary, valid: bool, recovered: bool = false, newer: bool = false) -> Dictionary:
	var state: Dictionary = _dict(data.get("game_state", {}))
	var campaign: Dictionary = _dict(state.get("campaign", {}))
	var title: String = str(data.get("slot_name", "")).strip_edges()
	if title.is_empty():
		title = "Bisheriges Abenteuer" if path == DEFAULT_SAVE_PATH else path.get_file().trim_suffix(".json")
	return {"path": path, "name": title, "valid": valid, "recovered": recovered,
		"saved_time": int(data.get("saved_unix_time", 0)), "seed": int(state.get("world_seed", 0)),
		"phase": int(state.get("phase", 0)), "seconds": float(campaign.get("elapsed_seconds", 0.0)),
		"planet_index": int(state.get("planet_index", 0)), "preview": _dict(data.get("slot_preview", {})),
		"history_count": History.paths(path).size(), "schema": int(data.get("schema", 0)),
		"surface_mode": Registry.active(state).get("surface_mode", Surface.LEGACY),
		"has_migration_archive": not _dict(campaign.get("surface_migration", {})).is_empty(),
		"problem": "Benötigt eine neuere Spielversion." if newer else ("Spielstand und Sicherung nicht lesbar." if not valid else "")}


static func is_slot_path(path: String) -> bool:
	return path == DEFAULT_SAVE_PATH or (path.get_base_dir() == SLOT_DIRECTORY and path.get_file().begins_with("slot_") and path.get_file().ends_with(".json") and path == SLOT_DIRECTORY.path_join(path.get_file()))


func _read_compatible_slot(path: String) -> Dictionary:
	if not is_slot_path(path):
		return {}
	var current := _read_save(path)
	if _has_unsupported_contract(current):
		return {}
	if _validate_save(current).is_empty():
		return current
	var backup := _read_save(path + ".bak")
	return backup if not _has_unsupported_contract(backup) and _validate_save(backup).is_empty() else {}


func _can_manage_slots() -> bool:
	_finish_autosave()
	if not _acquire_userdata(): return false
	if session_active:
		_report_failure("Bitte zuerst zum Hauptmenü zurückkehren.")
		return false
	return true


func rename_slot(path: String, title: String) -> bool:
	if not _can_manage_slots():
		return false
	title = title.strip_edges().left(48)
	var data := _read_compatible_slot(path)
	if data.is_empty() or title.is_empty():
		_report_failure("Bitte einen lesbaren Spielstand und einen Namen auswählen.")
		return false
	if str(data.get("slot_name", "")) == title:
		return true
	var error: Error = History.capture(path, data, "rename")
	if error == OK:
		data["slot_name"] = title
		error = Atomic.write(path, data, _validate_save(_read_save(path)).is_empty())
	if error != OK:
		_report_failure("Der Spielstand konnte nicht umbenannt werden.")
		return false
	History.trim(path)
	last_error = ""
	slots_changed.emit()
	return true


func duplicate_slot(path: String, title: String = "") -> String:
	if not _can_manage_slots():
		return ""
	var data := _read_compatible_slot(path)
	return _write_slot_copy(data, title, "copy")


## Preflight is read-only and reports every known unconnected consumer. It
## deliberately does not recover a backup: the hash refers to selected bytes.
func preview_spherical_migration(path: String) -> Dictionary:
	if not is_slot_path(path): return {"ok": false, "blockers": ["Ungültiger Quellpfad."]}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {"ok": false, "blockers": ["Die ausgewählte Primärdatei ist nicht lesbar. Eine Sicherung kann zuerst ausdrücklich als eigener Slot wiederhergestellt werden."]}
	if file.get_length() > Migration.MAX_SOURCE_BYTES: return {"ok": false, "blockers": ["Quelle überschreitet das 16-MiB-Budget dieser Kopiermigration."]}
	var source_text: String = file.get_as_text()
	file.close()
	var source: Dictionary = Atomic.parse_dictionary(source_text)
	if _has_unsupported_contract(source): return {"ok": false, "blockers": ["Neuere Quelldaten bleiben geschützt; kein Rückgriff auf eine ältere Sicherung."]}
	var problem: String = _validate_save(source)
	if not problem.is_empty(): return {"ok": false, "blockers": ["Quelle ist nicht vollständig lesbar: " + problem]}
	return Migration.plan(source, source_text, path)


func migrate_slot_to_sphere(path: String, expected_source_sha256: String) -> String:
	if not _can_manage_slots(): return ""
	var plan: Dictionary = preview_spherical_migration(path)
	if not plan.ok:
		_report_failure("Kugelumzug noch nicht möglich:\n" + "\n".join(plan.blockers))
		return ""
	if expected_source_sha256 != plan.manifest.source_sha256:
		_report_failure("Quelle wurde seit der Prüfung geändert. Bitte erneut prüfen.")
		return ""
	var target: String = SLOT_DIRECTORY.path_join("slot_sphere_" + str(plan.manifest.id) + ".json")
	if FileAccess.file_exists(target) or FileAccess.file_exists(target + ".bak"):
		var existing: Dictionary = _read_save(target)
		if not _has_unsupported_contract(existing) and _validate_save(existing).is_empty() and existing.game_state.campaign.get("surface_migration", {}).get("id") == plan.manifest.id:
			last_error = ""
			return target # Idempotent: never reset a copy that has been played.
		_report_failure("Die zugehörige Zielkopie existiert bereits und bleibt geschützt.")
		return ""
	var data: Dictionary = plan.data
	var campaign: Dictionary = data.game_state.campaign
	for field in ["object_id", "species_id", "faction_id"]:
		data.player[field] = campaign["player_" + field]
	if not _validate_save(data).is_empty() or Migration.inventory(data) != plan.manifest.inventory:
		_report_failure("Zielvertrag oder Inventarprüfung fehlgeschlagen.")
		return ""
	if DirAccess.make_dir_recursive_absolute(SLOT_DIRECTORY) != OK:
		_report_failure("Zielordner konnte nicht angelegt werden.")
		return ""
	var stage: String = target + ".migration-stage"
	var error: Error = Atomic.write(stage, data, false)
	var reread: Dictionary = _read_save(stage) if error == OK else {}
	var readback_problem: String = _validate_save(reread) if error == OK else ""
	if error == OK and (not readback_problem.is_empty() or Migration.fingerprint(reread) != Migration.fingerprint(data)):
		error = ERR_FILE_CORRUPT
	# The source must still match at commit time; a changed or newer file wins.
	if error == OK and FileAccess.get_file_as_string(path).sha256_text() != expected_source_sha256:
		error = ERR_BUSY
	if error == OK and not FileAccess.file_exists(target):
		error = DirAccess.rename_absolute(stage, target)
	elif error == OK:
		error = ERR_ALREADY_EXISTS
	if error != OK:
		_report_failure("Kugelkopie wurde nicht veröffentlicht: " + error_string(error) + (" · " + readback_problem if not readback_problem.is_empty() else ""))
		return ""
	if not _validate_save(_read_save(target)).is_empty():
		_report_failure("Die veröffentlichte Kopie konnte nicht bestätigt werden. Quelle bleibt erhalten.")
		return ""
	last_error = ""
	slots_changed.emit()
	return target


func restore_spherical_source(path: String) -> String:
	if not _can_manage_slots(): return ""
	var data: Dictionary = _read_compatible_slot(path)
	var manifest: Dictionary = _dict(_dict(_dict(data.get("game_state", {})).get("campaign", {})).get("surface_migration", {}))
	if not Migration.validate(manifest).is_empty():
		_report_failure("Kein geprüftes Flachweltarchiv in diesem Spielstand.")
		return ""
	return _write_slot_copy(Atomic.parse_dictionary(manifest.source_text), "", "recovery")


func list_slot_history(path: String) -> Array[Dictionary]:
	if not is_slot_path(path): return []
	var scan := begin_history_scan(path)
	while scan.pending: scan.advance()
	return scan.result

## Read port for the cooperative history scan. No import, repair or write.
func inspect_history_source(path: String, source: String) -> Dictionary:
	var data := _read_save(source)
	var meta: Dictionary = _dict(data.get("slot_history", {}))
	data.erase("slot_history")
	var identity: String = JSON.stringify(data).sha256_text()
	var newer: bool = _has_unsupported_contract(data)
	var valid: bool = not newer and _validate_save(data).is_empty()
	var entry: Dictionary = _slot_summary(path, data, valid, false, newer)
	entry["source"] = source
	entry["reason"] = str(meta.get("reason", "backup"))
	entry["can_copy"] = valid and int(data.get("schema", 0)) >= 3
	return {"identity": identity, "entry": entry}


func restore_slot_copy(path: String, source_path: String, title: String = "") -> String:
	if not _can_manage_slots():
		return ""
	if not is_slot_path(path) or not History.is_source(path, source_path):
		_report_failure("Diese Sicherung gehört nicht zum ausgewählten Abenteuer.")
		return ""
	var data := _read_save(source_path)
	return _write_slot_copy(data, title, "recovery")


func _write_slot_copy(source: Dictionary, title: String, kind: String) -> String:
	if _has_unsupported_contract(source) or not _validate_save(source).is_empty():
		_report_failure("Dieser Spielstand kann nicht kopiert werden.")
		return ""
	if int(source.get("schema", 0)) < 3:
		_report_failure("Bitte diesen älteren Spielstand zuerst laden und speichern, damit auch seine Kreaturenentwürfe gesichert sind.")
		return ""
	if DirAccess.make_dir_recursive_absolute(SLOT_DIRECTORY) != OK:
		_report_failure("Der Ordner für Spielstände konnte nicht angelegt werden.")
		return ""
	var data: Dictionary = source.duplicate(true)
	var campaign: Dictionary = data["game_state"]["campaign"]
	var old_identity: String = campaign["id"]
	campaign["id"] = Ids.create("campaign")
	# A slot copy is an independent campaign. Rebase only canonical transition
	# receipts; opaque extension rows retain their original key and payload.
	var transitions: Dictionary = {}
	for key: Variant in campaign["completed_transitions"]:
		var row: Variant = campaign["completed_transitions"][key]
		if row is Dictionary:
			var route: String = "%d:%d" % [int(row.get("from", -1)), int(row.get("to", -1))]
			var inherited: String = Ids.scoped("transition", old_identity, route)
			if key == inherited and row.get("id") == inherited:
				var rebased: String = Ids.scoped("transition", campaign["id"], route)
				var receipt: Dictionary = row.duplicate(true)
				receipt["id"] = rebased
				transitions[rebased] = receipt
				continue
		transitions[key] = row
	campaign["completed_transitions"] = transitions
	if campaign.has(Participants.Fleet.FIELD):
		campaign[Participants.Fleet.FIELD].snapshot.campaign_id = campaign.id
	# Preserve opaque object/design/body IDs and paid-target ledgers: the copy
	# branches an existing history, rather than recreating its discovered world.
	for event: Dictionary in campaign["recent_events"]:
		if str(event.get("campaign_id", "")) == old_identity:
			event["campaign_id"] = campaign["id"]
	for body: Dictionary in campaign["bodies"].values():
		if body.has(Animals.FIELD):
			body[Animals.FIELD]["registry"]["campaign_id"] = campaign["id"]
	if data["progression"].get("tribal", {}).get("campaign_id", "") == old_identity:
		data["progression"]["tribal"]["campaign_id"] = campaign["id"]
	data.erase("slot_history")
	data["slot_origin"] = {"kind": kind, "campaign_id": old_identity,
		"saved_unix_time": int(source.get("saved_unix_time", 0))}
	data["saved_unix_time"] = int(Time.get_unix_time_from_system())
	title = title.strip_edges().left(48)
	if title.is_empty():
		var old_title: String = str(source.get("slot_name", "Mein Abenteuer"))
		title = old_title.left(32) + (" – Sicherung" if kind == "recovery" else " – Kopie")
	data["slot_name"] = title
	var path: String = SLOT_DIRECTORY + "/slot_" + Crypto.new().generate_random_bytes(12).hex_encode() + ".json"
	if not _validate_save(data).is_empty() or Atomic.write(path, data, false) != OK:
		_report_failure("Die Spielstandkopie konnte nicht gespeichert werden.")
		return ""
	last_error = ""
	slots_changed.emit()
	return path


func cache_slot_preview(png: PackedByteArray, world_seed: int) -> void:
	if session_active and not png.is_empty() and png.size() <= 524288 and world_seed == _get_world_seed():
		_slot_preview = {"world_seed": world_seed, "png": Marshalls.raw_to_base64(png)}


func create_slot(title: String, seed_value: int = 0, surface_mode: String = Surface.Cube.MODE, creature_template: Dictionary = {}, expedition: bool = false) -> String:
	_finish_autosave()
	if not _acquire_userdata(): return ""
	if surface_mode not in [Surface.LEGACY, Surface.Cube.MODE]:
		_report_failure("Unbekannter Oberflächentyp.")
		return ""
	if expedition:
		if surface_mode != Surface.Cube.MODE:
			_report_failure("Neue Abenteuer beginnen auf einem Kugelplaneten.")
			return ""
		seed_value = guidance.EXPEDITION_SEED
	# Validate against a fresh starter context before changing the live campaign.
	var initial_creature: Dictionary = {}
	var templates = preload("res://assembly/exchange/creature_start_templates.gd")
	if not creature_template.is_empty():
		var prepared: Dictionary = templates.prepare(creature_template, PlayerBlueprint.create_default())
		if not prepared.ok or surface_mode != Surface.Cube.MODE:
			_report_failure(TranslationServer.translate("BP_ERROR_START"))
			return ""
		initial_creature = prepared.blueprint
	elif surface_mode == Surface.Cube.MODE:
		initial_creature = templates.standard_form()
	if DirAccess.make_dir_recursive_absolute(SLOT_DIRECTORY) != OK:
		_report_failure("Der Ordner für Spielstände konnte nicht angelegt werden.")
		return ""
	var path: String = SLOT_DIRECTORY + "/slot_" + Crypto.new().generate_random_bytes(12).hex_encode() + ".json"
	var previous_guidance: Dictionary = guidance.export_state() if expedition else {}
	# Campaign reset leaves legacy design files on disk. An explicit empty
	# snapshot prevents a new campaign inheriting another campaign's creature.
	var state := get_node("/root/GameState")
	if seed_value > 0:
		state.call("start_world_with_seed", seed_value, surface_mode)
	else:
		state.call("start_new_random_world", surface_mode)
	if surface_mode == Surface.Cube.MODE:
		var old: Dictionary = state.get_current_body()
		# The explicit new-game command created the body with this policy.
		if old.is_empty():
			if expedition: guidance.import_state(previous_guidance)
			_report_failure("Kein geeigneter Startbereich auf diesem Planeten gefunden. Bitte einen anderen Seed wählen.")
			return ""
		var spawn: Dictionary = old.surface_context.spawn
		var heading: Vector3 = -Surface.Cube.frame(Surface.Cube.vector(Surface.Cube.direction(spawn.face, spawn.u, spawn.v))).z
		_last_player_state = {"surface_address": spawn.duplicate(true), "surface_forward": [heading.x, heading.y, heading.z],
			"surface_velocity": [0.0, 0.0, 0.0], "surface_pitch": -0.18}
		_pending_player_state = _last_player_state.duplicate(true)
	_design_snapshot_active = true
	_design_files.clear()
	if surface_mode == Surface.Cube.MODE:
		_design_files[PlayerBlueprint.SAVE_PATH] = JSON.stringify(PlayerBlueprint.serialize_snapshot(initial_creature), "\t")
	slot_name = title.strip_edges().left(48)
	guidance.reset(true)
	if expedition:
		guidance.begin_expedition()
		if not creature_template.is_empty():
			guidance.complete_expedition_step("design")
	if slot_name.is_empty():
		slot_name = "Mein Abenteuer"
	save_path = path
	_loaded_once = true
	session_active = true
	if not save_now():
		session_active = false
		if expedition: guidance.import_state(previous_guidance)
		return ""
	return path


## Public loading always resolves to a sphere. The source remains byte-for-byte
## intact; the existing migration is idempotent and protects changed targets.
## Low-level select_slot/load_now remain available to import historical data.
func prepare_playable_slot(path: String) -> String:
	if not _can_manage_slots(): return ""
	if not is_slot_path(path):
		last_error = "Ungültiger Spielstandpfad."
		return ""
	var slot: Dictionary = inspect_slot(path)
	if not slot.valid:
		last_error = slot.problem
		return ""
	if slot.surface_mode == Surface.Cube.MODE: return path
	var plan: Dictionary = preview_spherical_migration(path)
	if not plan.ok:
		last_error = "Der ältere Spielstand bleibt erhalten. Der Kugelumzug benötigt noch eine Korrektur:\n" + "\n".join(plan.blockers)
		return ""
	return migrate_slot_to_sphere(path, plan.manifest.source_sha256)


func select_slot(path: String) -> bool:
	_finish_autosave()
	if not is_slot_path(path) or not bool(inspect_slot(path).valid):
		last_error = "Dieser Spielstand kann nicht geladen werden."
		return false
	var previous_path: String = save_path
	save_path = path
	_loaded_once = true
	session_active = true
	if not load_now():
		save_path = previous_path
		session_active = false
		return false
	return true


func _backup_migration(target_path: String, source_path: String, schema: int, files: Dictionary) -> bool:
	var backup: Dictionary = {"legacy_save_text": FileAccess.get_file_as_string(source_path), "design_files": files}
	var backup_path: String = target_path + ".schema%d.backup.json" % schema
	if FileAccess.file_exists(backup_path) and _read_save(backup_path) != backup:
		backup_path = target_path + "." + JSON.stringify(backup).sha256_text().left(16) + ".migration-backup.json"
	if not FileAccess.file_exists(backup_path) and Atomic.write(backup_path, backup, false) != OK:
		_report_failure("Migration backup failed; original state was not changed.")
		_write_blocked = true
		return false
	return true


static func _read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return Atomic.parse_dictionary(FileAccess.get_file_as_string(path))


static func _validate_save(data: Dictionary) -> String:
	var schema: int = int(data.get("schema", 0))
	if schema < 1 or schema > SAVE_SCHEMA or data.get("schema") != schema:
		return "Unsupported or missing save schema."
	var participant_problem: String = Participants.validate_sections(data)
	if not participant_problem.is_empty(): return participant_problem
	var state: Dictionary = data["game_state"]
	if schema < 3:
		return ""
	var campaign: Variant = state.get("campaign")
	if not campaign is Dictionary or str(campaign.get("id", "")).is_empty() or int(campaign.get("schema", 0)) not in [1, 2, Campaign.SCHEMA]:
		return "Invalid campaign identity or version."
	var identity_problem: String = Registry.validate(campaign)
	if not identity_problem.is_empty(): return identity_problem
	if campaign.has(SpaceCatalog.FIELD):
		var catalog_problem: String = SpaceCatalog.validate(campaign[SpaceCatalog.FIELD])
		if not catalog_problem.is_empty(): return catalog_problem
	if campaign.schema == Campaign.SCHEMA and schema < Registry.BODY_ID_SAVE_SCHEMA: return "Body-ID index requires save 9."
	if schema >= Registry.BODY_ID_SAVE_SCHEMA and (campaign.schema != Campaign.SCHEMA or state.get("schema") != GameModel.STATE_SCHEMA or not state.get("system_id") is String or not state.get("body_id") is String): return "Save 9 requires an explicit body and system identity."
	if campaign.has("surface_migration") and not campaign.surface_migration is Dictionary: return "Invalid migration section."
	if campaign.get("schema") >= 2:
		if campaign.get("surface_policy") not in [Surface.LEGACY, Surface.Cube.MODE] or not campaign.get("surface_migration") is Dictionary:
			return "Invalid campaign surface policy or migration record."
		if not campaign.surface_migration.is_empty():
			var manifest_problem: String = Migration.validate(campaign.surface_migration)
			if not manifest_problem.is_empty(): return manifest_problem
			var archived: Dictionary = Atomic.parse_dictionary(campaign.surface_migration.source_text)
			if _has_unsupported_contract(archived): return "Unknown contract in migration source archive."
			var archived_problem: String = _validate_save(archived)
			if not archived_problem.is_empty(): return "Invalid migration source archive: " + archived_problem
	var tribal: Dictionary = data["progression"].get("tribal", {})
	if not str(tribal.get("campaign_id", "")).is_empty():
		if tribal["campaign_id"] != campaign.get("id") or tribal["species_id"] != campaign.get("player_species_id") or tribal["faction_id"] != campaign.get("player_faction_id"):
			return "Stammesfortschritt gehört zu einer anderen Kampagne, Spezies oder Fraktion."
	for field in ["bodies", "event_cursors", "design_refs", "pending_transition", "completed_transitions"]:
		if not campaign.get(field) is Dictionary:
			return "Invalid campaign section: " + field
	for body in campaign["bodies"].values():
		if not body is Dictionary or body.get("generator_version") != Campaign.GENERATOR_VERSION:
			return "Unsupported body generator/surface version."
		var surface_problem: String = Surface.validate(body)
		if not surface_problem.is_empty(): return surface_problem
		if body.surface_mode == Surface.Cube.MODE and (schema < 8 or campaign.schema < 2): return "Sphere requires save 8 and campaign 2."
		if body.surface_mode == Surface.Cube.MODE:
			var regions: Variant = data.get(Registry.regions_field(data), {}).get(body.id if schema >= Registry.BODY_ID_SAVE_SCHEMA else str(int(body.seed)), {})
			if not regions is Dictionary or not regions.is_empty(): return "Planar regional state requires an explicit regional migration adapter."
		var body_problem: String = Participants.validate_body(body, campaign, tribal)
		if not body_problem.is_empty(): return body_problem
	var active: Dictionary = Registry.active(state)
	if active.is_empty(): return "Active body/system reference is missing or ambiguous."
	for section in ["discovered_species", "discovered_regions"]:
		for discovery: Dictionary in data.progression.get(section, {}).values():
			if not discovery.has("body_id") and schema < Registry.BODY_ID_SAVE_SCHEMA: continue
			var owner: Dictionary = Registry.by_id(campaign, str(discovery.get("body_id", "")))
			if owner.is_empty() or discovery.get("world_seed") != owner.seed: return "Discovery refers to an unknown or different body."
	for discovery: Dictionary in data.progression.get("discovered_nests", {}).values():
		var owner: Dictionary = Registry.by_id(campaign, str(discovery.get("body_id", "")))
		if owner.is_empty() or discovery.get("world_seed") != owner.seed: return "Nest discovery refers to an unknown or different body."
	if schema >= Registry.BODY_ID_SAVE_SCHEMA:
		for id in data.regions_by_body:
			var region_body: Dictionary = Registry.by_id(campaign, str(id))
			var record: Variant = data.regions_by_body[id]
			if region_body.is_empty() or not record is Dictionary or record.get("body_id", id) != id or record.get("world_seed", region_body.seed) != region_body.seed: return "Regional state refers to another body."
	for mapping: Dictionary in campaign.get("surface_migration", {}).get("mapping", []):
		var matched: bool = false
		for body: Dictionary in campaign.bodies.values():
			if body.id == mapping.body_id:
				matched = Migration.fingerprint(body.get("surface_context", {})) == mapping.target_context_sha256
		if not matched: return "Migrated body differs from its verified surface mapping."
	if active.get("surface_mode") == Surface.Cube.MODE:
		if int(state.phase) not in [0, 1, 2, 3]: return "Für dieses radiale Zeitalter fehlt die Laufzeit."
		# Radial phase 2 first shipped in envelope 10; layout 9 stays historical.
		if int(state.phase) == 2 and schema < 10: return "Das radiale Mittelalter benötigt Spielstandversion 10."
		if int(state.phase) == 2 and not preload("res://world/tribe/medieval_phase_handoff.gd").has_committed_handoff(campaign): return "Dem radialen Mittelalter fehlt seine bestätigte Bestandsübernahme."
		if int(state.phase) == 3 and (schema < 11 or not Modern.has_committed_handoff(campaign)): return "Der Neuzeit fehlt die bestätigte Übernahme der Siedlungen."
		if int(state.phase) < 3 and not Modern.Focus.entry(campaign, "2:3").is_empty(): return "Die bestätigte Neuzeit widerspricht dem gespeicherten Zeitalter."
		var player_problem: String = Surface.player_problem(data.player, active)
		if not player_problem.is_empty(): return player_problem
		for field in ["object_id", "species_id", "faction_id"]:
			if data.player.get(field) != campaign.get("player_" + field): return "Player identity differs from campaign."
	var aid_award: Dictionary = tribal.get("awards", {}).get("neighbor_help", {})
	if not aid_award.is_empty():
		var found: bool = false
		for body: Dictionary in campaign["bodies"].values():
			var neighbor: Dictionary = body.get("tribal_neighbor", {})
			if neighbor.get("id") == aid_award["neighbor_id"] and neighbor.get("village_id") == aid_award["village_id"] and neighbor.get("aid", {}).get("id") == aid_award["agreement_id"] and Neighbor.progress(neighbor)["met"]:
				found = true
		if not found:
			return "Stammesverdienst ohne erfüllte Nachbarhilfe."
	if not campaign.get("recent_events") is Array or campaign["recent_events"].size() > 32:
		return "Invalid event history."
	for field in ["player_species_id", "player_faction_id", "player_object_id"]:
		if str(campaign.get(field, "")).is_empty():
			return "Missing society identity: " + field
	if not is_finite(float(campaign.get("elapsed_seconds", -1))) or float(campaign.get("elapsed_seconds", -1)) < 0 or float(campaign.get("time_scale", -1)) not in [0.0, 1.0, 2.0, 3.0, 4.0]:
		return "Invalid campaign time."
	var pending: Dictionary = campaign["pending_transition"]
	if not pending.is_empty():
		if not bool(pending.get("debug", false)) or int(pending.get("from", -1)) != int(state["phase"]) or int(pending.get("to", -1)) != int(state["phase"]) + 1 or int(pending.get("to", 6)) > 5 or str(pending.get("id", "")).is_empty() or not pending.get("handoff") is Dictionary:
			return "Invalid prepared phase transition."
	return ""


func _capture_disk_designs() -> Dictionary:
	var active: bool = _design_snapshot_active
	_design_snapshot_active = false
	var result: Dictionary = Designs.capture()
	_design_snapshot_active = active
	return result


func record_design(path: String, text: String) -> void:
	_design_revision += 1
	if not _design_snapshot_active:
		_design_files = Designs.capture()
	_design_files[path] = text
	_design_snapshot_active = true
	schedule_autosave()


func _upgrade_design_ids(files: Dictionary) -> void:
	for path in files.keys():
		# Checking IDs does not consume any floating-point positions. Only a
		# legacy design that actually needs rewriting needs decimal recovery.
		var header: Variant = JSON.parse_string(str(files[path]))
		if not header is Dictionary or header.is_empty():
			var warning: String = "Unreadable design retained unchanged: " + str(path)
			if warning not in last_migration_report:
				last_migration_report.append(warning)
			continue
		if Designs.is_blueprint(str(path), header) and not Designs.Contract.version_error(header).is_empty():
			continue # Preserve opaque future designs, including missing IDs.
		if str(header.get("design_id", "")).is_empty():
			var parsed := Atomic.parse_dictionary(str(files[path]))
			Ids.ensure_design(parsed, str(path))
			files[path] = JSON.stringify(parsed, "\t")


func _update_design_references(files: Dictionary) -> void:
	var state := get_node_or_null("/root/GameState")
	if state == null:
		return
	var references: Dictionary = {}
	for path in files.keys():
		var parsed: Variant = JSON.parse_string(str(files[path]))
		if parsed is Dictionary and not parsed.is_empty() and Designs.Contract.version_error(parsed).is_empty():
			var revision: int = int(parsed.get("assembly", {}).get("revision", parsed.get("revision", 0)))
			references[path] = {"design_id": str(parsed.get("design_id", "")), "revision": revision}
	state.get("campaign").data["design_refs"] = references


func _annotate_world_state(data: Dictionary) -> void:
	var state := get_node_or_null("/root/GameState")
	if state == null:
		return
	var campaign = state.get("campaign")
	for key in data["regions_by_body"].keys():
		var world: Dictionary = data["regions_by_body"][key]
		var body: Dictionary = campaign.body_record(str(key))
		if body.is_empty(): continue # Validation rejects the unresolved owner.
		world["body_id"] = body["id"]
		for region in world.get("regions", {}).values():
			region["id"] = campaign.region_id(body["id"], Vector2i(int(region.get("x", 0)), int(region.get("z", 0))))
			for species in region.get("species", []):
				species["id"] = campaign.species_id(body["id"], int(species.get("species_seed", 1)))
	var player: Dictionary = data["player"]
	if not player.is_empty():
		player["object_id"] = campaign.data["player_object_id"]
		player["species_id"] = campaign.data["player_species_id"]
		player["faction_id"] = campaign.data["player_faction_id"]
		var body: Dictionary = state.get_current_body_record()
		if body.get("surface_mode") == Surface.LEGACY:
			player["surface_address"] = campaign.surface_address(body.id, player.get("position", [0, 0, 0]), float(player.get("yaw", 0)))
		player["design_ref"] = campaign.data["design_refs"].get("user://creature_assembly_v7.json", {}).duplicate(true)
	data["game_state"] = state.call("export_state")


func is_phase_transition_active() -> bool:
	return _transition_busy


func request_phase_transition(new_phase: int, confirmation_token: String = "") -> bool:
	_finish_autosave()
	if _transition_busy or _saving:
		return false
	var state: Node = get_node("/root/GameState")
	var prepared: Dictionary = PhaseHandoff.prepare(state, new_phase, confirmation_token)
	if not prepared.ok:
		_report_failure(prepared.message)
		return false
	var campaign = state.campaign
	var before: Dictionary = campaign.export_state()
	_transition_busy = true
	if not campaign.import_state(prepared.campaign):
		_transition_busy = false
		_report_failure(campaign.last_error)
		return false
	state.current_phase = prepared.to
	# One atomic replacement owns both the phase and the full village. A crash
	# can load only the old creature snapshot or this complete tribal snapshot.
	var saved: bool = save_now()
	if not saved:
		state.current_phase = prepared.from
		campaign.import_state(before)
	_transition_busy = false
	if not saved:
		return false
	# Existing phase listeners activate camera/group control only after commit;
	# they also reconstruct it on load once terrain/navigation are ready.
	state.phase_changed.emit(prepared.to)
	get_node("/root/SessionFlow").play_chapter.call_deferred(prepared.to)
	state.campaign_event.emit(prepared.event)
	return true


func debug_prepare_phase_transition(new_phase: int, custom_path: String = "") -> bool:
	_finish_autosave()
	if _transition_busy or _saving:
		return false
	var state := get_node("/root/GameState")
	var campaign = state.get("campaign")
	var current_phase: int = int(state.get("current_phase"))
	if new_phase != current_phase + 1 or new_phase > 5 or not campaign.data["pending_transition"].is_empty():
		return false
	var transition_id: String = Ids.scoped("transition", campaign.data["id"], "%d:%d" % [current_phase, new_phase])
	if campaign.data["completed_transitions"].has(transition_id):
		return false
	_update_design_references(Designs.capture())
	var handoff: Dictionary = {"species_id": campaign.data["player_species_id"],
		"faction_id": campaign.data["player_faction_id"], "body": state.call("get_current_body"),
		"player": _export_player_state(), "design_refs": campaign.data["design_refs"].duplicate(true)}
	campaign.data["pending_transition"] = {"id": transition_id,
		"from": current_phase, "to": new_phase, "debug": true, "handoff": handoff}
	if save_now(custom_path):
		return true
	campaign.data["pending_transition"] = {}
	return false


func resume_phase_transition(custom_path: String = "") -> bool:
	var state := get_node("/root/GameState")
	var campaign = state.get("campaign")
	var pending: Dictionary = campaign.data["pending_transition"]
	if pending.is_empty():
		return true
	var before: Dictionary = campaign.export_state()
	var from_phase: int = int(state.get("current_phase"))
	var target: int = int(pending["to"])
	state.set("current_phase", target)
	var event = campaign.next_event(GameEvent.Kind.PHASE_TRANSITION, campaign.data["player_faction_id"], target, "completed")
	campaign.accept_event(event, target)
	campaign.data["completed_transitions"][pending["id"]] = pending.duplicate(true)
	campaign.data["pending_transition"] = {}
	if not save_now(custom_path):
		state.set("current_phase", from_phase)
		campaign.import_state(before)
		return false
	# Observers see completion only after the whole state has been committed.
	state.emit_signal("phase_changed", target)
	state.emit_signal("campaign_event", event.to_dict())
	return true


func reset_runtime_for_new_game() -> void:
	_finish_autosave()
	_last_player_state.clear()
	_regions_by_body.clear()
	_pending_player_state.clear()
	_pending_region_state.clear()
	_design_files.clear()
	_design_snapshot_active = false
	_write_blocked = false
	last_migration_report.clear()
	_slot_preview.clear()
	_slot_origin.clear()
	last_saved_unix_time = 0
	guidance.reset()


func clear_save() -> bool:
	_finish_autosave()
	if not _acquire_userdata(): return false
	if _transition_busy or _saving:
		return false
	reset_runtime_for_new_game()
	var success: bool = true
	for path in [save_path, save_path + ".bak", save_path + ".tmp"]:
		if FileAccess.file_exists(path):
			success = DirAccess.remove_absolute(path) == OK and success
	return success


func prepare_planet_transition() -> bool:
	_capture_current_region_state()
	if not save_now():
		return false
	_pending_player_state.clear()
	_pending_region_state.clear()
	_last_player_state.clear()
	return true

## SessionFlow freezes the source host before this asynchronous preflight.
## The source checkpoint is durable before the host is torn down. No destination
## becomes authoritative until its collision-ready host commits successfully.
func prepare_body_departure(controller: Node) -> bool:
	_finish_autosave()
	if not _body_transfer.is_empty() or _saving or _transition_busy: return false
	var state: Node = get_node("/root/GameState")
	var body: Dictionary = state.get_current_body_record()
	if body.get("surface_mode") != Surface.Cube.MODE:
		last_error = "Dieser Reiseweg benötigt eine Kugelkampagne."
		return false
	var player: Dictionary = _export_player_state()
	var checkpoint: Dictionary = {"state": state.export_state(), "progression": get_node("/root/ProgressionService").export_state(),
		"player": player.duplicate(true), "regions": _regions_by_body.duplicate(true)}
	if not Settlements.ids(body).is_empty():
		if controller == null or not controller._active or controller._body_id != body.id:
			last_error = "Bitte warten, bis das Dorf und seine Wege bereit sind."
			return false
		var simulation: Dictionary = await controller.prepare_far_simulation()
		if simulation.is_empty():
			last_error = "Die Dorfwege konnten noch nicht vollständig gesichert werden."
			return false
		if Settlements.SiteTransport.active(body) and not Settlements.SiteTransport.handoff(body, "far"):
			last_error = "Der Träger muss seinen geprüften Transportweg erreichen."
			return false
		Settlements.set_simulation(body, simulation)
	body.visit = {"schema": 1, "system_seed": state.system_seed, "planet_index": state.current_planet_index, "player": player.duplicate(true)}
	if not save_now():
		body.clear()
		body.merge(Registry.by_id(checkpoint.state.campaign, state.active_body_id).duplicate(true))
		return false
	# save_started flushes dirty regional pages and publishes their new root.
	# Rollback must retain this committed source, not the pre-flush manifest.
	checkpoint.state = state.export_state()
	checkpoint.progression = get_node("/root/ProgressionService").export_state()
	checkpoint.regions = _regions_by_body.duplicate(true)
	_body_transfer = checkpoint
	return true

func prepare_body_target(system_seed: int, planet_index: int, world_seed: int, body_id: String = "") -> bool:
	if _body_transfer.is_empty(): return false
	var state: Node = get_node("/root/GameState")
	var context: String = state.active_system_id if system_seed == state.system_seed else ""
	var target: Dictionary = state.campaign.ensure_body(world_seed, system_seed, context) if body_id.is_empty() else state.campaign.get_body_by_id(body_id)
	if target.is_empty() or target.get("surface_mode") != Surface.Cube.MODE:
		last_error = "Auf diesem Zielkörper konnte kein gültiger Startbereich vorbereitet werden."
		return false
	target = state.campaign.body_record(target.id)
	# Drain only active campaign time already owed to this returning village.
	# The bounded slices yield while the loading overlay keeps gameplay frozen.
	# Settle every local cursor while the traveler is still absent. Otherwise
	# origin debt could incorrectly let the player work during the return trip
	# when the selected destination is the secondary settlement.
	for settlement_id: String in Settlements.ids(target):
		var instance: Dictionary = Settlements.view(target, settlement_id)
		var pending: Dictionary = instance.get("village_simulation", {})
		while pending.get("owner") == "far" and float(pending.cursor) + 0.000001 < float(state.campaign.data.elapsed_seconds):
			var started: int = Time.get_ticks_usec()
			for index in range(32):
				if not VillageSimulation.advance(instance, float(state.campaign.data.elapsed_seconds), float(get_node("/root/ProgressionService").get_behavior_effect("group_cooperation", 1).value), get_node("/root/ProgressionService").record_far_work.bind(state), false, state.industrial_focus()): break
				if Settlements.SiteTransport.active(target): Settlements.SiteTransport.advance(target, float(state.campaign.data.elapsed_seconds))
				if Time.get_ticks_usec() - started >= 2000: break
			await get_tree().process_frame
	while Settlements.SiteTransport.active(target) and Settlements.SiteTransport.advance(target, float(state.campaign.data.elapsed_seconds)):
		await get_tree().process_frame
	var simulation: Dictionary = Settlements.view(target).get("village_simulation", {})
	if not simulation.is_empty():
		simulation.owner = "near"
		simulation.legs.clear()
	var player: Dictionary = _body_transfer.player.duplicate(true)
	for field in ["position", "yaw", "surface_address", "surface_forward", "surface_velocity", "surface_pitch", "camera_yaw", "camera_pitch"]: player.erase(field)
	var visited: Dictionary = target.get("visit", {}).get("player", {})
	for field in ["surface_address", "surface_forward", "surface_pitch"]:
		if visited.has(field): player[field] = visited[field].duplicate(true) if visited[field] is Dictionary or visited[field] is Array else visited[field]
	if not player.has("surface_address"): player.surface_address = target.surface_context.spawn.duplicate(true)
	if not player.has("surface_pitch"): player.surface_pitch = -0.18
	player.surface_velocity = [0.0, 0.0, 0.0]
	if not player.has("surface_forward"):
		var address: Dictionary = player.surface_address
		var forward: Vector3 = -Surface.Cube.frame(Surface.Cube.vector(Surface.Cube.direction(address.face, address.u, address.v))).z
		player.surface_forward = [forward.x, forward.y, forward.z]
	var resident: Dictionary = Settlements.player_member(target, state.campaign.data)
	if not resident.is_empty():
		# The player traveled; remote residents retained their own needs and cargo.
		resident.hunger = float(player.get("hunger_ratio", 1.0)) * 100.0
		resident.hydration = float(player.get("thirst_ratio", 1.0)) * 100.0
		player.surface_address = resident.position.duplicate(true)
	var player_problem: String = Surface.player_problem(player, target)
	if not player_problem.is_empty():
		last_error = player_problem
		return false
	if not state.activate_body(target.id, system_seed, planet_index): return false
	_pending_player_state = player
	_last_player_state = player.duplicate(true)
	_pending_region_state = _get_saved_region_state_for_current_world()
	return true

func complete_body_arrival() -> bool:
	var state: Node = get_node("/root/GameState")
	var simulation: Dictionary = Settlements.view(state.get_current_body_record()).get("village_simulation", {})
	var changed: bool = not simulation.is_empty() and simulation.owner != "near"
	if changed:
		simulation.owner = "near"
		simulation.cursor = state.campaign.data.elapsed_seconds
		simulation.legs.clear()
	if (changed or not _body_transfer.is_empty()) and not save_now(): return false
	_body_transfer.clear()
	state.far_scheduler.rebuild(state.campaign.data)
	return true

func rollback_body_transfer() -> bool:
	if _body_transfer.is_empty(): return false
	var checkpoint: Dictionary = _body_transfer
	_body_transfer = {}
	get_node("/root/GameState").import_state(checkpoint.state)
	get_node("/root/ProgressionService").import_state(checkpoint.progression)
	_regions_by_body = checkpoint.regions
	_pending_player_state = checkpoint.player.duplicate(true)
	_last_player_state = checkpoint.player.duplicate(true)
	_pending_region_state = _get_saved_region_state_for_current_world()
	return true


func queue_current_world_restore() -> void:
	_pending_region_state = _get_saved_region_state_for_current_world()
	_autosave_timer = 2.0


func queue_editor_return() -> void:
	_pending_player_state = _last_player_state.duplicate(true)
	queue_current_world_restore()


func schedule_autosave(delay: float = 2.0) -> void:
	_autosave_timer = clampf(delay, 0.1, autosave_interval)


func _capture_current_region_state() -> void:
	var simulation := get_tree().get_first_node_in_group(&"region_background_simulation")
	if simulation == null or not simulation.has_method("export_state"):
		return
	var exported: Dictionary = simulation.call("export_state")
	if not _pending_region_state.is_empty() or int(exported.get("world_seed", -1)) != _get_world_seed():
		return
	var body_id: String = get_node("/root/GameState").active_body_id
	exported.body_id = body_id
	_regions_by_body[body_id] = exported


func _get_saved_region_state_for_current_world() -> Dictionary:
	var value: Variant = _regions_by_body.get(str(get_node("/root/GameState").active_body_id), {})
	return _dict(value)


func _apply_pending_runtime_state() -> void:
	if not _pending_region_state.is_empty():
		var simulation := get_tree().get_first_node_in_group(&"region_background_simulation")
		if simulation != null and simulation.has_method("import_state") and int(simulation.call("export_state").get("world_seed", -1)) == _get_world_seed():
			simulation.call("import_state", _pending_region_state)
			_pending_region_state.clear()
	if not _pending_player_state.is_empty():
		var player := get_tree().get_first_node_in_group(&"player")
		if player != null and player.has_method("import_runtime_state"):
			player.call("import_runtime_state", _pending_player_state)
			_last_player_state = _pending_player_state.duplicate(true)
			_pending_player_state.clear()


func _export_player_state() -> Dictionary:
	if not _pending_player_state.is_empty():
		return _pending_player_state.duplicate(true)
	var player := get_tree().get_first_node_in_group(&"player")
	if player != null and player.has_method("export_runtime_state"):
		var value: Variant = player.call("export_runtime_state")
		_last_player_state = _dict(value)
	var state: Node = get_node("/root/GameState")
	var body: Dictionary = state.get_current_body_record()
	if body.has("settlements"):
		var resident: Dictionary = Settlements.player_member(body, state.campaign.data)
		if not resident.is_empty():
			_last_player_state.surface_address = resident.position.duplicate(true)
			_last_player_state.hunger_ratio = float(resident.hunger) / 100.0
			_last_player_state.thirst_ratio = float(resident.hydration) / 100.0
	return _last_player_state.duplicate(true)


func _export_node_state(path: String) -> Dictionary:
	var node := get_node_or_null(path)
	if node != null and node.has_method("export_state"):
		var value: Variant = node.call("export_state")
		return _dict(value)
	return {}


func _get_world_seed() -> int:
	var game_state := get_node_or_null("/root/GameState")
	if game_state != null and game_state.has_method("get_world_seed"):
		return int(game_state.call("get_world_seed"))
	return 1


static func _dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value.duplicate(true)
	return {}


func _report_failure(message: String) -> void:
	last_error = message
	push_warning(message)
	save_failed.emit(message)


func _ambiguous_bodies(data: Dictionary) -> bool:
	var state: Variant = data.get("game_state")
	return state is Dictionary and state.get("campaign") is Dictionary and Registry.ambiguous(state.campaign)

static func _has_unsupported_contract(data: Dictionary) -> bool:
	if float(data.get("schema", 0)) > SAVE_SCHEMA:
		return true
	if Participants.unsupported_sections(data): return true
	var imported_state: Variant = data.get("game_state", {})
	if not imported_state is Dictionary:
		return false
	if float(imported_state.get("schema", 0)) > GameModel.STATE_SCHEMA: return true
	var campaign: Variant = imported_state.get("campaign", {})
	if not campaign is Dictionary:
		return false
	if campaign.has(SpaceCatalog.FIELD) and SpaceCatalog.has_unsupported_contract(campaign.get(SpaceCatalog.FIELD, {})): return true
	if Modern.unsupported(campaign): return true
	if float(campaign.get("schema", 0)) > Campaign.SCHEMA:
		return true
	if campaign.has("surface_policy") and campaign.surface_policy not in [Surface.LEGACY, Surface.Cube.MODE]: return true
	if campaign.get("surface_migration") is Dictionary and not campaign.surface_migration.is_empty() and campaign.surface_migration.get("schema") != Migration.SCHEMA: return true
	if campaign.get("surface_migration") is Dictionary and not campaign.surface_migration.is_empty():
		if campaign.surface_migration.get("algorithm") not in ["early_campaign_copy_v1", "campaign_places_copy_v2"]: return true
		var archive: Variant = campaign.surface_migration.get("source_text")
		if archive is String and archive.to_utf8_buffer().size() <= Migration.MAX_SOURCE_BYTES:
			var source: Dictionary = Atomic.parse_dictionary(archive)
			var nested: Variant = _dict(_dict(source.get("game_state", {})).get("campaign", {})).get("surface_migration")
			if nested is Dictionary and not nested.is_empty(): return true
			if _has_unsupported_contract(source): return true
	var bodies: Variant = campaign.get("bodies", {})
	if bodies is Dictionary:
		for body in bodies.values():
			if body is Dictionary and (Surface.unsupported(body) or Participants.unsupported_body(body)): return true
			if body is Dictionary and body.has(SpaceCatalog.ADDRESS_FIELD) and SpaceCatalog.has_unsupported_address(body.get(SpaceCatalog.ADDRESS_FIELD, {})): return true
			if body is Dictionary and body.has("generator_version") and body["generator_version"] != Campaign.GENERATOR_VERSION:
				return true
	return false


# Registered snapshot/import adapters. Keep host flush, annotation, migrations,
# transaction/slot handling and success notifications in the central service.
func _snapshot_metadata(_files: Dictionary) -> Dictionary:
	return {"schema": SAVE_SCHEMA, "saved_unix_time": int(Time.get_unix_time_from_system()),
		"slot_name": slot_name, "migration_report": last_migration_report.duplicate(),
		"slot_preview": _slot_preview.duplicate(true) if int(_slot_preview.get("world_seed", 0)) == _get_world_seed() else {},
		"slot_origin": _slot_origin.duplicate(true)}

func _restore_metadata(data: Dictionary) -> void:
	slot_name = str(data.get("slot_name", "Bisheriges Abenteuer"))
	_slot_preview = _dict(data.get("slot_preview", {}))
	_slot_origin = _dict(data.get("slot_origin", {}))
	last_saved_unix_time = int(data.get("saved_unix_time", 0))

func _snapshot_designs(files: Dictionary) -> Dictionary:
	return {"design_files": files}

func _restore_designs(data: Dictionary) -> void:
	_design_files = _dict(data.get("design_files", {}))

func _snapshot_game_state(_files: Dictionary) -> Dictionary:
	return {"game_state": _export_node_state("/root/GameState")}

func _restore_game_state(data: Dictionary) -> void:
	var state := get_node_or_null("/root/GameState")
	if state != null: state.call("import_state", _dict(data.get("game_state", {})), true)

func _snapshot_progression(_files: Dictionary) -> Dictionary:
	return {"progression": _export_node_state("/root/ProgressionService")}

func _restore_progression(data: Dictionary) -> void:
	var progression := get_node_or_null("/root/ProgressionService")
	if progression != null: progression.call("import_state", _dict(data.get("progression", {})))

func _snapshot_regions(_files: Dictionary) -> Dictionary:
	return {"regions_by_body": _regions_by_body.duplicate(true)}

func _restore_regions(data: Dictionary) -> void:
	_regions_by_body = _dict(data.get("regions_by_body", {}))

func _snapshot_player(_files: Dictionary) -> Dictionary:
	return {"player": _export_player_state()}

func _restore_player(data: Dictionary) -> void:
	_last_player_state = _dict(data.get("player", {}))
	_pending_player_state = _last_player_state.duplicate(true)

func _snapshot_onboarding(_files: Dictionary) -> Dictionary:
	return {"onboarding": guidance.export_state()}

func _restore_onboarding(data: Dictionary) -> void:
	guidance.import_state(data.get("onboarding"))


## ARCH-30 trial transactions. The ordinary snapshot remains the only writer.
## No generic candidate admission or writable second fleet owner is exposed.
func request_fleet_command(command: Dictionary, expected_revision: int) -> bool:
	if _fleet_busy(): return false
	if not command.get("kind") is String:
		_report_failure("fleet.command")
		return false
	var campaign: Dictionary = get_node("/root/GameState").campaign.data
	var design: Dictionary = {}
	if command.get("kind") == "instantiate":
		if not command.get("path") is String: return false
		var loaded: Dictionary = Participants.Fleet.Ship.load_design(command.path)
		if not loaded.ok:
			_report_failure(str(loaded.code))
			return false
		design = loaded.blueprint
	var prepared: Dictionary = Participants.Fleet.apply(campaign, command, expected_revision, design)
	if not prepared.ok:
		_report_failure(str(prepared.code))
		return false
	return _commit_fleet(prepared.data)


func initialize_fleet_trial() -> bool:
	if _fleet_busy(): return false
	var state: Node = get_node("/root/GameState")
	# Diagnostic preparation is explicit, limited to a fresh dedicated trial slot.
	if slot_name != "Flottentest" or not is_slot_path(save_path) or state.campaign.data.elapsed_seconds != 0 or state.current_phase != 0:
		_report_failure("fleet.trial_context")
		return false
	var prepared: Dictionary = Participants.Fleet.trial(state.campaign.data, state.get_current_body())
	if not prepared.ok:
		_report_failure(str(prepared.code))
		return false
	return _commit_fleet(prepared.data)


func _fleet_busy() -> bool:
	return _saving or _transition_busy or _write_blocked or not _body_transfer.is_empty() or not session_active or get_tree().paused


func _commit_fleet(candidate: Dictionary) -> bool:
	var campaign: Dictionary = get_node("/root/GameState").campaign.data
	var field: String = Participants.Fleet.FIELD
	var present: bool = campaign.has(field)
	var before: Dictionary = campaign.get(field, {})
	_transition_busy = true
	campaign[field] = candidate
	var ok: bool = save_now()
	if not ok:
		if present: campaign[field] = before
		else: campaign.erase(field)
	_transition_busy = false
	return ok
