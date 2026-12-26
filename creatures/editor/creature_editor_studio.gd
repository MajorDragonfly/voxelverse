extends "res://creatures/editor/creature_editor_v7.gd"
## Active creature workshop. V7 remains the persistence/history contract.

const Forms = preload("res://creatures/editor/creature_workshop_forms.gd")
const StudioPreview = preload("res://creatures/editor/creature_workshop_preview.gd")
const Surface = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Voxels = preload("res://creatures/editor/creature_voxel_mesh.gd")
const PartCard = preload("res://creatures/editor/creature_part_card.gd")
const Canvas = preload("res://creatures/editor/creature_editor_canvas.gd")
const AppearancePanel = preload("res://creatures/editor/creature_appearance_panel.gd")
const AppearanceEdits = preload("res://creatures/editor/creature_appearance_edits.gd")
const SkinStyle = preload("res://creatures/editor/creature_skin_style.gd")
const CATEGORY_NAMES: Dictionary = {"body": "EDITOR_CATEGORY_BODY", "mouth": "EDITOR_CATEGORY_MOUTH", "head": "EDITOR_CATEGORY_HEAD", "eyes": "EDITOR_CATEGORY_EYES", "legs": "EDITOR_CATEGORY_LEGS", "arms": "EDITOR_CATEGORY_ARMS", "feet": "EDITOR_CATEGORY_FEET", "hands": "EDITOR_CATEGORY_HANDS", "tail": "EDITOR_CATEGORY_TAIL", "horns": "EDITOR_CATEGORY_HORNS", "plates": "EDITOR_CATEGORY_PLATES", "spikes": "EDITOR_CATEGORY_SPIKES", "decor": "EDITOR_CATEGORY_DECOR", "fins": "EDITOR_CATEGORY_FINS", "ears": "EDITOR_CATEGORY_EARS", "wings": "EDITOR_CATEGORY_WINGS", "paint": "EDITOR_CATEGORY_PAINT"}
const EditorText = preload("res://creatures/editor/creature_editor_text.gd")
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const METRICS := {"complexity": "EDITOR_SHAPE_POINTS", "speed": "BP_METRIC_SPEED", "attack": "BP_METRIC_ATTACK", "defense": "BP_METRIC_DEFENSE", "perception": "BP_METRIC_PERCEPTION"}
const MINT := Design.SOCIAL
const INK := Design.INK

var _studio_mode: String = "body"
var _canvas: Control
var _header: PanelContainer
var _inspector: VBoxContainer
var _palette_title: Label
var _stage_caption: Label
var _mode_buttons: Dictionary = {}
var _sliders: Dictionary = {}
var _part_list: ItemList
var _base_picker: ColorPickerButton
var _accent_picker: ColorPickerButton
var _syncing_ui: bool = false
var _gesture: bool = false
var _gesture_recorded: bool = false
var _last_save_ok: bool = false
var _saved_fingerprint: String = ""
var _saved_revisions: Dictionary = {}
var _orbiting: bool = false
var _drag_spine: int = -1
var _drag_part: bool = false
var _drag_side: float = 1.0
var _direct_edit: Dictionary = {}
var _grab_offset := Vector2.ZERO
var _drag_cursor := Vector2.ZERO
var _drag_started := false
var _wheel_timer := Timer.new()
var _wheel_target := ""
var _motion_choice: String = "idle"
var _last_mode_category: String = "eyes"
var _part_fields: Dictionary = {}
var _part_controls: VBoxContainer
var _part_target: OptionButton
var _quick_remove: Button
var _drag_model: Node3D
var _drag_model_id := ""
var _drag_mirror: Node3D
var _editing_terminal: bool = false
var _placement_buttons: Dictionary = {}
var _paint_controls: VBoxContainer
var _appearance_panel: VBoxContainer
var _skin_choice: OptionButton
var _paint_fields: Dictionary = {}
var _extra_pickers: Dictionary = {}
var _color_target: OptionButton
var _active_color_field: String = "base_color"
var _status_key: String = ""
var _status_values: Dictionary = {}
var _pane_toggle: Button
var _inspector_open: bool = false
var _compact_workshop: bool = false
var _layout_scale: float = -1.0
var _layout_queued: bool = false
var _status_message: Dictionary = {}
var _fit_frame_key: Array = []
var _view_tools: HBoxContainer
var _focus_y := 0.05
var _framed_elevation := 10.0
var _shortcuts: GridContainer
var _catalogue: VBoxContainer
var _catalogue_scroll: ScrollContainer
var _part_note: PanelContainer
var _hint_target: Button
var _catalogue_hint: Label
var _part_effect: Label
var _browse_all := true
var _metrics: PanelContainer
var _expand_details: Button
var _metric_values: Dictionary = {}
var _collapse_details: Button
var _categories: Array[String] = []
var _palette_key: Array = []
var _only_available: CheckButton


func _ready() -> void:
	_wheel_timer.one_shot = true
	_wheel_timer.timeout.connect(_end_gesture)
	add_child(_wheel_timer)
	super._ready()
	EditorText.bind(_title_label, "text", "EDITOR_TITLE")
	_studio_mode = "body"
	current_category = "body"
	_preview_pivot.rotation_degrees.y = 132.0
	_saved_fingerprint = _fingerprint()
	_saved_revisions[str(blueprint.get("design_id", ""))] = AssemblyV7.get_revision(blueprint)
	_set_mode("body")
	_set_builder_status("EDITOR_WELCOME")
	get_node("/root/LocaleManager").language_changed.connect(_on_workshop_language)
	get_viewport().size_changed.connect(_queue_workshop_layout)
	get_window().focus_exited.connect(_end_gesture)
	_on_workshop_language("")
	call_deferred("_frame_creature")


static func _workshop_horizon() -> Texture2D:
	var sky := Image.create(512, 288, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6127
	for y in range(288):
		var color := Color("102035").lerp(Color("386275"), smoothstep(25.0, 153.0, y))
		color = color.lerp(Color("bd7962"), smoothstep(135.0, 191.0, y))
		sky.fill_rect(Rect2i(0, y, 512, 1), color)
	for i in 135:
		sky.set_pixel(rng.randi_range(0, 511), rng.randi_range(14, 122), Color("87a3af"))
	for layer in 3:
		var tint: Color = [Color("365369"), Color("213e50"), Color("132c39")][layer]
		for x in range(0, 512, 2):
			var ridge := roundi(12.0 * sin(x * 0.045 + layer * 1.8) + 5.0 * sin(x * 0.103) + 2.0 * sin(x * 0.31))
			var y := 174 + layer * 17 + ridge
			sky.fill_rect(Rect2i(x, y, 2, 288 - y), tint)
			if layer > 0 and x % 6 == 0:
				preload("res://ui/frontend/title_headland.gd").pine(sky, x, y + 3, rng.randi_range(8, 28), tint)
	return ImageTexture.create_from_image(sky)


func _build_editor_room() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	# A fixed, low-contrast ridge behind the turntable. The actual creature
	# and its lighting remain three-dimensional when orbiting.
	environment.background_mode = Environment.BG_CANVAS
	environment.background_canvas_max_layer = -1
	var backdrop := CanvasLayer.new()
	backdrop.layer = -1
	add_child(backdrop)
	var dusk := TextureRect.new()
	dusk.texture = _workshop_horizon()
	dusk.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dusk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(dusk)
	dusk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c0d8df")
	environment.ambient_light_energy = 0.24
	world.environment = environment
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_color = Color("fff1da")
	key.light_energy = 0.48
	key.shadow_enabled = true
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-3, 2, 3)
	fill.light_color = Color("a3e8dd")
	fill.light_energy = 0.08
	fill.omni_range = 9
	add_child(fill)
	var rim := OmniLight3D.new()
	rim.position = Vector3(2, 3, -3)
	rim.light_color = Color("f3ddb7")
	rim.light_energy = 0.12
	rim.omni_range = 9
	add_child(rim)
	var platform := MeshInstance3D.new()
	platform.name = "SculptingPlinth"
	platform.mesh = Voxels.plinth()
	platform.position.y = -1.22
	platform.material_override = Surface.material(Color.WHITE, true)
	add_child(platform)
	var outline := Node3D.new()
	outline.name = "PlinthRim"
	for index in range(4):
		var edge := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(3.2, 0.025, 0.025)
		edge.mesh = box
		edge.position = Vector3(0, 0, 2.49) if index == 0 else (Vector3(0, 0, -2.49) if index == 1 else Vector3(2.49 if index == 2 else -2.49, 0, 0))
		if index >= 2:
			edge.rotation.y = PI * 0.5
		edge.material_override = Surface.material(Color("efb967"))
		outline.add_child(edge)
	outline.position.y = -1.215
	add_child(outline)
	_camera_pivot = Node3D.new()
	add_child(_camera_pivot)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 38
	_camera.position = Vector3(0, 1.5, 7.3)
	_camera_pivot.add_child(_camera)
	_camera.look_at(Vector3(0, -0.05, 0))
	_preview_pivot = Node3D.new()
	_preview_pivot.name = "CreatureTurntable"
	add_child(_preview_pivot)
	_replace_preview_with_v4()


func _replace_preview_with_v4() -> void:
	if is_instance_valid(_preview):
		_preview_pivot.remove_child(_preview)
		_preview.queue_free()
	_preview = StudioPreview.new()
	_preview.name = "CreaturePreview"
	_preview_pivot.add_child(_preview)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "EditorUI"
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = _studio_theme()
	_ui_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.add_child(_ui_root)
	_canvas = Canvas.new()
	_canvas.name = "CreatureCanvas"
	_canvas.set("editor", self)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_root.add_child(_canvas)
	_build_header()
	_build_palette()
	_build_inspector()
	_build_metrics()
	_build_footer()
	_stage_caption = Label.new()
	_stage_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_stage_caption.offset_left = 328
	_stage_caption.offset_right = -316
	_stage_caption.offset_top = 104
	_stage_caption.offset_bottom = 136
	_stage_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stage_caption.add_theme_font_size_override("font_size", 17)
	_stage_caption.add_theme_color_override("font_color", Design.MUTED)
	_ui_root.add_child(_stage_caption)


func _studio_theme() -> Theme:
	# Text scale belongs to this editor; never mutate the shared theme cache.
	var result: Theme = Design.theme().duplicate() as Theme
	result.default_font_size = 16
	result.set_stylebox("panel", "PanelContainer", Trim.frame("map", 18))
	return result


func _panel(node_name: String, anchor_left_value: float, anchor_top_value: float, anchor_right_value: float, anchor_bottom_value: float, offsets: Vector4) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left = anchor_left_value
	panel.anchor_top = anchor_top_value
	panel.anchor_right = anchor_right_value
	panel.anchor_bottom = anchor_bottom_value
	panel.offset_left = offsets.x
	panel.offset_top = offsets.y
	panel.offset_right = offsets.z
	panel.offset_bottom = offsets.w
	var finish := "leather" if node_name in ["WorkshopHeader", "BottomBar"] else "map"
	panel.add_theme_stylebox_override("panel", Trim.frame(finish, 16, "normal", 13))
	_ui_root.add_child(panel)
	return panel


func _label(parent: Node, value: Variant, font_size: int = 16) -> Label:
	var label := Label.new()
	EditorText.bind(label, "text", value)
	label.add_theme_font_size_override("font_size", maxi(14, font_size))
	label.set_meta("editor_font_size", maxi(14, font_size))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, value: Variant, action: Callable) -> Button:
	var button := Button.new()
	if str(value) not in ["↶", "↷"]: EditorText.bind(button, "text", value)
	button.custom_minimum_size.y = 40
	var symbol: String = {"EDITOR_PLAY": "play", "EDITOR_SAVE": "save", "EDITOR_LOAD": "import", "EDITOR_TAB_PAINT": "palette", "EDITOR_SHOW_INSPECTOR": "settings", "EDITOR_DELETE": "delete"}.get(str(value), "")
	if not symbol.is_empty(): Symbols.apply(button, symbol, 20)
	Trim.button(button, "sun" if str(value) == "EDITOR_PLAY" else "pine", 10, 5)
	button.add_theme_stylebox_override("pressed", Trim.frame("jade", 10, "normal", 5))
	button.add_theme_stylebox_override("hover_pressed", Trim.frame("jade", 10, "hover", 5))
	if str(value) == "EDITOR_PLAY":
		button.icon = Plates.icon("play")
		button.add_theme_color_override("font_pressed_color", Trim.IVORY)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _build_header() -> void:
	_header = _panel("WorkshopHeader", 0, 0, 1, 0, Vector4(16, 14, -16, 88))
	var column := VBoxContainer.new()
	_header.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	var crest := TextureRect.new()
	crest.texture = Plates.icon("creature")
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.custom_minimum_size = Vector2(32, 32)
	top.add_child(crest)
	_title_label = _label(top, "EDITOR_TITLE", 18)
	_title_label.add_theme_color_override("font_color", Color("ffcd83"))
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_view_tools = HBoxContainer.new()
	_view_tools.name = "WorkshopViews"
	top.add_child(_view_tools)
	for entry in [[1, "EDITOR_FRONT_VIEW"], [2, "EDITOR_SIDE_VIEW"], [3, "EDITOR_ANGLE_VIEW"]]:
		_button(_view_tools, entry[1], _set_view.bind(entry[0])).name = "View%d" % entry[0]
	_button(_view_tools, "−", _zoom_camera.bind(0.7)).name = "ZoomOut"
	_button(_view_tools, "+", _zoom_camera.bind(-0.7)).name = "ZoomIn"
	_button(_view_tools, "EDITOR_FRAME", _frame_creature).name = "FitView"
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_pane_toggle = _button(top, "EDITOR_SHOW_INSPECTOR", _toggle_workshop_pane)
	_pane_toggle.name = "WorkshopPaneToggle"
	_button(top, "EDITOR_PLAY", _play_test_placeholder).name = "PlayCreature"
	var row := HBoxContainer.new()
	column.add_child(row)
	for entry in [["body", "EDITOR_TAB_BODY"], ["parts", "EDITOR_TAB_PARTS"], ["paint", "EDITOR_TAB_PAINT"], ["test", "EDITOR_TAB_TEST"]]:
		var button := _button(row, entry[1], _set_mode.bind(entry[0]))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		var tab_icon: String = {"body":"creature", "parts":"settings", "paint":"", "test":"endurance"}[entry[0]]
		if not tab_icon.is_empty(): button.icon = Plates.icon(tab_icon)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 26)
		button.add_theme_stylebox_override("pressed", Trim.frame("sun", 10, "normal", 5))
		button.add_theme_stylebox_override("hover_pressed", Trim.frame("sun", 10, "hover", 5))
		button.add_theme_color_override("font_pressed_color", Trim.INK)
		button.add_theme_color_override("font_hover_pressed_color", Trim.INK)
		_mode_buttons[entry[0]] = button


func _build_palette() -> void:
	_left_panel = _panel("LeftPartPalette", 0, 0, 0, 1, Vector4(16, 104, 312, -126))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	var scroll := ScrollContainer.new()
	scroll.name = "PaletteScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_panel.add_child(scroll)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	_palette_title = _label(column, "EDITOR_PALETTE_BODY", 20)
	_palette_title.add_theme_color_override("font_color", Color("ffcd83"))
	_help_label = _label(column, "", 14)
	_help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_catalogue()
	_shortcuts = GridContainer.new()
	_shortcuts.columns = 2
	_shortcuts.add_theme_constant_override("h_separation", 6)
	_shortcuts.add_theme_constant_override("v_separation", 6)
	column.add_child(_shortcuts)
	_part_grid = GridContainer.new()
	_part_grid.name = "PartGrid"
	_part_grid.columns = 2
	_part_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_part_grid.add_theme_constant_override("h_separation", 8)
	_part_grid.add_theme_constant_override("v_separation", 8)
	column.add_child(_part_grid)


func _build_catalogue() -> void:
	# Keep filters in reach while the inventory scrolls. The other modes keep
	# their original scroll container, including the skin and course controls.
	_catalogue = VBoxContainer.new()
	_catalogue.name = "PartsBrowser"
	_catalogue.visible = false
	_catalogue.add_theme_constant_override("separation", 6)
	_left_panel.add_child(_catalogue)
	_category_grid = GridContainer.new()
	_category_grid.name = "PartCategory"
	_category_grid.columns = 8
	_category_grid.add_theme_constant_override("h_separation", 3)
	_category_grid.add_theme_constant_override("v_separation", 3)
	_catalogue.add_child(_category_grid)
	_add_part_tab("all_parts", "EDITOR_CATEGORY_ALL")
	for id: String in CATEGORY_NAMES:
		if id in ["body", "paint"]: continue
		_categories.append(id)
		_add_part_tab(id, CATEGORY_NAMES[id])
	_only_available = CheckButton.new()
	_only_available.name = "AvailableParts"
	_only_available.add_theme_font_size_override("font_size", 14)
	_only_available.clip_text = true
	EditorText.bind(_only_available, "text", "EDITOR_ONLY_AVAILABLE")
	EditorText.bind(_only_available, "tooltip_text", "EDITOR_ONLY_AVAILABLE")
	_only_available.toggled.connect(func(_value: bool) -> void: _refresh_part_palette())
	_catalogue.add_child(_only_available)
	_catalogue_scroll = ScrollContainer.new()
	_catalogue_scroll.name = "PartsScroll"
	_catalogue_scroll.follow_focus = true
	_catalogue_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_catalogue_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_catalogue.add_child(_catalogue_scroll)
	_catalogue_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _place_part_hint.call_deferred())
	# A single non-interactive note for the whole grid. It occupies no
	# inventory rows and cannot intercept a click or a drag on the next tile.
	_part_note = PanelContainer.new()
	_part_note.name = "PartHint"
	_part_note.visible = false
	_part_note.minimum_size_changed.connect(_place_part_hint.call_deferred)
	_part_note.z_index = 1
	_part_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_part_note.add_theme_stylebox_override("panel", Trim.frame("map", 12))
	_ui_root.add_child(_part_note)
	var note := VBoxContainer.new()
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_theme_constant_override("separation", 3)
	_part_note.add_child(note)
	_catalogue_hint = _label(note, "", 16)
	_catalogue_hint.max_lines_visible = 2
	_catalogue_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catalogue_hint.add_theme_color_override("font_color", Design.ACCENT)
	_part_effect = _label(note, "", 14)
	_part_effect.max_lines_visible = 5
	_part_effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_part_effect.add_theme_color_override("font_color", Design.TEXT)


func _add_part_tab(id: String, key: String) -> void:
	var tab := Button.new()
	tab.name = id
	tab.toggle_mode = true
	tab.icon = Icons.icon(id, 24)
	tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tab.expand_icon = true
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.custom_minimum_size.y = 40
	Trim.button(tab, "ink", 5, 5)
	tab.add_theme_stylebox_override("pressed", Trim.frame("sun", 5))
	tab.add_theme_stylebox_override("hover_pressed", Trim.frame("sun", 5, "hover"))
	tab.pressed.connect(_on_category_button_pressed.bind(id))
	EditorText.bind(tab, "tooltip_text", key)
	EditorText.bind(tab, "accessibility_name", key)
	tab.focus_entered.connect(_show_part_hint.bind(tab))
	tab.focus_exited.connect(_dismiss_part_hint.bind(tab))
	_category_grid.add_child(tab)


func _show_part_hint(target: Button) -> void:
	if _studio_mode != "parts": return
	_hint_target = target
	_catalogue_hint.text = target.tooltip_text.get_slice("\n", 0)
	_part_effect.visible = target is PartCard
	if _part_effect.visible:
		_part_effect.text = target.accessibility_description
	_place_part_hint.call_deferred()


func _dismiss_on_part_press(event: InputEvent, target: Button) -> void:
	if event is InputEventMouseButton and event.pressed: _dismiss_part_hint(target)


func _dismiss_part_hint(target: Button = null) -> void:
	if target != null and target != _hint_target: return
	_hint_target = null
	_part_note.hide()


func _place_part_hint() -> void:
	if not is_instance_valid(_hint_target) or not _hint_target.is_visible_in_tree() or get_viewport().gui_is_dragging():
		_part_note.hide()
		return
	var anchor := _hint_target.get_global_rect()
	if _hint_target is PartCard and not _catalogue_scroll.get_global_rect().intersects(anchor):
		_part_note.hide()
		return
	var bounds := _left_panel.get_global_rect().grow(-8)
	var width := minf(340 * _layout_scale, bounds.size.x)
	# Resolve wrapping at the target width, including the first focused card.
	for label: Label in [_catalogue_hint, _part_effect]:
		label.size.x = width - 24
	_part_note.size = Vector2(width, 0)
	var pos := Vector2(anchor.position.x, anchor.end.y + 4)
	if pos.y + _part_note.size.y > bounds.end.y:
		pos.y = anchor.position.y - _part_note.size.y - 4
	if pos.y < bounds.position.y:
		# Large text in short windows can use the space alongside the palette.
		pos.x = bounds.end.x + 14
		pos.y = bounds.position.y
	else:
		pos.x = minf(pos.x, bounds.end.x - _part_note.size.x)
	_part_note.position = pos
	_part_note.show()


func _build_metrics() -> void:
	_metrics = _panel("PartMetrics", 1, 0, 1, 0, Vector4(-128, 104, -16, 104))
	_metrics.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_metrics.add_theme_stylebox_override("panel", Trim.frame("map", 11))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	_metrics.add_child(column)
	for key: String in METRICS:
		var row := HBoxContainer.new()
		row.name = key
		row.add_theme_constant_override("separation", 6)
		column.add_child(row)
		row.add_child(Icons.view("eyes" if key == "perception" else key, 22, Design.TEXT))
		var value := _label(row, "", 16)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value.mouse_filter = Control.MOUSE_FILTER_IGNORE
		value.add_theme_color_override("font_color", Design.ACCENT if key == "complexity" else Design.TEXT)
		_metric_values[key] = value
		EditorText.bind(row, "tooltip_text", METRICS[key])
	_expand_details = _button(column, "", _toggle_workshop_pane)
	_expand_details.name = "OpenPartDetails"
	EditorText.bind(_expand_details, "accessibility_name", "EDITOR_SHOW_INSPECTOR")
	_expand_details.icon = Plates.icon("settings")
	_expand_details.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_expand_details.expand_icon = true
	EditorText.bind(_expand_details, "tooltip_text", "EDITOR_SHOW_INSPECTOR")
	_collapse_details = _button(_inspector, "EDITOR_SHOW_PALETTE", _toggle_workshop_pane)
	_collapse_details.name = "ClosePartDetails"
	_inspector.move_child(_collapse_details, 1)


func _build_inspector() -> void:
	_right_panel = _panel("RightStatsPanel", 1, 0, 1, 1, Vector4(-344, 104, -16, -126))
	_right_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_panel.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.add_theme_constant_override("separation", 11)
	scroll.add_child(_inspector)
	_label(_inspector, "EDITOR_INSPECTOR", 18).add_theme_color_override("font_color", Color("ffcd83"))
	_complexity_bar = ProgressBar.new()
	_complexity_bar.max_value = Blueprint.COMPLEXITY_LIMIT
	_complexity_bar.show_percentage = false
	_complexity_bar.custom_minimum_size.y = 8
	_inspector.add_child(_complexity_bar)
	_stats_label = _label(_inspector, "", 15)
	_label(_inspector, "EDITOR_ATTACHED", 12).name = "AttachedPartsTitle"
	_part_list = ItemList.new()
	_part_list.name = "AttachedParts"
	_part_list.custom_minimum_size = Vector2(0, 125)
	_part_list.item_selected.connect(_select_part_by_index)
	_inspector.add_child(_part_list)
	_selection_label = _label(_inspector, "EDITOR_SELECT_POINT", 18)
	_selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for field in [["width_scale", "EDITOR_WIDTH", 0.22, 2.6], ["height_scale", "EDITOR_HEIGHT", 0.22, 2.6], ["y_offset", "EDITOR_CURVATURE", -1.8, 1.8], ["length", "EDITOR_LENGTH", 0.45, 3.0]]:
		var container := VBoxContainer.new()
		_inspector.add_child(container)
		_label(container, field[1], 13)
		var slider := HSlider.new()
		slider.min_value = field[2]
		slider.max_value = field[3]
		slider.step = 0.01
		slider.custom_minimum_size.y = 28
		slider.drag_started.connect(_begin_gesture)
		slider.drag_ended.connect(func(_changed: bool) -> void: _end_gesture())
		slider.value_changed.connect(_change_shape.bind(field[0]))
		container.add_child(slider)
		_sliders[field[0]] = slider
	_build_paint_controls()
	_base_picker = _color_picker("EDITOR_BASE_COLOR", "base_color")
	_accent_picker = _color_picker("EDITOR_ACCENT_COLOR", "accent_color")
	for entry in [["belly_color", "EDITOR_BELLY_COLOR"], ["eye_color", "EDITOR_EYE_COLOR"], ["horn_color", "EDITOR_HORN_COLOR"]]:
		_extra_pickers[entry[0]] = _color_picker(entry[1], entry[0])
	var part_actions := HBoxContainer.new()
	part_actions.name = "PartActions"
	_inspector.add_child(part_actions)
	_button(part_actions, "EDITOR_DUPLICATE", _duplicate_selected_part)
	_button(part_actions, "EDITOR_REMOVE", _delete_selected_part)
	var transforms := HBoxContainer.new()
	transforms.name = "PartTransforms"
	_inspector.add_child(transforms)
	_button(transforms, "−", _scale_down).name = "PartSmaller"
	_button(transforms, "+", _scale_up).name = "PartLarger"
	_button(transforms, "−15°", _rotate_negative).name = "PartRotateLeft"
	_button(transforms, "+15°", _rotate_positive).name = "PartRotateRight"
	_build_part_controls()
	_appearance_panel = AppearancePanel.new()
	_appearance_panel.submit_edit = _submit_appearance_edit
	_appearance_panel.texture_tools = VBoxContainer.new()
	_appearance_panel.texture_tools.name = "CoatTools"
	_appearance_panel.texture_tools.add_theme_constant_override("separation", 6)
	var column := _part_grid.get_parent()
	column.add_child(_appearance_panel.texture_tools)
	column.move_child(_appearance_panel.texture_tools, _part_grid.get_index())
	_inspector.add_child(_appearance_panel)
	_button(_inspector, "EDITOR_FRAME", _frame_creature).name = "CompactFitView"


func _color_picker(label: String, field: String) -> ColorPickerButton:
	var column := VBoxContainer.new()
	_inspector.add_child(column)
	_label(column, label, 13)
	var picker := ColorPickerButton.new()
	picker.name = "Color_" + field
	EditorText.bind(picker, "text", label)
	picker.edit_alpha = false
	picker.custom_minimum_size.y = 42
	picker.popup_closed.connect(_end_gesture)
	picker.pressed.connect(_begin_gesture)
	picker.color_changed.connect(_change_color.bind(field))
	column.add_child(picker)
	return picker


func _build_part_controls() -> void:
	_part_controls = VBoxContainer.new()
	_part_controls.name = "PartSettings"
	_part_controls.add_theme_constant_override("separation", 8)
	_inspector.add_child(_part_controls)
	_part_target = OptionButton.new()
	_part_target.name = "TransformTarget"
	EditorText.add_option(_part_target, "EDITOR_TARGET_LIMB")
	EditorText.add_option(_part_target, "EDITOR_TARGET_END")
	_part_target.item_selected.connect(_choose_transform_target)
	_part_controls.add_child(_part_target)
	_button(_part_controls, "EDITOR_FIN_FLEX", _flex_selected_fins).name = "FlexFins"
	_button(_part_controls, "EDITOR_EAR_PERK", _perk_selected_ears).name = "PerkEars"
	_button(_part_controls, "EDITOR_WING_STRETCH", _stretch_selected_wings).name = "StretchWings"
	_button(_part_controls, "EDITOR_UPDATE_MOUTH", _update_selected_mouth).name = "UpdateMouth"
	var placement_row := HBoxContainer.new()
	placement_row.name = "PlacementModes"
	_part_controls.add_child(placement_row)
	for entry in [["single", "EDITOR_SINGLE"], ["paired", "EDITOR_PAIRED"], ["center", "EDITOR_CENTER"]]:
		var button := _button(placement_row, entry[1], _set_placement_mode.bind(entry[0]))
		button.name = "Placement_" + str(entry[0])
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 12)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_placement_buttons[entry[0]] = button
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 3)
	_part_controls.add_child(grid)
	_label(grid, "", 12)
	for axis in ["X", "Y", "Z"]:
		_label(grid, axis, 12)
	for field in ["position", "rotation", "shape"]:
		var field_label := _label(grid, {"position": "EDITOR_POSITION", "rotation": "EDITOR_ROTATION", "shape": "EDITOR_SHAPE"}[field], 12)
		field_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		for axis in range(3):
			var spin := SpinBox.new()
			spin.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			spin.get_line_edit().auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			spin.name = "Part_%s_%d" % [field, axis]
			spin.min_value = 0.4 if field == "shape" else (-180.0 if field == "rotation" else -10.0)
			spin.max_value = 2.5 if field == "shape" else (180.0 if field == "rotation" else 10.0)
			spin.step = 0.05 if field == "shape" else (1.0 if field == "rotation" else 0.02)
			spin.custom_minimum_size.x = 60
			spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spin.get_line_edit().add_theme_font_size_override("font_size", 12)
			spin.get_line_edit().focus_entered.connect(_begin_gesture)
			spin.get_line_edit().focus_exited.connect(_end_gesture)
			spin.value_changed.connect(_change_part_field.bind(field, axis))
			spin.set_meta("editor_axis", axis)
			spin.set_meta("editor_degrees", field == "rotation")
			grid.add_child(spin)
			_part_fields["%s_%d" % [field, axis]] = spin
	_label(_part_controls, "EDITOR_SIZE", 12)
	var size := HSlider.new()
	size.name = "PartSize"
	size.min_value = 0.25
	size.max_value = 3.0
	size.step = 0.05
	size.custom_minimum_size.y = 28
	size.drag_started.connect(_begin_gesture)
	size.drag_ended.connect(func(_changed: bool) -> void: _end_gesture())
	size.value_changed.connect(_change_part_field.bind("scale", 0))
	_part_controls.add_child(size)
	_part_fields["scale"] = size
	_button(_part_controls, "EDITOR_RESET_SHAPE", _reset_part_shape).add_theme_font_size_override("font_size", 12)
	_button(_part_controls, "EDITOR_DEFAULT_END", _remove_terminal).name = "DefaultTerminal"


func _build_paint_controls() -> void:
	_paint_controls = VBoxContainer.new()
	_paint_controls.name = "SkinSettings"
	_paint_controls.add_theme_constant_override("separation", 8)
	_inspector.add_child(_paint_controls)
	_label(_paint_controls, "EDITOR_SKIN_TYPE", 13)
	_skin_choice = OptionButton.new()
	_skin_choice.name = "SkinType"
	for id: String in SkinStyle.TYPES:
		EditorText.add_option(_skin_choice, "EDITOR_SKIN_" + id.to_upper())
	_skin_choice.item_selected.connect(_choose_skin_type)
	_paint_controls.add_child(_skin_choice)
	for entry in [["skin_strength", "EDITOR_SKIN_STRENGTH", 0.0, 1.0], ["skin_scale", "EDITOR_SKIN_SCALE", 0.4, 2.5], ["pattern_strength", "EDITOR_PATTERN_STRENGTH", 0.0, 1.0]]:
		_label(_paint_controls, entry[1], 12)
		var slider := HSlider.new()
		slider.name = str(entry[0])
		slider.min_value = entry[2]
		slider.max_value = entry[3]
		slider.step = 0.05
		slider.custom_minimum_size.y = 25
		slider.drag_started.connect(_begin_gesture)
		slider.drag_ended.connect(func(_changed: bool) -> void: _end_gesture())
		slider.value_changed.connect(_change_skin_value.bind(entry[0]))
		_paint_controls.add_child(slider)
		_paint_fields[entry[0]] = slider
	_color_target = OptionButton.new()
	_color_target.name = "SwatchTarget"
	for name in ["EDITOR_SWATCH_SKIN", "EDITOR_SWATCH_PATTERN", "EDITOR_SWATCH_BELLY", "EDITOR_SWATCH_IRIS", "EDITOR_SWATCH_HORNS"]:
		EditorText.add_option(_color_target, name)
	_color_target.item_selected.connect(func(index: int) -> void: _active_color_field = ["base_color", "accent_color", "belly_color", "eye_color", "horn_color"][index])
	_paint_controls.add_child(_color_target)
	var grid := GridContainer.new()
	grid.columns = 6
	_paint_controls.add_child(grid)
	for hex: String in SkinStyle.SWATCHES:
		var swatch := Button.new()
		swatch.name = "Swatch_" + hex
		swatch.custom_minimum_size = Vector2(32, 26)
		swatch.tooltip_text = "#" + hex
		var style := StyleBoxFlat.new()
		style.bg_color = Color(hex)
		style.set_border_width_all(1)
		style.border_color = Color(hex).lightened(0.22)
		swatch.add_theme_stylebox_override("normal", style)
		swatch.add_theme_stylebox_override("hover", style)
		swatch.pressed.connect(_use_swatch.bind(hex))
		grid.add_child(swatch)


func _refresh_design_controls() -> void:
	if _part_controls == null or _paint_controls == null:
		return
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	_part_controls.visible = _studio_mode == "parts" and not part.is_empty()
	_paint_controls.visible = _studio_mode == "paint"
	var appearance: Dictionary = blueprint.get("appearance", {})
	_skin_choice.select(maxi(0, SkinStyle.TYPES.keys().find(str(appearance.get("skin_type", "smooth")))))
	for field: String in _paint_fields:
		_paint_fields[field].set_value_no_signal(Blueprint.get_paint_intensity(blueprint) if field == "pattern_strength" else float(appearance.get(field, 0.65 if field == "skin_strength" else 1.0)))
	if part.is_empty():
		return
	var limb: bool = str(part.get("category", "")) in ["legs", "arms"]
	_editing_terminal = _editing_terminal and limb
	_part_target.visible = limb
	_part_target.set_item_metadata(1, "EDITOR_TARGET_FOOT" if str(part.get("category", "")) == "legs" else "EDITOR_TARGET_HAND")
	_part_target.set_item_text(1, EditorText.text(_part_target.get_item_metadata(1)))
	_part_target.select(1 if _editing_terminal else 0)
	_part_controls.get_node("DefaultTerminal").visible = limb and _editing_terminal
	_part_controls.get_node("PlacementModes").visible = not _editing_terminal
	_part_controls.get_node("FlexFins").visible = str(part.get("category", "")) == "fins"
	_part_controls.get_node("PerkEars").visible = str(part.get("category", "")) == "ears"
	_part_controls.get_node("StretchWings").visible = str(part.get("category", "")) == "wings"
	var update: Button = _part_controls.get_node("UpdateMouth")
	update.visible = str(part.get("category", "")) == "mouth" and AssemblyV7.Contract.PartRevisions.current_revision(str(part.get("part_id", ""))) == 2
	update.disabled = int(part.get("part_revision", 1)) != 1
	var mode: String = "center" if bool(part.get("center_locked", false)) else ("paired" if bool(part.get("mirrored", false)) else "single")
	for key: String in _placement_buttons:
		_placement_buttons[key].set_pressed_no_signal(key == mode)
	for field in ["position", "rotation", "shape"]:
		var value: Vector3 = Blueprint.get_part_shape(part, "end_shape_scale" if _editing_terminal else "shape_scale") if field == "shape" else Blueprint._as_vector3(part.get(("end_" if _editing_terminal and field == "rotation" else "") + field, Vector3.ZERO))
		for axis in range(3):
			var spin: SpinBox = _part_fields["%s_%d" % [field, axis]]
			spin.editable = not (_editing_terminal and field == "position")
			spin.set_value_no_signal(wrapf(value[axis], -180.0, 180.0) if field == "rotation" else value[axis])
	var size: HSlider = _part_fields["scale"]
	size.min_value = 0.4 if _editing_terminal else 0.25
	size.max_value = 2.0 if _editing_terminal else 3.0
	size.set_value_no_signal(float(part.get("end_scale" if _editing_terminal else "scale", 1.0)))


func _change_part_field(value: float, field: String, axis: int) -> void:
	if _syncing_ui or selected_part_index < 0 or _studio_mode != "parts":
		return
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.is_empty() or (_editing_terminal and field == "position"):
		return
	_record_before_edit("Endstück einstellen" if _editing_terminal else "Teil einstellen")
	if field == "scale":
		part["end_scale" if _editing_terminal else "scale"] = clampf(value, 0.4 if _editing_terminal else 0.25, 2.0 if _editing_terminal else 3.0)
	elif field == "shape":
		var key: String = "end_shape_scale" if _editing_terminal else "shape_scale"
		var shape: Vector3 = Blueprint.get_part_shape(part, key)
		shape[axis] = clampf(value, 0.4, 2.5)
		part[key] = shape
	elif field == "rotation":
		var key: String = "end_rotation" if _editing_terminal else "rotation"
		var angles: Vector3 = Blueprint._as_vector3(part.get(key, Vector3.ZERO))
		angles[axis] = wrapf(value, -180, 180)
		part[key] = angles
	else:
		var point: Vector3 = Blueprint._as_vector3(part.get("position", Vector3.ZERO))
		point[axis] = value
		if bool(part.get("center_locked", false)):
			point.x = 0
		elif bool(part.get("mirrored", false)):
			point.x = absf(point.x)
		if AssemblyV7.is_snap_to_surface(blueprint):
			_snap_to_shape(selected_part_index, point)
		else:
			var anchor: Vector3 = AnatomyV7.get_anchor_position(blueprint, part)
			var body_shape: Vector3 = Blueprint.get_body_shape(blueprint) * Blueprint.get_body_scale(blueprint)
			body_shape.z *= SpineProfile.get_body_length_scale(blueprint)
			var limit: Vector3 = AttachmentNormalizerV7._get_maximum_offset(str(part["category"]), body_shape)
			part["position"] = anchor + (point - anchor).clamp(-limit, limit).limit_length(limit.length() * 0.70)
			AnatomyV7.capture_manual_offset(blueprint, selected_part_index)
	_refresh_part_edit(field)


func _refresh_part_edit(field: String) -> void:
	if _gesture and not _editing_terminal and field in ["rotation", "scale", "position"]:
		if _preview.transform_in_place(selected_part_index):
			_syncing_ui = true
			_refresh_design_controls()
			_syncing_ui = false
			return
	_refresh_preview()
	_refresh_stats_panel()


func _snap_to_shape(index: int, desired: Vector3) -> void:
	var length: float = Blueprint.get_body_shape(blueprint).z * Blueprint.get_body_scale(blueprint) * SpineProfile.get_body_length_scale(blueprint)
	var t: float = clampf(desired.z / length + 0.5, 0.025, 0.975)
	var cross: Dictionary = Surface.section(blueprint, t)
	var direction: Vector3 = (desired - cross["center"]).normalized()
	if direction.length_squared() < 0.01:
		direction = Vector3.UP
	var skin: MeshInstance3D = _preview.get_node("BodyV4/SculptedSkin")
	var hit: Dictionary = Voxels.raycast(skin.mesh, cross["center"] + direction * maxf(cross["radius"].x, cross["radius"].y) * 3.0, -direction)
	if not hit.is_empty():
		hit["t"] = t
		_place_on_hit(index, hit)


func _choose_transform_target(index: int) -> void:
	_end_gesture()
	_editing_terminal = index == 1
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	current_category = ("feet" if str(part.get("category", "")) == "legs" else "hands") if _editing_terminal else str(part.get("category", "eyes"))
	_last_mode_category = current_category
	_refresh_all()


func _set_placement_mode(mode: String) -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.is_empty():
		return
	_record_before_edit("Befestigung ändern", true)
	part["center_locked"] = mode == "center"
	part["mirrored"] = mode == "paired"
	var point: Vector3 = Blueprint._as_vector3(part.get("position", Vector3.ZERO))
	if mode == "center":
		point.x = 0.0
		var cross: Dictionary = Surface.section(blueprint, float(part.get("anchor_t", 0.5)))
		point.y = cross["center"].y + cross["radius"].y * (-1 if float(part.get("anchor_vertical", 1.0)) < 0 else 1)
	elif mode == "paired" and absf(point.x) < 0.05:
		point.x = Blueprint.get_body_shape(blueprint).x * 0.25
	part["manual_offset"] = Vector3.ZERO
	_snap_to_shape(selected_part_index, point)
	_refresh_all()
	_set_builder_status("EDITOR_STATUS_CENTER" if mode == "center" else ("EDITOR_STATUS_PAIRED" if mode == "paired" else "EDITOR_STATUS_SINGLE"))


func _toggle_builder_symmetry() -> void:
	var enabled: bool = not AssemblyV7.is_symmetry_enabled(blueprint)
	if selected_part_index >= 0:
		_set_placement_mode("paired" if enabled else "single")
	else:
		_record_before_edit("Symmetrie ändern", true)
	AssemblyV7.set_symmetry_enabled(blueprint, enabled)
	_symmetry_enabled = enabled
	_refresh_all()


func _scale_up() -> void:
	_step_part_field("scale", 0.10)


func _scale_down() -> void:
	_step_part_field("scale", -0.10)


func _rotate_positive() -> void:
	_step_part_field("rotation", 15.0)


func _rotate_negative() -> void:
	_step_part_field("rotation", -15.0)


func _step_part_field(field: String, delta: float) -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.is_empty():
		return
	var key: String = ("end_" if _editing_terminal else "") + field
	var current: float = float(part.get(key, 1.0)) if field == "scale" else Blueprint._as_vector3(part.get(key, Vector3.ZERO)).y
	_change_part_field(current + delta, field, 1)


func _scale_selected_part_from_mouse(delta: float) -> void:
	_step_part_field("scale", delta)


func _reset_part_shape() -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.is_empty():
		return
	_record_before_edit("Teilform zurücksetzen", true)
	var prefix: String = "end_" if _editing_terminal else ""
	part[prefix + "rotation"] = Vector3.ZERO
	part[prefix + "scale"] = 1.0
	part[prefix + "shape_scale"] = Vector3.ONE
	_refresh_all()


func _accepts_terminal(index: int, id: String) -> bool:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, index)
	return str(part.get("category", "")) == ("legs" if id.begins_with("feet_") else "arms")


func _set_terminal(id: String) -> void:
	if not _accepts_terminal(selected_part_index, id) or PartLibrary.get_part(id).is_empty():
		_set_builder_status("EDITOR_STATUS_LEG_FIRST" if id.begins_with("feet_") else "EDITOR_STATUS_ARM_FIRST")
		return
	var candidate: Dictionary = blueprint.duplicate(true)
	candidate["parts"][selected_part_index]["end_part_id"] = id
	if Blueprint.calculate_complexity(candidate) > Blueprint.COMPLEXITY_LIMIT:
		_set_builder_status("EDITOR_STATUS_END_COST")
		return
	_record_before_edit("Fuß oder Hand anbauen", true)
	blueprint = candidate
	_editing_terminal = true
	_refresh_all()
	_set_builder_status("EDITOR_STATUS_END_ADDED")


func _remove_terminal() -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.is_empty():
		return
	_record_before_edit("Standard-Endstück", true)
	part["end_part_id"] = ""
	part["end_scale"] = 1.0
	part["end_shape_scale"] = Vector3.ONE
	part["end_rotation"] = Vector3.ZERO
	_refresh_all()


func _duplicate_selected_part() -> void:
	var candidate: Dictionary = blueprint.duplicate(true)
	var index: int = Blueprint.duplicate_part(candidate, selected_part_index)
	if index < 0:
		return
	if Blueprint.calculate_complexity(candidate) > Blueprint.COMPLEXITY_LIMIT:
		_set_builder_status("EDITOR_STATUS_COPY_COST")
		return
	_record_before_edit("Teil kopieren", true)
	blueprint = candidate
	selected_part_index = index
	var part: Dictionary = blueprint["parts"][index]
	part["anchor_t"] = clampf(float(part.get("anchor_t", 0.5)) + 0.08, 0.025, 0.975)
	AnatomyV7.rebind_part(blueprint, index)
	_refresh_all()


func _on_part_button_pressed(id: String) -> void:
	if PartLibrary.is_terminal(id):
		_set_terminal(id)
		return
	var progression := get_node_or_null("/root/ProgressionService")
	if progression != null and not bool(progression.call("is_part_unlocked", id)):
		_set_builder_status("EDITOR_STATUS_LOCKED")
		return
	if _studio_mode in ["body", "paint"]:
		super._on_part_button_pressed(id)
		return
	var candidate: Dictionary = blueprint.duplicate(true)
	var index: int = Blueprint.add_part(candidate, id)
	if index < 0 or Blueprint.calculate_complexity(candidate) > Blueprint.COMPLEXITY_LIMIT:
		_set_builder_status("EDITOR_STATUS_COST")
		return
	_record_before_edit("Teil anbauen", true)
	blueprint = candidate
	selected_part_index = index
	_editing_terminal = false
	AnatomyV7.ensure_anchors(blueprint, false)
	AnatomyV7.reset_part_anchor(blueprint, index)
	SurfaceSocketsV7.apply_symmetry(blueprint, index, AssemblyV7.is_symmetry_enabled(blueprint) and bool(PartLibrary.get_part(id).get("default_mirrored", true)))
	var part: Dictionary = blueprint["parts"][index]
	if part.category == "fins" and not PartLibrary.FinCatalog.get_profile(id).default_mirrored:
		part["center_locked"] = true
		part["mirrored"] = false
		part["anchor_side"] = 0.0
		AnatomyV7.rebind_part(blueprint, index)
	AssemblyV7.Contract.PartRevisions.update_mouth(part)
	if str(part["category"]) not in ["mouth", "head", "tail"]:
		_snap_to_shape(index, part["position"])
	_refresh_all()
	_set_builder_status("EDITOR_STATUS_SELECTED")


func _flex_selected_fins() -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.get("category", "") == "fins": _preview.call("play_part_action", "fin_flex", 1.2)


func _perk_selected_ears() -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.get("category", "") == "ears": _preview.call("play_part_action", "ear_perk", 1.2)


func _stretch_selected_wings() -> void:
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if part.get("category", "") == "wings": _preview.call("play_part_action", "wing_stretch", 1.2)


func _update_selected_mouth() -> void:
	if not AssemblyV7.Contract.version_error(blueprint, "creature").is_empty(): return
	var part: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	var candidate: Dictionary = part.duplicate(true)
	if not AssemblyV7.Contract.PartRevisions.update_mouth(candidate): return
	_record_before_edit("Mundform aktualisieren", true)
	blueprint.parts[selected_part_index] = candidate
	_refresh_all()


func _choose_skin_type(index: int) -> void:
	if _syncing_ui:
		return
	_record_before_edit("Hauttyp ändern", true)
	var appearance: Dictionary = blueprint.get("appearance", {})
	appearance["skin_type"] = SkinStyle.TYPES.keys()[index]
	blueprint["appearance"] = appearance
	_refresh_preview()
	_refresh_stats_panel()


func _change_skin_value(value: float, field: String) -> void:
	if _syncing_ui:
		return
	_record_before_edit("Hautstruktur einstellen")
	if field == "pattern_strength":
		Blueprint.set_paint_intensity(blueprint, value)
	else:
		var appearance: Dictionary = blueprint.get("appearance", {})
		appearance[field] = value
		blueprint["appearance"] = appearance
	_refresh_preview()


func _apply_color_palette(index: int) -> void:
	if not AppearanceEdits.can_edit(blueprint): return
	var command: Dictionary = SkinStyle.PALETTES[index].duplicate()
	command.erase("name")
	_appearance_panel.palette.select(index)
	if not _submit_appearance_edit(command, true):
		_refresh_stats_panel()


func _use_swatch(hex: String) -> void:
	_change_color(Color(hex), _active_color_field)
	_refresh_stats_panel()


func _build_footer() -> void:
	_bottom_panel = _panel("BottomBar", 0, 1, 1, 1, Vector4(16, -110, -16, -14))
	var column := VBoxContainer.new()
	_bottom_panel.add_child(column)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	column.add_child(row)
	_creature_name_edit = LineEdit.new()
	_creature_name_edit.select_all_on_focus = true
	_creature_name_edit.custom_minimum_size = Vector2(210, 40)
	EditorText.bind(_creature_name_edit, "placeholder_text", "EDITOR_NAME_HINT")
	_creature_name_edit.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_creature_name_edit.text_changed.connect(_on_name_changed)
	_creature_name_edit.focus_entered.connect(_begin_gesture)
	_creature_name_edit.focus_exited.connect(_end_gesture)
	row.add_child(_creature_name_edit)
	_undo_button = _button(row, "↶", _undo_edit)
	_undo_button.text = ""
	Symbols.apply(_undo_button, "undo", 20)
	EditorText.bind(_undo_button, "tooltip_text", "EDITOR_UNDO_HINT")
	_redo_button = _button(row, "↷", _redo_edit)
	_redo_button.text = ""
	Symbols.apply(_redo_button, "redo", 20)
	EditorText.bind(_redo_button, "tooltip_text", "EDITOR_REDO_HINT")
	_assembly_symmetry_button = _button(row, "EDITOR_SYMMETRY", _toggle_builder_symmetry)
	_assembly_symmetry_button.toggle_mode = true
	_snap_button = _button(row, "EDITOR_SNAP", _toggle_surface_snap)
	_snap_button.toggle_mode = true
	_quick_remove = _button(row, "EDITOR_DELETE", _remove_selection)
	_quick_remove.name = "RemoveSelection"
	EditorText.bind(_quick_remove, "tooltip_text", "EDITOR_ERASE_HINT")
	_button(row, "EDITOR_NEW", _reset_blueprint)
	_button(row, "EDITOR_LOAD", _load_blueprint)
	_button(row, "EDITOR_SAVE", _save_blueprint).name = "SaveCreature"
	_builder_status_label = _label(column, "", 13)
	_builder_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_builder_status_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_builder_status_label.add_theme_color_override("font_color", MINT)


func _build_builder_v7_toolbar() -> void:
	# Keep the public scene marker used by editor integration checks. The
	# actual actions live in the footer, with no overlapping legacy toolbar.
	_builder_panel = PanelContainer.new()
	_builder_panel.name = "CreatureBuilderV7Toolbar"
	_builder_panel.visible = false
	_ui_root.add_child(_builder_panel)


func _reconfigure_legacy_buttons() -> void:
	pass


func _clear_control_children(parent: Control) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _set_mode(mode: String) -> void:
	_end_gesture()
	_studio_mode = mode
	if _status_key == "EDITOR_TOOL_JOINT_HINT" and mode != "parts":
		_set_builder_status("EDITOR_COURSE_HELP" if mode == "test" else "EDITOR_HELP_" + mode.to_upper())
	elif _status_key == "EDITOR_COURSE_HELP" and mode != "test":
		_set_builder_status("EDITOR_HELP_" + mode.to_upper())
	_browse_all = mode == "parts"
	_right_panel.get_child(0).scroll_vertical = 0
	_inspector_open = false
	selected_body_segment = -1
	selected_part_index = -1
	_editing_terminal = false
	current_category = _last_mode_category if mode == "parts" else ("paint" if mode == "paint" else "body")
	for key: String in _mode_buttons:
		_mode_buttons[key].set_pressed_no_signal(key == mode)
	_refresh_all()


func _refresh_category_buttons() -> void:
	if _catalogue == null: return
	var browsing := _studio_mode == "parts"
	_left_panel.get_child(0).visible = not browsing
	_catalogue.visible = browsing
	if not browsing: return
	var selected := "all_parts" if _browse_all else current_category
	for tab: Button in _category_grid.get_children():
		tab.set_pressed_no_signal(tab.name == selected)


func _catalogue_parts() -> Array:
	if _studio_mode != "parts" or not _browse_all:
		return PartLibrary.get_parts_for_category(current_category)
	var parts: Array = []
	for section: String in _categories:
		parts.append_array(PartLibrary.get_parts_for_category(section))
	return parts


func _build_quick_choices() -> void:
	_clear_control_children(_shortcuts)
	_shortcuts.visible = _studio_mode == "body"
	if _studio_mode == "body":
		for id: String in Forms.FORMS:
			var button := _button(_shortcuts, "EDITOR_PRESET_" + id.to_upper(), _apply_body_preset.bind(id))
			button.name = "Shape_" + id
			button.icon = Forms.icon(id)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			button.add_theme_constant_override("icon_max_width", 67)
			button.custom_minimum_size.y = 76
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			EditorText.bind(button, "tooltip_text", "EDITOR_PRESET_HINT")


func _refresh_part_palette() -> void:
	if _part_grid == null: return
	_refresh_workshop_copy()
	_queue_workshop_layout()
	var definitions := _catalogue_parts()
	var progression := get_node_or_null("/root/ProgressionService")
	var unlocked: Array[String] = []
	for part: Dictionary in definitions:
		if PartLibrary.is_terminal(part.id) or progression == null or progression.is_part_unlocked(part.id):
			unlocked.append(part.id)
	var filter_locked := _studio_mode == "parts" and _only_available.button_pressed
	var key := [_studio_mode, "all_parts" if _browse_all else current_category, unlocked, filter_locked]
	# Selection, symmetry and shape edits don't invalidate the 3D portraits.
	if _studio_mode != "test" and key == _palette_key: return
	_palette_key = key
	_dismiss_part_hint()
	_clear_control_children(_part_grid)
	_build_quick_choices()
	var host: Control = _catalogue_scroll if _studio_mode == "parts" else _shortcuts.get_parent()
	if _part_grid.get_parent() != host: _part_grid.reparent(host)
	_left_panel.get_child(0).scroll_vertical = 0
	_catalogue_scroll.scroll_vertical = 0
	_part_grid.columns = 5 if _studio_mode == "parts" else 1
	if _studio_mode == "test":
		for entry in [["idle", "EDITOR_MOTION_IDLE"], ["walk", "EDITOR_MOTION_WALK"], ["run", "EDITOR_MOTION_RUN"]]:
			var button := _button(_part_grid, entry[1], _choose_motion.bind(entry[0]))
			button.toggle_mode = true
			button.set_pressed_no_signal(_motion_choice == entry[0])
		return
	for available in [true, false]:
		if not available and filter_locked: break
		for part: Dictionary in definitions:
			if unlocked.has(part.id) != available: continue
			var card := PartCard.new()
			card.configure(part, str(part.get("category", current_category)), available)
			if _studio_mode == "parts":
				card.focus_entered.connect(_show_part_hint.bind(card))
				card.mouse_entered.connect(_show_part_hint.bind(card))
				card.gui_input.connect(_dismiss_on_part_press.bind(card))
				card.mouse_exited.connect(_dismiss_part_hint.bind(card))
				card.focus_exited.connect(_dismiss_part_hint.bind(card))
			card.name = "Card_" + str(part.id)
			card.pressed.connect(_on_part_button_pressed.bind(str(part.id)))
			_part_grid.add_child(card)
	if _part_grid.get_child_count() == 0:
		_label(_part_grid, "EDITOR_NO_AVAILABLE", 14)


func _refresh_preview() -> void:
	if not is_instance_valid(_preview):
		return
	if is_instance_valid(_canvas): _canvas.queue_redraw()
	AnatomyV7.rebind_all_parts(blueprint)
	_preview.set("show_center_axis", _studio_mode == "parts")
	_preview.set("editing_terminal", _editing_terminal)
	_preview.call("set_editor_state", blueprint, selected_part_index, selected_body_segment, _studio_mode == "body")
	_preview.call("set_motion", _motion_choice if _studio_mode == "test" else "edit")
	_update_plinth()


func _refresh_stats_panel() -> void:
	if _stats_label == null:
		return
	_syncing_ui = true
	_complexity_bar.value = Blueprint.calculate_complexity(blueprint)
	var segment: Dictionary = SpineProfile.get_segment(blueprint, selected_body_segment)
	for field: String in _sliders:
		var slider: HSlider = _sliders[field]
		slider.get_parent().visible = _studio_mode == "body"
		slider.editable = selected_body_segment >= 0 or field == "length"
		slider.value = SpineProfile.get_body_length_scale(blueprint) if field == "length" else float(segment.get(field, 1.0))
	_base_picker.get_parent().visible = _studio_mode == "paint"
	_accent_picker.get_parent().visible = _studio_mode == "paint"
	var palette: Array[Color] = Surface.colors(blueprint)
	_base_picker.color = palette[0]
	_accent_picker.color = palette[1]
	for key: String in _extra_pickers:
		var picker: ColorPickerButton = _extra_pickers[key]
		picker.get_parent().visible = _studio_mode == "paint"
		picker.color = SkinStyle.color(blueprint, key, palette[0].lightened(0.26) if key == "belly_color" else (palette[1].lightened(0.15) if key == "eye_color" else Color("e3d5b0")))
	_refresh_design_controls()
	# The new panel owns cosmetic presentation; legacy controls remain for
	# existing consumers/tests and are hidden to prevent duplicate editors.
	_paint_controls.visible = false
	_base_picker.get_parent().visible = false
	_accent_picker.get_parent().visible = false
	for picker: ColorPickerButton in _extra_pickers.values():
		picker.get_parent().visible = false
	_appearance_panel.visible = _studio_mode == "paint"
	_appearance_panel.sync(blueprint)
	var painting := _studio_mode == "paint"
	_appearance_panel.texture_tools.visible = painting
	_selection_label.visible = not painting
	_stats_label.visible = not painting
	_complexity_bar.visible = not painting
	_inspector.get_child(0).visible = not painting
	var library := _shortcuts.get_parent().get_node_or_null("OpenBlueprintLibrary")
	if library != null: library.visible = _studio_mode == "body"
	_part_list.visible = _studio_mode == "parts"
	_inspector.get_node("AttachedPartsTitle").visible = _part_list.visible
	_inspector.get_node("PartActions").visible = _studio_mode == "parts"
	_inspector.get_node("PartTransforms").visible = _studio_mode == "parts"
	_part_list.clear()
	for part: Dictionary in blueprint.get("parts", []):
		_part_list.add_item(("↔  " if bool(part.get("mirrored", false)) else "•  ") + EditorText.part(PartLibrary.get_part(str(part.get("part_id", "")))))
		_part_list.set_item_tooltip(_part_list.item_count - 1, EditorText.part(PartLibrary.get_part(str(part.get("end_part_id", "")))) if not str(part.get("end_part_id", "")).is_empty() else "")
	if selected_part_index >= 0 and selected_part_index < _part_list.item_count:
		_part_list.select(selected_part_index)
	_syncing_ui = false
	_update_builder_toolbar()
	_refresh_workshop_copy()


func _remove_selection() -> void:
	if selected_part_index < 0: return
	if _editing_terminal:
		_remove_terminal()
		_editing_terminal = false
		_refresh_stats_panel()
	else:
		_delete_selected_part()


func _update_builder_toolbar() -> void:
	if is_instance_valid(_quick_remove):
		_quick_remove.visible = _studio_mode == "parts"
		_quick_remove.disabled = selected_part_index < 0
	if _undo_button == null:
		return
	_undo_button.disabled = not bool(_history.call("can_undo"))
	_redo_button.disabled = not bool(_history.call("can_redo"))
	_assembly_symmetry_button.set_pressed_no_signal(AssemblyV7.is_symmetry_enabled(blueprint))
	_snap_button.set_pressed_no_signal(AssemblyV7.is_snap_to_surface(blueprint))


func _on_category_button_pressed(category_id: String) -> void:
	_end_gesture()
	_browse_all = category_id == "all_parts"
	if not _browse_all:
		_last_mode_category = category_id
		current_category = category_id
	selected_body_segment = -1
	_refresh_category_buttons()
	_refresh_part_palette()
	_refresh_stats_panel()


func _select_part_by_index(index: int) -> void:
	if _syncing_ui:
		return
	var placement: Dictionary = Blueprint.get_part_placement(blueprint, index)
	if placement.is_empty():
		return
	if _studio_mode != "parts":
		_set_mode("parts")
	_editing_terminal = false
	selected_part_index = index
	# Keep the viewport fixed while a selection becomes a drag. The gear
	# opens the detailed inspector without changing the selected part.
	current_category = str(placement.get("category", "eyes"))
	_last_mode_category = current_category
	_refresh_category_buttons()
	_refresh_part_palette()
	_refresh_part_selection()
	_refresh_stats_panel()


func _refresh_part_selection() -> void:
	_refresh_preview()


func _choose_motion(mode: String) -> void:
	_motion_choice = mode
	_preview.call("set_motion", mode)
	_refresh_part_palette()


func _begin_gesture() -> void:
	_gesture = true
	_gesture_recorded = false


func _end_gesture() -> void:
	var finish_preview: bool = is_instance_valid(_preview) and _preview is StudioPreview and _preview.transient
	_wheel_timer.stop()
	_wheel_target = ""
	_gesture = false
	_gesture_recorded = false
	_direct_edit.clear()
	_grab_offset = Vector2.ZERO
	_drag_started = false
	_drag_spine = -1
	_drag_part = false
	_orbiting = false
	_last_edit_label = ""
	if finish_preview:
		_refresh_preview()
		_refresh_stats_panel()
	_update_builder_toolbar()


func _begin_direct_edit(point: Vector2) -> void:
	_begin_gesture()
	_drag_cursor = point
	_direct_edit = {"start": point, "original": blueprint.duplicate(true),
		"undo": _history._undo_stack.duplicate(), "redo": _history._redo_stack.duplicate()}
	_drag_started = false


func _begin_wheel_edit(target: String) -> void:
	# A run of notches over one section is a single undoable edit.
	if target != _wheel_target:
		_end_gesture()
		_begin_direct_edit(Vector2.ZERO)
		_wheel_target = target
	_wheel_timer.start(0.18)


func _cancel_direct_edit() -> void:
	blueprint = _direct_edit.original
	_history._undo_stack = _direct_edit.undo
	_history._redo_stack = _direct_edit.redo
	_refresh_preview()
	_refresh_stats_panel()
	_end_gesture()
	_set_builder_status("EDITOR_EDIT_CANCELLED")


func _record_before_edit(label: String, force_new_entry: bool = false) -> void:
	if _suppress_history or (_gesture and _gesture_recorded):
		return
	super._record_before_edit(label, force_new_entry or _gesture)
	if _gesture:
		_gesture_recorded = true


func _apply_restored_blueprint(restored: Dictionary, status_text: String) -> void:
	var selected: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	var uid: String = str(selected.get("uid", ""))
	var terminal: bool = _editing_terminal
	super._apply_restored_blueprint(restored, status_text)
	if uid.is_empty():
		return
	for index in range(blueprint.get("parts", []).size()):
		if str(blueprint["parts"][index].get("uid", "")) == uid:
			selected_part_index = index
			_editing_terminal = terminal
			_refresh_preview()
			_refresh_stats_panel()
			break


func _change_shape(value: float, field: String) -> void:
	if _syncing_ui or (selected_body_segment < 0 and field != "length"):
		return
	_record_before_edit("Körper formen")
	_prepare_surface_anchors()
	if field == "length":
		SpineProfile.set_body_length_scale(blueprint, value)
	else:
		var segment: Dictionary = SpineProfile.get_segment(blueprint, selected_body_segment)
		segment[field] = value
		SpineProfile.set_segment(blueprint, selected_body_segment, segment)
	_refresh_sculpt_edit()


func _refresh_sculpt_edit() -> void:
	if _gesture and _studio_mode == "body" and not _preview.show_body_attachments:
		AnatomyV7.rebind_all_parts(blueprint)
		if _preview.reshape_in_place():
			var segment: Dictionary = SpineProfile.get_segment(blueprint, selected_body_segment)
			for field: String in _sliders:
				var value: float = SpineProfile.get_body_length_scale(blueprint) if field == "length" else float(segment.get(field, 1.0))
				_sliders[field].set_value_no_signal(value)
			_canvas.queue_redraw()
			return
	_refresh_preview()
	_refresh_stats_panel()


func _change_color(color: Color, field: String) -> void:
	if _syncing_ui:
		return
	_record_before_edit("Farbe ändern")
	var appearance: Dictionary = blueprint.get("appearance", {})
	appearance[field] = color.to_html(false)
	blueprint["appearance"] = appearance
	_refresh_preview()


func _apply_body_preset(preset: String) -> void:
	if not Forms.FORMS.has(preset): return
	_end_gesture()
	_record_before_edit("Körperform " + preset, true)
	_prepare_surface_anchors()
	Forms.shape(blueprint, preset)
	AnatomyV7.rebind_all_parts(blueprint)
	_refresh_all()
	_frame_creature()
	_set_builder_status("EDITOR_STATUS_PRESET")


func _input(event: InputEvent) -> void:
	# Releases must end a drag even when the mouse has crossed a panel. Canvas
	# presses are handled through GUI routing so buttons never leak into 3D.
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _drag_part and _drag_started and _studio_mode == "parts":
			if _left_panel.get_global_rect().has_point(event.position) or _quick_remove.get_global_rect().has_point(event.position):
				# Discard the intermediate movement, so Undo restores the original socket.
				_cancel_direct_edit()
				_remove_selection()
				get_viewport().set_input_as_handled()
				return
		if not event.pressed or not _wheel_target.is_empty():
			_end_gesture()
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if not _direct_edit.is_empty():
			_cancel_direct_edit()
			get_viewport().set_input_as_handled()
			return
		_end_gesture()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		_handle_key(event)


func _handle_key(event: InputEventKey) -> void:
	if _is_typing_text() or not event.pressed or event.echo:
		return
	if _gesture and (event.keycode in [KEY_F, KEY_DELETE, KEY_BACKSPACE] or (event.ctrl_pressed and event.keycode in [KEY_S, KEY_Z, KEY_Y, KEY_D])):
		_end_gesture()
	if event.keycode == KEY_F:
		_frame_creature()
	elif event.keycode in [KEY_1, KEY_2, KEY_3] and not event.ctrl_pressed and not event.alt_pressed:
		_set_view(event.keycode - KEY_1 + 1)
	elif event.ctrl_pressed and event.keycode == KEY_S:
		_save_blueprint()
	elif event.ctrl_pressed and event.keycode == KEY_Z:
		_redo_edit() if event.shift_pressed else _undo_edit()
	elif event.ctrl_pressed and event.keycode == KEY_Y:
		_redo_edit()
	elif event.ctrl_pressed and event.keycode == KEY_D:
		_duplicate_selected_part()
	elif event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		_remove_selection()
	else:
		return
	get_viewport().set_input_as_handled()


func handle_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var position: Vector2 = event.position + _canvas.global_position
		if not event.pressed:
			if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
				_end_gesture()
			return
		get_viewport().gui_release_focus()
		if event.button_index == MOUSE_BUTTON_MIDDLE and _studio_mode == "parts":
			var hit_index := _pick_part_at_screen_position(position)
			if hit_index >= 0:
				_select_part_by_index(hit_index)
				_remove_selection()
				return
		if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if not _direct_edit.is_empty(): return
			_begin_gesture()
			_orbiting = true
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if _studio_mode == "body":
				var picked: int = _body_point_at(position)
				if picked >= 0:
					selected_body_segment = picked
					selected_part_index = -1
					_preview.selected_body_segment = picked
					_canvas.queue_redraw()
					_refresh_stats_panel()
					_begin_direct_edit(position)
					_drag_spine = picked
					return
			if _studio_mode == "parts":
				var picked: int = _pick_part_at_screen_position(position)
				if picked >= 0:
					if picked != selected_part_index:
						_select_part_by_index(picked)
					var hit: Dictionary = _surface_hit(position)
					_drag_side = signf(hit["position"].x) if not hit.is_empty() and absf(hit["position"].x) > 0.01 else 1.0
					_begin_direct_edit(position)
					var part: Dictionary = blueprint.parts[picked]
					var anchor := Blueprint._as_vector3(part.position)
					if part.get("mirrored", false):
						var other := Vector3(-anchor.x, anchor.y, anchor.z)
						if _camera.unproject_position(_preview.to_global(other)).distance_squared_to(position) < _camera.unproject_position(_preview.to_global(anchor)).distance_squared_to(position):
							anchor = other
						_drag_side = -1.0 if anchor.x < 0.0 else 1.0
					_grab_offset = _camera.unproject_position(_preview.to_global(anchor)) - position
					_drag_part = true
					return
			_begin_gesture()
			_orbiting = true
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if _gesture and _wheel_target.is_empty(): return
			var step: float = 0.08 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.08
			step *= event.factor if event.factor > 0 else 1.0
			var under := _body_point_at(position) if _studio_mode == "body" else -1
			if event.alt_pressed:
				_zoom_camera(-step * 4.0)
			elif event.ctrl_pressed and _studio_mode == "body":
				_begin_wheel_edit("length")
				_change_shape(SpineProfile.get_body_length_scale(blueprint) + step, "length")
			elif under >= 0:
				_begin_wheel_edit("radius_%d" % under)
				selected_body_segment = under
				_record_before_edit("Körperradius")
				_prepare_surface_anchors()
				SpineProfile.adjust_segment(blueprint, selected_body_segment, step, step if not event.shift_pressed else 0.0, 0.0)
				_refresh_sculpt_edit()
			elif _studio_mode == "parts" and selected_part_index >= 0:
				_begin_wheel_edit("part_%d" % selected_part_index)
				_scale_selected_part_from_mouse(step)
			else:
				_zoom_camera(-step * 4.0)
	elif event is InputEventMouseMotion:
		if not _wheel_target.is_empty(): return
		if not _direct_edit.is_empty() and not _drag_started:
			var distance: Vector2 = event.position + _canvas.global_position - Vector2(_direct_edit.start)
			if distance.length_squared() < 9.0: return
			_drag_started = true
			event = event.duplicate()
			event.relative = distance
		if _orbiting:
			var yaw := wrapf(_preview_pivot.rotation.y + event.relative.x * 0.008, -PI, PI)
			_preview_pivot.rotation = Vector3(0, yaw, 0)
			_rotate_preview_x(rad_to_deg(event.relative.y * 0.005))
			_canvas.queue_redraw()
		elif _drag_spine >= 0:
			_drag_body_point(event)
		elif _drag_part and selected_part_index >= 0:
			if event.alt_pressed:
				_record_before_edit("Teil drehen")
				var part: Dictionary = blueprint["parts"][selected_part_index]
				var key: String = "end_rotation" if _editing_terminal else "rotation"
				var angles: Vector3 = Blueprint._as_vector3(part.get(key, Vector3.ZERO))
				angles += Vector3(-event.relative.y, event.relative.x * _drag_side, 0.0) * (0.15 if event.shift_pressed else 0.6)
				part[key] = Vector3(wrapf(angles.x, -180, 180), wrapf(angles.y, -180, 180), wrapf(angles.z, -180, 180))
				_refresh_part_edit("rotation")
			elif not _editing_terminal:
				_drag_cursor += event.relative * (0.25 if event.shift_pressed else 1.0)
				var target: Vector2 = _drag_cursor + _grab_offset
				if AssemblyV7.is_snap_to_surface(blueprint) and _surface_hit(target).is_empty():
					target = _drag_cursor
				_move_part_to_cursor(target)


func _body_point_at(point: Vector2) -> int:
	# Clicking the silhouette selects the nearest section of the spine,
	# even where two screen-space handles overlap in a front view.
	var handle := _pick_spine_segment(point)
	if handle >= 0:
		var node: Node3D = _preview.get_node("BodyV4/SpineHandleV4_%d" % handle)
		if _camera.unproject_position(node.global_position).distance_to(point) <= 16.0: return handle
	var hit := _surface_hit(point)
	if hit.is_empty(): return -1
	var segments: Array = SpineProfile.get_segments(blueprint)
	var best := 0
	for index in range(1, segments.size()):
		if absf(segments[index].t - hit.t) < absf(segments[best].t - hit.t): best = index
	return best


func _drag_body_point(event: InputEventMouseMotion) -> void:
	_record_before_edit("Körperpunkt ziehen")
	_prepare_surface_anchors()
	var depth: float = _camera.global_position.distance_to(_preview.global_position)
	var pixel_scale: float = 2.0 * depth * tan(deg_to_rad(_camera.fov * 0.5)) / get_viewport().get_visible_rect().size.y
	var world_delta: Vector3 = (_camera.global_basis.x * event.relative.x - _camera.global_basis.y * event.relative.y) * pixel_scale
	var local_delta: Vector3 = _preview.global_basis.inverse() * world_delta
	if event.shift_pressed: local_delta *= 0.25
	var body_scale: float = Blueprint.get_body_scale(blueprint)
	var base_length: float = Blueprint.get_body_shape(blueprint).z * body_scale
	var full_length: float = base_length * SpineProfile.get_body_length_scale(blueprint)
	SpineProfile.move_knot(blueprint, _drag_spine, local_delta.z / maxf(full_length, 0.01), local_delta.y / body_scale)
	if _drag_spine == 0 or _drag_spine == 6:
		var direction: float = -1.0 if _drag_spine == 0 else 1.0
		SpineProfile.adjust_body_length(blueprint, local_delta.z * 2.0 * direction / base_length)
	_refresh_sculpt_edit()


func _surface_hit(screen_position: Vector2) -> Dictionary:
	if _studio_mode == "parts" and not _drag_part:
		for index in range(7):
			var socket: Dictionary = _preview.call("center_socket", index)
			var screen: Vector2 = _camera.unproject_position(_preview.to_global(socket["position"] + Vector3.UP * 0.025))
			if screen.distance_to(screen_position) <= 14.0:
				return socket
	var origin: Vector3 = _preview.to_local(_camera.project_ray_origin(screen_position))
	var direction: Vector3 = (_preview.global_basis.inverse() * _camera.project_ray_normal(screen_position)).normalized()
	var length: float = Blueprint.get_body_shape(blueprint).z * Blueprint.get_body_scale(blueprint) * SpineProfile.get_body_length_scale(blueprint)
	var skin: MeshInstance3D = _preview.get_node_or_null("BodyV4/SculptedSkin")
	if skin == null or not (skin.mesh is ArrayMesh):
		return {}
	var hit: Dictionary = Voxels.raycast(skin.mesh, origin, direction)
	if not hit.is_empty():
		hit["t"] = clampf(hit["position"].z / maxf(length, 0.01) + 0.5, 0.002, 0.998)
	return hit


func can_drop_part(part_id: String, screen_position: Vector2) -> bool:
	if _studio_mode != "parts" or _is_pointer_over_editor_panel(screen_position):
		return false
	var progression := get_node_or_null("/root/ProgressionService")
	if not PartLibrary.is_terminal(part_id) and progression != null and not bool(progression.call("is_part_unlocked", part_id)):
		return false
	var definition: Dictionary = PartLibrary.get_part(part_id)
	if definition.is_empty() or not definition.has("voxels"):
		return false
	if PartLibrary.is_terminal(part_id):
		var index: int = _pick_part_at_screen_position(screen_position)
		return _accepts_terminal(index, part_id)
	return not _surface_hit(screen_position).is_empty()


func clear_drop_model() -> void:
	if is_instance_valid(_drag_model): _drag_model.queue_free()
	if is_instance_valid(_drag_mirror): _drag_mirror.queue_free()
	_drag_model_id = ""
	_drag_model = null
	_drag_mirror = null


func preview_drop(id: String, pixel: Vector2) -> bool:
	const Geometry = preload("res://creatures/editor/creature_part_geometry.gd")
	if not can_drop_part(id, pixel):
		clear_drop_model()
		return false
	var terminal := PartLibrary.is_terminal(id)
	var definition := PartLibrary.get_part(id)
	var category := str(definition.get("category", ""))
	var point: Vector3
	var paired := false
	if terminal:
		var limb := _pick_part_at_screen_position(pixel)
		var best := INF
		for child in _preview.get_children():
			if child.get_meta("creature_part_index", -1) != limb: continue
			var socket: Node3D = child.get_meta("sculpt_limb_rig", {}).get("socket")
			if not is_instance_valid(socket): continue
			var dist := _camera.unproject_position(socket.global_position).distance_squared_to(pixel)
			if dist < best:
				best = dist
				point = _preview.to_local(socket.global_position)
		if best == INF: return false
		paired = blueprint.parts[limb].get("mirrored", false)
	else:
		var hit := _surface_hit(pixel)
		point = hit.position
		paired = AssemblyV7.is_symmetry_enabled(blueprint) and PartLibrary.is_default_mirrored(category, id)
		if hit.get("center", false) or (paired and _near_seam(point, Surface.section(blueprint, hit.t).radius.x, false)):
			paired = false
			point.x = 0.0
	if _drag_model_id != id or not is_instance_valid(_drag_model):
		clear_drop_model()
		_drag_model_id = id
		_drag_model = Node3D.new()
		_drag_model.set_meta("skin_blueprint", blueprint)
		_preview.add_child(_drag_model)
		if terminal:
			Geometry._terminal(_drag_model, id, Surface.colors(blueprint)[0], Color("e3d5b0"))
		else:
			Geometry.build(_drag_model, definition, {"part_id": id, "category": category, "part_revision": Geometry.Revisions.current_revision(id)}, blueprint)
		for mesh in _drag_model.find_children("*", "GeometryInstance3D", true, false):
			mesh.transparency = 0.28
		_drag_model.scale = Vector3.ONE * float(definition.get("default_scale", 1.0))
		_drag_mirror = _drag_model.duplicate(0)
		_preview.add_child(_drag_mirror)
	_drag_model.position = point
	_drag_mirror.visible = paired
	_drag_mirror.position = Vector3(-point.x, point.y, point.z)
	return true


func drop_part(part_id: String, screen_position: Vector2) -> void:
	clear_drop_model()
	if not can_drop_part(part_id, screen_position):
		return
	if PartLibrary.is_terminal(part_id):
		selected_part_index = _pick_part_at_screen_position(screen_position)
		_set_terminal(part_id)
		return
	var hit: Dictionary = _surface_hit(screen_position)
	var candidate: Dictionary = blueprint.duplicate(true)
	var index: int = Blueprint.add_part(candidate, part_id)
	if index < 0 or Blueprint.calculate_complexity(candidate) > Blueprint.COMPLEXITY_LIMIT:
		_set_builder_status("EDITOR_STATUS_TOO_MANY")
		return
	_record_before_edit("Teil anbauen", true)
	blueprint = candidate
	selected_part_index = index
	_editing_terminal = false
	AssemblyV7.Contract.PartRevisions.update_mouth(blueprint["parts"][index])
	SurfaceSocketsV7.apply_symmetry(blueprint, index, AssemblyV7.is_symmetry_enabled(blueprint) and bool(PartLibrary.get_part(part_id).get("default_mirrored", true)))
	AnatomyV7.ensure_anchors(blueprint, true)
	hit["drop"] = true
	_place_on_hit(index, hit)
	current_category = str(blueprint["parts"][index]["category"])
	_refresh_all()
	_set_builder_status("EDITOR_STATUS_ADDED")


func _near_seam(point: Vector3, radius: float, was_centered: bool) -> bool:
	# Two thresholds prevent a jittering pair at the edge of the seam.
	return absf(point.x) <= clampf(radius * (0.25 if was_centered else 0.17), 0.055, 0.19)


func _place_on_hit(index: int, hit: Dictionary) -> void:
	var part: Dictionary = blueprint["parts"][index]
	var point: Vector3 = hit["position"]
	var cross: Dictionary = Surface.section(blueprint, float(hit["t"]))
	var radius: Vector2 = cross["radius"]
	var paired: bool = PartLibrary.is_default_mirrored(part.category, part.part_id)
	if paired and AssemblyV7.is_symmetry_enabled(blueprint) and (_drag_part or bool(hit.get("drop", false))):
		var centered := _near_seam(point, radius.x, part.get("center_locked", false))
		part.center_locked = centered
		part.mirrored = not centered
	if bool(hit.get("center", false)):
		part["center_locked"] = true
		part["mirrored"] = false
	if bool(part.get("center_locked", false)):
		point.x = 0.0
	part["anchor_t"] = hit["t"]
	part["anchor_side"] = clampf(point.x / maxf(radius.x * 1.04, 0.01), -1.0, 1.0)
	part["anchor_vertical"] = clampf((point.y - cross["center"].y) / maxf(radius.y * 1.10, 0.01), -1.0, 1.0)
	part["anchor_surface_offset"] = Vector3.ZERO
	part["manual_offset"] = Vector3.ZERO
	part["anchor_locked"] = true
	part["socket_type"] = "surface"
	# Mirrored placements store one side, while the renderer constructs both.
	if bool(part.get("mirrored", false)):
		part["anchor_side"] = absf(float(part["anchor_side"]))
	AnatomyV7.rebind_part(blueprint, index)


func _move_part_to_cursor(position: Vector2) -> void:
	if _is_pointer_over_editor_panel(position):
		return
	if AssemblyV7.is_snap_to_surface(blueprint):
		var hit: Dictionary = _surface_hit(position)
		if hit.is_empty():
			return
		_record_before_edit("Teil verschieben")
		_place_on_hit(selected_part_index, hit)
	else:
		var part: Dictionary = blueprint["parts"][selected_part_index]
		var current: Vector3 = Blueprint._as_vector3(part.get("position", Vector3.ZERO))
		if _drag_part and part.get("mirrored", false):
			current.x = absf(current.x) * _drag_side
		var normal: Vector3 = _camera.global_basis.z
		var origin: Vector3 = _camera.project_ray_origin(position)
		var direction: Vector3 = _camera.project_ray_normal(position)
		var denominator: float = normal.dot(direction)
		if absf(denominator) < 0.0001:
			return
		var distance: float = normal.dot(_preview.to_global(current) - origin) / denominator
		var desired: Vector3 = _preview.to_local(origin + direction * distance)
		_record_before_edit("Teil frei verschieben")
		if _drag_part and AssemblyV7.is_symmetry_enabled(blueprint) and PartLibrary.is_default_mirrored(part.category, part.part_id):
			var cross: Dictionary = Surface.section(blueprint, float(part.get("anchor_t", 0.5)))
			var centered := _near_seam(desired, cross.radius.x, part.get("center_locked", false))
			part.center_locked = centered
			part.mirrored = not centered
			if centered:
				desired.x = 0.0
				part.anchor_side = 0.0
		if bool(part.get("mirrored", false)):
			desired.x = absf(desired.x)
		var anchor: Vector3 = AnatomyV7.get_anchor_position(blueprint, part)
		var shape: Vector3 = Blueprint.get_body_shape(blueprint) * Blueprint.get_body_scale(blueprint)
		shape.z *= SpineProfile.get_body_length_scale(blueprint)
		var limit: Vector3 = AttachmentNormalizerV7._get_maximum_offset(str(part.get("category", "")), shape)
		var offset: Vector3 = (desired - anchor).clamp(-limit, limit)
		offset = offset.limit_length(limit.length() * 0.70)
		part["position"] = anchor + offset
		if part.get("center_locked", false): part.position.x = 0.0
		AnatomyV7.capture_manual_offset(blueprint, selected_part_index)
	_refresh_part_edit("position")


func _is_pointer_over_editor_panel(position: Vector2) -> bool:
	for panel: Control in [_left_panel, _right_panel, _bottom_panel, _header, _metrics]:
		if panel != null and panel.is_visible_in_tree() and panel.get_global_rect().has_point(position):
			return true
	return false


func _on_name_changed(value: String) -> void:
	if str(blueprint.get("name", "")) == value:
		return
	_record_before_edit("Kreatur benennen")
	blueprint["name"] = value.strip_edges()


func _save_migrated_assembly_without_revision() -> void:
	pass # Opening the workshop does not overwrite the saved design.


func _save_blueprint() -> void:
	_last_save_ok = false
	if blueprint.has("_protected_design_source") or not AssemblyV7.Contract.version_error(blueprint, "creature").is_empty():
		_set_builder_status("EDITOR_STATUS_SAVE_FAILED")
		return
	blueprint["name"] = _creature_name_edit.text.strip_edges()
	if str(blueprint["name"]).is_empty():
		blueprint["name"] = "Neue Kreatur"
	var candidate: Dictionary = blueprint.duplicate(true)
	AssemblyV7.normalize(candidate)
	AnatomyV7.rebind_all_parts(candidate)
	var design_id: String = str(candidate.get("design_id", ""))
	# Undo restores geometry and appearance, but must never reuse a revision
	# already written for this design earlier in the same editing session.
	candidate["assembly"]["revision"] = maxi(AssemblyV7.get_revision(candidate), int(_saved_revisions.get(design_id, 0)))
	AssemblyV7.increment_revision(candidate)
	var result: Error = AssemblyV7.save_to_file(candidate)
	if result != OK:
		_set_builder_status("EDITOR_STATUS_SAVE_FAILED")
		return
	blueprint = candidate
	_saved_revisions[design_id] = AssemblyV7.get_revision(candidate)
	_last_save_ok = true
	_saved_fingerprint = _fingerprint()
	# The canonical V7 design is authoritative. Keep undo history after save.
	_refresh_stats_panel()
	_set_workshop_status("EDITOR_STATUS_SAVED", {"name": str(blueprint.get("name", "Kreatur")), "revision": AssemblyV7.get_revision(blueprint)})


func _play_test_placeholder() -> void:
	_save_blueprint()
	if not _last_save_ok:
		return
	var result: Error
	if get_node("/root/GameState").campaign_scene() == "res://main/spherical_campaign.tscn":
		result = get_node("/root/SessionFlow").return_from_editor()
	else:
		result = get_tree().change_scene_to_file(MAIN_SCENE_PATH)
	if result != OK:
		_set_builder_status("EDITOR_STATUS_WORLD_FAILED")


func _fingerprint() -> String:
	var content: Dictionary = blueprint.duplicate(true)
	content.erase("assembly")
	return JSON.stringify(content).sha256_text()


func _set_view(index: int) -> void:
	_end_gesture()
	_preview_pivot.rotation_degrees = Vector3(0, [180.0, 90.0, 132.0][index - 1], 0)
	_rotate_preview_x(_framed_elevation + _camera.rotation_degrees.x)
	_canvas.queue_redraw()


func _zoom_camera(amount: float) -> void:
	var focus := Vector3(0, _focus_y, 0)
	var offset: Vector3 = _camera.position - focus
	var factor := clampf(offset.length() + amount, 2.8, 24.5) / offset.length()
	_camera.position = focus + offset * factor
	_camera.h_offset *= factor
	_camera.v_offset *= factor
	_canvas.queue_redraw()


func _frame_creature() -> void:
	if not is_instance_valid(_preview):
		return
	var shape: Vector3 = Blueprint.get_body_shape(blueprint) * Blueprint.get_body_scale(blueprint)
	shape.z *= SpineProfile.get_body_length_scale(blueprint)
	var radius: float = maxf(shape.z * 0.65, maxf(shape.x, shape.y) * 1.5)
	var screen := get_viewport().get_visible_rect().size
	var free_width := screen.x - (_left_panel.size.x if _left_panel.visible else 0.0) - _right_inset()
	var available := maxf(0.25, free_width / screen.x)
	var bounds := _geometry_bounds(_preview)
	# Reserve space above the head for the profile handles and the hint.
	# High necks otherwise start underneath the caption.
	var vertical := maxf(0.15, (_left_panel.size.y - 36.0) / screen.y)
	var tangent := tan(deg_to_rad(_camera.fov * 0.5))
	var distance := maxf(radius / sqrt(available), bounds.size.y * 0.62 / vertical) / tangent
	# Include the ends of an asymmetric tail, muzzle and wings as the
	# turntable rotates. Reserve the panel gutters and a small inner margin.
	# Compute this only on fit, so orbiting never changes the chosen zoom.
	if bounds.has_volume():
		var extent := bounds.position.abs().max(bounds.end.abs())
		var reach := Vector2(extent.x, extent.z).length()
		var half_angle := atan(tangent * maxf(160.0, free_width - 60.0) / screen.y)
		distance = maxf(distance, reach / sin(half_angle))
	_focus_y = bounds.get_center().y + 0.14 if bounds.has_volume() else 0.05
	_camera.position = Vector3(0, _focus_y + 1.25, clampf(distance, 5.6, 24.0))
	_camera.look_at(Vector3(0, _focus_y, 0))
	_framed_elevation = -_camera.rotation_degrees.x
	_center_workshop_camera()
	if is_instance_valid(_canvas): _canvas.queue_redraw()


func _prepare_surface_anchors() -> void:
	var assembly: Dictionary = blueprint.get("assembly", {})
	if int(assembly.get("sculpt_surface_bindings", 0)) == 1:
		return
	var length: float = Blueprint.get_body_shape(blueprint).z * Blueprint.get_body_scale(blueprint) * SpineProfile.get_body_length_scale(blueprint)
	for part: Dictionary in blueprint.get("parts", []):
		if str(part.get("category", "")) in ["mouth", "head", "tail"]:
			continue
		# Preserve a hand-positioned part when converting an older blueprint.
		if not Blueprint._as_vector3(part.get("manual_offset", Vector3.ZERO)).is_zero_approx():
			continue
		var point: Vector3 = Blueprint._as_vector3(part.get("position", Vector3.ZERO))
		var t: float = clampf(point.z / maxf(length, 0.01) + 0.5, 0.035, 0.965)
		var cross: Dictionary = Surface.section(blueprint, t)
		var radius: Vector2 = cross["radius"]
		var direction := Vector2(point.x / radius.x, (point.y - cross["center"].y) / radius.y).normalized()
		if direction.length_squared() < 0.01:
			direction = Vector2.UP
		var cap: float = sqrt(maxf(0.0001, 1.0 - pow(absf(t * 2.0 - 1.0), 18.0)))
		part["anchor_t"] = t
		part["anchor_side"] = direction.x * cap / 1.04
		part["anchor_vertical"] = direction.y * cap / 1.10
		part["anchor_surface_offset"] = Vector3.ZERO
		part["manual_offset"] = Vector3.ZERO
		part["anchor_locked"] = true
	assembly["sculpt_surface_bindings"] = 1
	blueprint["assembly"] = assembly
	AnatomyV7.rebind_all_parts(blueprint)


func _geometry_bounds(node: Node3D, transform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var result := AABB()
	var initialized: bool = false
	for child in node.get_children():
		if not (child is Node3D) or child is CollisionObject3D or child.get_meta("editor_guide", false):
			continue
		var local: Transform3D = transform * child.transform
		if child is MeshInstance3D and child.mesh != null:
			var bounds: AABB = local * child.mesh.get_aabb()
			result = result.merge(bounds) if initialized else bounds
			initialized = true
		else:
			var bounds: AABB = _geometry_bounds(child, local)
			if bounds.has_volume():
				result = result.merge(bounds) if initialized else bounds
				initialized = true
	return result


func _update_plinth() -> void:
	var plinth: Node3D = get_node_or_null("SculptingPlinth")
	var rim: Node3D = get_node_or_null("PlinthRim")
	if plinth == null or rim == null:
		return
	var bounds: AABB = _geometry_bounds(_preview)
	if bounds.has_volume():
		var ground: float = float(_preview.get_meta("ground_y", bounds.position.y))
		plinth.position.y = ground
		rim.position.y = ground + 0.015


func _reset_blueprint() -> void:
	super._reset_blueprint()
	_set_mode("body")
	_frame_creature()
	_set_builder_status("EDITOR_STATUS_NEW")


func _load_blueprint() -> void:
	super._load_blueprint()
	var design_id: String = str(blueprint.get("design_id", ""))
	_saved_revisions[design_id] = maxi(AssemblyV7.get_revision(blueprint), int(_saved_revisions.get(design_id, 0)))
	_set_mode("body")
	_frame_creature()
	_set_builder_status("EDITOR_STATUS_LOADED")


func _on_workshop_language(_language: String) -> void:
	EditorText.refresh(_ui_root)
	_refresh_workshop_copy()
	_queue_workshop_layout()


func _refresh_workshop_copy() -> void:
	if _palette_title == null:
		return
	_palette_title.text = EditorText.text("EDITOR_PALETTE_" + _studio_mode.to_upper())
	var help_key := "EDITOR_COURSE_HELP" if _studio_mode == "test" else "EDITOR_HELP_" + _studio_mode.to_upper()
	if _studio_mode == "paint":
		help_key = "EDITOR_HELP_SKIN"
	elif _studio_mode == "parts" and not _browse_all and current_category in ["feet", "hands"]:
		help_key = "EDITOR_HELP_END"
	_help_label.text = EditorText.text(help_key)
	if _studio_mode == "parts" and is_instance_valid(_hint_target):
		_show_part_hint(_hint_target)
	if _stage_caption != null:
		_stage_caption.text = EditorText.text("EDITOR_CAPTION_" + _studio_mode.to_upper())
	if _stats_label == null:
		return
	var values: Dictionary = {"used": Blueprint.calculate_complexity(blueprint), "limit": Blueprint.COMPLEXITY_LIMIT}
	var stats := Blueprint.calculate_stats(blueprint)
	for field: String in ["speed", "attack", "defense", "perception"]:
		values[field] = EditorText.Text.number(float(stats.get(field, 0)), 1)
	_stats_label.text = EditorText.format_text("EDITOR_STATS", values)
	for key: String in _metric_values:
		_metric_values[key].text = "%d/%d" % [values.used, values.limit] if key == "complexity" else values[key]
	_selection_label.text = EditorText.format_text("EDITOR_POINT", {"point": selected_body_segment + 1}) if selected_body_segment >= 0 else EditorText.text("EDITOR_SELECT_POINT")
	if _studio_mode != "body":
		_selection_label.text = EditorText.text({"parts": "EDITOR_SELECT_PART", "paint": "EDITOR_YOUR_PALETTE", "test": "EDITOR_MOTION_PREVIEW"}[_studio_mode])
	var selected: Dictionary = Blueprint.get_part_placement(blueprint, selected_part_index)
	if not selected.is_empty() and _studio_mode == "parts":
		var id := str(selected.get("end_part_id" if _editing_terminal else "part_id", ""))
		_selection_label.text = EditorText.part(PartLibrary.get_part(id)) if not id.is_empty() else EditorText.text("EDITOR_FOOT" if str(selected.get("category", "")) == "legs" else "EDITOR_HAND")
		if not _editing_terminal and selected.category in ["arms", "legs"] and _stage_caption != null:
			_stage_caption.text = _selection_label.text + "   ·   " + EditorText.text("EDITOR_TOOL_JOINT")
	for index in mini(_part_list.item_count, blueprint.get("parts", []).size()):
		var placement: Dictionary = blueprint["parts"][index]
		var definition: Dictionary = PartLibrary.get_part(str(placement.get("part_id", "")))
		_part_list.set_item_text(index, ("↔  " if bool(placement.get("mirrored", false)) else "•  ") + EditorText.part(definition))
		var end_id := str(placement.get("end_part_id", ""))
		_part_list.set_item_tooltip(index, EditorText.part(PartLibrary.get_part(end_id)) if not end_id.is_empty() else "")
	for field: String in _part_fields:
		var control: Control = _part_fields[field]
		if control.has_meta("editor_axis"):
			control.tooltip_text = EditorText.text(["EDITOR_AXIS_X", "EDITOR_AXIS_Y", "EDITOR_AXIS_Z"][int(control.get_meta("editor_axis"))]) + (EditorText.text("EDITOR_DEGREES") if control.get_meta("editor_degrees") else "")
	if _builder_status_label != null:
		_builder_status_label.text = EditorText.render(_status_message) if not _status_message.is_empty() else ""
	if _pane_toggle != null:
		var toggle_key := "EDITOR_SHOW_PALETTE" if _inspector_open else "EDITOR_SHOW_INSPECTOR"
		if _studio_mode == "paint": toggle_key = "EDITOR_PALETTE_PAINT" if _inspector_open else "APPEARANCE_TITLE"
		EditorText.bind(_pane_toggle, "text", toggle_key)


func _set_builder_status(status_text: String) -> void:
	_set_workshop_status(str(EditorText.LEGACY_STATUS.get(status_text, status_text)), {})


func _set_workshop_status(key: String, values: Dictionary) -> void:
	_status_key = key
	_status_values = values.duplicate(true)
	_status_message = {"key": key, "values": _status_values}
	if _builder_status_label != null:
		_builder_status_label.text = EditorText.format_text(key, values)
		_queue_workshop_layout()


func _toggle_workshop_pane() -> void:
	_inspector_open = not _inspector_open
	_dismiss_part_hint()
	if _inspector_open and _studio_mode == "parts": _right_panel.get_child(0).scroll_vertical = 0
	_refresh_workshop_copy()
	_queue_workshop_layout()


func _queue_workshop_layout() -> void:
	if _layout_queued or not is_inside_tree():
		return
	_layout_queued = true
	call_deferred("_layout_workshop")


func _palette_width(width: float, scale_factor: float) -> float:
	if _studio_mode != "parts": return 300.0 * scale_factor
	return clampf(roundf(width * 0.34), 324.0, 530.0)


func _layout_workshop() -> void:
	if _header == null or _bottom_panel == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	# DisplaySettings already scales the root in a normal game. Only apply the
	# remaining scale here (also supports embedded editor hosts and review scenes).
	var setting := float(get_node("/root/DisplaySettings").ui_scale)
	var font_scale := clampf(setting / get_tree().root.content_scale_factor, 1.0, 1.5)
	if not is_equal_approx(_layout_scale, font_scale):
		_layout_scale = font_scale
		_ui_root.theme.default_font_size = roundi(16 * font_scale)
	_scale_workshop_fonts(_ui_root, font_scale)
	var left_width := _palette_width(viewport_size.x, font_scale)
	var right_width := minf(354.0 * font_scale, maxf(320.0, viewport_size.x - 320.0))
	_compact_workshop = viewport_size.x < left_width + right_width + 300.0 or (_studio_mode == "parts" and viewport_size.y < 530 * font_scale)
	_view_tools.visible = not _compact_workshop
	_view_tools.get_node("FitView").visible = viewport_size.x >= 1310.0 * font_scale
	_inspector.get_node("CompactFitView").visible = _compact_workshop or not _view_tools.get_node("FitView").visible
	for button: Button in _mode_buttons.values():
		button.add_theme_constant_override("icon_max_width", 0 if _compact_workshop else 26)
	_pane_toggle.visible = _compact_workshop
	_left_panel.visible = not _compact_workshop or not _inspector_open
	var browsing := _studio_mode == "parts"
	_right_panel.visible = _inspector_open or (not browsing and not _compact_workshop)
	_metrics.visible = browsing and not _inspector_open
	_expand_details.visible = not _compact_workshop
	_title_label.visible = viewport_size.x >= 760 * font_scale
	_collapse_details.visible = browsing and not _compact_workshop
	_part_grid.columns = 1
	if browsing and _part_grid.get_child_count() > 0 and _part_grid.get_child(0) is PartCard:
		_part_grid.columns = 4 if left_width < 390 else 5
	# Header/footer heights follow wrapping text. Resolve container sorting before
	# measuring, without changing any controls or the editor's operation history.
	get_tree().process_frame.connect(_place_workshop_panels, CONNECT_ONE_SHOT)


func _place_workshop_panels() -> void:
	_layout_queued = false
	var viewport_size := get_viewport().get_visible_rect().size
	var left_width := _palette_width(viewport_size.x, _layout_scale)
	var right_width := minf(354.0 * _layout_scale, maxf(320.0, viewport_size.x - 320.0))
	var header_height := _header.get_combined_minimum_size().y
	var footer_height := _bottom_panel.get_combined_minimum_size().y
	_header.offset_bottom = 14 + header_height
	_bottom_panel.offset_top = -14 - footer_height
	_left_panel.offset_top = 26 + header_height
	_left_panel.offset_bottom = -26 - footer_height
	_left_panel.offset_right = 16 + left_width
	_right_panel.offset_top = 26 + header_height
	_right_panel.offset_bottom = -26 - footer_height
	_right_panel.offset_left = -16 - right_width
	_metrics.offset_top = _left_panel.offset_top
	var rail_height := _metrics.get_combined_minimum_size().y
	_metrics.offset_bottom = _metrics.offset_top + rail_height
	_metrics.visible = _studio_mode == "parts" and not _inspector_open and rail_height <= _left_panel.size.y
	if is_instance_valid(_hint_target): _place_part_hint.call_deferred()
	for tab: Button in _category_grid.get_children():
		tab.custom_minimum_size.y = 32 if _left_panel.size.y < 300 else 42
	if _stage_caption != null:
		_stage_caption.visible = not _compact_workshop
		_stage_caption.offset_left = left_width + 32
		_stage_caption.offset_right = -_right_inset() - 32
		_stage_caption.offset_top = 32 + header_height
		_stage_caption.offset_bottom = 74 + header_height
	if _camera != null:
		var frame_key: Array = [viewport_size, _layout_scale, _compact_workshop, _inspector_open, left_width, _right_inset()]
		if frame_key != _fit_frame_key:
			_fit_frame_key = frame_key
			_frame_creature()
		_center_workshop_camera()
		_canvas.queue_redraw()


func _right_inset() -> float:
	if _right_panel.visible: return _right_panel.size.x
	return _metrics.size.x if _metrics.visible else 0.0


func _center_workshop_camera() -> void:
	if _header == null or _bottom_panel == null: return
	var unit := _camera.position.length() * tan(deg_to_rad(_camera.fov * 0.5)) / maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var left := _left_panel.size.x if _left_panel.visible else 0.0
	var right := _right_inset()
	_camera.h_offset = (right - left) * unit
	_camera.v_offset = (_header.get_combined_minimum_size().y - _bottom_panel.get_combined_minimum_size().y) * unit


func _scale_workshop_fonts(node: Node, font_scale: float) -> void:
	if node is Control and node.has_theme_font_size_override("font_size"):
		if not node.has_meta("editor_font_size"):
			node.set_meta("editor_font_size", maxi(14, node.get_theme_font_size("font_size")))
		node.add_theme_font_size_override("font_size", roundi(int(node.get_meta("editor_font_size")) * font_scale))
	if node is PartCard:
		node.set_text_scale(font_scale)
	for child in node.get_children():
		_scale_workshop_fonts(child, font_scale)


func _set_formatted_status(message: Dictionary) -> void:
	_status_message = message.duplicate(true)
	if _builder_status_label != null:
		_builder_status_label.text = EditorText.render(_status_message)
		_queue_workshop_layout()


func _submit_appearance_edit(command: Dictionary, first_in_gesture: bool) -> bool:
	var result: Dictionary = AppearanceEdits.apply(blueprint, command)
	if result.is_empty(): return false
	if first_in_gesture:
		_end_gesture()
		_record_before_edit("Cosmetic appearance", true)
	blueprint["appearance"] = result.appearance
	blueprint["paint"] = result.paint
	_refresh_preview()
	_refresh_stats_panel()
	return true
