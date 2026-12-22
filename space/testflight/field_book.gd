extends CenterContainer
## A paused logbook, with a page per planet or moon. Bearings stay local.
signal close
const Style = preload("res://ui/frontend/menu_style.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const D = preload("res://ui/design/design_system.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Ground = preload("res://space/testflight/landform.gd")
const HINTS := ["ECHO_LANDED","ECHO_LOW","ECHO_FAR"]
var _m: RefCounted
var _page := 0
var _heading: Label
var _all: Label
var _guide: Label
var _names: Array[Label] = []
var _notes: Array[Label] = []
var _buttons: Array[Button] = []
var _exit: Button

func _button(parent: Node, title: String, action: Callable, id: String) -> Button:
	var btn := Style.button(parent,title,action,id)
	btn.alignment=HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_font_size_override("font_size",17)
	btn.custom_minimum_size=Vector2(52,42)
	Trim.button(btn,"pine",10,6)
	return btn

func _row(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",13)
	parent.add_child(row)
	return row

func _stretch(label: Label) -> Label:
	label.size_flags_horizontal=SIZE_EXPAND_FILL
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	return label

func setup(model: RefCounted) -> void:
	name="FieldBook"
	_m=model
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hide()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Trim.frame("map",22,"normal",16))
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",8)
	col.custom_minimum_size.x=693
	panel.add_child(col)
	var title := _row(col)
	var stamp := TextureRect.new()
	stamp.texture=Plates.icon("space")
	stamp.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stamp.custom_minimum_size=Vector2(38,38)
	title.add_child(stamp)
	_stretch(Style.label(title,"ECHO_BOOK",28,D.ACCENT))
	_all=_stretch(Style.label(title,"",18,D.SOCIAL))
	_all.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	var nav := _row(col)
	_button(nav,"<",change.bind(-1),"PreviousWorld")
	_heading=_stretch(Style.label(nav,"",20,D.TEXT))
	_heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_button(nav,">",change.bind(1),"NextWorld")
	for i in 3:
		var strip := PanelContainer.new()
		strip.add_theme_stylebox_override("panel",Trim.frame("ink",12,"normal",9))
		col.add_child(strip)
		var row := _row(strip)
		var left := VBoxContainer.new()
		left.size_flags_horizontal=SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation",0)
		row.add_child(left)
		var label := Style.label(left,"",18,D.ACCENT)
		var note := Style.label(left,"",16,D.MUTED)
		_names.append(label)
		_notes.append(note)
		var btn := _button(row,"",_track.bind(i),"Track%d" % i)
		btn.custom_minimum_size.x=148
		_buttons.append(btn)
	var foot := _row(col)
	_guide=_stretch(Style.label(foot,"",16,D.MUTED))
	_guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_exit=_button(foot,"ECHO_CLOSE",close.emit,"CloseBook")
	Trim.button(_exit,"sun",14,6)

func open() -> void:
	_page=_m.sector*_m.worlds.size()+_m.local
	change(0)
	show()
	if _buttons[0].disabled: _exit.grab_focus()
	else: _buttons[0].grab_focus()

func _here() -> bool:
	return _page==_m.sector*_m.worlds.size()+_m.local and _m.near_port()

func _track(i: int) -> void:
	if not _here(): return
	var id: String = _m.worlds[_m.local].field.sites[i].id
	_m.research.target="" if _m.research.target==id else id
	_m.research.muted=_m.worlds[_m.local].id if _m.research.target=="" else ""
	close.emit()

func change(delta: int) -> void:
	var n: int = _m.worlds.size()
	_page=posmod(_page+delta,n*_m.systems.size())
	var system: Dictionary = _m.systems[floori(float(_page)/n)]
	var w: Dictionary = system.worlds[_page%n]
	var logbook: RefCounted = _m.research
	_all.text=tr("ECHO_SCOPE") % [logbook.records.size(),logbook.total]
	_heading.text="%s   /   %s      %d/3" % [system.title,w.title,logbook.count(w)]
	_guide.text=tr("ECHO_GUIDE" if _here() else "ECHO_AWAY")
	for i in 3:
		var item: Dictionary = w.field.sites[i]
		var known: bool = logbook.records.has(item.id)
		var title := tr("ECHO_"+item.kind) if known else tr("ECHO_SIGNAL") % (i+1)
		var locality := tr(w.field.zone(item.up))
		var action := _buttons[i]
		var marked: bool = logbook.target==item.id
		_names[i].text="%s    /    %s" % [title,locality]
		_names[i].add_theme_color_override("font_color",D.SOCIAL if known else D.ACCENT)
		_notes[i].text=tr("ECHO_"+item.kind+"_NOTE") if known else tr(HINTS[i])
		action.tooltip_text=Ground.coordinates(item.up)
		if _here():
			var d: float = logbook.distance(w,logbook.location(_m),item)
			var dist := tr("ECHO_METERS") % roundi(d) if d<1000 else "%.2f km" % (d*.001)
			if TranslationServer.get_locale().begins_with("de"): dist=dist.replace(".",",")
			_names[i].text+="    ·    "+dist
		else: _names[i].text+="    ·    "+Ground.coordinates(item.up)
		action.disabled=not _here()
		action.text=tr("ECHO_AIMED" if marked else "ECHO_AIM") if _here() else tr("ECHO_VISIT")
		Trim.button(action,"jade" if marked else "pine",10,6)
	var focus := get_viewport().gui_get_focus_owner()
	if visible and (focus==null or (focus is Button and focus.disabled)):
		_exit.grab_focus()
