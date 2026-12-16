extends Control
## Stable, focusable controls over one field-guide illustration. Only the
## geography is presentation data. All edges and prices come from the catalog.
const Plates = preload("res://ui/design/voxel_plates.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Names = preload("res://ui/skills_presentation.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const TINT := {"social": Color("71e4c4"), "exploration": Color("ffce70"), "aggression": Color("ff956f")}
const TRACK_ORDER := ["social", "exploration", "aggression"]
const ORIGIN := Vector2(0.5, 0.61)
const POSITIONS := {
	"social.approach": Vector2(0.357, 0.61),
	"social.support": Vector2(0.214, 0.396),
	"social.legacy": Vector2(0.071, 0.396),
	"social.duet": Vector2(0.214, 0.824),
	"social.harmony": Vector2(0.071, 0.824),
	"social.farcall": Vector2(0.214, 0.61),
	"social.listen": Vector2(0.071, 0.61),
	"social.rhythm": Vector2(0.357, 0.824),
	"aggression.hunter": Vector2(0.643, 0.61),
	"aggression.endurance": Vector2(0.786, 0.396),
	"aggression.legacy": Vector2(0.929, 0.396),
	"aggression.counter": Vector2(0.786, 0.824),
	"aggression.combo": Vector2(0.929, 0.824),
	"aggression.crush": Vector2(0.786, 0.61),
	"aggression.frenzy": Vector2(0.929, 0.61),
	"aggression.brace": Vector2(0.643, 0.824),
	"exploration.scent": Vector2(0.500, 0.316),
	"exploration.reserve": Vector2(0.071, 0.107),
	"exploration.forager": Vector2(0.214, 0.107),
	"exploration.nectar": Vector2(0.357, 0.107),
	"exploration.stride": Vector2(0.500, 0.107),
	"exploration.trail": Vector2(0.643, 0.107),
	"exploration.focus": Vector2(0.786, 0.107),
	"exploration.wind": Vector2(0.929, 0.107),
}
const INK := Color("0d192a")
const WHITE := Color("fff5d8")
const GOLD := Color("ffe197")
var buttons := {}
var nodes := {}
var selected := ""
var balance := {}
var route := {}
var goal := {}
var factor := 1.0
var _panel := Trim.frame("map", 12)

func mount(definitions: Array[Dictionary], cards: Dictionary, choose: Callable) -> void:
	name = "InstinctMap"
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	for d: Dictionary in definitions:
		var id: String = d.id
		var b := Button.new()
		b.name = id.replace(".", "_")
		b.flat = true
		b.clip_text = true
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
		for style: String in ["normal", "pressed", "hover", "disabled", "focus", "hover_pressed"]:
			b.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		b.pressed.connect(choose.bind(id))
		b.draw.connect(_node.bind(id, b))
		for change: Signal in [b.mouse_entered, b.mouse_exited, b.focus_entered, b.focus_exited]:
			change.connect(b.queue_redraw)
		add_child(b)
		buttons[id] = b
		cards[id] = {"button": b, "phase": 0, "container": b, "content": b, "track": d.track}
	resized.connect(_arrange)
	set_scale_factor(1.0)

func set_scale_factor(value: float) -> void:
	factor = value
	custom_minimum_size = Vector2(0, roundf(391 * value))
	_arrange()

func update_tree(data: Dictionary, wallet: Dictionary, choice: String, pinned: Dictionary = {}) -> void:
	goal = pinned
	nodes = data.duplicate()
	balance = wallet.available
	selected = choice
	route.clear()
	var cursor := choice
	while nodes.has(cursor) and not route.has(cursor):
		route[cursor] = true
		var parents: Array = nodes[cursor].requires
		cursor = "" if parents.is_empty() else str(parents[0])
	for id: String in buttons:
		var b: Button = buttons[id]
		var d: Dictionary = nodes[id]
		var title := Names.node_text(id, "name")
		var info := Text.text("SKILLS_UNLOCKED") if d.purchased else Text.text("SKILLS_CARD_COST") % [d.cost, Text.text("SKILLS_AVAILABLE" if d.purchase_status.ok else "SKILLS_LOCKED")]
		b.accessibility_name = title + " · " + info
		b.tooltip_text = b.accessibility_name + "\n" + Names.node_text(id, "description")
		b.queue_redraw()
	queue_redraw()

func _point(uv: Vector2) -> Vector2:
	var offset := 52.0 * factor
	return Vector2(size.x * uv.x, offset + (size.y - offset) * uv.y).round()

func _at(id: String) -> Vector2:
	return _point(POSITIONS[id.trim_prefix("creature.")])

func _arrange() -> void:
	if size.x < 1: return
	var width := minf(110.0 * factor, floorf(size.x * 0.139))
	for id: String in buttons:
		var b: Button = buttons[id]
		# Adjacent limbs slope up/down. Keep their rectangular mouse areas
		# disjoint even where an outer label lies close to an inner icon.
		b.size = Vector2(width, 67 * factor).round()
		b.position = _at(id) - Vector2(roundf(width * 0.5), roundf(29 * factor))
		b.queue_redraw()
	queue_redraw()

func _label(canvas: Control, caption: String, center: Vector2, width: float, color: Color, px: int) -> void:
	var font := get_theme_default_font()
	var fs := roundi(px * factor)
	while fs > 9 and font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width: fs -= 1
	var start := (center - Vector2(width * 0.5, -font.get_ascent(fs) * 0.36)).round()
	canvas.draw_string_outline(font, start, caption, HORIZONTAL_ALIGNMENT_CENTER, width, fs, 4, INK)
	canvas.draw_string(font, start, caption, HORIZONTAL_ALIGNMENT_CENTER, width, fs, color)

func _bezel(canvas: Control, c: Vector2, radius: float, rim: Color, fill: Color) -> void:
	var r := radius * factor
	var bevel := roundf(r * 0.32)
	var corners := PackedVector2Array()
	for d: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var a := c + d * Vector2(r, r - bevel)
		var b := c + d * Vector2(r - bevel, r)
		corners.append(a if d.x == d.y else b)
		corners.append(b if d.x == d.y else a)
	canvas.draw_colored_polygon(corners, fill)
	corners.append(corners[0])
	canvas.draw_polyline(corners, INK, 6 * factor)
	canvas.draw_polyline(corners, rim, 2 * factor)

func _node(id: String, b: Button) -> void:
	if not nodes.has(id) or b.size.x < 1: return
	var d: Dictionary = nodes[id]
	var tint: Color = TINT[d.track]
	var picked := id == selected
	var highlight := b.is_hovered() or b.has_focus()
	var c := Vector2(roundf(b.size.x * 0.5), roundf(29 * factor))
	var ready_now: bool = d.purchase_status.ok
	var rim := tint if d.purchased or ready_now else Color("567081")
	if highlight: rim = WHITE
	if picked:
		_bezel(b, c, 27, GOLD, Color("674129"))
	elif highlight:
		_bezel(b, c, 26, WHITE, INK)
	var fill := Color("24394a")
	if d.purchased: fill = INK.lerp(tint, 0.41)
	elif picked or ready_now: fill = INK.lerp(tint, 0.20)
	_bezel(b, c, 22, rim, fill)
	var side := roundf(32 * factor)
	var bright: bool = d.purchased or ready_now or picked or highlight or goal.get("id","") == id
	b.draw_texture_rect(Plates.talent(id), Rect2(c - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color.WHITE if bright else Color("a6b0bd"))
	if goal.get("id", "") == id:
		# Keep the pin distinct from the learned check and point price.
		var pin := c + Vector2(-18,-16)*factor
		b.draw_circle(pin, 12*factor, INK)
		var star := PackedVector2Array()
		for i in 10:
			star.append(pin + Vector2.UP.rotated(i*PI/5.0) * (10.0 if i%2 == 0 else 4.7) * factor)
		b.draw_colored_polygon(star, GOLD)
	var badge := c + Vector2(20, 17) * factor
	b.draw_circle(badge, 11 * factor, INK)
	b.draw_circle(badge, 9 * factor, tint if d.purchased or ready_now else Color("3c5664"))
	if d.purchased:
		b.draw_polyline(PackedVector2Array([badge + Vector2(-4,0)*factor, badge + Vector2(-1,3)*factor, badge + Vector2(5,-4)*factor]), INK, 2.5 * factor)
	else:
		var font := get_theme_default_font()
		b.draw_string(font, (badge + Vector2(-8,4)*factor).round(), str(d.cost), HORIZONTAL_ALIGNMENT_CENTER, 16*factor, roundi(12*factor), INK if ready_now else WHITE)
	_label(b, Names.node_text(id, "name"), c + Vector2(0,36)*factor, b.size.x-1, GOLD if picked else WHITE if bright else Color("b9ccce"), 13)

func _draw() -> void:
	if balance.is_empty(): return
	draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	var center := _point(ORIGIN)
	var height := 47.0 * factor
	for i in 3:
		var track: String = TRACK_ORDER[i]
		var tint: Color = TINT[track]
		var width := size.x / 3.0
		var x := width * (i + 0.5)
		var icon := "scent" if track == "exploration" else track
		var icon_pos := Vector2(x - minf(width * 0.37, 82*factor), height * 0.55)
		draw_texture_rect(Plates.icon(icon), Rect2(icon_pos - Vector2.ONE * 13*factor, Vector2.ONE * 26*factor), false)
		_label(self, Text.text("SKILLS_" + track.to_upper()) + "   " + str(balance[track]), Vector2(x + 10*factor, icon_pos.y), width * 0.68, tint, 15)
		draw_line(Vector2(x-width*0.43,height), Vector2(x+width*0.43,height), Color(tint,0.55), 2)
	# Faint compass ticks put the creature at the centre, with no fake links.
	for step in range(32):
		var direction := Vector2.from_angle(step * TAU / 32.0)
		draw_line(center + direction * 45*factor, center + direction * (52 if step % 4 == 0 else 48)*factor, Color("7495a0"), 1.5)
	for id: String in nodes:
		var d: Dictionary = nodes[id]
		var tint: Color = TINT[d.track]
		var start := center if d.requires.is_empty() else _at(d.requires[0])
		var end := _at(id)
		var tracked: bool = id in goal.get("path", [])
		var active: bool = route.has(id) or d.purchased or tracked
		var color := GOLD if tracked or (goal.is_empty() and route.has(id)) else tint if d.purchased or route.has(id) else Color("547185")
		draw_line(start, end, INK, 7*factor, true)
		draw_line(start, end, color, (3 if active else 2)*factor, true)
		var tip := start.lerp(end, 0.55)
		var v := (end-start).normalized() * 5*factor
		draw_polyline(PackedVector2Array([tip - v + v.orthogonal(), tip, tip - v - v.orthogonal()]), color, 2.0*factor, true)
	_bezel(self, center, 35, GOLD, Color("453443"))
	draw_texture_rect(Plates.icon("creature"), Rect2(center - Vector2.ONE*24*factor, Vector2.ONE*48*factor), false)
