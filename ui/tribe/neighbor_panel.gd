extends VBoxContainer
const Icons = preload("res://ui/design/field_icons.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const CouncilPanel = preload("res://ui/tribe/river_council_panel.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Style = preload("res://ui/progression_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/tribe/neighbor_presentation.gd")
const Model = preload("res://world/tribe/neighbors/neighbor_state.gd")
const SiteTransport = preload("res://world/tribe/transport/site_transport_state.gd")
var controller: Node
var detail: Label
var delivery_strip: VBoxContainer
var load_steps: Dictionary = {}
var cargo_label: Label
var carrier_button: Button
var delivery_hint: Label
var contact_button: Button
var aid_button: Button
var focus_button: Button
var home_button: Button
var courier_button: Button
var _courier_id: String = ""
var trade_button: Button
var return_trade_button: Button
var market_card: PanelContainer
var market_title: Label
var market_terms: Label
var market_button: Button
var council_button: Button
var council: CanvasLayer
var wood_button: Button
var market_steps: Array[ColorRect] = []

func _ready() -> void:
	name = "Nachbarn"
	process_mode = Node.PROCESS_MODE_ALWAYS
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	detail = Style.label("", 18)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(detail)
	_build_delivery()
	_build_market()
	var actions := HFlowContainer.new()
	add_child(actions)
	contact_button = Style.button("")
	aid_button = Style.button("")
	focus_button = Style.button("")
	home_button = Style.button("")
	courier_button = Style.button("")
	courier_button.name = "SelectTrader"
	courier_button.pressed.connect(_select_trader)
	trade_button = Style.button("")
	trade_button.name = "NeighborBarter"
	wood_button = Style.button("")
	wood_button.name = "NeighborBuyWood"
	wood_button.icon = Icons.icon("wood", 22)
	return_trade_button = Style.button("")
	return_trade_button.name = "ReturnNeighborBarter"
	for button: Button in [contact_button, aid_button, focus_button, home_button, courier_button, trade_button, wood_button, return_trade_button]:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size.x = 200
		actions.add_child(button)
	contact_button.pressed.connect(func() -> void: controller.neighbors.contact(); controller.panel.refresh())
	aid_button.pressed.connect(func() -> void: controller.neighbors.start_aid(); controller.panel.refresh())
	focus_button.pressed.connect(func() -> void: controller.neighbors.focus())
	home_button.pressed.connect(func() -> void: controller.neighbors.focus(true))
	trade_button.pressed.connect(func() -> void: controller.neighbors.start_trade(); controller.panel.refresh())
	wood_button.pressed.connect(func() -> void: controller.neighbors.start_trade_result(true); controller.panel.refresh())
	return_trade_button.pressed.connect(func() -> void: controller.neighbors.cancel_trade(); controller.panel.refresh())
	call_deferred("refresh")

func _build_delivery() -> void:
	delivery_strip = VBoxContainer.new()
	delivery_strip.visible = false
	add_child(delivery_strip)
	var goods := HBoxContainer.new()
	goods.add_theme_constant_override("separation", 14)
	delivery_strip.add_child(goods)
	for kind: String in Model.COST:
		var strip := HBoxContainer.new()
		strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		strip.size_flags_stretch_ratio = float(Model.COST[kind])
		goods.add_child(strip)
		load_steps[kind] = []
		for index in int(Model.COST[kind]):
			var step := ColorRect.new()
			step.custom_minimum_size.y = 5
			step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			step.mouse_filter = Control.MOUSE_FILTER_IGNORE
			strip.add_child(step)
			load_steps[kind].append(step)
	var row := HBoxContainer.new()
	delivery_strip.add_child(row)
	cargo_label = Style.label("", 16, Style.Design.ACCENT)
	cargo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(cargo_label)
	carrier_button = Style.button("")
	carrier_button.custom_minimum_size.x = 195
	carrier_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	carrier_button.pressed.connect(_select_carriers)
	row.add_child(carrier_button)
	delivery_hint = Style.label("", 16, Style.MUTED)
	delivery_strip.add_child(delivery_hint)

func _select_carriers() -> void:
	if not controller.is_active() or get_tree().paused: return
	# Re-read the current trips. A carrier may have arrived after the last refresh.
	var delivery := Model.delivery(controller.neighbors.data(), controller.village())
	if delivery.is_empty(): return
	var ids: Array = delivery[Presentation.carrier_group(delivery)]
	for i in ids.size():
		controller.select_member(ids[i], i > 0)

func _refresh_delivery(data: Dictionary) -> void:
	var delivery := Model.delivery(data, controller.village())
	delivery_strip.visible = not delivery.is_empty()
	if delivery.is_empty(): return
	for kind: String in load_steps:
		var received := int(data.aid.received[kind])
		var loaded := int(delivery.cargo[kind])
		for i in load_steps[kind].size():
			var step: ColorRect = load_steps[kind][i]
			step.color = Style.SOCIAL if i < received else (Style.Design.ACCENT if i < received + loaded else Style.Design.EDGE)
	cargo_label.text = Text.format_text("NEIGHBOR_AID_CARGO", delivery.cargo)
	carrier_button.visible = not delivery.carriers.is_empty()
	carrier_button.disabled = not controller.is_active() or get_tree().paused
	carrier_button.text = Presentation.carrier_action(delivery)
	# Don't offer to assign the same team again while they are still on the job.
	if controller.selected.any(func(id: String) -> bool: return id in delivery.carriers):
		aid_button.disabled = true
	delivery_hint.text = Presentation.delivery_hint(delivery)

func _trader_for(data: Dictionary) -> String:
	var body: Dictionary = controller.body()
	var reserved := str(SiteTransport.job(body).get("carrier_id", "")) if SiteTransport.active(body) else ""
	return Model.Barter.courier_id(data, controller.village(), controller.selected, reserved)

func _select_trader() -> void:
	if not controller.is_active() or get_tree().paused or _courier_id.is_empty() or courier_button.disabled: return
	# A job may have started or a load may have arrived after the label was drawn.
	var data: Dictionary = controller.neighbors.data()
	if _courier_id != _trader_for(data):
		refresh()
		return
	var focus := courier_button.has_focus()
	controller.select_member(_courier_id)
	refresh()
	if focus:
		for action: Button in [trade_button, wood_button]:
			if action.visible and not action.disabled:
				action.grab_focus()
				break

func _refresh_trader(data: Dictionary, facts: Dictionary) -> void:
	if not facts.met:
		_courier_id = ""
		courier_button.visible = false
		trade_button.visible = false
		wood_button.visible = false
		return
	var village: Dictionary = controller.village()
	_courier_id = _trader_for(data)
	var member := Model.Barter.resident(village, _courier_id)
	var chosen: bool = not member.is_empty() and controller.selected.size() == 1 and controller.selected[0] == _courier_id
	# Don't hide and show again on every refresh. Keyboard focus must survive the tick.
	courier_button.visible = facts.trade.active or not chosen
	trade_button.visible = not courier_button.visible
	wood_button.visible = trade_button.visible and market_card.visible and facts.market.met
	if courier_button.visible:
		courier_button.disabled = member.is_empty() or chosen or get_tree().paused or not controller.is_active()
		courier_button.tooltip_text = Text.text("NEIGHBOR_TRADE_HINT")
		if member.is_empty():
			courier_button.text = Text.text("NEIGHBOR_TRADER_NEEDED")
			return
		var key := "NEIGHBOR_TRADER_SELECT"
		if facts.trade.active:
			key = "NEIGHBOR_TRADER_STOPPED" if member.order == "wait" else "NEIGHBOR_TRADER_ROAD"
			courier_button.tooltip_text = Text.text("NEIGHBOR_TRADER_RESUME" if member.order == "wait" else "NEIGHBOR_TRADER_FOLLOW")
		courier_button.text = Text.format_text(key, {"name": member.name})
		return
	for button: Button in [trade_button, wood_button]:
		if not button.visible: continue
		var problem := Model.Barter.stock_problem(data, village, button == wood_button)
		if not problem.is_empty():
			button.disabled = true
			button.tooltip_text = Presentation.result_text(Model.Barter.result(false, problem))
			button.text = button.tooltip_text

func _build_market() -> void:
	market_card = PanelContainer.new()
	market_card.name = "RiverMarket"
	market_card.visible = false
	market_card.add_theme_stylebox_override("panel", Trim.frame("map", 12))
	add_child(market_card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	market_card.add_child(content)
	market_title = Style.label("", 18, Style.Design.ACCENT)
	content.add_child(market_title)
	var strip := HBoxContainer.new()
	content.add_child(strip)
	for index in Model.Barter.REQUIRED_TRIPS:
		var step := ColorRect.new()
		step.custom_minimum_size.y = 5
		step.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.add_child(step)
		market_steps.append(step)
	market_terms = Style.label("", 16, Style.TEXT)
	content.add_child(market_terms)
	market_button = Style.button("")
	market_button.name = "SignRiverMarket"
	market_button.theme_type_variation = &"PrimaryAction"
	Trim.button(market_button, "sun", 12, 12)
	market_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	market_button.pressed.connect(func() -> void: controller.neighbors.sign_market_result(); controller.panel.refresh())
	content.add_child(market_button)
	council_button = Style.button("")
	council_button.name = "OpenRiverCouncil"
	Symbols.apply(council_button, "social", 22)
	council_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	council_button.pressed.connect(_open_council)
	content.add_child(council_button)

func _open_council() -> void:
	if not is_instance_valid(council):
		council = CouncilPanel.new()
		council.controller = controller
		controller.panel.add_child(council)
	council.open()

func _refresh_market(facts: Dictionary) -> void:
	var medieval := int(get_node("/root/GameState").current_phase) in [2, 3]
	market_card.visible = medieval and facts.met
	# Hiding a focused button, even for one refresh, drops keyboard input.
	market_button.visible = market_card.visible and not facts.market.met and facts.market.trips >= facts.market.required and not facts.trade.active
	council_button.visible = market_card.visible and facts.market.met
	council_button.disabled = not controller.is_active()
	council_button.text = Text.text("COUNCIL_OPEN")
	if not market_card.visible: return
	var market: Dictionary = facts.market
	market_title.text = Text.text("NEIGHBOR_MARKET_TITLE")
	market_button.text = Text.text("NEIGHBOR_MARKET_BUTTON")
	wood_button.text = Text.text("NEIGHBOR_WOOD_BUTTON")
	wood_button.tooltip_text = Text.text("NEIGHBOR_WOOD_HINT")
	for i in market_steps.size():
		market_steps[i].color = Color("5bdbc0") if i < market.trips else Color("495861")
	if market.met:
		var treaty: Dictionary = facts.council
		if treaty.allied: market_title.text = Text.text("COUNCIL_UNION")
		market_terms.text = Text.text("COUNCIL_ACTIVE" if treaty.allied else "NEIGHBOR_MARKET_ACTIVE")
		if facts.trade.active: council_button.text = Text.text("COUNCIL_SHIP")
		if treaty.amount > 0:
			market_terms.text = Text.text("COUNCIL_RETURN") if treaty.stopping else Text.format_text("COUNCIL_PROGRESS", treaty)
		elif treaty.ready and not treaty.allied and not facts.trade.active:
			market_terms.text = Text.text("COUNCIL_PACT_READY")
	elif market.trips < market.required:
		market_terms.text = Text.format_text("NEIGHBOR_MARKET_COUNT", market)
	elif facts.trade.active:
		market_terms.text = Text.text("NEIGHBOR_MARKET_TRADING")
	else:
		market_terms.text = Text.format_text("NEIGHBOR_MARKET_READY", market)
		market_button.disabled = not controller.is_active() or get_tree().paused

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		# Keep the existing Controls, current tab, focus and parent scroll position.
		refresh()

func refresh() -> void:
	if not is_instance_valid(home_button):
		return
	contact_button.text = Text.text("NEIGHBOR_CONTACT")
	aid_button.text = Text.text("NEIGHBOR_AID")
	focus_button.text = Text.text("NEIGHBOR_FOCUS")
	home_button.text = Text.text("NEIGHBOR_HOME")
	trade_button.text = Text.text("NEIGHBOR_TRADE")
	return_trade_button.text = Text.text("NEIGHBOR_TRADE_RETURN_CONTROL")
	trade_button.tooltip_text = Text.text("NEIGHBOR_TRADE_HINT")
	aid_button.tooltip_text = Text.text("NEIGHBOR_AID_HINT")
	var tabs := get_parent() as TabContainer
	if tabs != null:
		var index := tabs.get_tab_idx_from_control(self)
		if index >= 0 and index < tabs.get_tab_bar().tab_count:
			tabs.set_tab_title(index, Text.text("NEIGHBOR_TAB"))
	var data: Dictionary = controller.neighbors.data()
	contact_button.visible = data.is_empty()
	aid_button.visible = not data.is_empty() and data["aid"]["status"] in ["offered", "active"]
	focus_button.visible = not data.is_empty()
	return_trade_button.visible = Model.Barter.active(data)
	for button: Button in [contact_button, aid_button, focus_button, home_button, trade_button, wood_button, return_trade_button]:
		button.disabled = not controller.is_active() or get_tree().paused
	aid_button.disabled = aid_button.disabled or controller.selected.size() < 2
	var facts := Model.progress(data)
	_refresh_delivery(data)
	_refresh_market(facts)
	_refresh_trader(data, facts)
	detail.text = Presentation.detail_text(facts)
