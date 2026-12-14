extends Button
## Sample the real part profiles for the catalogue; locked cards show only the outline.
## A cancelled palette drag never changes the creature.
const Parts = preload("res://creatures/editor/creature_part_library.gd")
const EditorText = preload("res://creatures/editor/creature_editor_text.gd")
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
var definition: Dictionary = {}
var category: String = ""
var _portrait: SubViewportContainer
var _title: Label
var _cost: Label
var _scroll: ScrollContainer
static var _last_portrait_frame := -1


func configure(part: Dictionary, category_id: String, available: bool) -> void:
	definition = part
	category = category_id
	disabled = not available
	custom_minimum_size = Vector2(212, 88)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_translation()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_FORBIDDEN


func refresh_translation() -> void:
	tooltip_text = EditorText.part(definition) + "\n" + EditorText.part(definition, "description") + "\n" + EditorText.text("EDITOR_CARD_UNLOCK" if disabled else "EDITOR_CARD_HINT")
	if _title != null:
		_title.text = EditorText.part(definition)
		_cost.text = EditorText.text("EDITOR_CARD_LOCKED") if disabled else EditorText.format_text("EDITOR_CARD_COST", {"count": int(definition.get("complexity", 0))})


func set_text_scale(value: float) -> void:
	custom_minimum_size = Vector2(212, 10 + 82 * value)
	if _title != null:
		_title.add_theme_font_size_override("font_size", roundi(15 * value))
		_cost.add_theme_font_size_override("font_size", roundi(14 * value))


func _ready() -> void:
	# All cards inherit the workshop theme. Only floating drag ghosts need an
	# independent theme, rather than a deep copy per entry on every tab switch.
	_scroll = find_parent("PaletteScroll") as ScrollContainer
	if _scroll == null: theme = Design.theme()
	add_theme_stylebox_override("normal", Design.box(Design.PANEL, Design.EDGE, 8))
	add_theme_stylebox_override("pressed", Design.box(Design.PANEL.lightened(0.08), Design.ACCENT, 8))
	var state_mark: TextureRect = Symbols.view("lock" if disabled else "creature", 18, Design.MUTED if disabled else Design.ACCENT)
	state_mark.position = Vector2(6, 6)
	add_child(state_mark)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 98
	column.offset_right = -8
	column.offset_top = 5
	column.offset_bottom = -6
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(column)
	_title = Label.new()
	_cost = Label.new()
	for label: Label in [_title, _cost]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 14)
		label.set_meta("editor_font_size", 14)
		label.add_theme_color_override("font_color", Design.TEXT if not disabled else Design.MUTED)
		column.add_child(label)
	_title.add_theme_font_size_override("font_size", 16)
	_title.set_meta("editor_font_size", 15)
	_cost.add_theme_color_override("font_color", Design.MUTED)
	refresh_translation()


func _process(_delta: float) -> void:
	# Don't voxelize an entire catalogue while the user is picking up a part.
	# A fresh drag preview is independent of the scrolling palette.
	if not is_visible_in_tree() or size.x < 1.0: return
	if is_instance_valid(_scroll):
		if _last_portrait_frame == Engine.get_process_frames(): return
		if not _scroll.get_global_rect().intersects(get_global_rect()): return
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return
		_last_portrait_frame = Engine.get_process_frames()
	set_process(false)
	_portrait = preload("res://ui/discovery/journal_preview.gd").new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait)
	move_child(_portrait, 0)
	_portrait.custom_minimum_size = Vector2.ZERO
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_portrait.offset_left = 5
	_portrait.offset_right = 89
	_portrait.offset_top = -37
	_portrait.offset_bottom = 37
	_portrait.call("show_part", str(definition.get("id", "")), not disabled, true)


func _get_drag_data(_position: Vector2) -> Variant:
	if disabled or category in ["body", "paint"]:
		return null
	var card := get_script().new() as Control
	card.call("configure", definition, category, true)
	card.modulate.a = 0.85
	set_drag_preview(card)
	return {"creature_part": str(definition.get("id", ""))}
