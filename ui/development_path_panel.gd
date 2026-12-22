extends VBoxContainer

## Chapters read live evidence. The active village and SaveGameService authorize changes.
const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Research = preload("res://ui/epoch_research.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/progression_style.gd")
const Presentation = preload("res://ui/skills_presentation.gd")
const Design = preload("res://ui/design/design_system.gd")
const GameSymbols = preload("res://ui/design/game_symbols.gd")

const CHAPTERS := ["creature", "nest_group", "tribe", "medieval", "modern", "space"]
const MIN_TEXT_PIXELS := 12.0
const MIN_CHAPTER_PIXELS := 13.0
const GOAL_NAMES := {
	"neighbor_help": "PATH_GOAL_NEIGHBOR", "sustained_supply": "PATH_GOAL_SUPPLY",
	"working_professions": "PATH_GOAL_PROFESSIONS", "shared_stock": "PATH_GOAL_STOCK",
	"shared_tool": "PATH_GOAL_TOOL", "shared_hut": "PATH_GOAL_HUT",
	"shared_garden": "PATH_GOAL_GARDEN", "shared_meals": "PATH_GOAL_MEALS"
}

var _stage_labels: Dictionary = {}
var _home: Label
var _legacy: Label
var _transition: Label
var _stages: BoxContainer
var _community: Label
var _goals_toggle: Button
var _goals: VBoxContainer
var _factions: Label
var _space_flight: Button
var _epochs: Dictionary = {}
var _future: BoxContainer
var _chapter_buttons: Dictionary = {}
var _chapter_details: Dictionary = {}
var _index := VBoxContainer.new()
var _page_scroll: ScrollContainer
var _selected: String = "creature"
var _initialized_selection: bool = false
var _epoch_dialog: ConfirmationDialog
var _epoch_shade: CanvasLayer
var _epoch_controller: Node
var _epoch_token: String = ""
var _epoch_target: int = 0
var _epoch_dialog_open: bool = false
var _epoch_was_paused: bool = false


func _ready() -> void:
	name = "DevelopmentPath"
	add_to_group(&"medieval_phase_confirmation")
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)
	_index.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_index.add_theme_constant_override("separation", 6)
	add_child(_index)
	_stages = VBoxContainer.new()
	_future = VBoxContainer.new()
	for section: BoxContainer in [_stages, _future]:
		section.add_theme_constant_override("separation", 6)
		_index.add_child(section)
	for stage_id: String in CHAPTERS:
		var parent: BoxContainer = _stages if stage_id in ["creature", "nest_group", "tribe"] else _future
		var button := Style.button("")
		button.name = "Chapter_" + stage_id
		button.custom_minimum_size.y = 58
		button.icon = Plates.icon(stage_id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 32)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 14)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(select_chapter.bind(stage_id))
		parent.add_child(button)
		_chapter_buttons[stage_id] = button
		var chapter_panel := PanelContainer.new()
		chapter_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chapter_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		add_child(chapter_panel)
		var detail := Style.column(chapter_panel, 6)
		_chapter_details[stage_id] = chapter_panel
		var title_row := HBoxContainer.new()
		title_row.add_theme_constant_override("separation", 8)
		detail.add_child(title_row)
		var titles := Style.column(title_row, 0)
		var title := Style.label("", 23, Trim.INK)
		titles.add_child(title)
		var status := Style.label("", 13, Trim.SEA)
		titles.add_child(status)
		var icon := Plates.view(stage_id, 36)
		icon.texture = Plates.panorama(stage_id)
		icon.custom_minimum_size = Vector2(288, 84)
		title_row.add_child(icon)
		var control := Style.label("", 14)
		detail.add_child(control)
		var description := Style.label("", 13, Style.MUTED)
		detail.add_child(description)
		_stage_labels[stage_id] = {"title": title, "status": status, "control": control,
			"description": description, "panel": detail, "icon": icon}
		if stage_id == "nest_group":
			_home = Style.label("", 13)
			detail.add_child(_home)
		if stage_id == "tribe":
			_community = Style.label("", 13)
			detail.add_child(_community)
			_goals_toggle = Style.button("")
			_goals_toggle.name = "TribalMilestones"
			_goals_toggle.toggle_mode = true
			GameSymbols.apply(_goals_toggle, "research", 20)
			_goals_toggle.toggled.connect(func(expanded: bool) -> void:
				_goals.visible = expanded)
			Trim.button(_goals_toggle, "jade")
			detail.add_child(_goals_toggle)
			_goals = VBoxContainer.new()
			_goals.add_theme_constant_override("separation", 7)
			_goals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_goals.visible = false
			detail.add_child(_goals)
			_legacy = Style.label("", 13, Style.SOCIAL)
			detail.add_child(_legacy)
			_transition = Style.label("", 13, Style.MUTED)
			detail.add_child(_transition)
			_factions = Style.label("", 13, Style.MUTED)
			detail.add_child(_factions)
			# The actual transition and progress precede optional explanations.
			detail.move_child(_transition, 1)
			detail.move_child(_community, 2)
			detail.move_child(_goals_toggle, 3)
			detail.move_child(_goals, 4)
		if stage_id in ["medieval", "modern"]:
			var target := 2 if stage_id == "medieval" else 3
			var research := Research.new()
			research.setup(target)
			detail.add_child(research)
			research.focus_selected.connect(_focus_selected)
			var action := Style.button("")
			action.disabled = true
			action.pressed.connect(_open_epoch_confirmation.bind(target))
			action.custom_minimum_size.y = 38
			action.add_theme_font_size_override("font_size", 13)
			Trim.button(action, "sun", 14)
			detail.add_child(action)
			var toggle := Style.button("")
			toggle.toggle_mode = true
			toggle.custom_minimum_size.y = 34
			toggle.add_theme_font_size_override("font_size", 13)
			Trim.button(toggle, "linen")
			detail.add_child(toggle)
			var goals := Style.label("", 13, Style.MUTED)
			detail.add_child(goals)
			goals.visible = false
			toggle.toggled.connect(func(expanded: bool) -> void: goals.visible = expanded)
			_epochs[target] = {"title": title, "goals": goals, "action": action,
				"research": research, "toggle": toggle, "available": false}
		if stage_id == "space":
			_space_flight = Style.button("")
			_space_flight.name = "ExpeditionFlight"
			_space_flight.custom_minimum_size.y = 56
			_space_flight.add_theme_font_size_override("font_size", 23)
			GameSymbols.apply(_space_flight, "space", 20)
			Trim.button(_space_flight, "sun", 14)
			_space_flight.pressed.connect(func() -> void: get_node("/root/SessionFlow").begin_campaign_flight())
			detail.add_child(_space_flight)
	get_viewport().size_changed.connect(_layout)
	var epoch_state: Node = get_node("/root/GameState")
	epoch_state.phase_changed.connect(func(_phase: int) -> void: _close_epoch_confirmation())
	epoch_state.world_seed_changed.connect(func(_seed: int) -> void: _close_epoch_confirmation())
	epoch_state.planet_changed.connect(func(_system: int, _index: int, _seed: int) -> void: _close_epoch_confirmation())
	get_node("/root/SaveGameService").game_loaded.connect(_reset_epoch_selection)
	_layout()
	refresh()


## The ribbon index stays put when reading long entries or inspecting goals.
func mount_index(scroll: ScrollContainer, pages: ScrollContainer) -> void:
	_index.reparent(scroll, false)
	scroll.resized.connect(_fit_ribbons)
	_page_scroll = pages
	_layout()


func _fit_ribbons() -> void:
	if not _page_scroll: return
	var rail := _index.get_parent() as ScrollContainer
	var row_height := floorf((rail.size.y - 5 * 6.0) / 6.0)
	for button: Button in _chapter_buttons.values():
		var requested := float(button.get_meta("row_height", 58.0))
		_set_minimum_height(button, clampf(row_height, 36, requested))


func _reset_epoch_selection(_path: String) -> void:
	_close_epoch_confirmation()
	_initialized_selection = false
	_epochs[3].research.selected_focus = ""
	refresh()


func select_chapter(id: String) -> void:
	if not id in _chapter_details:
		return
	_selected = id
	_update_selection()
	if _page_scroll: _page_scroll.scroll_vertical = 0


func _update_selection() -> void:
	for id: String in CHAPTERS:
		_chapter_details[id].visible = id == _selected
		var active: bool = id == _selected
		Trim.button(_chapter_buttons[id], "jade" if active else "ink", 10, 4)


func refresh() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or _home == null:
		return
	var data: Dictionary = get_node("/root/ProgressionService").get_development_path()
	var phase: int = int(data["current_phase"])
	if _epoch_dialog_open and phase != _epoch_target - 1: _close_epoch_confirmation()
	var current_stage: String = str(data["current_stage"])
	if not _initialized_selection:
		_selected = current_stage
		_initialized_selection = true
	for stage_id: String in CHAPTERS:
		var labels: Dictionary = _stage_labels[stage_id]
		var title_key := "PATH_" + stage_id.to_upper() + "_NAME"
		var status_key := "PATH_CURRENT" if stage_id == current_stage else "PATH_PLAYABLE" if stage_id == "tribe" and phase == 0 else "PATH_PAST" if stage_id == "creature" and phase > 0 else "PATH_PLANNED" if stage_id in ["medieval", "modern", "space"] else "PATH_PRECURSOR"
		if stage_id == "tribe" and phase == 0 and not data["transition"]["available"]:
			status_key = "SKILLS_LOCKED"
		var title := Text.text(title_key)
		var status := Text.text(status_key)
		var stage_number: int = CHAPTERS.find(stage_id) - 1
		if stage_id in ["tribe", "medieval", "modern"] and phase > stage_number: status = Text.text("PATH_PAST")
		var future := stage_id == "space" or (stage_id in ["medieval", "modern"] and phase < stage_number)
		if stage_id == "space":
			future = false
			status = Text.text("PATH_PRECURSOR")
		if stage_id in ["medieval", "modern"] and phase + 1 == stage_number:
			var ready: bool = data.epochs[stage_number - 2].available
			status = Text.text("EPOCH_READY" if ready else "EPOCH_DEVELOPING")
			future = false
		_chapter_buttons[stage_id].text = title + "\n" + (Text.text("SKILLS_LOCKED") if future else status)
		_chapter_buttons[stage_id].tooltip_text = title + " · " + status
		labels["title"].text = title
		labels["status"].text = Text.text("SKILLS_LOCKED") + " · " + status if future else status
		labels["control"].text = Text.text("PATH_" + stage_id.to_upper() + "_CONTROL")
		labels["description"].text = Text.text("PATH_" + stage_id.to_upper() + "_DETAIL")
		if stage_id == "space":
			labels["description"].text += "\n" + Text.text("SPACE_CAMPAIGN_ENTRY_HELP")
			_space_flight.text = Text.text("SPACE_CAMPAIGN_ENTRY")
			_space_flight.tooltip_text = Text.text("SPACE_CAMPAIGN_ENTRY_HELP")
		labels["status"].add_theme_color_override("font_color", Trim.SEA if stage_id == current_stage else Trim.OXIDE)
	var home: Dictionary = data["home"]
	_home.text = Text.format_text("PATH_HOME_MEMBERS", {"count": int(home["member_count"])}) if home["status"] == "saved" else Text.text("PATH_HOME_" + str(home["status"]).to_upper())
	if not home["runtime_available"] and phase == 0:
		_home.text += "\n" + Text.text("PATH_HOME_RUNTIME")
	var cooperation: int = roundi((float(data["legacy"]["group_cooperation"]["value"]) - 1.0) * 100.0)
	var defense: int = roundi((float(data["legacy"]["group_defense"]["value"]) - 1.0) * 100.0)
	_legacy.text = Text.format_text("PATH_BONUSES", {"cooperation": cooperation, "defense": defense})
	_legacy.text += "\n" + Text.text("PATH_BONUS_ACTIVE" if phase == 1 else "PATH_BONUS_LATER")
	_transition.text = Text.text("PATH_TRIBE_ACTIVE" if phase == 1 else "PATH_TRIBE_READY" if data["transition"]["available"] else "PATH_TRIBE_BLOCKED")
	_community.text = Text.format_text("PATH_TRIBE_POINTS", {"count": int(data["tribal_wallet"]["available"]["social"])})
	var earned := 0
	for child in _goals.get_children():
		_goals.remove_child(child)
		child.queue_free()
	for goal: Dictionary in data["tribal_goals"]:
		if goal["completed"]:
			earned += 1
		var goal_key: String = GOAL_NAMES.get(str(goal["id"]), "")
		var goal_name: String = Text.text(goal_key) if not goal_key.is_empty() else str(goal["name"])
		var goal_row := HBoxContainer.new()
		goal_row.add_theme_constant_override("separation", 8)
		_goals.add_child(goal_row)
		goal_row.add_child(GameSymbols.view("check" if goal["completed"] else "research", 20, Trim.SEA if goal["completed"] else Trim.OXIDE))
		var caption := Style.label(goal_name, 13, Design.TEXT if goal["completed"] else Design.MUTED)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		goal_row.add_child(caption)
		goal_row.add_child(Style.label("+%d" % int(goal["points"]), 13, Design.SOCIAL if goal["completed"] else Design.MUTED))
	_community.tooltip_text = Text.format_text("PATH_GOAL_COUNT", {"earned": earned, "total": data["tribal_goals"].size()})
	_goals_toggle.text = _community.tooltip_text
	_factions.text = Text.text("PATH_FACTIONS")
	for epoch: Dictionary in data["epochs"]:
		var target: int = int(epoch["target"])
		var controls: Dictionary = _epochs[target]
		var chapter_id := "medieval" if target == 2 else "modern"
		controls["title"].text = Text.text("PATH_" + chapter_id.to_upper() + "_NAME")
		controls["goals"].text = Text.text("PATH_REQUIREMENTS")
		for requirement: Dictionary in epoch["requirements"]:
			var key := "PATH_REQUIREMENT_" + chapter_id.to_upper() + "_" + str(requirement["id"]).to_upper()
			controls["goals"].text += "\n%s %s" % ["✓" if requirement["met"] else "○", Text.text(key)]
			var progress: Dictionary = requirement.get("progress", {})
			if requirement["id"] == "settlements" and not progress.is_empty():
				controls["goals"].text += "\n   " + Text.format_text("PATH_PROGRESS_SETTLEMENTS", {"ready": int(progress.get("ready", 0)), "required": int(progress.get("required", 2))})
			elif requirement["id"] == "trade" and not progress.is_empty():
				controls["goals"].text += "\n   " + Text.format_text("PATH_PROGRESS_TRADE", {"delivered": int(progress.get("delivered", 0)), "required": int(progress.get("required", 30))})
		controls.available = bool(epoch.available)
		controls.toggle.text = Text.text("EPOCH_DETAILS")
		controls.research.render(epoch, phase, data.focus)
		var prefix := "EPOCH_MEDIEVAL_" if target == 2 else "EPOCH_MODERN_"
		var reached := phase >= target
		controls.action.text = Text.text(prefix + "ACTIVE" if reached else prefix + "ENTER" if epoch.available else "PATH_LOCKED_ACTION")
		controls.action.tooltip_text = Text.text(prefix + "CONFIRM_DETAIL") if epoch.available else controls.goals.text
		controls.action.disabled = not epoch.available or (target == 3 and controls.research.selected_focus.is_empty())
		if target == 3 and reached:
			_stage_labels[chapter_id].description.text = Text.text("EPOCH_MODERN_LIVE")
		if target == 3 and epoch.available and controls.research.selected_focus.is_empty():
			controls.action.text = Text.text("EPOCH_FOCUS_CHOOSE")
		if not reached and phase == target - 1 and not epoch.implemented:
			_stage_labels[chapter_id].description.text = Text.text("EPOCH_MODERN_RETURN" if target == 3 else "PATH_REQUIREMENT_MEDIEVAL_RUNTIME")
	_update_selection()
	_layout()


func _layout() -> void:
	if _stages == null:
		return
	var width: float = get_viewport().get_visible_rect().size.x
	var scale: float = clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)
	# The settings host stretches a 1920x1080 canvas into small windows.
	# Account for that final downscale as well as the requested UI scale.
	var visible_size := get_viewport().get_visible_rect().size
	var window_size := Vector2(get_window().size)
	var pixel_scale := maxf(0.01, minf(window_size.x / visible_size.x, window_size.y / visible_size.y))
	var index_width := 0.0
	for button: Button in _chapter_buttons.values():
		_set_font_size(button, maxi(roundi(13 * scale), ceili(MIN_CHAPTER_PIXELS / pixel_scale)))
		# Ellipsis removes the text's minimum width. Reserve each whole line's
		# measured width instead of forcing equally narrow chapter cells.
		var text_width := button.get_theme_font("font").get_multiline_string_size(
			button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
		var margin := 0.0
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			margin = maxf(margin, button.get_theme_stylebox(state).get_minimum_size().x)
		var minimum_width: float = ceili(text_width + margin + 36 * scale + button.get_theme_constant("h_separation") + 3)
		if not is_equal_approx(button.custom_minimum_size.x, minimum_width):
			button.custom_minimum_size.x = minimum_width
		index_width = maxf(index_width, minimum_width)
		button.set_meta("row_height", maxf(58 * scale, 44.0 / pixel_scale))
		button.add_theme_constant_override("icon_max_width", roundi(36 * scale))
	if _page_scroll:
		var parent := _index.get_parent() as ScrollContainer
		parent.custom_minimum_size.x = index_width + 1
		_fit_ribbons()
	var page_width := minf(width - 48, 920 * minf(scale, 1.15) / minf(pixel_scale, 1.0)) - index_width - 114
	for labels: Dictionary in _stage_labels.values():
		var plate_width := clampi(int((page_width - 210 * scale) / 96.0), 1, 3)
		labels.icon.visible = page_width >= 390 * scale
		var extent := Vector2(96, 28) * plate_width
		if labels.icon.custom_minimum_size != extent: labels.icon.custom_minimum_size = extent

	for epoch: Dictionary in _epochs.values():
		epoch.research.fit(scale, ceili(MIN_TEXT_PIXELS / pixel_scale), page_width)
		_set_font_size(epoch.toggle, maxi(roundi(13 * scale), ceili(MIN_CHAPTER_PIXELS / pixel_scale)))
		var action: Button = epoch["action"]
		_set_font_size(action, maxi(roundi(13 * scale), ceili(MIN_CHAPTER_PIXELS / pixel_scale)))
		_set_minimum_height(action, maxf(38 * scale, 30.0 / pixel_scale))
	if _goals_toggle != null:
		_set_font_size(_goals_toggle, maxi(roundi(13 * scale), ceili(MIN_CHAPTER_PIXELS / pixel_scale)))
		_set_minimum_height(_goals_toggle, maxf(38 * scale, 30.0 / pixel_scale))
	if _space_flight != null:
		_set_font_size(_space_flight, maxi(roundi(23 * scale), ceili(MIN_CHAPTER_PIXELS / pixel_scale)))
		# Keep the scaled minimum on whole layout pixels. Fractional heights can
		# extend the button a subpixel beyond its VBox panel after canvas scaling.
		_set_minimum_height(_space_flight, floorf(maxf(56 * scale, 44.0 / pixel_scale)))
	_scale_labels(self, scale, ceili(MIN_TEXT_PIXELS / pixel_scale))


func _scale_labels(node: Node, scale: float, minimum_font: int) -> void:
	if node is Label:
		if not node.has_meta("path_font_size"):
			node.set_meta("path_font_size", node.get_theme_font_size("font_size"))
			var tone: Color = node.get_theme_color("font_color")
			if tone == Design.SOCIAL: tone = Trim.SEA
			elif tone == Design.ACCENT: tone = Trim.OXIDE
			elif tone == Design.MUTED: tone = Color("664434")
			elif tone == Design.TEXT: tone = Trim.INK
			node.add_theme_color_override("font_color", tone)
		_set_font_size(node, maxi(roundi(int(node.get_meta("path_font_size")) * scale), minimum_font))
	for child: Node in node.get_children():
		_scale_labels(child, scale, minimum_font)


func _set_font_size(control: Control, value: int) -> void:
	# Font overrides invalidate container minimums. Repeated refresh/layout
	# calls must not keep queuing identical minimum-size notifications.
	if control.get_theme_font_size("font_size") != value:
		control.add_theme_font_size_override("font_size", value)


func _set_minimum_height(control: Control, value: float) -> void:
	if not is_equal_approx(control.custom_minimum_size.y, value):
		control.custom_minimum_size.y = value


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree() and not is_visible_in_tree():
		_close_epoch_confirmation()
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_inside_tree() and not is_queued_for_deletion():
		call_deferred("refresh")


func _focus_selected(_choice: String) -> void:
	if _epoch_dialog_open: return
	var modern: Dictionary = _epochs[3]
	modern.action.disabled = not modern.available
	modern.action.text = Text.text("EPOCH_MODERN_ENTER" if modern.available else "PATH_LOCKED_ACTION")

func _open_epoch_confirmation(target: int = 2) -> void:
	if _epoch_dialog_open: return
	var state: Node = get_node("/root/GameState")
	if target not in [2, 3] or int(state.current_phase) != target - 1: return
	var focus: String = _epochs[target].research.selected_focus if target == 3 else ""
	if target == 3 and focus.is_empty(): return
	_epoch_target = target
	_epoch_controller = get_tree().get_first_node_in_group(&"tribe_controller")
	if _epoch_controller == null or not _epoch_controller.has_method("prepare_epoch_confirmation"): return
	_epoch_was_paused = get_tree().paused
	get_tree().paused = true
	_epoch_dialog_open = true
	var prepared: Dictionary = _epoch_controller.prepare_epoch_confirmation(target, focus)
	_epoch_token = str(prepared.get("token", "")) if prepared.get("ok", false) else ""
	if _epoch_dialog == null:
		_epoch_shade = CanvasLayer.new()
		_epoch_shade.layer = 96
		add_child(_epoch_shade)
		var shade := ColorRect.new()
		shade.color = Color("070f1cc2")
		_epoch_shade.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_epoch_dialog = ConfirmationDialog.new()
		_epoch_dialog.name = "ConfirmMedievalAge"
		_epoch_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
		_epoch_dialog.exclusive = true
		_epoch_dialog.dialog_hide_on_ok = false
		# Measure the first wrapped message using the final width. A new
		# embedded window otherwise grows to fit many temporary short lines.
		_epoch_dialog.size = Vector2i(660, 300)
		add_child(_epoch_dialog)
		Trim.button(_epoch_dialog.get_ok_button(), "sun", 15, 9)
		Trim.button(_epoch_dialog.get_cancel_button(), "pine", 15, 9)
		_epoch_dialog.confirmed.connect(_confirm_epoch)
		_epoch_dialog.canceled.connect(_close_epoch_confirmation)
	var prefix := "EPOCH_MEDIEVAL_" if target == 2 else "EPOCH_MODERN_"
	_epoch_dialog.name = "ConfirmMedievalAge" if target == 2 else "ConfirmModernAge"
	_epoch_dialog.title = Text.text(prefix + "CONFIRM_TITLE")
	_epoch_dialog.dialog_autowrap = true
	_epoch_dialog.dialog_text = Text.text(prefix + "CONFIRM_DETAIL")
	if target == 3:
		_epoch_dialog.dialog_text += "\n\n" + Text.text("EPOCH_HELP_" + focus.to_upper())
	if not prepared.get("ok", false):
		_epoch_dialog.dialog_text += "\n\n" + str(prepared.get("problem", ""))
	_epoch_dialog.get_ok_button().text = Text.text(prefix + "CONFIRM")
	_epoch_dialog.get_cancel_button().text = Text.text("EPOCH_MEDIEVAL_CANCEL")
	_epoch_dialog.get_ok_button().disabled = _epoch_token.is_empty()
	_epoch_shade.show()
	_epoch_dialog.popup_centered(Vector2i(660, 300))
	_epoch_dialog.get_cancel_button().grab_focus()


func _confirm_epoch() -> void:
	if not _epoch_dialog_open or _epoch_token.is_empty(): return
	_epoch_dialog.get_ok_button().disabled = true
	var saves: Node = get_node("/root/SaveGameService")
	if saves.request_phase_transition(_epoch_target, _epoch_token):
		_close_epoch_confirmation()
		refresh()
	else:
		# No auto-retry or second token from a failed commit. Closing and opening
		# this window prepares a new explicit confirmation against fresh state.
		if is_instance_valid(_epoch_controller): _epoch_controller.cancel_medieval_confirmation(_epoch_token)
		_epoch_token = ""
		_epoch_dialog.dialog_text = Text.text("EPOCH_MEDIEVAL_RETRY") + "\n\n" + saves.last_error
		_epoch_dialog.get_cancel_button().grab_focus()


func _close_epoch_confirmation() -> void:
	if not _epoch_dialog_open: return
	if is_instance_valid(_epoch_controller) and not _epoch_token.is_empty():
		_epoch_controller.cancel_medieval_confirmation(_epoch_token)
	_epoch_token = ""
	_epoch_dialog_open = false
	_epoch_target = 0
	if is_instance_valid(_epoch_dialog): _epoch_dialog.hide()
	if is_instance_valid(_epoch_shade): _epoch_shade.hide()
	get_tree().paused = _epoch_was_paused


func _exit_tree() -> void:
	_close_epoch_confirmation()


func epoch_confirmation_open() -> bool:
	return _epoch_dialog_open


func epoch_confirmation_matches(token: String) -> bool:
	return not token.is_empty() and _epoch_dialog_open and is_instance_valid(_epoch_dialog) and _epoch_dialog.visible and _epoch_token == token
