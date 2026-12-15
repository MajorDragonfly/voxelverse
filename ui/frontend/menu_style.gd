extends RefCounted

const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Design := preload("res://ui/design/design_system.gd")
const Symbols := preload("res://ui/design/game_symbols.gd")
const INK := Design.INK
const PANEL := Design.PANEL
const TEXT := Design.TEXT
const MUTED := Design.MUTED
const ACCENT := Design.ACCENT
const EDGE := Design.EDGE
const CONTROL := Design.CONTROL

const BUTTON_SYMBOLS := {
	"Continue": "play", "NewGame": "new_game", "TribalPlaytest": "tribe",
	"FleetTrial": "fleet", "Saves": "save", "Settings": "settings", "Controls": "controls",
	"Quit": "quit", "Begin": "play", "Back": "back", "ChooseStartingCreature": "creature",
	"BeginTribalPlaytest": "tribe", "CancelTribalPlaytest": "back",
	"PauseControls": "controls", "PauseFirstSteps": "book",
	"ResumeGame": "play", "PauseSettings": "settings", "SaveGame": "save",
	"TravelDestinations": "route", "ReturnToTitle": "house", "QuitGame": "quit",
	"BackToPause": "back", "RestartFirstSteps": "history", "SkipFirstSteps": "right",
}


static func theme() -> Theme:
	var result := Design.theme()
	result.default_font_size = 22
	return result


static func label(parent: Node, text: String, size: int = 22, color: Color = TEXT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	parent.add_child(node)
	return node


static func button(parent: Node, text: String, action: Callable, id: String = "", primary: bool = false) -> Button:
	var node := Button.new()
	if not id.is_empty():
		node.name = id
	node.text = text
	node.custom_minimum_size.y = 56
	node.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var symbol: String = str(BUTTON_SYMBOLS.get(id, ""))
	if not symbol.is_empty():
		Symbols.apply(node, symbol, 24)
	Trim.button(node, "sun" if primary else "pine", 16, 10)
	if Plates.PLATES.has(symbol):
		node.icon = Plates.icon(symbol)
		node.expand_icon = true
		node.add_theme_constant_override("icon_max_width", 32)
	elif primary and not symbol.is_empty():
		node.icon = Symbols.texture(symbol, INK, 48)
	node.pressed.connect(action)
	parent.add_child(node)
	return node


static func paragraph(parent: Node, text: String, size: int = 20) -> Label:
	var node := label(parent, text, size, MUTED)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return node
