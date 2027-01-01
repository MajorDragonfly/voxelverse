extends CanvasLayer

const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Group = preload("res://world/home_group/home_group_state.gd")
const Presentation = preload("res://ui/home_group/home_group_presentation.gd")
const Design = preload("res://ui/design/design_system.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Fields = preload("res://ui/design/field_icons.gd")

var controller: Node
var is_open: bool = false
var _owns_pause: bool = false
var _closing: bool = false
var _previous_mouse: int
var _previous_focus: WeakRef
var _surface: Control
var _list: VBoxContainer
var _message: Label
var _summary: Label
var _food: Label
var _hud: Label
var _establish: Button
var _close: Button
var _last_result: Dictionary = {}
var _font_scale: float = 1.0
var _overview: VBoxContainer
var _rename: VBoxContainer
var _entry: LineEdit
var _name_error: Label
var _editing_id := ""
var _return_focus: Button
var _songs: Label
var _spring: VBoxContainer
var _reserve: Label
var _guide: Button
var _share: Button
var tracking_shore := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 45
	_build()
	get_viewport().size_changed.connect(_layout)
	_layout()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_G or event.physical_keycode == KEY_G):
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed: return
		if not controller.is_active() or controller.actors.is_empty() or not Layout.gameplay_entries_visible(self, controller.player): return
		if event.shift_pressed:
			var water: Dictionary = controller.fetch_water()
			if water.ok: tracking_shore = false
			announce_water(water)
		else:
			controller.player.show_gameplay_message(Presentation.result_text(controller.collect_portion()), 2.4)
		refresh_status()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_N or event.physical_keycode == KEY_N):
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed or get_tree().paused: return
		if event.shift_pressed and controller.can_use_panel() and Layout.gameplay_entries_visible(self, controller.player):
			var result: Dictionary = controller.call_group()
			if result.code != "home.order_unavailable":
				controller.player.show_gameplay_message(Presentation.result_text(result), 2.0)
			get_viewport().set_input_as_handled()
		elif not event.shift_pressed and open_panel():
			get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if not is_open or not event is InputEventKey:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if not _editing_id.is_empty():
		if key == KEY_ESCAPE:
			if event.pressed and not event.echo: _cancel_edit()
			get_viewport().set_input_as_handled()
		elif key >= KEY_F1 and key <= KEY_F12:
			get_viewport().set_input_as_handled()
		return
	if key in [KEY_ESCAPE, KEY_N]:
		if event.pressed and not event.echo:
			close_panel()
		get_viewport().set_input_as_handled()
	elif key in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F12, KEY_K, KEY_J, KEY_P]:
		get_viewport().set_input_as_handled()

func open_panel() -> bool:
	if is_open or _closing or get_tree().paused or not controller.can_use_panel():
		return false
	_previous_mouse = Input.mouse_mode
	_previous_focus = weakref(get_viewport().gui_get_focus_owner())
	is_open = true
	_editing_id = ""
	_rename.hide()
	_overview.show()
	_close.text = "HOME_CLOSE"
	_owns_pause = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_surface.show()
	_last_result = {}
	_message.text = ""
	_refresh_members()
	_close.grab_focus()
	return true

func close_panel() -> void:
	if not is_open:
		return
	is_open = false
	_closing = true
	_surface.hide()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_release_pause()
	_closing = false

func _release_pause() -> void:
	if _owns_pause:
		_owns_pause = false
		get_tree().paused = false
		Input.mouse_mode = _previous_mouse
		var old: Control = _previous_focus.get_ref() if _previous_focus != null else null
		if is_instance_valid(old) and old.is_visible_in_tree():
			old.grab_focus()

func _exit_tree() -> void:
	if _owns_pause and get_tree() != null:
		_release_pause()

func _build() -> void:
	_hud = Label.new()
	_hud.add_to_group(&"hud_world_mask")
	_hud.text = Text.text("HOME_HUD")
	_hud.set_meta("home_font_size", 14)
	_hud.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_theme_font_size_override("font_size", 14)
	_hud.add_theme_color_override("font_color", Layout.MINT)
	_hud.add_theme_stylebox_override("normal", Layout.surface(8))
	_hud.minimum_size_changed.connect(_place_status.call_deferred)
	add_child(_hud)
	_surface = Control.new()
	_surface.theme = Design.theme()
	add_child(_surface)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(Design.INK, 0.73)
	_surface.add_child(shade)
	var center := CenterContainer.new()
	center.name = "Centre"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(690, 0)
	panel.add_theme_stylebox_override("panel", Layout.surface(26, 22))
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.add_theme_constant_override("separation", 14)
	panel.add_child(stack)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	stack.add_child(scroll)
	_overview = VBoxContainer.new()
	_overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overview.add_theme_constant_override("separation", 12)
	scroll.add_child(_overview)
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", 12)
	_overview.add_child(heading)
	heading.add_child(Fields.view("creature", 40, Design.ACCENT))
	var title := _label("HOME_TITLE", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Design.ACCENT)
	heading.add_child(title)
	_summary = _label("", 17)
	_overview.add_child(_summary)
	_summary.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_establish = _button("HOME_ESTABLISH", func() -> void: _result(controller.establish_home()))
	_establish.name = "EstablishHome"
	_establish.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_overview.add_child(_establish)
	_food = _label("", 16)
	_food.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_food.add_theme_color_override("font_color", Design.SOCIAL)
	_overview.add_child(_food)
	_build_spring()
	_songs = _label("",16)
	_songs.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_songs.add_theme_color_override("font_color", Design.ACCENT)
	_overview.add_child(_songs)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_overview.add_child(_list)
	_message = _label("", 17)
	_message.name = "Result"
	_message.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_overview.add_child(_message)
	var hint := _label("HOME_REST_HINT", 15)
	hint.add_theme_color_override("font_color", Design.MUTED)
	_overview.add_child(hint)
	_build_name_form(scroll)
	_close = _button("HOME_CLOSE", func() -> void:
		if _editing_id.is_empty(): close_panel()
		else: _cancel_edit())
	_close.name = "CloseHome"
	stack.add_child(_close)
	_surface.hide()

func _build_spring() -> void:
	_spring = VBoxContainer.new()
	_spring.add_theme_constant_override("separation", 6)
	_overview.add_child(_spring)
	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 9)
	_spring.add_child(summary)
	summary.add_child(Fields.view("water", 27, Design.ACCENT))
	_reserve = _label("", 16)
	_reserve.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_reserve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.add_child(_reserve)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_spring.add_child(actions)
	_guide = _button("LEAF_TRACK", _track_shore)
	_guide.name = "ShoreGuide"
	_guide.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Symbols.apply(_guide, "pin", 19)
	_share = _button("LEAF_SHARE", _share_water)
	_share.name = "ShareWater"
	_share.icon = Fields.icon("water", 20)
	for button in [_guide, _share]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)

func _track_shore() -> void:
	tracking_shore = not tracking_shore
	await close_panel()
	refresh_status()

func _share_water() -> void:
	await close_panel()
	if is_inside_tree() and is_instance_valid(controller) and controller.is_active():
		announce_water(controller.offer_water())

func announce_water(result: Dictionary) -> void:
	controller.player.show_gameplay_message(Presentation.result_text(result), 2.8)
	refresh_status()

func _refresh_spring(group: Dictionary) -> void:
	_spring.visible = _food.visible and group.get("schema") == Group.SCHEMA
	if not _spring.visible: return
	var count := int(group.get("water_store", 0))
	var values := {"count": count, "max": Group.WATER_CAPACITY, "load": Group.carried(group)}
	var levels: PackedStringArray = []
	for member: Dictionary in group.members:
		levels.append("%s %d %%" % [member.name, floori(Group.hydration(member))])
	values.levels = "   ·   ".join(levels)
	_reserve.text = Text.format_text("LEAF_RESERVE", values)
	var known := group.has("spring")
	_guide.visible = known
	_share.visible = count > 0
	if not known: return
	var bank := Group.Space.resolve(self, group.spring.bank)
	var distance: int = roundi(bank.distance_to(controller.player.global_position))
	_guide.text = Text.text("LEAF_STOP") if tracking_shore else Text.format_text("LEAF_TRACK", {"m": distance})
	_guide.disabled = Group.carried(group) > 0 or count >= Group.WATER_CAPACITY
	_guide.tooltip_text = Text.text("LEAF_RETURN" if Group.carried(group) > 0 else "LEAF_FULL" if count >= Group.WATER_CAPACITY else "LEAF_HINT")
	Trim.button(_guide, "jade" if tracking_shore else "ink")
	_share.disabled = controller.player.global_position.distance_to(controller.home_position()) > Group.NEST_RADIUS
	_share.tooltip_text = Text.text("HOME_TOO_FAR" if _share.disabled else "LEAF_WAIT")
	Trim.button(_share, "ink" if _share.disabled else "jade")

func _bearing(point: Vector3) -> int:
	# Direction relative to the live camera on the local tangent plane.
	var camera := get_viewport().get_camera_3d()
	if camera == null: return 12
	var delta: Vector3 = point - controller.player.global_position
	var up := Group.Space.up(self, controller.player.global_position)
	var forward := -camera.global_basis.z.slide(up).normalized()
	var clock := roundi(atan2(delta.dot(forward.cross(up)), delta.dot(forward)) * 12.0 / TAU)
	return posmod(clock - 1, 12) + 1

func _water_hint(group: Dictionary) -> String:
	if not group.has("spring"): return ""
	var carried := Group.carried(group)
	var home: Vector3 = controller.home_position()
	if carried > 0:
		if controller.player.global_position.distance_to(home) <= Group.NEST_RADIUS:
			return Text.format_text("LEAF_AWAY", {"count": carried})
		return Text.format_text("LEAF_BACK", {"count": carried, "hour": _bearing(home)})
	if int(group.get("water_store", 0)) >= Group.WATER_CAPACITY: return ""
	var bank := Group.Space.resolve(self, group.spring.bank)
	var distance: float = bank.distance_to(controller.player.global_position)
	if distance <= 2.4: return Text.text("LEAF_HINT")
	if tracking_shore:
		return Text.format_text("LEAF_WAY", {"m": roundi(distance), "hour": _bearing(bank)})
	return ""

func _build_name_form(scroll: ScrollContainer) -> void:
	_rename = VBoxContainer.new()
	_rename.add_theme_constant_override("separation", 16)
	_rename.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rename)
	var title := _label("HOME_RENAME", 26)
	title.add_theme_color_override("font_color", Design.ACCENT)
	_rename.add_child(title)
	_rename.add_child(_label("HOME_NAME_HINT", 17))
	_entry = LineEdit.new()
	_entry.name = "CompanionName"
	_entry.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_entry.max_length = 32
	_entry.set_meta("home_font_size", 20)
	_entry.custom_minimum_size.y = 54
	_entry.text_submitted.connect(func(_value: String) -> void: _save_name())
	_rename.add_child(_entry)
	_name_error = _label("", 17)
	_name_error.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_name_error.add_theme_color_override("font_color", Design.DANGER)
	_rename.add_child(_name_error)
	var save := _button("HOME_ACCEPT_NAME", _save_name)
	save.name = "SaveCompanionName"
	Symbols.apply(save, "check", 20)
	Trim.button(save, "jade")
	_rename.add_child(save)
	_rename.hide()

func _edit_name(identity: String, origin: Button) -> void:
	var member: Dictionary = controller.member_record(identity)
	if member.is_empty(): return
	_editing_id = identity
	_return_focus = origin
	_last_result = {}
	_message.hide()
	_overview.hide()
	_close.text = "HOME_CANCEL_NAME"
	_name_error.hide()
	_rename.show()
	_layout()
	_entry.text = member.name
	_entry.grab_focus()
	_entry.select_all()

func _cancel_edit() -> void:
	_editing_id = ""
	_last_result = {}
	_rename.hide()
	_overview.show()
	_close.text = "HOME_CLOSE"
	_layout()
	if is_instance_valid(_return_focus): _return_focus.grab_focus()

func _save_name() -> void:
	if not is_open or _editing_id.is_empty(): return
	_last_result = controller.rename_member(_editing_id, _entry.text)
	if not _last_result.ok:
		_name_error.text = Presentation.result_text(_last_result)
		_name_error.show()
		_entry.grab_focus()
		return
	var saved := _last_result
	_cancel_edit()
	_result(saved)

func _layout() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	# The game's 1920-wide stretch canvas otherwise reduces menu text below
	# readable sizes in smaller windows. Keep this layer in window-sized units.
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var window_size: Vector2 = Vector2(get_window().size)
	var factor: float = viewport_size.x / maxf(window_size.x, 1.0)
	transform = Transform2D(0.0, Vector2.ONE * factor, 0.0, Vector2.ZERO)
	var size: Vector2 = viewport_size / factor
	_font_scale = clampf(float(get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)
	_apply_fonts(self)
	_surface.size = size
	var panel: Control = _surface.get_node("Centre/Panel")
	panel.custom_minimum_size.x = maxf(280, minf(730 * _font_scale, size.x - 40))
	for row in _list.get_children():
		if row is GridContainer:
			# Large text in a narrow window needs a second row, never a
			# single orphaned letter on a long translated command.
			row.columns = 2 if row.get_child_count() == 4 and panel.custom_minimum_size.x < 665 * _font_scale else row.get_child_count()
	var scroll: Control = panel.get_node("Stack/Scroll")
	var height := 548 if _editing_id.is_empty() else 300
	scroll.custom_minimum_size.y = minf(height * _font_scale, maxf(100, size.y - 100 - 42 * _font_scale))
	_place_status()

func status_rect() -> Rect2:
	if not is_instance_valid(_hud) or not _hud.is_visible_in_tree(): return Rect2()
	return Layout.physical_rect(_hud)

func _place_status() -> void:
	if not is_inside_tree() or not is_instance_valid(_hud): return
	var screen := Layout.screen_size(self)
	var font := _hud.get_theme_font("font")
	var width := font.get_string_size(_hud.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _hud.get_theme_font_size("font_size")).x + 24
	_hud.size = Vector2(minf(ceilf(width), screen.x - Layout.dock_width(self) - 48), 0)
	_hud.position = Vector2(Layout.MARGIN, maxf(Layout.MARGIN, screen.y - Layout.MARGIN - _hud.size.y))

func _refresh_members() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var group: Dictionary = controller.group_state()
	_refresh_texts()
	if not str(controller.problem).is_empty() or group.is_empty():
		_surface.get_node("Centre/Panel/Stack/Scroll").scroll_vertical = 0
		return
	_add_order_row({})
	for i in group.members.size():
		_add_order_row(group.members[i], i == 0)
	_layout()

func _add_order_row(member: Dictionary, guard := false) -> void:
	var identity := str(member.get("id", ""))
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	_list.add_child(header)
	var personality := "guardian" if guard else "scout"
	var tone := Presentation.role_tone(personality)
	var icon := TextureRect.new()
	icon.texture = Symbols.texture("workers" if identity.is_empty() else Presentation.role_icon(personality), tone, 24)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	header.add_child(icon)
	var label := _label(Text.text("HOME_ALL") if identity.is_empty() else str(member.name), 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.set_meta("home_member_id", identity)
	header.add_child(label)
	if not identity.is_empty():
		var role := _label("HOME_GUARD" if guard else "HOME_SCOUT", 16)
		role.autowrap_mode = TextServer.AUTOWRAP_OFF
		role.mouse_filter = Control.MOUSE_FILTER_STOP
		role.tooltip_text = "HOME_GUARD_HINT" if guard else "HOME_SCOUT_HINT"
		role.add_theme_color_override("font_color", tone)
		header.add_child(role)
		var edit := _button("HOME_RENAME", Callable())
		edit.name = "RenameMember"
		edit.autowrap_mode = TextServer.AUTOWRAP_OFF
		Symbols.apply(edit, "rename", 18)
		Trim.button(edit, "ink")
		edit.pressed.connect(_edit_name.bind(identity, edit))
		header.add_child(edit)
	var row := GridContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	_list.add_child(row)
	for order in ["follow", "wait", "home"]:
		var text: String = Presentation.ORDER_KEYS[order]
		var button := _button(text, func() -> void: _result(controller.issue_order(order, identity)))
		button.autowrap_mode = TextServer.AUTOWRAP_OFF
		if not identity.is_empty() and member.order == order:
			Trim.button(button, "jade")
			Symbols.apply(button, "check", 20)
		button.name = order.capitalize() + ("All" if identity.is_empty() else "Member")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	if identity.is_empty(): return
	var fed: bool = controller.is_fed(member)
	var offer := _button("HOME_SATED" if fed else "HOME_SHARE", _offer.bind(identity))
	offer.name = "OfferMember"
	offer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var empty := int(controller.group_state().get("portions", 0)) == 0
	offer.disabled = empty or not controller.near_nest(identity)
	offer.tooltip_text = "HOME_NO_BERRIES" if empty else "HOME_TOO_FAR" if offer.disabled else "HOME_OFFER_HINT"
	Symbols.apply(offer, "food", 19)
	Trim.button(offer, "ink" if offer.disabled or fed else "sun")
	if not offer.disabled and not fed: offer.icon = Symbols.texture("food", Design.INK, 38)
	row.add_child(offer)

func _offer(identity: String) -> void:
	if not is_open: return
	await close_panel()
	if not is_inside_tree() or not is_instance_valid(controller) or not controller.is_active(): return
	var result: Dictionary = controller.offer_portion(identity)
	controller.player.show_gameplay_message(Presentation.result_text(result), 2.4)
	refresh_status()

func _result(result: Dictionary) -> void:
	_last_result = result.duplicate(true)
	_message.text = Presentation.result_text(_last_result)
	_message.add_theme_color_override("font_color", Design.SOCIAL if result.get("ok", false) else Design.DANGER)
	_refresh_members()
	_close.grab_focus()

func _update_hud_visibility() -> void:
	_hud.visible = not is_open and controller.can_use_panel() and Layout.gameplay_entries_visible(self, controller.player)

func _process(_delta: float) -> void:
	_update_hud_visibility()

func refresh_status() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	_update_hud_visibility()
	if not controller.problem.is_empty():
		_hud.text = Text.text("HOME_HUD_INVALID")
		return
	var group: Dictionary = controller.group_state()
	if group.is_empty():
		_hud.text = Text.text("HOME_HUD")
		return
	var distance: float = controller.player.global_position.distance_to(controller.home_position())
	var waiting: int = 0
	for actor in controller.actors.values():
		if is_instance_valid(actor) and actor.status_code in ["blocked", "unloaded"]:
			waiting += 1
	_hud.text = Presentation.hud_text(distance, waiting, group.members.size())
	if not _hud.visible: return
	var count := int(group.get("portions", 0))
	var hint := _water_hint(group)
	if not hint.is_empty():
		_hud.text += "  ·  " + hint
	elif count < Group.CAPACITY and controller.nearest_food(controller.player) != null:
		_hud.text += "  ·  " + Text.text("HOME_GATHER")
	elif count > 0:
		_hud.text += "  ·  " + Text.format_text("HOME_CARRY", {"count": count, "max": Group.CAPACITY})

func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.set_meta("home_font_size", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.set_meta("home_font_size", 18)
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.custom_minimum_size.y = 42
	button.add_theme_font_size_override("font_size", 18)
	match text:
		"HOME_ESTABLISH", "HOME_RELOCATE", "HOME_RETURN": Symbols.apply(button, "house", 20)
		"HOME_FOLLOW": Symbols.apply(button, "approach", 20)
		"HOME_WAIT": Symbols.apply(button, "pin", 20)
		"HOME_CLOSE": Symbols.apply(button, "back", 20)
	if action.is_valid(): button.pressed.connect(action)
	return button

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and is_inside_tree() and not is_queued_for_deletion():
		call_deferred("_refresh_language")

func _refresh_language() -> void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_instance_valid(controller) or not controller.is_inside_tree(): return
	# Keep the existing rows and actors; language changes issue no commands.
	_refresh_texts()
	refresh_status()
	_layout()

func _refresh_songs() -> void:
	var book := preload("res://core/progression/nest_songbook.gd")
	var learned: Array = get_node("/root/ProgressionService").nest_songs
	_songs.visible = controller.problem.is_empty()
	if learned.is_empty():
		_songs.text = Text.text("CHORUS_FIRST")
		return
	var titles := PackedStringArray()
	var performed := 0
	for i in learned.size():
		if learned[i].mastered: performed += 1
		titles.append(Text.text("CHORUS_" + book.SONGS[i]))
	_songs.text = Text.format_text("CHORUS_ALBUM", {"total":book.SONGS.size(), "won":performed, "list":" · ".join(titles)})
	_songs.text += "\n" + Text.text("CHORUS_GUIDE" if learned.size() < book.SONGS.size() else "CHORUS_ALL")


func _refresh_texts() -> void:
	_refresh_songs()
	var group: Dictionary = controller.group_state()
	_establish.text = Text.text("HOME_ESTABLISH" if group.is_empty() else "HOME_RELOCATE")
	_establish.disabled = not str(controller.problem).is_empty()
	_summary.text = Text.text("HOME_EMPTY" if group.is_empty() else "HOME_SUMMARY")
	_food.visible = not group.is_empty() and controller.problem.is_empty()
	_refresh_spring(group)
	if _food.visible:
		_food.text = Text.format_text("HOME_BERRIES", {"count": int(group.get("portions", 0)), "max": Group.CAPACITY})
	if not str(controller.problem).is_empty():
		_summary.text = Presentation.result_text({"code": controller.problem_code})
	_message.text = Presentation.result_text(_last_result)
	if not _editing_id.is_empty():
		_name_error.text = _message.text
	# Invalid saved data is already explained in the summary above the actions.
	_message.visible = not _last_result.is_empty() and _last_result.get("code", "") != controller.problem_code
	if not controller.problem.is_empty(): return
	for label: Node in _list.find_children("*", "Label", true, false):
		if not label.has_meta("home_member_id"): continue
		var identity: String = label.get_meta("home_member_id")
		if identity.is_empty():
			label.text = Text.text("HOME_ALL")
		else:
			var member: Dictionary = controller.member_record(identity)
			if not member.is_empty(): label.text = member.name

func _apply_fonts(node: Node) -> void:
	if node.has_meta("home_font_size"):
		node.add_theme_font_size_override("font_size", roundi(float(node.get_meta("home_font_size")) * _font_scale))
		if node is Button: node.custom_minimum_size.y = 42 * _font_scale
	for child in node.get_children(): _apply_fonts(child)
