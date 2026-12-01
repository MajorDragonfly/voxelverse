extends VBoxContainer
## Public actions share the tribal work page and current selected resident.
const Style = preload("res://ui/progression_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
var runtime: Node
var _targets: OptionButton
var _detail: Label
var _heading: Label
var _buttons: Dictionary = {}
var _ids: Array[String] = []

func _ready() -> void:
	_heading = Style.label("", 17, Style.SOCIAL)
	add_child(_heading)
	_targets = OptionButton.new()
	_targets.name = "PlowAnimal"
	_targets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_targets.fit_to_longest_item = false
	add_child(_targets)
	var actions := HFlowContainer.new()
	add_child(actions)
	for action: String in ["build", "assign", "pause", "resume", "detach"]:
		var button := Style.button("")
		button.name = "Plow_" + action
		button.pressed.connect(func() -> void: runtime.command(action, selected_id()))
		actions.add_child(button)
		_buttons[action] = button
	_detail = Style.label("", 15, Style.MUTED)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_detail)
	refresh()

func selected_id() -> String:
	return _ids[_targets.selected] if _targets.selected >= 0 and _targets.selected < _ids.size() else ""

func refresh() -> void:
	if not is_instance_valid(_targets): return
	_heading.text = Text.text("PLOW_TITLE")
	var previous: String = selected_id()
	_ids.clear()
	_targets.clear()
	var host: Node = runtime.controller.domestication
	for id: String in host.current_registry().get("animals", {}):
		var animal: Dictionary = host.controller.record(id)
		if animal.get("status") != "tamed": continue
		_ids.append(id)
		_targets.add_item(str(host.sources.get(id, {}).get("name", id)))
	_targets.select(maxi(0, _ids.find(previous)) if not _ids.is_empty() else -1)
	var ready: bool = runtime.controller.is_active() and runtime.controller.selected.size() == 1
	for action: String in _buttons:
		_buttons[action].text = Text.text("PLOW_" + action.to_upper())
		_buttons[action].disabled = not ready
		_buttons[action].tooltip_text = Text.text("PLOW_HINT")
	_detail.text = Text.text("PLOW_HINT") + "\n" + runtime.feedback
