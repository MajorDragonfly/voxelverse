extends CanvasLayer
## One modal visit to the signed market. Only the neighbor runtime commits.
const Icons = preload("res://ui/design/field_icons.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Barter = preload("res://world/tribe/neighbors/neighbor_barter.gd")
const Council = Barter.Council
const Crossing = preload("res://ui/tribe/river_crossing.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
const Design = Style.Design
const Symbols = Style.Symbols
var controller: Node
var is_open := false
var _owns_pause := false
var _closing := false
var _origin: Dictionary
var _partner: Dictionary
var _campaign: Dictionary
var _previous_focus: WeakRef
var _previous_mouse: Input.MouseMode
var _shade: ColorRect
var _frame: PanelContainer
var _scroll: ScrollContainer
var _split: BoxContainer
var _scene: SubViewportContainer
var _courier: OptionButton
var _available := [0, 0]
var _direction := 0
var _trips := 1
var _plus: Button
var _minus: Button
var _quantity: Label
var _buttons: Array[Button] = []
var _values: Array[Label] = []
var _hint: Label
var _terms: Label
var _scale: float = 1.0
var _language: String
var _submit: Button
var _close: Button

func _ready() -> void:
	name = "RiverCouncil"
	layer = 76
	process_mode = Node.PROCESS_MODE_ALWAYS
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	get_viewport().size_changed.connect(_layout)
	hide()
	set_process(false)

func open() -> void:
	if _owns_pause or not controller.is_active() or controller._state.current_phase not in [2, 3]: return
	_origin = controller.village()
	_partner = controller.neighbors.data()
	_campaign = controller._state.campaign.data
	if not Barter.signed(_partner): return
	_previous_focus = weakref(get_viewport().gui_get_focus_owner())
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	is_open = true
	_owns_pause = true
	get_tree().paused = true
	_available = [Council.available(_partner, _origin, false), Council.available(_partner, _origin, true)]
	_direction = 1 if _available[1] > 0 and (_available[0] == 0 or (Council.facts(_partner.barter).food and not Council.ready(_partner.barter))) else 0
	_trips = 1
	show()
	_build()
	set_process(true)

func _current() -> bool:
	return is_instance_valid(controller) and controller.has_loaded_village() and controller._state.current_phase in [2, 3] \
		and is_same(_campaign, controller._state.campaign.data) and is_same(_origin, controller.village()) \
		and is_same(_partner, controller.neighbors.data()) and Barter.signed(_partner)

func _process(_delta: float) -> void:
	if is_open and (not get_tree().paused or not _current()): _finish()
	elif is_open and _language != TranslationServer.get_locale(): _retranslate()
	elif is_open and _scale != _ui_scale(): _layout()

func _retranslate() -> void:
	var carrier := _chosen_id()
	var focus := get_viewport().gui_get_focus_owner()
	var key: String = focus.name if focus != null and _shade.is_ancestor_of(focus) else ""
	var offset := _scroll.scroll_vertical
	_discard()
	_build()
	if is_instance_valid(_courier):
		for index in _courier.item_count:
			if _courier.get_item_metadata(index) == carrier: _courier.select(index)
	var replacement := _shade.find_child(key, true, false) as Control if not key.is_empty() else null
	if replacement != null: replacement.grab_focus()
	_scroll.set_deferred("scroll_vertical", offset)

func _discard() -> void:
	remove_child(_shade)
	_shade.queue_free()
	_shade = null
	_courier = null
	_buttons.clear()
	_values.clear()

func _input(event: InputEvent) -> void:
	if _closing:
		get_viewport().set_input_as_handled()
		return
	if not is_open: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()
	elif event is InputEventKey and (event.physical_keycode == KEY_M or event.keycode == KEY_M):
		get_viewport().set_input_as_handled()

func _finish(action: String = "") -> void:
	if not is_open: return
	is_open = false
	_closing = true
	set_process(false)
	var carrier := _chosen_id()
	var trips := _trips
	hide()
	_discard()
	# The release event must never reach the world behind the panel.
	await get_tree().process_frame
	if not is_inside_tree(): return
	var same_session := get_tree().paused and _current()
	_release()
	_closing = false
	_origin = {}
	_partner = {}
	_campaign = {}
	if not same_session or not controller.is_active(): return
	match action:
		"ally": controller.neighbors.council_result("ally")
		"food", "wood": controller.neighbors.council_result(action, trips, carrier)
		"recall": controller.neighbors.cancel_trade()
		"locate": controller.neighbors.focus_carrier()
	controller.panel.refresh()
	var previous: Object = _previous_focus.get_ref() if _previous_focus != null else null
	if previous is Control and previous.is_visible_in_tree(): previous.grab_focus()

func _release() -> void:
	if not _owns_pause: return
	_owns_pause = false
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse

func _exit_tree() -> void:
	_release()

func _ui_scale() -> float:
	var settings := get_node_or_null("/root/DisplaySettings")
	return clampf(float(settings.ui_scale), 1.0, 1.5) if settings else 1.0

func _layout() -> void:
	if not is_open or not is_instance_valid(_shade): return
	var window := Vector2(get_window().size)
	if window.x <= 0 or window.y <= 0: return
	_scale = _ui_scale()
	window = (window / _scale).floor()
	var scale_factor := get_viewport().get_visible_rect().size.x / window.x
	transform = Transform2D(0.0, Vector2.ONE * scale_factor, 0.0, Vector2.ZERO)
	_shade.size = window
	_split.vertical = window.x < 782
	var area := Vector2(minf(1096, window.x - 26), minf(684, window.y - 26))
	_frame.custom_minimum_size = area
	_scene.custom_minimum_size.y = clampf(window.x * 0.23, 177, 298) if not _split.vertical else 218.0

func _build() -> void:
	_language = TranslationServer.get_locale()
	var facts := Council.facts(_partner.barter)
	_shade = ColorRect.new()
	_shade.name = "CouncilBackdrop"
	_shade.color = Color("031521d9")
	_shade.theme = Design.theme()
	add_child(_shade)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", Trim.frame("map", 18))
	var center := CenterContainer.new()
	_shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(_frame)
	var content := _column(_frame, 12)
	var top := _row(content)
	top.add_child(Symbols.view("social", 32, Design.ACCENT))
	Style.label(top, Text.text("COUNCIL_TITLE"), 32).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close = _button(top, "CouncilClose", Text.text("Schließen"), _finish, "close")
	_scroll = ScrollContainer.new()
	_scroll.name = "CouncilScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_scroll)
	_split = BoxContainer.new()
	_split.add_theme_constant_override("separation", 20)
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_split)
	var left := _column(_split, 10)
	_scene = Crossing.new()
	left.add_child(_scene)
	_scene.build(_partner.stock, facts.allied)
	var heading := _row(left)
	heading.add_child(Symbols.view("tribe", 25, Design.ACCENT))
	Style.label(heading, _partner.name + "   ·   " + Text.text("COUNCIL_UNION" if facts.allied else "COUNCIL_PACT"), 22, Design.ACCENT)
	var seals := _row(left)
	for key: String in ["food", "wood"]:
		var ink: Color = Design.SOCIAL if facts[key] else Design.MUTED
		var seal := _row(seals)
		seal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seal.add_child(Symbols.view("check" if facts[key] else key, 20, ink))
		var values := {"item": _item(key), "state": Text.text("COUNCIL_EARNED" if facts[key] else "COUNCIL_MISSING")}
		_wrap(seal, Text.format_text("COUNCIL_SEAL", values), 16, ink)
	_wrap(left, Text.text("COUNCIL_REWARD" if facts.ready else "COUNCIL_PROOF"), 17)
	var active := Barter.active(_partner)
	if facts.ready and not facts.allied:
		var ally := _button(left, "CouncilAlly", Text.text("COUNCIL_JOIN"), _finish.bind("ally"), "social", true)
		ally.disabled = active
	var inset := PanelContainer.new()
	inset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset.add_theme_stylebox_override("panel", Trim.frame("ink", 16))
	_split.add_child(inset)
	var right := _column(inset, 9)
	if active: _journey(right, facts)
	else: _plan(right)
	_layout()
	_close.grab_focus()

func _journey(parent: Control, facts: Dictionary) -> void:
	var trade: Dictionary = _partner.barter
	var member := Barter.resident(_origin, trade.carrier)
	var title := Text.text("COUNCIL_WOOD" if Barter.reverse(trade) else "COUNCIL_FOOD")
	Style.label(parent, title, 24)
	var status := _row(parent)
	status.add_child(Symbols.view(member.cargo, 23, Design.ACCENT))
	_wrap(status, member.name + "   ·   " + Text.format_text("COUNCIL_SENT", {"item": _item(member.cargo)}), 18, Design.ACCENT)
	_wrap(parent, Text.format_text("COUNCIL_PROGRESS", facts) if facts.amount else Text.text("COUNCIL_SINGLE"), 18, Design.SOCIAL)
	if facts.amount:
		var stamps := _row(parent)
		for index in int(facts.amount):
			var stamp := ColorRect.new()
			stamp.color = Design.SOCIAL if index < facts.done else (Design.ACCENT if index == facts.done else Design.EDGE)
			stamp.custom_minimum_size.y = 5
			stamp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			stamps.add_child(stamp)
	_stock(parent, false)
	_button(parent, "CouncilLocate", Text.text("COUNCIL_FIND"), _finish.bind("locate"), "route", true)
	if facts.stopping or trade.leg.begins_with("return_"):
		_wrap(parent, Text.text("COUNCIL_RETURN"), 17)
	else:
		_button(parent, "CouncilRecall", Text.text("COUNCIL_RECALL" if facts.amount else "NEIGHBOR_TRADE_RETURN"), _finish.bind("recall"), "back")

func _plan(parent: Control) -> void:
	Style.label(parent, Text.text("COUNCIL_JOURNEY"), 24)
	var choices := _row(parent)
	for i in 2:
		var choice := _button(choices, ["CouncilFood", "CouncilWood"][i], Text.text(["COUNCIL_FOOD", "COUNCIL_WOOD"][i]), _select.bind(i), ["food", "wood"][i])
		choice.toggle_mode = true
		choice.add_theme_stylebox_override("hover_pressed", Trim.frame("jade", 9, "hover"))
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.add_theme_stylebox_override("pressed", Trim.frame("jade", 9))
		_buttons.append(choice)
	var row := _row(parent)
	Style.label(row, Text.text("COUNCIL_COUNT"), 18).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minus = _button(row, "CouncilLess", "", _adjust.bind(-1), "left")
	_quantity = Style.label(row, "", 21, Design.ACCENT)
	_quantity.custom_minimum_size.x = 68
	_quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plus = _button(row, "CouncilMore", "", _adjust.bind(1), "right")
	_stock(parent, true)
	var courier_row := _row(parent)
	Style.label(courier_row, Text.text("COUNCIL_COURIER"), 18)
	_courier = OptionButton.new()
	_courier.name = "CouncilCourier"
	_courier.fit_to_longest_item = false
	_courier.clip_text = true
	_courier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	courier_row.add_child(_courier)
	for member: Dictionary in _origin.members:
		var id: String = member.id
		if not Barter.carrier_problem(_partner, _origin, id).is_empty() or controller.SiteTransport.bound(controller.body(), id): continue
		var actor: Node = controller.actors.get(id)
		if not is_instance_valid(actor) or actor.get("is_dead") == true: continue
		var i := _courier.item_count
		_courier.add_item(member.name)
		_courier.set_item_metadata(i, id)
		if controller.selected.size() == 1 and controller.selected[0] == id: _courier.select(i)
	_courier.disabled = _courier.item_count == 0
	_terms = _wrap(parent, "", 17, Design.SOCIAL)
	_hint = _wrap(parent, "", 16)
	_hint.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_submit = _button(parent, "CouncilSend", Text.text("COUNCIL_SEND"), _dispatch, "route", true)
	_adjust(0)

func _chosen_id() -> String:
	if not is_instance_valid(_courier) or _courier.selected == -1: return ""
	return str(_courier.get_item_metadata(_courier.selected))

func _dispatch() -> void:
	if not _submit.disabled: _finish("wood" if _direction else "food")

func _select(index: int) -> void:
	_direction = index
	_adjust(0)

func _adjust(change: int) -> void:
	var maximum: int = _available[_direction]
	_trips = clampi(_trips + change, 1, maxi(maximum, 1))
	for i in 2:
		_buttons[i].set_pressed_no_signal(i == _direction)
	_minus.disabled = _trips <= 1
	_plus.disabled = _trips >= maximum
	_quantity.text = "%d / %d" % [mini(_trips, maximum), maximum]
	_submit.disabled = maximum <= 0 or _courier.disabled
	var policy := "COUNCIL_HOME_ONLY" if Council.allied(_partner.barter) else "COUNCIL_FLOOR"
	_terms.visible = maximum > 0
	_terms.text = Text.format_text("COUNCIL_GOODS", {"count":_trips, "offer":_item("food" if _direction else "wood"), "purchase":_item("wood" if _direction else "food")})
	if maximum <= 0:
		var reason := Council.shortage(_partner, _origin, _direction == 1)
		policy = {"empty":"COUNCIL_RACK_EMPTY", "reserve":"COUNCIL_SCARCE", "home":"COUNCIL_INVENTORY", "full":"COUNCIL_FULL"}[reason]
	elif _courier.disabled: policy = "COUNCIL_EMPTY"
	_hint.text = Text.text(policy)
	_hint.add_theme_color_override("font_color", Design.DANGER if _submit.disabled else Design.MUTED)
	var net: int = mini(maximum, _trips) * (-1 if _direction else 1)
	for i in 4:
		var before: int = int((_origin if i < 2 else _partner).stock["wood" if i % 2 else "food"])
		var delta: int = net if i in [0, 3] else -net
		_values[i].text = "%d  →  %d" % [before, before + delta] if delta else str(before)
		_values[i].add_theme_color_override("font_color", Design.SOCIAL if delta > 0 else (Design.ACCENT if delta < 0 else Design.MUTED))

func _stock(parent: Control, preview: bool) -> void:
	parent.add_child(HSeparator.new())
	var table := GridContainer.new()
	table.columns = 3
	table.add_theme_constant_override("h_separation", 9)
	table.add_theme_constant_override("v_separation", 9)
	parent.add_child(table)
	_wrap(table, Text.text("COUNCIL_PREDICT") if preview else "", 15)
	for key: String in ["food", "wood"]:
		var title := _row(table)
		title.add_child(Symbols.view(key, 19, Design.ACCENT))
		Style.label(title, _item(key), 16, Design.MUTED)
	for side: Dictionary in [_origin, _partner]:
		_wrap(table, Text.text("COUNCIL_LOCAL") if is_same(side, _origin) else _partner.name, 17, Design.TEXT)
		for key: String in ["food", "wood"]:
			var n := Style.label(table, str(side.stock[key]), 19)
			n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			n.custom_minimum_size.x = 86
			_values.append(n)
	parent.add_child(HSeparator.new())

func _item(key: String) -> String:
	return Text.text("TRIBE_RESOURCE_FOOD" if key == "food" else "TRIBE_RESOURCE_WOOD")

func _wrap(parent: Control, value: String, size: int, color: Color = Design.MUTED) -> Label:
	var label := Style.label(parent, value, size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

func _column(parent: Control, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column

func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row

func _button(parent: Control, id: String, caption: String, action: Callable, symbol: String, primary: bool = false) -> Button:
	var button := Style.button(parent, caption, action, id, primary)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size = Vector2(48, 46)
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_font_size_override("font_size", 17)
	Symbols.apply(button, symbol, 21)
	if Icons.GLYPHS.has(symbol): button.icon = Icons.icon(symbol, 21)
	elif primary: button.icon = Symbols.texture(symbol, Design.INK, 42)
	if id == "CouncilClose": button.autowrap_mode = TextServer.AUTOWRAP_OFF
	return button
