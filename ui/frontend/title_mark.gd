extends Control
## Chunky hand-lettering with shaded facets. Use the same pixel pitch for both words.
const LETTERS := {
	"V":[99,99,99,99,99,54,54,28,28],
	"O":[62,127,99,99,99,99,99,127,62],
	"X":[99,99,54,62,28,62,54,99,99],
	"E":[127,127,96,96,126,96,96,127,127],
	"L":[96,96,96,96,96,96,96,127,127],
	"R":[126,127,99,99,126,124,110,103,99],
	"S":[63,127,96,112,62,7,3,127,126],
}
const TITLE := "VOXELVERSE"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var pitch := floorf(minf(size.x / 80, size.y / 12))
	if pitch < 1: return
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * pitch)
	for layer in [2, 1, 0]:
		for i in TITLE.length():
			var glyph: Array = LETTERS[TITLE[i]]
			var pale := i < 5
			for y in glyph.size():
				var shade := Color("fff5d8") if pale else Color("ffc566")
				if y > 5: shade = shade.lerp(Color("f4d293") if pale else Color("eb843e"), 0.62)
				if y == 0: shade = shade.lightened(0.35)
				if layer == 1: shade = Color("6b9b9f") if pale else Color("ac5037")
				if layer == 2: shade = Color("07131d")
				for x in 7:
					if int(glyph[y]) & (64 >> x):
						draw_rect(Rect2(i * 8 + x, y + layer, 1.01, 1.01), shade)
