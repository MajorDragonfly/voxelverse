extends "res://tests/body_identity_test.gd"
## Envelope-only version fixtures. Existing body-ID layout began at 9, not 10.
## This is not the separate authentic older-binary/phase-2 acceptance test.

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	state.set_process(false)
	saves.autosave_enabled = false
	saves.session_managed = true
	saves.session_active = true
	saves.save_path = "user://save-schema10-layout.json"
	state.start_world_with_seed(15838)
	var a: Dictionary = state.get_current_body()
	var b: Dictionary = state.campaign.ensure_body(15838, 23757)
	for identity: Dictionary in [a, b]:
		var body: Dictionary = state.campaign.body_record(identity.id)
		body.home_group = Home.create(body.id, state.campaign.data.player_species_id, Vector3.ZERO)
		body.tribe = Tribe.create(body.home_group, state.campaign.data, {"position": [0, 0, 0]}, {"wood": [-5, 0, -4], "stone": [5, 0, -4], "food": [-5, 0, 4], "huts": [[5, 0, 4], [8, 0, 0]]})
		# Opaque extension data tests exact retention, not fabricated gameplay.
		body.layout_extension = {"owner": body.id, "fraction": 0.375, "nested": [{"cargo": "wood", "bound_id": "retained"}]}
	_expect(saves.save_now(), "Could not create current complete envelope fixture")
	var current: Dictionary = saves._read_save(saves.save_path)
	if current.is_empty():
		await _finish()
		return
	_expect(current.schema == 11 and current.game_state.schema == 4 and current.game_state.campaign.schema == 3, "Envelope bump changed unrelated schemas")
	var previous := current.duplicate(true)
	previous.schema = 10
	var converted10 := Registry.upgrade_save(previous)
	var normalized := Atomic.parse_dictionary(Atomic.stringify(converted10.data, ""))
	_expect(saves._validate_save(previous).is_empty() and converted10.ok and normalized == current and previous.schema == 10, "Envelope 10 changed state or lost compatibility")
	var source: Dictionary = current.duplicate(true)
	source.schema = 9
	source.regions_by_body = {a.id: {"schema": 1, "world_seed": a.seed, "body_id": a.id, "regions": {}}, b.id: {"schema": 1, "world_seed": b.seed, "body_id": b.id, "regions": {}}}
	var original: String = Atomic.stringify(source, "")
	_expect(Registry.regions_field(source) == "regions_by_body" and saves._validate_save(source).is_empty(), "Valid save 9 was treated as pre-body-ID layout")
	var converted: Dictionary = Registry.upgrade_save(source)
	_expect(converted.ok and Atomic.stringify(source, "") == original, "Save 9 conversion failed or mutated source")
	if converted.ok:
		_expect(converted.data.schema == 11 and converted.data.regions_by_body == source.regions_by_body, "Save 9 body-ID regions were lost or reassigned")
		_expect(Atomic.stringify(converted.data.game_state.campaign.bodies, "") == Atomic.stringify(source.game_state.campaign.bodies, ""), "Save 9 conversion rewrote full body extensions")
		_expect(saves._validate_save(converted.data).is_empty(), "Migrated envelope failed normal validation")
		converted.data.game_state.campaign.bodies[a.id].layout_extension.nested[0].cargo = "changed"
		_expect(source.game_state.campaign.bodies[a.id].layout_extension.nested[0].cargo == "wood", "Converted body extension aliases original")
	var legacy: Dictionary = source.duplicate(true)
	legacy.schema = 8
	legacy.game_state.schema = 3
	legacy.game_state.erase("system_id")
	legacy.game_state.campaign.schema = 2
	legacy.game_state.campaign.erase("body_lookup")
	legacy.game_state.campaign.bodies = {str(int(a.seed)): source.game_state.campaign.bodies[a.id].duplicate(true)}
	legacy.regions_by_world = {str(int(a.seed)): source.regions_by_body[a.id].duplicate(true)}
	legacy.erase("regions_by_body")
	var old: String = Atomic.stringify(legacy, "")
	var migrated: Dictionary = Registry.upgrade_save(legacy)
	_expect(migrated.ok and Atomic.stringify(legacy, "") == old, "Legacy seed layout failed or changed source")
	if migrated.ok:
		_expect(migrated.data.schema == 11 and migrated.data.regions_by_body.has(a.id) and not migrated.data.has("regions_by_world"), "Legacy source did not acquire body-ID layout")
	var ambiguous: Dictionary = source.duplicate(true)
	ambiguous.schema = 8
	ambiguous.regions_by_world = {str(int(a.seed)): {"world_seed": a.seed, "regions": {}}}
	ambiguous.erase("regions_by_body")
	var ambiguous_before: String = Atomic.stringify(ambiguous, "")
	_expect(not Registry.upgrade_save(ambiguous).ok and Atomic.stringify(ambiguous, "") == ambiguous_before, "Same-seed cross-system legacy region ownership was guessed")
	var mismatch: Dictionary = source.duplicate(true)
	mismatch.regions_by_body[a.id].body_id = b.id
	_expect(not Registry.upgrade_save(mismatch).ok, "Body-ID region mismatch was silently remapped")
	var future: Dictionary = current.duplicate(true)
	future.schema = 12
	_expect(saves._has_unsupported_contract(future), "Future envelope was not classified before backup fallback")
	if failures.is_empty(): print("SAVE_SCHEMA10_LAYOUT_PASSED")
	await _finish()
