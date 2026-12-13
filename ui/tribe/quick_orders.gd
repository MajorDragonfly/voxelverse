extends HFlowContainer
## A small alternative to the full tabbed panel. Both surfaces call the same
## controller and take their state from the real selection and order receipt.
const Icons = preload("res://ui/design/field_icons.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")
const ACTIONS := ["wood", "stone", "food", "water", "wait", "resume"]
var controller: Node
var residents := {}
var buttons := {}
var _roster: Array[String] = []
var _divider := VSeparator.new()
var _last_index := -1
var _last_tap := 0
var _receipt_at := -10000
var _order := ""
var _accepted := false
var _failed_reason := ""
var _meters := HBoxContainer.new()
var _amounts := {}

func _ready() -> void:
	name = "QuickOrders"
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 4)
	_divider.custom_minimum_size = Vector2(6, 32)
	add_child(_divider)
	for action: String in ACTIONS:
		var button := _build("Quick_" + action)
		var icon := "pause" if action == "wait" else "play" if action == "resume" else action
		button.icon = Icons.icon(icon, 22, Layout.RESOURCE_COLORS.get(action, Layout.MINT))
		button.custom_minimum_size.x = 46.0
		button.pressed.connect(func() -> void:
			if not button.disabled: controller.request_panel_order(action))
		buttons[action] = button
	add_child(_meters)
	_meters.custom_minimum_size.y = 37
	_meters.add_theme_constant_override("separation", 5)
	for key: String in ["food", "water"]:
		_meters.add_child(Icons.view(key, 17, Layout.RESOURCE_COLORS[key]))
		var number := Label.new()
		number.add_theme_font_size_override("font_size", 13)
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_meters.add_child(number)
		_amounts[key] = number
	controller.order_resolved.connect(_receipt)
	visibility_changed.connect(func() -> void: _order = "")
	hide()

func _receipt(action: StringName, _command: String, ok: bool) -> void:
	if not is_visible_in_tree(): return
	_receipt_at = Time.get_ticks_msec()
	_order = String(action)
	_accepted = ok
	_failed_reason = controller.status

func receipt_visible() -> bool:
	return not _order.is_empty() and Time.get_ticks_msec() - _receipt_at < (2200 if _accepted else 5500)

func receipt_title() -> String:
	return "✓ " + Presentation.order_title(_order) if _accepted else "× " + Presentation.legacy_status(_failed_reason)

func _build(node_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Layout.action(button, 37, 14)
	add_child(button)
	return button

func _rebuild(ids: Array[String]) -> void:
	for button: Button in residents.values():
		remove_child(button)
		button.queue_free()
	residents.clear()
	_roster = ids
	_last_index = -1
	for index: int in ids.size():
		var id := ids[index]
		var button := _build("Member%d" % (index + 1))
		move_child(button, index)
		button.toggle_mode = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.x = 43.0
		button.text = str(index + 1)
		button.pressed.connect(func() -> void:
			if not button.disabled: controller.select_member(id, Input.is_key_pressed(KEY_SHIFT)))
		button.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT and not button.disabled:
				controller.select_member(id)
				controller.camera_rig.focus_selection())
		residents[id] = button

# The compact roster doubles as a numbered shortcut bar. Leave deliberate
# user bindings alone, including keys re-assigned to another game action.
func shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.echo or event.alt_pressed or event.ctrl_pressed or event.meta_pressed: return false
	if not controller.is_active() or not controller.placement.is_empty(): return false
	if controller.resource_areas != null and controller.resource_areas.drawing: return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return false
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code < KEY_0 or code > KEY_0 + _roster.size(): return false
	for action: StringName in InputMap.get_actions():
		if event.is_action(action): return false
	var index := code - KEY_1
	if index < 0:
		controller.select_all()
	else:
		controller.select_member(_roster[index], event.shift_pressed)
		var now := Time.get_ticks_msec()
		if not event.shift_pressed and _last_index == index and now - _last_tap < 350:
			controller.camera_rig.focus_selection()
		_last_tap = now
	_last_index = -1 if event.shift_pressed else index
	return true

func refresh(data: Dictionary) -> void:
	if not visible: return
	var ids: Array[String] = []
	for member: Dictionary in data.members: ids.append(member.id)
	if ids != _roster: _rebuild(ids)
	var locked: bool = not controller.is_active() or controller.gathering_pending
	var person: Dictionary = controller.member_record(controller.selected[0]) if controller.selected.size() == 1 else {}
	_meters.visible = not person.is_empty()
	if _meters.visible:
		_amounts.food.text = "%d%%" % roundi(person.hunger)
		_amounts.water.text = "%d%%" % roundi(person.hydration)
		_meters.tooltip_text = Text.format_text("TRIBE_RESIDENT_DETAIL_FOOD", {"percent": roundi(person.hunger)}) + "\n" + Text.format_text("TRIBE_RESIDENT_DETAIL_WATER", {"percent": roundi(person.hydration)})
	for member: Dictionary in data.members:
		var button: Button = residents[member.id]
		var task: String = member.cargo if not member.cargo.is_empty() else member.order
		var tint: Color = Layout.RESOURCE_COLORS.get(task, Layout.MINT)
		var icon := task if Layout.RESOURCE_COLORS.has(task) else "creature"
		button.icon = Icons.icon(icon, 17, tint)
		button.tooltip_text = button.text + "   " + Text.format_text("FLOW_WORKER_SHORTCUT", {"name": member.name})
		button.disabled = locked
		button.set_pressed_no_signal(member.id in controller.selected)
	for action: String in ACTIONS:
		var button: Button = buttons[action]
		button.tooltip_text = Presentation.order_title(action)
		button.disabled = locked or controller.selected.is_empty()
