extends Control
signal resume
signal return_to_title
signal destination(system: int, index: int)

const Style = preload("res://ui/frontend/menu_style.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const D = preload("res://ui/design/design_system.gd")
const Ground = preload("res://space/testflight/landform.gd")
const MODES := {"align":"LAND_ORBIT","pad":"FLIGHT_PAD", "ascend":"FLIGHT_ASCEND", "pilot":"FLIGHT_PILOT",
	"course":"FLIGHT_COURSE", "descend":"FLIGHT_DESCEND", "jump":"FLIGHT_JUMP"}
var m: RefCounted
var camera: Camera3D
var book := preload("res://space/testflight/field_book.gd").new()
var chart := CenterContainer.new()
var _systems: Array[Button] = []
var _sites: Array[Button] = []
var _caption: Label
var _resume: Button
var _tips: Array[Label] = []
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
	add_child(book)
	book.setup(m)
	get_node("/root/LocaleManager").language_changed.connect(_refresh_locale)

func _refresh_locale(_locale: String) -> void:
	if chart.visible: _choose(_selection)
	if book.visible: book.change(0)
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
		_tips.append(Style.label(col,key,18,D.MUTED))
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
	var ground: bool = m.mode=="walk"
	if ground: _caption.text=tr("LAND_WALK_MAP")
	_resume.text=tr("LAND_PAUSE") if ground else tr("FLIGHT_BACK")
	_tips[0].text=tr("LAND_WALK_HELP") if ground else tr("FLIGHT_MOVE")
	_tips[1].text=tr("LAND_USE") if ground else tr("FLIGHT_RISE")
	_tips[2].text=tr("FLIGHT_NAV") % m.home_label()
	_tips[2].visible=not ground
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

func need_ship() -> void:
	_warn=1.5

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
	if chart.visible or book.visible:
		draw_rect(Rect2(Vector2.ZERO,size),Color(D.INK,0.64))
		return
	if m.mode=="survey":
		_picker()
		return
	if m.mode in ["pad","pilot","walk"] and m.near_port(): _bearing()
	if m.mode=="walk":
		_walker()
		return
	if m.mode == "jump": _jump()
	elif m.mode=="course" or (m.mode=="pilot" and (not m.near_port() or (m.height(m.local)>170 and not _marked()))): _marker()
	var body: Dictionary = m.worlds[m.local]
	var system: Dictionary = m.systems[m.sector]
	var mode := tr(MODES[m.mode])
	var near: bool=m.mode=="pilot" and m.near_port()
	var altitude: float=maxf(0,m.height(m.local)-0.905)
	if near:
		if m.helm.heat>0.065: mode=tr("AIR_ENTRY")
		elif m.helm.vertical>1: mode=tr("AIR_CLIMB")
		elif m.helm.lowering and m.helm.vertical<0: mode=tr("AIR_DESCENT")
		elif altitude<165: mode=tr("AIR_FLOAT") if m.helm.drift<0.7 else tr("AIR_GLIDE")
	var width := minf(398, size.x*0.39)
	draw_style_box(_panel,Rect2(24,22,width,98))
	draw_texture_rect(_ship,Rect2(45,34,36,36),false)
	_text(Vector2(102,58),width-96,system.title+"  /  "+body.title,23,D.TEXT)
	var stats := tr("FLIGHT_STATUS") % [roundi(m.velocity.length()),maxi(0,roundi(m.height(m.local)-0.905))]
	if near and altitude<30: stats=_distance_label(tr("AIR_PRECISION") % [m.velocity.length(),altitude])
	_text(Vector2(44,94),width-40,mode+"   ·   "+stats,19,D.SOCIAL)
	var x := size.x-width-24.0
	draw_style_box(_bar,Rect2(x,22,width,98))
	if near and altitude<165:
		_approach(body,x,width,altitude)
		_footer(body.title)
		return
	draw_texture_rect(_space,Rect2(x+18,34,36,36),false)
	_text(Vector2(x+76,58),width-94,tr("FLIGHT_TARGET")+"   "+m.route_label(),22,D.ACCENT)
	var range_m := roundi(m.pos.distance_to(m.pad(m.target)))
	var detail := tr("LAND_DIST") % (range_m/1000.0) if range_m>=1000 else tr("FLIGHT_DIST") % range_m
	if m.mode not in ["ascend","descend","align","jump"]:
		detail += "   ·   "+tr("FLIGHT_CYCLE")
	else:
		detail = mode
	_text(Vector2(x+20,94),width-40,_distance_label(detail),19,D.MUTED)
	_footer(body.title)

func _approach(body: Dictionary, x: float, width: float, altitude: float) -> void:
	var up: Vector3=(m.pos-body.center).normalized()
	var scanning: bool=altitude>33.5 or m.helm.drift>25.0
	var color:=D.DANGER if m.helm.blocked and not scanning else D.SOCIAL
	var wet: bool=body.field.water(up)
	var title:=tr("AIR_WATER") if wet else tr("AIR_CLEAR")
	if scanning: title=tr(body.field.zone(up))
	elif m.helm.blocked: title=tr("AIR_BLOCK")
	elif m.helm.lowering and altitude<1.6: title=tr("AIR_TOUCH")
	draw_texture_rect(_ship,Rect2(x+18,34,36,36),false)
	_text(Vector2(x+76,58),width-94,title,22,color)
	var climb: float=m.helm.vertical if absf(m.helm.vertical)>=0.05 else 0.0
	var rates:=tr("AIR_RATES") % [climb,m.helm.drift]
	_text(Vector2(x+20,94),width-40,_distance_label(rates),19,D.MUTED)
	if scanning: return
	# These brackets follow the actual terrain under the craft. They
	# never select a site or steer the ship.
	var frame: Basis=body.field.floor_frame(up,m.forward())
	var surface: Vector3=body.center+body.field.point(up)
	var alpha:=1.0-smoothstep(18,33.5,altitude)
	for i in 4:
		var a: Vector3=frame.x*(1 if i%2 else -1)
		var b: Vector3=frame.z*(1 if i<2 else -1)
		var corner:=surface+(a+b)*3.42
		var line:=PackedVector2Array()
		for p: Vector3 in [corner-a*1.35,corner,corner-b*1.35]:
			if camera.is_position_behind(p): break
			var screen:=camera.unproject_position(p)
			if screen.y<130 or screen.y>size.y-92: break
			line.append(screen)
		if line.size()==3:
			draw_polyline(line,Color(D.INK,alpha*.9),6,true)
			draw_polyline(line,Color(color,alpha),2.6,true)

func _footer(_here: String) -> void:
	var hints: Array[String] = []
	match m.mode:
		"pad":
			hints=[tr("LAND_EXIT"),tr("FLIGHT_START"),tr("LAND_SPOT") if not _marked() else tr("ECHO_LAND"),tr("FLIGHT_FLY"),tr("FLIGHT_NEXT")]
			_tools(hints)
		"align": hints = [tr("LAND_ORBIT")]
		"ascend": hints = [tr("FLIGHT_LIFTING"),tr("FLIGHT_STOP") if m.route_queued() else tr("AIR_PILOT")]
		"descend": hints = [tr("FLIGHT_GEAR")]
		"jump": hints = [tr("FLIGHT_SHIFT") % m.route_label()]
		"course": hints = [tr("FLIGHT_STOP")]
		"pilot":
			if m.safety > 0.0: hints.append(tr("FLIGHT_LIMIT"))
			elif _warn > 0.0: hints.append(tr("FLIGHT_FAR"))
			elif not m.near_port():
				hints=[tr("FLIGHT_STEER"),tr("FLIGHT_FLY"),tr("AIR_BRAKE"),tr("FLIGHT_NEXT")]
			elif m.height(m.local)<166:
				var obstruction: bool=m.helm.blocked and m.helm.drift<=25 and m.height(m.local)<34.4
				if obstruction: hints.append(tr("AIR_MOVE"))
				elif m.helm.lowering: hints.append(tr("AIR_RELEASE"))
				else: hints.append(tr("AIR_DESCEND_KEY"))
				if not obstruction: hints.append(tr("AIR_THRUST") if m.height(m.local)<22 else tr("AIR_BRAKE"))
				hints.append(tr("AIR_UP"))
			elif m.helm.lowering or m.helm.heat>0.1:
				hints=[tr("AIR_CRUISE"),tr("AIR_APPROACH"),tr("AIR_UP"),tr("AIR_BRAKE")]
			else:
				var inward: bool=m.forward().dot((m.pos-m.worlds[m.local].center).normalized())< -0.3
				hints=[tr("AIR_MANUAL") if inward else tr("AIR_CRUISE"),tr("AIR_APPROACH"),tr("AIR_AUTO")]
				if m.target!=m.local: hints.append(tr("FLIGHT_FLY"))
			if m.near_port(): _tools(hints)
	hints.append(tr("FLIGHT_MAP"))
	_strip("    /    ".join(hints))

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

func _strip(line: String, y := 84.0, tint := D.TEXT) -> void:
	var width := minf(size.x-48,get_theme_default_font().get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+58)
	var x := (size.x-width)*0.5
	draw_style_box(_panel,Rect2(x,size.y-y,width,60))
	_text(Vector2(x+18,size.y-y+39),width-36,line,21,tint,HORIZONTAL_ALIGNMENT_CENTER)

func _distance_label(value: String) -> String:
	return value.replace(".",",") if TranslationServer.get_locale().begins_with("de") else value

func _place(d: Vector3) -> void:
	var w: Dictionary = m.worlds[m.local]
	var width := minf(398, size.x*0.36)
	draw_style_box(_panel,Rect2(24,22,width,98))
	draw_texture_rect(_space,Rect2(45,34,36,36),false)
	_text(Vector2(96,58),width-92,w.title+"   /   "+tr(w.field.zone(d)),22,D.TEXT)
	_text(Vector2(44,94),width-40,Ground.coordinates(d),19,D.SOCIAL)

func _picker() -> void:
	var w: Dictionary = m.worlds[m.local]
	var d: Vector3 = m.pin
	_place(d)
	var x := size.x-346
	draw_style_box(_bar,Rect2(x,22,322,98))
	_text(Vector2(x+20,58),282,tr("LAND_PICK"),23,D.ACCENT)
	_text(Vector2(x+20,94),282,_distance_label(tr("LAND_SCALE") % (w.radius*0.002)),19,D.MUTED)
	var target: Vector3 = w.center+w.field.point(m.chart_landing(d))
	var point := camera.unproject_position(target)
	var dist := maxf(1.0,size.y/830.0)
	for i in 4:
		var ray := Vector2.RIGHT.rotated(PI*0.5*i)
		var a := point+ray*17.0*dist
		var b := point+ray*28.0*dist
		draw_line(a,b,D.INK,7*dist)
		draw_line(a,b,D.ACCENT,3.8*dist)
	draw_arc(point,14.0*dist,0,TAU,32,D.INK,6*dist,true)
	draw_arc(point,14.0*dist,0,TAU,32,D.ACCENT,3.2*dist,true)
	draw_circle(point,4.0*dist,D.INK)
	draw_circle(point,2.4*dist,D.TEXT)
	var action := tr("LAND_SEA") if w.field.water(d) else tr("LAND_GO")
	if d!=m.chart_landing(d) or (_marked() and m.research.tracked(w).landing==d): action=tr("ECHO_SAFE")
	if m._origin_mode=="pad" and w.site.distance_to(m.chart_landing(d))*w.radius<1.0: action=tr("LAND_KEEP")
	_strip(tr("LAND_SET"),144.0,D.MUTED)
	_strip(action+"      /      "+tr("LAND_ESCAPE"),80.0,D.ACCENT)

func _walker() -> void:
	var walk: RefCounted = m.walk
	_place(walk.up)
	var x := size.x-291
	draw_style_box(_bar,Rect2(x,22,267,82))
	draw_texture_rect(_ship,Rect2(x+19,40,44,44),false)
	var meters: float = walk.distance()
	var dist := tr("LAND_METRES") % roundi(meters) if meters<1000 else "%.2f km" % (meters*0.001)
	_text(Vector2(x+75,70),117,tr("LAND_SHIP")+"  "+_distance_label(dist),19,D.TEXT)
	var dir: Vector3 = walk.frame.transposed()*walk.anchor
	var nose := Vector2(dir.x,dir.z).normalized()
	var tip := Vector2(x+225,63)
	draw_circle(tip,23,D.INK)
	if nose.length_squared()>0.5:
		var wing := nose.orthogonal()*9.0
		draw_colored_polygon(PackedVector2Array([tip+nose*17.0,tip-nose*10.0+wing,
			tip-nose*5.0,tip-nose*10.0-wing]),D.ACCENT)
	else: draw_circle(tip,6,D.SOCIAL)
	if walk.recall>0:
		draw_arc(tip,24,-PI*0.5,TAU*walk.recall/walk.RETURN_TIME-PI*0.5,48,D.SOCIAL,4.0,true)
	if m.research.progress>0 or (m.research.echo>0 and not _marked()): return
	var hints: Array[String] = []
	if _warn>0 and not walk.can_board(): hints.append(tr("LAND_NEAR"))
	else:
		if walk.can_board(): hints.append(tr("LAND_BOARD"))
		hints.append(tr("LAND_SWIM") if walk.wet else tr("LAND_STEPS"))
		if not walk.wet: hints.append(tr("LAND_RUN"))
		if not walk.can_board(): hints.append(tr("LAND_RECALL"))
		_tools(hints)
	hints.append(tr("FLIGHT_MAP"))
	_strip("    /    ".join(hints))

func _marked() -> bool:
	return not m.research.tracked(m.worlds[m.local]).is_empty()

func _tools(hints: Array[String]) -> void:
	if m.research.in_reach(m).is_empty():
		hints.append(tr("ECHO_OFF" if _marked() else "ECHO_PING"))
	elif m.research.progress==0: hints.append(tr("ECHO_SCAN"))
	hints.append(tr("ECHO_LOG"))

func _bearing() -> void:
	var w: Dictionary = m.worlds[m.local]
	var logbook: RefCounted = m.research
	var up: Vector3 = logbook.location(m)
	var pending: Dictionary = logbook.in_reach(m)
	if m.mode=="walk" and logbook.echo>0.0 and not _marked():
		for site: Dictionary in w.field.sites:
			if logbook.last!=site.id: continue
			var title := tr("ECHO_"+site.kind)
			var found: int = logbook.count(w)
			var msg := tr("ECHO_LOGGED") % [title,found,w.title]
			if found==3: msg=tr("ECHO_DONE") % [title,w.title]
			if logbook.records.size()==logbook.total: msg=tr("ECHO_ALL") % logbook.total
			_strip(msg+"    /    "+tr("ECHO_LOG"),84,D.SOCIAL)
			return
	var item: Dictionary = pending if not pending.is_empty() else logbook.tracked(w)
	if item.is_empty():
		if m.mode!="walk" or logbook.muted==w.id: return
		item=logbook.nearest(w,up,true)
		if item.is_empty() or logbook.distance(w,up,item)>72: return
	var d: float = logbook.distance(w,up,item)
	if not pending.is_empty():
		var percent := roundi(logbook.progress*100)
		if percent>0:
			_strip(tr("ECHO_SCAN")+"    %d %%" % percent,84,D.SOCIAL)
			var bar := Rect2(size.x*.5-108,size.y-36,216,4)
			draw_rect(bar,D.INK)
			bar.size.x*=logbook.progress
			draw_rect(bar,D.SOCIAL)
		return
	# A short tangent along the great circle gives the heading even when
	# the actual site is hidden beyond the far limb.
	var p: Vector3 = w.center+item.base+item.up*2.7
	if d>300:
		var tangent: Vector3=item.up.slide(up).normalized()
		var base: Vector3 = w.center+m.walk.foot if m.mode=="walk" else m.pos
		p=base+tangent*300
	var local := camera.to_local(p)
	var mid := size*.5
	var arrow := Vector2(local.x,-local.y)
	if local.z>=0: arrow=Vector2(1 if local.x>=0 else -1,0)
	var screen := camera.unproject_position(p) if local.z< -0.01 else mid+arrow.normalized()*size.x
	var bounds := Rect2(95,150,size.x-190,size.y-314)
	var point := screen.clamp(bounds.position,bounds.end)
	var caption := tr("ECHO_METERS") % ceili(d) if d<1000 else _distance_label("%.2f km" % (d*.001))
	var ink := D.SOCIAL
	# Keep the visor and the pilot's landing brackets readable.
	if absf(point.x-mid.x)<size.x*.097 and point.y>size.y*.396 and point.y<size.y*.81:
		var side := 1.0 if point.x>=mid.x else -1.0
		if m.mode=="walk": side=1
		var offset_x := maxf(size.x*.124,120)
		var pin := Vector2(mid.x+side*offset_x,point.y)
		var start := Vector2(mid.x+side*size.x*.054,point.y)
		draw_line(start,pin,D.INK,4,true)
		draw_line(start,pin,ink,1.8,true)
		screen=pin
		point=pin
	if point.distance_to(screen)>0.5:
		var dir := (screen-point).normalized()
		var arm := dir.orthogonal()
		for pen in [7,3]:
			draw_polyline(PackedVector2Array([point+arm*9,point+dir*11,point-arm*9]),D.INK if pen==7 else ink,pen,true)
	else:
		draw_circle(point,9,D.INK)
		draw_arc(point,8,0,TAU,24,ink,3,true)
		draw_circle(point,2.7,D.TEXT)
	var offset := 33 if point.y<mid.y else -33
	var box := Rect2(point+Vector2(-54,offset-18),Vector2(108,36))
	draw_style_box(_bar,box)
	_text(box.position+Vector2(7,24),94,caption,17,ink,HORIZONTAL_ALIGNMENT_CENTER)
