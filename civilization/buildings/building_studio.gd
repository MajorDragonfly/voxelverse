extends Control
## A non-destructive catalogue. Only an explicit start signal changes a draft.
signal preview(design: Dictionary)
signal chosen(copy: Dictionary)
signal blank(kind: String)
signal dismissed

const Blueprint = preload("res://civilization/buildings/building_blueprint.gd")
const Templates = preload("res://civilization/buildings/templates/building_templates.gd")
const Text = preload("res://civilization/buildings/building_editor_text.gd")
const Design = preload("res://ui/design/design_system.gd")

var kind: String
var _entries: Array[Dictionary] = []
var _index := 0
var _types := {}
var _type_column: VBoxContainer
var _styles: Array[Button] = []
var _left: PanelContainer
var _right: PanelContainer
var _summary: Label
var _description: Label
var _requirements: Label
var _use: Button
var _close: Button
var _title: Label
var _hint: Label
var _foot: Label


func _ready() -> void:
	theme = Design.theme()
	theme.default_font_size = 16
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = _label(self, "BEDITOR_STUDIO_HEADER", Design.TEXT, 24)
	_hint = _label(self, "BEDITOR_STUDIO_HINT", Design.MUTED)
	_close = _button(self, "CancelPreview", "BEDITOR_STUDIO_BACK", dismissed.emit)
	_foot = _label(self, "BEDITOR_STUDIO_VIEW", Design.MUTED)
	_foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_left = _panel()
	_type_column = _scroll_column(_left)
	_label(_type_column, "BEDITOR_STUDIO_KIND", Design.ACCENT, 14)
	for id: String in Blueprint.BUILDING_TYPES:
		var b := _button(_type_column, "Browse_" + id, "BEDITOR_TYPE_" + id.to_upper(), browse.bind(id))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_types[id] = b
	_right = _panel()
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 10)
	_right.add_child(rail)
	var column: VBoxContainer = _scroll_column(rail)
	_label(column, "BEDITOR_STUDIO_VARIANTS", Design.ACCENT, 14)
	for i in 2:
		var b := _button(column, "Style%d" % i, "", _select.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_styles.append(b)
	_summary = _label(column, "", Design.SOCIAL, 15)
	_description = _label(column, "", Design.TEXT)
	column.add_child(HSeparator.new())
	_label(column, "BEDITOR_STUDIO_REQUIREMENTS", Design.ACCENT, 14)
	_requirements = _label(column, "", Design.TEXT)
	_use = _button(rail, "EditPlan", "BEDITOR_STUDIO_USE", _adopt)
	_use.add_theme_stylebox_override("normal", Design.box(Design.ACCENT, Design.ACCENT, 7))
	_use.add_theme_color_override("font_color", Design.INK)
	_button(rail, "EmptyPlan", "BEDITOR_NEW", func(): blank.emit(kind))
	resized.connect(_layout)
	call_deferred("_layout")


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Design.box(Design.PANEL, Design.EDGE, 14))
	add_child(panel)
	return panel


func _scroll_column(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return column


func _label(parent: Control, key: String, color: Color, font_size: int = 16) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not key.is_empty(): Text.bind(label, "text", key)
	parent.add_child(label)
	return label


func _button(parent: Control, id: String, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.custom_minimum_size.y = 42
	button.clip_text = true
	button.add_theme_constant_override("h_separation", 6)
	button.add_theme_stylebox_override("normal", Design.box(Design.PANEL, Design.CONTROL, 7))
	if not key.is_empty(): Text.bind(button, "text", key)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _highlight(button: Button, active: bool) -> void:
	button.add_theme_stylebox_override("normal", Design.box(Design.PRESSED if active else Design.PANEL,
		Design.SOCIAL if active else Design.EDGE, 9))
	button.add_theme_color_override("font_color", Design.SOCIAL if active else Design.TEXT)


func _layout() -> void:
	if not is_node_ready(): return
	var compact: bool = size.x < 1050 or size.y < 680
	var top: float = 86 if compact else 104
	_title.position = Vector2(22, 14)
	_title.size = Vector2(size.x - 212, 34)
	_title.add_theme_font_size_override("font_size", 18 if compact else 24)
	_hint.position = Vector2(22, 51)
	_hint.size = Vector2(size.x - 44, top - 52)
	_hint.add_theme_font_size_override("font_size", 14 if compact else 16)
	_close.position = Vector2(size.x - 184, 12)
	_close.size = Vector2(164, 42)
	_left.position = Vector2(18, top)
	_left.size = Vector2(clampf(size.x * .21, 166, 260), minf(size.y - top - 65, 495))
	_right.size = Vector2(clampf(size.x * .245, 208, 310), minf(size.y - top - 65, 495))
	_right.position = Vector2(size.x - _right.size.x - 18, top)
	_foot.position = Vector2(18, size.y - 47)
	_foot.size = Vector2(size.x - 36, 39)
	for b: Button in _types.values(): b.custom_minimum_size.y = 34 if compact else 43
	_description.visible = not compact
	_requirements.add_theme_font_size_override("font_size", 14 if compact else 16)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_type_column.add_theme_constant_override("separation", 6 if compact else 10)


func rail_width() -> float:
	return maxf(_left.size.x, _right.size.x)


func browse(type_name: String) -> void:
	kind = type_name
	_entries = Templates.studio_entries(kind)
	for id: String in _types: _highlight(_types[id], id == kind)
	for i in _styles.size():
		_styles[i].visible = i < _entries.size()
		if _styles[i].visible: Text.bind(_styles[i], "text", _entries[i].title_key)
	_select(0)


func _select(index: int) -> void:
	_index = index
	for i in _styles.size(): _highlight(_styles[i], i == index)
	if index >= _entries.size():
		_use.disabled = true
		_summary.text = ""
		_requirements.text = ""
		Text.bind(_description, "text", "BUILDING_TEMPLATE_UNAVAILABLE")
		preview.emit({})
		return
	_use.disabled = false
	var entry := _entries[index]
	var design: Dictionary = Templates.load_template(entry.id)
	Text.bind(_description, "text", entry.description_key)
	Text.bind(_summary, "text", Text.message("BEDITOR_STUDIO_METRICS", {
		"count": design.parts.size(), "cost": int(Blueprint.calculate_stats(design).cost),
	}))
	refresh_requirements()
	preview.emit(design)


func refresh_requirements() -> void:
	if _index >= _entries.size(): return
	var rows: Array[String] = []
	for rule: String in Blueprint.Requirements.RULES[kind]:
		rows.append("•  " + Text.render("BEDITOR_REQUIRE_" + rule.to_upper()))
	_requirements.text = "\n".join(rows)


func _adopt() -> void:
	if _index >= _entries.size(): return
	var entry := _entries[_index]
	var copy: Dictionary = Templates.create_copy(entry.id)
	if copy.is_empty(): return
	copy.name = Text.render(entry.title_key)
	chosen.emit(copy)
