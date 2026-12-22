extends Control
signal resume
signal return_to_title
signal destination(system: int, index: int)

const Style = preload("res://ui/frontend/menu_style.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const D = preload("res://ui/design/design_system.gd")
const MODES := {"pad":"FLIGHT_PAD", "ascend":"FLIGHT_ASCEND", "pilot":"FLIGHT_PILOT",
	"course":"FLIGHT_COURSE", "descend":"FLIGHT_DESCEND", "jump":"FLIGHT_JUMP"}
var m: RefCounted
var camera: Camera3D
var chart := CenterContainer.new()
var _systems: Array[Button] = []
var _sites: Array[Button] = []
var _caption: Label
var _resume: Button
var _selection := 0
var _warn := 0.0
var _panel := Trim.frame("map", 12)
var _bar := Trim.frame("ink", 10)
var _space := Plates.icon("space")
var _ship := Plates.icon("fleet")

func setup(model: RefCounted, lens: Camera3D) -> void:
	m = model
	camera = lens
	name = "FlightHUD"
	theme = Style.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_child(chart)
	chart.name = "Chart"
	chart.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	chart.hide()
	_build_chart()
	get_node("/root/LocaleManager").language_changed.connect(_refresh_locale)

func _refresh_locale(_locale: String) -> void:
	if chart.visible: _choose(_selection)
	queue_redraw()

func _button(parent: Node, action: Callable, id: String, key := "") -> Button:
	var b := Style.button(parent, key, action, id)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 49
	b.add_theme_font_size_override("font_size",19)
	Trim.button(b,"pine",14,7)
	return b

func _build_chart() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",Trim.frame("map",24, "normal",20))
	chart.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation",10)
	panel.add_child(col)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation",16)
	col.add_child(title)
	Style.label(title,"FLIGHT_CHART",32,D.ACCENT)
	_caption = Style.label(title,"FLIGHT_PAUSED",18,D.MUTED)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.size_flags_horizontal = SIZE_EXPAND_FILL
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var rows := HBoxContainer.new()
	col.add_child(rows)
	rows.add_theme_constant_override("separation",16)
	var star := VBoxContainer.new()
	var sites := VBoxContainer.new()
	for c: VBoxContainer in [star,sites]:
		rows.add_child(c)
		c.add_theme_constant_override("separation",6)
	star.custom_minimum_size.x = 322
	sites.custom_minimum_size.x = 530
	sites.size_flags_horizontal = SIZE_EXPAND_FILL
	Style.label(star,"FLIGHT_SYSTEM",19,D.SOCIAL)
	Style.label(sites,"FLIGHT_WORLDS",19,D.SOCIAL)
	for i in m.systems.size():
		var b := _button(star,_choose.bind(i),"System%d" % i)
		b.icon = _space
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width",28)
		b.add_theme_constant_override("h_separation",12)
		_systems.append(b)
	for i in m.worlds.size():
		_sites.append(_button(sites,_set_course.bind(i),"Destination%d" % i))
	col.add_child(HSeparator.new())
	for key: String in ["FLIGHT_MOVE","FLIGHT_RISE","FLIGHT_NAV"]:
		Style.label(col,key,18,D.MUTED)
	var actions := HBoxContainer.new()
	col.add_child(actions)
	actions.add_theme_constant_override("separation",14)
	_button(actions,return_to_title.emit,"ReturnToTitle","FLIGHT_TITLE")
	_resume = _button(actions,resume.emit,"ResumeGame","FLIGHT_BACK")
	Trim.button(_resume,"sun",14,7)

func open_chart() -> void:
	_choose(m.sector)
	chart.show()
	_resume.grab_focus()

func _choose(index: int) -> void:
	_selection = index
	var busy: bool = m.mode not in ["pad","ascend","pilot","course"]
	_caption.text = tr("FLIGHT_BUSY") if busy else tr("FLIGHT_PAUSED")
	for i in _systems.size():
		var s: Dictionary = m.systems[i]
		var count := 0
		for body: Dictionary in s.worlds:
			if m.stamps.has(body.id): count += 1
		var b := _systems[i]
		b.text = "%s   ·   %d/%d" % [s.title,count,s.worlds.size()]
		b.tooltip_text = tr("FLIGHT_BINARY") if s.binary else tr("FLIGHT_SYSTEM")
		Trim.button(b,"jade" if i == index else "ink",14,7)
	for i in _sites.size():
		var w: Dictionary = m.systems[index].worlds[i]
		var here: bool = m.mode == "pad" and index == m.sector and i == m.local
		var kind := tr("FLIGHT_MOON") if w.kind == "moon" else tr("FLIGHT_PLANET")
		var action := tr("FLIGHT_COURSE_TO") if index == m.sector else tr("FLIGHT_JUMP_TO")
		if m.stamps.has(w.id): kind += "  ·  " + tr("FLIGHT_VISITED")
		_sites[i].text = "%s    %s    /    %s" % [w.title,kind,tr("FLIGHT_HERE") if here else action]
		_sites[i].disabled = busy or here
		Trim.button(_sites[i],"jade" if index == m.sector and i == m.target else "pine",14,7)

func _set_course(i: int) -> void:
	destination.emit(_selection,i)

func far_from_port() -> void:
	_warn = 2.2

func tick(dt: float) -> void:
	_warn = maxf(0.0,_warn-dt)
	queue_redraw()

func _text(at: Vector2, width: float, msg: String, sz: int, tint: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := get_theme_default_font()
	while sz > 14 and font.get_string_size(msg,align,-1,sz).x > width: sz -= 1
	draw_string(font,at,msg,align,width,sz,tint)

func _draw() -> void:
	if not is_instance_valid(camera) or m == null: return
	if chart.visible:
		draw_rect(Rect2(Vector2.ZERO,size),Color(D.INK,0.64))
		return
	if m.mode == "jump": _jump()
	elif m.mode in ["pilot","course"]: _marker()
	var body: Dictionary = m.worlds[m.local]
	var system: Dictionary = m.systems[m.sector]
	var mode := tr(MODES[m.mode])
	var width := minf(398, size.x*0.39)
	draw_style_box(_panel,Rect2(24,22,width,98))
	draw_texture_rect(_ship,Rect2(45,34,36,36),false)
	_text(Vector2(102,58),width-96,system.title+"  /  "+body.title,23,D.TEXT)
	var stats := tr("FLIGHT_STATUS") % [roundi(m.velocity.length()),maxi(0,roundi(m.height(m.local)-3.6))]
	_text(Vector2(44,94),width-40,mode+"   ·   "+stats,19,D.SOCIAL)
	var x := size.x-width-24.0
	draw_style_box(_bar,Rect2(x,22,width,98))
	draw_texture_rect(_space,Rect2(x+18,34,36,36),false)
	_text(Vector2(x+76,58),width-94,tr("FLIGHT_TARGET")+"   "+m.route_label(),22,D.ACCENT)
	var range_m := roundi(m.pos.distance_to(m.pad(m.target)))
	var detail := tr("FLIGHT_DIST") % range_m
	if m.mode not in ["ascend","descend","jump"]:
		detail += "   ·   "+tr("FLIGHT_CYCLE")
	else:
		detail = mode
	_text(Vector2(x+20,94),width-40,detail,19,D.MUTED)
	_footer(body.title)

func _footer(here: String) -> void:
	var hints: Array[String] = []
	match m.mode:
		"pad": hints = [tr("FLIGHT_START"),tr("FLIGHT_FLY"),tr("FLIGHT_NEXT")]
		"ascend": hints = [tr("FLIGHT_LIFTING"),tr("FLIGHT_STOP") if m.route_queued() else tr("FLIGHT_FLY")]
		"descend": hints = [tr("FLIGHT_GEAR")]
		"jump": hints = [tr("FLIGHT_SHIFT") % m.route_label()]
		"course": hints = [tr("FLIGHT_STOP")]
		"pilot":
			if m.safety > 0.0: hints.append(tr("FLIGHT_LIMIT"))
			elif _warn > 0.0: hints.append(tr("FLIGHT_FAR"))
			else:
				if m.target != m.local or not m.near_port(): hints.append(tr("FLIGHT_FLY"))
				if m.near_port(): hints.append(tr("FLIGHT_LAND") % here)
				else: hints.append(tr("FLIGHT_STEER"))
				hints.append(tr("FLIGHT_NEXT"))
	hints.append(tr("FLIGHT_MAP"))
	var line := "     /     ".join(hints)
	var width := minf(size.x-48,get_theme_default_font().get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+58)
	var x := (size.x-width)*0.5
	draw_style_box(_panel,Rect2(x,size.y-84,width,60))
	_text(Vector2(x+18,size.y-45),width-36,line,21,D.TEXT,HORIZONTAL_ALIGNMENT_CENTER)

# Edge arrows continue to point to a selected pad behind the pilot.
func _marker() -> void:
	var p: Vector3 = m.pad(m.target)
	var local := camera.to_local(p)
	var mid := size*0.5
	var arrow := Vector2(local.x,-local.y)
	if arrow.length_squared() < 0.001: arrow = Vector2.RIGHT
	var point := camera.unproject_position(p) if local.z < -0.01 else mid+arrow.normalized()*size.x
	var bounds := Rect2(66,158,size.x-132,size.y-292)
	var edge := point.clamp(bounds.position,bounds.end)
	if edge.distance_to(point) > 0.01 or local.z >= 0:
		var v := arrow.normalized()*18
		var tri := PackedVector2Array([edge+v,edge-v*0.5+v.orthogonal()*0.72,edge-v*0.5-v.orthogonal()*0.72])
		draw_colored_polygon(tri,D.ACCENT)
		return
	if absf(point.x-mid.x)<size.x*0.13 and point.y>size.y*0.49 and point.y<size.y*0.79: return
	for i in 4:
		var a := Vector2.RIGHT.rotated(i*PI*0.5)*15
		var b := a.orthogonal()
		draw_line(point+a,point+b,D.INK,5,true)
		draw_line(point+a,point+b,D.ACCENT,2.4,true)

func _jump() -> void:
	var t: float = clampf(m.clock/m.JUMP,0,1)
	var pulse := sin(PI*t)
	var mid := size*0.5
	for i in 112:
		var ray := Vector2.RIGHT.rotated(2.39996*i)
		var d := fposmod(i*0.417+t*3.0,1.0)
		var start := mid + ray*(0.1+d*d)*size.y
		var end := start + ray*(0.03+0.29*d)*size.y*pulse
		draw_line(start,end,Color(D.SOCIAL if i%3 else D.TEXT,pulse*0.85),1.2+d*2.7,true)
	var fade := 1.0-smoothstep(0.045,0.205,absf(t-0.5))
	draw_rect(Rect2(Vector2.ZERO,size),Color(D.SOCIAL.lerp(D.TEXT,0.74),fade))
