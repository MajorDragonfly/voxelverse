extends CanvasLayer

const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
const Design = preload("res://ui/design/design_system.gd")
const Progress = preload("res://core/onboarding_progress.gd")
const Copy = preload("res://ui/frontend/guidance_text.gd")
const Development = preload("res://core/progression/development_path.gd")
const TribeText = preload("res://ui/tribe/tribe_presentation.gd")
const Keys = preload("res://core/input_preferences.gd")
const HINT_ACTIONS := ["primary_action", "inspection_mode", "jump", "move_forward", "move_left",
	"move_back", "move_right", "tribe_orbit", "tribe_focus_home", "tribe_focus_selection"]
var _expedition: RefCounted
var _tribal: RefCounted
var _saves: Node
var _flow: Node
var _player: Node
var _home: Node
var _panel: PanelContainer
var _heading: Label
var _title: Label
var _hint: Label
var _footer: Label
var _bar: ProgressBar
var _observe_timer: float = 0.0
var _help_parent: VBoxContainer
var _help_scroll: ScrollContainer
var _card_text_state: Array = []
var _card_scale: float = -1.0
var _card_layout_state: Array = []
var _help_layout_state: Array = []

func _ready() -> void:
	name = "FirstSteps"
	layer = 65
	process_mode = Node.PROCESS_MODE_ALWAYS
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_saves = get_node("/root/SaveGameService")
	_flow = get_parent()
	_tribal = preload("res://ui/frontend/tribal_guidance.gd").new(self)
	_expedition = preload("res://ui/tutorial/creature_expedition_guidance.gd").new(self)
	_saves.game_loaded.connect(func(_path: String):
		_expedition.invalidate()
		_observe_timer = 0.0)
	get_node("/root/LocaleManager").language_changed.connect(_language_changed)
	_panel = PanelContainer.new()
	_panel.name = "FirstStepsCard"
	_panel.add_to_group(&"hud_world_mask")
	_panel.theme = Style.theme()
	Layout.dock(_panel, 11)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_panel.add_child(box)
	_heading = Style.paragraph(box, "", 12)
	_heading.add_theme_color_override("font_color", Color("ffce7e"))
	_title = Style.paragraph(box, "", 17)
	_title.add_theme_color_override("font_color", Style.TEXT)
	_hint = Style.paragraph(box, "", 14)
	_hint.add_theme_color_override("font_color", Color("d4e4ea"))
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 3
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", Layout.pill(Color("081d24")))
	_bar.add_theme_stylebox_override("fill", Layout.pill(Layout.MINT))
	box.add_child(_bar)
	_footer = Style.paragraph(box, "", 12)
	_footer.add_theme_color_override("font_color", Color("a6c0cd"))
	_ignore_mouse(_panel)
	hide()

func _process(delta: float) -> void:
	_layout_help()
	var player: Node = get_tree().get_first_node_in_group(&"player")
	if player != _player:
		_bind_player(player)
	var home: Node = get_tree().get_first_node_in_group(&"home_group_controller")
	if home != _home:
		_bind_home(home)
	_tribal.bind(get_tree().get_first_node_in_group(&"tribe_controller"))
	var progress = _saves.guidance
	var expedition: bool = progress.expedition_guiding()
	if progress.expedition_active():
		_expedition.bind(_player, _tribal.tribe)
	else:
		_expedition.bind(null, null)
	if not expedition and not _expedition.announcing_delivery(): _tribal.refresh()
	if not _live_session() or get_tree().paused:
		hide()
		return
	_observe_timer -= delta
	if _observe_timer <= 0.0:
		_observe_timer = 0.5
		_observe_world()
	var phase: int = int(get_node("/root/GameState").current_phase)
	# Keep observing tutorial progress. Only yield the card while the
	# player has deliberately opened a competing guide on a narrow screen.
	if phase == 0 and Layout.screen_size(self).x < 1000.0:
		var prompt := _player.get_node_or_null("HUD/BehaviorActions")
		if prompt != null and prompt.has_method("compact_tracking") and prompt.compact_tracking():
			hide()
			return
	if expedition:
		var view: Dictionary = _expedition.card
		visible = not view.is_empty() and not bool(_player.get("inspection_mode_enabled"))
		if visible: _layout_card()
		return
	var step: String = progress.current_step()
	visible = phase == 0 and not step.is_empty() and not bool(_player.get("inspection_mode_enabled"))
	if not visible:
		return
	var chapter_id: String = progress.chapter_for(step)
	# Keep observing actions each frame, but rebuild presentation only when its
	# inputs change. Include actual InputMap codes, even for direct rebinding.
	var completed: int = progress.chapter_completed(chapter_id)
	var keyboard_layout: int = 0 if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_current_layout()
	var text_state: Array = [step, chapter_id, completed, TranslationServer.get_locale(), keyboard_layout, _hint_bindings()]
	if text_state != _card_text_state:
		_card_text_state = text_state
		_heading.text = Text.format_text("GUIDE_CARD_COUNT", {"chapter": Copy.chapter(chapter_id), "done": completed, "total": Progress.CHAPTER_STEPS[chapter_id].size()})
		_title.text = Copy.title(step)
		_hint.text = hint(step)
		_footer.text = Text.text("GUIDE_FOOTER")
		_card_layout_state.clear()
	_bar.value = 100.0 * progress.amount(step) / float(Progress.GOALS[step])
	_layout_card()

func _layout_card() -> void:
	var scaling := clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)
	if scaling != _card_scale:
		_card_scale = scaling
		_heading.add_theme_font_size_override("font_size", roundi(12 * scaling))
		_title.add_theme_font_size_override("font_size", roundi(17 * scaling))
		_hint.add_theme_font_size_override("font_size", roundi(14 * scaling))
		_footer.add_theme_font_size_override("font_size", roundi(12 * scaling))
		_card_layout_state.clear()
	var screen := Layout.screen_size(self)
	var width := minf(350.0, screen.x * 0.44) if scaling > 1.0 else (292.0 if screen.x >= 1000 else 248.0)
	var layout_state: Array = [screen, Layout.canvas_scale(self), width, _panel.size.y]
	if layout_state != _card_layout_state:
		_card_layout_state = layout_state
		Layout.place(_panel, Rect2(Vector2(16, 0), Vector2(width, 0)))
		Layout.place(_panel, Rect2(Vector2(16, screen.y - 108 - _panel.size.y), _panel.size))

func _hint_bindings() -> Array:
	var bindings: Array = []
	for action: String in HINT_ACTIONS:
		var codes: Array[int] = []
		for event: InputEvent in InputMap.action_get_events(action):
			codes.append(Keys.event_code(event))
		bindings.append(codes)
	return bindings

func _bind_player(player: Node) -> void:
	if is_instance_valid(_player) and _player.has_signal("guidance_action") and _player.guidance_action.is_connected(_record_action):
		_player.guidance_action.disconnect(_record_action)
	_player = player
	_observe_timer = 0.0
	if is_instance_valid(player) and player.has_signal("guidance_action"):
		player.guidance_action.connect(_record_action)

func _bind_home(home: Node) -> void:
	if is_instance_valid(_home) and _home.order_committed.is_connected(_record_order):
		_home.order_committed.disconnect(_record_order)
	_home = home
	if is_instance_valid(_home):
		_home.order_committed.connect(_record_order)

func _live_session() -> bool:
	return _flow.can_pause() and _saves.session_active and is_instance_valid(_player) and _player.has_signal("guidance_action") and not bool(_player.get("is_dead"))

func _record_action(action: String, value: float) -> void:
	if _live_session() and not get_tree().paused and int(get_node("/root/GameState").current_phase) == 0:
		_record(action, value)

func _record(action: String, value: float = 1.0) -> void:
	var before: int = _saves.guidance.completed_count()
	if _saves.guidance.record(action, value) and _saves.guidance.completed_count() > before:
		_saves.schedule_autosave(2.0)

func _record_order(order: String) -> void:
	# Deliberate commands are issued in a paused home panel. Only its successful
	# commit emits this signal; a rolled-back save never earns a checkmark.
	if _live_session() and int(get_node("/root/GameState").current_phase) == 0 and order in ["follow", "home"]:
		_observe_world()
		if _saves.guidance.done("home"):
			_record("command")

func _observe_world() -> void:
	if _saves.guidance.expedition_active():
		_expedition.observe()
		var view: Dictionary = _expedition.card
		if not view.is_empty() and _card_text_state != ["expedition", view]:
			_card_text_state = ["expedition", view]
			_heading.text = view.heading
			_title.text = view.title
			_hint.text = view.hint
			_footer.text = view.footer
			_bar.value = 100.0 * _saves.guidance.data.expedition.completed.size() / Progress.EXPEDITION_STEPS.size()
			_card_layout_state.clear()
		if _saves.guidance.expedition_guiding(): return
	if not _live_session() or _saves.guidance.current_step().is_empty():
		return
	var state: Node = get_node("/root/GameState")
	var home: Dictionary = Development.read_home(state.campaign.data, str(state.active_body_id))
	if home.status == "saved":
		_record("home")
		# Recover successful orders already persisted before this UI was bound.
		for member: Dictionary in state.campaign.data.bodies[state.active_body_id].home_group.members:
			if member.order in ["follow", "home"]:
				_record("command")
	var tribe: Node = get_tree().get_first_node_in_group(&"tribe_controller")
	if int(state.current_phase) == 1 and tribe != null and tribe.is_active():
		_record("tribe")

func hint(step: String) -> String:
	return Copy.hint(step)

func context_hint() -> String:
	if not _live_session():
		return Text.text("GUIDE_CONTEXT_WORLD")
	var state: Node = get_node("/root/GameState")
	if int(state.current_phase) != 0:
		return Text.text("GUIDE_TRIBAL_INTRO")
	var step: String = _saves.guidance.current_step()
	if step == "eat" and _player.get_hunger_ratio() >= 0.99:
		return Text.text("GUIDE_CONTEXT_FULL")
	if step == "drink" and _player.get_thirst_ratio() >= 0.99:
		return Text.text("GUIDE_CONTEXT_HYDRATED")
	if step == "tribe":
		var tribe: Node = get_tree().get_first_node_in_group(&"tribe_controller")
		if tribe != null:
			var reasons: Array = tribe.blockers()
			return TribeText.legacy_status(str(reasons[0])) if not reasons.is_empty() else Text.text("GUIDE_CONTEXT_READY")
	return Text.text("GUIDE_CONTEXT_ANY_ORDER")


func build_help(parent: VBoxContainer) -> void:
	_help_parent = parent
	_help_layout_state.clear()
	var creature_phase: bool = int(get_node("/root/GameState").current_phase) == 0
	var body := VBoxContainer.new()
	body.name = "GuidanceHelp"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(body)
	var progress = _saves.guidance
	var expedition: bool = progress.expedition_guiding()
	var title_key: String = "DEMO_ROUTE_TITLE" if expedition else ("GUIDE_TITLE" if creature_phase else "GUIDE_TRIBAL_TITLE")
	Style.paragraph(body, Text.text(title_key), 26)
	var scroll := ScrollContainer.new()
	scroll.name = "GuidanceChapters"
	_help_scroll = scroll
	scroll.custom_minimum_size.y = 300
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if expedition:
		var active_step: String = progress.expedition_step()
		var retired: Array[String] = []
		if progress.expedition_done("tribe"): retired = progress.unfinished_creature_stops()
		for step: String in Progress.EXPEDITION_STEPS:
			var title: String = Text.text("DEMO_STEP_" + step.to_upper())
			if step in retired:
				Style.paragraph(list, Text.format_text("DEMO_ROUTE_SKIPPED_STEP", {"step": title}), 18)
			else:
				Style.paragraph(list, ("✓ " if progress.expedition_done(step) else "○ ") + title, 18)
			if step == active_step: Style.paragraph(list, _expedition.hint(step), 16)
		if active_step == "tribe" and _expedition.return_planet < 0 and is_instance_valid(_tribal.tribe):
			Style.button(list, Text.text("TRIBE_AGE_ENTRY"), _open_expedition_confirmation, "ExpeditionTribalAgeEntry")
		Style.button(list, Text.text("DEMO_LEAVE_ROUTE"), _set_expedition_hints.bind(false), "LeaveExpeditionHints")
		_layout_help()
		return
	if progress.expedition_active():
		if progress.expedition_done("gather"):
			Style.paragraph(list, _expedition.heading() + "\n" + Text.text("DEMO_ROUTE_FINISHED"), 18)
			for step: String in progress.unfinished_creature_stops():
				Style.paragraph(list, Text.format_text("DEMO_ROUTE_SKIPPED_STEP", {"step": Text.text("DEMO_STEP_" + step.to_upper())}), 16)
		else:
			Style.button(list, Text.text("DEMO_ROUTE_RESUME"), _set_expedition_hints.bind(true), "ResumeExpeditionHints")
	Style.paragraph(list, Text.text("GUIDE_INTRO" if creature_phase else "GUIDE_TRIBAL_INTRO"), 18)
	if creature_phase: Style.paragraph(list, context_hint(), 18)
	else:
		var context_source := preload("res://ui/tutorial/tribal_context_source.gd").new()
		context_source.bind(get_tree().get_first_node_in_group(&"tribe_controller"))
		var advice = preload("res://ui/tutorial/tribal_context_guidance.gd")
		var context: Dictionary = advice.render(advice.resolve(_saves.guidance, context_source.read(true)))
		context_source.bind(null)
		if not context.is_empty():
			Style.paragraph(list, context.title, 20)
			Style.paragraph(list, context.reason, 18)
			Style.paragraph(list, context.next, 18)
	var supported: bool = _saves.guidance.supported()
	var chapters: Array = Progress.CHAPTERS if creature_phase else Progress.TRIBE_CHAPTERS
	for chapter_id: String in chapters:
		var steps: Array = Progress.CHAPTER_STEPS[chapter_id] if creature_phase else Progress.TRIBE_CHAPTER_STEPS[chapter_id]
		var done: int = _saves.guidance.chapter_completed(chapter_id) if creature_phase else _saves.guidance.tribal_completed(chapter_id)
		var heading: String = Text.format_text("GUIDE_CARD_COUNT", {"chapter": Copy.chapter(chapter_id), "done": done, "total": steps.size()})
		Style.paragraph(list, heading, 22)
		var choose := Style.button(list, Text.format_text("GUIDE_CHOOSE", {"chapter": Copy.chapter(chapter_id)}), select_chapter.bind(chapter_id), "GuideChapter_" + chapter_id)
		choose.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		choose.disabled = not supported or done == steps.size()
		for step: String in steps:
			var complete: bool = _saves.guidance.done(step) if creature_phase else _saves.guidance.tribal_done(step)
			Style.paragraph(list, ("✓ " if complete else "○ ") + Copy.title(step), 20)
			Style.paragraph(list, Copy.hint(step, true), 18)
	var completed: int = _saves.guidance.completed_count() if creature_phase else _saves.guidance.tribal_completed()
	var total: int = Progress.STEPS.size() if creature_phase else Progress.TRIBE_STEPS.size()
	var message: String = Text.format_text("GUIDE_TOTAL", {"done": completed, "total": total})
	if not supported:
		message = Text.text("GUIDE_FUTURE")
	elif (_saves.guidance.done("tribe") if creature_phase else completed == total):
		message = Text.text("GUIDE_FINISHED") + " · " + message
	elif bool(_saves.guidance.data.skipped if creature_phase else _saves.guidance.data.tribal.skipped):
		message += " " + Text.text("GUIDE_DISABLED")
	Style.paragraph(list, message, 18)
	Style.button(list, Text.text("GUIDE_RESTART"), restart, "RestartFirstSteps").disabled = not supported
	Style.button(list, Text.text("GUIDE_SKIP"), skip, "SkipFirstSteps").disabled = not supported or (_saves.guidance.current_step().is_empty() if creature_phase else _saves.guidance.tribal_step().is_empty())

	_layout_help()

func _set_expedition_hints(enabled: bool) -> void:
	_saves.guidance.set_expedition_hints(enabled)
	_observe_timer = 0.0
	_saves.schedule_autosave(0.2)
	_flow.resume()

func _open_expedition_confirmation() -> void:
	if not _flow.pause_open or not _saves.guidance.expedition_guiding() or _saves.guidance.expedition_step() != "tribe" or not is_instance_valid(_tribal.tribe): return
	_flow.resume()
	_tribal.tribe.panel.open_confirmation()

func _layout_help() -> void:
	if not is_instance_valid(_help_scroll) or not _help_scroll.is_visible_in_tree():
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var scaling := clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)
	var layout_state: Array = [_help_scroll.get_instance_id(), viewport_size, scaling]
	if layout_state == _help_layout_state:
		return
	_help_layout_state = layout_state
	var panel: Control = _help_parent.get_parent()
	panel.custom_minimum_size.x = minf(700, viewport_size.x - 48)
	_help_scroll.custom_minimum_size.y = clampf(viewport_size.y - 180, 100, 500)
	_apply_help_fonts(_help_parent.get_node("GuidanceHelp"), scaling)

func _apply_help_fonts(node: Node, factor: float) -> void:
	if node is Label or node is Button:
		if not node.has_meta("guidance_base_font"):
			node.set_meta("guidance_base_font", node.get_theme_font_size("font_size"))
		node.add_theme_font_size_override("font_size", roundi(float(node.get_meta("guidance_base_font")) * factor))
	for child in node.get_children():
		_apply_help_fonts(child, factor)

func _language_changed(_locale: String) -> void:
	if is_instance_valid(_help_parent) and _help_parent.is_visible_in_tree():
		var previous := _help_parent.get_node_or_null("GuidanceHelp")
		if previous != null:
			_help_parent.remove_child(previous)
			previous.queue_free()
			build_help(_help_parent)
			_help_parent.move_child(_help_parent.get_node("GuidanceHelp"), 0)

func select_chapter(chapter_id: String) -> void:
	var tribal: bool = int(get_node("/root/GameState").current_phase) == 1
	var accepted: bool = _saves.guidance.select_tribal(chapter_id) if tribal else _saves.guidance.select_chapter(chapter_id)
	if not accepted: return
	_observe_timer = 0.0
	_saves.schedule_autosave(0.2)
	_flow.resume()
	if tribal: _tribal.refresh()

func restart() -> void:
	if not _saves.guidance.supported(): return
	if int(get_node("/root/GameState").current_phase) == 1:
		_saves.guidance.restart_tribal()
	else:
		_saves.guidance.restart_creature()
	_observe_timer = 0.0
	_saves.schedule_autosave(0.2)
	_flow.resume()

func skip() -> void:
	if int(get_node("/root/GameState").current_phase) == 1:
		_saves.guidance.skip_tribal()
	else:
		_saves.guidance.skip()
	_saves.schedule_autosave(0.2)
	_flow.resume()

func _exit_tree() -> void:
	if _expedition != null: _expedition.bind(null, null)
	if _tribal != null: _tribal.bind(null)

func _ignore_mouse(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)
