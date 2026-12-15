extends VBoxContainer
const Plates = preload("res://ui/design/voxel_plates.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Places = preload("res://ui/world_map/regional_places.gd")
const Chart = preload("res://ui/world_map/regional_chart.gd")
const Design = preload("res://ui/design/design_system.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Distance = preload("res://ui/world_map/atlas_presentation.gd")
const NeighborText = preload("res://ui/tribe/neighbor_presentation.gd")
const ITEMS := ["food", "water", "wood", "stone", "fiber", "milk", "eggs", "flint", "ore", "metal"]
signal manage(place: Dictionary, resource: String)
signal navigate(place: Dictionary)
var chart := Chart.new()
var rows: Array[Dictionary] = []
var tabs: Array[Button] = []
var current: int = 0
var _scroll := ScrollContainer.new()
var _column := VBoxContainer.new()
var _heading: Label
var _status: Label
var _location: Label
var _comparison: Label
var _lines: Dictionary = {}
var _route: Label
var _action: Button
var _supply: Button
var _waypoint: Button
var _message: Label
var _suggested: String = ""
var _campaign: String = ""
var _body: Dictionary
var _note: String

func _ready() -> void:
	name = "AtlasRegionView"
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)
	var choices := HBoxContainer.new()
	choices.name = "RegionChoices"
	choices.add_theme_constant_override("separation", 8)
	add_child(choices)
	for index: int in Places.Sites.MAX_SETTLEMENTS + 1:
		var tab := Button.new()
		tab.name = "RegionChoice%d" % index
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		Trim.button(tab, "pine", 12, 9)
		tab.add_theme_constant_override("icon_max_width", 24)
		tab.add_theme_constant_override("h_separation", 7)
		tab.add_theme_stylebox_override("pressed", Trim.frame("jade", 12, "normal", 9))
		tab.add_theme_stylebox_override("hover_pressed", Trim.frame("jade", 12, "hover", 9))
		tab.clip_text = true
		tab.pressed.connect(select.bind(index))
		choices.add_child(tab)
		tabs.append(tab)
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	add_child(split)
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.name = "RegionChart"
	chart.picked.connect(func(index: int) -> void:
		select(index)
		if tabs[index].is_visible_in_tree(): tabs[index].grab_focus())
	split.add_child(chart)
	var inset := PanelContainer.new()
	inset.add_theme_stylebox_override("panel", Trim.frame("ink", 14, "normal", 12))
	split.add_child(inset)
	_scroll.name = "RegionDetails"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	inset.add_child(_scroll)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_column)
	_status = _line(15, Design.ACCENT)
	_heading = _line(28)
	_location = _line(16, Design.MUTED)
	_column.add_child(HSeparator.new())
	_comparison = _line(15, Design.MUTED)
	for kind: String in ITEMS:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 9)
		_column.add_child(line)
		line.add_child(Icons.view(kind, 22, Design.TEXT))
		var caption: Label = Style.label(line, "", 17)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var amount: Label = Style.label(line, "", 18)
		var other: Label = Style.label(line, "", 17, Design.MUTED)
		other.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_lines[kind] = {"row": line, "label": caption, "amount": amount, "other": other}
	_column.add_child(HSeparator.new())
	_route = _line(17, Design.SOCIAL)
	_message = _line(16, Design.DANGER)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(space)
	_action = _button("RegionManage", func() -> void: manage.emit(rows[current], ""), true)
	_supply = _button("RegionSupply", func() -> void: manage.emit(rows[current], _suggested))
	_waypoint = _button("RegionDestination", func() -> void: navigate.emit(rows[current]))
	_waypoint.icon = Icons.icon("map", 22)
	Trim.button(_supply, "jade", 12, 8)

func _line(px: int, color: Color = Design.TEXT) -> Label:
	var label: Label = Style.label(_column, "", px, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _button(id: String, action: Callable, primary: bool = false) -> Button:
	var button: Button = Style.button(_column, "", action, id, primary)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	return button

func layout(width: float, zoom: float) -> void:
	_column.add_theme_constant_override("separation", 3 if get_window().size.y <= 800 else 5)
	_scroll.custom_minimum_size.x = minf(width * 0.47, 346 * zoom)
	chart.ui_scale = zoom
	for tab: Button in tabs:
		tab.add_theme_font_size_override("font_size", roundi(minf(18 * zoom, width / 39)))
		tab.expand_icon = width < 670
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	for button: Button in [_action, _supply, _waypoint]:
		button.add_theme_font_size_override("font_size", roundi(17 * zoom))
	for line: Dictionary in _lines.values(): line.other.custom_minimum_size.x = 50 * zoom

func begin(places: Array[Dictionary], body: Dictionary, campaign: String, source: Node) -> void:
	rows = places
	_body = body
	_campaign = campaign
	chart.configure(rows, source)
	var start: int = rows.find_custom(func(row: Dictionary) -> bool: return row.active)
	select(maxi(start, 0))
	tabs[0].get_parent().visible = rows.size() > 1
	if rows.size() > 1: tabs[current].grab_focus()
	else: _action.grab_focus()

func clear() -> void:
	chart.clear()
	rows = []
	_body = {}
	_campaign = ""

func matches(body: Dictionary, campaign: String) -> bool:
	return is_same(body, _body) and campaign == _campaign and not rows.is_empty()

func select(index: int) -> void:
	if index < 0 or index >= rows.size(): return
	current = index
	_note = ""
	_scroll.scroll_vertical = 0
	chart.focus_site(index)
	refresh()

func feedback(key: String) -> void:
	_note = key
	refresh()
	if not key.is_empty():
		await get_tree().process_frame
		if not is_inside_tree(): return
		await get_tree().process_frame
		if is_inside_tree() and is_visible_in_tree(): _scroll.ensure_control_visible(_waypoint)

func refresh() -> void:
	if rows.is_empty(): return
	chart.queue_redraw()
	for i: int in tabs.size():
		var tab: Button = tabs[i]
		tab.visible = i < rows.size()
		if not tab.visible: continue
		var place: Dictionary = rows[i]
		tab.text = Places.title(place)
		tab.tooltip_text = tab.text
		tab.set_pressed_no_signal(i == current)
		tab.icon = Plates.icon("social") if place.kind == "neighbor" else Icons.icon("outpost" if place.kind == "outpost" else "tribe", 24)
	var row: Dictionary = rows[current]
	var neighbor: bool = row.kind == "neighbor"
	_heading.text = Places.title(row)
	_status.add_theme_color_override("font_color", Chart.COLORS[row.kind])
	if neighbor:
		_status.text = Text.text("REGION_MARKET" if row.contact.get("market", {}).get("met", false) else ("REGION_FRIEND" if row.contact.met else "REGION_CONTACT"))
	else:
		_status.text = Text.text("SETTLEMENT_NEAR" if row.active else "SETTLEMENT_FAR")
	_location.text = Text.format_text("REGION_PEOPLE", {"count": row.residents})
	if current != 0:
		_location.text += "  ·  " + Text.format_text("REGION_DISTANCE", {"distance": Distance.distance_text(chart.surface.project(row.address).length())})
	var compare: Dictionary = {}
	if current != 0: compare = rows[0]
	elif rows.size() > 1 and rows[1].kind == "outpost": compare = rows[1]
	_stock(row, compare)
	_route.text = _relations(row) if neighbor else _connection(row)
	_action.text = Text.text("REGION_DIPLOMACY" if neighbor else "REGION_MANAGE")
	_supply.visible = not _suggested.is_empty()
	if _supply.visible:
		_supply.icon = Icons.icon(_suggested, 22)
		_supply.text = Text.format_text("REGION_PREPARE", {"resource": _resource(_suggested)})
		if _suggested == "metal" and compare.get("backhaul", 0) > 0:
			_route.text = Text.format_text("REGION_RETURN_DUE", {"amount": compare.backhaul})
			_supply.text = Text.format_text("REGION_RETURN_METAL", {"amount": Places.Freight.planned_amount(_body, compare.id, row.id, "metal")})
		_supply.tooltip_text = Text.format_text("REGION_PREPARE_HINT", {"source": Places.title(compare), "target": Places.title(row)})
	var waypoint: String = Places.waypoint(_body, row)
	var tracked: bool = not waypoint.is_empty() and Places.Navigation.view(_body).get("target", {}).get("id") == waypoint
	var known: bool = chart.tracker.atlas.known(row.address)
	_waypoint.disabled = tracked or not known
	_waypoint.text = Text.text("REGION_TRACKING" if tracked else ("REGION_PIN" if waypoint.is_empty() else "REGION_TARGET"))
	_waypoint.tooltip_text = Text.text("REGION_KNOWN" if not known else "REGION_TARGET_HELP")
	_message.visible = not _note.is_empty()
	if _message.visible: _message.text = Text.text(_note)

func _resource(kind: String) -> String:
	return Text.text("TRIBE_RESOURCE_" + kind.to_upper())

func _stock(row: Dictionary, other: Dictionary) -> void:
	_suggested = ""
	_comparison.text = Text.text("REGION_STOCK") if other.is_empty() else Text.format_text("REGION_COMPARE", {"other": Places.title(other)})
	var shipping := Places.Freight.kinds(_body, get_node("/root/GameState").campaign.data)
	for kind: String in ITEMS:
		var line: Dictionary = _lines[kind]
		var count: int = int(row.stock.get(kind, 0))
		var available: int = int(other.get("stock", {}).get(kind, 0))
		var needed: int = int(row.get("demand", {}).get(kind, 0))
		var furnace: bool = kind == "ore" and row.get("smelter", false) and "ore" in shipping
		line.row.visible = row.stock.has(kind) and (kind in ["wood", "water", "stone", "food"] or count > 0 or available > 0 or furnace)
		if not line.row.visible: continue
		line.label.text = _resource(kind).capitalize()
		line.amount.text = str(count)
		line.amount.add_theme_color_override("font_color", Design.TEXT if count else Design.DANGER)
		line.other.visible = not other.is_empty()
		line.other.text = "/  " + str(available)
		if row.kind == "neighbor" or not row.freight.is_empty() or available <= 0: continue
		if not other.get("active", false) or kind not in shipping: continue
		if Places.Freight.free_space(Places.Sites.village(_body, row.id), kind) < 1: continue
		# A partial batch and its return trip outrank unrelated empty bins.
		# Pre-existing metal at the mine must not hide the second return.
		if kind == "metal" and other.get("backhaul", 0) > 0:
			_suggested = kind
		elif needed > 0 or (_suggested.is_empty() and count == 0 and not furnace):
			_suggested = kind

func _connection(row: Dictionary) -> String:
	if not row.freight.is_empty():
		var job: Dictionary = row.freight
		var target: Dictionary = rows[0] if rows[0].id == job.target else rows[1]
		return (Text.text("SITE_FREIGHT_DETAIL") % [Text.text(job.status), job.amount, _resource(job.resource)]) + "  →  " + Places.title(target)
	if row.get("smelting", false): return Text.text("REGION_SMELTING")
	if row.get("smelter", false):
		# Held space en route is not usable ore in the smelter's store.
		var count: int = row.stock.get("ore", 0)
		var total := Places.Freight.Economy.Industry.INPUT_ORE
		if count >= total: return Text.text("REGION_ORE_READY")
		return Text.format_text("REGION_ORE_STOCK", {"count": count, "total": total})
	if rows.size() > 1 and rows[1].kind == "outpost": return Text.text("REGION_IDLE")
	return Text.text("REGION_FOUND")

func _relations(row: Dictionary) -> String:
	var data: Dictionary = row.contact
	if not data.met:
		return Text.text(NeighborText.STATUS_KEYS[data.status]) + "\n" + Text.format_text("REGION_SHELTER", {
			"food": data.received.food, "food_goal": data.required.food, "wood": data.received.wood,
			"wood_goal": data.required.wood, "percent": data.shelter_percent})
	var trade: Dictionary = data.trade
	var text: String = Text.format_text("REGION_EXCHANGES", {"count": trade.exchanges})
	if trade.active:
		var returning: bool = trade.leg != "outbound"
		var food: bool = (trade.leg == "inbound") != bool(trade.get("reverse", false))
		var kind: String = "food" if food else "wood"
		text += "\n" + _resource(kind).capitalize() + "  →  " + Places.title(rows[0] if returning else row)
	elif data.has("market") and not data.market.met:
		text += "\n" + Text.format_text("REGION_TRIPS", {"count": data.market.trips, "goal": data.market.required})
	return text
