extends CanvasLayer
const Trim = preload("res://ui/design/voxel_trim.gd")
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Keys = preload("res://core/input_preferences.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/world_map/atlas_presentation.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
const Profile = preload("res://core/map/minimap_profile.gd")
const ProjectionModel = preload("res://ui/world_map/atlas_chart.gd")
const Raster = preload("res://ui/minimap/minimap_terrain.gd")
const Tracker = preload("res://ui/world_map/exploration_tracker.gd")
const Source = preload("res://ui/world_map/world_map_source.gd")
const Markers = preload("res://ui/minimap/map_markers.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const FitQuery = preload("res://ui/world_map/atlas_fit_query.gd")
const PlaceQuery = preload("res://ui/world_map/atlas_place_query.gd")
const Navigation = preload("res://core/map/navigation_state.gd")
const NavigationPanel = preload("res://ui/world_map/navigation_panel.gd")
const OwnedAnimals = preload("res://ui/minimap/owned_animal_markers.gd")
const AnimalPanel = preload("res://ui/world_map/animal_navigation_panel.gd")
const NavigationView = preload("res://ui/world_map/navigation_presentation.gd")
const RegionalPanel = preload("res://ui/world_map/regional_panel.gd")
const RegionalPlaces = RegionalPanel.Places
var _region: VBoxContainer
var _region_toggle: Button
var _tools: HFlowContainer
var player: Node3D
var lab: Node3D
var tracker: Node
var is_open: bool = false
var _closing: bool = false
var _owns_pause: bool = false
var _previous_mouse: int
var _previous_focus: WeakRef
var projection := ProjectionModel.new()
var terrain := Raster.new(128)
var range_m: float = 192.0
var _places: Array[Dictionary] = []
var _place_offset: int = 0
var _place_total: int = 0
var _place_pager: HBoxContainer
var _place_previous: Button
var _place_next: Button
var _place_page_label: Label
var _place_search: LineEdit
var _search_status: Label
var _place_query := PlaceQuery.new()
var _type_census := PlaceQuery.new()
var _census_record: Dictionary = {}
var _census_revision: int = -1
var _kind: String = ""
var _filters: HFlowContainer
var _info_column: VBoxContainer
var _type_filter: OptionButton
var _fit_query := FitQuery.new()
var _show_info: bool = false
var _info_scroll: ScrollContainer
var _info_detail: Label
var _info_toggle: Button
var _search_delay: float = 0.0
var _search_pending: bool = false
var _show_own: bool = true
var _show_friends: bool = true
var _selected: String = ""
var _small: bool = false
var _show_list: bool = false
var _font_scale: float = 1.0
var _panel: PanelContainer
var _column: VBoxContainer
var _canvas: Control
var _body: HBoxContainer
var _sidebar: VBoxContainer
var _places_header: Label
var _legend: HFlowContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _detail: Label
var _scale_label: Label
var _close: Button
var _places_toggle: Button
var _header: Label
var _help: Label
var _request_delay: float = 0.0
var _request_pending: bool = false
var _rect_pending: bool = false
var _show_navigation: bool = false
var _navigation: VBoxContainer
var _navigation_scroll: ScrollContainer
var _navigation_toggle: Button
var _target_button: Button
var _navigation_message: String = ""
var _show_animals: bool = false
var _animals: VBoxContainer
var _animal_scroll: ScrollContainer
var _animal_toggle: Button
var _animal_refresh: float = 0.0

func _ready() -> void:
	name = "WorldMap"
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"world_map")
	terrain.sample_limit = 256
	tracker = Tracker.new()
	tracker.player = player
	tracker.lab = lab
	add_child(tracker)
	_build()
	_panel.minimum_size_changed.connect(_queue_panel_rect)
	hide()
	get_viewport().size_changed.connect(_layout)
	get_node("/root/SaveGameService").game_loaded.connect(func(_path: String) -> void: close_map())
	get_node("/root/GameState").world_seed_changed.connect(func(_seed: int) -> void: close_map())
	_layout()

func shortcut_text() -> String:
	return Keys.binding_label("open_world_map")

func _build() -> void:
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(Design.INK, 0.94)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	_panel = PanelContainer.new()
	_panel.name = "WorldMapPanel"
	_panel.theme = Style.theme()
	_panel.add_theme_stylebox_override("panel", Trim.frame("map", 16, "normal", 12))
	add_child(_panel)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 12)
	_panel.add_child(_column)
	var header := HBoxContainer.new()
	_column.add_child(header)
	_header = Style.label(header, "Weltkarte", 32)
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.clip_text = true
	_region_toggle = _button(header, "REGION_OPEN", toggle_region, "AtlasRegion")
	_region_toggle.hide()
	_close = _button(header, "Schließen", close_map, "CloseWorldMap")
	_close.tooltip_text = "Karte schließen · Esc"
	var tools_row := HFlowContainer.new()
	_tools = tools_row
	tools_row.add_theme_constant_override("h_separation", 8)
	_column.add_child(tools_row)
	_button(tools_row, "−", func() -> void: zoom(1), "AtlasZoomOut").tooltip_text = "Weiter herauszoomen"
	_button(tools_row, "+", func() -> void: zoom(-1), "AtlasZoomIn").tooltip_text = "Näher heranzoomen"
	_button(tools_row, "Zu mir", focus_player, "AtlasPlayer")
	_button(tools_row, "Erkundetes", fit_explored, "AtlasExplored")
	_info_toggle = _button(tools_row, "ATLAS_INFO", func() -> void: _show_animals = false; _show_navigation = false; _show_info = not _show_info; _layout(), "AtlasInfo")
	_info_toggle.tooltip_text = "ATLAS_INFO_TOOLTIP"
	_places_toggle = _button(tools_row, "Orte", func() -> void: _show_animals = false; _show_navigation = false; _show_info = false; _show_list = not _show_list; _layout(), "AtlasPlaces")
	_navigation_toggle = _button(tools_row, "NAV_WAYPOINTS", toggle_navigation, "AtlasNavigation")
	_animal_toggle = _button(tools_row, "NAV_ANIMALS", toggle_animals, "AtlasAnimals")
	_target_button = _button(tools_row, "NAV_TRACK_SHORT", track_selected, "AtlasTrackSelected")
	_target_button.tooltip_text = "NAV_TRACK_HELP"
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 16)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(_body)
	_canvas = preload("res://ui/world_map/world_map_canvas.gd").new()
	_canvas.name = "AtlasCanvas"
	_canvas.terrain = terrain
	_canvas.custom_minimum_size = Vector2(180, 180)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.tooltip_text = "Linksklick ziehen: Karte verschieben · Mausrad: zoomen\nPfeiltasten: verschieben · + / −: zoomen · Pos1: zu dir"
	_canvas.dragged.connect(_pan_pixels)
	_canvas.zoomed.connect(zoom)
	_canvas.place_selected.connect(select_place)
	_canvas.waypoint_requested.connect(func(point: Vector2) -> void: add_waypoint(projection.address_at(point)))
	_body.add_child(_canvas)
	_sidebar = VBoxContainer.new()
	_sidebar.custom_minimum_size.x = 280
	_body.add_child(_sidebar)
	_places_header = Style.label(_sidebar, "Bekannte Orte", 22)
	_place_search = LineEdit.new()
	_place_search.name = "AtlasPlaceSearch"
	_place_search.placeholder_text = "ATLAS_SEARCH_PLACEHOLDER"
	_place_search.tooltip_text = "ATLAS_SEARCH_TOOLTIP"
	_place_search.clear_button_enabled = true
	_place_search.right_icon = Symbols.texture("search", Design.MUTED, 20)
	_place_search.max_length = 180
	_place_search.custom_minimum_size.y = 44
	_place_search.text_changed.connect(_search_changed)
	_sidebar.add_child(_place_search)
	_search_status = Style.label(_sidebar, "", 16, Style.MUTED)
	_search_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_search_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_search_status.hide()
	_type_filter = OptionButton.new()
	_type_filter.name = "AtlasTypeFilter"
	_type_filter.custom_minimum_size.y = 44
	_type_filter.item_selected.connect(func(index: int) -> void:
		_kind = str(_type_filter.get_item_metadata(index))
		_place_offset = 0
		_selected = ""
		if _small:
			_show_info = false
			_show_list = true
			_layout()
		_refresh_places())
	_filters = HFlowContainer.new()
	var filters: HFlowContainer = _filters
	filters.add_theme_constant_override("h_separation", 8)
	_sidebar.add_child(filters)
	filters.add_child(_type_filter)
	_update_type_filter()

	for own in [true, false]:
		var button := _button(filters, "Eigene" if own else "Freunde", func() -> void: pass, "AtlasOwnFilter" if own else "AtlasFriendFilter")
		button.toggle_mode = true
		button.button_pressed = true
		button.toggled.connect(func(enabled: bool) -> void:
			if own: _show_own = enabled
			else: _show_friends = enabled
			_search_pending = false
			_refresh_places())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_place_pager = HBoxContainer.new()
	_sidebar.add_child(_place_pager)
	_place_previous = _button(_place_pager, "←", func() -> void: _turn_place_page(-1), "AtlasPlacesPrevious")
	_place_page_label = Style.label(_place_pager, "", 18)
	_place_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place_next = _button(_place_pager, "→", func() -> void: _turn_place_page(1), "AtlasPlacesNext")
	_place_previous.tooltip_text = "ATLAS_SEARCH_PREVIOUS"
	_place_next.tooltip_text = "ATLAS_SEARCH_NEXT"
	_place_pager.hide()
	_info_scroll = ScrollContainer.new()
	_info_scroll.name = "AtlasInfoScroll"
	_info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_info_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_info_scroll.follow_focus = true
	_body.add_child(_info_scroll)
	var info := VBoxContainer.new()
	_info_column = info
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_scroll.add_child(info)
	Style.label(info, "ATLAS_LEGEND", 22)
	var legend := HFlowContainer.new()
	_legend = legend
	legend.add_theme_constant_override("h_separation", 16)
	info.add_child(legend)
	for pair in [["nest", "ATLAS_TYPE_NEST"], ["home", "ATLAS_TYPE_HOME"], ["friend_habitat", "ATLAS_TYPE_HABITAT"], ["friend_nest", "ATLAS_TYPE_FRIEND_NEST"]]:
		var row := HBoxContainer.new()
		legend.add_child(row)
		var icon := Control.new()
		icon.custom_minimum_size = Vector2(24, 28)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		icon.draw.connect(func() -> void: Markers.draw_place(icon, icon.size * 0.5, pair[0]))
		Style.label(row, pair[1], 18)
	Style.paragraph(info, "ATLAS_LEGEND_GROUND", 18)
	_info_detail = Style.paragraph(info, "", 18)
	_info_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_navigation = NavigationPanel.new()
	_navigation_scroll = ScrollContainer.new()
	_navigation_scroll.name = "AtlasNavigationScroll"
	_navigation_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_navigation_scroll.follow_focus = true
	_navigation_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_navigation_scroll)
	_navigation_scroll.add_child(_navigation)
	_navigation.add_here.connect(func() -> void:
		var explorers: Array = tracker.snapshot.get("explorers", [])
		add_waypoint(explorers[0] if not explorers.is_empty() else tracker.snapshot.get("address", {})))
	_navigation.add_center.connect(func() -> void: add_waypoint(projection.address_at(projection.center)))
	_navigation.selected.connect(select_waypoint)
	_navigation.rename_requested.connect(func(id: String, title: String) -> void:
		_edit_navigation(func(body: Dictionary) -> bool: return Navigation.rename(body, id, title)))
	_navigation.removed.connect(func(id: String) -> void:
		if _edit_navigation(func(body: Dictionary) -> bool: return Navigation.remove(body, id)):
			if _selected == id: _selected = ""
			_refresh_canvas_places())
	_navigation.tracked.connect(func(id: String) -> void:
		_edit_navigation(func(body: Dictionary) -> bool: return Navigation.track(body, id, "waypoint", tracker.atlas)))
	_navigation.stopped.connect(func() -> void:
		_edit_navigation(func(body: Dictionary) -> bool: return Navigation.clear_target(body)))
	_animals = AnimalPanel.new()
	_animal_scroll = ScrollContainer.new()
	_animal_scroll.name = "AtlasAnimalScroll"
	_animal_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_animal_scroll.follow_focus = true
	_animal_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_animal_scroll)
	_animal_scroll.add_child(_animals)
	_animals.selected.connect(select_animal)
	_animals.tracked.connect(func(id: String) -> void:
		_edit_navigation(func(body: Dictionary) -> bool: return Navigation.track(body, id, "owned_animal", tracker.atlas, _owned_animals())))
	_animals.stopped.connect(func() -> void:
		_edit_navigation(func(body: Dictionary) -> bool: return Navigation.clear_target(body)))
	_scale_label = Style.label(_column, "", 18, Style.MUTED)
	_detail = Style.paragraph(_column, "Dunkle Flächen sind noch nicht erkundet.", 18)
	_detail.max_lines_visible = 2
	_detail.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_scale_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_help = Style.label(_column, "Ziehen: verschieben · Mausrad: zoomen · Ortsname: Karte zentrieren", 16, Style.MUTED)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_region = RegionalPanel.new()
	_region.hide()
	_column.add_child(_region)
	_region.manage.connect(_manage_region)
	_region.navigate.connect(_track_region)

func _button(parent: Node, text: String, action: Callable, id: String = "") -> Button:
	var button := Button.new()
	button.text = text
	if not id.is_empty(): button.name = id
	button.custom_minimum_size = Vector2(44, 44)
	var symbol: String = str({"CloseWorldMap": "close", "AtlasPlayer": "pin", "AtlasExplored": "map", "AtlasPlaces": "pin", "AtlasOwnFilter": "tribe", "AtlasFriendFilter": "social"}.get(id, ""))
	if not symbol.is_empty(): Symbols.apply(button, symbol, 20)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func open_map() -> bool:
	if is_open or _closing or get_tree().paused: return false
	# Opening consumes the tracker's latest standing-ground snapshot; the map
	# never invokes the exploration writer as an input side effect.
	if tracker.snapshot.is_empty() or tracker.atlas.data.is_empty():
		if not tracker.problem.is_empty():
			if is_instance_valid(lab): lab.status.text = Presentation.problem_text(tracker.problem_code)
			elif is_instance_valid(player) and player.has_method("show_gameplay_message"): player.show_gameplay_message(Presentation.problem_text(tracker.problem_code))
		return false
	var data: Dictionary = tracker.snapshot
	if not projection.configure(data.address, float(data.body_radius)): return false
	_region_toggle.visible = not _regional_rows().is_empty()
	_previous_mouse = Input.mouse_mode
	_previous_focus = weakref(get_viewport().gui_get_focus_owner())
	_owns_pause = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	is_open = true
	show()
	_show_list = false
	_show_info = false
	_show_navigation = false
	_show_animals = false
	_navigation_message = ""
	_kind = ""
	_census_record = {}
	_census_revision = -1
	_ensure_type_census()
	_selected = ""
	_place_offset = 0
	_place_search.text = ""
	_search_pending = false
	_place_query.cancel()
	range_m = Profile.for_phase(int(data.phase)).radius_m * 3.0
	terrain.reset()
	_request_delay = 0
	projection.center = projection.project(data.explorers[0] if not data.explorers.is_empty() else data.address)
	_refresh_places()
	_request()
	_layout()
	_canvas.grab_focus()
	return true

func close_map() -> void:
	if not is_open: return
	is_open = false
	_region.hide()
	_region.clear()
	_search_pending = false
	_place_query.cancel()
	_type_census.cancel()
	_census_record = {}
	_census_revision = -1
	_fit_query.cancel()
	_closing = true
	hide()
	_canvas.cancel_drag()
	terrain.reset()
	_release_later()

func _release_later() -> void:
	await get_tree().process_frame
	if not is_inside_tree(): return
	_closing = false
	_release_pause()
	var previous: Object = _previous_focus.get_ref() if _previous_focus != null else null
	if previous is Control and previous.is_visible_in_tree(): previous.grab_focus()

func _release_pause() -> void:
	if not _owns_pause: return
	_owns_pause = false
	if get_tree() != null: get_tree().paused = false
	Input.mouse_mode = _previous_mouse

func _exit_tree() -> void:
	_type_census.cancel()
	_fit_query.cancel()
	_place_query.cancel()
	_release_pause()

func _input(event: InputEvent) -> void:
	if _closing: get_viewport().set_input_as_handled(); return
	if not is_open or not event is InputEventKey: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if _region.visible:
		if event.pressed and not event.echo and (key == KEY_ESCAPE or Keys.menu_event(event, "open_world_map")):
			if key == KEY_ESCAPE: toggle_region()
			else: close_map()
			get_viewport().set_input_as_handled()
		return
	if _place_search.has_focus() or _navigation.editing_name():
		# Let the LineEdit receive letters (including M), arrows, clipboard and
		# selection shortcuts. Escape first leaves text input; then closes the map.
		if event.pressed and not event.echo and key == KEY_ESCAPE:
			_canvas.grab_focus() if _canvas.is_visible_in_tree() else _places_toggle.grab_focus()
			get_viewport().set_input_as_handled()
		return
	if event.pressed and not event.echo and key == KEY_F and (event.ctrl_pressed or event.meta_pressed):
		_show_animals = false
		_show_navigation = false
		_show_info = false
		_show_list = true
		_layout()
		_place_search.grab_focus()
		get_viewport().set_input_as_handled()
		return
	if event.pressed and not event.echo:
		if Keys.menu_event(event, "open_world_map"):
			close_map()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_ESCAPE and _show_info:
			_show_info = false
			_layout()
			_canvas.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_ESCAPE and (_show_navigation or _show_animals):
			_show_navigation = false
			_show_animals = false
			_layout()
			_canvas.grab_focus()
			get_viewport().set_input_as_handled()
			return
		var focused: Control = get_viewport().gui_get_focus_owner()
		if focused != _canvas and key in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_HOME]: return
		match key:
			KEY_ESCAPE: close_map()
			KEY_PLUS, KEY_EQUAL, KEY_KP_ADD: zoom(-1)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom(1)
			KEY_HOME: focus_player()
			KEY_LEFT: _pan_pixels(Vector2(64, 0))
			KEY_RIGHT: _pan_pixels(Vector2(-64, 0))
			KEY_UP: _pan_pixels(Vector2(0, 64))
			KEY_DOWN: _pan_pixels(Vector2(0, -64))
	if key not in [KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]: get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and Keys.menu_event(event, "open_world_map"):
		if open_map(): get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not is_open: return
	if tracker.snapshot.is_empty() or tracker.atlas.data.is_empty() or tracker.atlas.data.body_id != projection.local.body_id:
		close_map()
		return
	if _region.visible:
		if not _region.matches(_navigation_body(), _campaign_id()): close_map()
		return
	_animal_refresh -= delta
	if _animal_refresh <= 0.0:
		_animal_refresh = 0.5
		_refresh_canvas_places()
		_refresh_description()
	if _type_census.active:
		_type_census.step()
		if not _type_census.active: _update_type_filter()
	if _fit_query.active:
		_fit_query.step()
		if not _fit_query.active and not _fit_query.failed and not _fit_query.invalidated:
			_apply_fit(_fit_query.bounds)
	if _search_pending:
		_search_delay -= delta
		if _search_delay <= 0.0:
			_search_pending = false
			_refresh_places()
	elif _place_query.active:
		_place_query.step()
		if not _place_query.active: _finish_search()
		else: _update_search_status()
	_request_delay -= delta
	if _request_pending and _request_delay <= 0.0:
		_request_pending = false
		_request_delay = 0.08
		terrain.request(projection.center, range_m, _sample)
	terrain.step_work()
	if not tracker.problem.is_empty():
		_detail.text = Presentation.problem_text(tracker.problem_code)
		_info_detail.text = _detail.text
	_canvas.queue_redraw()

func _sample(point: Vector2) -> Color:
	var address: Dictionary = projection.address_at(point)
	if address.is_empty() or not tracker.atlas.known(address): return Style.INK
	return tracker.snapshot.sample.call(address)

func _request() -> void:
	projection.center = projection.clamp_center(projection.center)
	_request_pending = true
	_canvas.explorers.clear()
	for address: Dictionary in tracker.snapshot.get("explorers", []): _canvas.explorers.append(projection.project(address))
	_refresh_canvas_places()
	_refresh_description()

func zoom(direction: int, screen_point: Vector2 = Vector2(INF, INF)) -> void:
	if not is_open: return
	_fit_query.cancel()
	var previous: float = range_m
	var maximum: float = PI * projection.radius if projection.radius > 0 else 1048576.0
	range_m = clampf(range_m * pow(1.5, direction), 48.0, maximum)
	if screen_point.is_finite() and minf(_canvas.size.x, _canvas.size.y) > 0:
		projection.center += (screen_point - _canvas.size * 0.5) / minf(_canvas.size.x, _canvas.size.y) * 2.0 * (previous - range_m)
	_request()

func _pan_pixels(delta: Vector2) -> void:
	_fit_query.cancel()
	if minf(_canvas.size.x, _canvas.size.y) <= 0: return
	projection.center -= delta / minf(_canvas.size.x, _canvas.size.y) * 2.0 * range_m
	_request()

func focus_player() -> void:
	_fit_query.cancel()
	_show_info = false
	_show_navigation = false
	_show_animals = false
	if tracker.snapshot.is_empty(): return
	var explorers: Array = tracker.snapshot.get("explorers", [])
	projection.center = projection.project(explorers[0] if not explorers.is_empty() else tracker.snapshot.address)
	_show_list = false
	_request()
	_layout()

func fit_explored() -> void:
	if not is_open: return
	_show_info = false
	if projection.local.mode == Cube.MODE:
		_fit_query.begin(tracker.atlas)
		_fit_query.step()
		if not _fit_query.active and not _fit_query.failed: _apply_fit(_fit_query.bounds)
		return
	var extent: Array = tracker.atlas.explored_extent()
	if extent.is_empty(): focus_player(); return
	var origin: Array = projection.local.origin.position
	_apply_fit(Rect2(Vector2(extent[0] - origin[0], extent[1] - origin[2]), Vector2(extent[2] - extent[0], extent[3] - extent[1])))

func _apply_fit(bounds: Rect2) -> void:
	if not bounds.position.is_finite(): focus_player(); return
	projection.center = projection.clamp_center(bounds.get_center())
	var maximum: float = PI * projection.radius if projection.radius > 0 else 1048576.0
	range_m = clampf(maxf(maxf(bounds.size.x, bounds.size.y) * 0.6, 64.0), 48.0, maximum)
	_show_list = false
	_request()
	_layout()

func _saved_place_visible(place: Dictionary) -> bool:
	return Source.place_is_visible(place, tracker.atlas.data.body_id, get_tree()) and (place.own or tracker.atlas.known(place.address))

func _update_type_filter() -> void:
	_type_filter.clear()
	_type_filter.add_item(Presentation.type_name(""))
	_type_filter.set_item_metadata(0, "")
	for kind: String in Presentation.TYPE_KEYS:
		if _type_census.failed or _type_census.invalidated or int(_type_census.counts.get(kind, 0)) == 0: continue
		_type_filter.add_item(Presentation.type_name(kind) + " (%d)" % _type_census.counts[kind])
		_type_filter.set_item_metadata(_type_filter.item_count - 1, kind)
		if kind == _kind: _type_filter.select(_type_filter.item_count - 1)
	_type_filter.disabled = _type_census.active or _type_census.failed or _type_census.invalidated

func _ensure_type_census() -> void:
	# Gameplay is paused for this map session. Visibility is recaptured on open;
	# paging/filtering need no rescan of the same authoritative atlas revision.
	if is_same(_census_record, tracker.atlas.data) and _census_revision == tracker.atlas.revision and not _type_census.failed and not _type_census.invalidated: return
	_type_census.begin_census(tracker.atlas, _saved_place_visible)
	_census_record = tracker.atlas.data
	_census_revision = tracker.atlas.revision
	_update_type_filter()

func _refresh_places() -> void:
	_search_pending = false
	_place_query.cancel()
	_ensure_type_census()
	# Default paging has the same visibility gate as filtered paging. Raw
	# archive totals/pages must not disclose hidden or no-longer-friendly places.
	_start_search()

func _render_places() -> void:
	for child in _list.get_children(): _list.remove_child(child); child.queue_free()
	var shown: int = 0
	for place: Dictionary in _places:
		if not _place_visible(place): continue
		shown += 1
		var button := _button(_list, Presentation.place_name(place), func() -> void: select_place(place.id))
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		button.set_meta("atlas_place_id", place.id)
		var symbol: String = str({"nest": "nest", "home": "house", "friend_habitat": "social"}.get(place.kind, ""))
		if not symbol.is_empty(): Symbols.apply(button, symbol, 20)
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_pressed = place.id == _selected
		button.tooltip_text = Presentation.place_name(place)
	if shown == 0 and not _uses_place_query(): Style.paragraph(_list, "Hier erscheinen deine Nester und bekannte Orte befreundeter Kreaturen.", 18)
	_refresh_canvas_places()
	_refresh_description()

func _uses_place_query() -> bool:
	return true

func _search_changed(_value: String) -> void:
	_place_offset = 0
	_selected = ""
	_place_query.cancel()
	_places.clear()
	_render_places()
	_scroll.scroll_vertical = 0
	_search_pending = true
	_search_delay = 0.18
	_place_previous.disabled = true
	_place_next.disabled = true
	_search_status.text = Text.text("ATLAS_SEARCH_WAITING")
	_search_status.show()

func _start_search() -> void:
	_places.clear()
	_place_query.begin(tracker.atlas, _place_search.text, _show_own, _show_friends, _place_offset,
		_saved_place_visible, Presentation.place_name, _kind)
	_place_previous.disabled = true
	_place_next.disabled = true
	_place_pager.visible = _place_offset > 0
	_render_places()
	# Tiny registers finish immediately; large ones resume with the same bounded
	# amount of work in _process, which also runs while the atlas owns the pause.
	_place_query.step()
	if not _place_query.active: _finish_search()
	else: _update_search_status()

func _finish_search() -> void:
	if _place_query.invalidated:
		close_map()
		return
	if not _place_query.failed and _place_query.results.is_empty() and _place_offset > 0:
		# A narrower filter may have fewer pages; find the last available page.
		_place_offset = maxi(0, floori(float(_place_query.matched - 1) / PlaceQuery.PAGE_SIZE)) * PlaceQuery.PAGE_SIZE
		_start_search()
		return
	_places.assign(_place_query.results)
	_place_previous.disabled = _place_offset <= 0 or _place_query.failed
	_place_next.disabled = not _place_query.has_next or _place_query.failed
	_place_pager.visible = not _place_query.failed and (_place_offset > 0 or _place_query.has_next)
	_place_page_label.text = Text.format_text("ATLAS_SEARCH_PAGE", {"page": _place_offset / PlaceQuery.PAGE_SIZE + 1})
	_render_places()
	_update_search_status()
	_layout()

func _update_search_status() -> void:
	_search_status.show()
	if _place_query.failed:
		_search_status.text = Text.text("ATLAS_SEARCH_FAILED")
	elif _place_query.active:
		_search_status.text = Text.text("ATLAS_SEARCH_WAITING")
	elif _places.is_empty():
		_search_status.text = Text.text("ATLAS_SEARCH_NO_RESULTS")
	else:
		_search_status.text = Text.format_text("ATLAS_SEARCH_RESULTS", {"count": _places.size()})

func _turn_place_page(direction: int) -> void:
	if _search_pending or _place_query.active: return
	if (direction > 0 and not _place_query.has_next) or (direction < 0 and _place_offset == 0): return
	_place_offset = maxi(0, _place_offset + direction * PlaceQuery.PAGE_SIZE)
	_scroll.scroll_vertical = 0
	_refresh_places()

func _place_visible(place: Dictionary) -> bool:
	return (_show_own if place.own else _show_friends) and (_kind.is_empty() or place.kind == _kind)

func _refresh_canvas_places() -> void:
	_canvas.places.clear()
	for place: Dictionary in _places:
		if not _place_visible(place): continue
		var copy: Dictionary = place.duplicate()
		copy["position"] = projection.project(place.address)
		copy["display_name"] = Presentation.place_name(place)
		_canvas.places.append(copy)
	if _show_own:
		for point: Dictionary in Navigation.view(_navigation_body()).get("waypoints", {}).values():
			var copy: Dictionary = point.duplicate()
			copy["position"] = projection.project(point.address)
			copy["display_name"] = point.name
			_canvas.places.append(copy)
		for animal: Dictionary in _owned_animals():
			var copy: Dictionary = animal.duplicate()
			copy["position"] = projection.project(animal.address)
			copy["display_name"] = NavigationView.name_of(animal)
			_canvas.places.append(copy)
	_canvas.selected_id = _selected
	_canvas.queue_redraw()

func select_place(id: String) -> void:
	if Navigation.view(_navigation_body()).get("waypoints", {}).has(id):
		select_waypoint(id)
		return
	if not Navigation.animal(_navigation_body(), id, _owned_animals()).is_empty():
		select_animal(id)
		return
	_fit_query.cancel()
	_show_info = false
	for place: Dictionary in _places:
		if place.id != id: continue
		_selected = id
		projection.center = projection.project(place.address)
		_show_list = false
		_render_places()
		_request()
		_layout()
		_canvas.grab_focus()
		return

func _navigation_body() -> Dictionary:
	if is_instance_valid(lab): return {}
	var body: Dictionary = get_node("/root/GameState").get_current_body_record()
	return body if body.get("id") == tracker.atlas.data.get("body_id") else {}

func _campaign_id() -> String:
	return str(get_node("/root/GameState").campaign.data.get("id", ""))

func _regional_rows() -> Array[Dictionary]:
	var tribe: Node = get_tree().get_first_node_in_group(&"tribe_controller")
	var body: Dictionary = _navigation_body()
	if tribe == null or body.is_empty() or not tribe.has_loaded_village() or not is_same(tribe.body(), body): return []
	return RegionalPlaces.read(body, get_node("/root/GameState").campaign.data)

func toggle_region() -> void:
	if not is_open: return
	if _region.visible:
		_region.hide()
		_region.clear()
		_layout()
		_region_toggle.grab_focus()
		return
	var places: Array[Dictionary] = _regional_rows()
	if places.is_empty(): return
	_canvas.cancel_drag()
	_region.show()
	_layout()
	_region.begin(places, _navigation_body(), _campaign_id(), tracker)

func _current_region_place(row: Dictionary) -> bool:
	if not is_open or not _region.visible or not _region.matches(_navigation_body(), _campaign_id()): return false
	for actual: Dictionary in _regional_rows():
		if actual.id == row.id: return actual == row
	return false

func _track_region(row: Dictionary) -> void:
	if not _current_region_place(row): return
	_edit_navigation(func(body: Dictionary) -> bool: return RegionalPlaces.track(body, row, tracker.atlas))
	_region.feedback(_navigation_message)

func _manage_region(row: Dictionary, resource: String) -> void:
	if not _current_region_place(row): return
	var tribe: Node = get_tree().get_first_node_in_group(&"tribe_controller")
	if tribe.settlements.busy or not tribe.placement.is_empty() or tribe.gathering_pending or tribe.panel.confirmation_open:
		_region.feedback("SETTLEMENT_NOT_READY")
		return
	var campaign: String = _campaign_id()
	var body: Dictionary = tribe.body()
	var selected: String = RegionalPlaces.Sites.selected_id(body)
	# Let the map release its pause and consume the original mouse event.
	# Switching sites is the existing saved transaction with its own pause.
	close_map()
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(tribe) or not tribe.is_inside_tree() or not tribe.is_active(): return
	if _campaign_id() != campaign or not is_same(tribe.body(), body) or selected != RegionalPlaces.Sites.selected_id(body): return
	if not tribe.placement.is_empty() or tribe.gathering_pending or tribe.settlements.busy: return
	var destination: String = row.manager if resource.is_empty() else selected
	if selected != destination and not await tribe.settlements.select(destination): return
	if not is_instance_valid(tribe) or not tribe.is_inside_tree() or not tribe.is_active(): return
	if _campaign_id() != campaign or not is_same(tribe.body(), body) or RegionalPlaces.Sites.selected_id(body) != destination: return
	var neighbor: bool = row.kind == "neighbor"
	if neighbor and tribe.neighbors.data().get("id") != row.id: return
	tribe.neighbors.focus(not neighbor)
	tribe.panel.open_regional_place(neighbor, row.manager, resource)

func toggle_navigation() -> void:
	_show_animals = false
	_show_navigation = not _show_navigation
	_show_info = false
	_show_list = false
	_refresh_description()
	_layout()

func _owned_animals() -> Array[Dictionary]:
	var body: Dictionary = _navigation_body()
	if body.is_empty(): return []
	return OwnedAnimals.collect(body, str(get_node("/root/GameState").campaign.data.player_faction_id), get_tree())

func toggle_animals() -> void:
	_show_animals = not _show_animals
	_show_navigation = false
	_show_info = false
	_show_list = false
	_refresh_description()
	_layout()

func select_animal(id: String) -> void:
	var point: Dictionary = Navigation.animal(_navigation_body(), id, _owned_animals())
	if point.is_empty(): return
	_fit_query.cancel()
	_selected = id
	_animals.selected_id = id
	projection.center = projection.project(point.address)
	_show_animals = true
	_show_navigation = false
	_show_info = false
	_show_list = false
	_navigation_message = ""
	_request()
	_layout()

func add_waypoint(address: Dictionary) -> void:
	var body: Dictionary = _navigation_body()
	if body.is_empty(): return
	if not tracker.atlas.known(address):
		_navigation_message = "NAV_UNKNOWN"
		_refresh_description()
		return
	var next: int = int(Navigation.view(body).get("next_id", 1))
	var title: String = Text.format_text("NAV_DEFAULT_NAME", {"number": next})
	var added: String = ""
	var outcome: Dictionary = {}
	if not _edit_navigation(func(value: Dictionary) -> bool:
		outcome.id = Navigation.add(value, address, title, tracker.atlas)
		return not str(outcome.id).is_empty()): return
	added = outcome.id
	_show_navigation = true
	_show_animals = false
	_show_info = false
	_show_list = false
	select_waypoint(added)

func select_waypoint(id: String) -> void:
	var point: Dictionary = Navigation.view(_navigation_body()).get("waypoints", {}).get(id, {})
	if point.is_empty(): return
	_fit_query.cancel()
	_selected = id
	_navigation.select_waypoint(id)
	projection.center = projection.project(point.address)
	_navigation_message = ""
	_request()
	_layout()

func track_selected() -> void:
	if _selected.is_empty(): return
	var kind: String = "waypoint" if Navigation.view(_navigation_body()).get("waypoints", {}).has(_selected) else "place"
	var animals: Array[Dictionary] = _owned_animals()
	if not Navigation.animal(_navigation_body(), _selected, animals).is_empty(): kind = "owned_animal"
	if kind == "place":
		var point: Dictionary = tracker.atlas.get_place(_selected)
		if point.is_empty() or not _saved_place_visible(point): return
	_edit_navigation(func(body: Dictionary) -> bool: return Navigation.track(body, _selected, kind, tracker.atlas, animals))

func _edit_navigation(edit: Callable) -> bool:
	var body: Dictionary = _navigation_body()
	if not is_open or body.is_empty(): return false
	var had_record: bool = body.has(Navigation.FIELD)
	var before: Dictionary = Navigation.view(body).duplicate(true)
	if not edit.call(body):
		_navigation_message = "NAV_CHANGE_FAILED"
		_refresh_description()
		return false
	if not get_node("/root/SaveGameService").save_now():
		if had_record: body[Navigation.FIELD] = before
		else: body.erase(Navigation.FIELD)
		_navigation_message = "NAV_SAVE_FAILED"
		_refresh_description()
		_refresh_canvas_places()
		return false
	_navigation_message = ""
	_refresh_description()
	_refresh_canvas_places()
	return true

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_inside_tree() and not is_queued_for_deletion():
		call_deferred("_refresh_language")

func _refresh_language() -> void:
	# A locale refresh queued in the old scene can outlive its tree membership.
	if not is_inside_tree() or is_queued_for_deletion(): return
	# Do not rebuild the list or request new terrain: selection, focus, scroll,
	# projection and the exploration record all belong to the existing session.
	if not is_instance_valid(_panel) or not is_instance_valid(tracker): return
	_region.refresh()
	_update_type_filter()
	if is_open and not _place_search.text.strip_edges().is_empty():
		# Built-in names change language; keep the term and map position, but
		# recompute membership. Player-authored names stay verbatim.
		_search_pending = false
		_refresh_places()
		return
	var labels: Dictionary = {}
	for place: Dictionary in _places: labels[place.id] = Presentation.place_name(place)
	for child: Node in _list.get_children():
		if child is Button and child.has_meta("atlas_place_id"):
			child.text = labels.get(child.get_meta("atlas_place_id"), child.text)
			child.tooltip_text = child.text
	_refresh_canvas_places()
	_refresh_description()
	if _uses_place_query(): _update_search_status()
	_layout()

func _refresh_description() -> void:
	_scale_label.text = Presentation.scale_text(range_m * 2.0, projection.local.mode == Cube.MODE)
	var selected: Dictionary = {}
	for place: Dictionary in _places:
		if place.id == _selected:
			selected = place
			break
	var body: Dictionary = _navigation_body()
	var animals: Array[Dictionary] = _owned_animals()
	if selected.is_empty(): selected = Navigation.view(body).get("waypoints", {}).get(_selected, {})
	if selected.is_empty(): selected = Navigation.animal(body, _selected, animals)
	_detail.text = Presentation.detail_text(selected, tracker.atlas.full)
	if selected.get("kind") == "owned_animal": _detail.text = NavigationView.animal_detail(selected, NavigationView.origin(tracker.snapshot), projection.radius)
	if not _navigation_message.is_empty(): _detail.text = Text.text(_navigation_message)
	_detail.tooltip_text = _detail.text
	_info_detail.text = _detail.text
	var target: Dictionary = Navigation.target(body, tracker.atlas, animals)
	if not target.is_empty() and not target.get("own", false) and not _saved_place_visible(target): target = {}
	var title: String = NavigationView.name_of(target)
	if target.is_empty() and Navigation.view(body).get("target", {}).get("kind") == "owned_animal": title = Text.text("NAV_ANIMAL_UNAVAILABLE")
	var editable: bool = not body.is_empty() and Navigation.validate(body).is_empty()
	var message: String = Text.text(_navigation_message) if not _navigation_message.is_empty() else ""
	_navigation.refresh(body, title, editable, message)
	_animals.refresh(body, animals, NavigationView.origin(tracker.snapshot), projection.radius, title, editable, message)
	_navigation_toggle.disabled = body.is_empty()
	_animal_toggle.disabled = body.is_empty()
	_target_button.disabled = body.is_empty() or selected.is_empty()
	var target_kind: String = "waypoint" if Navigation.view(body).get("waypoints", {}).has(_selected) else "place"
	if selected.get("kind") == "owned_animal": target_kind = "owned_animal"
	_target_button.disabled = _target_button.disabled or Navigation.view(body).get("target", {}) == {"kind": target_kind, "id": _selected}
	_navigation_toggle.text = "NAV_BACK_TO_MAP" if _show_navigation else "NAV_WAYPOINTS"
	_animal_toggle.text = "NAV_BACK_TO_MAP" if _show_animals else "NAV_ANIMALS"

func _layout() -> void:
	if _panel == null: return
	var logical: Vector2 = get_viewport().get_visible_rect().size
	var factor: float = logical.x / maxf(float(get_window().size.x), 1.0)
	transform = Transform2D(0.0, Vector2.ONE * factor, 0.0, Vector2.ZERO)
	var pixels: Vector2 = logical / factor
	_font_scale = clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)
	_panel.theme.default_font_size = roundi(20 * _font_scale)
	_canvas.ui_scale = _font_scale
	_scale_contents(_panel)
	_region.layout(minf(pixels.x * 0.94, 1600) - 36, _font_scale)
	var compact_title: bool = pixels.x < 860 * _font_scale
	_header.text = ("REGION_OPEN" if compact_title else "REGION_TITLE") if _region.visible else "Weltkarte"
	_region_toggle.text = "ATLAS_INFO_BACK" if _region.visible else "REGION_OPEN"
	_tools.visible = not _region.visible
	_body.visible = not _region.visible
	_small = pixels.x < 1100 or _font_scale >= 1.5
	# Compact search keeps a complete result and both paging controls visible.
	# Filters remain keyboard/mouse reachable in the scrollable legend drawer.
	var filter_parent: VBoxContainer = _info_column if _small else _sidebar
	if _filters.get_parent() != filter_parent:
		_filters.reparent(filter_parent, false)
		filter_parent.move_child(_filters, 1 if _small else 3)
	_info_scroll.visible = _show_info and not _show_navigation and not _show_animals
	_sidebar.visible = not _show_info and not _show_navigation and not _show_animals and (not _small or _show_list)
	_canvas.visible = not _show_info and (not _small or (not _show_list and not _show_navigation and not _show_animals))
	_navigation_scroll.visible = _show_navigation
	_navigation_scroll.custom_minimum_size.x = 0 if _small else 320
	_navigation_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _small else Control.SIZE_FILL
	_animal_scroll.visible = _show_animals
	_animal_scroll.custom_minimum_size.x = 0 if _small else 320
	_animal_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _small else Control.SIZE_FILL
	_sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _small else Control.SIZE_FILL
	_sidebar.custom_minimum_size.x = 0 if _small else 280
	_places_toggle.visible = _small
	# Paging and language changes keep at least one full place action reachable.
	var compact_places: bool = _small and _show_list
	_places_header.visible = not compact_places
	_legend.visible = true
	# Desktop sidebars also need one complete action when scaled filters and
	# the toolbar wrap. Let the panel minimum preserve that usable list row.
	_scroll.custom_minimum_size.y = 44 * _font_scale
	_scale_label.visible = not compact_places
	_detail.visible = not compact_places and not _show_info and not _show_navigation and not _show_animals
	_info_toggle.text = "ATLAS_INFO_BACK" if _show_info else "ATLAS_INFO"
	_places_toggle.text = "Zur Karte" if _show_list else "Orte"
	_help.visible = pixels.y >= 720 and not compact_places and not _show_info and not _show_navigation and not _show_animals
	if _region.visible:
		_scale_label.hide()
		_detail.hide()
		_help.hide()
	_panel.size = Vector2(minf(pixels.x * 0.94, 1600), pixels.y * 0.92)
	_panel.position = (pixels - _panel.size) * 0.5
	# Container minimum sizes settle after visibility/font changes. Recenter once
	# they have propagated instead of keeping the old, larger panel's origin.
	_queue_panel_rect()

func _queue_panel_rect() -> void:
	if _rect_pending: return
	_rect_pending = true
	call_deferred("_settle_panel_rect")

func _settle_panel_rect() -> void:
	_rect_pending = false
	if not is_instance_valid(_panel): return
	var logical: Vector2 = get_viewport().get_visible_rect().size
	var factor: float = logical.x / maxf(float(get_window().size.x), 1.0)
	transform = Transform2D(0.0, Vector2.ONE * factor, 0.0, Vector2.ZERO)
	var pixels: Vector2 = logical / factor
	_panel.size = Vector2(minf(pixels.x * 0.94, 1600), pixels.y * 0.92)
	_panel.position = (pixels - _panel.size) * 0.5

func _scale_contents(node: Node) -> void:
	if node is Label:
		if not node.has_meta("atlas_font_base"): node.set_meta("atlas_font_base", node.get_theme_font_size("font_size"))
		node.add_theme_font_size_override("font_size", roundi(float(node.get_meta("atlas_font_base")) * _font_scale))
	elif node is Button or node is LineEdit:
		node.custom_minimum_size.y = 44 * _font_scale
	for child in node.get_children(): _scale_contents(child)
