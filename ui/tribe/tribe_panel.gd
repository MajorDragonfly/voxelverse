extends CanvasLayer
const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Focus = preload("res://core/progression/modern_focus.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const EconomyProgress = preload("res://core/progression/tribal_economy_progress.gd")
const Style = preload("res://ui/progression_style.gd")
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const ORDER_SYMBOLS := {
	"wood": "wood", "stone": "stone", "food": "food", "supply": "route",
	"tool": "tools", "hut": "house", "tent": "tribe", "garden": "leaf", "cultivate": "tools",
	"feed": "food", "wait": "pause", "resume": "play", "water": "water",
	"provision": "food", "drink": "water", "well": "water", "forester": "wood",
	"quarry": "stone", "fiberbed": "leaf", "fiber": "fiber", "milk": "milk",
	"ore": "ore", "mine": "ore", "smelter": "metal", "smelt": "metal", "wind_generator": "route",
	"pen": "house", "laying_site": "nest", "tend": "creature", "eggs": "egg",
}
const Economy = preload("res://world/tribe/village_economy.gd")
const Model = preload("res://world/tribe/tribe_state.gd")
const InventoryView = preload("res://world/tribe/village_inventory_view.gd")
const Neighbors = preload("res://ui/tribe/neighbor_panel.gd")
var _path_controls: VBoxContainer
var _plow_controls: VBoxContainer
var _neighbors: VBoxContainer
var _settlement_page: ScrollContainer
var _regional_action: Control
var _previous_scroll_height := 0.0

var controller: Node
var confirmation_open: bool = false
var entry: Button
var confirm: Button
var cancel: Button
var _shade: ColorRect
var _center: CenterContainer
var _dialog: PanelContainer
var _detail: Label
var _dialog_scroll: ScrollContainer
var _dialog_content: VBoxContainer
var _confirmation_problem: String = ""
var _confirmation_error: String = ""
var _supplies_row: HBoxContainer
var _supply_labels: Dictionary = {}
var _founding_supplies: Dictionary = {}
var _waiting_for_founding_ground: bool = false
var _founding_ground_was_ready: bool = false
var _message: Label
var _hud: PanelContainer
var _top_bar: PanelContainer
var _hud_content: VBoxContainer
var _stock: Label
var _stock_items: GridContainer
var _stock_header: HBoxContainer
var _stock_column: VBoxContainer
var _stock_labels: Dictionary = {}
var _speed_selector: OptionButton
var _speed_pause: Button
var _goal: Label
var _supply: Label
var _residents: HFlowContainer
var _resident_detail: PanelContainer
var _resident_name: Label
var _resident_activity: Label
var _resident_food_text: Label
var _resident_water_text: Label
var _resident_food: ProgressBar
var _resident_water: ProgressBar
var _resident_equipment: Label
var _buttons: Dictionary = {}
var _previous_mouse: int = Input.MOUSE_MODE_CAPTURED
var _owns_pause: bool = false
var _selection: Panel
var _drag_start := Vector2.ZERO
var _dragging: bool = false
var _scale_factor: float = 1.0
var _resident_ids: Array = []
var _feedback: VBoxContainer
var animal_panel_open: bool = false
var _jobs: OptionButton
var _job_assign: Button
var _job_resume: Button
var _trade_hint: Label
var _trade_step: Button
var _trade_order := ""
var _trade_pressed := ""
var _tabs: TabContainer
var _orders_page: VBoxContainer
var _build_page: VBoxContainer
var _work_page: VBoxContainer
var _workplaces: VBoxContainer
var _construction: VBoxContainer
var _resource_area: VBoxContainer
var _hud_scroll: ScrollContainer:
	get: return _scroll
var _orders_scroll: ScrollContainer:
	get: return _scroll
var _scroll: ScrollContainer
var _arranging_scroll_offset: bool = false
var _guidance_row: HBoxContainer
var _guidance_hint: Label
var _guidance_help: LinkButton
var _guidance_text: String = ""
var _camera_menu: MenuButton
var _quick: HFlowContainer
var _compact_title: Label
var _select_all: Button
var _collapse: Button
var _collapsed: bool = false
var _husbandry_page: VBoxContainer
var _pens: OptionButton
var _animals: OptionButton
var _animal_ids: Array[String] = []
var _care_status: Label
var _bind_animal: Button
var _release_animal: Button
var _change_site: Button
var _camp_plan: VBoxContainer
var _camp_beds: Label
var _camp_growth: Label
var _camp_breaks: HBoxContainer
var _camp_break_buttons := {}
var _waiting_breaks: HBoxContainer
var _waiting_buttons := {}
var _waiting_pressed := {}
var _break_pressed := {}
var _camp_switch: Button
var _camp_village := ""
var _camp_bed_goal := 0
var _show_supplies := false
var _camp_need: Button
var _waiting_id := ""
var _pressed_id := ""
var _camp_choices := {}
var _camp_kind := "hut"
var _camp_supply := "garden"
var _camp_pressed := ""
var _camp_step: Button
var _camp_provision: Button
var _camp_order := ""
var _housing_technology_status: Label
var _housing_material: Button
var _housing_offer := {}
var _housing_pressed := {}
var _housing_technology_acquire: Button
var _storage_technology_status: Label
var _storage_technology_acquire: Button
var _smelter_plan: VBoxContainer
var _metal_workshop: VBoxContainer
var _font_scale: float = -1.0

func _ready() -> void:
	add_to_group(&"hud_top_dock")
	add_to_group(&"hud_bottom_dock")
	layer = 40
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_refresh_language()
	get_node("/root/DisplaySettings").input_preferences.bindings_changed.connect(_refresh_camera_menu)
	# Tab-dependent headings affect the scroll layout. Update them with the tab,
	# before callers scroll to an action, instead of waiting for the next village tick.
	_tabs.tab_changed.connect(func(_index: int) -> void: refresh())
	get_viewport().size_changed.connect(_layout)
	_layout()
	refresh()

func _build() -> void:
	entry = _local_button("TRIBE_AGE_ENTRY")
	entry.name = "TribalAgeEntry"
	entry.autowrap_mode = TextServer.AUTOWRAP_OFF
	entry.custom_minimum_size.x = 226.0
	Layout.action(entry, 36, 15)
	entry.icon = Icons.icon("tribe", 20)
	add_child(entry)
	entry.pressed.connect(open_confirmation)
	_top_bar = PanelContainer.new()
	_top_bar.name = "TribeResourceBar"
	_top_bar.minimum_size_changed.connect(func() -> void: call_deferred("_layout"))
	Layout.dock(_top_bar, 11)
	add_child(_top_bar)
	var top_column := Style.column(_top_bar, 3)
	var top_header := HBoxContainer.new()
	top_header.add_theme_constant_override("separation", 6)
	top_column.add_child(top_header)
	_stock_column = top_column
	_stock_header = top_header
	_stock = Style.label("", 15, Layout.MINT)
	_stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_header.add_child(Plates.view("save", 24))
	top_header.add_child(_stock)
	_speed_pause = Style.button("")
	_speed_pause.name = "TribePause"
	Symbols.apply(_speed_pause, "pause", 17)
	Layout.action(_speed_pause, 29)
	_speed_pause.pressed.connect(toggle_game_pause)
	top_header.add_child(_speed_pause)
	_speed_selector = OptionButton.new()
	_speed_selector.name = "TribeSpeed"
	_speed_selector.theme = Design.theme()
	Layout.action(_speed_selector, 29, 14)
	for label: String in ["1×", "2×", "3×"]:
		_speed_selector.add_item(label)
	_speed_selector.item_selected.connect(func(index: int) -> void: controller.set_game_speed(float(index + 1)))
	top_header.add_child(_speed_selector)
	_stock_items = GridContainer.new()
	_stock_items.name = "TribeStockStrip"
	_stock_items.columns = 4
	_stock_items.add_theme_constant_override("h_separation", 12)
	_stock_items.add_theme_constant_override("v_separation", 2)
	top_column.add_child(_stock_items)
	for kind: String in Economy.Resources.IDS:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		item.add_child(Icons.view({"tool": "tools"}.get(kind, kind), 20, Layout.RESOURCE_COLORS.get(kind, Layout.MINT)))
		_stock_items.add_child(item)
		var amount := Style.label("", 14, Style.TEXT)
		amount.name = "Stock_" + kind
		amount.autowrap_mode = TextServer.AUTOWRAP_OFF
		amount.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		amount.mouse_filter = Control.MOUSE_FILTER_STOP
		item.add_child(amount)
		_stock_labels[kind] = amount
	_hud = PanelContainer.new()
	# The CanvasLayer has no parent Control theme. Compact controls retain
	# their own dimensions, dropdowns and fields inherit the Expedition skin.
	_hud.theme = Design.theme()
	_hud.theme.default_font_size = 14
	for control_type: String in ["VBoxContainer", "HBoxContainer", "GridContainer"]:
		for gap: String in ["separation", "h_separation", "v_separation"]:
			_hud.theme.set_constant(gap, control_type, 4)
	_hud.resized.connect(_place_hud)
	_hud.minimum_size_changed.connect(func() -> void: call_deferred("_layout"))
	Layout.dock(_hud, 11)
	add_child(_hud)
	var column := Style.column(_hud, 4)
	var header := HBoxContainer.new()
	column.add_child(header)
	var action_title := _local_label("TRIBE_ACTIONS_TITLE", 15, Layout.MINT)
	action_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_compact_title = action_title
	# A wrapped, ellipsized Label can report zero visible lines in a
	# fixed-height header. Keep one line and expose the full text on hover.
	_compact_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_compact_title.clip_text = true
	_compact_title.mouse_filter = Control.MOUSE_FILTER_PASS
	_compact_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_compact_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	header.add_child(Plates.view("tribe", 24))
	header.add_child(action_title)
	var all := _local_button("TRIBE_SELECT_ALL")
	_select_all = all
	all.name = "SelectAll"
	all.custom_minimum_size.x = 0
	all.autowrap_mode = TextServer.AUTOWRAP_OFF
	all.icon = Symbols.texture("workers", Layout.MINT, 18)
	all.pressed.connect(controller.select_all)
	header.add_child(all)
	_camera_menu = MenuButton.new()
	_camera_menu.name = "TribeCameraMenu"
	_camera_menu.text = Text.text("TRIBE_CAMERA_VIEW")
	_camera_menu.about_to_popup.connect(_refresh_camera_menu)
	_camera_menu.get_popup().id_pressed.connect(_camera_action)
	header.add_child(_camera_menu)
	_collapse = _local_button("TRIBE_COLLAPSE")
	header.add_child(_collapse)
	_collapse.pressed.connect(func() -> void:
		if not controller.placement.is_empty():
			controller.placement = ""
			controller.status = "Platzierung abgebrochen."
			_collapsed = false
		else:
			_collapsed = not _collapsed
		refresh())
	_quick = preload("res://ui/tribe/quick_orders.gd").new()
	_quick.controller = controller
	column.add_child(_quick)
	_guidance_row = HBoxContainer.new()
	_guidance_row.name = "TribalGuidance"
	column.add_child(_guidance_row)
	_guidance_hint = Style.label("", 14, Color("f6d590"))
	_guidance_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guidance_hint.mouse_filter = Control.MOUSE_FILTER_STOP
	_guidance_row.add_child(_guidance_hint)
	_guidance_help = LinkButton.new()
	_guidance_help.text = Text.text("GUIDE_TRIBAL_HELP")
	_guidance_help.pressed.connect(func() -> void:
		var flow: Node = get_node("/root/SessionFlow")
		if not flow.can_pause(): return
		if not flow.pause_open: flow.toggle_pause()
		flow._show_first_steps())
	_guidance_row.add_child(_guidance_help)
	_guidance_row.hide()
	_hud_content = VBoxContainer.new()
	_hud_content.add_theme_constant_override("separation", 7)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_scroll.add_child(_hud_content)
	_scroll.get_v_scroll_bar().value_changed.connect(_arrange_scroll_offset)
	_hud_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column = _hud_content
	var context_help := preload("res://ui/tutorial/tribal_guidance_card.gd").new()
	context_help.controller = controller
	column.add_child(context_help)
	_goal = Style.label("", 17)
	column.add_child(_goal)
	_supply = Style.label("", 16, Style.MUTED)
	_residents = HFlowContainer.new()
	column.add_child(_residents)
	_build_resident_detail(column)
	_tabs = TabContainer.new()
	_tabs.use_hidden_tabs_for_min_size = false
	column.add_child(_tabs)
	# Put gathering first. Specialist pages, residents and the local guide
	# remain in the same keyboard- and wheel-accessible scroll viewport.
	column.move_child(_tabs, 0)
	_tabs.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_tabs.get_tab_bar().add_theme_font_size_override("font_size", 14)
	_tabs.get_tab_bar().set_meta("tribe_base_font_size", 14)
	_tabs.add_theme_color_override("font_selected_color", Layout.MINT)
	_tabs.add_theme_color_override("font_unselected_color", Color("c4d6da"))
	for state: String in ["tab_selected", "tab_unselected", "tab_hovered"]:
		var finish := "jade" if state == "tab_selected" else "ink"
		_tabs.add_theme_stylebox_override(state, Trim.frame(finish, 5, "hover" if state == "tab_hovered" else "normal"))
	_orders_page = VBoxContainer.new()
	_orders_page.name = "Aufträge"
	_tabs.add_child(_orders_page)
	_construction = preload("res://ui/tribe/construction_panel.gd").new()
	_construction.controller = controller
	_build_page = VBoxContainer.new()
	_build_page.name = "Bauen"
	_build_camp_plan()
	_build_page.add_child(_construction)
	_housing_technology_status = Style.label("", 15, Style.MUTED)
	_housing_technology_status.name = "MedievalHousingStatus"
	_housing_technology_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_page.add_child(_housing_technology_status)
	_housing_material = Style.button("")
	_housing_material.name = "HousingMaterial"
	_housing_material.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_housing_material.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_housing_material.hide()
	_housing_material.button_down.connect(func() -> void: _housing_pressed = _housing_offer)
	_housing_material.pressed.connect(_request_housing_material)
	_build_page.add_child(_housing_material)
	var housing_actions := HFlowContainer.new()
	_build_page.add_child(housing_actions)
	_housing_technology_acquire = Style.button("")
	_housing_technology_acquire.name = "AcquireMedievalHousing"
	_housing_technology_acquire.pressed.connect(controller.acquire_medieval_housing)
	Symbols.apply(_housing_technology_acquire, "house", 18)
	housing_actions.add_child(_housing_technology_acquire)
	_storage_technology_status = Style.label("", 15, Style.MUTED)
	_storage_technology_status.name = "MedievalStorageStatus"
	_storage_technology_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_page.add_child(_storage_technology_status)
	_storage_technology_acquire = Style.button("")
	_storage_technology_acquire.name = "AcquireMedievalStorage"
	_storage_technology_acquire.pressed.connect(controller.acquire_medieval_storage)
	Symbols.apply(_storage_technology_acquire, "storage", 18)
	_build_page.add_child(_storage_technology_acquire)
	_smelter_plan = preload("res://ui/tribe/smelter_plan.gd").new()
	_smelter_plan.name = "SmelterPlan"
	_smelter_plan.controller = controller
	_smelter_plan.present_order = _show_plan_step
	_build_page.add_child(_smelter_plan)
	_metal_workshop = preload("res://ui/tribe/metal_workshop.gd").new()
	_metal_workshop.name = "MetalWorkshop"
	_metal_workshop.controller = controller
	_metal_workshop.show_job.connect(func() -> void: _scroll_to_detail(_resident_detail.craft_control))
	_build_page.add_child(_metal_workshop)
	_work_page = VBoxContainer.new()
	_work_page.name = "Arbeitsgebiete & Berufe"
	_tabs.add_child(_work_page)
	_resource_area = preload("res://ui/tribe/resource_area_panel.gd").new()
	_resource_area.controller = controller
	_work_page.add_child(_resource_area)
	_work_page.add_child(_supply)
	_neighbors = Neighbors.new()
	_neighbors.controller = controller
	_neighbors.name = "Nachbarn"
	var orders := HFlowContainer.new()
	orders.add_theme_constant_override("h_separation", 6)
	orders.add_theme_constant_override("v_separation", 6)
	_orders_page.add_child(orders)
	_waiting_breaks = HBoxContainer.new()
	_waiting_breaks.hide()
	_orders_page.add_child(_waiting_breaks)
	for kind: String in ["drink", "feed"]:
		var button := Style.button("")
		button.name = "WaitingBreak_" + kind
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		Symbols.apply(button, ORDER_SYMBOLS[kind], 18)
		button.button_down.connect(func() -> void: _waiting_pressed[kind] = button.get_meta("residents", []).duplicate())
		button.pressed.connect(_request_waiting_break.bind(kind))
		_waiting_breaks.add_child(button)
		_waiting_buttons[kind] = button
	var builds := HFlowContainer.new()
	_build_page.add_child(builds)
	var care := HFlowContainer.new()
	_work_page.add_child(care)
	var titles: Array = ["wood", "stone", "food", "water", "supply", "tool", "hut", "tent", "garden", "cultivate", "feed", "wait", "resume", "provision", "drink"]
	for order: String in titles:
		var button := Style.button(Presentation.order_title(order))
		Symbols.apply(button, ORDER_SYMBOLS[order], 18)
		if Icons.GLYPHS.has(order): button.icon = Icons.icon(order, 18)
		button.name = "Order_" + order
		if order in ["tool", "hut", "tent", "garden"]:
			builds.add_child(button)
		elif order in ["supply", "feed", "drink", "cultivate"]:
			care.add_child(button)
		else:
			orders.add_child(button)
		button.pressed.connect(func() -> void: controller.request_panel_order(order))
		_buttons[order] = button
	_buttons["supply"].tooltip_text = Text.text("TRIBE_SUPPLY_HINT")
	for kind: String in Housing.KINDS:
		_buttons[kind].tooltip_text = Text.text("TRIBE_HOUSING_HINT")
	_buttons["garden"].tooltip_text = Text.text("TRIBE_GARDEN_HINT")
	_buttons["cultivate"].tooltip_text = Text.text("FIELD_HINT")
	var workplaces := HFlowContainer.new()
	_work_page.add_child(workplaces)
	var station_titles: Array = ["well", "forester", "quarry", "fiberbed", "mine", "smelter", "wind_generator", "fiber", "milk", "ore", "smelt"]
	for order: String in station_titles:
		var button := Style.button(Presentation.order_title(order))
		Symbols.apply(button, ORDER_SYMBOLS[order], 18)
		var motif: String = order if Icons.GLYPHS.has(order) else ORDER_SYMBOLS[order]
		if Icons.GLYPHS.has(motif): button.icon = Icons.icon(motif, 18)
		button.name = "Order_" + order
		button.tooltip_text = Text.text("TRIBE_STATION_HINT") if order in Economy.BUILDINGS else Text.text("TRIBE_TRANSPORT_HINT")
		workplaces.add_child(button)
		button.pressed.connect(func() -> void: controller.issue_order(order))
		_buttons[order] = button
	var professions := HFlowContainer.new()
	_work_page.add_child(professions)
	var profession_label := _local_label("TRIBE_PROFESSION_LABEL", 16)
	profession_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	profession_label.custom_minimum_size.x = 200
	professions.add_child(profession_label)
	_jobs = OptionButton.new()
	_jobs.name = "TribeProfession"
	_jobs.fit_to_longest_item = false
	_jobs.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_jobs.custom_minimum_size.x = 200
	for profession: String in Economy.JOBS:
		_jobs.add_item(Presentation.job_title(profession))
	professions.add_child(_jobs)
	_job_assign = _local_button("TRIBE_ASSIGN_PROFESSION")
	professions.add_child(_job_assign)
	_job_assign.pressed.connect(func() -> void: controller.assign_profession(Economy.JOBS.keys()[_jobs.selected]))
	_job_resume = _local_button("TRIBE_RESUME_PROFESSION")
	professions.add_child(_job_resume)
	_job_resume.pressed.connect(func() -> void: controller.issue_order("profession"))
	_trade_hint = Style.label("", 15, Style.MUTED)
	_trade_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_work_page.add_child(_trade_hint)
	_trade_step = Style.button("")
	_trade_step.name = "TradeWorkplace"
	_trade_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trade_step.hide()
	_trade_step.button_down.connect(func() -> void: _trade_pressed = _trade_order)
	_trade_step.pressed.connect(_request_trade_step)
	_work_page.add_child(_trade_step)
	_jobs.item_selected.connect(func(_index: int) -> void:
		_refresh_trade(controller.village())
		_scroll_to_detail(_trade_step if _trade_step.visible else _trade_hint)
	)
	_workplaces = preload("res://ui/tribe/workplace_panel.gd").new()
	_workplaces.controller = controller
	# A completed station creates a new row even when the display scale did not change.
	_workplaces.child_entered_tree.connect(func(_row: Node) -> void: _font_scale = -1.0)
	_work_page.add_child(_workplaces)
	_build_husbandry()
	_tabs.add_child(_neighbors)
	_tabs.add_child(_build_page)
	_feedback = preload("res://ui/frontend/group_feedback.gd").new()
	_feedback.controller = controller
	_hud.get_child(0).add_child(_feedback)
	_message = _feedback.result
	_residents.tooltip_text = Text.text("TRIBE_CONTROLS")
	_compact_controls(_hud)
	for kind: String in Layout.RESOURCE_COLORS:
		var action: Button = _buttons[kind]
		action.icon = Icons.icon(ORDER_SYMBOLS[kind], 48, Layout.RESOURCE_COLORS[kind])
		action.add_theme_constant_override("icon_max_width", 24)
		action.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		action.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		action.custom_minimum_size.y = 56
		action.add_theme_constant_override("v_separation", 1)
	_shade = ColorRect.new()
	_shade.color = Color("101f32")
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)
	var scene := preload("res://ui/tribe/founding_scene.gd").new()
	_shade.add_child(scene)
	scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.add_child(_center)
	_dialog = PanelContainer.new()
	_dialog.minimum_size_changed.connect(func() -> void: call_deferred("_layout"))
	_dialog.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dialog.add_theme_stylebox_override("panel", Trim.frame("leather", 28))
	_center.add_child(_dialog)
	var content := Style.column(_dialog, 12)
	var title := _local_label("TRIBE_AGE_TITLE", 28, Color("ffcb76"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)
	_dialog_scroll = ScrollContainer.new()
	_dialog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(_dialog_scroll)
	_dialog_content = Style.column(_dialog_scroll, 10)
	_supplies_row = HBoxContainer.new()
	_supplies_row.add_theme_constant_override("separation", 10)
	_supplies_row.hide()
	_dialog_content.add_child(_supplies_row)
	var source := _local_label("TRIBE_AGE_FROM_NEST", 18, Layout.MINT)
	source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.size_flags_stretch_ratio = 1.28
	_supplies_row.add_child(source)
	for kind: String in ["food", "water"]:
		_supplies_row.add_child(Icons.view(kind, 22, Layout.RESOURCE_COLORS[kind]))
		var amount := Style.label("", 18)
		amount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_supplies_row.add_child(amount)
		_supply_labels[kind] = amount
	_detail = Style.label("", 18, Color("dce9e9"))
	_dialog_content.add_child(_detail)
	confirm = _local_button("TRIBE_AGE_CONFIRM")
	confirm.name = "ConfirmTribalAge"
	confirm.icon = Plates.icon("tribe")
	confirm.expand_icon = true
	confirm.add_theme_constant_override("icon_max_width", 32)
	Trim.button(confirm, "sun", 12, 10)
	content.add_child(confirm)
	confirm.pressed.connect(_confirm)
	cancel = _local_button("TRIBE_AGE_CANCEL")
	cancel.name = "CancelTribalAge"
	Trim.button(cancel, "pine", 12, 10)
	content.add_child(cancel)
	cancel.pressed.connect(cancel_confirmation)
	_selection = Panel.new()
	_selection.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A translucent drag selection must leave the units underneath visible.
	var marquee := Design.box(Color(Design.SOCIAL, 0.12), Design.SOCIAL, 0)
	_selection.add_theme_stylebox_override("panel", marquee)
	add_child(_selection)
	_selection.hide()
	_shade.hide()
	_hud.hide()

func _layout() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var font_scale: float = clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)
	if font_scale != _font_scale:
		_font_scale = font_scale
		_apply_hud_fonts(_top_bar, font_scale)
		_apply_hud_fonts(_hud, font_scale)
		_apply_hud_fonts(_dialog, font_scale)
		_apply_hud_fonts(entry, font_scale)
		if is_instance_valid(_settlement_page):
			var focus := get_viewport().gui_get_focus_owner()
			if focus != null and _settlement_page.is_ancestor_of(focus):
				_scroll_to_detail(focus)
			elif is_instance_valid(_regional_action) and _regional_action.is_visible_in_tree() and _scroll.get_global_rect().intersects(_regional_action.get_global_rect()):
				_scroll_to_detail(_regional_action)
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	_scale_factor = viewport_size.x / maxf(float(get_window().size.x), 1.0)
	transform = Transform2D(0.0, Vector2.ONE * _scale_factor, 0.0, Vector2.ZERO)
	viewport_size /= _scale_factor
	var minimap := get_tree().get_first_node_in_group(&"minimap_hud")
	var reserve: float = minimap.reserved_width() if minimap != null else 0.0
	var hud_width: float = minf(660.0, maxf(viewport_size.x - 36 - reserve, 280.0))
	# Reserve a whole line for the action heading or resident name. Decide from
	# the available width, independent of the current translation's minimum size.
	var short_selection := hud_width < 390.0 * font_scale
	_select_all.text = Text.text("TRIBE_SELECT_ALL_SHORT" if short_selection else "TRIBE_SELECT_ALL")
	_select_all.tooltip_text = ("0   " if _quick.visible else "") + Text.text("TRIBE_SELECT_ALL") if short_selection or _quick.visible else ""
	# Resident captions must wrap against this layout's responsive width.
	# Using the previous HUD width in refresh() changes their row height on
	# the next village tick, moving an action after it was scrolled into view.
	var columns: int = 1 if hud_width < 460 else 2
	var resident_width: float = maxf(180.0, (hud_width - 56.0) / columns)
	for button: Button in _residents.get_children():
		button.custom_minimum_size.x = resident_width
	_stock_items.columns = 5 if viewport_size.x >= 1400 else 4 if viewport_size.x >= 700 else 2
	var bar_width := minf(minf(760.0, maxf(280.0, viewport_size.x * 0.56)), viewport_size.x - 36.0)
	var title_width := _stock.get_theme_font("font").get_string_size(_stock.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _stock.get_theme_font_size("font_size")).x
	var inline_width := title_width + _stock_items.get_combined_minimum_size().x + _speed_pause.get_combined_minimum_size().x + _speed_selector.get_combined_minimum_size().x + 32
	var inline_stock := font_scale <= 1.0 and bar_width >= maxf(610, inline_width)
	var stock_parent: Node = _stock_header if inline_stock else _stock_column
	if _stock_items.get_parent() != stock_parent:
		_stock_items.reparent(stock_parent)
		if inline_stock: _stock_header.move_child(_stock_items, 1)
	_stock_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stock.autowrap_mode = TextServer.AUTOWRAP_OFF if inline_stock else TextServer.AUTOWRAP_WORD_SMART
	_stock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if inline_stock else Control.SIZE_EXPAND_FILL
	# Large text in a short window needs the selection/result to scroll with the
	# orders. Keep the same Controls; placement feedback stays outside the scroll.
	var compact_feedback: bool = _hud_content.visible and float(get_node("/root/DisplaySettings").ui_scale) > 1.0 and (viewport_size.x < 1100 or viewport_size.y < 750)
	var feedback_parent: Node = _hud_content if compact_feedback else _hud.get_child(0)
	if _feedback.get_parent() != feedback_parent:
		_feedback.reparent(feedback_parent)
	# At large text sizes, grow the phase action to the left. Its icon,
	# translated title and ellipsis must fit in the same row.
	entry.size = entry.get_combined_minimum_size().ceil()
	entry.position = Vector2(viewport_size.x - Layout.MARGIN - entry.size.x, Layout.MARGIN)
	_top_bar.position = Vector2(18, 18)
	_top_bar.size = Vector2(bar_width, 0)
	_scroll.visible = _hud_content.visible
	var fixed_height: float = _hud.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
	var available_height: float = maxf(0.0, viewport_size.y - 36.0 - fixed_height)
	var scroll_budget := viewport_size.y * 0.36
	if _tabs.get_current_tab_control() == _orders_page and not _waiting_breaks.visible and font_scale <= 1.0 and hud_width >= 650.0:
		scroll_budget = _tabs.get_tab_bar().get_combined_minimum_size().y + _buttons.wood.get_combined_minimum_size().y + 3.0
	# Scroll offsets are integer pixels. A fractional viewport height can leave
	# the last button clipped at enlarged canvas scales after ensure_control_visible.
	_scroll.custom_minimum_size.y = ceilf(minf(_hud_content.get_combined_minimum_size().y, minf(scroll_budget, available_height))) if _hud_content.visible else 0.0
	_hud.size = Vector2(hud_width, 0)
	_place_hud()
	_shade.size = viewport_size
	_dialog.custom_minimum_size.x = minf(viewport_size.x - 48, 670)
	var dialog_fixed: float = _dialog.get_combined_minimum_size().y - _dialog_scroll.get_combined_minimum_size().y
	_dialog_scroll.custom_minimum_size.y = minf(_dialog_content.get_combined_minimum_size().y, maxf(0.0, viewport_size.y - 48.0 - dialog_fixed))
	_dialog.size = Vector2(_dialog.custom_minimum_size.x, 0)

func _arrange_scroll_offset(_value: float) -> void:
	if _arranging_scroll_offset or not is_instance_valid(_scroll): return
	# ScrollContainer normally queues child movement. Arrange that movement in
	# the same frame so another focus/ensure-visible request measures the new
	# painted rect instead of applying its old displacement a second time.
	_arranging_scroll_offset = true
	_scroll.notification(Container.NOTIFICATION_SORT_CHILDREN)
	_arranging_scroll_offset = false

func hud_top_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for control: Control in [entry, _top_bar]:
		if is_instance_valid(control) and control.is_visible_in_tree():
			rects.append(Layout.physical_rect(control))
	return rects

func hud_bottom_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if is_instance_valid(_hud) and _hud.is_visible_in_tree():
		rects.append(Layout.physical_rect(_hud))
	return rects

func _place_hud() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	_hud.position = Vector2(18, get_viewport().get_visible_rect().size.y / _scale_factor - _hud.size.y - 18)

func _build_camp_plan() -> void:
	_camp_plan = VBoxContainer.new()
	_camp_plan.name = "CampPlan"
	_build_page.add_child(_camp_plan)
	var heading := HBoxContainer.new()
	_camp_plan.add_child(heading)
	_camp_beds = Style.label("", 16, Layout.MINT)
	_camp_beds.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camp_beds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_child(_camp_beds)
	_camp_switch = Style.button("")
	_camp_switch.name = "CampSwitch"
	_camp_switch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_camp_switch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_camp_switch.size_flags_stretch_ratio = 0.75
	_camp_switch.pressed.connect(_switch_camp_plan)
	heading.add_child(_camp_switch)
	_camp_growth = Style.label("", 16)
	_camp_growth.name = "CampGrowth"
	_camp_growth.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_camp_plan.add_child(_camp_growth)
	_camp_breaks = HBoxContainer.new()
	_camp_breaks.hide()
	_camp_plan.add_child(_camp_breaks)
	for kind: String in ["feed", "drink"]:
		var pause_button := Style.button("")
		pause_button.name = "CampBreak_" + kind
		pause_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pause_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Symbols.apply(pause_button, ORDER_SYMBOLS[kind], 18)
		pause_button.button_down.connect(func() -> void: _break_pressed[kind] = pause_button.get_meta("residents", []).duplicate())
		pause_button.pressed.connect(_request_camp_break.bind(kind))
		_camp_breaks.add_child(pause_button)
		_camp_break_buttons[kind] = pause_button
	var choices := HBoxContainer.new()
	_camp_plan.add_child(choices)
	var group := ButtonGroup.new()
	for kind: String in ["tent", "hut", "garden", "well"]:
		var button := Style.button("")
		button.name = "Choose_" + kind
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		Symbols.apply(button, ORDER_SYMBOLS[kind], 18)
		button.pressed.connect(func() -> void:
			if kind in Housing.KINDS: _camp_kind = kind
			else: _camp_supply = kind
			_refresh_camp_plan(controller.village())
		)
		choices.add_child(button)
		_camp_choices[kind] = button
	_camp_step = Style.button("")
	_camp_step.name = "CampOrder"
	_camp_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_camp_step.button_down.connect(func() -> void: _camp_pressed = _camp_order)
	_camp_step.pressed.connect(_request_camp_step)
	_camp_plan.add_child(_camp_step)
	_camp_provision = Style.button("")
	_camp_provision.name = "CampProvision"
	_camp_provision.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Symbols.apply(_camp_provision, ORDER_SYMBOLS.provision, 18)
	_camp_provision.pressed.connect(func() -> void:
		_refresh_camp_plan(controller.village())
		if _camp_provision.is_visible_in_tree() and not _camp_provision.disabled:
			controller.request_panel_order("provision")
	)
	_camp_plan.add_child(_camp_provision)
	_camp_need = Style.button("")
	_camp_need.name = "CampSelectHungry"
	_camp_need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_camp_need.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_camp_need.hide()
	_camp_need.button_down.connect(func() -> void: _pressed_id = _waiting_id)
	_camp_need.pressed.connect(_select_waiting)
	_camp_plan.add_child(_camp_need)

func _switch_camp_plan() -> void:
	var data: Dictionary = controller.village()
	_refresh_camp_plan(data)
	if not _camp_switch.is_visible_in_tree() or _camp_switch.disabled: return
	_show_supplies = not _show_supplies
	if _show_supplies:
		_camp_supply = "garden" if data.economy.stations.has("well") else "well"
	_refresh_camp_plan(data)
	_scroll_to_detail(_camp_switch)

func _select_waiting() -> void:
	var shown := _pressed_id
	_pressed_id = ""
	_refresh_camp_plan(controller.village())
	if shown != _waiting_id or not _camp_need.is_visible_in_tree() or _camp_need.disabled: return
	controller.select_member(shown)
	_camp_provision.grab_focus()

func _request_waiting_break(kind: String) -> void:
	var button: Button = _waiting_buttons[kind]
	var shown: Array = _waiting_pressed.get(kind, [])
	_waiting_pressed.erase(kind)
	if shown.is_empty() or not button.is_visible_in_tree() or button.disabled: return
	controller.request_waiting_break(kind, shown)
	_refresh_waiting_breaks(controller.village())

func _refresh_waiting_breaks(data: Dictionary) -> void:
	if _tabs.get_current_tab_control() != _orders_page: return
	var groups: Dictionary = controller.waiting_breaks()
	_waiting_breaks.visible = not groups.feed.is_empty() or not groups.drink.is_empty()
	for kind: String in _waiting_buttons:
		var button: Button = _waiting_buttons[kind]
		var ids: Array = groups[kind]
		button.set_meta("residents", ids)
		button.visible = not ids.is_empty()
		if not button.visible: continue
		var names: PackedStringArray = []
		for member: Dictionary in data.members:
			if member.id in ids:
				names.append(Presentation.resident_title(member, controller.actors.get(member.id) == controller.player))
		button.disabled = controller.gathering_pending or get_tree().paused
		button.text = Text.format_text("CAMP_IDLE_FEED" if kind == "feed" else "CAMP_IDLE_DRINK", {"count": ids.size()})
		button.tooltip_text = ", ".join(names) + "\n" + Text.text("CAMP_IDLE_HINT")

func _request_camp_break(kind: String) -> void:
	var button: Button = _camp_break_buttons[kind]
	var shown: Array = _break_pressed.get(kind, [])
	_break_pressed.erase(kind)
	if shown.is_empty() or not button.is_visible_in_tree() or button.disabled: return
	controller.request_camp_break(kind, shown)
	_refresh_camp_plan(controller.village())

func _refresh_camp_breaks(data: Dictionary, supply: Dictionary) -> void:
	var groups: Dictionary = supply.care
	_camp_breaks.visible = _camp_provision.visible and not groups.is_empty()
	if not _camp_breaks.visible: return
	for kind: String in _camp_break_buttons:
		var button: Button = _camp_break_buttons[kind]
		var taken := int(supply.fed if kind == "feed" else supply.drunk)
		button.visible = taken < int(supply.count)
		var ids: Array = groups[kind]
		button.set_meta("residents", ids)
		button.disabled = ids.is_empty() or controller.gathering_pending or get_tree().paused
		var names: PackedStringArray = []
		for member: Dictionary in data.members:
			if member.id in ids:
				names.append(Presentation.resident_title(member, controller.actors.get(member.id) == controller.player))
		if ids.is_empty():
			button.text = Text.text("CAMP_MEAL_WAIT" if kind == "feed" else "CAMP_DRINK_WAIT")
			button.tooltip_text = Text.text("CAMP_BREAK_WAIT")
		else:
			button.text = Text.format_text("CAMP_MEAL_BREAK" if kind == "feed" else "CAMP_DRINK_BREAK", {"count": ids.size()})
			button.tooltip_text = ", ".join(names) + "\n" + Text.text("CAMP_BREAK_HINT")

func _refresh_waiting(data: Dictionary) -> void:
	# A wait order never sends anyone away. Let the player choose whom to
	# put on provisions, including residents who joined after the last order.
	_waiting_id = ""
	var waiting: Dictionary = {}
	var key := "CAMP_WAITING"
	if _camp_provision.visible:
		for member: Dictionary in data.members:
			if member.order != "wait" or member.cargo != "" or member.stage != "outbound": continue
			if minf(member.hydration, member.hunger) < Economy.CARE_THRESHOLD:
				key = "CAMP_NEED_WATER" if member.hydration < Economy.CARE_THRESHOLD else "CAMP_NEED_FOOD"
				waiting = member
				break
			if waiting.is_empty() and str(member.id).begins_with("resident_") and member.profession == "none" and member.paused_order == "":
				waiting = member
	_camp_need.visible = not waiting.is_empty()
	if waiting.is_empty(): return
	_waiting_id = waiting.id
	var who := Presentation.resident_title(waiting, controller.actors.get(waiting.id) == controller.player)
	var chosen: bool = controller.selected.size() == 1 and _waiting_id in controller.selected
	var label := Text.format_text(key, {"name": who})
	if not chosen: label += "  ·  " + Text.text("CAMP_PICK_RESIDENT")
	_camp_need.text = label
	_camp_need.disabled = chosen or controller.gathering_pending or get_tree().paused
	var icon := "water" if key == "CAMP_NEED_WATER" else "food" if key == "CAMP_NEED_FOOD" else "workers"
	if _camp_need.get_meta("need", "") != icon:
		_camp_need.set_meta("need", icon)
		Symbols.apply(_camp_need, icon, 18)

func _request_camp_step() -> void:
	var shown := _camp_order if _camp_pressed.is_empty() else _camp_pressed
	_camp_pressed = ""
	_refresh_camp_plan(controller.village())
	# A delivery can land between mouse-down and release.
	if _camp_plan.is_visible_in_tree() and not _camp_step.disabled and shown == _camp_order:
		_request_plan_order(shown)

func _request_plan_order(order: String) -> void:
	if order == "retry_search":
		controller.resource_areas.retry_source_search()
	else:
		controller.request_panel_order(order)

func _request_trade_step() -> void:
	var shown := _trade_order if _trade_pressed.is_empty() else _trade_pressed
	_trade_pressed = ""
	_refresh_trade(controller.village())
	if _trade_step.is_visible_in_tree() and not _trade_step.disabled and shown == _trade_order:
		_request_plan_order(shown)

func _trade_site(data: Dictionary, job: String) -> String:
	if job == "provider":
		if not data.economy.stations.has("well"): return "well"
		return "garden" if int(data.garden) == 0 else ""
	return str(Economy.STATIONS.find_key(Economy.JOB_ORDER[job]))

func _refresh_trade(data: Dictionary) -> void:
	_job_assign.disabled = controller.gathering_pending or controller.selected.is_empty() or get_tree().paused
	_job_resume.disabled = _job_assign.disabled
	var job: String = Economy.JOBS.keys()[_jobs.selected] if _jobs.selected >= 0 else ""
	var progress: Dictionary = {}
	if int(get_node("/root/GameState").current_phase) == 1 and EconomyProgress.JOBS.has(job):
		progress = get_node("/root/ProgressionService").get_tribal_economy_progress().professions
	if progress.is_empty():
		_trade_order = ""
		_trade_step.hide()
		_trade_hint.text = Text.text("TRIBE_PROFESSION_HINT")
		return
	var summary := Text.format_text("TRADE_DELIVERIES", {"trade": Presentation.job_title(job),
		"units": progress.deliveries[job], "count": mini(2, int(progress.completed))})
	var site := _trade_site(data, job)
	var step := Housing.camp_order(data, site, Model.order_costs(data)) if not site.is_empty() else {}
	_trade_step.visible = not step.is_empty()
	_trade_order = _show_plan_step(_trade_step, data, step) if _trade_step.visible else ""
	_trade_hint.text = summary + "\n" + _trade_advice(data, job, progress)

func _trade_advice(data: Dictionary, job: String, progress: Dictionary) -> String:
	if progress.met: return Text.text("TRADE_DONE")
	if int(progress.completed) >= 2: return Text.text("TRADE_SECOND_WORKER")
	if int(progress.deliveries[job]) >= 3: return Text.text("TRADE_NEXT")
	var site := _trade_site(data, job)
	if not site.is_empty() and not data.economy.stations.has(site):
		return Text.format_text("TRADE_SITE", {"site": Presentation.order_title(site)})
	var assigned := false
	var worker: Dictionary = {}
	for member: Dictionary in data.members:
		if member.profession != job: continue
		assigned = true
		if member.get("resource_area_id", "") != "" or member.get("resource_source_id", "") != "": continue
		if member.order != Economy.JOB_ORDER[job] and not (member.order in EconomyProgress.JOBS[job] and member.get("workplace_id", "") != ""): continue
		worker = member
		if not member.blocked: break
	if worker.is_empty(): return Text.text("TRADE_RESUME" if assigned else "TRADE_RENEWABLE")
	if worker.blocked: return Text.text("TRADE_ROUTE")
	# gather_kind can set a provider's next leg. A hint must never dispatch it.
	var resource := Economy.gather_kind(data, worker.duplicate())
	if resource.is_empty():
		for kind: String in EconomyProgress.JOBS[job]:
			if not Economy.at_target(data, worker, kind): return Text.text("TRADE_WAIT")
	if resource.is_empty() or Economy.at_target(data, worker, resource):
		return Text.text("TRADE_RETURN" if worker.cargo != "" else "TRADE_STOCK")
	if resource == "food":
		if int(data.grown) == 0:
			var left := Economy.first_harvest_left(data)
			if left > 0: return Text.format_text("CAMP_FIRST_HARVEST", {"count": left})
			return Text.format_text("TRIBE_GARDEN_NEXT", {"seconds": ceili((Model.GROW_SECONDS - float(data.growth)) / Model.Field.growth_rate(data))})
	elif int(data.economy.produced[resource]) == 0:
		return _first_workplace_yield(data, resource)
	return Text.text("TRADE_WORKING")

func _first_workplace_yield(data: Dictionary, resource: String) -> String:
	# A second site has its own clock but both contribute to the same receipt.
	var remaining := int(data.deposits[resource].remaining)
	var clock := float(data.economy.clocks[resource]) if remaining < Economy.CAPACITY else -1.0
	var second := str(Economy.STATIONS.find_key(resource)) + ":2"
	var extra: Dictionary = data.economy.stations.get(second, {})
	if not extra.is_empty() and int(extra.remaining) < Economy.CAPACITY:
		clock = maxf(clock, float(extra.clock))
	if clock < 0:
		return Text.format_text("TRADE_CLEAR", {"count": remaining - Economy.CAPACITY + 1, "resource": Presentation.resource_title(resource)})
	var seconds := ceili(float(Economy.INTERVALS[resource]) - clock)
	return Text.format_text("TRADE_YIELD", {"seconds": seconds})

func _growth_hint(data: Dictionary) -> String:
	var reason: String = controller.growth_blocker(data)
	if not reason.is_empty(): return Presentation.legacy_status(reason)
	return Text.format_text("TRIBE_GROWTH_READY", {"seconds": ceili(Housing.GROW_SECONDS - float(data.housing.clock))})

func _refresh_camp_plan(data: Dictionary) -> void:
	_camp_plan.visible = controller.camp_plan_available(data)
	if not _camp_plan.visible or _tabs.get_current_tab_control() != _build_page: return
	var outpost: bool = data.id != controller.Settlements.origin_id(controller.body())
	var progression := get_node("/root/ProgressionService")
	var beds := Housing.beds(data)
	var early := beds < Housing.CAMP_BEDS
	var goal := Housing.CAMP_BEDS if early else Housing.MAX_RESIDENTS
	# At four beds, offer supplies once. Returning to shelters remains a
	# player choice until there is room for the entire tribe.
	if _camp_village != data.id or _camp_bed_goal != goal:
		_camp_village = data.id
		_camp_bed_goal = goal
		_show_supplies = outpost or not early
		if outpost: _camp_supply = "well" if int(data.garden) > 0 else "garden"
	_camp_growth.visible = outpost or not early
	if outpost:
		var supplied: bool = progression.has_tribal_milestone("sustained_supply", data.id)
		_camp_growth.text = Text.text("SETTLEMENT_OUTPOST") + "  ·  " + Text.text("EPOCH_NODE_SUPPLY") + (" ✓" if supplied else " …")
		if int(get_node("/root/GameState").current_phase) >= 2:
			var housed: bool = Economy.MedievalTechnology.unlocked(data)
			_camp_growth.text += "  ·  " + Text.text("MEDTECH_HOUSING") + (" ✓" if housed else " …")
	elif _camp_growth.visible:
		_camp_growth.text = _growth_hint(data)
	_camp_switch.visible = beds < Housing.MAX_RESIDENTS
	var building := _camp_switch.visible and not _show_supplies
	if _camp_switch.visible:
		_camp_switch.disabled = get_tree().paused or controller.gathering_pending
		_camp_switch.text = Text.text("CAMP_TO_SUPPLIES" if building else "CAMP_TO_SHELTERS")
		var icon := "water" if building else "house"
		if _camp_switch.get_meta("plan", "") != icon:
			_camp_switch.set_meta("plan", icon)
			Symbols.apply(_camp_switch, icon, 18)
	_camp_provision.visible = not building and int(data.garden) > 0 and data.economy.stations.has("well")
	_camp_provision.disabled = controller.gathering_pending or controller.selected.is_empty() or get_tree().paused
	_camp_provision.text = Presentation.order_title("provision")
	_camp_provision.tooltip_text = Text.text("EPOCH_HELP_SUPPLY")
	_refresh_waiting(data)
	var choice := _camp_kind if building else _camp_supply
	var step := Housing.camp_order(data, choice, Model.order_costs(data))
	var captions := {"tent": Text.text("CAMP_TENT"), "hut": Text.text("CAMP_HUT")}
	if building:
		_camp_breaks.hide()
		_camp_beds.text = Text.format_text("CAMP_BEDS", {"count": beds, "goal": goal})
	else:
		var supply: Dictionary = progression.get_active_settlement_supply()
		_refresh_camp_breaks(data, supply)
		if _camp_provision.visible:
			_camp_beds.text = Text.format_text("CAMP_SUPPLY", {"time": floori(supply.seconds), "fed": supply.fed, "drunk": supply.drunk, "count": supply.count})
		else:
			_camp_beds.text = Text.format_text("CAMP_STOCK", supply)
		if _camp_provision.visible and int(data.grown) == 0:
			var left := Economy.first_harvest_left(data)
			if left > 0:
				_camp_beds.text = Text.format_text("CAMP_FIRST_HARVEST", {"count": left})
			else:
				_camp_beds.text = Text.format_text("TRIBE_GARDEN_NEXT", {"seconds": ceili((Model.GROW_SECONDS - float(data.growth)) / Model.Field.growth_rate(data))})
		captions = {
			"garden": Text.text("CAMP_GARDEN") if int(data.garden) == 0 else Text.format_text("CAMP_FOOD", supply),
			"well": Text.text("TRIBE_PROJECT_WELL") if not data.economy.stations.has("well") else Text.format_text("CAMP_WATER", supply)
		}
	for kind: String in _camp_choices:
		var button: Button = _camp_choices[kind]
		button.visible = captions.has(kind)
		if not button.visible: continue
		button.text = captions[kind]
		button.tooltip_text = Text.text("EPOCH_HELP_SUPPLY") if not building else Presentation.order_title(kind)
		button.set_pressed_no_signal(kind == choice)
		button.disabled = get_tree().paused
	_camp_order = _show_plan_step(_camp_step, data, step)

func _refresh_housing_material(data: Dictionary, status: Dictionary) -> void:
	_housing_offer = {}
	var step := {}
	if _housing_technology_acquire.visible and not status.available and data.project.is_empty():
		step = Housing.next_material(data, Economy.MedievalTechnology.HOUSING, status.cost)
	_housing_material.visible = not step.is_empty()
	if step.is_empty(): return
	var order := _show_plan_step(_housing_material, data, step)
	_housing_offer = {"site": data.id, "order": order, "residents": controller.selected.duplicate()}

func _request_housing_material() -> void:
	var shown := _housing_pressed
	_housing_pressed = {}
	if shown.is_empty() or not _housing_material.is_visible_in_tree() or not controller.is_active(): return
	var status: Dictionary = controller.medieval_housing_status()
	if status.unlocked: return
	_refresh_housing_material(controller.village(), status)
	if shown == _housing_offer and not _housing_material.disabled:
		controller.request_panel_order(shown.order)

func _show_plan_step(button: Button, data: Dictionary, step: Dictionary) -> String:
	button.disabled = step.is_empty() or controller.gathering_pending or controller.selected.is_empty() or get_tree().paused
	var order: String = step.get("order", "")
	var search: Dictionary = {}
	if order == "flint" and not data.economy.has(Economy.LocalSources.FIELD):
		# A paused carrier can still finish bringing imported flint home.
		var trips := Economy.Areas.flint_trips(data, Housing.TOOL_COSTS.flint, controller.selected)
		if trips.missing > 0 and trips.orders.is_empty():
			search = controller.resource_areas.source_search(data)
			if search.get("failed", false): order = "retry_search"
	if order != button.get_meta("plan_order", ""):
		button.set_meta("plan_order", order)
		Symbols.apply(button, ORDER_SYMBOLS.get(order, "stone"), 18)
	if not search.is_empty():
		button.text = Text.text("CAMP_FLINT_RETRY") if search.failed else Text.format_text("CAMP_FLINT_SEARCH", search)
		button.disabled = not search.failed or controller.gathering_pending or get_tree().paused
		return order
	button.text = Text.text("CAMP_SELECT")
	if step.is_empty() or controller.selected.is_empty(): return order
	if order == "flint":
		# A lone founder can only pick up one loose stone per trip. Keep
		# a free second resident available while the first is walking.
		var trips := Economy.Areas.flint_trips(data, Housing.TOOL_COSTS.flint)
		if trips.missing == 0 or controller.selected.all(func(id: String) -> bool: return id in trips.travelling):
			button.text = Text.format_text("CAMP_FLINT_TRAVEL", {"count": int(data.stock.flint), "total": Housing.TOOL_COSTS.flint})
			button.disabled = true
			return order
		if int(data.stock.flint) == 1:
			button.text = Text.text("CAMP_FLINT_SECOND")
			return order
	button.text = Presentation.order_title(order)
	if order == "tool" and data.anchor is Array: button.text = Text.text("TRIBE_ORDER_TOOL_LEGACY")
	if step.missing > 0:
		var title: String = "MEDTECH_HOUSING" if step.target == Economy.MedievalTechnology.HOUSING else Presentation.PROJECTS[step.target]
		button.text = Text.format_text("CAMP_GATHER", {"order": button.text, "amount": step.missing, "target": Text.text(title)})
		if order in ["wood", "stone", "fiber", "ore"]:
			var incoming := Housing.camp_incoming(data, order)
			if incoming >= step.missing:
				var stored := int(data.stock[order])
				button.text = Text.format_text("CAMP_DELIVERY", {"resource": Presentation.resource_title(order), "count": stored, "total": stored + step.missing})
				button.disabled = true
			elif incoming > 0:
				button.text = Text.format_text("CAMP_IN_TRANSIT", {"order": Presentation.order_title(order), "amount": step.missing - incoming, "carried": incoming})
	return order

func _build_resident_detail(parent: VBoxContainer) -> void:
	_resident_detail = preload("res://ui/tribe/resident_details_panel.gd").new()
	parent.add_child(_resident_detail)
	_resident_detail.command_handler = controller.resident_equipment_command
	_resident_detail.refresh_handler = refresh
	# Keep existing read-only test/consumer ports on the same controls.
	_resident_name = _resident_detail.resident_name
	_resident_activity = _resident_detail.activity
	_resident_food_text = _resident_detail.food_text
	_resident_water_text = _resident_detail.water_text
	_resident_food = _resident_detail.food
	_resident_water = _resident_detail.water
	_resident_equipment = _resident_detail.equipment

func _show_resident_detail(data: Dictionary, _member: Dictionary, activity: String) -> void:
	_resident_detail.refresh(data, controller.selected, controller.actors, activity)


func open_confirmation() -> bool:
	# Recovery needs live physics to find safe ground. A founding modal
	# would pause that search even though a dead creature cannot found a tribe.
	if is_instance_valid(controller.player) and controller.player.get("is_dead") == true: return false
	if confirmation_open or get_tree().paused or controller._active:
		return false
	_confirmation_problem = ""
	_confirmation_error = ""
	_founding_ground_was_ready = false
	_waiting_for_founding_ground = controller.confirmation_ground_pending()
	if _waiting_for_founding_ground:
		_owns_pause = true
		get_tree().paused = true
		confirm.disabled = true
		_refresh_confirmation_text()
	else:
		_prepare_founding_confirmation()
	_dialog_scroll.scroll_vertical = 0
	confirmation_open = true
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_shade.show()
	entry.hide()
	_layout()
	(confirm if not confirm.disabled else cancel).grab_focus()
	return true

func _prepare_founding_confirmation() -> void:
	_waiting_for_founding_ground = false
	_confirmation_problem = controller.prepare_confirmation()
	confirm.disabled = not _confirmation_problem.is_empty()
	if not confirm.disabled:
		_founding_supplies = Model.Home.founding_supplies(controller.home.group_state())
	_refresh_confirmation_text()
	_owns_pause = true
	get_tree().paused = true

func cancel_confirmation() -> void:
	if not confirmation_open:
		return
	confirmation_open = false
	_waiting_for_founding_ground = false
	_founding_supplies.clear()
	_shade.hide()
	controller._prepared.clear()
	controller._token = ""
	if _owns_pause:
		get_tree().paused = false
		_owns_pause = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if controller._active else _previous_mouse
	refresh()

func _confirm() -> void:
	if not confirmation_open or confirm.disabled:
		return
	confirm.disabled = true
	var saves: Node = get_node("/root/SaveGameService")
	if saves.request_phase_transition(1, controller._token):
		cancel_confirmation()
	else:
		_confirmation_error = saves.last_error
		_refresh_confirmation_text()
		_layout()
		cancel.grab_focus()

func _refresh_confirmation_text() -> void:
	# Re-render the captured outcome, never prepare/retry a transition on locale change.
	cancel.text = Text.text("TRIBE_AGE_CANCEL" if _confirmation_error.is_empty() else "TRIBE_AGE_RETURN")
	_supplies_row.visible = not _founding_supplies.is_empty() and _confirmation_error.is_empty() and _confirmation_problem.is_empty() and not _waiting_for_founding_ground
	for kind: String in _founding_supplies:
		_supply_labels[kind].text = "%d %s" % [_founding_supplies[kind], Presentation.resource_title(kind)]
	if _waiting_for_founding_ground:
		_detail.text = Text.text("TRIBE_AGE_LOADING_GROUND")
		return
	_detail.text = Text.text("TRIBE_AGE_DETAIL")
	var progress = get_node("/root/SaveGameService").guidance
	if progress.expedition_guiding() and _confirmation_problem.is_empty() and _confirmation_error.is_empty():
		var remaining := PackedStringArray()
		for step: String in progress.unfinished_creature_stops():
			remaining.append(Text.text("DEMO_STEP_" + step.to_upper()))
		if not remaining.is_empty():
			_detail.text = Text.format_text("DEMO_EARLY_TRIBE", {"steps": " · ".join(remaining), "cancel": cancel.text}) + "\n\n" + _detail.text
	if not _confirmation_problem.is_empty():
		_detail.text = Text.format_text("TRIBE_AGE_BLOCKED", {"reason": Presentation.legacy_status(_confirmation_problem)})
	if not _confirmation_error.is_empty():
		_detail.text = Text.format_text("TRIBE_AGE_SAVE_FAILED", {"reason": Presentation.legacy_status(_confirmation_error)})

func refresh() -> void:
	if entry == null:
		return
	_update_hud_visibility()
	_hud_content.visible = not _collapsed and controller.placement.is_empty()
	_feedback.visible = not _collapsed
	_quick.visible = controller._active and _collapsed and controller.placement.is_empty()
	_collapse.text = Text.text("TRIBE_ORDERS_TAB" if not _hud_content.visible else "FLOW_COMPACT")
	if not controller._active:
		return
	var data: Dictionary = controller.village()
	if data.is_empty():
		return
	_refresh_stock(data)
	_refresh_speed_controls()
	_guidance_row.visible = not _guidance_text.is_empty() and not _collapsed
	if _quick.visible:
		# Selection, cargo, stock and speed stay live. The hidden tabs refresh
		# synchronously when expanded instead of rebuilding five times a second.
		_resident_detail.refresh(data, controller.selected, controller.actors)
		_quick.refresh(data)
		_compact_title.text = _resident_name.text if _resident_detail.visible else "%d / %d  ·  %s" % [controller.selected.size(), data.members.size(), Text.text("TRIBE_ACTIONS_TITLE")]
		_compact_title.tooltip_text = _resident_activity.text if _resident_detail.visible else ""
		if controller.gathering_pending:
			_compact_title.text = Text.text("FLOW_SAVING")
		elif _quick.receipt_visible():
			_compact_title.text = _quick.receipt_title()
			_compact_title.tooltip_text = _feedback.result.text
		_layout()
		return
	_compact_title.text = Text.text("TRIBE_ACTIONS_TITLE")
	_compact_title.tooltip_text = ""
	if is_instance_valid(_path_controls): _path_controls.refresh(data)
	if is_instance_valid(_plow_controls): _plow_controls.refresh()
	_refresh_waiting_breaks(data)
	_refresh_camp_plan(data)
	var developed := int(get_node("/root/GameState").current_phase) >= 2
	_housing_technology_status.visible = developed
	_housing_technology_acquire.get_parent().visible = developed
	_storage_technology_status.visible = developed
	_construction.refresh(data)
	var housing_technology: Dictionary = controller.medieval_housing_status()
	_housing_technology_status.text = Text.text("MEDIEVAL_HOUSING_OWNED") if housing_technology.unlocked else Text.text("MEDIEVAL_HOUSING_COST")
	_housing_technology_acquire.text = Text.text("MEDIEVAL_HOUSING_ACQUIRE")
	_housing_technology_acquire.visible = developed and not housing_technology.unlocked
	_housing_technology_acquire.disabled = get_tree().paused or not housing_technology.available
	_refresh_housing_material(data, housing_technology)
	var storage_technology: Dictionary = controller.medieval_storage_status()
	if storage_technology.unlocked:
		_storage_technology_status.text = Text.format_text("MEDIEVAL_STORAGE_OWNED", storage_technology.ledger)
	elif storage_technology.available:
		_storage_technology_status.text = Text.text("MEDIEVAL_STORAGE_AVAILABLE")
	else:
		_storage_technology_status.text = Text.text("MEDIEVAL_STORAGE_LOCKED")
	_storage_technology_acquire.text = Text.text("MEDIEVAL_STORAGE_ACQUIRE")
	_storage_technology_acquire.visible = developed and not storage_technology.unlocked
	_storage_technology_acquire.disabled = get_tree().paused or not storage_technology.available
	_smelter_plan.refresh(data)
	if _tabs.get_current_tab_control() == _build_page: _metal_workshop.refresh(data)
	_resource_area.refresh(data)
	_goal.visible = _tabs.get_current_tab_control() == _orders_page and not _guidance_row.visible
	_supply.visible = true
	var stock: Dictionary = data["stock"]
	_supply.text = Text.text("TRIBE_STORE_HINT")
	if int(data["garden"]) == 1:
		_supply.text = Text.format_text("TRIBE_GARDEN_STATUS", {"ready": int(data["deposits"]["food"]["remaining"]), "growth": Text.text("TRIBE_GARDEN_FULL") if int(data["deposits"]["food"]["remaining"]) >= Model.GARDEN_CAPACITY else Text.format_text("TRIBE_GARDEN_NEXT", {"seconds": ceili((Model.GROW_SECONDS - float(data["growth"])) / Model.Field.growth_rate(data))})})
	_buttons["cultivate"].visible = data.anchor is Dictionary and int(data.garden) == 1
	if data.has(Model.Field.FIELD):
		_supply.text += " · " + Text.format_text("FIELD_STATUS", {"cells": Model.Field.completed(data), "percent": roundi(Model.Field.total_work(data) / (Model.Field.CELLS * Model.Field.WORK_SECONDS) * 100.0), "bonus": roundi((Model.Field.growth_rate(data) - 1.0) * 100.0)})
	var legacy_tool: bool = data.get("anchor") is Array
	_buttons["tent"].text = Text.text("CAMP_PLACE_SMALL" if developed else "TRIBE_ORDER_TENT")
	_buttons["hut"].text = Text.text("CAMP_PLACE_HOME" if developed else "TRIBE_ORDER_HUT")
	_buttons["tool"].text = Text.text("TRIBE_ORDER_TOOL_LEGACY" if legacy_tool else "TRIBE_ORDER_TOOL")
	var tool_costs: Dictionary = Model.order_costs(data).tool
	var tool_ready: bool = not tool_costs.is_empty()
	for kind: String in tool_costs:
		if int(stock.get(kind, 0)) < int(tool_costs[kind]): tool_ready = false
	_goal.text = Text.text("TRIBE_GOAL_START_LEGACY" if legacy_tool else "TRIBE_GOAL_START")
	if int(data["tools"]) > 0:
		_goal.text = Text.text("TRIBE_GOAL_TOOL")
	elif tool_ready:
		_goal.text = Text.text("TRIBE_GOAL_MATERIAL")
	if not data["project"].is_empty():
		var kind: String = data["project"]["kind"]
		_goal.text = Text.format_text("TRIBE_GOAL_PROJECT", {"project": Text.text(Presentation.PROJECTS.get(kind, "TRIBE_COMMAND")), "percent": int(float(data["project"]["progress"]) / float(Model.WORK.get(kind, 15.0)) * 100)})
	elif Housing.beds(data) >= data["members"].size():
		if int(data["garden"]) == 0:
			_goal.text = Text.text("TRIBE_GOAL_GARDEN")
		elif not data["economy"]["stations"].has("well"):
			_goal.text = Text.text("TRIBE_GOAL_WELL")
		else:
			_goal.text = Text.text("TRIBE_GOAL_SUPPLY")
	if data["project"].is_empty() and int(data["tools"]) > 0:
		_goal.text = _growth_hint(data)
	var identities: Array = data["members"].map(func(member: Dictionary) -> String: return str(member["id"]))
	# Keep a valid single detail visible while its popup is open.
	if controller.selected.size() != 1 or controller.selected[0] not in identities:
		_resident_detail.visible = false
	if _resident_ids != identities:
		_resident_ids = identities
		for child: Node in _residents.get_children():
			_residents.remove_child(child)
			child.queue_free()
		for member: Dictionary in data["members"]:
			var button := Style.button("")
			button.toggle_mode = true
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			Layout.action(button, 36, 15)
			button.name = "Resident_" + str(member["id"])
			button.pressed.connect(func() -> void: controller.select_member(member["id"], Input.is_key_pressed(KEY_SHIFT)))
			_residents.add_child(button)
			_apply_hud_fonts(button, maxf(1.0, _font_scale))
	for i in range(data["members"].size()):
		var member: Dictionary = data["members"][i]
		var button: Button = _residents.get_child(i)
		var activity: String = Presentation.activity_title(member["order"])
		if member["order"] == "supply" and controller._food_reserve_ready():
			activity = Text.text("TRIBE_RESERVE_READY")
		elif member["order"] in ["supply", "food"] and int(data["garden"]) == 1 and int(data["deposits"]["food"]["remaining"]) == 0:
			activity = Text.text("TRIBE_WAIT_ROOTS")
		var resource: String = "food" if member["order"] == "supply" else str(member["order"])
		if resource in Economy.RESOURCES:
			if Economy.at_target(data, member, resource):
				activity = Text.text("TRIBE_RESERVE_READY")
			elif Economy.Resources.uses_batches(resource) and Economy.pickup(data, resource).is_empty():
				activity = Text.format_text("TRIBE_WAIT_RESOURCE", {"resource": Presentation.resource_title(resource)})
			elif not Economy.Resources.uses_batches(resource) and int(Economy.source(data, member, resource).get("remaining", 0)) == 0:
				activity = Text.format_text("TRIBE_WAIT_RESOURCE", {"resource": Presentation.resource_title(resource)})
		if member["stage"] == "meal":
			activity = Text.text("TRIBE_MEAL")
		if member["stage"] == "drink":
			activity = Text.text("TRIBE_DRINK")
		if member["blocked"]:
			activity = Text.text("TRIBE_BLOCKED")
		if member["order"] == "wait" and member["paused_order"] != "":
			activity = Text.text("TRIBE_STOPPED")
		if member["construction_id"] != "":
			activity = Text.text("TRIBE_STOPPED_CARGO") if member["order"] == "wait" else Text.text("TRIBE_BUILD_CARGO")
		var description := {"name": member["name"], "profession": Presentation.job_title(member["profession"]), "food": roundi(float(member["hunger"])), "water": roundi(float(member["hydration"])), "activity": Text.format_text("TRIBE_CARRYING", {"resource": Presentation.resource_title(member["cargo"])}) if member["cargo"] != "" and member["construction_id"] == "" else activity}
		button.text = Text.format_text("TRIBE_RESIDENT_COMPACT", description)
		button.tooltip_text = Text.format_text("TRIBE_RESIDENT", description)
		var workplace: String = Economy.station_key(data, str(member.get("workplace_id", "")))
		if not workplace.is_empty():
			button.tooltip_text += "\n" + Text.format_text("WORKPLACE_ASSIGNED", {"name": Text.text(Presentation.PROJECTS[Economy.station_kind(workplace)]), "number": 1 if workplace in Economy.STATIONS else 2})
		button.set_pressed_no_signal(member["id"] in controller.selected)
		if controller.selected.size() == 1 and member["id"] == controller.selected[0]:
			_show_resident_detail(data, member, activity)
	for order: String in _buttons:
		_buttons[order].disabled = controller.gathering_pending or controller.selected.is_empty() or get_tree().paused
		if order in Economy.BUILDINGS and Economy.next_station(data, order).is_empty(): _buttons[order].disabled = true
	var ore_available: bool = int(get_node("/root/GameState").current_phase) in [2, 3] and Economy.MedievalTechnology.unlocked(data, Economy.MedievalTechnology.STORAGE)
	_buttons["mine"].visible = int(get_node("/root/GameState").current_phase) in [2, 3]
	_buttons["ore"].visible = int(get_node("/root/GameState").current_phase) in [2, 3]
	_buttons["smelter"].visible = int(get_node("/root/GameState").current_phase) in [2, 3]
	_buttons["smelt"].visible = int(get_node("/root/GameState").current_phase) in [2, 3]
	_buttons["wind_generator"].visible = int(get_node("/root/GameState").current_phase) in [2, 3]
	if not ore_available:
		_buttons["wind_generator"].text = Presentation.order_title(Economy.Energy.SOURCE)
		_buttons["mine"].disabled = true
		_buttons["ore"].disabled = true
		_buttons["smelter"].disabled = true
		_buttons["smelt"].disabled = true
		_buttons["wind_generator"].disabled = true
		_buttons["mine"].tooltip_text = Text.text("M8_MINE_LOCKED")
		_buttons["ore"].tooltip_text = Text.text("M8_MINE_LOCKED")
		_buttons["smelter"].tooltip_text = Text.text("M8_MINE_LOCKED")
		_buttons["smelt"].tooltip_text = Text.text("M8_MINE_LOCKED")
		_buttons["wind_generator"].tooltip_text = Text.text("M8_MINE_LOCKED")
	else:
		_buttons["mine"].tooltip_text = Text.text("TRIBE_STATION_HINT")
		_buttons["ore"].tooltip_text = Text.text("TRIBE_TRANSPORT_HINT")
		if not data.economy.stations.has("mine"):
			_buttons["ore"].disabled = true
			_buttons["ore"].tooltip_text = Text.text("M8_MINE_REQUIRED")
		_buttons["smelter"].tooltip_text = Text.text("TRIBE_STATION_HINT")
		_buttons["smelt"].tooltip_text = Text.text("M8_SMELT_HINT")
		_refresh_energy(data)
		match get_node("/root/GameState").industrial_focus():
			Focus.MINING: _buttons["ore"].tooltip_text += "\n" + Text.text("EPOCH_HELP_MINING")
			Focus.POWER: _buttons["smelt"].tooltip_text += "\n" + Text.text("EPOCH_HELP_POWER")
		_buttons["smelt"].disabled = _buttons["smelt"].disabled or controller.selected.size() != 1 or Economy.Industry.active(data) or not Economy.Industry.start_problem(data, controller.selected[0]).is_empty()
	if _tabs.get_current_tab_control() == _work_page: _refresh_trade(data)
	_workplaces.refresh(data)
	_buttons["milk"].visible = not data["economy"]["receipts"].is_empty()
	# Hidden detail pages do not need to scan/validate the animal registry five
	# times per second. Tab changes refresh them before the player interacts.
	if _tabs.get_current_tab_control() == _husbandry_page:
		_refresh_husbandry(data)
	if _tabs.get_current_tab_control() == _neighbors:
		_neighbors.refresh()
	_feedback.refresh()
	_layout()

func _refresh_energy(data: Dictionary) -> void:
	var button: Button = _buttons[Economy.Energy.SOURCE]
	if not data.economy.stations.has(Economy.Energy.SOURCE):
		button.text = Presentation.order_title(Economy.Energy.SOURCE)
		button.tooltip_text = Text.text("M8_ENERGY_HINT")
		return
	var power := Economy.Energy.progress(data)
	var values := {"goal": int(Economy.Energy.REQUIRED_SECONDS), "seconds": floori(power.powered_seconds)}
	button.text = Text.text("M8_WIND_READY") if power.met else Text.format_text("M8_WIND_PROGRESS", values)
	button.tooltip_text = Presentation.power_meter(power)
	_buttons["smelt"].tooltip_text += "\n" + button.tooltip_text
	if not power.met: button.tooltip_text += "\n" + Text.text("M8_WIND_USE")

func _refresh_stock(data: Dictionary) -> void:
	var stock: Dictionary = data["stock"]
	if controller.body().has("settlements"):
		var title := "SETTLEMENT_HOME" if data.id == controller.Settlements.origin_id(controller.body()) else "SETTLEMENT_OUTPOST"
		_stock.text = Text.text(title) + " · " + Text.format_text("REGION_PEOPLE", {"count": data.members.size()})
	else:
		_stock.text = Text.text("TRIBE_STORAGE_TITLE") + " · %d/%d" % [data["members"].size(), Housing.MAX_RESIDENTS]
	_stock.tooltip_text = Text.format_text("TRIBE_STOCK", stock.merged({"eggs": stock.get("eggs", 0), "residents": data["members"].size(), "capacity": Housing.MAX_RESIDENTS, "beds": Housing.beds(data)}, true)) + "\n" + InventoryView.tooltip(data)
	var inventory: Dictionary = InventoryView.rows(data)
	var laying_site: bool = data["husbandry"]["pens"].any(func(pen: Dictionary) -> bool: return pen.get("kind") == "laying_site")
	for kind: String in _stock_labels:
		var row: Dictionary = inventory[kind]
		var amount: Label = _stock_labels[kind]
		amount.text = "%s %d" % [row.resource, row.stored]
		amount.tooltip_text = InventoryView.detail(row)
		amount.visible = kind in ["wood", "stone", "food", "water"] or (kind == "eggs" and laying_site) or row.stored > 0 or row.reserved > 0 or row.carried > 0 or row.pending > 0
		amount.get_parent().visible = amount.visible

func _update_hud_visibility() -> void:
	entry.disabled = is_instance_valid(controller.player) and controller.player.get("is_dead") == true
	entry.visible = not confirmation_open and int(get_node("/root/GameState").current_phase) == 0 and Layout.gameplay_entries_visible(self, controller.player)
	_hud.visible = controller._active and (not get_tree().paused or _owns_pause)
	# A nearby building can project behind the resource strip. Keep the world
	# available for the placement click until the order commits or is cancelled.
	_top_bar.visible = _hud.visible and controller.placement.is_empty()

func _refresh_speed_controls() -> void:
	_speed_pause.text = Text.text("TRIBE_RESUME_TIME" if _owns_pause and get_tree().paused else "TRIBE_PAUSE_TIME")
	_speed_selector.tooltip_text = Text.text("TRIBE_SPEED_HINT")
	var value: float = float(get_node("/root/GameState").campaign.data.get("time_scale", 1.0))
	var chosen: int = roundi(value)-1 if value in [1.0,2.0,3.0] else -1
	if _speed_selector.selected != chosen:
		_speed_selector.select(chosen)
	if chosen < 0:
		# Preserve readable legacy 0x/4x saves without adding an inert menu item.
		# Choosing one of the three real entries still delegates to the clock.
		_speed_selector.text = "%d×" % roundi(value)

func toggle_game_pause() -> void:
	if not controller._active or (get_tree().paused and not _owns_pause): return
	get_tree().paused = not get_tree().paused
	_owns_pause = get_tree().paused
	refresh()

func _physics_process(_delta: float) -> void:
	if not _waiting_for_founding_ground or not _owns_pause or not get_tree().paused: return
	var ready: bool = not controller.confirmation_ground_pending()
	# Let the physics server register newly published shapes before the
	# normal checks cast their ground and clearance rays.
	if ready and _founding_ground_was_ready:
		_prepare_founding_confirmation()
		_layout()
	_founding_ground_was_ready = ready

func _process(delta: float) -> void:
	# UI scale may change without a viewport resize. Reflow before focus
	# scrolling reads any label, independently of the 200 ms village tick.
	if _hud.visible and _font_scale != clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5):
		_layout()
	if _waiting_for_founding_ground and _owns_pause and get_tree().paused:
		controller.advance_confirmation_ground(delta)
	if controller.camera_rig != null and not controller.can_move_camera():
		controller.camera_rig.cancel_input()
		_camera_menu.get_popup().hide()
	# Other modals own their pause. Never draw/capture input above the shared book.
	_update_hud_visibility()
	if get_tree().paused and not _owns_pause:
		_dragging = false
		_selection.hide()


func owns_world_pause() -> bool:
	return _owns_pause and not confirmation_open and controller._active

func _input(event: InputEvent) -> void:
	var flow := get_node_or_null("/root/SessionFlow")
	var settings := get_node_or_null("/root/DisplaySettings")
	if (flow != null and flow.pause_open) or (settings != null and settings.is_menu_open()):
		return # A nested menu owns input, even over our tactical pause.
	# Page and navigation keys normally move the camera. In the founding
	# dialog they scroll the explanation without moving focus off the choice.
	if confirmation_open:
		if event is InputEventKey and event.pressed and event.keycode not in [KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			var page := maxi(1, int(_dialog_scroll.size.y * 0.85))
			match event.keycode:
				KEY_ESCAPE: cancel_confirmation()
				KEY_PAGEDOWN: _dialog_scroll.scroll_vertical += page
				KEY_PAGEUP: _dialog_scroll.scroll_vertical -= page
				KEY_HOME: _dialog_scroll.scroll_vertical = 0
				KEY_END: _dialog_scroll.scroll_vertical = ceili(_dialog_scroll.get_v_scroll_bar().max_value)
			get_viewport().set_input_as_handled()
		return
	# An area drag owns motion/release, but ordinary GUI clicks still reach controls.
	if controller.is_active() and controller.resource_areas != null and controller.resource_areas.drawing and (event is InputEventKey or controller.resource_areas._center != null):
		if controller.resource_areas.handle_input(event):
			get_viewport().set_input_as_handled()
			return
	if not controller.placement.is_empty() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		controller.status = Text.text("RIDE_CANCELLED") if controller.placement == "ride" else "Platzierung abgebrochen."
		controller.placement = ""
		controller.building_preview.clear_preview()
		refresh()
		get_viewport().set_input_as_handled()
		return
	if controller.riding.following and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		controller.riding.following = false
		get_viewport().set_input_as_handled()
		return
	if controller.camera_rig != null and controller.camera_rig.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if _dragging:
		if not controller.is_active():
			_dragging = false
			_selection.hide()
		elif event is InputEventMouseMotion:
			var rect := Rect2(_drag_start, event.position - _drag_start).abs()
			_selection.position = rect.position / _scale_factor
			_selection.size = rect.size / _scale_factor
			_selection.show()
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_finish_selection(event)
			get_viewport().set_input_as_handled()
			return
	if controller._active and (not get_tree().paused or _owns_pause) and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		toggle_game_pause()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if not controller.can_move_camera():
		return
	# Wheel events can propagate through buttons even when ordinary clicks stop.
	if event is InputEventMouseButton and get_viewport().gui_get_hovered_control() != null:
		return
	if event is InputEventKey and _quick.is_visible_in_tree() and _quick.shortcut(event):
		get_viewport().set_input_as_handled()
		return
	if controller.is_active() and controller.resource_areas != null and controller.resource_areas.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		get_viewport().gui_release_focus()
	if not _dragging and controller.camera_rig.handle_unhandled(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		if not controller.is_active() and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and controller.placement == "ride":
				controller.screen_command(event.position)
			elif event.pressed:
				_drag_start = event.position
				_dragging = true
		elif event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			controller.screen_command(event.position)
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			controller.zoom(-2.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 2.0)
		get_viewport().set_input_as_handled()

func _finish_selection(event: InputEventMouseButton) -> void:
	var rect := Rect2(_drag_start, event.position - _drag_start).abs()
	var click: bool = rect.size.length() < 8
	if click:
		rect = Rect2(event.position - Vector2(22, 32), Vector2(44, 64))
	var resident_hit: bool = controller.screen_select(rect, event.shift_pressed)
	if click and not resident_hit and not event.shift_pressed:
		if controller.project_at(event.position):
			open_construction()
		else:
			var source: Dictionary = controller.resource_at(event.position)
			if not source.is_empty(): open_resource_area(source.id)
			else:
				var area_id: String = controller.resource_areas.area_at(event.position)
				if not area_id.is_empty():
					_resource_area.select_area(area_id)
					_collapsed = false
					_tabs.current_tab = _tabs.get_tab_idx_from_control(_work_page)
					refresh()
					call_deferred("_scroll_to_resource_area")
	_dragging = false
	_selection.hide()

func open_construction() -> void:
	_collapsed = false
	_tabs.current_tab = _tabs.get_tab_idx_from_control(_build_page)
	refresh()
	call_deferred("_scroll_to_construction")

func _scroll_to_construction() -> void:
	if _construction.is_visible_in_tree():
		_scroll_to_detail(_construction.get_child(0) as Control)

func open_resource_area(identity: String) -> void:
	_resource_area.select_source(identity)
	_collapsed = false
	_tabs.current_tab = _tabs.get_tab_idx_from_control(_work_page)
	refresh()
	call_deferred("_scroll_to_resource_area")

func _scroll_to_resource_area() -> void:
	if _resource_area.is_visible_in_tree():
		_scroll_to_detail(_resource_area.get_child(0) as Control)

func _scroll_to_detail(control: Control) -> void:
	# Opening a world detail expands the HUD and changes the tab/minimum size.
	# Wait for those container passes before using the target's actual position.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(control) or not control.is_visible_in_tree(): return
	_scroll.ensure_control_visible(control)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(control) or not control.is_visible_in_tree(): return
	# Nested TabContainer descendants can still be outside the clipped viewport
	# after ensure_control_visible. Correct the displayed distance in scroll units.
	var window: Rect2 = _scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _scroll.size)
	var target: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
	var scale: float = maxf(_scroll.get_global_transform_with_canvas().get_scale().y, 0.001)
	if target.position.y < window.position.y:
		_scroll.scroll_vertical -= ceili((window.position.y - target.position.y + 4.0) / scale)
	elif target.end.y > window.end.y:
		_scroll.scroll_vertical += ceili((target.end.y - window.end.y + 4.0) / scale)

func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false

## Feature-owned controls use the shared scrollable tabs.
func add_extension(control: Control) -> void:
	control.name = "Zähmung"
	_tabs.add_child(control)
	# A wrapping heading with no width can consume one row per character and
	# stretch the adjoining selector taller than the whole scroll viewport.
	for row: Node in control.get_children():
		if not row is HBoxContainer: continue
		for child: Node in row.get_children():
			if child is Label: child.autowrap_mode = TextServer.AUTOWRAP_OFF
			if child is OptionButton:
				child.fit_to_longest_item = false
				child.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_font_scale = -1.0
	_tabs.set_tab_title(_tabs.get_tab_idx_from_control(control), Text.text("TRIBE_TAMING_TAB"))
	_tabs.tab_changed.connect(func(index: int) -> void:
		animal_panel_open = _tabs.get_tab_control(index) == control
		control.visible = animal_panel_open
		call_deferred("_layout"))

func _build_husbandry() -> void:
	_husbandry_page = VBoxContainer.new()
	_husbandry_page.name = "Tierhaltung"
	_tabs.add_child(_husbandry_page)
	var commands := HFlowContainer.new()
	_husbandry_page.add_child(commands)
	for order: String in ["pen", "laying_site", "tend", "eggs"]:
		var button := _local_button({"pen": "HUSBANDRY_BUILD_PEN", "laying_site": "HUSBANDRY_BUILD_LAYING"}.get(order, Presentation.ORDERS[order]))
		Symbols.apply(button, ORDER_SYMBOLS[order], 18)
		if Icons.GLYPHS.has(order): button.icon = Icons.icon(order, 18)
		button.name = "Order_" + order
		commands.add_child(button)
		button.pressed.connect(func() -> void: controller.issue_order(order))
		_buttons[order] = button
	var keeper := _local_button("HUSBANDRY_ASSIGN_KEEPER")
	keeper.name = "AssignKeeper"
	commands.add_child(keeper)
	keeper.pressed.connect(func() -> void: controller.assign_profession("keeper"))
	_care_status = Style.label("", 16)
	_husbandry_page.add_child(_care_status)
	_husbandry_page.add_child(_local_label("HUSBANDRY_HINT", 15, Style.MUTED))
	var choices := HFlowContainer.new()
	_husbandry_page.add_child(choices)
	_pens = OptionButton.new()
	_pens.fit_to_longest_item = false
	_pens.custom_minimum_size.x = 230
	_pens.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choices.add_child(_pens)
	_pens.item_selected.connect(func(_index: int) -> void: refresh())
	_animals = OptionButton.new()
	_animals.fit_to_longest_item = false
	_animals.custom_minimum_size.x = 230
	_animals.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	choices.add_child(_animals)
	_bind_animal = _local_button("HUSBANDRY_ASSIGN")
	choices.add_child(_bind_animal)
	_bind_animal.pressed.connect(func() -> void:
		if _pens.selected >= 0 and _animals.selected >= 0:
			controller.husbandry.assign(controller.village()["husbandry"]["pens"][_pens.selected]["id"], _animal_ids[_animals.selected])
		refresh())
	_release_animal = _local_button("HUSBANDRY_RELEASE")
	choices.add_child(_release_animal)
	var change_site := _local_button("HUSBANDRY_CHANGE_SITE")
	_change_site = change_site
	choices.add_child(change_site)
	change_site.pressed.connect(func() -> void:
		if _pens.selected >= 0:
			controller.husbandry.change_site(controller.village().husbandry.pens[_pens.selected].id)
		refresh())
	_release_animal.pressed.connect(func() -> void:
		if _pens.selected >= 0:
			controller.husbandry.release(controller.village()["husbandry"]["pens"][_pens.selected]["id"])
		refresh())

func _refresh_husbandry(data: Dictionary) -> void:
	var pens: Array = data["husbandry"]["pens"]
	if _pens.item_count != pens.size():
		var selected_id: String = str(_pens.get_item_metadata(_pens.selected)) if _pens.selected >= 0 else ""
		_pens.clear()
		for i in range(pens.size()):
			_pens.add_item("")
			_pens.set_item_metadata(i, pens[i].id)
			if pens[i].id == selected_id:
				_pens.select(i)
	for i in range(pens.size()):
		_pens.set_item_text(i, Text.format_text("HUSBANDRY_LAYING_SITE" if pens[i].get("kind", "pen") == "laying_site" else "HUSBANDRY_PEN", {"number": i + 1}))
	var animals: Array[String] = controller.husbandry.candidates(pens[_pens.selected] if _pens.selected >= 0 else {})
	if animals != _animal_ids:
		var selected_id: String = _animal_ids[_animals.selected] if _animals.selected >= 0 else ""
		_animal_ids = animals
		_animals.clear()
		for identity: String in animals:
			_animals.add_item("")
		if selected_id in animals:
			_animals.select(animals.find(selected_id))
	for i in range(animals.size()):
		_animals.set_item_text(i, Text.format_text("HUSBANDRY_EGG_ANIMAL" if _pens.selected >= 0 and pens[_pens.selected].get("kind") == "laying_site" else "HUSBANDRY_MILK_ANIMAL", {"number": i + 1}))
	for choice: OptionButton in [_pens, _animals]:
		choice.tooltip_text = choice.get_item_text(choice.selected) if choice.selected >= 0 else ""
	_bind_animal.disabled = get_tree().paused or _pens.selected < 0 or _animals.selected < 0
	_release_animal.disabled = get_tree().paused or _pens.selected < 0 or pens[_pens.selected]["animal_id"] == ""
	_change_site.disabled = get_tree().paused or _pens.selected < 0
	_care_status.text = Text.text("HUSBANDRY_BUILD_HINT") if pens.is_empty() else Presentation.husbandry_detail(controller.husbandry.describe(pens[_pens.selected]))

func _local_button(key: String) -> Button:
	var button := Style.button(Text.text(key))
	button.set_meta("tribe_text_key", key)
	button.autowrap_mode = TextServer.AUTOWRAP_OFF if key == "TRIBE_COLLAPSE" else TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.x = 0 if key == "TRIBE_COLLAPSE" else 200
	return button

func _local_label(key: String, font_size: int, color: Color = Style.TEXT) -> Label:
	var label := Style.label(Text.text(key), font_size, color)
	label.set_meta("tribe_text_key", key)
	return label

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and controller != null and controller.camera_rig != null:
		controller.camera_rig.cancel_input()
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _scroll != null:
		# Keep the session, resident nodes, profession selection, focus and tab.
		var old_scroll: int = _scroll.scroll_vertical
		var old_dialog_scroll: int = _dialog_scroll.scroll_vertical
		_refresh_language()
		refresh()
		_layout()
		call_deferred("_restore_language_scroll", old_scroll, old_dialog_scroll)

func _restore_language_scroll(value: int, dialog_value: int) -> void:
	if is_inside_tree():
		_scroll.scroll_vertical = value
		_dialog_scroll.scroll_vertical = dialog_value

func _refresh_language() -> void:
	_refresh_camera_menu()
	for control: Node in find_children("*", "Control", true, false):
		if control.has_meta("tribe_text_key"):
			control.text = Text.text(control.get_meta("tribe_text_key"))
	_tabs.set_tab_title(_tabs.get_tab_idx_from_control(_orders_page), Text.text("TRIBE_ORDERS_TAB"))
	_tabs.set_tab_title(_tabs.get_tab_idx_from_control(_work_page), Text.text("TRIBE_WORK_TAB"))
	_tabs.set_tab_title(_tabs.get_tab_idx_from_control(_husbandry_page), Text.text("TRIBE_HUSBANDRY_TAB"))
	_tabs.set_tab_title(_tabs.get_tab_idx_from_control(_build_page), Text.text("TRIBE_BUILD_TAB"))
	for page: Control in [_orders_page, _work_page, _husbandry_page, _build_page]:
		var symbol: String = "build" if page == _build_page else "creature" if page == _husbandry_page else "tools" if page == _work_page else "workers"
		_tabs.set_tab_icon(_tabs.get_tab_idx_from_control(page), Symbols.texture(symbol, Layout.MINT, 32))
	_tabs.get_tab_bar().add_theme_constant_override("icon_max_width", 16)
	_residents.tooltip_text = Text.text("TRIBE_CONTROLS")
	for i in range(_tabs.get_tab_count()):
		if _tabs.get_tab_control(i).name == "Zähmung":
			_tabs.set_tab_title(i, Text.text("TRIBE_TAMING_TAB"))
	for order: String in _buttons:
		if _buttons[order].get_parent().get_parent() in [_orders_page, _work_page, _build_page]:
			_buttons[order].text = Presentation.order_title(order)
			_buttons[order].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_buttons[order].custom_minimum_size.x = 150
	for i in range(_jobs.item_count):
		_jobs.set_item_text(i, Presentation.job_title(Economy.JOBS.keys()[i]))
	_buttons["supply"].tooltip_text = Text.text("TRIBE_SUPPLY_HINT")
	_buttons["garden"].tooltip_text = Text.text("TRIBE_GARDEN_HINT")
	_buttons["cultivate"].tooltip_text = Text.text("FIELD_HINT")
	for kind: String in Housing.KINDS:
		_buttons[kind].tooltip_text = Text.text("TRIBE_HOUSING_HINT")
	for order: String in ["well", "forester", "quarry", "fiberbed", "fiber", "milk"]:
		_buttons[order].tooltip_text = Text.text("TRIBE_STATION_HINT" if order in Economy.STATIONS else "TRIBE_TRANSPORT_HINT")
	_change_site.tooltip_text = Text.text("HUSBANDRY_CHANGE_HINT")
	_refresh_confirmation_text()

func _apply_hud_fonts(node: Node, font_scale: float) -> void:
	if node is Label or node is BaseButton or node is TabBar or node is PopupMenu:
		if not node.has_meta("tribe_base_font_size"):
			node.set_meta("tribe_base_font_size", node.get_theme_font_size("font_size"))
		var target: int = roundi(float(node.get_meta("tribe_base_font_size")) * font_scale)
		if node.get_theme_font_size("font_size") != target:
			node.add_theme_font_size_override("font_size", target)
	for child: Node in node.get_children(true):
		_apply_hud_fonts(child, font_scale)

func _compact_controls(node: Node) -> void:
	if node is Button:
		Layout.action(node, 31, 14)
		node.set_meta("tribe_base_font_size", 14)
	for child: Node in node.get_children():
		_compact_controls(child)

func open_regional_place(neighbor: bool, settlement_id: String, resource: String) -> void:
	_collapsed = false
	var page: Control = _neighbors if neighbor else _settlement_page
	_tabs.current_tab = _tabs.get_tab_idx_from_control(page)
	refresh()
	_regional_action = null
	if neighbor:
		_neighbors.refresh()
		_scroll_to_detail(_neighbors.detail)
	else:
		var control: Control = _settlement_page.inspect(settlement_id, resource)
		if not resource.is_empty(): _regional_action = control
		if control != null: _scroll_to_detail(control)

func add_settlements(runtime: Node) -> void:
	var page := preload("res://ui/tribe/settlement_panel.gd").new()
	_settlement_page = page
	page.smelt_order = _buttons["smelt"]
	page.runtime = runtime
	# The host owns vertical scrolling. A second zero-height scroll viewport
	# inside the tab otherwise clips every settlement/freight action.
	page.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(page)
	_compact_controls(page)
	# This page is registered after the original controls were styled.
	# Follow the action on resize only if the player is still looking at it.
	_scroll.resized.connect(_keep_order_visible)
	# The settlement tab has no separate scroll area. Its keyboard focus must
	# follow the outer viewport, even while large text reflows the controls.
	get_viewport().gui_focus_changed.connect(func(control: Control) -> void:
		if page.is_ancestor_of(control): _scroll_to_detail(control))
	_font_scale = -1.0

func _keep_order_visible() -> void:
	var previous := _previous_scroll_height
	_previous_scroll_height = _scroll.size.y
	if not is_instance_valid(_regional_action) or not _regional_action.is_visible_in_tree(): return
	var window := _scroll.get_global_rect()
	var rect := _regional_action.get_global_rect()
	if rect.end.y > window.end.y and rect.position.y < window.position.y + previous:
		_scroll_to_detail(_regional_action)

func set_guidance(caption: String, detail: String) -> void:
	_guidance_help.text = Text.text("GUIDE_TRIBAL_HELP")
	if caption == _guidance_text and detail == _guidance_hint.tooltip_text: return
	_guidance_text = caption
	_guidance_hint.text = caption
	_guidance_hint.tooltip_text = detail
	_guidance_row.visible = not caption.is_empty() and not _collapsed
	_goal.visible = _tabs.get_current_tab_control() == _orders_page and not _guidance_row.visible
	_layout()

func _refresh_camera_menu() -> void:
	var keys = preload("res://core/input_preferences.gd")
	_camera_menu.text = Text.text("TRIBE_CAMERA_VIEW")
	var values: Dictionary = {}
	for action: String in ["move_forward", "move_back", "move_left", "move_right", "tribe_turn_left", "tribe_turn_right", "tribe_tilt_up", "tribe_tilt_down", "tribe_focus_home", "tribe_focus_selection", "tribe_orbit"]:
		values[action] = keys.binding_label(action)
	_camera_menu.tooltip_text = Text.format_text("TRIBE_CAMERA_HINT", values)
	var menu: PopupMenu = _camera_menu.get_popup()
	menu.clear()
	menu.add_item(Text.text("TRIBE_CAMERA_HOME") + " · " + values.tribe_focus_home, 0)
	menu.add_item(Text.text("TRIBE_CAMERA_SELECTION") + " · " + values.tribe_focus_selection, 1)
	menu.add_item(Text.text("TRIBE_CAMERA_RESET"), 2)
	menu.add_separator()
	menu.add_item(Text.text("TRIBE_CAMERA_OPEN_SETTINGS"), 3)
	menu.set_item_disabled(1, controller.selected.is_empty())
	if controller.camera_rig != null: controller.camera_rig.cancel_input()

func _camera_action(id: int) -> void:
	if not controller.is_active(): return
	match id:
		0: controller.camera_rig.focus_home()
		1: controller.camera_rig.focus_selection()
		2: controller.camera_rig.reset_view()
		3:
			var settings: Node = get_node("/root/DisplaySettings")
			settings.open_menu()
			settings._tabs.current_tab = settings._control_settings.get_parent().get_index()

func add_plow_extension(control: VBoxContainer) -> void:
	_plow_controls = control
	control.name = "FieldPlow"
	_work_page.add_child(control)

func add_path_extension(control: VBoxContainer) -> void:
	_path_controls = control
	control.name = "LocalFootpath"
	# A four-second section must share a page with its actual pause/cancel
	# controls. Keep one construction owner and put the next action beside it.
	_build_page.add_child(control)
	_build_page.move_child(control, _construction.get_index() + 1)
