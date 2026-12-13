extends CanvasLayer
## One HUD for all phases and surface modes. Source adapters provide addresses;
## profile chooses range; the projection/raster and controls are shared.
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Profile = preload("res://core/map/minimap_profile.gd")
const MapProjection = preload("res://core/map/surface_map_projection.gd")
const Terrain = preload("res://ui/minimap/minimap_terrain.gd")
const Source = preload("res://ui/minimap/minimap_source.gd")
const MapCanvas = preload("res://ui/minimap/minimap_canvas.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Style = preload("res://ui/progression_style.gd")
const Navigation = preload("res://core/map/navigation_state.gd")
const OwnedAnimals = preload("res://ui/minimap/owned_animal_markers.gd")
const MapText = preload("res://ui/world_map/atlas_presentation.gd")
const PlaceSource = preload("res://ui/world_map/world_map_source.gd")
const Text = preload("res://core/localization/ui_text.gd")
const NavigationView = preload("res://ui/world_map/navigation_presentation.gd")
var atlas_window: CanvasLayer
var _atlas_button: Button
var player: Node3D
var lab: Node3D
var snapshot_provider: Callable
var projection := MapProjection.new()
var terrain := Terrain.new()
var zoom_index: int = 1
var phase: int = -1
var range_m: float = 64.0
var _snapshot: Dictionary = {}
var _context_id: String = ""
var _timer: float = 0.0
var _sample_address: Callable
var _panel: PanelContainer
var _map: Control
var _title: Label
var _scale_label: Label
var _status: Label
var _minus: Button
var _plus: Button
var _reset: Button
var _camera_controls: HBoxContainer
var _pending_reset: bool = true
var _physical_size := Vector2.ZERO
var _layout_inputs: Array = []
var _navigation_label: Button

func _ready() -> void:
	name = "MinimapHUD"
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(&"minimap_hud")
	_build()
	atlas_window = preload("res://ui/world_map/world_map_panel.gd").new()
	atlas_window.player = player
	atlas_window.lab = lab
	add_child(atlas_window)
	var state := get_node("/root/GameState")
	state.phase_changed.connect(invalidate)
	state.world_seed_changed.connect(invalidate)
	get_node("/root/SaveGameService").game_loaded.connect(invalidate)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_update_snapshot()

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "MinimapPanel"
	_panel.add_to_group(&"hud_world_mask")
	_panel.theme = Design.theme()
	var clear := StyleBoxEmpty.new()
	clear.set_content_margin_all(9)
	_panel.add_theme_stylebox_override("panel", clear)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var column := Style.column(_panel, 4)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = Style.label("Umgebung", 14, Style.SOCIAL)
	column.add_child(_title)
	_title.hide()
	_map = MapCanvas.new()
	_map.name = "TerrainMap"
	_map.terrain = terrain
	_map.heading_requested.connect(_face_heading)
	column.add_child(_map)
	_camera_controls = HBoxContainer.new()
	_camera_controls.name = "TribeMapCameraControls"
	_camera_controls.add_theme_constant_override("separation", 4)
	column.add_child(_camera_controls)
	for item: Dictionary in [
		{"icon": "⌖", "key": "TRIBE_MAP_CENTER", "yaw": 0.0, "tilt": 0.0, "center": true},
		{"icon": "↶", "key": "TRIBE_MAP_TURN_LEFT", "yaw": -15.0, "tilt": 0.0},
		{"icon": "↷", "key": "TRIBE_MAP_TURN_RIGHT", "yaw": 15.0, "tilt": 0.0},
		{"icon": "↘", "key": "TRIBE_MAP_TILT_LOW", "yaw": 0.0, "tilt": -10.0},
		{"icon": "↗", "key": "TRIBE_MAP_TILT_HIGH", "yaw": 0.0, "tilt": 10.0}]:
		var button := _button(item.icon, _camera_action.bind(item))
		button.name = item.key
		if item.get("center", false):
			# The old crosshair glyph is missing in the default desktop font.
			button.text = ""
			button.icon = Symbols.texture("pin", Layout.MINT, 18)
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.tooltip_text = item.key
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_camera_controls.add_child(button)
	_camera_controls.hide()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	column.add_child(row)
	_minus = _button("−", func() -> void: change_zoom(1))
	_minus.name = "MapZoomOut"
	_minus.tooltip_text = "Weiter herauszoomen · Taste −"
	_mount_zoom(_minus, Vector2(0, 1))
	_scale_label = Style.label("", 12)
	_scale_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_scale_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var distance := PanelContainer.new()
	var background := Layout.pill(Color("0a2031eb"))
	background.content_margin_left = 7
	background.content_margin_right = 7
	distance.add_theme_stylebox_override("panel", background)
	distance.add_child(_scale_label)
	row.add_child(distance)
	_plus = _button("+", func() -> void: change_zoom(-1))
	_plus.name = "MapZoomIn"
	_plus.tooltip_text = "Näher heranzoomen · Taste +"
	_mount_zoom(_plus, Vector2(1, 1))
	_reset = _button("↺", func() -> void: zoom_index = 1; _refresh_range())
	_reset.name = "MapPhaseScale"
	_reset.tooltip_text = "Zum Maßstab dieses Zeitalters zurückkehren"
	_mount_zoom(_reset, Vector2(1, 0))
	_status = Style.label("", 11, Style.MUTED)
	_status.hide()
	column.add_child(_status)
	_navigation_label = _button("", func() -> void:
		if atlas_window.open_map():
			var target: Dictionary = Navigation.view(get_node("/root/GameState").get_current_body_record()).get("target", {})
			if target.get("kind") == "owned_animal":
				atlas_window.toggle_animals()
				atlas_window.select_animal(target.id)
			else: atlas_window.toggle_navigation())
	_navigation_label.name = "MinimapNavigationTarget"
	_navigation_label.clip_text = true
	_navigation_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_navigation_label.hide()
	Symbols.apply(_navigation_label, "pin", 16)
	column.add_child(_navigation_label)
	_atlas_button = _button("HUD_MAP", func() -> void: atlas_window.open_map())
	_atlas_button.custom_minimum_size.y = 30
	_atlas_button.add_theme_font_size_override("font_size", 13)
	_atlas_button.name = "OpenWorldMap"
	Symbols.apply(_atlas_button, "map", 16)
	_atlas_button.icon = Icons.icon("map", 16)
	_atlas_button.add_theme_constant_override("h_separation", 4)
	_atlas_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_atlas_button.clip_text = true
	_atlas_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_atlas_button)
	_atlas_button.resized.connect(_fit_atlas_button)

func _fit_atlas_button() -> void:
	if not is_instance_valid(atlas_window) or not atlas_window.is_inside_tree(): return
	# Keep the whole action name at larger accessibility scales. The full
	# binding, including a player's alternate key, remains in the tooltip.
	var label := tr("HUD_MAP")
	var full: String = label + " · " + atlas_window.shortcut_text()
	var font := _atlas_button.get_theme_font("font")
	var pixels := _atlas_button.get_theme_font_size("font_size")
	var width := _atlas_button.size.x - _atlas_button.get_theme_stylebox("normal").get_minimum_size().x - 2
	var room := width - 20
	var compact := font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > room
	var need_icon_space := compact and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > room
	var icon: Texture2D = null if need_icon_space else Icons.icon("map", 16)
	if _atlas_button.icon != icon: _atlas_button.icon = icon
	_atlas_button.text = label if compact else full
	_atlas_button.tooltip_text = full + "\n" + _title.text

func _mount_zoom(button: Button, corner: Vector2) -> void:
	_map.add_child(button)
	button.custom_minimum_size = Vector2(32, 32)
	button.anchor_left = corner.x
	button.anchor_right = corner.x
	button.anchor_top = corner.y
	button.anchor_bottom = corner.y
	button.offset_left = -32 * corner.x
	button.offset_top = -32 * corner.y
	button.offset_right = 32 * (1.0 - corner.x)
	button.offset_bottom = 32 * (1.0 - corner.y)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN if corner.x else Control.GROW_DIRECTION_END
	button.grow_vertical = Control.GROW_DIRECTION_BEGIN if corner.y else Control.GROW_DIRECTION_END
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var shape := button.get_theme_stylebox(state) as StyleBoxFlat
		shape.set_corner_radius_all(16)
		shape.set_content_margin_all(0)

func _button(text: String, action: Callable) -> Button:
	var button := Style.button(text)
	button.custom_minimum_size = Vector2(29, 28)
	Layout.action(button, 28, 15)
	button.pressed.connect(action)
	return button

func _tribe_rig() -> RefCounted:
	var tribe: Node = get_tree().get_first_node_in_group(&"tribe_controller")
	return tribe.camera_rig if tribe != null and tribe.can_move_camera() else null

func _camera_action(item: Dictionary) -> void:
	var rig: RefCounted = _tribe_rig()
	if rig == null or get_tree().paused: return
	if item.get("center", false): rig.focus_home()
	else: rig.adjust_view(float(item.yaw), float(item.tilt))
	_update_snapshot()

func _face_heading(requested: Vector2) -> void:
	var rig: RefCounted = _tribe_rig()
	if rig == null or get_tree().paused: return
	rig.face_map_heading(requested, _map.direction)
	_update_snapshot()

func invalidate(_value: Variant = null) -> void:
	_pending_reset = true
	zoom_index = 1
	_timer = 0.0
	# Never display the old world's pixels until the next source refresh.
	terrain.reset()
	_map.markers.clear()
	_map.navigation = {}
	_navigation_label.hide()
	_map.queue_redraw()

func _process(delta: float) -> void:
	if get_tree().paused:
		# Never keep the last fraction of the sampling interval on resume.
		# Restore the button row and its pick area on the first live frame.
		_timer = 0.0
		hide()
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.12
		_update_snapshot()
	if not visible: return
	# Dock reservations can change every frame, independently of the slower
	# source/terrain sample. Reflow against the current forecast before painting.
	_layout()
	terrain.step_work()
	# ImageTexture.update() refreshes the already submitted dial. Its
	# projection, labels and markers only change on a new sample or layout.

func _update_snapshot() -> void:
	if get_tree().paused: hide(); return
	var data: Dictionary = snapshot_provider.call() if snapshot_provider.is_valid() else (Source.laboratory_snapshot(lab) if is_instance_valid(lab) else PlaceSource.campaign_snapshot(player, get_tree()))
	var address: Dictionary = data.get("address", {})
	if not MapProjection.valid(address) or not data.get("sample", Callable()).is_valid():
		hide()
		return
	show()
	_fit_atlas_button()
	var new_context: String = str(data.get("context_id", "")) + ":" + str(address["body_id"]) + ":" + str(address["mode"])
	var new_phase: int = int(data.get("phase", 0))
	var body_radius: float = float(data.get("body_radius", 0.0))
	var offset: Vector2 = projection.project(address) if not projection.origin.is_empty() else Vector2(INF, INF)
	var relocate: bool = offset.length() > maxf(range_m * 4.0, 1000.0)
	if _pending_reset or new_context != _context_id or relocate:
		if not projection.configure(address, body_radius): hide(); return
		_context_id = new_context
		terrain.reset()
		_pending_reset = false
	_snapshot = data
	_sample_address = data["sample"]
	if new_phase != phase:
		phase = new_phase
		zoom_index = 1
	_map.position_m = projection.project(address)
	_map.direction = projection.heading(data.get("forward", Vector3.FORWARD))
	_map.group_view = bool(data.get("group_view", false))
	_camera_controls.visible = _map.group_view and _tribe_rig() != null
	_refresh_range()
	_map.markers.clear()
	var additional: Array[Dictionary] = []
	var animals: Array[Dictionary] = []
	var body: Dictionary = get_node("/root/GameState").get_current_body_record()
	if not is_instance_valid(lab) and body.get("id") == address.body_id:
		var faction: String = str(get_node("/root/GameState").campaign.data.player_faction_id)
		animals = OwnedAnimals.collect(body, faction, get_tree())
		additional.assign(animals)
		for point: Dictionary in Navigation.view(body).get("waypoints", {}).values(): additional.append(point)
	for marker: Dictionary in additional + data.get("markers", []):
		if _map.markers.size() >= 64: break
		var point: Vector2 = projection.project(marker.get("address", {}))
		if not point.is_finite(): continue
		var item: Dictionary = marker.duplicate()
		item["position"] = point
		_map.markers.append(item)
	_update_navigation(body, data, body_radius, animals)
	_layout()

func _navigation_origin(data: Dictionary) -> Dictionary:
	return NavigationView.origin(data)

func _update_navigation(body: Dictionary, data: Dictionary, body_radius: float, animals: Array[Dictionary] = []) -> void:
	_map.navigation = {}
	_navigation_label.hide()
	var address: Dictionary = _navigation_origin(data)
	if is_instance_valid(lab) or address.is_empty() or body.get("id") != address.get("body_id"): return
	var target: Dictionary = Navigation.target(body, atlas_window.tracker.atlas, animals)
	if target.is_empty():
		if Navigation.view(body).get("target", {}).get("kind") == "owned_animal":
			_navigation_label.text = Text.text("NAV_ANIMAL_UNAVAILABLE")
			_navigation_label.tooltip_text = _navigation_label.text + "\n" + Text.text("NAV_OPEN_HELP")
			_navigation_label.show()
		return
	if not target.get("own", false) and not PlaceSource.place_is_visible(target, address.body_id, get_tree()): return
	var distance: float = NavigationView.distance_to(target, address, body_radius)
	if distance < 0.0: return
	_navigation_label.text = NavigationView.guidance(target, distance)
	_navigation_label.tooltip_text = _navigation_label.text + "\n" + Text.text("NAV_OPEN_HELP")
	_navigation_label.show()
	_map.navigation = {"position": projection.project(target.address), "origin": projection.project(address), "arrived": distance <= 6.0 and (target.get("kind") != "owned_animal" or target.get("live", false))}

func _refresh_range() -> void:
	if _snapshot.is_empty(): return
	var profile: Dictionary = Profile.for_phase(phase, zoom_index, float(_snapshot.get("body_radius", 0.0)))
	range_m = profile["radius_m"]
	_title.text = tr(profile["name"])
	_scale_label.text = Profile.distance_text(range_m * 2.0)
	_scale_label.tooltip_text = "Gesamte Kartenbreite"
	_minus.disabled = zoom_index >= Profile.ZOOMS.size() - 1
	_plus.disabled = zoom_index <= 0
	_reset.disabled = zoom_index == 1
	_reset.visible = not _reset.disabled
	_map.tooltip_text = (tr("TRIBE_MAP_HEADING") if _camera_controls.visible else tr("HUD_MAP_HELP")) + "\n" + tr("HUD_MAP_SCALE") % Profile.distance_text(range_m * 0.5) + "\n" + Text.text("NAV_ANIMALS_HELP")
	terrain.request(projection.project(_snapshot["address"]), range_m, _sample_pixel)
	_map.queue_redraw()

func _sample_pixel(offset: Vector2) -> Color:
	return _sample_address.call(projection.address_at(offset))

func change_zoom(change: int) -> void:
	if not visible or get_tree().paused: return
	zoom_index = clampi(zoom_index + change, 0, Profile.ZOOMS.size() - 1)
	_refresh_range()

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or get_tree().paused or not event is InputEventKey or not event.pressed or event.echo: return
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed: return
	if get_viewport().gui_get_focus_owner() is LineEdit: return
	if event.keycode in [KEY_PLUS, KEY_EQUAL, KEY_KP_ADD]:
		change_zoom(-1)
	elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
		change_zoom(1)
	else: return
	get_viewport().set_input_as_handled()

func reserved_width() -> float:
	# Physical pixels, shared with the tribe panel's existing scale convention.
	return _physical_size.x + 12.0

func minimum_dock_height() -> float:
	return _panel.get_combined_minimum_size().y - _map.custom_minimum_size.y + 128.0

func dock_bottom() -> float:
	var bottom: float = Layout.screen_size(self).y - Layout.MARGIN
	if is_instance_valid(player):
		var presentation := player.get_node_or_null("HUDPresentation")
		if presentation != null and presentation.has_method("vitals_reserved_height"):
			bottom -= presentation.vitals_reserved_height()
	return bottom

func _layout() -> void:
	if _panel == null: return
	var logical: Vector2 = get_viewport().get_visible_rect().size
	var scale_factor: float = logical.x / maxf(float(get_window().size.x), 1.0)
	var pixels: Vector2 = logical / scale_factor
	var width: float = Layout.dock_width(self)
	var text_scale: float = Layout.text_scale(self)
	var bottom: float = Layout.MARGIN
	if is_instance_valid(player):
		var presentation := player.get_node_or_null("HUDPresentation")
		if presentation != null and presentation.has_method("vitals_reserved_height"):
			bottom += presentation.vitals_reserved_height()
	if is_instance_valid(lab):
		var blocker: Control = lab.find_child("PlanetLabBottom", true, false)
		if blocker != null: bottom = pixels.y - blocker.get_global_rect().position.y / scale_factor + 12.0
	var column := Rect2(Vector2(pixels.x - width - Layout.MARGIN, Layout.MARGIN), Vector2(width, 0))
	var top: float = Layout.top_dock_y(self, column)
	for provider: Node in get_tree().get_nodes_in_group(&"weather_forecast_hud"):
		var rect: Rect2 = provider.hud_reserved_rect()
		if rect.has_area() and rect.position.x < column.end.x and rect.end.x > column.position.x:
			top = maxf(top, rect.end.y + Layout.GAP)
	var minimum: Vector2 = _panel.get_combined_minimum_size()
	var inputs: Array = [pixels, scale_factor, width, text_scale, top, bottom,
		minimum.x, minimum.y - _map.custom_minimum_size.y]
	if inputs == _layout_inputs: return
	_layout_inputs = inputs
	# Check reservations every frame, but only mutate controls when their inputs
	# change. Text and camera controls contribute to the panel's minimum size.
	transform = Transform2D(0.0, Vector2.ONE * scale_factor, 0.0, Vector2.ZERO)
	Layout.scale_fonts(_panel, text_scale)
	# MapCanvas preserves square metric projection inside the available panel.
	_map.custom_minimum_size = Vector2(width - 18, minf(width - 18, 152 if pixels.y < 680 else 192))
	var chrome: float = _panel.get_combined_minimum_size().y - _map.custom_minimum_size.y
	_map.custom_minimum_size.y = maxf(128.0, minf(_map.custom_minimum_size.y, pixels.y - bottom - top - chrome))
	_panel.size = Vector2(width, 0)
	_physical_size = _panel.get_combined_minimum_size()
	_panel.position = Vector2(pixels.x - _physical_size.x - 16, maxf(12, pixels.y - _physical_size.y - bottom))
