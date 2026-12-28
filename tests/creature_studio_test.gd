extends SceneTree

const Assembly = preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const Spine = preload("res://creatures/editor/creature_spine_profile.gd")
const Anatomy = preload("res://creatures/editor/creature_anatomy.gd")
const Surface = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Voxels = preload("res://creatures/editor/creature_voxel_mesh.gd")
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_voxel_contract()
	_check_coat()
	var blueprint: Dictionary = Assembly.create_default()
	Anatomy.reset_all_anchors(blueprint)
	var ids: Array = blueprint["parts"].map(func(p: Dictionary) -> String: return str(p["uid"]))
	Spine.move_knot(blueprint, 2, 0.05, 0.7)
	Spine.move_knot(blueprint, 3, -100.0, 0.0)
	var segments: Array = Spine.get_segments(blueprint)
	for index in range(1, 7):
		_expect(float(segments[index]["t"]) - float(segments[index - 1]["t"]) >= Spine.MIN_KNOT_GAP - 0.0001, "Spine knots crossed.")
	blueprint["appearance"] = {"base_color": "78bd9f", "accent_color": "31586e"}
	_expect(Assembly.save_to_file(blueprint, "user://studio_roundtrip.json") == OK, "Saving shaped design failed.")
	var loaded: Dictionary = Assembly.load_from_file("user://studio_roundtrip.json")
	_expect(is_equal_approx(float(Spine.get_segment(loaded, 2)["t"]), float(segments[2]["t"])), "Longitudinal shaping lost during reload.")
	_expect(loaded.get("appearance", {}) == blueprint["appearance"], "Custom colors lost during reload.")
	_expect(loaded["parts"].map(func(p: Dictionary) -> String: return str(p["uid"])) == ids, "Editing changed part identities.")
	var preview := Preview.new()
	root.add_child(preview)
	preview.set_editor_state(loaded, -1, -1, false)
	var skin: MeshInstance3D = preview.get_node_or_null("BodyV4/SculptedSkin")
	_expect(skin != null, "Editable voxel skin is absent.")
	if skin != null:
		_check_cubic_faces(skin.mesh)
		_check_body_shell(skin.mesh)
		var cells: Dictionary = skin.mesh.get_meta("voxel_cells", {})
		_expect(not cells.is_empty(), "Voxel body cannot be picked for part placement.")
		for cell: Vector3i in cells:
			_expect(cells.has(Vector3i(-cell.x - 1, cell.y, cell.z)), "Voxelization broke body symmetry.")
	for piece: MeshInstance3D in preview.find_children("*", "MeshInstance3D", true, false):
		_expect(piece.mesh is ArrayMesh, "Smooth primitive remains in the active creature.")
	var geometry: int = _geometry_count(preview)
	_expect(geometry < 100, "Default sculpted creature exceeded 100 geometry nodes.")
	for child in preview.get_children():
		if child is Node3D and child.has_meta("creature_part_index"):
			var part: Dictionary = loaded["parts"][int(child.get_meta("creature_part_index"))]
			var anchor: Vector3 = Anatomy.get_anchor_position(loaded, part)
			_expect(is_equal_approx(child.position.y, anchor.y) and is_equal_approx(child.position.z, anchor.z), "Attachment was deformed twice.")
	var before: String = JSON.stringify(loaded)
	preview.set_motion("walk")
	preview._motion.sample("walk", 0.42)
	var has_knee: bool = not preview.find_children("RuntimeKneePivot", "Node3D", true, false).is_empty()
	_expect(has_knee, "Walking preview has no articulated knee.")
	preview.set_motion("edit")
	_expect(JSON.stringify(loaded) == before, "Motion preview mutated the design.")
	preview.free()
	_check_starter()
	for pair_count: int in [2, 3]:
		var many: Dictionary = Assembly.create_default()
		for index in range(pair_count - 1):
			Assembly.BaseBlueprint.add_part(many, "legs_walker")
		Anatomy.reset_all_anchors(many)
		var walker := Preview.new()
		root.add_child(walker)
		walker.set_editor_state(many, -1, -1, false)
		walker.set_motion("walk")
		_expect(walker._motion._legs.size() == pair_count * 2, "Multi-legged gait lost a mirrored limb.")
		walker._motion.sample("walk", 0.15)
		var foot: Node3D = walker._motion._legs[0]["foot"]
		var first: Vector3 = foot.global_position
		walker._motion.sample("walk", 0.60)
		_expect(foot.global_position.is_finite() and not foot.global_position.is_equal_approx(first), "Four/six-legged gait did not move its foot.")
		walker.free()
	root.size = Vector2i(1280, 720)
	var scene: PackedScene = load("res://creatures/editor/creature_editor.tscn")
	var editor: Node = scene.instantiate()
	root.add_child(editor)
	for frame in range(14):
		await process_frame
	_expect(editor.find_child("CreatureCanvas", true, false) != null, "Workshop input canvas missing.")
	_expect(editor.find_child("Card_body_balanced_core", true, false) != null, "Visual part palette missing.")
	# Route actual GUI events through the viewport, including a control over
	# the 3D canvas. Calling a handler directly would miss mouse-filter bugs.
	var part_tab: Control = editor.get("_mode_buttons")["parts"]
	await _click(part_tab.get_global_rect().get_center())
	_expect(str(editor.get("_studio_mode")) == "parts", "The Parts tab is not clickable through the GUI.")
	for frame in 6: await process_frame
	await _check_grid_drag(editor)
	await _click(editor.get("_mode_buttons")["body"].get_global_rect().get_center())
	_expect(str(editor.get("_studio_mode")) == "body", "The Body tab is not clickable through the GUI.")
	_check_orbit(editor)
	await _check_direct_sculpt(editor)
	editor.call("_apply_body_preset", "grazer")
	var shaped: Dictionary = editor.get("blueprint").duplicate(true)
	_expect(float(shaped["body"]["spine_length_scale"]) > 1.3, "Long-neck preset did not shape the body.")
	editor.set("selected_body_segment", 2)
	editor.call("_begin_gesture")
	for value in [0.8, 1.0, 1.2, 1.4]:
		editor.call("_change_shape", value, "width_scale")
	editor.call("_end_gesture")
	editor.call("_undo_edit")
	_expect(is_equal_approx(float(Spine.get_segment(editor.get("blueprint"), 2)["width_scale"]), float(Spine.get_segment(shaped, 2)["width_scale"])), "A drag required more than one undo.")
	editor.call("_redo_edit")
	_expect(is_equal_approx(float(Spine.get_segment(editor.get("blueprint"), 2)["width_scale"]), 1.4), "Redo did not restore the entire drag.")
	editor.call("_save_blueprint")
	_expect(bool(editor.get("_last_save_ok")), "Editor save failed.")
	_expect(bool(editor.get("_history").call("can_undo")), "Saving cleared undo history.")
	var saved_revision: int = Assembly.get_revision(editor.get("blueprint"))
	editor.call("_undo_edit")
	editor.call("_save_blueprint")
	_expect(Assembly.get_revision(editor.get("blueprint")) == saved_revision + 1, "Saving after undo reused an existing design revision.")
	var count: int = editor.get("blueprint")["parts"].size()
	editor.call("_set_mode", "parts")
	editor.call("drop_part", "eyes_beady", Vector2(2, 2))
	_expect(editor.get("blueprint")["parts"].size() == count, "Dropping outside the body created a part.")
	var camera: Camera3D = editor.get("_camera")
	var visual: Node3D = editor.get("_preview")
	var section: Dictionary = Surface.section(editor.get("blueprint"), 0.5)
	var body_point: Vector2 = camera.unproject_position(visual.to_global(section["center"]))
	_expect(bool(editor.call("can_drop_part", "eyes_beady", body_point)), "A visible body cannot receive parts.")
	editor.call("drop_part", "eyes_beady", body_point)
	_expect(editor.get("blueprint")["parts"].size() == count + 1, "Dropping a discovered part on the body failed.")
	if editor.get("blueprint")["parts"].size() == count + 1:
		_expect(bool(editor.get("blueprint")["parts"][-1]["mirrored"]), "A new paired part ignored symmetry.")
		editor.call("_toggle_surface_snap")
		var moving_part: Dictionary = editor.get("blueprint")["parts"][-1]
		var previous: Vector3 = moving_part["position"]
		editor.call("_move_part_to_cursor", body_point + Vector2(25, -90))
		_expect(not moving_part["position"].is_equal_approx(previous), "Turning off snapping did not allow manual movement.")
		var manual: Vector3 = moving_part["manual_offset"]
		Assembly.save_to_file(editor.get("blueprint"), "user://studio_free_part.json")
		var restored: Dictionary = Assembly.load_from_file("user://studio_free_part.json")
		editor.AttachmentNormalizerV7.normalize(restored)
		_expect(Assembly.BaseBlueprint._as_vector3(restored["parts"][-1]["manual_offset"]).is_equal_approx(manual), "Free part placement did not survive normalization and reload.")
	var design_before_preview: String = JSON.stringify(editor.get("blueprint"))
	editor.call("_set_mode", "test")
	editor.call("_choose_motion", "run")
	for frame in range(4):
		await process_frame
	_expect(JSON.stringify(editor.get("blueprint")) == design_before_preview, "Testing a creature changed its blueprint.")
	editor.free()
	await process_frame
	for failure in _failures:
		push_error(failure)
	if _failures.is_empty():
		print("Creature studio test passed: cubic exposed faces, voxel picking, knot constraints, persistence, identities, skin/anchors, motion, undo/redo and safe drops. Geometry nodes: ", geometry)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if _failures.is_empty() else 1)


func _check_coat() -> void:
	var original := Assembly.create_default()
	var copy := original.duplicate(true)
	var input := Surface.capture_skin(original)
	_expect(input.pattern == "river" and original == copy, "Natural coat changed the saved design.")
	# A fixed catalog part picks up the coat only when worn on the body.
	var catalog := Node3D.new()
	var worn := Node3D.new()
	var part := {"category": "tail", "part_revision": 1}
	Preview.PartGeometry.build(catalog, {"id": "tail_balance"}, part, original)
	Preview.PartGeometry.build(worn, {"id": "tail_balance"}, part, original, true)
	var tip: MeshInstance3D = worn.get_node("TailPoint")
	var plain_tip: MeshInstance3D = catalog.get_node("TailPoint")
	_expect(tip.material_override.albedo_color.is_equal_approx(Color("ffdfa0")), "Assembled tail lost the natural tip.")
	_expect(plain_tip.material_override.albedo_color != tip.material_override.albedo_color and original == copy, "Natural coat escaped into the catalog.")
	worn.free()
	catalog.free()
	var custom := original.duplicate(true)
	custom.appearance["base_color"] = "407d97"
	var painted := Surface.capture_skin(custom)
	_expect(painted.pattern == "plain" and painted.palette[0].is_equal_approx(Color("407d97")), "Custom dye was replaced.")
	var plain := Surface.skin_data(painted)
	var decorated := Surface.skin_data(input)
	_expect(plain.vertices == decorated.vertices and plain.normals == decorated.normals and plain.indices == decorated.indices, "Coat displaced a socket or changed the body mesh.")
	_expect(plain.colors != decorated.colors, "Default coat not applied.")
	for paint in ["paint_forest_spots", "paint_sand_stripes", "paint_warning_marks", "paint_crystal_bloom"]:
		var wild := original.duplicate(true)
		Assembly.BaseBlueprint.set_paint_part(wild, paint)
		var pattern := Surface.capture_skin(wild)
		var full := Surface.skin_data(pattern)
		pattern.paint_intensity = 0.0
		var bare := Surface.skin_data(pattern)
		_expect(full.colors != bare.colors and full.vertices == bare.vertices, "Colour strength changed geometry or failed on " + paint)
	var starter := preload("res://assembly/exchange/creature_start_templates.gd").standard_form()
	var resident := preload("res://world/home_group/home_companion.gd").new()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(resident)
	resident.setup(holder, {"id":"check", "name":"Test", "position":[0,0,0]}, starter, 0)
	resident.set_physics_process(false)
	var preview := resident.get_node("CreatureRuntimeVisual/BlueprintCreatureVisual") as Node3D
	var sole := preview.position.y + float(preview.get_meta("ground_y")) * preview.scale.y
	_expect(absf(sole - 0.015) < 0.001, "Companion feet are offset from the same-species floor.")
	holder.free()

func _check_voxel_contract() -> void:
	var adjacent: Dictionary = {Vector3i.ZERO: Color.WHITE, Vector3i.RIGHT: Color.RED}
	var mesh: ArrayMesh = Voxels.from_cells(adjacent, 1.0, true)
	var arrays: Array = mesh.surface_get_arrays(0)
	_expect(arrays[Mesh.ARRAY_INDEX].size() == 60, "Two adjacent voxels must expose ten faces; internal faces leaked.")
	_check_cubic_faces(mesh)
	var hit: Dictionary = Voxels.raycast(mesh, Vector3(5, 0.5, 0.5), Vector3.LEFT)
	_expect(not hit.is_empty(), "A visible voxel face cannot receive a part.")
	if not hit.is_empty():
		_expect(hit["position"].is_equal_approx(Vector3(2, 0.5, 0.5)) and hit["normal"] == Vector3.RIGHT, "Voxel picking missed the first visible face.")
	var reverse: Dictionary = Voxels.raycast(mesh, Vector3(-5, 0.5, 0.5), Vector3.RIGHT)
	_expect(not reverse.is_empty() and reverse.get("normal") == Vector3.LEFT, "Picking from the opposite side failed.")
	_expect(Voxels.raycast(mesh, Vector3(5, 1.1, 0.5), Vector3.LEFT).is_empty(), "Empty space next to a voxel accepted a part.")
	var gap: ArrayMesh = Voxels.from_cells({Vector3i.ZERO: Color.WHITE, Vector3i(2, 0, 0): Color.RED}, 1.0, true)
	_expect(Voxels.raycast(gap, Vector3(1.5, 5, 0.5), Vector3.DOWN).is_empty(), "An empty cell inside the body bounds accepted a part.")
	for kind: String in ["ellipsoid", "capsule", "cone"]:
		_check_cubic_faces(Voxels.primitive(Vector3(0.25, 0.8, 0.25), kind))
	# Thin, vertically displaced rows and capped long designs must use the
	# same surface as the exhaustive mesher, including their inside corners.
	var thin: Dictionary = Assembly.create_default()
	Spine.set_body_length_scale(thin, Spine.MAX_BODY_LENGTH_SCALE)
	for index in range(7):
		Spine.set_segment(thin, index, {"width_scale": 0.22 if index % 2 == 0 else 1.3,
			"height_scale": 0.22 if index % 2 == 0 else 1.3, "y_offset": float(index % 3) * 0.43})
	var skin: ArrayMesh = Surface.build_skin(thin)
	_check_body_shell(skin)
	var size: Vector3 = skin.get_aabb().size / float(skin.get_meta("voxel_size"))
	_expect(maxf(size.x, maxf(size.y, size.z)) <= 130.0, "Extreme sculpt exceeded the bounded voxel grid.")
	var cells: Dictionary = skin.get_meta("voxel_cells", {})
	var interior_cell := Vector3i(-1, 0, 0)
	if cells.has(interior_cell):
		var inside: Vector3 = (Vector3(interior_cell) + Vector3.ONE * 0.5) * float(skin.get_meta("voxel_size"))
		_expect(not Voxels.raycast(skin, inside, Vector3.RIGHT).is_empty(), "Surface optimization discarded solid occupancy used by picking.")


func _check_body_shell(mesh: ArrayMesh) -> void:
	var reference: ArrayMesh = Voxels.from_cells(mesh.get_meta("voxel_cells", {}), float(mesh.get_meta("voxel_size")))
	var actual: Array = mesh.surface_get_arrays(0)
	var expected: Array = reference.surface_get_arrays(0)
	_expect(actual[Mesh.ARRAY_VERTEX] == expected[Mesh.ARRAY_VERTEX], "Row boundary optimization changed visible body faces.")
	_expect(actual[Mesh.ARRAY_INDEX] == expected[Mesh.ARRAY_INDEX], "Row boundary optimization leaked or lost triangles.")
	_expect(actual[Mesh.ARRAY_COLOR] == expected[Mesh.ARRAY_COLOR], "Row boundary optimization exposed unpainted interior cells.")


func _check_cubic_faces(mesh: ArrayMesh) -> void:
	_expect(mesh.get_surface_count() == 1, "Voxel piece must be a single visible mesh surface.")
	if mesh.get_surface_count() != 1:
		return
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var step: float = float(mesh.get_meta("voxel_size"))
	var aligned: bool = true
	var flat: bool = true
	var winding: bool = true
	for index in range(vertices.size()):
		var grid: Vector3 = vertices[index] / step
		aligned = aligned and grid.distance_to(grid.round()) < 0.0001
		var normal: Vector3 = normals[index]
		# Godot packs normals into octahedral 16-bit values. Reading the mesh
		# back introduces tiny off-axis errors even for exact unit-axis input.
		flat = flat and normal.round().length_squared() == 1.0 and normal.distance_to(normal.round()) < 0.0001
		flat = flat and colors[index].is_equal_approx(colors[index - index % 4])
	for index in range(0, indices.size(), 3):
		var a: int = indices[index]
		var actual: Vector3 = (vertices[indices[index + 2]] - vertices[a]).cross(vertices[indices[index + 1]] - vertices[a]).normalized()
		winding = winding and actual.dot(normals[a]) > 0.99
	_expect(aligned, "Creature faces are off the equal-sized cubic lattice.")
	_expect(flat, "Voxel faces have interpolated normals or color gradients.")
	_expect(winding, "Voxel faces are inside-out or degenerate.")


func _geometry_count(node: Node) -> int:
	var count: int = 1 if node is GeometryInstance3D else 0
	for child in node.get_children():
		count += _geometry_count(child)
	return count


func _check_grid_drag(editor: Node) -> void:
	var tile: Button = editor.find_child("Card_eyes_beady", true, false)
	_expect(is_instance_valid(tile) and tile.is_visible_in_tree() and not tile.disabled, "No available eye in the initial parts grid")
	if not is_instance_valid(tile): return
	var original: Dictionary = editor.blueprint.duplicate(true)
	var start := tile.get_global_rect().get_center()
	root.warp_mouse(start)
	var hover := InputEventMouseMotion.new()
	hover.position = start
	hover.global_position = start
	root.push_input(hover, true)
	for frame in 3: await process_frame
	_expect(editor._part_note.visible and editor._hint_target == tile, "Pointer did not reveal the actual tile hint")
	_pointer(start, true)
	_motion(start, Vector2(32, 0))
	await process_frame
	_expect(root.gui_is_dragging() and not editor._part_note.visible, "Part note intercepted a drag")
	var section: Dictionary = Surface.section(editor.blueprint, 0.5)
	var target: Vector2 = editor._camera.unproject_position(editor._preview.to_global(section.center))
	# Drop acceptance reads the window pointer. push_input alone moves only
	# the hovered Control, so also supply native window coordinates headless.
	root.warp_mouse(target)
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * target
	motion.global_position = motion.position + Vector2(root.position)
	motion.relative = root.get_final_transform().basis_xform(target - start - Vector2(32, 0))
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(motion)
	await process_frame
	_motion(target - Vector2.RIGHT, Vector2.RIGHT)
	await process_frame
	_pointer(target, false)
	for frame in 3: await process_frame
	_expect(not root.gui_is_dragging() and editor.blueprint.parts.size() == original.parts.size() + 1 and editor.blueprint.parts.back().part_id == "eyes_beady", "Grid-to-model drag failed or added the part twice")
	if editor.blueprint != original:
		editor._undo_edit()
		_expect(editor.blueprint == original, "One undo did not restore the pre-drag creature")


func _click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		_pointer(position, pressed)
		await process_frame


func _pointer(position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	# Coordinates are already local, even with display scaling.
	root.push_input(event, true)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _check_starter() -> void:
	var fresh := Assembly.create_starter()
	var plain := Assembly.create_default()
	_expect(fresh.appearance.skin_type == "fur" and Surface.capture_skin(fresh) != Surface.capture_skin(plain), "Starter coat and profile missing.")
	_expect(Assembly.save_to_file(fresh, "user://studio_starter.json") == OK, "Starter save failed.")
	var restored := Assembly.load_from_file("user://studio_starter.json")
	_expect(restored.appearance == fresh.appearance and restored.parts.size() == plain.parts.size(), "Starter lost its coat or added parts.")
	for i in plain.parts.size():
		var part: Dictionary = restored.parts[i]
		_expect(part.part_id == plain.parts[i].part_id, "New design bypassed progression.")
		_expect(Assembly.BaseBlueprint.get_part_shape(part).is_equal_approx(Assembly.BaseBlueprint.get_part_shape(fresh.parts[i])), "Starter proportions lost on reload.")
		_expect(Assembly.BaseBlueprint._as_vector3(part.position).is_equal_approx(Anatomy.get_anchor_position(restored, part)), "Starter has a detached part.")
	var mouths := preload("res://creatures/editor/creature_mouth_surface_v2.gd")
	var card := mouths.meshes("mouth_grazer", Color.WHITE, Color.BLACK, Color.WHITE, Vector3.ONE, 1, 0, true)
	var full := mouths.meshes("mouth_grazer", Color.WHITE, Color.BLACK, Color.WHITE)
	_expect(card[0].get_meta("voxel_size") > full[0].get_meta("voxel_size"), "Palette resolution leaked into the actual mouth.")


func _expect_feet(editor: Node, count: int) -> void:
	var floor_y: float = editor.get_node("SculptingPlinth").global_position.y
	var seen := 0
	for child in editor._preview.get_children():
		if child.get_meta("creature_part_category", "") != "legs" or not child.has_meta("sculpt_limb_rig"): continue
		var sole: Node3D = child.get_meta("sculpt_limb_rig").foot
		_expect(absf(sole.global_position.y - floor_y) < 0.001, "A planted foot left the turntable")
		seen += 1
	_expect(seen == count, "Did not check all feet on the turntable")


func _check_orbit(editor: Node) -> void:
	var original: Dictionary = editor.blueprint.duplicate(true)
	var camera: Camera3D = editor._camera
	for pairs in [1, 2, 3]:
		var design := Assembly.create_default()
		for i in pairs - 1: Assembly.BaseBlueprint.add_part(design, "legs_walker")
		Anatomy.reset_all_anchors(design)
		editor.blueprint = design
		editor._refresh_preview()
		editor._frame_creature()
		editor._set_view(2)
		editor._zoom_camera(-0.4)
		var focus := Vector3(0, editor._focus_y, 0)
		var distance := camera.position.distance_to(focus)
		var start := camera.position
		var before := JSON.stringify(editor.blueprint)
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = true
		event.position = Vector2(220, 160)
		editor.handle_canvas_input(event)
		for delta in [Vector2(0, 130), Vector2(-67, -280), Vector2(163, 300)]:
			var motion := InputEventMouseMotion.new()
			motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
			motion.position = event.position + delta
			motion.relative = delta
			editor.handle_canvas_input(motion)
			_expect_feet(editor, 2 * pairs)
			_expect(editor._preview_pivot.basis.y.is_equal_approx(Vector3.UP), "Orbit tipped the creature")
			_expect(camera.position.distance_to(start) > 0.1 and camera.position.y > focus.y, "Vertical drag did not orbit above the stage")
			_expect(is_equal_approx(distance, camera.position.distance_to(focus)), "Orbit changed zoom")
			_expect(camera.basis.z.dot((camera.position - focus).normalized()) > 0.9999, "Camera lost its focus")
		event.pressed = false
		editor.handle_canvas_input(event)
		_expect(not is_equal_approx(editor._preview_pivot.rotation.y, PI / 2.0), "Horizontal orbit was lost")
		editor._set_view(2)
		_expect(camera.position.distance_to(start) < 0.001 and JSON.stringify(editor.blueprint) == before, "Resetting the angle lost zoom or edited the blueprint")
	editor.blueprint = original
	editor._refresh_preview()
	editor._frame_creature()


func _check_direct_sculpt(editor: Node) -> void:
	var before_view := JSON.stringify(editor.blueprint)
	var camera: Camera3D = editor._camera
	var preview: Node3D = editor._preview
	editor._set_view(2)
	var distance := camera.position.length()
	editor._zoom_camera(-0.4)
	_expect(camera.position.length() < distance, "Zoom did not move the camera.")
	editor._frame_creature()
	_expect(JSON.stringify(editor.blueprint) == before_view, "Changing the camera edited the design.")
	_expect(editor._shortcuts.get_child_count() == 6, "Missing body silhouettes.")
	var point := camera.unproject_position(preview.to_global(Surface.section(editor.blueprint, 0.5).center))
	_expect(not editor._surface_hit(point).is_empty() and editor._pick_spine_segment(point) < 0, "Test must start on skin away from the handles.")
	var depth: int = editor._history._undo_stack.size()
	var full_size: float = preview.get_node("BodyV4/SculptedSkin").mesh.get_meta("voxel_size")
	_pointer(point, true)
	_motion(point, Vector2(1, -1))
	_expect(editor._drag_spine >= 0 and not preview.transient and editor._history._undo_stack.size() == depth, "Click jitter moved the spine.")
	_motion(point + Vector2(1, -1), Vector2(0, -23))
	_expect(preview.transient and preview.get_node("BodyV4/SculptedSkin").mesh.get_meta("voxel_size") > full_size, "Dragging the skin did not use the light preview.")
	_motion(point + Vector2(1, -24), Vector2(0, -8))
	_expect_feet(editor, editor._preview.find_children("RuntimeFootContact", "Marker3D", true, false).size())
	_pointer(point + Vector2(1, -32), false)
	var shaped: Array = Spine.get_segments(editor.blueprint).duplicate(true)
	_expect(not preview.transient and editor._history._undo_stack.size() == depth + 1, "Release did not commit exactly one gesture.")
	_expect(is_equal_approx(preview.get_node("BodyV4/SculptedSkin").mesh.get_meta("voxel_size"), full_size), "Release kept coarse geometry.")
	editor._undo_edit()
	var reverted := JSON.stringify(editor.blueprint)
	_expect(Spine.get_segments(editor.blueprint) != shaped, "Undo did not reverse the skin drag.")
	_pointer(point, true)
	_motion(point, Vector2(0, 30))
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_pointer(point + Vector2(0, 30), false)
	_expect(not preview.transient and JSON.stringify(editor.blueprint) == reverted and editor._history.can_redo(), "Cancel changed the design or discarded redo.")
	editor._redo_edit()
	_expect(Spine.get_segments(editor.blueprint) == shaped, "Redo after Esc did not restore the committed gesture.")
	editor._undo_edit()
	for i in 3:
		var wheel := InputEventMouseButton.new()
		wheel.position = point
		wheel.global_position = point
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		root.push_input(wheel, true)
		wheel.pressed = false
		root.push_input(wheel, true)
	_expect(preview.transient and editor._history._undo_stack.size() == depth + 1, "Each wheel tick committed a separate drag.")
	await create_timer(0.25).timeout
	_expect(not preview.transient and editor._wheel_target.is_empty(), "Wheel left a draft on screen.")
	editor._undo_edit()
	_expect(JSON.stringify(editor.blueprint) == reverted, "Undo did not reverse the wheel stroke.")
	editor._set_mode("parts")
	for category in ["ears", "wings", "fins", "hands", "feet"]:
		_expect(editor._categories.has(category), "Missing palette category " + category)
	editor._select_part_by_index(0)
	editor._only_available.button_pressed = true
	var first: Node = editor._part_grid.get_child(0)
	for card in editor._part_grid.get_children():
		_expect(card is Button and not card.disabled, "Locked part appeared under available parts.")
	editor._begin_gesture()
	editor._change_part_field(17.0, "rotation", 1)
	_expect(preview.transient, "Part rotation rebuilt the entire preview.")
	for child in preview.get_children():
		if child.get_meta("creature_part_index", -1) == 0:
			_expect(is_equal_approx(child.rotation_degrees.y, 17.0 * float(child.get_meta("creature_part_side"))), "Only one side followed the rotation.")
	editor._end_gesture()
	_expect(not preview.transient and editor._part_grid.get_child(0) == first, "A rotation discarded the palette or left a draft.")
	editor._undo_edit()
	editor._only_available.button_pressed = false
	editor._set_mode("paint")
	var palette_depth: int = editor._history._undo_stack.size()
	_expect(editor._left_panel.find_children("ColorPalette*", "", true, false).is_empty() and editor._left_panel.is_ancestor_of(editor._appearance_panel.skin_choice) and editor._right_panel.is_ancestor_of(editor._appearance_panel.palette), "Color and texture tools duplicated across panes")
	editor._apply_color_palette(2)
	editor._apply_color_palette(2)
	_expect(editor._history._undo_stack.size() == palette_depth + 1 and editor._appearance_panel.palette.selected == 2 and not editor._shortcuts.visible, "Choosing the same swatch twice added an undo step.")
	editor._undo_edit()
	editor._set_mode("body")
	editor._set_view(3)
	await process_frame


func _motion(start: Vector2, delta: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = start + delta
	event.global_position = event.position
	event.relative = delta
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)
