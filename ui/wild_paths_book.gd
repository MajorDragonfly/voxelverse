extends BoxContainer
## Nest ledger inside the existing development book. The book owns the
## mouse, input and pause. This spread only changes trail selection.
signal depart
const Style = preload("res://ui/progression_style.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Design = preload("res://ui/design/design_system.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Keys = preload("res://core/input_preferences.gd")
const Paths = preload("res://core/progression/wild_paths.gd")
const STAMPS := ["nest_group","rhythm","nectar","scent","wind","duet","support","ward","forager","hunter","brace","creature"]
const BADGES := {"P":"nectar","C":"farcall","G":"chase","D":"scent","E":"focus","H":"nest_group","A":"duet","S":"listen","T":"stride","M":"trail","L":"forager","B":"brace","J":"wind","R":"rhythm","V":"ward","F":"nectar","I":"duet","K":"nest_group","W":"brace","N":"listen"}
var paths: RefCounted
var selected := -1
var _chapters: Array[Button] = []
var _index: ScrollContainer
var _scroll: ScrollContainer
var _paper: VBoxContainer
var _heading: Label
var _count: Label
var _gifts: Label
var _scale := 1.0

func _ready() -> void:
	name = "WildTrails"
	paths = get_node("/root/ProgressionService").paths
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation",16)
	var side := Style.column(self,6)
	side.size_flags_stretch_ratio = 0.82
	_heading = _label(side,"",18,Design.ACCENT)
	_heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	_heading.clip_text = true
	_index = _page(side)
	var column := Style.column(_index,3)
	for i in Paths.ROUTES.size():
		var tab := _action(column,"",_select.bind(i), "pine")
		tab.name = "TrailChapter%d" % i
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.icon = Plates.icon(STAMPS[i])
		tab.expand_icon = true
		tab.clip_text = true
		tab.add_theme_constant_override("icon_max_width",26)
		_chapters.append(tab)
	_count = _label(side,"",13,Design.MUTED)
	_gifts = _label(side,"",13,Style.SOCIAL)
	for label in [_count,_gifts]:
		label.custom_minimum_size.x = 205
	_scroll = _page(self)
	_scroll.size_flags_stretch_ratio = 1.76
	_scroll.add_theme_stylebox_override("panel",Trim.frame("paper",17,"normal",13))
	_paper = Style.column(_scroll,9)

func _page(parent: Control) -> ScrollContainer:
	var page := ScrollContainer.new()
	page.follow_focus = true
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(page)
	return page

func _label(parent: Control, value: String, px: int, color: Color = Trim.INK) -> Label:
	var item := Style.label(value,px,color)
	item.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	item.set_meta("skills_font_size",px)
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(item)
	return item

func _action(parent: Control, title: String, callback: Callable, finish: String) -> Button:
	var btn := Style.button(title)
	btn.set_meta("skills_font_size",14)
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.custom_minimum_size.y = 37
	Trim.button(btn,finish,10,5)
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

func fit(width: float, factor: float) -> void:
	_scale = factor
	vertical = width < 735
	_index.custom_minimum_size.y = 58 if vertical else 0
	for art in _paper.find_children("TrailArt","",true,false): art.visible = not vertical
	_heading.visible = not vertical
	_count.visible = not vertical
	_gifts.visible = not vertical and _gifts.text != ""
	for tab in _chapters:
		tab.custom_minimum_size.y = 31*factor
		tab.add_theme_font_size_override("font_size",roundi(14*factor))
	if is_instance_valid(_paper): _font(_paper)

func _font(node: Node) -> void:
	if node.has_meta("skills_font_size"):
		node.add_theme_font_size_override("font_size",roundi(int(node.get_meta("skills_font_size"))*_scale))
	for child in node.get_children(): _font(child)

func open() -> void:
	show()
	_select(paths.chapter())
	_chapters[selected].grab_focus()
	_focus_chapter.call_deferred()

func _focus_chapter() -> void:
	if not is_inside_tree() or not visible: return
	if selected == 0: _index.scroll_vertical = 0
	else: _index.ensure_control_visible(_chapters[selected])

func _select(i: int) -> void:
	selected = i
	refresh()
	_scroll.scroll_vertical = 0

func _bonus(index: int, count: int = 1) -> String:
	return "%s %s%d%%" % [Text.text("WP_BONUS_%d"%index),"−" if index == 3 else "+",count*4]

func refresh() -> void:
	if selected < 0: return
	var d: Dictionary = paths.data
	var now: int = paths.chapter()
	_heading.text = Text.text("WP_BOOK")
	_count.text = Text.format_text("WP_COUNTS",{"done":d.finished,"animals":d.animals,"time":floori(d.seconds/60.0)})
	var bonuses: PackedStringArray = []
	for n in paths.bonuses.size():
		if paths.bonuses[n] > 0: bonuses.append(_bonus(n,paths.bonuses[n]))
	_gifts.text = "   ·   ".join(bonuses)
	_gifts.visible = not vertical and not bonuses.is_empty()
	for i in _chapters.size():
		var tab := _chapters[i]
		var unlocked: bool = i <= d.choices.size()
		var title := Text.text("WP_TITLE_%d"%i)
		var prefix := "✓" if i < d.choices.size() else "%02d"%(i+1)
		tab.text = "%s   %s"%[prefix,title]
		tab.tooltip_text = title if unlocked else Text.text("WP_WAIT")
		tab.disabled = not unlocked
		Trim.button(tab,"jade" if selected == i else "pine" if unlocked else "ink",9,5)
	for child in _paper.get_children():
		_paper.remove_child(child)
		child.queue_free()
	var banner := HBoxContainer.new()
	_paper.add_child(banner)
	var left := Style.column(banner,3)
	_label(left,Text.format_text("WP_CHAPTER",{"n":selected+1}).to_upper(),12,Trim.SEA)
	_label(left,Text.text("WP_TITLE_%d"%selected),25)
	var art := Plates.view("creature",32)
	art.name = "TrailArt"
	art.texture = Plates.panorama("space" if selected in [5,6,9] else "creature")
	art.custom_minimum_size = Vector2(192,56)
	art.visible = not vertical
	banner.add_child(art)
	var done: bool = selected < d.choices.size()
	var active: bool = selected == now and paths.index() != Paths.TOTAL
	_label(_paper,Text.text("WP_TALE_%d"%selected),15)
	if done:
		var side: int = d.choices[selected]
		_label(_paper,Text.text("WP_LEG_%d_%d"%[selected,3+side])+"    ·    "+_bonus(Paths.AWARDS[selected][side]),16,Trim.SEA)
		_label(_paper,Text.text("WP_AFTER_%d_%d"%[selected,side]),15)
	if get_node("/root/GameState").current_phase != 0 or d.body not in ["",get_node("/root/GameState").active_body_id]:
		_label(_paper,Text.text("WP_NEED_BODY"),14,Trim.OXIDE)
	elif active and not paths.fork():
		_current(d)
	elif active:
		_choice(false)
	elif d.finished == Paths.TOTAL and d.replay < 0:
		_choice(true)
	else:
		_action(_paper,Text.text("WP_BACK"),_select.bind(now),"sun")
	_label(_paper,Text.text("WP_FREE"),13,Trim.SEA)
	_font(_paper)

func _choice(replay: bool) -> void:
	_label(_paper,Text.text("WP_AGAIN" if replay else "WP_CHOOSE"),15,Trim.OXIDE)
	for side in 2:
		var title := Text.text("WP_LEG_%d_%d"%[selected,3+side])
		title += "   ·   " + (_bonus(Paths.AWARDS[selected][side]) if not replay else Text.text("WP_REVISIT"))
		var action := _action(_paper,title,_start.bind(side,selected*4+3 if replay else -1), "pine" if side==0 else "jade")
		action.name = "TrailChoice%d"%side
		action.icon = Plates.icon(["farcall","wind","brace","stride"][Paths.AWARDS[selected][side]])
		action.expand_icon = true
		action.add_theme_constant_override("icon_max_width",24)
		action.tooltip_text = Text.text("WP_AFTER_%d_%d"%[selected,side])
		if not replay: _label(_paper,action.tooltip_text,14)

func _current(d: Dictionary) -> void:
	var index: int = paths.index()
	var route := Paths.route(index, d.side)
	var type: String = paths.station()
	var step := Text.format_text("WP_MARK",{"part":index%4+1,"step":d.step+1,"total":route.length()})
	_label(_paper,step.to_upper(),13,Trim.OXIDE)
	_label(_paper,Text.text("WP_LEG_%d_%d"%[selected,index%4+maxi(0,d.side)]),20)
	var strip := HFlowContainer.new()
	strip.add_theme_constant_override("h_separation",7)
	_paper.add_child(strip)
	for pos in route.length():
		var icon := Plates.view(BADGES[route[pos]],38 if pos == d.step else 28)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.tooltip_text = Text.text("WP_NAME_"+route[pos])
		icon.mouse_filter = Control.MOUSE_FILTER_PASS
		if pos > d.step: icon.modulate = Color(0.52,0.49,0.52,0.63)
		if pos < d.step: icon.modulate = Color(0.45,0.8,0.65)
		strip.add_child(icon)
	_label(_paper,Text.text("WP_NAME_"+type),17,Trim.SEA)
	_label(_paper,task(type),15)
	var primary := _action(_paper,Text.text("WP_CONTINUE" if d.active or d.step > 0 or d.body!="" else "WP_START"),_start.bind(-1,-1),"sun")
	primary.name = "TrailStart"
	if d.active:
		var alternatives := HFlowContainer.new()
		_paper.add_child(alternatives)
		var hold := _action(alternatives,Text.text("WP_SUSPEND"),_pause,"ink")
		hold.custom_minimum_size.x = 165*_scale
		var replace := _action(alternatives,Text.text("WP_MOVE"),_move,"pine")
		replace.name = "TrailRelocate"
		replace.custom_minimum_size.x = 245*_scale
		replace.tooltip_text = Text.text("WP_MOVE_HELP")
	else:
		_label(_paper,Text.text("WP_GUIDE"),14,Trim.OXIDE)

func _start(side: int, replay: int) -> void:
	var state := get_node("/root/GameState")
	if state.current_phase == 0 and paths.begin(state.active_body_id,side,replay):
		get_node("/root/SaveGameService").schedule_autosave(0.25)
		depart.emit()

func _pause() -> void:
	paths.suspend()
	get_node("/root/SaveGameService").schedule_autosave(0.25)
	refresh()
	_chapters[selected].grab_focus()

func _move() -> void:
	paths.relocate()
	get_node("/root/SaveGameService").schedule_autosave(0.25)
	depart.emit()

static func task(code: String) -> String:
	return Text.format_text("WP_TASK_"+code,{"scan":Keys.binding_label("inspection_mode"),"jump":Keys.binding_label("jump")})
