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
var _call: Button
var _cancel: Button
var _balance: Label
var _plan: Label
var _state: Label
var _supply: Button
var _offer: Dictionary = {}
var _pressed_offer := []
var _relief: Button
var _provider := ""
var _pressed_provider := ""
var _destination: String = ""
var _kinds: Array[String] = []
var _summoned := ""

func _ready() -> void:
	name = "SiteFreight"
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_theme_constant_override("separation", 6)
	_title = Style.label("", 17, Style.Design.ACCENT)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_title)
	_supply = Style.button("")
	_supply.name = "PlanFirstSupplies"
	_supply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_supply.button_down.connect(func() -> void: _pressed_offer = [_offer, runtime.controller.village().id, _destination])
	_supply.pressed.connect(_prepare_supply)
	add_child(_supply)
	_balance = Style.label("", 13, Style.MUTED)
	_balance.name = "FreightBalance"
	add_child(_balance)
	_plan = Style.label("", 14, Style.SOCIAL)
	_plan.name = "FreightPlan"
	_plan.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_plan)
	_relief = Style.button("")
	_relief.name = "CallProvisioner"
	_relief.icon = Icons.icon("tribe", 20)
	_relief.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_relief.button_down.connect(func() -> void: _pressed_provider = _provider)
	_relief.pressed.connect(_call_provider)
	add_child(_relief)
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
	_call = Style.button("")
	_call.name = "CallSiteCarrier"
	_call.autowrap_mode = TextServer.AUTOWRAP_OFF
	Trim.button(_call, "jade", 8, 6)
	_call.pressed.connect(func() -> void:
		if runtime.call_carrier(_destination):
			_summoned = runtime.controller.selected[0]
		refresh())
	row.add_child(_call)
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
	_cancel.autowrap_mode = TextServer.AUTOWRAP_OFF
	Trim.button(_cancel, "pine", 8, 6)
	_cancel.pressed.connect(func() -> void: runtime.cancel(); refresh())
	row.add_child(_cancel)
	_state = Style.label("", 15, Style.MUTED)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_state)
	_amount.value_changed.connect(func(_value: float) -> void: _refresh_plan())
	refresh()

func _prepare_supply() -> void:
	var controller: Node = runtime.controller
	var shown := _pressed_offer
	_pressed_offer = []
	if not controller.is_active() or shown.is_empty() or not _supply.is_visible_in_tree() or _supply.disabled: return
	if shown != [_offer, controller.village().id, _destination] or _offer != _next_load(controller.body(), controller.village().id):
		refresh()
		return
	# Stage only the shown kind and amount. Carrier and dispatch stay explicit.
	_resource.select(_kinds.find(_offer.kind))
	refresh()
	_amount.value = _offer.amount
	_refresh_plan()
	if _call.visible: _call.grab_focus()
	elif _relief.visible: _relief.grab_focus()
	else: _resource.grab_focus()

func _next_load(body: Dictionary, source: String) -> Dictionary:
	var suggestion := Model.load_offer(body, source, _destination, get_node("/root/GameState").current_phase)
	if suggestion.is_empty() or suggestion.kind not in _kinds: return {}
	return suggestion

func _show_offer(target_key: String) -> void:
	_supply.visible = not _offer.is_empty()
	if not _supply.visible: return
	_supply.disabled = not runtime.controller.is_active() or _offer.amount < 1 or get_tree().paused
	_supply.icon = Icons.icon(_offer.kind, 20)
	var values := {"site": Text.text(target_key),
		"kind": Text.text("TRIBE_RESOURCE_" + str(_offer.kind).to_upper()), "count": _offer.amount}
	if _offer.has("remaining"):
		values["left"] = _offer.remaining
		var key := "M8_LINK_ORE" if _offer.kind == "ore" else "M8_LINK_RETURN"
		if _offer.amount == 0: key = "M8_LINK_FULL" if _offer.full else "M8_LINK_EMPTY"
		_supply.text = Text.format_text(key, values)
		return
	if not _offer.has("projects"):
		_supply.text = Text.format_text("SITE_FREIGHT_SUPPLY", values)
		return
	var names: PackedStringArray = []
	for project: String in _offer.projects: names.append(Text.text("TRIBE_PROJECT_" + project.to_upper()))
	values["projects"] = " + ".join(names)
	values["wood"] = _offer.wood
	values["stone"] = _offer.stone
	_supply.text = Text.format_text("SITE_FREIGHT_BUILD_NEED", values) + "\n" + Text.format_text(
		"SITE_FREIGHT_BUILD_LOAD" if _offer.amount > 0 else "SITE_FREIGHT_BUILD_GATHER", values)

func _call_provider() -> void:
	var id := _pressed_provider
	_pressed_provider = ""
	if not _relief.is_visible_in_tree() or id.is_empty() or id != _provider: return
	if runtime.call_relief(_destination, id): _summoned = id
	refresh()
	if _resource.is_visible_in_tree(): _resource.grab_focus()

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
	var in_transit := Model.active(body)
	var value := Model.job(body)
	var endpoint_id := _destination
	if in_transit:
		endpoint_id = value.source.settlement_id if body[Model.FIELD].cancel_requested else value.destination.settlement_id
	var target_key: String = "SETTLEMENT_HOME" if endpoint_id == collection.origin_id(body) else "SETTLEMENT_OUTPOST"
	_title.text = Text.text("SITE_FREIGHT_TITLE") % Text.text(target_key)
	_send.text = Text.text("SITE_FREIGHT_DISPATCH")
	_send.tooltip_text = Text.text("SITE_FREIGHT_SEND")
	_send.accessibility_name = _send.tooltip_text
	_cancel.text = Text.text("SITE_FREIGHT_RECALL")
	_cancel.tooltip_text = Text.text("SITE_FREIGHT_CANCEL")
	_cancel.accessibility_name = _cancel.tooltip_text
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
	var unloaded := not in_transit and _resource.disabled
	if in_transit and value.resource_id in _kinds: _resource.select(_kinds.find(value.resource_id))
	_resource.disabled = in_transit
	_amount.visible = not in_transit
	_send.visible = not in_transit
	var kind: String = _kinds[_resource.selected]
	_resource.tooltip_text = _resource.get_item_text(_resource.selected)
	var origin: Dictionary = runtime.controller.village()
	var destination: Dictionary = Model.village(body, _destination)
	var available: int = int(origin.get("stock", {}).get(kind, 0))
	var free: int = Model.free_space(destination, kind)
	var selectable: int = mini(Model.CAPACITY, mini(available, free))
	_amount.max_value = maxi(1, selectable)
	if _amount.value > _amount.max_value: _amount.value = _amount.max_value
	if unloaded and kind in Model.Ledger.INDUSTRIAL:
		_amount.value = Model.planned_amount(body, source, _destination, kind)
	_balance.visible = not destination.is_empty()
	_balance.text = Text.format_text("SITE_FREIGHT_BALANCE_STOCK", {"resource": Text.text("TRIBE_RESOURCE_" + kind.to_upper()), "source": available, "target": int(destination.get("stock", {}).get(kind, 0)), "free": free})
	for endpoint: Dictionary in [{"key": "SITE_FREIGHT_HERE", "village": origin}, {"key": "SITE_FREIGHT_THERE", "village": destination}]:
		_balance.text += "\n" + Text.format_text("SITE_FREIGHT_BALANCE_LEDGER", {"site": Text.text(endpoint.key), "held": Model.Ledger.amount(endpoint.village, "held", kind), "imports": Model.Ledger.amount(endpoint.village, "imports", kind), "exports": Model.Ledger.amount(endpoint.village, "exports", kind)})
	_balance.tooltip_text = Text.text("SITE_FREIGHT_BALANCE_HINT")
	var reason: String = runtime.reason(_destination)
	_send.disabled = not reason.is_empty() or selectable < 1
	if not _summoned.is_empty() and (_summoned not in runtime.controller.selected or runtime.controller.member_record(_summoned).get("order") != "move"):
		_summoned = ""
	var walking := not _summoned.is_empty() and not in_transit
	var candidate: Dictionary = runtime.loading_candidate() if not walking and reason == "SITE_FREIGHT_CARRIER" and selectable > 0 else {}
	_offer = _next_load(body, source)
	_show_offer(target_key)
	_provider = ""
	if not walking and candidate.is_empty() and selectable > 0 and reason == "SITE_FREIGHT_CARRIER":
		_provider = runtime.relief_id(_destination)
	_relief.visible = not _provider.is_empty()
	if _relief.visible:
		_relief.text = Text.format_text("SITE_FREIGHT_RELIEF", {"name": runtime.controller.member_record(_provider).name})
	_call.visible = walking or not candidate.is_empty()
	_call.disabled = walking
	if walking:
		_call.text = Text.text("SITE_FREIGHT_APPROACH")
		_call.tooltip_text = ""
	elif _call.visible:
		_call.text = Text.text("SITE_FREIGHT_SELECT" if candidate.ready else "SITE_FREIGHT_CALL")
		_call.tooltip_text = Text.text("SITE_FREIGHT_CALL_HINT")
	_cancel.visible = in_transit
	_cancel.disabled = not runtime.controller.is_active() or not in_transit or body[Model.FIELD].cancel_requested
	var detail: String = Text.text(reason if not reason.is_empty() else "SITE_FREIGHT_HELP")
	if not value.is_empty() and not in_transit:
		var status: String = "SITE_FREIGHT_STATUS_" + str(value.status).to_upper()
		detail = Text.text("SITE_FREIGHT_DETAIL") % [Text.text(status), int(value.amount), Text.text("TRIBE_RESOURCE_" + str(value.resource_id).to_upper())]
		if not walking: detail += "\n" + Text.text(reason if not reason.is_empty() else "SITE_FREIGHT_HELP")
	if runtime.message not in ["", "SITE_FREIGHT_SENT", "SITE_FREIGHT_RETURN_REQUESTED"]: detail += "\n" + Text.text(runtime.message)
	_state.text = detail
	_refresh_plan()

func _refresh_plan() -> void:
	if _plan == null or _resource == null or _resource.selected < 0 or _resource.selected >= _kinds.size(): return
	var body: Dictionary = runtime.controller.body()
	if Model.active(body):
		var job := Model.job(body)
		var status: String = "SITE_FREIGHT_STATUS_" + str(job.status).to_upper()
		if not job.blocked.is_empty(): status = "SITE_FREIGHT_STATUS_BLOCKED"
		elif body[Model.FIELD].cancel_requested: status = "SITE_FREIGHT_STATUS_RETURNING"
		_plan.visible = true
		_plan.text = Text.text("SITE_FREIGHT_DETAIL") % [Text.text(status), int(job.amount), Text.text("TRIBE_RESOURCE_" + str(job.resource_id).to_upper())]
		return
	var target: Dictionary = Model.village(body, _destination)
	var kind: String = _kinds[_resource.selected]
	var source: Dictionary = runtime.controller.village()
	var load := mini(int(_amount.value), mini(int(source.get("stock", {}).get(kind, 0)), Model.free_space(target, kind)))
	var needed := Model.demand(target, kind)
	var backhaul := Model.return_metal(source) if kind == "metal" else 0
	_plan.visible = needed > 0 or backhaul > 0
	if needed > 0:
		var plan := "SITE_FREIGHT_ORE_FULL" if load >= needed else "SITE_FREIGHT_ORE_PLAN"
		if load == 0:
			_plan.text = Text.format_text("REGION_ORE_STOCK", {"count": int(target.stock.ore), "total": Model.Economy.Industry.INPUT_ORE})
		else:
			_plan.text = Text.format_text(plan, {"stock": int(target.stock.ore), "total": Model.Economy.Industry.INPUT_ORE, "load": load, "left": maxi(0, needed - load)})
	elif backhaul > 0:
		var plan := "SITE_FREIGHT_RETURN_LAST" if load >= backhaul else "SITE_FREIGHT_RETURN_PLAN"
		_plan.visible = load > 0
		_plan.text = Text.format_text(plan, {"load": load, "left": maxi(0, backhaul - load)})
