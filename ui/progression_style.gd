extends RefCounted

const Trim = preload("res://ui/design/voxel_trim.gd")
const Design := preload("res://ui/design/design_system.gd")
const TEXT := Design.TEXT
const MUTED := Design.MUTED
const SOCIAL := Design.SOCIAL
const AGGRESSION := Design.AGGRESSION
const PANEL := Design.PANEL


static func label(text: String, size: int = 18, color: Color = TEXT) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func button(text: String, color: Color = SOCIAL) -> Button:
	var result := Button.new()
	result.theme = Design.theme()
	result.text = text
	result.custom_minimum_size.y = 46
	result.add_theme_font_size_override("font_size", 18)
	Trim.button(result, "pine", 12, 12)
	result.add_theme_stylebox_override("pressed", Trim.frame("jade", 12))
	result.add_theme_stylebox_override("hover_pressed", Trim.frame("jade", 12, "hover"))
	result.add_theme_color_override("font_pressed_color", color)
	return result


static func column(parent: Node, spacing: int = 12) -> VBoxContainer:
	var result := VBoxContainer.new()
	result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result.add_theme_constant_override("separation", spacing)
	parent.add_child(result)
	return result
