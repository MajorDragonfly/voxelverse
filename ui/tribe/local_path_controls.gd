extends VBoxContainer
## One public section command; existing construction UI owns pause/cancel/recovery.
const Style = preload("res://ui/progression_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
var runtime: Node
var build_button: Button
var status_label: Label
var progress: ProgressBar
var _heading: Label
var _cost: Label

func _ready() -> void:
	_heading = Style.label("", 17, Style.SOCIAL)
	add_child(_heading)
	build_button = Style.button("")
	build_button.name = "LocalPathBuildNext"
	build_button.pressed.connect(func() -> void: runtime.command("build"))
	add_child(build_button)
	_cost = Style.label("", 15, Style.MUTED)
	_cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_cost)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 18
	add_child(progress)
	status_label = Style.label("", 15, Style.MUTED)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status_label)
	refresh()

func refresh(_data: Dictionary = {}) -> void:
	if not is_instance_valid(build_button) or not runtime.controller.has_loaded_village(): return
	var view: Dictionary = runtime.presentation()
	_heading.text = Text.text("LOCAL_PATH_TITLE")
	build_button.text = Text.text("PATH_BUILD_NEXT")
	build_button.tooltip_text = Text.text("PATH_HINT")
	build_button.disabled = not view.enabled
	_cost.text = Text.format_text("PATH_SECTION_COST", {"stone": view.stone, "seconds": Text.number(float(view.seconds), 0)})
	var lines: PackedStringArray = [Text.format_text("PATH_PROGRESS", {"completed": view.completed, "total": view.total}) if view.total > 0 else Text.text("PATH_NOT_STARTED")]
	if not str(view.message).is_empty(): lines.append(runtime.translated(view.message))
	if not str(view.reason).is_empty() and view.reason != view.message: lines.append(runtime.translated(view.reason))
	if view.active: lines.append(Text.text("PATH_CONSTRUCTION_HINT"))
	status_label.text = "\n".join(lines)
	progress.visible = view.active
	progress.value = float(view.progress) / runtime.Model.WORK_SECONDS * 100.0
