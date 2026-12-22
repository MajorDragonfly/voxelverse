extends Control

const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
const Lettering = preload("res://ui/frontend/title_mark.gd")
const Planet = preload("res://ui/frontend/menu_planet.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Text = preload("res://core/localization/ui_text.gd")
const BlueprintLibraryPanel = preload("res://ui/blueprints/creature_library_panel.gd")
const TribalPlaytest = preload("res://ui/frontend/tribal_playtest.gd")
var _creature_template: Dictionary = {}
var _creature_template_builtin: bool = false
var _template_summary: Label
var _reset_template: Button
var _library_panel: Control
var _body: VBoxContainer
var _flow: Node
var _status: Label
var _title_input: LineEdit
var _seed_input: LineEdit
var _page: String = "home"
var _save_browser: Control
var _help_text: Label
var _latest_summary: Label
var _latest: Dictionary = {}
var _latest_phase: Label
var _menu_scroll: ScrollContainer
var _menu_frame: VBoxContainer
var _new_actions: HBoxContainer
var _chart: PanelContainer
var _random_system := 1
var _planet_art: Control
var _wordmark: Control
var _footer: Label
var _keys: Label

func _enter_tree() -> void:
	get_node("/root/SessionFlow").enter_frontend()

func _ready() -> void:
	_flow = get_node("/root/SessionFlow")
	theme = Style.theme()
	_build()
	_show_home()
	_flow.menu_error.connect(_show_error)
	get_node("/root/LocaleManager").language_changed.connect(_language_changed)
	if "--test-flight" in OS.get_cmdline_user_args() and not get_tree().has_meta("flight_consumed"):
		get_tree().set_meta("flight_consumed", true)
		_start_flight.call_deferred()
	if "--pause-menu-smoke" in OS.get_cmdline_user_args() and not get_tree().has_meta("pause_menu_consumed"):
		get_tree().set_meta("pause_menu_consumed", true)
		get_tree().root.add_child.call_deferred(load("res://core/diagnostics/pause_menu_probe.gd").new())
	if "--body-travel-smoke" in OS.get_cmdline_user_args() and not get_tree().has_meta("body_travel_consumed"):
		get_tree().set_meta("body_travel_consumed", true)
		get_tree().root.add_child.call_deferred(load("res://core/diagnostics/body_travel_probe.gd").new())
	if "--sphere-gameplay-smoke" in OS.get_cmdline_user_args() and not get_tree().has_meta("sphere_gameplay_consumed"):
		get_tree().set_meta("sphere_gameplay_consumed", true)
		get_tree().root.add_child.call_deferred(load("res://core/diagnostics/spherical_gameplay_probe.gd").new())
	if "--sphere-creature-smoke" in OS.get_cmdline_user_args() and not get_tree().has_meta("sphere_creature_consumed"):
		get_tree().set_meta("sphere_creature_consumed", true)
		get_tree().root.add_child.call_deferred(load("res://core/diagnostics/spherical_creature_probe.gd").new())
	if "--sphere-smoke" in OS.get_cmdline_user_args() and not get_tree().has_meta("sphere_smoke_consumed"):
		get_tree().set_meta("sphere_smoke_consumed", true)
		get_tree().root.add_child.call_deferred(load("res://core/diagnostics/spherical_campaign_probe.gd").new())
	# Keep the native acceptance entries explicitly available after changing
	# the startup scene. Ordinary launches always stay at the title screen.
	if "--planet-lab" in OS.get_cmdline_user_args() or "--input-smoke" in OS.get_cmdline_user_args():
		if not get_tree().has_meta("frontend_diagnostic_consumed"):
			get_tree().set_meta("frontend_diagnostic_consumed", true)
			if "--input-smoke" in OS.get_cmdline_user_args():
				get_tree().set_meta("menu_smoke_consumed", true)
				get_tree().root.add_child.call_deferred(load("res://core/diagnostics/menu_input_probe.gd").new())
			else:
				get_tree().change_scene_to_file.call_deferred("res://world/planet_lab/planet_lab.tscn")
	if "--frontend-smoke" in OS.get_cmdline_user_args() and not get_tree().has_meta("frontend_smoke_consumed"):
		get_tree().set_meta("frontend_smoke_consumed", true)
		get_tree().root.add_child.call_deferred(load("res://core/diagnostics/frontend_probe.gd").new())

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.INK)

func _build() -> void:
	resized.connect(_layout)
	_planet_art = Planet.new()
	_planet_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_planet_art)
	_wordmark = Lettering.new()
	add_child(_wordmark)
	_wordmark.name = "Wordmark"
	_wordmark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_frame = VBoxContainer.new()
	_menu_frame.add_theme_constant_override("separation", 14)
	add_child(_menu_frame)
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.follow_focus = true
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_frame.add_child(_menu_scroll)
	_new_actions = HBoxContainer.new()
	_new_actions.add_theme_constant_override("separation", 10)
	_new_actions.hide()
	_menu_frame.add_child(_new_actions)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 12)
	_menu_scroll.add_child(_body)
	_status = Style.paragraph(_menu_frame, "", 17)
	_menu_frame.move_child(_status, _new_actions.get_index())
	_status.name = "MenuStatus"
	_status.add_theme_color_override("font_color", Style.ACCENT)
	_footer = Style.label(self, "ENTWICKLUNGSVERSION    /    KREATURENPHASE", 13, Style.MUTED)
	_keys = Style.label(self, "Tab  Auswahl    ·    Enter  Bestätigen", 13, Style.MUTED)
	for text_label: Label in [_keys, _footer]:
		text_label.add_theme_color_override("font_color", Color("bfdad9"))
		text_label.add_theme_color_override("font_outline_color", Color("061727"))
		text_label.add_theme_constant_override("outline_size", 4)
	_layout()

func _layout() -> void:
	if not is_instance_valid(_menu_scroll): return
	var inset: float = clampf(size.x * 0.074, 32, 230)
	var compact: bool = size.x < 1000.0
	var width: float = minf(520.0, size.x - inset * 2.0) if compact else minf(524.0, size.x * 0.425)
	_wordmark.size = Vector2(minf(size.x - inset * 2, width * 1.19), minf(116, size.y * 0.13))
	_wordmark.position = Vector2(inset, maxf(22.0, size.y * 0.113))
	var form := _page == "new"
	var small_title := _page == "home" and size.y < 800
	if small_title: _wordmark.position.y = maxf(18.0, size.y * 0.06)
	if form:
		_wordmark.size = Vector2(width, clampf(size.y * 0.095, 36.0, 84.0))
		_wordmark.position.y = clampf((size.y - 620.0) * 0.24, 16.0, 164.0)
	var gap := 16.0 if form or small_title else clampf(size.y * 0.055, 12, 72)
	_menu_frame.position = Vector2(inset, _wordmark.position.y + _wordmark.size.y + gap)
	_footer.visible = not form or size.y >= 660
	var bottom := (66.0 if _footer.visible else 16.0) if form else (56.0 if small_title else 82.0)
	var available := maxf(120.0, size.y - _menu_frame.position.y - bottom)
	_menu_frame.size = Vector2(width, minf(available, 528.0) if form else available)
	_planet_art.visible = true
	if form and is_instance_valid(_chart):
		if compact and _chart.get_parent() == self:
			_chart.reparent(_body, false)
			_body.move_child(_chart, _seed_input.get_parent().get_index() + 1)
			_chart.custom_minimum_size.y = 324
		elif not compact and _chart.get_parent() != self:
			_chart.reparent(self, false)
			_chart.custom_minimum_size.y = 0
	if is_instance_valid(_chart) and _chart.get_parent() == self:
		_chart.position = Vector2(inset + width + 34, _menu_frame.position.y)
		_chart.size = Vector2(size.x - inset * 2 - width - 34, minf(398, available))
	_footer.position = Vector2(inset, size.y - 41.0)
	_keys.position = Vector2(maxf(inset, size.x - inset - _keys.get_combined_minimum_size().x), size.y - 41.0)
	_keys.visible = _footer.visible and size.x > 1000.0
	queue_redraw()

func _action(parent: Node, text: String, action: Callable, id: String, symbol: String, primary: bool = false, small: bool = false) -> Button:
	var button := Style.button(parent, text, action, id, primary)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 42 if small else 52
	button.add_theme_font_size_override("font_size", 16 if small else 21)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var auxiliary := id in ["TribalPlaytest", "FleetTrial", "TestFlight"]
	var on_title := _page == "home"
	var extent := 24 if auxiliary else (40 if primary else 32) if on_title else 24
	if Plates.PLATES.has(symbol):
		button.icon = Plates.icon(symbol)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", extent)
	else:
		Symbols.apply(button, symbol, 20 if small else 24)
	if on_title:
		button.custom_minimum_size.y = 48 if auxiliary else (70 if primary else 56)
		button.add_theme_font_size_override("font_size", 17 if auxiliary else (26 if primary else 23))
		button.add_theme_constant_override("h_separation", 10 if auxiliary else 18)
	Trim.button(button, "sun" if primary else "ink" if auxiliary else "pine", 9 if auxiliary else 18, 8)
	return button

func _clear(page: String) -> void:
	if is_instance_valid(_chart):
		_chart.queue_free()
		_chart = null
	_page = page
	for container: BoxContainer in [_body, _new_actions]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_new_actions.visible = page == "new"
	_layout()
	_status.text = ""
	_status.hide()
	_body.add_theme_constant_override("separation", 12)
	_menu_scroll.scroll_vertical = 0

func _show_home() -> void:
	if is_instance_valid(_save_browser):
		remove_child(_save_browser)
		_save_browser.queue_free()
		_save_browser = null
	_clear("home")
	_latest_summary = null
	_latest_phase = null
	var last: Dictionary = _flow.latest_slot()
	_latest = last
	_body.add_theme_constant_override("separation", 9)
	var resume_parent: Node = _body
	if not last.is_empty():
		var card := PanelContainer.new()
		card.name = "LatestAdventure"
		card.add_theme_stylebox_override("panel", Trim.frame("map", 16))
		_body.add_child(card)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 14)
		card.add_child(content)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		content.add_child(row)
		row.add_child(Plates.view("space", 48))
		var summary := VBoxContainer.new()
		summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary.add_theme_constant_override("separation", 4)
		row.add_child(summary)
		_latest_summary = Style.label(summary, str(last.name), 24)
		_latest_summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_latest_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_latest_phase = Style.paragraph(summary, _latest_information(), 15)
		resume_parent = content
	var resume := _action(resume_parent, "Fortsetzen", func(): _flow.load_game(str(last.get("path", ""))), "Continue", "play", not last.is_empty())
	resume.disabled = last.is_empty()
	resume.visible = not last.is_empty()
	var start := _action(_body, "Neues Spiel", _show_new, "NewGame", "new_game", last.is_empty())
	_action(_body, "Spielstände", _show_slots, "Saves", "save")
	_action(_body, "Einstellungen", func(): get_node("/root/DisplaySettings").open_menu(), "Settings", "settings", false, true)
	_action(_body, "Steuerung", _show_help, "Controls", "controls", false, true)
	_action(_body, "Beenden", func(): _flow.request_quit(), "Quit", "quit", false, true)
	_body.add_child(HSeparator.new())
	_action(_body, "FLIGHT_ENTRY", _start_flight, "TestFlight", "space", false, true)
	var development_row := HBoxContainer.new()
	development_row.add_theme_constant_override("separation", 8)
	_body.add_child(development_row)
	var village := _action(development_row, "TRIBAL_TEST_ENTRY", _show_tribal_test, "TribalPlaytest", "tribe", false, true)
	village.size_flags_stretch_ratio = 1.65
	_action(development_row, "FLEET_ENTRY", func(): get_tree().change_scene_to_file("res://space/fleet/fleet_trial.tscn"), "FleetTrial", "fleet", false, true)
	if last.is_empty(): start.grab_focus()
	else: resume.grab_focus()

func _latest_information() -> String:
	if _latest.is_empty(): return ""
	return _phase(int(_latest.get("phase", 0))) + Text.text(" · %d Min.") % int(float(_latest.get("seconds", 0.0)) / 60.0) + "\n" + _date(int(_latest.get("saved_time", 0)))

func _show_new() -> void:
	_clear("new")
	_body.add_theme_constant_override("separation", 6)
	Style.label(_body, "DEIN ABENTEUER", 27)
	Style.paragraph(_body, "AW_NEW_HELP", 17)
	Style.label(_body, "Name", 18, Style.MUTED)
	_title_input = LineEdit.new()
	_title_input.name = "AdventureName"
	_title_input.placeholder_text = "Mein Abenteuer"
	_title_input.max_length = 48
	_title_input.custom_minimum_size.y = 48
	_body.add_child(_title_input)
	Style.label(_body, "Welt-Seed · optional", 18, Style.MUTED)
	_seed_input = LineEdit.new()
	_seed_input.name = "WorldSeed"
	_seed_input.placeholder_text = "Leer lassen für eine zufällige Welt"
	_seed_input.max_length = 10
	_seed_input.custom_minimum_size.y = 48
	_seed_input.text_changed.connect(func(_text: String): _status.text = ""; _status.hide())
	var seed_row := HBoxContainer.new()
	_body.add_child(seed_row)
	_seed_input.size_flags_horizontal = SIZE_EXPAND_FILL
	seed_row.add_child(_seed_input)
	var roll := _action(seed_row, "AW_ROLL", _roll, "RollSystem", "new_game", false, true)
	roll.size_flags_horizontal = SIZE_SHRINK_END
	roll.autowrap_mode = TextServer.AUTOWRAP_OFF
	roll.custom_minimum_size.x = 153
	_random_system = randi_range(1, 2147483647)
	_seed_input.placeholder_text = str(_random_system)
	_chart = preload("res://ui/frontend/system_chart.gd").new()
	if size.x >= 1000:
		_chart.size = Vector2(420, 398)
		add_child(_chart)
	else:
		_body.add_child(_chart)
		_chart.custom_minimum_size.y = 324
	_chart.minimum_size_changed.connect(_layout, CONNECT_DEFERRED)
	_seed_input.text_changed.connect(_system_input)
	_system_input("")
	_layout()
	for field: LineEdit in [_seed_input, _title_input]:
		field.add_theme_stylebox_override("normal", Trim.frame("ink", 12))
		field.add_theme_color_override("font_placeholder_color", Style.MUTED)
	_template_summary = Style.paragraph(_body, _template_text(), 16)
	_template_summary.name = "StartingCreatureSummary"
	var templates := HBoxContainer.new()
	templates.add_theme_constant_override("separation", 10)
	_body.add_child(templates)
	var choose := _action(templates, "BP_CHOOSE_START", _choose_start_template, "ChooseStartingCreature", "creature", false, true)
	choose.size_flags_stretch_ratio = 1.8
	_reset_template = _action(templates, "SAVE_FILTER_RESET", func() -> void:
		_creature_template = {}
		_creature_template_builtin = false
		_template_summary.text = _template_text()
		_reset_template.hide()
		choose.grab_focus(), "ResetStartingCreature", "back", false, true)
	_reset_template.visible = not _creature_template.is_empty()
	_reset_template.tooltip_text = Text.text("BP_DEFAULT_START")
	_action(_body, "DEMO_ROUTE_OPTION", _begin.bind(true), "BeginCreatureExpedition", "route", false, true)
	# Keep both decisions reachable when long names or validation messages
	# make the form scroll. Tab order still follows the fields and templates.
	var begin := _action(_new_actions, "AW_DESIGN", _begin, "Begin", "play", true)
	begin.size_flags_stretch_ratio = 1.7
	_action(_new_actions, "Zurück", _show_home, "Back", "back", false, true)
	_title_input.grab_focus()

func _start_flight() -> void:
	get_tree().change_scene_to_file("res://space/testflight/test_flight.tscn")

func _show_tribal_test() -> void:
	_clear("tribal_test")
	Style.paragraph(_body, "TRIBAL_TEST_ENTRY", 27)
	Style.paragraph(_body, "TRIBAL_TEST_DESCRIPTION")
	Style.paragraph(_body, "TRIBAL_TEST_CONTROLS", 17)
	_action(_body, "TRIBAL_TEST_PREPARE", func(): TribalPlaytest.start(_flow), "BeginTribalPlaytest", "play", true)
	_action(_body, "Zurück", _show_home, "Back", "back", false, true).grab_focus()

func _roll() -> void:
	_random_system = randi_range(1, 2147483647)
	_seed_input.text = ""
	_seed_input.placeholder_text = str(_random_system)
	_seed_input.text_changed.emit("")


func _system_input(value: String) -> void:
	var digits := value.strip_edges()
	var valid := digits.is_empty() or (digits.is_valid_int() and int(digits) > 0 and int(digits) <= 2147483647)
	_chart.visible = valid
	if valid: _chart.show_system(_random_system if digits.is_empty() else int(digits))


func _begin(expedition: bool = false) -> void:
	if expedition:
		_flow.new_game(_title_input.text, 0, "cube_sphere_m1_v1", _creature_template, true, true)
		return
	var seed_text: String = _seed_input.text.strip_edges()
	if not seed_text.is_empty() and (not seed_text.is_valid_int() or int(seed_text) < 1 or int(seed_text) > 2147483647):
		_show_error("Bitte einen Welt-Seed von 1 bis 2147483647 eingeben oder das Feld leer lassen.")
		_seed_input.grab_focus()
		return
	_flow.new_game(_title_input.text, _random_system if seed_text.is_empty() else int(seed_text), "cube_sphere_m1_v1", _creature_template, false, true)


func _choose_start_template() -> void:
	if is_instance_valid(_library_panel): return
	_library_panel = BlueprintLibraryPanel.new()
	_library_panel.start_mode = true
	var comparison_start: Dictionary = BlueprintLibraryPanel.Starter.standard_form()
	if not _creature_template.is_empty():
		var prior: Dictionary = BlueprintLibraryPanel.Starter.prepare(_creature_template, comparison_start)
		if prior.ok: comparison_start = prior.blueprint
	_library_panel.compare_current = func() -> Dictionary: return comparison_start.duplicate(true)
	_library_panel.prepare_template = func(package: Dictionary) -> Dictionary:
		return BlueprintLibraryPanel.Starter.prepare(package, BlueprintLibraryPanel.Package.Creature.create_default())
	_library_panel.template_chosen.connect(func(package: Dictionary):
		_creature_template = package.duplicate(true)
		_creature_template_builtin = _library_panel._entry().builtin
		_template_summary.text = _template_text()
		_reset_template.show()
		_library_panel._close())
	_library_panel.closed.connect(func(): _library_panel = null)
	add_child(_library_panel)


func _template_text() -> String:
	if _creature_template.is_empty(): return Text.text("BP_DEFAULT_START")
	var title: String = str(_creature_template.title)
	if _creature_template_builtin:
		title = Text.text("BP_START_" + str(_creature_template.design_id).trim_prefix("starter_").to_upper())
	return Text.format_text("BP_SELECTED_START", {"name": title})

func _show_slots() -> void:
	_clear("slots")
	_save_browser = load("res://ui/frontend/save_browser.gd").new()
	_save_browser.back_requested.connect(_show_home)
	add_child(_save_browser)

func _show_help() -> void:
	_clear("help")
	Style.label(_body, "STEUERUNG", 27)
	_help_text = Style.paragraph(_body, _flow.controls_text(), 21)
	var back := _action(_body, "Zurück", _show_home, "Back", "back", false, true)
	back.grab_focus()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(_library_panel): return
	if event.is_action_pressed("ui_cancel") and _page != "home":
		_show_home()
		get_viewport().set_input_as_handled()

func _show_error(message: String) -> void:
	_status.text = message
	_status.show()
	if _page == "new":
		# The status label reduces the scroll viewport on the next layout.
		# Scroll the whole row after that pass, including the reroll button.
		_reveal_seed.call_deferred()


func _reveal_seed() -> void:
	await get_tree().process_frame
	if _page != "new" or not is_instance_valid(_seed_input) or not _status.visible: return
	var row: Control = _seed_input.get_parent()
	_menu_scroll.scroll_vertical = maxi(0, roundi(row.position.y - 16.0))

static func _date(unix_time: int) -> String:
	if unix_time <= 0:
		return Text.text("Älterer Spielstand")
	return Text.date_time(unix_time)

static func _phase(value: int) -> String:
	return Text.text(["Kreatur", "Stamm", "Antike / Mittelalter", "Weltmacht", "Weltraum", "Multiversum"][clampi(value, 0, 5)])

func _language_changed(_locale: String) -> void:
	if _page == "new" and is_instance_valid(_template_summary):
		_template_summary.text = _template_text()
		_chart._select(_chart.selected)
		_reset_template.tooltip_text = Text.text("BP_DEFAULT_START")
	if _page == "help" and is_instance_valid(_help_text):
		_help_text.text = _flow.controls_text()
	if _page == "home" and is_instance_valid(_latest_summary) and not _latest.is_empty():
		_latest_summary.text = str(_latest.name)
		if is_instance_valid(_latest_phase): _latest_phase.text = _latest_information()
