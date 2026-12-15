extends RefCounted
## Seven cross-sections, front to tail. Icons sample the same curves as the body.
const Spine = preload("res://creatures/editor/creature_spine_profile.gd")
const FORMS := {
	"companion": [1.08, [0.92, 1.06, 0.68, 0.97, 1.10, 0.91, 0.34],
		[1.04, 1.16, 0.74, 1.00, 1.12, 0.92, 0.40], [0.34, 0.36, 0.16, 0.0, 0.02, 0.05, 0.01]],
	"grazer": [1.52, [0.78, 0.74, 0.39, 0.61, 1.02, 1.04, 0.45],
		[1.02, 0.95, 0.51, 0.78, 1.20, 1.14, 0.55], [0.88, 0.88, 0.54, 0.10, 0.0, 0.0, -0.02]],
	"upright": [0.86, [0.92, 1.02, 0.58, 0.84, 1.06, 0.91, 0.44],
		[1.04, 1.15, 0.72, 1.07, 1.21, 0.95, 0.54], [1.05, 1.07, 0.68, 0.25, -0.03, -0.10, -0.17]],
	"runner": [1.34, [0.77, 0.86, 0.55, 0.86, 0.72, 0.86, 0.26],
		[0.92, 0.94, 0.63, 1.03, 0.81, 0.94, 0.39], [0.31, 0.36, 0.22, 0.04, 0.14, 0.19, 0.06]],
	"round": [0.90, [0.98, 1.24, 1.52, 1.68, 1.54, 1.18, 0.56],
		[1.06, 1.19, 1.44, 1.58, 1.48, 1.12, 0.52], [0.19, 0.20, 0.09, 0.08, 0.10, 0.08, 0.01]],
	"crawler": [1.66, [0.80, 0.85, 0.59, 0.93, 0.89, 0.60, 0.27],
		[0.77, 0.77, 0.51, 0.69, 0.64, 0.49, 0.25], [0.08, 0.10, 0.04, 0.0, 0.03, 0.03, -0.06]],
}


static func shape(design: Dictionary, id: String) -> void:
	var recipe: Array = FORMS[id]
	Spine.reset_all(design)
	for i in Spine.SEGMENT_COUNT:
		Spine.set_segment(design, i, {"width_scale": recipe[1][i], "height_scale": recipe[2][i], "y_offset": recipe[3][i]})
	Spine.set_body_length_scale(design, recipe[0])


# Grid-snapped silhouettes make even an unfamiliar preset readable at a glance.
static func icon(id: String) -> Texture2D:
	var example := {"body": {}}
	shape(example, id)
	var image := Image.create(54, 29, false, Image.FORMAT_RGBA8)
	var length := roundi(float(FORMS[id][0]) * 22.0 + 10.0)
	var left := (image.get_width() - length) / 2
	var top := 31
	var bottom := -15
	var contour: Array[Vector2i] = []
	for x in length:
		var t := (float(x) + 0.5) / length
		var point := Spine.sample(example, t)
		var center := -float(point.y_offset) * 11.0
		var half := float(point.height_scale) * 6.5 * sqrt(1.0 - pow(absf(t * 2.0 - 1.0), 18.0))
		var ends := Vector2i(roundi(center - half), roundi(center + half))
		contour.append(ends)
		top = mini(ends.x, top)
		bottom = maxi(ends.y, bottom)
	var shift := (image.get_height() - bottom - top) / 2
	for x in length:
		var ends := contour[x]
		var y := ends.x + shift
		var h := ends.y - ends.x + 1
		image.fill_rect(Rect2i(left+x, y, 1, h), Color("85d8c4"))
		image.fill_rect(Rect2i(left+x, y + h - maxi(h/4, 1), 1, maxi(h/4, 1)), Color("e2f4d0"))
	image.fill_rect(Rect2i(left+2, contour[3].x+shift+2, 3, 3), Color("113447"))
	image.resize(108, 58, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(image)
