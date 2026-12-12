extends Node

const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")

const CONFIG_PATH: String = "user://display_settings.cfg"
const BASE_VIEWPORT_SIZE := Vector2i(1920, 1080)
const GraphicsPreferences = preload("res://core/graphics_preferences.gd")
const GraphicsPanel = preload("res://ui/frontend/graphics_settings.gd")
const InputPreferences = preload("res://core/input_preferences.gd")
var input_preferences := InputPreferences.new()
var _control_settings: VBoxContainer
var _tabs: TabContainer
var _language_settings: VBoxContainer
var _audio_modal: CanvasLayer
var _audio_previous_focus: Control
var _settings_tab_before_audio: int = 0

const MODE_WINDOWED: int = 0
const MODE_BORDERLESS: int = 1
const MODE_EXCLUSIVE_FULLSCREEN: int = 2

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3440, 1440),
	Vector2i(3840, 2160),
]

var display_mode: int = MODE_BORDERLESS
var resolution: Vector2i = Vector2i(1600, 900)
var ui_scale: float = 1.0
var vsync_enabled: bool = true
var atmosphere_quality: int = 1
var graphics_values: Dictionary = GraphicsPreferences.preset(1)
var _graphics_settings: VBoxContainer
var _graphics_read_only: bool = false
var _atmosphere_option: OptionButton
var _atmosphere_description: Label

var _menu_layer: CanvasLayer
var _menu_panel: PanelContainer
var _mode_option: OptionButton
var _resolution_option: OptionButton
var _scale_option: OptionButton
var _vsync_option: CheckButton
var _lab_button: Button
var _message: Label
var _quit_button: Button
var _previous_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
var _previous_paused: bool = false
var _previous_focus: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# CanvasLayer UI and future panels inherit the same controls, including focus,
	# sliders and popup menus. No per-frame traversal or text-based icon guessing.
	get_tree().root.theme = Design.theme()
	input_preferences.load_saved()
	_load_settings()
	call_deferred("_initialize_display")


func _input(event: InputEvent) -> void:
	if get_tree().get_first_node_in_group(&"galaxy_catalog_overlay") != null:
		return
	if is_menu_open() and _control_settings.capture_input(event):
		get_viewport().set_input_as_handled()
		return
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and bool(flow.loading):
		return
	if not (event is InputEventKey):
		return
	if not event.pressed or event.echo:
		return

	var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
	match key:
		KEY_ESCAPE:
			if not is_menu_open() and flow != null and bool(flow.managed) and get_tree().paused and not bool(flow.pause_open) and not bool(flow.can_open_pause()):
				return # Another modal (for example the skill tree) owns Escape.
			if not is_menu_open() and flow != null and bool(flow.can_pause()):
				flow.toggle_pause()
				get_viewport().set_input_as_handled()
				return
			# Editors keep their own Esc/back behavior. F8 remains available there.
			var scene := get_tree().current_scene
			if is_menu_open() or (scene != null and scene.scene_file_path in ["res://core/diagnostics/legacy_world.tscn", "res://world/planet_lab/planet_lab.tscn"]):
				_toggle_settings_menu()
				get_viewport().set_input_as_handled()
		KEY_F8:
			_toggle_settings_menu()
			get_viewport().set_input_as_handled()
		KEY_F4:
			var scene := get_tree().current_scene
			if scene != null and scene.has_node("DevelopmentTools"):
				get_viewport().set_input_as_handled()
				_open_planet_lab()
		KEY_F10:
			display_mode = (display_mode + 1) % 3
			_apply_settings(true)
			get_viewport().set_input_as_handled()
		KEY_F11:
			if display_mode == MODE_WINDOWED:
				display_mode = MODE_BORDERLESS
			else:
				display_mode = MODE_WINDOWED
			_apply_settings(true)
			get_viewport().set_input_as_handled()


func _initialize_display() -> void:
	var root_window: Window = get_tree().root
	root_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root_window.content_scale_size = BASE_VIEWPORT_SIZE
	root_window.size_changed.connect(_refresh_font_sampling)
	_refresh_font_sampling()
	_build_settings_menu()
	_apply_settings(false)


func _refresh_font_sampling() -> void:
	# Gameplay controls compensate for canvas stretch. Below the base
	# resolution a downsampled font atlas would then be enlarged a second time.
	var window := get_tree().root
	var floor_needed := window.size.x < window.get_visible_rect().size.x
	window.oversampling_override = 1.0 if floor_needed else 0.0


func _load_settings() -> void:
	var config := ConfigFile.new()
	var load_error: Error = config.load(CONFIG_PATH)
	if load_error != OK:
		return

	display_mode = clampi(
		int(config.get_value("display", "mode", MODE_BORDERLESS)),
		MODE_WINDOWED,
		MODE_EXCLUSIVE_FULLSCREEN
	)
	resolution = Vector2i(
		int(config.get_value("display", "width", 1600)),
		int(config.get_value("display", "height", 900))
	)
	ui_scale = clampf(
		float(config.get_value("display", "ui_scale", 1.0)),
		0.75,
		1.5
	)
	vsync_enabled = bool(config.get_value("display", "vsync", true))
	var legacy_quality: Variant = config.get_value("display", "atmosphere_quality", 1)
	atmosphere_quality = clampi(legacy_quality, 0, 2) if legacy_quality is int else 1
	graphics_values = GraphicsPreferences.preset(atmosphere_quality)
	var schema: Variant = config.get_value("graphics", "schema", 0)
	_graphics_read_only = not schema is int or schema < 0 or schema > GraphicsPreferences.SCHEMA
	if schema == GraphicsPreferences.SCHEMA:
		var saved_preset: Variant = config.get_value("graphics", "preset", atmosphere_quality)
		if saved_preset is int: atmosphere_quality = clampi(saved_preset, 0, GraphicsPreferences.CUSTOM)
		graphics_values = GraphicsPreferences.normalize(config.get_value("graphics", "values", {}), atmosphere_quality)
		if atmosphere_quality != GraphicsPreferences.CUSTOM:
			graphics_values = GraphicsPreferences.preset(atmosphere_quality)


func _save_settings() -> bool:
	var config := ConfigFile.new()
	config.load(CONFIG_PATH) # Preserve unrelated/future sections during display shortcuts.
	config.set_value("display", "mode", display_mode)
	config.set_value("display", "width", resolution.x)
	config.set_value("display", "height", resolution.y)
	config.set_value("display", "ui_scale", ui_scale)
	config.set_value("display", "vsync", vsync_enabled)
	config.set_value("display", "atmosphere_quality", atmosphere_quality)
	if not _graphics_read_only:
		config.set_value("graphics", "schema", GraphicsPreferences.SCHEMA)
		config.set_value("graphics", "preset", atmosphere_quality)
		config.set_value("graphics", "values", graphics_values)
	var save_error: Error = config.save(CONFIG_PATH + ".tmp")
	if save_error == OK:
		save_error = DirAccess.rename_absolute(CONFIG_PATH + ".tmp", CONFIG_PATH)
	if save_error != OK:
		push_warning("Display settings could not be saved: %s" % save_error)
	return save_error == OK


func _apply_settings(save_after_apply: bool) -> bool:
	var root_window: Window = get_tree().root
	root_window.content_scale_factor = ui_scale
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)

	match display_mode:
		MODE_WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_size(resolution)
			_center_window(resolution)
		MODE_BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)

	GraphicsPreferences.apply_renderer(graphics_values)
	get_tree().call_group(&"campaign_atmosphere", "apply_graphics", graphics_values, atmosphere_quality)
	get_tree().call_group(&"campaign_weather", "apply_graphics", graphics_values)
	get_tree().call_group(&"underwater_view", "update_view")
	_sync_menu_controls()
	if save_after_apply:
		return _save_settings()
	return true


func _center_window(window_size: Vector2i) -> void:
	var screen: int = DisplayServer.window_get_current_screen()
	var screen_size: Vector2i = DisplayServer.screen_get_size(screen)
	var target_position: Vector2i = (screen_size - window_size) / 2
	DisplayServer.window_set_position(target_position)


func _build_settings_menu() -> void:
	if is_instance_valid(_menu_layer):
		return

	_menu_layer = CanvasLayer.new()
	_menu_layer.name = "DisplaySettingsLayer"
	_menu_layer.layer = 90
	# This layer lives under the root Window, not under this ALWAYS autoload.
	# Its controls must explicitly keep receiving GUI input while paused.
	_menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_menu_layer)

	var dimmer := ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(Design.INK, 0.76)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_menu_layer.add_child(dimmer)

	_menu_panel = PanelContainer.new()
	_menu_panel.name = "DisplaySettingsPanel"
	_menu_panel.theme = preload("res://ui/frontend/menu_style.gd").theme()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_layer.add_child(center)
	center.add_child(_menu_panel)

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(Design.PANEL, 0.98)
	panel_style.border_color = Design.EDGE
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 26.0
	panel_style.content_margin_right = 26.0
	panel_style.content_margin_top = 22.0
	panel_style.content_margin_bottom = 22.0
	_menu_panel.add_theme_stylebox_override("panel", panel_style)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	_menu_panel.add_child(content)

	var title := Label.new()
	title.text = "VOXELVERSE · EINSTELLUNGEN"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 25)
	title.add_theme_color_override("font_color", Design.TEXT)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Esc Zurück · F11 Vollbild"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_color_override("font_color", Design.MUTED)
	content.add_child(subtitle)
	_tabs = TabContainer.new()
	_tabs.name = "SettingsTabs"
	content.add_child(_tabs)
	var display_scroll := ScrollContainer.new()
	display_scroll.name = "Anzeige"
	display_scroll.custom_minimum_size = Vector2(720, 400)
	display_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	display_scroll.follow_focus = true
	_tabs.add_child(display_scroll)
	var display_content := VBoxContainer.new()
	display_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display_content.add_theme_constant_override("separation", 14)
	display_scroll.add_child(display_content)

	_mode_option = _add_option_row(display_content, "Bildschirmmodus")
	_mode_option.name = "DisplayMode"
	_mode_option.add_item("Fenster", MODE_WINDOWED)
	_mode_option.add_item("Randloses Vollbild", MODE_BORDERLESS)
	_mode_option.add_item("Exklusives Vollbild", MODE_EXCLUSIVE_FULLSCREEN)
	_mode_option.item_selected.connect(func(_index: int): _resolution_option.disabled = _mode_option.get_selected_id() != MODE_WINDOWED)

	_resolution_option = _add_option_row(display_content, "Fensterauflösung")
	for size in RESOLUTIONS:
		_resolution_option.add_item("%d × %d" % [size.x, size.y])
		_resolution_option.set_item_metadata(
			_resolution_option.item_count - 1,
			size
		)

	_scale_option = _add_option_row(display_content, "Oberflächengröße")
	for scale_value in [0.80, 0.90, 1.00, 1.10, 1.20, 1.25, 1.30, 1.50]:
		_scale_option.add_item("%d%%" % roundi(float(scale_value) * 100.0))
		_scale_option.set_item_metadata(
			_scale_option.item_count - 1,
			float(scale_value)
		)

	_vsync_option = CheckButton.new()
	_vsync_option.name = "VSync"
	_vsync_option.text = "VSync – Bildrisse vermeiden"
	display_content.add_child(_vsync_option)
	_lab_button = Button.new()
	_lab_button.name = "PlanetLab"
	Symbols.apply(_lab_button, "map")
	_lab_button.text = "Planetenlabor öffnen  ·  F4"
	_lab_button.custom_minimum_size.y = 42
	_lab_button.pressed.connect(_open_planet_lab)
	display_content.add_child(_lab_button)
	var audio_button := Button.new()
	audio_button.name = "AudioSettings"
	Symbols.apply(audio_button, "speaker")
	audio_button.text = "Ton und Musik …"
	audio_button.custom_minimum_size.y = 42
	audio_button.pressed.connect(_open_audio_settings)
	display_content.add_child(audio_button)
	var control_scroll := ScrollContainer.new()
	control_scroll.name = "PT17_CONTROLS_TAB"
	control_scroll.custom_minimum_size = Vector2(720, 400)
	control_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	control_scroll.follow_focus = true
	_tabs.add_child(control_scroll)
	_control_settings = preload("res://ui/frontend/controls_settings.gd").new()
	_control_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control_scroll.add_child(_control_settings)
	_control_settings.setup(input_preferences)
	var language_scroll := ScrollContainer.new()
	language_scroll.name = "LANGUAGE_TAB"
	language_scroll.custom_minimum_size = Vector2(720, 400)
	language_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	language_scroll.follow_focus = true
	_tabs.add_child(language_scroll)
	_language_settings = preload("res://ui/localization/language_settings.gd").new()
	_language_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	language_scroll.add_child(_language_settings)
	var graphics_scroll := ScrollContainer.new()
	graphics_scroll.name = "GRAPHICS_TAB"
	graphics_scroll.custom_minimum_size = Vector2(720, 400)
	graphics_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	graphics_scroll.follow_focus = true
	_tabs.add_child(graphics_scroll)
	_graphics_settings = GraphicsPanel.new()
	_graphics_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphics_scroll.add_child(_graphics_settings)
	_atmosphere_option = _graphics_settings.option
	_atmosphere_description = _graphics_settings.description
	var audio_scroll := ScrollContainer.new()
	audio_scroll.name = "PT17_AUDIO_TAB"
	audio_scroll.custom_minimum_size = Vector2(720, 400)
	audio_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	audio_scroll.follow_focus = true
	_tabs.add_child(audio_scroll)
	_tabs.set_tab_tooltip(1, "PT17_CONTROLS_HINT")
	for index: int in range(_tabs.get_tab_count()):
		_tabs.set_tab_icon(index, Symbols.texture(["settings", "controls", "journal", "sun", "speaker"][index], Design.ACCENT, 18))
	# TabBar has no icon_max_width contract. Give it actual small textures and
	# compact Expedition frames so every category remains directly clickable.
	var tab_bar := _tabs.get_tab_bar()
	for state: String in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]:
		var frame := tab_bar.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		frame.set_content_margin_all(6)
		tab_bar.add_theme_stylebox_override(state, frame)
	tab_bar.add_theme_constant_override("h_separation", 6)
	_tabs.tab_changed.connect(_settings_tab_changed)
	var live_hint := Label.new()
	live_hint.text = "PT17_SETTINGS_LIVE"
	live_hint.add_theme_font_size_override("font_size", 17)
	content.add_child(live_hint)
	_message = _control_settings.message
	_message.name = "Status"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.x = 480
	content.add_child(_message)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	content.add_child(buttons)

	var apply_button := Button.new()
	apply_button.name = "Apply"
	Symbols.apply(apply_button, "check", 20)
	apply_button.text = "Übernehmen & speichern"
	apply_button.custom_minimum_size = Vector2(170.0, 40.0)
	apply_button.pressed.connect(_apply_menu_selection)
	buttons.add_child(apply_button)

	var close_button := Button.new()
	close_button.name = "Resume"
	Symbols.apply(close_button, "back", 20)
	close_button.text = "Zurück"
	close_button.custom_minimum_size = Vector2(120.0, 40.0)
	close_button.pressed.connect(_toggle_settings_menu)
	buttons.add_child(close_button)
	_quit_button = Button.new()
	_quit_button.name = "Quit"
	Symbols.apply(_quit_button, "quit", 20)
	_quit_button.text = "Speichern & beenden"
	_quit_button.pressed.connect(_quit_game)
	content.add_child(_quit_button)

	get_viewport().size_changed.connect(_layout_settings)
	_menu_panel.minimum_size_changed.connect(_layout_settings.call_deferred)
	_layout_settings.call_deferred()
	_menu_layer.visible = false
	_sync_menu_controls()


func _layout_settings() -> void:
	if not is_instance_valid(_tabs) or not is_instance_valid(_menu_panel): return
	# Keep shared Apply/Back below the tabs visible at the real UI scale.
	var scroll: ScrollContainer = _tabs.get_child(0)
	var chrome: float = _menu_panel.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	var height: float = clampf(get_viewport().get_visible_rect().size.y - 48.0 - chrome, 120.0, 400.0)
	# The translated five-category strip includes its icons and frames. Keep
	# every category on screen rather than hiding the Audio route behind arrows.
	var width: float = minf(840.0, get_viewport().get_visible_rect().size.x - 104.0)
	for page: ScrollContainer in _tabs.get_children():
		if not is_equal_approx(page.custom_minimum_size.x, width):
			page.custom_minimum_size.x = width
		if not is_equal_approx(page.custom_minimum_size.y, height):
			page.custom_minimum_size.y = height


func _add_option_row(parent: VBoxContainer, label_text: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(190.0, 36.0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)

	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(290.0, 36.0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(option)
	return option


func _apply_menu_selection() -> void:
	if _graphics_read_only:
		_message.text = "GRAPHICS_NEWER_SETTINGS"
		return
	if not _control_settings.listening_action.is_empty():
		_message.text = "Bitte zuerst die Tastenauswahl beenden."
		return
	var language_reason: String = _language_settings.apply()
	if not language_reason.is_empty():
		_message.text = language_reason
		return
	var reason: String = _control_settings.apply()
	if not reason.is_empty():
		_message.text = reason
		return
	if _mode_option != null:
		display_mode = _mode_option.get_selected_id()
	if _resolution_option != null:
		var selected_resolution: Variant = _resolution_option.get_selected_metadata()
		if selected_resolution is Vector2i:
			resolution = selected_resolution
	if _scale_option != null:
		ui_scale = float(_scale_option.get_selected_metadata())
	vsync_enabled = _vsync_option.button_pressed
	atmosphere_quality = _graphics_settings.preset_index
	graphics_values = GraphicsPreferences.normalize(_graphics_settings.draft)

	var saved: bool = _apply_settings(true)
	_control_settings.refresh()
	_message.text = "Einstellungen übernommen und gespeichert." if saved else "Steuerung gespeichert. Anzeige übernommen; Speichern der Anzeige fehlgeschlagen."


func _sync_menu_controls() -> void:
	if _graphics_settings != null:
		_graphics_settings.refresh(atmosphere_quality, graphics_values)
	if _mode_option != null:
		for index in range(_mode_option.item_count):
			if _mode_option.get_item_id(index) == display_mode:
				_mode_option.select(index)
				break

	if _resolution_option != null:
		_resolution_option.disabled = display_mode != MODE_WINDOWED
		for index in range(_resolution_option.item_count):
			if _resolution_option.get_item_metadata(index) == resolution:
				_resolution_option.select(index)
				break

	if _scale_option != null:
		var closest_index: int = 0
		var closest_distance: float = INF
		for index in range(_scale_option.item_count):
			var value: float = float(_scale_option.get_item_metadata(index))
			var distance: float = absf(value - ui_scale)
			if distance < closest_distance:
				closest_distance = distance
				closest_index = index
		_scale_option.select(closest_index)
	if _vsync_option != null:
		_vsync_option.set_pressed_no_signal(vsync_enabled)


func _toggle_settings_menu() -> void:
	if not is_instance_valid(_menu_layer):
		return

	if not is_menu_open():
		_previous_mouse_mode = Input.mouse_mode
		_previous_paused = get_tree().paused
		_previous_focus = get_viewport().gui_get_focus_owner()
		_menu_layer.show()
		_sync_menu_controls()
		_tabs.current_tab = 0
		_control_settings.refresh()
		_language_settings.refresh()
		var scene := get_tree().current_scene
		_lab_button.visible = scene != null and scene.has_node("DevelopmentTools")
		_quit_button.visible = scene != null and (scene.has_method("save_lab") or scene.scene_file_path == "res://core/diagnostics/legacy_world.tscn")
		var flow := get_node_or_null("/root/SessionFlow")
		if flow != null and bool(flow.managed):
			_quit_button.hide()
		_message.text = input_preferences.load_message if not input_preferences.load_message.is_empty() else "Änderungen mit „Übernehmen & speichern“ aktivieren. Zurück verwirft ungespeicherte Änderungen."
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().paused = true
		if flow != null:
			flow.settings_visibility_changed(true)
		_mode_option.grab_focus()
	else:
		close_menu()


func is_menu_open() -> bool:
	return is_instance_valid(_menu_layer) and _menu_layer.visible

func _settings_tab_changed(tab: int) -> void:
	_control_settings.cancel_binding()
	if tab == 4:
		_tabs.get_tab_bar().grab_focus()
		_open_audio_settings()
	else:
		_settings_tab_before_audio = tab

func _open_audio_settings() -> void:
	if is_instance_valid(_audio_modal):
		return
	_audio_previous_focus = get_viewport().gui_get_focus_owner()
	var audio := get_node("/root/AudioManager")
	audio.open_settings()
	_audio_modal = audio._panel
	if is_instance_valid(_audio_modal):
		# PT17-15 owns the audio page. Only its existing modal API is hosted here.
		_audio_modal.tree_exited.connect(_audio_settings_closed, CONNECT_ONE_SHOT)
		_menu_panel.hide()

func _audio_settings_closed() -> void:
	_audio_modal = null
	_tabs.current_tab = _settings_tab_before_audio
	if is_menu_open():
		_menu_panel.show()
		if is_instance_valid(_audio_previous_focus) and _audio_previous_focus.is_visible_in_tree():
			_audio_previous_focus.grab_focus()
		else:
			_tabs.get_tab_bar().grab_focus()
	_audio_previous_focus = null

func open_menu(tab: int = 0) -> void:
	if not is_menu_open():
		_toggle_settings_menu()
		_tabs.current_tab = clampi(tab, 0, _tabs.get_tab_count() - 1)
		if tab == 3:
			_atmosphere_option.grab_focus()


func close_menu() -> void:
	if not is_menu_open():
		return
	if is_instance_valid(_audio_modal):
		get_node("/root/AudioManager").close_settings()
	for option: OptionButton in [_mode_option, _resolution_option, _scale_option, _atmosphere_option]:
		option.get_popup().hide()
	_graphics_settings.close_popups()
	_control_settings.fps.get_popup().hide()
	_language_settings.close_popup()
	_control_settings.cancel_binding()
	_menu_layer.hide()
	get_tree().paused = _previous_paused
	Input.mouse_mode = _previous_mouse_mode
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null:
		flow.settings_visibility_changed(false)
	if is_instance_valid(_previous_focus) and _previous_focus.is_visible_in_tree():
		_previous_focus.grab_focus()


func camera_motion(motion: Vector2, base_sensitivity: float) -> Vector2:
	return input_preferences.camera_motion(motion, base_sensitivity)


func _open_planet_lab() -> void:
	var scene := get_tree().current_scene
	var entry: Node = scene.get_node_or_null("DevelopmentTools") if scene != null else null
	if entry == null:
		return
	if not bool(entry.call("_open_planet_lab")):
		if not is_menu_open():
			_toggle_settings_menu()
		_message.text = "Planetenlabor nicht geöffnet: Spielstand konnte nicht gesichert oder Szene nicht geladen werden."
		return
	close_menu()
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and bool(flow.pause_open):
		flow.resume()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _quit_game() -> void:
	var scene := get_tree().current_scene
	var saved: bool = false
	if scene != null and scene.has_method("save_lab"):
		saved = bool(scene.call("save_lab"))
	else:
		var saves := get_node_or_null("/root/SaveGameService")
		saved = saves != null and bool(saves.call("save_now"))
	if saved:
		await preload("res://core/runtime_shutdown.gd").finish(get_tree())
	else:
		_message.text = "Speichern fehlgeschlagen. Das Spiel bleibt geöffnet."
