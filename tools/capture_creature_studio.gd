extends SceneTree
## Real renderer screenshots of the active editor, not a UI mockup.


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var output: String = "user://creature-studio-review"
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if not arguments.is_empty():
		output = arguments[0]
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1600, 900)
	root.content_scale_size = Vector2i(1600, 900)
	var scene: PackedScene = load("res://creatures/editor/creature_editor.tscn")
	var editor: Node = scene.instantiate()
	root.add_child(editor)
	for frame in range(16):
		await process_frame
	editor.call("_change_color", Color("89bfa0"), "base_color")
	editor.call("_change_color", Color("30566c"), "accent_color")
	var detail_metrics: Array[Dictionary] = []
	for entry in [["round", "body"], ["grazer", "parts"], ["upright", "paint"], ["crawler", "test"]]:
		editor.call("_set_mode", "body")
		editor.call("_apply_body_preset", entry[0])
		detail_metrics.append(_measure_shape_edits(editor, entry[0]))
		editor.call("_set_mode", entry[1])
		if entry[1] == "parts":
			editor.call("_on_category_button_pressed", "eyes")
		if entry[1] == "test":
			editor.call("_choose_motion", "walk")
		for frame in range(20):
			await process_frame
		await RenderingServer.frame_post_draw
		var screenshot: Image = root.get_texture().get_image()
		var error: Error = screenshot.save_png(output.path_join("%s_%s.png" % entry))
		if error != OK:
			push_error("Could not save editor screenshot.")
			await preload("res://core/runtime_shutdown.gd").finish(self, 1)
			return
	var metrics := FileAccess.open(output.path_join("detail_metrics.json"), FileAccess.WRITE)
	metrics.store_string(JSON.stringify({"presets": detail_metrics, "timing": "synchronous editor shape changes, warm part cache; excludes rendering"}, "\t") + "\n")
	metrics.close()
	await _capture_parts(editor, output)
	await _capture_joints(editor, output)
	await _capture_orbit(editor, output)
	await _capture_limb_motion(editor, output)
	editor.free()
	await process_frame
	print("Creature studio rendered review saved to ", output)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0)


func _capture_parts(editor: Node, output: String) -> void:
	var blueprint: Dictionary = editor.AssemblyV7.create_default()
	var rear: int = editor.Blueprint.add_part(blueprint, "legs_stubby")
	var arm: int = editor.Blueprint.add_part(blueprint, "arms_grasping")
	var spikes: int = editor.Blueprint.add_part(blueprint, "spikes_side")
	editor.AnatomyV7.reset_all_anchors(blueprint)
	blueprint["parts"][2]["anchor_t"] = 0.34
	blueprint["parts"][2]["end_part_id"] = "feet_claws"
	blueprint["parts"][rear]["anchor_t"] = 0.72
	blueprint["parts"][rear]["end_part_id"] = "feet_hooves"
	blueprint["parts"][arm]["anchor_t"] = 0.20
	blueprint["parts"][arm]["anchor_vertical"] = 0.10
	blueprint["parts"][arm]["end_part_id"] = "hands_grasp"
	blueprint["parts"][spikes]["anchor_t"] = 0.58
	blueprint["parts"][spikes]["rotation"] = Vector3(10, -15, 18)
	blueprint["parts"][spikes]["shape_scale"] = Vector3(1.2, 1.3, 1)
	editor.SurfaceSocketsV7.apply_symmetry(blueprint, spikes, true)
	editor.set("blueprint", blueprint)
	editor.call("_set_mode", "body")
	editor.call("_apply_body_preset", "grazer")
	editor.call("_set_mode", "parts")
	editor.call("_select_part_by_index", spikes)
	editor.call("_frame_creature")
	await _shot(output, "spike_symmetry")
	editor.call("_select_part_by_index", arm)
	editor.call("_choose_transform_target", 1)
	editor.call("_change_part_field", -28.0, "rotation", 2)
	editor.call("_change_part_field", 1.4, "scale", 0)
	await _shot(output, "hand_controls")
	editor.call("_select_part_by_index", 2)
	editor.call("_choose_transform_target", 1)
	await _shot(output, "four_leg_feet")
	editor.call("_set_mode", "paint")
	editor.call("_apply_color_palette", 2)
	editor.call("_choose_skin_type", 1)
	editor.call("_change_skin_value", 1.0, "skin_strength")
	editor.call("_change_skin_value", 0.6, "skin_scale")
	var scroll: ScrollContainer = editor.get("_inspector").get_parent()
	scroll.scroll_vertical = 0
	await _shot(output, "scales_surface")
	editor.call("_choose_skin_type", 2)
	editor.call("_apply_color_palette", 4)
	await _shot(output, "fur_surface")


func _capture_joints(editor: Node, output: String) -> void:
	editor.call("_set_mode", "parts")
	editor.call("_select_part_by_index", 2)
	editor.call("_choose_transform_target", 0)
	editor.call("_choose_tool", "rotate")
	editor.call("_frame_creature")
	await _shot(output, "rotate_handles")
	editor.call("_choose_tool", "joint")
	editor.call("_change_joint_field", 140.0, "upper", -1)
	editor.call("_change_joint_field", 85.0, "lower", -1)
	editor.call("_change_bend", -55.0, true)
	editor.call("_set_view", 3)
	await _shot(output, "joint_controls")
	for i in editor.blueprint.parts.size():
		if editor.blueprint.parts[i].category != "arms": continue
		editor.call("_select_part_by_index", i)
		editor.call("_choose_tool", "joint")
		editor.call("_change_bend", 72.0)
		editor.call("_set_view", 2)
		editor.set("_gizmo_side", -1.0)
		await _shot(output, "elbow_controls")
		break
	editor.call("_set_view", 3)
	editor.call("_set_mode", "test")
	for entry in [["slope", "walk"], ["steps", "run"]]:
		editor.call("_choose_course", entry[0])
		editor.call("_choose_motion", entry[1])
		editor.call("_toggle_course_pause")
		var preview: Node3D = editor.get("_preview")
		var motion: RefCounted = preview.get("_motion")
		var settings: Dictionary = motion.Gait.parameters(motion.get("_profile"), entry[1] == "run")
		var duration: float = editor.get("_course").call("duration", settings["speed"])
		motion.call("sample", entry[1], duration * 0.5)
		await _shot(output, "%s_%s" % entry)


# Retain the same four-legged animal and orbit the actual camera. The two
# heights reproduce the vertical gesture that used to pitch the turntable.
func _capture_orbit(editor: Node, output: String) -> void:
	editor._set_mode("body")
	for width in [1920, 1280]:
		root.size = Vector2i(width, width * 9 / 16)
		root.content_scale_size = root.size
		root.get_node("DisplaySettings").ui_scale = 1.25 if width == 1920 else 1.0
		for language in ["en", "de"]:
			root.get_node("LocaleManager")._apply(language)
			for i in 4: await process_frame
			editor._frame_creature()
			editor._set_view(2)
			for dy in [100, -190]:
				var button := InputEventMouseButton.new()
				button.button_index = MOUSE_BUTTON_RIGHT
				button.pressed = true
				button.position = Vector2(220, 180)
				editor.handle_canvas_input(button)
				var drag := InputEventMouseMotion.new()
				drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
				drag.relative = Vector2(0, dy)
				drag.position = button.position + drag.relative
				editor.handle_canvas_input(drag)
				button.pressed = false
				editor.handle_canvas_input(button)
				await _shot(output, "stance_%s_%s_%d" % ["high" if dy > 0 else "low", language, width])
				_check_side_clearance(editor)
	editor._frame_creature()


func _check_side_clearance(editor: Node) -> void:
	var left: float = editor._left_panel.get_global_rect().end.x
	var right: float = editor._right_panel.get_global_rect().position.x
	var margin := right - left
	for part: MeshInstance3D in editor._preview.find_children("*", "MeshInstance3D", true, false):
		if not part.is_visible_in_tree() or part.mesh == null: continue
		var bounds := part.mesh.get_aabb()
		for corner in 8:
			var screen: Vector2 = editor._camera.unproject_position(part.to_global(bounds.get_endpoint(corner)))
			margin = minf(margin, minf(screen.x - left, right - screen.x))
	if margin < 4.0: push_error("Workshop side panel clips the fitted model")
	print("Workshop side clearance in pixels ", snappedf(margin, 0.1))


# Use the actual angle slider and the test-course motion sampler. Keeping
# a common clock makes the leg/arm phase relationship directly reviewable.
func _capture_limb_motion(editor: Node, output: String) -> void:
	var design: Dictionary = editor.AssemblyV7.create_default()
	var arm: int = editor.Blueprint.add_part(design, "arms_grasping")
	editor.AnatomyV7.reset_all_anchors(design)
	design.name = "Miro"
	design.appearance.merge(editor.SkinStyle.PALETTES[0], true)
	design.parts[arm].merge({"anchor_t": 0.38, "anchor_vertical": 0.1, "end_part_id": "hands_grasp", "scale": 1.16}, true)
	design.parts[2].merge({"anchor_t": 0.66, "end_part_id": "feet_pads", "scale": 1.32}, true)
	editor.blueprint = design
	editor._set_mode("body")
	editor._apply_body_preset("upright")
	editor._set_mode("parts")
	editor._set_view(3)
	editor._gizmo_side = -1.0
	for width in [1920, 1280]:
		root.size = Vector2i(width, width * 9 / 16)
		root.content_scale_size = root.size
		root.get_node("DisplaySettings").ui_scale = 1.25 if width == 1920 else 1.0
		for language in ["en", "de"]:
			root.get_node("LocaleManager")._apply(language)
			for index in [arm, 2]:
				editor._select_part_by_index(index)
				editor._choose_tool("joint")
				editor._change_bend(62.0 if index == arm else -50.0, true)
				editor._bend.grab_focus()
				await _shot(output, "%s_%s_%d" % ["elbow" if index == arm else "knee", language, width])
	var directory := output.path_join("movement")
	DirAccess.make_dir_recursive_absolute(directory)
	for index in [2, arm]:
		editor._select_part_by_index(index)
		editor._choose_tool("joint")
		for step in 5: await process_frame
		editor._begin_bend()
		for i in 30:
			var t := smoothstep(0.0, 1.0, i / 29.0)
			editor._bend.value = lerpf(6.0, 62.0, t) if index == arm else lerpf(40.0, -50.0, t)
			await _sample_frame(directory, i if index == 2 else i + 30)
		editor._end_gesture()
	editor._set_mode("test")
	editor._choose_course("flat")
	for mode in ["walk", "run"]:
		editor._choose_motion(mode)
		editor._preview.set_process(false)
		for step in 6: await process_frame
		for i in 44:
			var seconds := i / 20.0
			editor._preview._motion.sample(mode, seconds)
			await _sample_frame(directory, i + 60 if mode == "walk" else i + 104)


func _sample_frame(directory: String, index: int) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_jpg(directory.path_join("frame-%03d.jpg" % index), 0.91) != OK:
		push_error("Could not save limb motion frame %d" % index)


func _shot(output: String, name: String) -> void:
	for frame in range(12):
		await process_frame
	await RenderingServer.frame_post_draw
	if root.get_texture().get_image().save_png(output.path_join(name + ".png")) != OK:
		push_error("Could not save parts review: " + name)


func _measure_shape_edits(editor: Node, preset: String) -> Dictionary:
	var selected: int = editor.get("selected_body_segment")
	editor.set("selected_body_segment", 3)
	var original: float = editor.SpineProfile.get_segment(editor.get("blueprint"), 3)["width_scale"]
	var samples: Array[float] = []
	editor.call("_begin_gesture")
	for index in range(7):
		var start: int = Time.get_ticks_usec()
		editor.call("_change_shape", original + float(index + 1) * 0.006, "width_scale")
		samples.append(float(Time.get_ticks_usec() - start) / 1000.0)
	editor.call("_end_gesture")
	editor.call("_undo_edit")
	editor.set("selected_body_segment", selected)
	editor.call("_refresh_preview")
	var preview: Node3D = editor.get("_preview")
	var skin: MeshInstance3D = preview.get_node("BodyV4/SculptedSkin")
	var sorted: Array[float] = samples.duplicate()
	sorted.sort()
	return {"preset": preset, "body_cell_size": skin.mesh.get_meta("voxel_size"),
		"body_voxels": skin.mesh.get_meta("voxel_count"),
		"body_triangles": skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3,
		"edit_samples_ms": samples, "edit_median_ms": sorted[sorted.size() / 2], "edit_max_ms": sorted[-1]}
