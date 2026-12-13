extends SceneTree
## Exercise the same controls as gameplay, including a real empty autosave.
const Blueprint = preload("res://civilization/buildings/building_blueprint.gd")
const Templates = preload("res://civilization/buildings/templates/building_templates.gd")
const Registry = preload("res://civilization/buildings/building_design_registry.gd")
const Package = preload("res://assembly/exchange/building_blueprint_package.gd")
const Builder = preload("res://civilization/buildings/building_builder.gd")
const RuntimeShutdown = preload("res://core/runtime_shutdown.gd")

var editor: Builder
var failures: Array[String] = []
var checks := 0
var captures := ""


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if condition: return
	failures.append(message)
	push_error(message)


func _frames(count: int = 3) -> void:
	for i in count: await process_frame


func _mouse(point: Vector2, pressed: bool, vertical: bool = false) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	event.shift_pressed = vertical
	root.push_input(event, true)
	await process_frame


func _motion(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)
	await process_frame


func _click(id: String) -> void:
	var button := editor.find_child(id, true, false) as Button
	_expect(button != null and button.is_visible_in_tree() and not button.disabled, "Unavailable action " + id)
	if button == null: return
	var parent: Node = button.get_parent()
	while parent != null:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
			await _frames()
		parent = parent.get_parent()
	await _frames()
	var point: Vector2 = button.get_global_rect().get_center()
	await _motion(point)
	await _mouse(point, true)
	await _mouse(point, false)
	await _frames()


func _capture(id: String) -> void:
	if captures.is_empty(): return
	await _motion(Vector2(15, 23))
	await _frames(6)
	for i in 3:
		RenderingServer.force_draw(false, .016)
		await process_frame
	var image := root.get_texture().get_image()
	_expect(not image.is_empty() and image.save_png(captures.path_join(id + ".png")) == OK, "Capture failed " + id)


func _run() -> void:
	await _frames()
	var args := OS.get_cmdline_user_args()
	if "--capture-dir" in args:
		captures = args[args.find("--capture-dir") + 1]
		DirAccess.make_dir_recursive_absolute(captures)
	root.gui_embed_subwindows = true
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_factor = 1.0
	root.size = Vector2i(1280, 800)
	root.get_node("DisplaySettings").ui_scale = 1.0
	root.get_node("LocaleManager")._apply("de")
	if "--draft-restart" in args:
		var draft := Blueprint.load_autosave()
		_expect(draft.design_id == args[args.find("--draft-restart") + 1] and draft.parts.is_empty()
			and draft.building.type == "smithy", "Empty smithy lost in a fresh process %s %s %d expected %s" % [draft.design_id, draft.building.type, draft.parts.size(), args[args.find("--draft-restart") + 1]])
		await _finish()
		return
	_test_catalog()
	editor = load("res://civilization/buildings/building_builder.tscn").instantiate()
	root.add_child(editor)
	await _frames(12)
	await _gallery()
	await _construct()
	await _blocks()
	await _finish()


func _test_catalog() -> void:
	_expect(Blueprint.create_empty("unknown").is_empty(), "Unknown building silently retyped")
	for kind: String in Blueprint.BUILDING_TYPES:
		var entries := Templates.studio_entries(kind)
		_expect(entries.size() == 2, kind + " must have two editable examples")
		var ids := {}
		for entry: Dictionary in entries:
			var design := Templates.create_copy(entry.id)
			_expect(design.building.type == kind and Blueprint.validate(design).is_empty(), "Wrong use " + entry.id)
			ids[design.metadata.source_template.design_id] = true
			var exported := Package.export_blueprint(design)
			_expect(exported.ok and Package.inspect(exported.package).preview.building.type == kind, "Exchange lost " + kind)
			design.parts.clear()
			_expect(not Templates.load_template(entry.id).parts.is_empty(), "Template changed " + entry.id)
		_expect(ids.size() == 2, "Duplicate styles for " + kind)
		var a := Registry.choose_design(kind, 0)
		var b := Registry.choose_design(kind, 1)
		_expect(a.design_id != b.design_id and a.building.type == kind and b.building.type == kind, "Registry fallback " + kind)
		var blank := Blueprint.create_empty(kind)
		_expect(blank.parts.is_empty() and not Blueprint.validate(blank).is_empty(), "Blank invalid " + kind)
		for check: Dictionary in Blueprint.Requirements.checklist(blank):
			Blueprint.Assembly.add_part(blank, check.suggestion)
		_expect(Blueprint.validate(blank).is_empty(), "Extra restrictions on " + kind)
		for i in blank.parts.size():
			var incomplete: Dictionary = blank.duplicate(true)
			incomplete.parts.remove_at(i)
			_expect(not Blueprint.validate(incomplete).is_empty(), "Missing requirement " + kind)
			_expect(Blueprint.save_design(incomplete).is_empty() and not Package.export_blueprint(incomplete).ok, "Incomplete plan published " + kind)
	_expect(Blueprint.list_designs().is_empty(), "Browsing created a saved building")


func _gallery() -> void:
	var initial := editor.blueprint.duplicate(true)
	var draft := Blueprint.Store.read_text(Blueprint.AUTOSAVE_PATH)
	await _click("Studio")
	await _click("Browse_smithy")
	_expect(editor._studio.visible and editor._studio.kind == "smithy", "Type browser did not open")
	await _capture("schmiede")
	await _click("Style1")
	_expect(editor._visual.building_blueprint.metadata.template.id == "building.template.copper", "Second 3D preview did not load")
	_expect(editor.blueprint == initial and draft == Blueprint.Store.read_text(Blueprint.AUTOSAVE_PATH), "Browsing wrote the draft")
	await _click("CancelPreview")
	_expect(not editor._studio.visible and editor.blueprint == initial and not editor._history.can_undo(), "Cancel changed history")
	await _click("Studio")
	if not captures.is_empty():
		for kind: String in Blueprint.BUILDING_TYPES:
			await _click("Browse_" + kind)
			for i in 2:
				await _click("Style%d" % i)
				await _capture(kind + str(i))
	await _click("Browse_harbor")
	await _click("Style1")
	await _click("EditPlan")
	_expect(editor.blueprint.metadata.get("source_template", {}).get("template_id", "") == "building.template.light", "Preview adoption failed")
	_expect(not editor._save_button.disabled and editor.blueprint.revision == 0, "Template is not ready to edit")
	await _capture("hafen")
	editor._undo()
	_expect(editor.blueprint == initial, "Undo of adoption changed original")
	root.get_node("LocaleManager")._apply("en")
	root.size = Vector2i(800, 600)
	await _frames(10)
	await _click("Studio")
	await _click("Browse_smithy")
	_expect(editor._studio._right.get_global_rect().end.x <= root.size.x and editor._studio._styles[0].text == "Ember yard", "Compact EN preview clipped or untranslated")
	await _capture("compact")
	await _click("EmptyPlan")
	_expect(editor.blueprint.building.type == "smithy" and editor.blueprint.parts.is_empty(), "Gallery blank start placed parts")
	root.get_node("LocaleManager")._apply("de")
	root.size = Vector2i(1280, 800)
	await _frames(10)


func _construct() -> void:
	_expect(editor._save_button.disabled and editor._export_button.disabled and Blueprint.load_autosave().parts.is_empty(), "Unfinished draft flags")
	# Match leaving the editor: flush the campaign snapshot before restarting.
	await _click("Autosave")
	var output: Array = []
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/building_workshop_test.gd", "--", "--draft-restart", editor.blueprint.design_id], output, true)
	_expect(status == 0 and "WORKSHOP_PASSED" in "\n".join(output), "Cold restart lost the empty draft %d %s" % [status, "\n".join(output)])
	await _click("Need_body")
	_expect(editor._save_button.disabled and editor.blueprint.parts.size() == 1, "Smithy without a chimney")
	await _capture("entwurf")
	await _click("Need_chimney")
	_expect(not editor._save_button.disabled and editor.blueprint.parts[1].part_id == "utility_chimney", "Smithy minimum")
	editor._delete_selected()
	_expect(editor._save_button.disabled and editor._export_button.disabled, "Removing a chimney kept the plan ready")
	editor._undo()
	_expect(not editor._save_button.disabled, "Undo lost the chimney")
	await _click("Save")
	var saved := editor.blueprint.duplicate(true)
	var path := Blueprint.get_design_path(Blueprint._slugify(saved.name) + ".json")
	_expect(saved.revision == 1 and Blueprint.load_from_file(path).design_id == saved.design_id, "Save and reload")
	await _click("New")
	_expect(editor.blueprint.parts.is_empty() and editor.blueprint.design_id != saved.design_id, "New reused the previous building")
	editor._on_type_selected(Blueprint.BUILDING_TYPES.find("residential"))
	await _click("Need_body")
	_expect(editor._save_button.disabled, "House without an entrance")
	await _click("Need_door")
	_expect(not editor._save_button.disabled and editor.blueprint.parts.size() == 2, "Door should suffice")
	editor._name_edit.text = saved.name
	editor._save_design()
	_expect(editor.blueprint.revision == 0 and Blueprint.load_from_file(path).design_id == saved.design_id, "Free build replaced another design")
	editor._select_part(-1)
	var start: Vector3 = editor.blueprint.parts[1].position
	var point: Vector2 = editor._camera.unproject_position(start + Vector3(0, 1, -.1))
	for vertical: bool in [false, true]:
		await _motion(point)
		await _mouse(point, true, vertical)
		_expect(editor.selected_part_index == 1, "Picking did not hit the door")
		var end: Vector2 = point + (Vector2(0, -39) if vertical else Vector2(57, 0))
		await _motion(point.lerp(end, .5))
		await _motion(end)
		await _mouse(end, false)
		var position: Vector3 = editor.blueprint.parts[1].position
		_expect(not start.is_equal_approx(position) and (position.y != start.y) == vertical, "Drag used the wrong plane")
		editor._undo()
		_expect(editor.blueprint.parts[1].position == start, "One drag needs one undo")
	editor._on_type_selected(Blueprint.BUILDING_TYPES.find("smithy"))
	_expect(editor._save_button.disabled and editor.blueprint.parts.size() == 2, "Retyping failed to recompute requirements")
	editor._undo()
	_expect(not editor._save_button.disabled and editor.blueprint.building.type == "residential", "Type undo")
	await _click("Load")
	_expect(editor.blueprint == saved and editor.blueprint.building.type == "smithy", "Reload changed saved design")


func _finish() -> void:
	if failures.is_empty(): print("WORKSHOP_PASSED checks=", checks)
	await RuntimeShutdown.finish(self, 0 if failures.is_empty() else 1)


func _place(point: Vector3) -> void:
	var pixel := editor._camera.unproject_position(point)
	await _motion(pixel)
	_expect(editor._brush.cursor.visible, "No voxel preview under the mouse")
	await _mouse(pixel, true)
	await _mouse(pixel, false)
	await _frames()


func _blocks() -> void:
	await _click("New")
	editor._on_type_selected(Blueprint.BUILDING_TYPES.find("residential"))
	await _click("Blocks")
	await _click("Block_block_timber")
	await _click("Edge100")
	await _place(Vector3(.5, 0, .5))
	_expect(editor.blueprint.parts.size() == 1 and editor.blueprint.parts[0].part_id == "block_timber", "First hand-laid block")
	if editor.blueprint.parts.size() != 1: return
	_expect(editor.blueprint.parts[0].position == Vector3(.5, 0, .5), "Ground block at wrong grid location")
	await _click("Block_block_brick")
	await _place(Vector3(.5, 1, .5))
	_expect(editor.blueprint.parts.size() == 2 and editor.blueprint.parts[1].position == Vector3(.5, 1, .5), "Stacking")
	if editor.blueprint.parts.size() != 2: return
	_expect(editor._save_button.disabled, "Hand-built house without door")
	await _click("Edge50")
	await _place(Vector3(.75, 1.75, 0))
	_expect(editor.blueprint.parts.size() == 3 and editor.blueprint.parts[2].scale == Vector3.ONE * .5
		and editor.blueprint.parts[2].position == Vector3(.75, 1.5, -.25), "Side face half-block snap")
	var pixel := editor._camera.unproject_position(Vector3(.75, 1.75, -.5))
	for press: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_RIGHT
		button.pressed = press
		button.position = pixel
		root.push_input(button, true)
		await _frames()
	_expect(editor.blueprint.parts.size() == 2, "Right-click did not remove the targeted block")
	editor._undo()
	_expect(editor.blueprint.parts.size() == 3, "Undo block removal")
	editor._redo()
	await _click("Edge100")
	await _click("Block_block_plaster")
	await _place(Vector3(-.5, 0, .5))
	await _place(Vector3(-.5, 1, .5))
	await _capture("blockbau")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	root.push_input(key, true)
	await _frames()
	_expect(not editor._brush.visible and not editor._brush.cursor.visible, "Escape did not leave the block tool")
	await _click("Need_door")
	_expect(not editor._save_button.disabled and Blueprint.validate(editor.blueprint).is_empty(), "Modular wall rejected as structure")
	_expect(not editor.blueprint.parts.any(func(p): return p.part_id.begins_with("mass_")), "House forced a prefab")
	_expect(Package.export_blueprint(editor.blueprint).ok, "Block package could not be exported")
	await _click("Save")
	var stored := Blueprint.load_from_file(Blueprint.get_design_path(Blueprint._slugify(editor.blueprint.name) + ".json"))
	_expect(not stored.is_empty() and stored.parts == editor.blueprint.parts, "Hand-built house reload")
