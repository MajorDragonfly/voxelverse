extends Control
## A non-interactive field prompt. Targeting, gestures and social state stay
## with the player and animal. Unknown species are never identified here.
const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const InputPrefs = preload("res://core/input_preferences.gd")
const MOODS := {"vorsichtig": "CAUTIOUS", "neugierig": "CURIOUS", "zurückhaltend": "SHY"}
const ACTIONS := ["OBSERVE", "APPROACH", "ANSWER"]
const INK := Color("fbf6e5")
const GOLD := Color("ffce7e")
const CORAL := Color("ff917c")
const DARK := Color("0d2635")
const REST := Color("395061")
var _background := Layout.surface(0)
var _badge := Layout.pill(Layout.MINT)
var _view := {}
var _scale := 1.0

func _ready() -> void:
	name = "BehaviorActions"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(&"hud_world_mask")
	hide()

static func _caption(id: String) -> String:
	return Text.text("ENCOUNTER_PROMPT_" + id)

static func describe(data: Dictionary, status: Dictionary, context: Dictionary) -> Dictionary:
	var view := {"label": "", "action": "", "key": "", "extra": "", "tint": Layout.MINT, "trust": -1}
	view["effect"] = context.get("effect", "")
	view["guidance"] = context.get("guidance", "")
	view["task"] = context.get("task", "")
	view["task_icon"] = context.get("task_icon", "chase")
	view["field"] = context.get("field", {})
	view["tag"] = context.get("tag", "")
	view["walk"] = context.get("walk", "")
	view["search"] = context.get("search", "")
	view["windows"] = context.get("windows", {})
	view["extra_key"] = "Shift + F"
	view["echo"] = context.get("echo", {})
	view["chorus"] = context.get("chorus", {})
	if data.is_empty(): return view
	view.trust = clampi(roundi(data.trust), 0, 100)
	view.label = _caption(str(data.relation).to_upper())
	var rank: String = str(context.get("rank", ""))
	if rank == "beast":
		view.label = Text.text("AW_BEAST")
		view.tint = CORAL
		view.action = Text.text("AW_UNTAMED")
		return view
	if rank == "alpha": view.label = Text.text("AW_ALPHA") + " · " + view.label
	if not view.echo.is_empty():
		view.label = Text.text("ECHO_WAIT" if view.echo.listening else "ECHO_REPLY")
		view.tint = GOLD if view.echo.listening else Layout.MINT
		view.key = "F"
		view.action = Text.text("ECHO_SOFT")
		view.extra = Text.text("ECHO_PLAY")
	elif data.relation == "hostile" or data.player_harmed:
		view.tint = CORAL
		view.action = _caption("GIVE_SPACE")
	elif rank == "alpha" and data.relation != "ally":
		if context.far or context.threat or not status.ready:
			view.action = _caption("CLOSER" if context.far else "WAIT")
		else:
			view.key = "F"
			view.action = Text.text("AW_ALPHA_REPLY")
	elif data.need_origin in ["environment", "third_party"] and float(data.health_ratio) < 1.0:
		view.label += " · " + _caption("WOUNDED")
		view.tint = GOLD
		if context.far: view.action = _caption("CLOSER")
		elif context.healing: view.action = _caption("WAIT")
		elif context.hungry: view.action = _caption("HUNGRY")
		else:
			view.key = "H"
			view.action = _caption("FOOD")
	elif data.relation == "ally":
		if context.far: view.action = _caption("CLOSER")
		elif context.threat or context.greeting: view.action = _caption("WAIT")
		else:
			view.key = InputPrefs.binding_label("primary_action")
			view.action = _caption("GREET")
			view.extra_key = "F"
			view.extra = Text.text("ECHO_START")
			if not str(context.get("duet", "")).is_empty():
				view.extra_key = "V"
				view.extra = context.duet
	else:
		view.label += " · " + _caption(MOODS[status.temperament])
		if not status.ready:
			view.action = _caption("WAIT") + "  " + str(ceili(float(status.response_remaining))) + " s"
			view.tint = GOLD
		elif context.threat:
			view.action = _caption("CALM")
			view.tint = GOLD
		else:
			view.key = "Shift + F" if status.playful else "F"
			view.action = _caption("PLAY" if status.playful else ACTIONS[mini(status.step, 2)])
			if not context.far:
				view.extra_key = "V"
				view.extra = Text.text("AW_SONG")
			elif status.step == 1 and status.temperament == "neugierig":
				view.extra = _caption("INVITE")
	return view

func present(stamina: float, data: Dictionary = {}, status: Dictionary = {}, context: Dictionary = {}) -> void:
	if data.is_empty() and stamina >= 100.0 and context.get("effect", "").is_empty() and context.get("walk", "").is_empty() and not context.has("task") and not context.has("field") and not context.has("chorus"):
		hide()
		return
	var next := describe(data,status,context)
	next.stamina = clampi(floori(stamina),0,100)
	next.energy_label = _caption("STAMINA")
	next.progress = Text.format_text("ENCOUNTER_PROMPT_TRUST", {"amount": next.trust})
	var changed := next != _view
	if changed:
		_view = next
		_badge.bg_color = _view.tint
	var last_scale := _scale
	if not _fit():
		hide()
		return
	if changed or not is_equal_approx(last_scale, _scale): queue_redraw()
	show()

func compact_tracking() -> bool:
	return is_visible_in_tree() and not _view.is_empty() and _view.field.get("tracking",false) and Layout.screen_size(self).x < 1000.0

func _fit() -> bool:
	var screen := Layout.screen_size(self)
	var height := 0.0 if _view.trust < 0 else (88.0 if _view.extra else 63.0)
	if not _view.field.is_empty(): height += 69.0
	if _view.walk: height += 25.0 if height else 34.0
	if _view.task: height += 28.0 if height else 35.0
	if _view.search: height += 25.0
	if _view.tag: height += 25.0
	height += 25.0 * _view.windows.size()
	if _view.effect: height += 23.0 if height else 33.0
	if _view.guidance: height += 23.0
	if _view.stamina < 100: height += 23.0 if height else 33.0
	var width := 220.0 if _view.trust < 0 else 320.0
	if _view.walk or _view.task or _view.effect: width = 320.0
	if not _view.chorus.is_empty():
		height = 142.0
		width = 366.0
	if not _view.field.is_empty(): width = 362.0
	var desired := Layout.text_scale(self)
	var bottom := screen.y - 62.0 * desired
	var left := Layout.MARGIN
	var right := screen.x - Layout.MARGIN
	# Tutorial and minimap own their measured rectangles, including on
	# small windows and after a text-size change.
	for other: Control in get_tree().get_nodes_in_group(&"hud_world_mask"):
		if other == self or not other.is_visible_in_tree(): continue
		var r := Layout.physical_rect(other)
		if r.position.y >= bottom or r.end.y <= bottom - height * desired: continue
		if r.end.x < screen.x * 0.5: left = maxf(left, r.end.x + Layout.GAP)
		elif r.position.x > screen.x * 0.5: right = minf(right, r.position.x - Layout.GAP)
	# On very small windows, the active trail replaces the general tutorial.
	# Reserve the map column even while its controls are waiting for layout.
	if not _view.field.is_empty() and screen.x < 1000.0:
		right = minf(right, screen.x - Layout.dock_width(self) - Layout.MARGIN - Layout.GAP)
		if _view.field.get("tracking",false):
			left = Layout.MARGIN
			desired = minf(desired, 1.15)
		else:
			# A passive invitation must never displace a tutorial or a receipt.
			if right - left < width * 0.83:
				return false
	var span := right - left
	if span < 204.0:
		left = Layout.MARGIN
		right = screen.x - Layout.MARGIN
		bottom = screen.y * 0.46
		span = right - left
	_scale = clampf(span / width, 0.61, desired)
	var box := Vector2(width, height) * _scale
	var x := clampf((screen.x - box.x) * 0.5, left, maxf(left, right - box.x))
	Layout.place(self,Rect2(Vector2(roundf(x),roundf(bottom - box.y)),box))
	return true

func _line(value: String, x: float, y: float, pixels: int, color: Color, width: float, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := get_theme_default_font()
	var px := maxi(9,roundi(pixels * _scale))
	while px > 9 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > width * _scale:
		px -= 1
	var baseline := y * _scale + (font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, Vector2(roundf(x*_scale),roundf(baseline)), value,align,width*_scale,px,color)

func _action(key: String, caption: String, y: float) -> void:
	var start := 15.0
	if not key.is_empty():
		var extent := clampf(get_theme_default_font().get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x + 14,25,100)
		draw_style_box(_badge, Rect2(Vector2(14,y-10)*_scale, Vector2(extent,21)*_scale))
		_line(key,14,y,13,DARK,extent,HORIZONTAL_ALIGNMENT_CENTER)
		start = 23.0 + extent
	_line(caption,start,y,15,INK,306.0-start)

func advance_windows(counter: float, chain: float) -> void:
	if _view.is_empty() or _view.windows.is_empty(): return
	# These are the controller's remaining fractions. Do not run a separate
	# animation clock that can drift during pause or a simulation speed change.
	if _view.windows.has("counter"): _view.windows.counter = counter
	if _view.windows.has("combo"): _view.windows.combo = chain
	queue_redraw()

func _window(id: String, y: float) -> void:
	var ratio: float = _view.windows[id]
	if ratio <= 0.0: return
	var color := CORAL if id == "counter" else GOLD
	var title := Text.text("WALK_COUNTER_BONUS" if id == "counter" else "INSTINCT_CHAIN")
	draw_texture_rect(Plates.talent("creature.aggression." + id), Rect2(Vector2(12,y-11)*_scale,Vector2.ONE*22*_scale),false)
	_line(title,40,y,13,color,157)
	var bar := Rect2(Vector2(202,y-4)*_scale,Vector2(103,8)*_scale)
	draw_rect(bar,REST)
	bar.size.x *= clampf(ratio,0.0,1.0)
	draw_rect(bar, color)

func _draw() -> void:
	if _view.is_empty(): return
	draw_style_box(_background,Rect2(Vector2.ZERO,size))
	if not _view.chorus.is_empty():
		_draw_chorus(_view.chorus)
		return
	if not _view.field.is_empty(): _draw_field(_view.field)
	if _view.trust >= 0:
		var tint: Color = _view.tint
		draw_circle(Vector2(20,19)*_scale,4.0*_scale,tint)
		for p: Vector2 in [Vector2(14,14), Vector2(20,11), Vector2(26,14)]:
			draw_circle(p*_scale,2.1*_scale,tint)
		_line(_view.label,34,16,13,tint,146)
		if not _view.echo.is_empty():
			_draw_call(tint)
		else:
			_line(_view.progress,180,16,13,INK,126,HORIZONTAL_ALIGNMENT_RIGHT)
			# Two notches match the actual social thresholds (35, 70).
			var previous := 0.0
			for edge: float in preload("res://creatures/behavior/creature_social_component.gd").SOCIAL_TRUST:
				var bar := Rect2(Vector2(14+2.94*previous,28)*_scale,Vector2((edge-previous)*2.94-2,3)*_scale)
				draw_rect(bar,REST)
				bar.size.x *= clampf((_view.trust - previous)/(edge-previous),0.0,1.0)
				if bar.size.x > 0.0: draw_rect(bar,tint)
				previous = edge
		_action(_view.key,_view.action,46)
		if _view.extra: _action(_view.extra_key,_view.extra,71)
	var top := 17.0 if _view.trust < 0 else (96.0 if _view.extra else 71.0)
	if not _view.field.is_empty(): top += 69.0
	if _view.task:
		draw_texture_rect(Plates.icon(_view.task_icon), Rect2(Vector2(15,6)*_scale,Vector2(23,23)*_scale),false)
		_line(_view.task,46,top,16,GOLD,260)
		top += 28.0
	if _view.walk:
		_action(Text.text("WALK_KEYS"), _view.walk, top)
		top += 25.0
	if _view.search:
		_action(Text.text("WALK_SEARCH_KEYS"), _view.search, top)
		top += 25.0
	if _view.tag:
		_action(Text.text("TAG_KEYS"), _view.tag, top)
		top += 25.0
	for id: String in _view.windows:
		_window(id,top)
		top += 25.0
	if _view.effect:
		var y := size.y / _scale - (39.0 if _view.stamina < 100 else 16.0)
		if _view.guidance:
			_line(_view.guidance,14,y-23,14,Layout.MINT,size.x/_scale-28,HORIZONTAL_ALIGNMENT_CENTER)
		_line(_view.effect,14,y,13,GOLD,size.x/_scale-28,HORIZONTAL_ALIGNMENT_CENTER)
	if _view.stamina < 100:
		var width := size.x / _scale
		var y := size.y / _scale - 16.0
		_line(_view.energy_label,14,y,12,GOLD,69)
		var bar := Rect2(Vector2(86,y-2)*_scale,Vector2(width-139,5)*_scale)
		draw_rect(bar,REST)
		bar.size.x *= _view.stamina / 100.0
		if bar.size.x > 0.0: draw_rect(bar,GOLD)
		_line(str(_view.stamina),width-47,y,12,INK,33,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_call(tint: Color) -> void:
	var cue: Dictionary = _view.echo
	for i in range(cue.length):
		var center := Vector2(168 + 16*i, 17)
		draw_circle(center*_scale,6*_scale, tint if i <= cue.index else REST)
		if i == cue.index:
			draw_circle(center*_scale,9*_scale,INK, false, 1.5*_scale)
	if not cue.listening:
		_line(str(cue.seconds) + " s",262,16,13,INK,43,HORIZONTAL_ALIGNMENT_RIGHT)
	if cue.index >= 0:
		var cue_y := 71 if cue.high else 46
		for i in range(5):
			var h: float = [3,6,9,6,3][i]
			draw_line(Vector2(268+i*6,cue_y-h)*_scale,Vector2(268+i*6,cue_y+h)*_scale,tint,3*_scale)
		draw_rect(Rect2(Vector2(9,cue_y-12)*_scale, Vector2(249,24)*_scale),Color(tint,0.19))


func _draw_field(field: Dictionary) -> void:
	var color: Color = [GOLD,CORAL,Layout.MINT][field.color]
	var center := Vector2(32,32) * _scale
	var bearing: Vector2 = field.bearing
	if bearing.is_zero_approx():
		draw_texture_rect(Plates.icon("scent"),Rect2(Vector2(13,13)*_scale,Vector2.ONE*38*_scale),false)
	else:
		draw_circle(center,20.0*_scale,REST,false,maxf(1.0,1.5*_scale))
		for axis: Vector2 in [Vector2.LEFT,Vector2.DOWN,Vector2.RIGHT,Vector2.UP]:
			draw_line(center+axis*17*_scale,center+axis*21*_scale,INK,2*_scale)
		var a := bearing * _scale
		var b := a.orthogonal()
		draw_colored_polygon(PackedVector2Array([center+a*15,center-a*10+b*9,center-a*6,center-a*10-b*9]),color)
	_line(field.title,63,18,14,color,183)
	_line(field.counter,246,18,12,Layout.MINT,101,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(field.hint,63,41,15,INK,285)
	if field.ratio >= 0.0:
		var bar := Rect2(Vector2(63,56)*_scale,Vector2(283,3)*_scale)
		draw_rect(bar,REST)
		bar.size.x *= field.ratio
		draw_rect(bar,color)

func _draw_chorus(cue: Dictionary) -> void:
	var turn := Text.text("CHORUS_AGAIN" if cue.mistake else "CHORUS_LISTEN")
	if not cue.singer.is_empty(): turn = cue.singer
	if not cue.listening: turn = Text.text("CHORUS_TURN") + "  " + str(cue.seconds) + " s"
	var color := CORAL if cue.mistake else (GOLD if cue.listening else Layout.MINT)
	var title := str(cue.song) + "   " + str(cue.slot) + "/" + str(cue.count)
	draw_texture_rect(Plates.icon("farcall"),Rect2(Vector2(13,9)*_scale,Vector2.ONE*23*_scale),false)
	if cue.mastered:
		draw_rect(Rect2(Vector2(29,25)*_scale,Vector2(7,7)*_scale),Layout.MINT)
	_line(title,44,19,17,INK,162)
	_line(turn,210,19,15,color,141,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(cue.effect,16,41,14,GOLD,335)
	var stride := 332.0 / float(cue.length)
	for i in range(cue.length):
		var x := 17.0 + stride*i
		var current: bool = i == (cue.heard-1 if cue.listening else cue.answered)
		var bar := Rect2(Vector2(x,55)*_scale,Vector2(stride-4,33)*_scale)
		draw_rect(bar, Color(color,0.22) if current else DARK)
		var tone := REST
		if i < cue.heard:
			var high: bool = cue.tune[i] == "1"
			tone = GOLD if high else Layout.MINT
			var y := 61.0 if high else 73.0
			draw_rect(Rect2(Vector2(x+stride*0.5-11,y)*_scale,Vector2(18,9)*_scale),tone)
		if current: draw_rect(bar,color,false,2*_scale)
		if i < cue.answered: draw_rect(Rect2(Vector2(x,85)*_scale,Vector2(stride-4,3)*_scale),Layout.MINT)
	_line(Text.text("CHORUS_LOW"),16,103,15,Layout.MINT,156,HORIZONTAL_ALIGNMENT_CENTER)
	_line(Text.text("CHORUS_HIGH"),176,103,15,GOLD,175,HORIZONTAL_ALIGNMENT_CENTER)
	var keys := Text.text("CHORUS_NEXT" if cue.count > 1 else "CHORUS_REPEAT")
	_line(keys + "      " + Text.text("CHORUS_STOP"),15,125,13,INK,336,HORIZONTAL_ALIGNMENT_CENTER)
