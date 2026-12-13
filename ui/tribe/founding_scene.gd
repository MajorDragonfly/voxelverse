extends Control
## A paused camera can still be inside a spawning creature. Give this choice
## its own moonlit clearing, independent of the current lens and terrain.
const Woods := preload("res://ui/frontend/title_headland.gd")
var _scene: ImageTexture

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)

func _draw() -> void:
	if _scene == null:
		_scene = _clearing()
	var factor := maxf(size.x / 480.0, size.y / 270.0)
	var span := Vector2(480, 270) * factor
	draw_texture_rect(_scene, Rect2((size - span) * 0.5, span), false)

func _clearing() -> ImageTexture:
	var canvas := Image.create(480, 270, false, Image.FORMAT_RGBA8)
	var random := RandomNumberGenerator.new()
	random.seed = 1529
	for y in 270:
		var color := Color("0d1e39").lerp(Color("386c85"), minf(1, y / 141.0))
		color = color.lerp(Color("da9462"), smoothstep(128, 194, y))
		canvas.fill_rect(Rect2i(0, y, 480, 1), color)
	for i in 155:
		var x := random.randi_range(0, 479)
		var y := random.randi_range(0, 102)
		canvas.set_pixel(x, y, Color("f6e1aa") if i % 4 == 0 else Color("83abc0"))
	# Crescent and low clouds.
	for y in range(-19, 20):
		for x in range(-19, 20):
			if x*x + y*y < 355 and (x-8)*(x-8) + (y+5)*(y+5) > 283:
				canvas.set_pixel(373+x, 56+y, Color("ffe6a9"))
	for i in 23:
		canvas.fill_rect(Rect2i(random.randi_range(0,470), random.randi_range(85,132),
			random.randi_range(17,77), random.randi_range(1,3)), Color("6c8792"))
	for i in 3:
		var color: Color = [Color("335470"), Color("1b3851"), Color("0e2338")][i]
		for x in range(0, 480, 3):
			var height := 154 + i * 32 + roundi(sin(i * 3.2 + x / 43.0) * 17)
			canvas.fill_rect(Rect2i(x, height, 3, 270 - height), color)
			if x % (i * 3 + 6) == 0:
				Woods.pine(canvas, x, height + 5, random.randi_range(12, 24 + i * 22), color)
	for x in [9, 47, 398, 457]:
		Woods.pine(canvas, x, 246, 165 if x < 20 or x > 450 else 113, Color("091b2b"))
	for tent: Vector2i in [Vector2i(83, 219), Vector2i(122, 224), Vector2i(365, 220)]:
		_tent(canvas, tent)
	for x in range(0, 480, 2):
		var y := 232 + roundi(9 * sin(x * 0.046))
		canvas.fill_rect(Rect2i(x, y, 2, 270 - y), Color("081827"))
	for i in 42:
		var x := random.randi_range(0, 478)
		var y := random.randi_range(177, 253)
		canvas.fill_rect(Rect2i(x, y, 2, 1), Color("ffbd69"))
	return ImageTexture.create_from_image(canvas)


func _tent(canvas: Image, site: Vector2i) -> void:
	var tip := site - Vector2i(0, 38)
	for i in range(-5, 2):
		for side in [-1, 1]:
			canvas.fill_rect(Rect2i(tip.x + side * i - 1, tip.y + 2 * i, 2, 3), Color("a66a44"))
	# Warm canvas toward the fire, indigo shadow toward the trees.
	for i in range(1, 20):
		var y := tip.y + i * 2
		canvas.fill_rect(Rect2i(site.x - i, y, i * 2, 2), Color("753e3a"))
		canvas.fill_rect(Rect2i(site.x - i, y, i + i / 3, 2), Color("d88143"))
		canvas.fill_rect(Rect2i(site.x - i, y, 2, 2), Color("f6ae57"))
		if i in [6, 8, 16]:
			canvas.fill_rect(Rect2i(site.x - i, y, i * 2, 2), Color("a44335"))
		if i == 7:
			for u in range(-6, 6, 4):
				canvas.fill_rect(Rect2i(site.x + u, y, 2, 2), Color("ffcd77"))
		if i >= 12:
			var opening := i - 11
			canvas.fill_rect(Rect2i(site.x - opening, y, 2 * opening, 2), Color("653a32"))
			canvas.fill_rect(Rect2i(site.x - opening + 1, y, 2 * opening - 2, 2), Color("ffbf55"))
			if i > 14: canvas.fill_rect(Rect2i(site.x + 14 - i, y, (i - 14) * 2, 2), Color("ffe9a4"))
