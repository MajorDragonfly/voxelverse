extends VBoxContainer
const Trim = preload("res://ui/design/voxel_trim.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Model = preload("res://world/tribe/transport/site_transport_state.gd")
const Style = preload("res://ui/progression_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
var runtime: Node
var _title: Label
var _resource: OptionButton
var _amount: SpinBox
var _send: Button
var _cancel: Button
var _balance: Label
var _plan: Label
var _state: Label
var _destination: String = ""
var _kinds: Array[String] = []

func _ready() -> void:
	name = "SiteFreight"
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_theme_constant_override("separation", 6)
	_title = Style.label("", 17, Style.Design.ACCENT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_title)
	_balance = Style.label("", 13, Style.MUTED)
	_balance.name = "FreightBalance"
	add_child(_balance)
	_plan = Style.label("", 14, Style.SOCIAL)
	_plan.name = "FreightPlan"
	_plan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_plan)
	# Keep resource, quantity and confirmation together when the HUD scrolls.
	var row := HBoxContainer.new()
	row.name = "FreightOrder"
	row.add_theme_constant_override("separation", 6)
	add_child(row)
	_resource = OptionButton.new()
	_resource.name = "FreightResource"
	_resource.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resource.fit_to_longest_item = false
	_resource.clip_text = true
	_resource.add_theme_constant_override("icon_max_width", 20)
	row.add_child(_resource)
	_resource.item_selected.connect(func(_index: int) -> void: refresh())
	_amount = SpinBox.new()
	_amount.name = "FreightAmount"
	_amount.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amount.get_line_edit().add_theme_constant_override("minimum_character_width", 2)
	_amount.get_line_edit().add_theme_stylebox_override("normal", Trim.frame("ink", 10, "normal", 5))
	_amount.min_value = 1
	_amount.max_value = Model.CAPACITY
	_amount.value = 1
	_amount.allow_greater = false
	row.add_child(_amount)
	_send = Style.button("")
	_send.name = "SendSiteFreight"
	_send.theme_type_variation = &"PrimaryAction"
	_send.icon = Icons.icon("shipment", 19)
	Trim.button(_send, "sun", 8, 6)
	_send.autowrap_mode = TextServer.AUTOWRAP_OFF
	_send.pressed.connect(func() -> void:
		runtime.send(_destination, _kinds[_resource.selected], int(_amount.value))
		refresh())
	row.add_child(_send)
	_cancel = Style.button("")
	_cancel.name = "CancelSiteFreight"
	_cancel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cancel.pressed.connect(func() -> void: runtime.cancel(); refresh())
	add_child(_cancel)
	_state = Style.label("", 15, Style.MUTED)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_state)
	_amount.value_changed.connect(func(_value: float) -> void: _refresh_plan())
	refresh()

func prepare(destination: String, resource: String) -> Control:
	refresh()
	if destination != _destination or resource not in _kinds: return null
	_resource.select(_kinds.find(resource))
	refresh()
	var body: Dictionary = runtime.controller.body()
	_amount.value = Model.planned_amount(body, runtime.controller.village().get("id", ""), destination, resource)
	_refresh_plan()
	# Scroll the shared panel far enough to show the action along with
	# the selector and its balance. No order is placed until confirmation.
	return _send

func refresh() -> void:
	if _title == null: return
	var body: Dictionary = runtime.controller.body()
	var source: String = runtime.controller.village().get("id", "")
	_destination = ""
	for id: String in body.get("settlements", {}).get("entries", {}):
		if id != source: _destination = id
	var collection = runtime.controller.Settlements
	var target_key: String = "SETTLEMENT_HOME" if _destination == collection.origin_id(body) else "SETTLEMENT_OUTPOST"
	_title.text = Text.text("SITE_FREIGHT_TITLE") % Text.text(target_key)
	_send.text = Text.text("SITE_FREIGHT_DISPATCH")
	_send.tooltip_text = Text.text("SITE_FREIGHT_SEND")
	_send.accessibility_name = _send.tooltip_text
	_cancel.text = Text.text("SITE_FREIGHT_CANCEL")
	_amount.tooltip_text = Text.text("SITE_FREIGHT_AMOUNT")
	var next := Model.kinds(body, get_node("/root/GameState").campaign.data)
	if next != _kinds:
		var previous := _kinds[_resource.selected] if _resource.selected >= 0 else ""
		_kinds = next
		_resource.clear()
		for item: String in _kinds:
			_resource.add_icon_item(Icons.icon(item, 20), Text.text("TRIBE_RESOURCE_" + item.to_upper()))
		_resource.select(maxi(0, _kinds.find(previous)))
	else:
		for index: int in _kinds.size(): _resource.set_item_text(index, Text.text("TRIBE_RESOURCE_" + _kinds[index].to_upper()))
	var kind: String = _kinds[_resource.selected]
	_resource.tooltip_text = _resource.get_item_text(_resource.selected)
	var origin: Dictionary = runtime.controller.village()
	var destination: Dictionary = Model.village(body, _destination)
	var available: int = int(origin.get("stock", {}).get(kind, 0))
	var free: int = maxi(0, 48 - Model.Economy.reserve(destination, kind) - Model.Economy.pending(destination, kind)) if not destination.is_empty() else 0
	var selectable: int = mini(Model.CAPACITY, mini(available, free))
	_amount.max_value = maxi(1, selectable)
	if _amount.value > _amount.max_value: _amount.value = _amount.max_value
	_balance.visible = not destination.is_empty()
	_balance.text = Text.format_text("SITE_FREIGHT_BALANCE_STOCK", {"resource": Text.text("TRIBE_RESOURCE_" + kind.to_upper()), "source": available, "target": int(destination.get("stock", {}).get(kind, 0)), "free": free})
	for endpoint: Dictionary in [{"key": "SITE_FREIGHT_HERE", "village": origin}, {"key": "SITE_FREIGHT_THERE", "village": destination}]:
		_balance.text += "\n" + Text.format_text("SITE_FREIGHT_BALANCE_LEDGER", {"site": Text.text(endpoint.key), "held": Model.Ledger.amount(endpoint.village, "held", kind), "imports": Model.Ledger.amount(endpoint.village, "imports", kind), "exports": Model.Ledger.amount(endpoint.village, "exports", kind)})
	_balance.tooltip_text = Text.text("SITE_FREIGHT_BALANCE_HINT")
	var reason: String = runtime.reason(_destination)
	_send.disabled = not reason.is_empty() or selectable < 1
	_cancel.visible = Model.active(body)
	_cancel.disabled = not runtime.controller.is_active() or not Model.active(body) or body[Model.FIELD].cancel_requested
	var value: Dictionary = Model.job(body)
	var detail: String = Text.text(reason if not reason.is_empty() else "SITE_FREIGHT_HELP")
	if not value.is_empty():
		var status: String = "SITE_FREIGHT_STATUS_" + str(value.status).to_upper()
		if Model.active(body) and not value.blocked.is_empty(): status = "SITE_FREIGHT_STATUS_BLOCKED"
		elif Model.active(body) and body[Model.FIELD].cancel_requested: status = "SITE_FREIGHT_STATUS_RETURNING"
		detail = Text.text("SITE_FREIGHT_DETAIL") % [Text.text(status), int(value.amount), Text.text("TRIBE_RESOURCE_" + str(value.resource_id).to_upper())]
		if not Model.active(body): detail += "\n" + Text.text(reason if not reason.is_empty() else "SITE_FREIGHT_HELP")
	if not runtime.message.is_empty(): detail += "\n" + Text.text(runtime.message)
	_state.text = detail
	_refresh_plan()

func _refresh_plan() -> void:
	if _plan == null or _resource == null or _resource.selected < 0 or _resource.selected >= _kinds.size(): return
	var body: Dictionary = runtime.controller.body()
	var target: Dictionary = Model.village(body, _destination)
	var kind: String = _kinds[_resource.selected]
	var needed: int = Model.demand(target, kind) if not target.is_empty() else 0
	_plan.visible = needed > 0
	if _plan.visible:
		var load: int = int(_amount.value)
		_plan.text = "%s: %d / %d  ·  +%d → %d\n%s" % [Text.text("TRIBE_RESOURCE_ORE"), Model.Economy.reserve(target, kind), Model.Economy.Industry.INPUT_ORE, load, maxi(0, needed - load), Text.text("M8_SMELT_HINT")]
