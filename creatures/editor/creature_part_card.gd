extends Button
## Sample the real part profiles for the catalogue; locked cards show only the outline.
## A cancelled palette drag never changes the creature.
const Trim = preload("res://ui/design/voxel_trim.gd")
const EditorText = preload("res://creatures/editor/creature_editor_text.gd")
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
var definition: Dictionary = {}
var category: String = ""
var _portrait: SubViewportContainer
var _title: Label
var _cost: Label
var _scroll: ScrollContainer
var _tile := false
static var _last_portrait_frame := -1


func configure(part: Dictionary, category_id: String, available: bool) -> void:
	definition = part
	category = category_id
	disabled = not available
	_tile = category not in ["body", "paint"]
	custom_minimum_size = Vector2(48, 62) if _tile else Vector2(212, 88)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_translation()
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_FORBIDDEN


func refresh_translation() -> void:
	accessibility_name = EditorText.part(definition)
	var price := EditorText.text("EDITOR_CARD_LOCKED") if disabled else EditorText.format_text("EDITOR_CARD_COST", {"count": int(definition.get("complexity", 0))})
	accessibility_description = EditorText.part(definition, "description") + "\n" + EditorText.text("EDITOR_CARD_UNLOCK" if disabled else "EDITOR_CARD_HINT")
	tooltip_text = accessibility_name + "   ·   " + price + "\n" + accessibility_description
	if _title != null:
		_title.text = accessibility_name
		_cost.text = price


func _get_tooltip(_at_position: Vector2) -> String:
	# The inventory draws one shared hint on both hover and keyboard focus.
	return "" if _tile else tooltip_text


func set_text_scale(value: float) -> void:
	if _tile: return
	custom_minimum_size = Vector2(212, 10 + 82 * value)
	if _title != null:
		_title.add_theme_font_size_override("font_size", roundi(15 * value))
		_cost.add_theme_font_size_override("font_size", roundi(14 * value))


func _ready() -> void:
	# All cards inherit the workshop theme. Only floating drag ghosts need an
	# independent theme, rather than a deep copy per entry on every tab switch.
	_scroll = find_parent("PartsScroll" if _tile else "PaletteScroll") as ScrollContainer
	if _scroll == null: theme = Design.theme()
	Trim.button(self, "ink" if _tile else "pine", 6, 6)
	if disabled or not _tile:
		var state_mark: TextureRect = Symbols.view("lock" if disabled else "creature", 16, Design.MUTED if disabled else Design.ACCENT)
		state_mark.position = Vector2(6, 6)
		add_child(state_mark)
	if _tile:
		if _scroll == null:
			custom_minimum_size = Vector2(84, 84)
		else:
			resized.connect(_fit_tile)
			_scroll.get_v_scroll_bar().value_changed.connect(_check_visibility, CONNECT_DEFERRED)
		return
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


func _fit_tile() -> void:
	custom_minimum_size.y = clampf(size.x, 52, 94)


func _check_visibility(_offset: float) -> void:
	# A long inventory must not keep one live 3D world per scrolled-past item.
	if _portrait != null and not _scroll.get_global_rect().grow(100).intersects(get_global_rect()):
		_portrait.queue_free()
		_portrait = null
		set_process(true)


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
	if _tile:
		_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	else:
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
	var anchor := Control.new()
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(card)
	card.position = Vector2(26, 19)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_drag_preview(anchor)
	return {"creature_part": str(definition.get("id", ""))}
