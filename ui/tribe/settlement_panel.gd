extends ScrollContainer
var _content: VBoxContainer
const Style = preload("res://ui/progression_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Collection = preload("res://world/tribe/settlement_collection.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Icons = preload("res://ui/design/field_icons.gd")
var runtime: Node
var smelt_order: Button
var _smelt: Button
var _help: Label
var _places: OptionButton
var _details: Label
var _found: Button
var _scout: Button
var _offer: Dictionary = {}
var _searching: bool = false
var _cancelled: bool = false
var _no_site: bool = false
var _visit: Button
var _ids: Array = []
var _timer: float = 0.0
var _freight: VBoxContainer

func _ready() -> void:
	name = "Siedlungen"
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	add_child(_content)
	_help = Style.label(Text.text("SETTLEMENT_HELP"), 16, Style.MUTED)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(_help)
	_places = OptionButton.new()
	_places.name = "SettlementChoice"
	_places.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(_places)
	_places.item_selected.connect(func(_index: int) -> void: refresh())
	_details = Style.label("", 16)
	_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(_details)
	_visit = Style.button(Text.text("SETTLEMENT_MANAGE"))
	_visit.name = "ManageSettlement"
	_visit.pressed.connect(func() -> void:
		if _places.selected >= 0: await runtime.select(_ids[_places.selected])
		refresh())
	_content.add_child(_visit)
	_scout = Style.button("")
	_scout.name = "ScoutOutpost"
	_scout.icon = Icons.icon("map", 20)
	_scout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scout.pressed.connect(_scout_pressed)
	_content.add_child(_scout)
	_found = Style.button(Text.text("SETTLEMENT_FOUND"))
	_found.name = "FoundSettlement"
	_found.icon = Icons.icon("outpost", 20)
	_found.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_found.pressed.connect(func() -> void:
		await runtime.found()
		refresh())
	_content.add_child(_found)
	_smelt = Style.button("")
	_smelt.name = "SmeltDelivery"
	_smelt.icon = Icons.icon("metal", 20)
	Trim.button(_smelt, "jade", 10, 6)
	_smelt.pressed.connect(func() -> void:
		refresh()
		if _smelt.visible and not _smelt.disabled:
			runtime.controller.issue_order("smelt")
			refresh())
	_content.add_child(_smelt)
	_freight = preload("res://ui/tribe/site_transport_panel.gd").new()
	_freight.runtime = runtime.controller.site_transport
	_content.add_child(_freight)
	refresh()

func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0:
		_timer = 0.25
		refresh()

func refresh() -> void:
	if _places == null: return
	if _freight != null: _freight.refresh()
	_help.text = Text.text("SETTLEMENT_HELP")
	_visit.text = Text.text("SETTLEMENT_MANAGE")
	_found.text = Text.text("SETTLEMENT_FOUND")
	var tabs := get_parent() as TabContainer
	if tabs != null:
		var index: int = tabs.get_tab_idx_from_control(self)
		if index >= 0 and index < tabs.get_tab_bar().tab_count: tabs.set_tab_title(index, Text.text("SETTLEMENT_TAB"))
	var body: Dictionary = runtime.controller.body()
	var ids: Array = Collection.ids(body)
	# Saved dictionaries can reload in alphabetical key order. Keep the two
	# places stable and open on the settlement whose residents we control.
	var origin := Collection.origin_id(body)
	if ids.size() > 1 and ids.back() == origin: ids.reverse()
	if ids != _ids:
		_ids = ids
		_places.clear()
		for id: String in _ids: _places.add_item(Text.text("SETTLEMENT_HOME") if id == Collection.origin_id(body) else Text.text("SETTLEMENT_OUTPOST"))
		if not _ids.is_empty(): _places.select(_ids.find(Collection.selected_id(body)))
	for index in range(_ids.size()): _places.set_item_text(index, Text.text("SETTLEMENT_HOME") if _ids[index] == Collection.origin_id(body) else Text.text("SETTLEMENT_OUTPOST"))
	if _places.selected < 0 or _places.selected >= _ids.size(): return
	var id: String = _ids[_places.selected]
	var data: Dictionary = Collection.village(body, id)
	var active: bool = id == Collection.selected_id(body)
	_found.visible = _ids.size() < Collection.MAX_SETTLEMENTS
	var note := ""
	if _found.visible:
		note = runtime.founding_reason()
		_found.disabled = _searching or not note.is_empty()
		if note.is_empty(): note = Text.text("SETTLEMENT_ARRIVED")
		note = _guidance(note)
	else:
		_scout.visible = false
	_details.text = (Text.text("SETTLEMENT_DETAIL") % [Text.text("SETTLEMENT_NEAR") if active else Text.text("SETTLEMENT_FAR"), data.members.size(), data.stock.wood, data.stock.stone, data.stock.food, data.stock.water, note]).strip_edges()
	_visit.visible = not active
	_visit.disabled = runtime.busy or active or not runtime.controller.is_active()
	# Keep the workshop's selection, technology and storage checks authoritative.
	var running := Industry.active(data)
	_smelt.visible = active and smelt_order.visible and not Industry.site(data).is_empty() and (running or int(data.stock.ore) >= Industry.INPUT_ORE)
	if _smelt.visible:
		_smelt.disabled = runtime.busy or running or smelt_order.disabled or not runtime.controller.is_active()
		_smelt.tooltip_text = smelt_order.tooltip_text
		_smelt.text = Text.text("REGION_SMELTING") if running else Text.format_text("SETTLEMENT_SMELT", {"ore": Industry.INPUT_ORE, "metal": Industry.OUTPUT_METAL})

func _guidance(note: String) -> String:
	var offer: Dictionary = runtime.founder_offer()
	if offer != _offer: _no_site = false
	_offer = offer
	# Hiding a focused button even for one refresh drops focus and can swallow
	# the mouse release of a click that began in the previous physics step.
	_scout.visible = not offer.is_empty()
	if offer.is_empty(): return note
	var member: Dictionary = runtime.controller.member_record(offer.id)
	var values := {"name": member.name}
	var ready: bool = runtime.controller.navigation.is_ready()
	_scout.disabled = _cancelled or (offer.action == "send" and not ready and not _searching)
	if _searching:
		_scout.text = Text.text("OUTPOST_CANCEL")
		return Text.format_text("OUTPOST_LOOKING", values)
	if offer.action == "select":
		_scout.text = Text.format_text("OUTPOST_CHOOSE", values)
		return note
	if offer.action == "follow":
		_scout.text = Text.format_text("OUTPOST_FOLLOW", values)
		values.meters = Text.number(Collection.Home.distance(member.position, member.destination), 1)
		return Text.format_text("OUTPOST_WALKING", values)
	_scout.text = Text.format_text("OUTPOST_SEND" if _found.disabled else "OUTPOST_ALTERNATE", values)
	if _no_site: return Text.text("OUTPOST_UNAVAILABLE")
	if not ready: return Text.text("SETTLEMENT_ROUTES_PENDING")
	if not _found.disabled: return note
	values.meters = Text.number(Collection.Home.distance(member.position, runtime.controller.village().anchor), 1)
	return Text.format_text("OUTPOST_DISTANCE", values)

func _still_searching(request: Dictionary) -> bool:
	return not _cancelled and is_visible_in_tree() and runtime.founder_offer() == request

func _scout_pressed() -> void:
	if _searching:
		_cancelled = true
		return
	var request := _offer
	# Don't substitute a different resident or action between drawing and input.
	if request.is_empty() or _scout.disabled or not _still_searching(request): return
	var tribe: Node = runtime.controller
	match request.action:
		"select": tribe.select_member(request.id)
		"follow": tribe.camera_rig.focus_selection()
		"send":
			_searching = true
			_no_site = false
			refresh()
			var start: Vector3 = tribe.actors[request.id].global_position
			var target: Vector3 = await runtime.find_outpost(_still_searching.bind(request), start)
			_searching = false
			if _still_searching(request):
				if not target.is_finite():
					_no_site = true
				elif tribe.issue_order("move", target):
					tribe.camera_rig.move_focus(target - tribe._focus)
					tribe.camera_rig.update_camera()
			_cancelled = false
	refresh()

func inspect(id: String, resource: String) -> Control:
	refresh()
	var index: int = _ids.find(id)
	if index < 0: return null
	_places.select(index)
	refresh()
	if not resource.is_empty(): return _freight.prepare(id, resource)
	return _smelt if _smelt.visible else _places

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready(): refresh()
