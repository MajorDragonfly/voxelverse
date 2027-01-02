extends VBoxContainer
## Compact extension inside the EXISTING tribal HUD. No second pause owner.
const Style = preload("res://ui/progression_style.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const PHASES := {"approach":"RIDE_APPROACH","mount":"RIDE_MOUNTING","travel":"RIDE_TRAVEL","dismount":"RIDE_DOWN"}
const ORDERS := {"follow":"RIDE_HEEL","wait":"RIDE_WAIT","home":"RIDE_HOME"}
var title_label: Label
var runtime: Node
var targets: OptionButton
var detail: Label
var rations: Label
var buttons: Dictionary = {}
var _ids: Array[String] = []
var _names: Array[String] = []

func _ready() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	title_label = Style.label("", 17, Style.SOCIAL)
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(title_label)
	targets = OptionButton.new()
	targets.custom_minimum_size.x = 190
	targets.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	targets.clip_text = true
	targets.focus_mode = Control.FOCUS_ALL
	row.add_child(targets)
	var actions := HFlowContainer.new()
	add_child(actions)
	for entry: Array in [
		["approach","RIDE_APPROACH_PET",func(): runtime.approach(selected_id())],
		["offer","RIDE_OFFER",func(): runtime.offer(selected_id())],
		["cancel","RIDE_CANCEL",func(): runtime.cancel(selected_id())],
		["abandon","RIDE_ABANDON",func(): runtime.abandon(selected_id())],
		["ride","RIDE_ORDER",func(): runtime.tribe.riding.aim(selected_id())],
		["close_ride","RIDE_CLOSE",func(): runtime.tribe.riding.aim(selected_id(),true)],
		["follow","RIDE_HEEL",func(): runtime.issue_command(selected_id(),"follow")],
		["wait","RIDE_WAIT",func(): runtime.issue_command(selected_id(),"wait")],
		["home","RIDE_HOME",func(): runtime.issue_command(selected_id(),"home")],
		["camera","RIDE_FOLLOW",_camera],["stop_ride","RIDE_STOP",func(): runtime.tribe.riding.stop()]]:
		var button := Style.button(Text.text(entry[1]))
		button.set_meta("key",entry[1])
		button.custom_minimum_size.y = 40
		button.add_theme_font_size_override("font_size",16)
		Style.Trim.button(button,"sun" if entry[0] == "ride" else "pine",8,5)
		if entry[0] == "ride":
			Symbols.apply(button,"saddle",21)
			button.icon = Symbols.texture("saddle",Color("402819"),42)
		button.pressed.connect(entry[2])
		button.focus_mode = Control.FOCUS_ALL
		button.focus_entered.connect(func(): runtime.tribe.panel._scroll_to_detail(button))
		actions.add_child(button)
		buttons[entry[0]] = button
	detail = Style.label("", 15, Style.MUTED)
	add_child(detail)
	rations = Style.label("", 15, Style.SOCIAL)
	add_child(rations)
	targets.item_selected.connect(func(_index: int): refresh())
	hide()

func _camera() -> void:
	runtime.tribe.riding.following = not runtime.tribe.riding.following
	refresh()

func selected_id() -> String:
	return _ids[targets.selected] if targets.selected >= 0 and targets.selected < _ids.size() else ""

func refresh() -> void:
	visible = runtime._ready_runtime and runtime.tribe._active and runtime.tribe.panel.animal_panel_open
	if not visible: return
	var ids: Array[String] = []
	var names: Array[String] = []
	for actor: Node3D in runtime.visible_animals():
		var id: String = actor.get_campaign_identity()["object_id"]
		if id in ids: continue
		var record: Dictionary = runtime.controller.record(id)
		ids.append(id)
		var title: String = actor.get_display_name()
		names.append(title + " · " + Text.text("RIDE_OWNED" if record.get("status") == "tamed" else "RIDE_DEAD" if actor.is_dead else "RIDE_WILD"))
	if ids != _ids or names != _names:
		var previous: String = selected_id()
		_ids = ids
		_names = names
		targets.clear()
		for title: String in names: targets.add_item(title)
		targets.select(maxi(0, _ids.find(previous)) if not _ids.is_empty() else -1)
	title_label.text = Text.text("TRIBE_TAMING_TAB")
	var riding: Node = runtime.tribe.riding
	var trip: Dictionary = riding.job()
	var active := not trip.is_empty()
	if active and trip.animal_id in _ids: targets.select(_ids.find(trip.animal_id))
	targets.disabled = active
	var record: Dictionary = runtime.controller.record(selected_id())
	var owned: bool = record.get("status") == "tamed"
	var handler: String = trip.resident_id if active else runtime.chosen_handler()
	var selected: Dictionary = runtime.tribe.member_record(handler)
	var loaded: bool = not active and not owned and not _ids.is_empty() and runtime.carrying_goods()
	var prefix := Text.format_text("RIDE_HANDLER",{"name":selected.get("name",Text.text("RIDE_PICK"))})
	if not record.is_empty() and not active:
		prefix += "   ·   " + Text.format_text("RIDE_TRUST",{"amount":roundi(record.trust)}) + "   ·   " + Text.text(ORDERS[record.order])
	var note: String = Text.text("RIDE_NONE") if _ids.is_empty() else runtime.note_for(selected_id())
	var reason: String = ""
	if owned and not active:
		reason = riding.problem(handler, selected_id()) if runtime.is_active() else "TAMING_PAUSED"
	_update_rations(selected_id() if not owned and not active else "")
	if active:
		var meters := Space.resolve(runtime.tribe,selected.destination).distance_to(Space.resolve(runtime.tribe,selected.position))
		var phase: String = "RIDE_BLOCK" if selected.blocked else PHASES[trip.phase]
		note = Text.format_text("RIDE_STATE",{"name":selected.name,"phase":Text.text(phase),"meters":ceili(meters)})
	elif owned and reason != "": note = Text.text(reason)
	elif owned and (note.is_empty() or note == Text.text("RIDE_AIM")): note = Text.text("RIDE_READY")
	elif loaded: note = Text.text("NEIGHBOR_CARRIERS_BUSY")
	elif not owned:
		var approach: Dictionary = runtime.approach_hint(selected_id())
		if not approach.is_empty(): note = Text.text(approach.key) + " · %.1f m" % approach.meters
	detail.text = prefix + "\n" + note
	for key: String in buttons:
		var button: Button = buttons[key]
		button.text = Text.text(button.get_meta("key"))
		button.disabled = not runtime.is_active() or _ids.is_empty()
		if key in ["approach", "offer"]:
			button.disabled = button.disabled or loaded
			button.tooltip_text = note if loaded else ""
		if active:
			button.visible = key in ["stop_ride","camera"]
			if key == "camera" and riding.following: button.text = Text.text("RIDE_FREE")
			if key == "stop_ride":
				if trip.phase in ["approach","mount"]: button.text = Text.text("RIDE_CANCEL")
				button.disabled = button.disabled or trip.stop or trip.phase == "dismount"
		else:
			button.visible = key in (["ride","close_ride","follow","wait","home"] if owned else ["approach","offer","cancel","abandon"])
			if key in ["ride","close_ride"]:
				button.disabled = button.disabled or reason != ""
				button.tooltip_text = Text.text(reason if reason != "" else "RIDE_NEAR" if key == "close_ride" else "RIDE_READY")

func _update_rations(id: String) -> void:
	var needed: int = runtime.food_needed(id) if not id.is_empty() else -1
	rations.visible = needed > 0
	if not rations.visible:
		rations.text = ""
		return
	var stock: int = runtime.tribe.village().stock.food
	rations.text = Text.format_text("TAMING_SHORT" if stock < needed else "TAMING_COST",
		{"amount": needed, "stock": stock, "missing": maxi(0, needed - stock)})
	rations.add_theme_color_override("font_color", Style.Design.ACCENT if stock < needed else Style.SOCIAL)
