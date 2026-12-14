extends Control
## A short side-scrolling journey while the real loader owns the session.
## Landscapes are seamless strips. Only the small running cycle and the
## offsets move. No new viewport, scene queries or gameplay random draws.
const Hills = preload("res://ui/frontend/title_headland.gd")
const W := 512
const H := 288
const FLOOR_Y := 247
const INK := Color("091829")
var _sky: ImageTexture
var _hills: Array[ImageTexture] = []
var _runner: ImageTexture
var _started_usec: int
var _age := 0.0
var _frame := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_usec = Time.get_ticks_usec()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 1597
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var color := Color("091832").lerp(Color("264967"), smoothstep(0, 174, y))
		color = color.lerp(Color("ee9460"), smoothstep(162, 226, y))
		image.fill_rect(Rect2i(0, y, W, 1), color)
	for i in 235:
		var x := rng.randi_range(0, W - 1)
		var y := rng.randi_range(0, 171)
		image.set_pixel(x, y, Color("a5bfd4") if i % 5 else Color("fff3c9"))
		if i % 23 == 0:
			image.fill_rect(Rect2i(x - 1, y, 3, 1), Color("fff5d5"))
			image.fill_rect(Rect2i(x, y - 2, 1, 5), Color("fff5d5"))
	for y in range(-24, 25):
		for x in range(-24, 25):
			var r := x * x + y * y
			if r >= 561: continue
			var color := image.get_pixel(x + 388, y + 54)
			var light := 1.0 if r < 225 else (0.13 if r < 340 else 0.05)
			image.set_pixel(x + 388, y + 54, color.lerp(Color("ffe9ab"), light))
	for i in 16:
		image.fill_rect(Rect2i(rng.randi_range(0, W), rng.randi_range(157, 211),
			rng.randi_range(18, 83), rng.randi_range(1, 3)), Color("cf8670") if i % 2 else Color("d69578"))
	_sky = ImageTexture.create_from_image(image)
	for layer in 3: _hills.append(_strip(layer, rng))
	_runner = _sprite()
	visibility_changed.connect(func() -> void: set_process(is_visible_in_tree()))
	resized.connect(queue_redraw)

func _strip(layer: int, rng: RandomNumberGenerator) -> ImageTexture:
	var image := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var tone: Color = [Color("604462"), Color("243553"), INK][layer]
	for x in range(0, W, 2):
		var angle := TAU * x / W
		var y := 202 + 25 * layer + roundi(sin(3 * angle) * 9 + sin(5 * angle + layer) * 8 + sin(11 * angle) * 3)
		if layer == 2: y = FLOOR_Y
		image.fill_rect(Rect2i(x, y, 2, H - y), tone)
		if layer == 1 and x % 6 == 0:
			var height := rng.randi_range(12, 45)
			for offset in [-W, 0, W]: Hills.pine(image, x + offset, y + 3, height, tone)
		if layer == 2:
			image.fill_rect(Rect2i(x, y, 2, rng.randi_range(1, 3)), Color("b76b4c"))
			if x % 10 == 0:
				image.fill_rect(Rect2i(x, y + rng.randi_range(4, 17), 5, 1), Color("324051"))
			if rng.randf() < 0.13:
				var stem := rng.randi_range(3, 7)
				image.fill_rect(Rect2i(x, y - stem, 1, stem), Color("26515a"))
				image.fill_rect(Rect2i(x, y - stem, 2, 1), Color("ffce79"))
	return ImageTexture.create_from_image(image)

func _sprite() -> ImageTexture:
	var canvas := Image.create(27, 16, false, Image.FORMAT_RGBA8)
	var colors := {"o":"ff792c", "a":"ffba54", "r":"ad362b", "c":"fff1c8", "t":"6ddccb", "k":"201e35"}
	var lines := [
		"                a     a",
		"                ao   aa",
		"                arroooo",
		"                ooooaao",
		"cc             roooooka",
		"cccaaa        rrooooaccaak",
		" ccaaaooo     rrooccccccc",
		"  ccaaaoooooaartttttccc",
		"    aaaoooorrraaooocc",
		"      rooooorooooooc",
		"        rrroooorrrc",
		"          roorrrrro",
	]
	for y in lines.size():
		var row: String = lines[y]
		for x in row.length():
			if row[x] != " ": canvas.set_pixel(x, y, Color(colors[row[x]]))
	return ImageTexture.create_from_image(canvas)

func _process(_delta: float) -> void:
	_age = (Time.get_ticks_usec() - _started_usec) * 0.000001
	var next := floori(_age * 32)
	if next == _frame: return
	_frame = next
	queue_redraw()

func _draw() -> void:
	if _sky == null: return
	var step := maxf(size.x / W, size.y / H)
	var origin := (size - Vector2(W, H) * step) * Vector2(0.5, 0.85)
	draw_set_transform(origin, 0.0, Vector2.ONE * step)
	draw_texture(_sky, Vector2.ZERO)
	for i in _hills.size():
		var shift := floori(_age * [3, 10, 48][i]) % W
		draw_texture(_hills[i], Vector2(-shift, 0))
		draw_texture(_hills[i], Vector2(W - shift, 0))
	var beat := (_frame % 16) * 0.5
	var bob := 1 if fmod(beat, 4.0) < 2.0 else 0
	var x := W / 2 - 14
	for leg in 4:
		var phase: float = TAU * (beat + [0, 4, 3, 7][leg]) / 8.0
		var joint := x + (10 if leg < 2 else 17)
		var toe := joint + roundi(3.2 * sin(phase))
		var lift := maxi(0, roundi(2 * cos(phase)))
		var tint := Color("a63f34") if leg % 2 else Color("f6732d")
		draw_rect(Rect2((joint + toe) / 2, FLOOR_Y - 5 - bob, 2, 3), tint)
		draw_rect(Rect2(toe, FLOOR_Y - 3 - lift, 2, 2), tint)
		draw_rect(Rect2(toe, FLOOR_Y - 1 - lift, 3, 1), Color("542734"))
	draw_texture(_runner, Vector2(x, FLOOR_Y - 15 - bob))
