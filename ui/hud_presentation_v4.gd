extends "res://ui/hud_presentation.gd"
## Read-only survival display; original controller-owned bars remain in place.
const Style = preload("res://ui/progression_style.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Design = preload("res://ui/design/design_system.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Layout = preload("res://ui/hud_layout.gd")
const ITEMS := [["HealthBar", "health", "HUD_HEALTH", Color("ff7668")],
	["HungerBar", "diet_plant", "HUD_FOOD", Color("a7db65")],
	["ThirstBar", "thirst", "HUD_THIRST", Color("71d5ff")]]
var _vitals: Dictionary = {}
var _panel: PanelContainer
var _tick: float = 0.0
var _critical: bool = false
var _layout_pending := false

func _ready() -> void:
	add_to_group(&"hud_top_dock")
	add_to_group(&"hud_bottom_dock")
	super._ready()

func hud_top_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if not is_instance_valid(_hud): return rects
	for path: String in ["ProgressionDock", "DiscoveryNotification"]:
		var control := _hud.get_node_or_null(path) as Control
		if control != null and control.is_visible_in_tree():
			rects.append(Layout.physical_rect(control))
	return rects

func hud_bottom_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	if not is_instance_valid(_hud): return result
	for id: String in ["GameplayMessage", "CombatTargetPanel"]:
		var panel := _hud.get_node_or_null(id) as Control
		if panel != null and panel.is_visible_in_tree(): result.append(Layout.physical_rect(panel))
	return result

func _process(delta: float) -> void:
	_tick -= delta
	if _tick > 0.0: return
	_tick = 0.1
	var critical := false
	for key: String in _vitals:
		var row: Dictionary = _vitals[key]
		var source: ProgressBar = row.source
		row.bar.max_value = source.max_value
		row.bar.value = source.value
		var low := source.value <= source.max_value * 0.25
		critical = critical or low
		var current := Vector2i(roundi(source.value), roundi(source.max_value))
		if row.shown != current or row.low != low:
			row.shown = current
			row.value.text = ("! " if low else "") + "%d/%d" % [current.x, current.y]
		if row.low != low:
			row.low = low
			row.value.add_theme_color_override("font_color", Design.DANGER if low else Design.TEXT)
	if _panel != null and critical != _critical:
		_critical = critical
		Layout.dock(_panel, 10, critical)
	_layout()

func _install_hud_presentation() -> void:
	if _player == null: return
	_hud = _player.get_node_or_null("HUD") as CanvasLayer
	if _hud == null: return
	_style_status_panel()
	get_viewport().size_changed.connect(_layout)
	_layout()

func _style_status_panel() -> void:
	var original := _hud.get_node_or_null("StatusContainer") as Control
	if original == null: return
	original.hide()
	_panel = PanelContainer.new()
	_panel.name = "CompactVitals"
	_panel.add_to_group(&"hud_world_mask")
	# Translation and larger glyphs can resize a row after the viewport
	# notification. Keep the two outside edges fixed during that reflow.
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Layout.dock(_panel, 10)
	_hud.add_child(_panel)
	var column := Style.column(_panel, 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for item: Array in ITEMS:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 5)
		column.add_child(row)
		var icon := TextureRect.new()
		icon.name = "VitalIcon_" + item[1]
		icon.texture = Icons.icon({"diet_plant":"food", "thirst":"water"}.get(item[1], item[1]), 18)
		icon.tooltip_text = tr(item[2])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var label := Style.label(item[2], 13)
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = 42
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(38, 11)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", Layout.pill(Color("081d24")))
		var ink := Layout.pill(item[3])
		ink.set_corner_radius_all(0)
		ink.border_width_top = 1
		ink.border_width_bottom = 2
		ink.border_color = item[3].darkened(0.18)
		bar.add_theme_stylebox_override("fill", ink)
		Layout.divisions(bar, 8)
		row.add_child(bar)
		var value := Style.label("", 12)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		value.custom_minimum_size.x = 58
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		_vitals[item[0]] = {"source": original.get_node(item[0]), "bar": bar, "value": value, "low": false, "shown": Vector2i(-1, -1)}
	_process(1.0)

func vitals_reserved_height() -> float:
	return _panel.size.y + Layout.GAP if _panel != null and _hud.visible else 0.0

func vitals_reserved_width() -> float:
	return _panel.get_combined_minimum_size().x if _panel != null and _hud.visible else 0.0

func _layout() -> void:
	# A scene swap can park the old player between the visibility
	# notification and the deferred draw. Its viewport is no longer live.
	if not is_inside_tree() or not is_instance_valid(_panel) or not _panel.is_inside_tree(): return
	var font_scale := Layout.text_scale(self)
	Layout.scale_fonts(_panel, font_scale)
	var screen := Layout.screen_size(self)
	var width := maxf(Layout.dock_width(self), _panel.get_combined_minimum_size().x)
	var height := _panel.get_combined_minimum_size().y
	Layout.place(_panel, Rect2(screen - Vector2(width, height) - Vector2.ONE * Layout.MARGIN, Vector2(width, height)))
	var dock := _hud.get_node_or_null("ProgressionDock") as Control
	if dock != null:
		Layout.scale_fonts(dock, font_scale)
		var dock_width := maxf(270.0 if screen.x >= 1000 else 230.0, dock.get_combined_minimum_size().x)
		Layout.place(dock, Rect2(Vector2.ONE * Layout.MARGIN, Vector2(dock_width, dock.get_combined_minimum_size().y)))
	# Discoveries stay by the journal. Stack short action receipts and
	# combat just above the actual encounter strip, leaving the aim clear.
	var discovery := _hud.get_node_or_null("DiscoveryNotification") as Label
	var message := _hud.get_node_or_null("GameplayMessage") as Label
	var target := _hud.get_node_or_null("CombatTargetPanel") as Control
	var actions := _hud.get_node_or_null("BehaviorActions") as Control
	# The field prompt can reflow after a viewport or font change, between
	# two vitals ticks. Stack the receipt against its new rect before draw.
	if actions != null and not actions.item_rect_changed.is_connected(_request_layout):
		actions.item_rect_changed.connect(_request_layout)
		actions.visibility_changed.connect(_request_layout)
	if message != null and not message.visibility_changed.is_connected(_request_layout):
		message.visibility_changed.connect(_request_layout)
	var bottom := screen.y - 62.0 * font_scale
	if actions != null and actions.is_visible_in_tree():
		bottom = minf(bottom, Layout.physical_rect(actions).position.y - Layout.GAP)
	var lane := screen.x - 2.0 * Layout.MARGIN
	if bottom > screen.y - height - Layout.MARGIN:
		lane = maxf(218.0, screen.x - 2.0 * (width + Layout.GAP + Layout.MARGIN))
	var middle := screen.x * 0.5
	var tracking: bool = screen.x < 1000.0 and actions != null and actions.has_method("compact_tracking") and actions.compact_tracking()
	if tracking:
		# Keep receipts and the combat card in the same free lane as the trail.
		lane = screen.x - width - 2.0 * Layout.MARGIN - Layout.GAP
		middle = Layout.MARGIN + lane * 0.5
	for label: Label in [discovery, message]:
		if label == null or not label.visible: continue
		Layout.scale_fonts(label, minf(font_scale,1.15) if tracking and label == message else font_scale)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not label.minimum_size_changed.is_connected(_request_layout):
			label.minimum_size_changed.connect(_request_layout)
		var upper := label == discovery
		var span := minf(520.0, screen.x - 2.0 * Layout.MARGIN if upper else lane)
		var center := screen.x * 0.5 if upper else middle
		Layout.place(label, Rect2(center - span * 0.5, 108.0 if upper else bottom, span, 0))
		if not upper:
			bottom -= label.size.y
			label.position.y = bottom * Layout.canvas_scale(self)
			bottom -= Layout.GAP
	if target != null and target.visible:
		var combat_width := minf(lane, 300.0 if screen.x >= 1000 else 240.0)
		var h := target.get_combined_minimum_size().y
		Layout.place(target, Rect2(middle - combat_width * 0.5, bottom - h, combat_width, h))

func _request_layout() -> void:
	if _layout_pending or not is_inside_tree(): return
	_layout_pending = true
	_flush_layout.call_deferred()

func _flush_layout() -> void:
	_layout_pending = false
	_layout()

func _update_world_label() -> void:
	pass
