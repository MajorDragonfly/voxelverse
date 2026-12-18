extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_editor_test")


func _run_editor_test() -> void:
	var packed_scene := load(
		"res://creatures/editor/creature_editor.tscn"
	) as PackedScene
	_expect(packed_scene != null, "Creature Builder scene could not load.")
	if packed_scene == null:
		_finish()
		return
	var editor := packed_scene.instantiate()
	_expect(editor != null, "Creature Builder scene could not instantiate.")
	if editor == null:
		_finish()
		return
	root.add_child(editor)
	for _frame in range(12):
		await process_frame

	var toolbar := editor.find_child(
		"CreatureBuilderV7Toolbar",
		true,
		false
	)
	_expect(toolbar != null, "Creature Builder V7 toolbar was not created.")
	var blueprint_value: Variant = editor.get("blueprint")
	_expect(blueprint_value is Dictionary, "Editor blueprint is not a dictionary.")
	if blueprint_value is Dictionary:
		var blueprint: Dictionary = blueprint_value
		_expect(
			int(blueprint.get("assembly", {}).get("schema", 0)) == 7,
			"Editor did not migrate to assembly schema V7."
		)
		for forbidden_field in [
			"generation",
			"genes",
			"genome",
			"genetics",
			"mutation",
			"lineage",
		]:
			_expect(
				not blueprint.has(forbidden_field),
				"Editor runtime still contains forbidden field: %s"
				% forbidden_field
			)

	if editor.has_method("_toggle_surface_snap"):
		editor.call("_toggle_surface_snap")
		await process_frame
		editor.call("_toggle_surface_snap")
		await process_frame
	else:
		_failures.append("Creature Builder has no surface-snap action.")

	await _drag_and_remove(editor)
	editor.queue_free()
	await process_frame
	_finish()


func _drag_and_remove(editor: Node) -> void:
	editor._set_mode("parts")
	await process_frame
	var initial: Dictionary = editor.blueprint.duplicate(true)
	for id: String in ["eyes_beady", "legs_stubby"]:
		var socket: Dictionary = editor._preview.center_socket(3)
		var pixel: Vector2 = editor._camera.unproject_position(editor._preview.to_global(socket.position + Vector3.UP * 0.025))
		var size_before: int = editor.blueprint.parts.size()
		var shown: bool = editor.preview_drop(id, pixel)
		_expect(shown and is_instance_valid(editor._drag_model) and not editor._drag_mirror.visible, "No single preview for " + id)
		_expect(editor.blueprint.parts.size() == size_before, "Preview committed a part")
		if not shown: continue
		editor.drop_part(id, pixel)
		var index: int = editor.selected_part_index
		if index < 0:
			_expect(false, "Cannot drop " + id)
			continue
		var part: Dictionary = editor.blueprint.parts[index]
		_expect(not part.mirrored and part.center_locked and is_zero_approx(part.position.x), "Part did not merge on the seam")
		editor._place_on_hit(index, {"position": Vector3(0.5, 0, 0), "t": 0.5, "drop": true})
		_expect(part.mirrored and not part.center_locked, "Part did not split outside the seam")
		editor._place_on_hit(index, {"position": Vector3(0.018, 0, 0), "t": 0.5, "drop": true})
		_expect(not part.mirrored and part.center_locked, "Near-centre drop did not merge")
		editor._quick_remove.pressed.emit()
		_expect(editor.blueprint.parts.size() == size_before, "Quick removal failed")
		editor._undo_edit()
		_expect(editor.blueprint.parts.size() == size_before + 1, "Quick removal cannot be undone")
		editor._undo_edit()
		await process_frame
	editor.blueprint = initial.duplicate(true)
	for category: String in ["mouth", "legs"]:
		editor.blueprint.parts = initial.parts.filter(func(part): return part.category != category)
		editor._save_blueprint()
		_expect(not editor._last_save_ok and editor.current_category == category, "Invalid anatomy passed: " + category)
	editor.blueprint = initial
	_expect(editor.missing_anatomy().is_empty(), "Valid template could not finish")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("Creature Editor V7 runtime test passed.")
		await preload("res://core/runtime_shutdown.gd").finish(self, 0)
		return
	for failure in _failures:
		push_error(failure)
	await preload("res://core/runtime_shutdown.gd").finish(self, 1)
