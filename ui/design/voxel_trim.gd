extends RefCounted
## Cut in two-pixel steps. Only the plain centres of these nine-slices stretch.
## All controls sharing a finish use the same immutable texture and margins.
const INK := Color("352634")
const OXIDE := Color("844226")
const SEA := Color("115755")
const IVORY := Color("fff0d3")
const FINISHES := {
	# Face, lit edge, shadow, side, rim
	"pine": ["243648","405769","111f30","18283a","77513b"],
	"ink": ["192735","304557","0d1726","112232","465869"],
	"jade": ["10605f","398980","103941","13464a","d59a50"],
	"sun": ["ffc166","ffe3a2","ae502c","e89040","ffda80"],
	"leather": ["302333","69403b","241724","492c30","bd7640"],
	"paper": ["f5dfb2","fff2cd","bf8851","e2bb80","efc984"],
	"linen": ["e5c494","f9dfae","b18258","c89c6d","905832"],
	"alarm": ["382531","863d38","391c2a","633236","ff8273"],
	"map": ["1a2c39","415562","132030","192332","ba7f4e"],
}
static var _faces: Dictionary = {}
static var _boxes: Dictionary = {}

static func _layer(im: Image, pad: int, step: int, tint: Color) -> void:
	var size := im.get_width()
	for y in range(pad, size - pad):
		var cut := maxi(0, step - (mini(y, size - 1 - y) - pad) / 2) * 2
		im.fill_rect(Rect2i(pad + cut, y, size - 2 * (pad + cut), 1), tint)

static func _face(finish: String, state: String) -> Texture2D:
	var key := finish + state
	if _faces.has(key): return _faces[key]
	var im := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	var p: Array = FINISHES[finish]
	var face := Color(p[0])
	var light := Color(p[1])
	var dark := Color(p[2])
	var rim := Color(p[4])
	var cover := finish == "leather"
	var clasp := cover or finish in ["map", "sun"]
	if state == "hover":
		face = face.lightened(0.13)
		rim = Color("ffcb75")
	elif state == "pressed":
		face = Color(p[3])
		light = dark
	elif state == "disabled":
		face = Color("354052")
		rim = Color("626878")
		light = Color("505e70")
		dark = Color("262339")
	if state == "focus":
		_layer(im, 0, 3, Color("fffacf"))
		_layer(im, 2, 2, Color("b96732"))
		_layer(im, 3, 2, Color.TRANSPARENT)
	else:
		_layer(im, 0, 4 if cover else 3, Color("150f1e"))
		_layer(im, 2, 3 if cover else 2, rim)
		_layer(im, 3, 3 if cover else 2, dark)
		_layer(im, 4, 2 if cover else 1, Color(p[3]))
		im.fill_rect(Rect2i(8, 4, 24, 2), light)
		im.fill_rect(Rect2i(8, 34, 24, 3), dark)
		_layer(im, 6, 1, face)
		if cover:
			_layer(im, 7, 2, light)
			_layer(im, 9, 1, Color("8c593e"))
			_layer(im, 10, 1, dark)
			_layer(im, 12, 1, face)
		if clasp and state != "disabled":
			for x in [6, 30]:
				for y in [6, 30]:
					if cover:
						im.fill_rect(Rect2i(2 if x == 6 else 33, y, 5, 4), Color("e2a35a"))
						im.fill_rect(Rect2i(x, 2 if y == 6 else 33, 4, 5), Color("e2a35a"))
					im.fill_rect(Rect2i(x, y, 4, 5), Color("713a2a"))
					im.fill_rect(Rect2i(x, y, 4, 3), Color("dc9044"))
					im.fill_rect(Rect2i(x, y, 2, 2), Color("fff3ac"))
	var texture := ImageTexture.create_from_image(im)
	_faces[key] = texture
	return texture

static func frame(finish: String, padding: int, state := "normal", vertical := -1) -> StyleBoxTexture:
	var key := "%s/%d/%s/%d" % [finish, padding, state, vertical]
	if _boxes.has(key): return _boxes[key]
	var box := StyleBoxTexture.new()
	box.texture = _face(finish, state)
	for side in [SIDE_TOP, SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_texture_margin(side, 14 if finish == "leather" else 10)
		box.set_content_margin(side, padding if vertical < 0 or side in [SIDE_LEFT, SIDE_RIGHT] else vertical)
	_boxes[key] = box
	return box

static func button(b: Button, finish := "pine", padding := 10, vertical := 6) -> void:
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var look: String = "hover" if state == "hover_pressed" else state
		if b.toggle_mode and state == "pressed": look = "normal"
		b.add_theme_stylebox_override(state, frame(finish, padding, look, vertical))
	for property in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(property, INK if finish in ["sun", "linen"] else IVORY)
	b.add_theme_color_override("font_disabled_color", Color("e1dcd3"))
	for property in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(property, Color.WHITE)
