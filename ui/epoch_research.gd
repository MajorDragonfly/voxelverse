extends VBoxContainer
## Interactive view of earned evidence. No second wallet and no save writes.
const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/progression_style.gd")
const Design = preload("res://ui/design/design_system.gd")
const Icons = preload("res://ui/design/game_symbols.gd")
const Focus = preload("res://core/progression/modern_focus.gd")
const MARKS := {
	"housing": "house", "craft": "tools", "farming": "food", "supply": "water",
	"professions": "workers", "neighbors": "social", "settlements": "house",
	"trade": "map", "industry": "modern", "energy": "stamina", "institutions": "social",
	"mining": "tools", "power": "stamina"
}
signal focus_selected(id: String)
var selected_focus := ""
var _selected := ""
var _rows: Dictionary = {}
var _buttons: Dictionary = {}
var _options: Dictionary = {}
var _heading: Label
var _hint: Label
var _summary: Label
var _explain: Label
var _nodes: GridContainer
var _choices: BoxContainer
var _joint: Control
var _target: int
var _locked := false

func setup(target: int) -> void:
	_target = target
	name = "EpochResearch" + str(target)
	add_theme_constant_override("separation", 6)
	_heading = Style.label("", 14, Design.ACCENT)
	add_child(_heading)
	_nodes = GridContainer.new()
	_nodes.columns = 3
	_nodes.add_theme_constant_override("h_separation", 8)
	_nodes.add_theme_constant_override("v_separation", 5)
	add_child(_nodes)
	_hint = Style.label("", 14)
	add_child(_hint)
	if target != 3: return
	_joint = Control.new()
	_joint.custom_minimum_size.y = 16
	_joint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joint.draw.connect(_draw_fork)
	_joint.resized.connect(_joint.queue_redraw)
	add_child(_joint)
	_summary = Style.label("", 14, Design.ACCENT)
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_summary)
	_choices = BoxContainer.new()
	_choices.add_theme_constant_override("separation", 8)
	add_child(_choices)
	for id: String in Focus.OPTIONS:
		var b := _make_button(id, _choices)
		b.pressed.connect(choose.bind(id))
		_options[id] = b
	_explain = Style.label("", 14, Design.SOCIAL)
	add_child(_explain)

func _draw_fork() -> void:
	var w := _joint.size.x
	var ink := Design.ACCENT if not selected_focus.is_empty() else Design.EDGE
	_joint.draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, 8), ink, 2)
	_joint.draw_line(Vector2(w * 0.25, 8), Vector2(w * 0.75, 8), ink, 2)
	for x: float in [0.25, 0.75]:
		_joint.draw_line(Vector2(w * x, 8), Vector2(w * x, 16), ink, 2)

func _make_button(id: String, parent: Control) -> Button:
	var b := Style.button("")
	b.name = "Research_" + id
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.y = 46
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_stylebox_override("hover", Style.box(Design.HOVER, Design.ACCENT, 8))
	b.add_theme_stylebox_override("pressed", Style.box(Design.PRESSED, Design.ACCENT, 8))
	b.add_theme_stylebox_override("disabled", Style.box(Design.INK, Design.EDGE, 8))
	parent.add_child(b)
	return b

func _paint(b: Button, id: String, selected: bool, met: bool) -> void:
	var color := Design.SOCIAL if met else Design.ACCENT if selected else Design.MUTED
	b.icon = Icons.texture("check" if met else MARKS[id], color, 22)
	b.add_theme_stylebox_override("normal", Style.box(Design.HOVER if selected else Design.INK, Design.ACCENT if selected else Design.EDGE, 8))
	b.add_theme_color_override("font_color", color if met or selected else Design.TEXT)

func render(epoch: Dictionary, phase: int, committed: String) -> void:
	var earned := 0
	var first := ""
	_rows.clear()
	for row: Dictionary in epoch.requirements:
		var id: String = row.id
		if id == "runtime": continue
		_rows[id] = row
		if row.met: earned += 1
		elif first.is_empty(): first = id
		if not _buttons.has(id):
			var b := _make_button(id, _nodes)
			b.pressed.connect(_inspect.bind(id))
			_buttons[id] = b
		var button: Button = _buttons[id]
		button.text = Text.text("EPOCH_NODE_" + id.to_upper()) + "  " + _count(row)
		button.tooltip_text = Text.text("EPOCH_HELP_" + id.to_upper())
	_heading.text = Text.format_text("EPOCH_PROGRESS", {"done": earned, "total": _rows.size()}) if phase < _target else Text.text("EPOCH_REACHED")
	if _selected.is_empty(): _selected = first if not first.is_empty() else str(_rows.keys()[0])
	_inspect(_selected)
	if _target == 3:
		_locked = phase != 2
		if _locked: selected_focus = committed
		_summary.text = Text.text("EPOCH_FOCUS_ACTIVE" if phase == 3 else "EPOCH_FOCUS_CHOOSE")
		_refresh_choices()

func _count(row: Dictionary) -> String:
	var p: Dictionary = row.progress
	match row.id:
		"supply": return "%d/180 s" % mini(180, floori(p.get("seconds", 0)))
		"professions": return "%d/2" % mini(2, int(p.get("completed", 0)))
		"settlements": return "%d/2" % mini(2, int(p.get("ready", 0)))
		"trade": return "%d/30" % mini(30, int(p.get("delivered", 0)))
		"industry": return "%d/3" % mini(3, int(p.get("tools", 0)))
		"energy": return "%d/30 s" % mini(30, floori(p.get("powered_seconds", 0)))
		"institutions": return "1/1" if row.met else "0/1"
	return "%d/%d" % [p.get("count", 0), p.get("required", 1)]

func _inspect(id: String) -> void:
	_selected = id
	for key: String in _buttons:
		_paint(_buttons[key], key, key == id, _rows[key].met)
	var row: Dictionary = _rows[id]
	var p: Dictionary = row.progress
	_hint.text = Text.text("EPOCH_HELP_" + id.to_upper())
	if id == "industry":
		_hint.text += "  " + Text.format_text("EPOCH_CHAIN", {"ore": int(p.get("ore_spent", 0)), "metal": int(p.get("metal_produced", 0)), "tools": int(p.get("tools", 0))})
	elif id in ["energy", "institutions"] and not str(p.get("text", "")).is_empty():
		_hint.text += "  " + str(p.text)
	elif id == "supply" and p.has("fed"):
		_hint.text += "  " + Text.format_text("EPOCH_SUPPLY", p)

func choose(id: String) -> void:
	if _locked or id not in Focus.OPTIONS: return
	selected_focus = id
	_refresh_choices()
	focus_selected.emit(id)

func _refresh_choices() -> void:
	for id: String in _options:
		var button: Button = _options[id]
		button.text = Text.text("EPOCH_NODE_" + id.to_upper())
		button.tooltip_text = Text.text("EPOCH_HELP_" + id.to_upper())
		button.disabled = _locked
		button.visible = not _locked or selected_focus.is_empty() or selected_focus == id
		_paint(button, id, selected_focus == id, _locked and id == selected_focus)
	_joint.visible = not _locked or selected_focus.is_empty()
	_joint.queue_redraw()
	_explain.text = Text.text("EPOCH_FOCUS_PREVIEW" if selected_focus.is_empty() else "EPOCH_HELP_" + selected_focus.to_upper())

func fit(scale_factor: float, minimum: int, width: float) -> void:
	var px := maxi(roundi(14 * scale_factor), minimum)
	var cols := 3 if width >= px * 45 else 2 if width >= px * 29 else 1
	_nodes.columns = cols
	if _choices: _choices.vertical = cols == 1
	for b: Button in _buttons.values() + _options.values():
		if b.get_theme_font_size("font_size") != px: b.add_theme_font_size_override("font_size", px)
		b.custom_minimum_size.y = maxf(46.0, px * 2.8)
