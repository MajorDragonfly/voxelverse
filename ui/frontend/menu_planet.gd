extends Control
## Painted at a fixed pixel grid. Only glints, wingbeats and sparks are animated.
## No second world, continuous viewport, global RNG draws or campaign resources.
const W := 640
const H := 360
const SHORE := 226
const SUN := Vector2i(407, 167)
const Cliff := preload("res://ui/frontend/title_headland.gd")
var _landscape: ImageTexture
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _next_frame := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_rng.seed = 7026
	var canvas := Image.create(W, H, false, Image.FORMAT_RGBA8)
	_sky(canvas)
	_ridges(canvas)
	_water(canvas)
	Cliff.paint(canvas, _rng)
	_landscape = ImageTexture.create_from_image(canvas)

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_time += delta
	if _time >= _next_frame:
		_next_frame = _time + 0.05
		queue_redraw()

func _draw() -> void:
	if _landscape == null: return
	var step := maxf(size.x / W, size.y / H)
	var origin := (size - Vector2(W, H) * step) * Vector2(0.79, 0.51)
	draw_set_transform(origin, 0, Vector2.ONE * step)
	draw_texture(_landscape, Vector2.ZERO)
	# Distant birds turn across the light at three different depths.
	for i in 6:
		var x := 475 - floori(fposmod(_time * 1.8 + i * 7.0, 156.0))
		var y := 123 + roundi(sin(_time * 0.42 + i * 1.7) * 5 + i * 2.7)
		var flap := roundi(sin(_time * 5.2 + i * 1.7))
		var tint := Color("594463", smoothstep(319, 360, x) * (1.0 - smoothstep(435, 475, x)))
		draw_rect(Rect2(x, y, 1, 1), tint)
		for side in [-1, 1]:
			draw_rect(Rect2(x + side, y + flap, 1, 1), tint)
			if i % 2 == 0: draw_rect(Rect2(x + 2 * side, y + flap * 2, 1, 1), tint)
	for i in 39:
		var x := 403 + roundi(sin(i * 83.1 + _time * 0.26) * (17 + i))
		var y := 228 + (i * 43) % 66
		draw_rect(Rect2(x, y, 1 + i % 6, 1), Color("fff9bd", maxf(0.0, 0.72 * sin(_time * 2.1 + i))))
	for i in 24:
		var x := 473 + (i * 23) % 160 + roundi(5 * sin(i + _time * 0.4))
		var y := 198 + roundi(fposmod(i * 51.2 - _time * 3, 83))
		var light := maxf(0.0, sin(i * 11.1 + _time * 1.45))
		draw_rect(Rect2(x - 1, y - 1, 3, 3), Color("ff9f3a", light * 0.24))
		draw_rect(Rect2(x, y, 1, 1), Color("ffed8f", light))
	# Contrast follows the menu, including 4:3 and wide layouts.
	draw_set_transform(Vector2.ZERO)
	var edge := clampf(0.09 + 520.0 / size.x, 0.33, 0.75)
	_fade(Rect2(0, 0, edge * size.x, size.y), 0.98, 0.86)
	_fade(Rect2(edge * size.x, 0, size.x * 0.23, size.y), 0.86, 0)

func _fade(rect: Rect2, a: float, b: float) -> void:
	var l := Color("081827", a)
	var r := Color("081827", b)
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, 0), rect.end,
		Vector2(rect.position.x, size.y)]), PackedColorArray([l,r,r,l]))

func _sky(canvas: Image) -> void:
	var sky := Gradient.new()
	sky.offsets = PackedFloat32Array([0.0, 0.24, 0.52, 0.72, 0.87, 1.0])
	sky.colors = PackedColorArray([Color("102342"), Color("225478"), Color("54b5bc"),
		Color("ffc484"), Color("ff976d"), Color("ca7080")])
	for y in SHORE:
		canvas.fill_rect(Rect2i(0, y, W, 1), sky.sample(float(y) / SHORE))
	for i in 220:
		var x := _rng.randi_range(0, W - 1)
		var y := _rng.randi_range(0, 96)
		var tint := canvas.get_pixel(x, y).lerp(Color("fff7ce"), _rng.randf_range(0.25, 0.88))
		canvas.set_pixel(x, y, tint)
		if i % 19 == 0:
			canvas.fill_rect(Rect2i(x - 1, y, 3, 1), tint)
			canvas.fill_rect(Rect2i(x, y - 2, 1, 5), tint)
	# Sun glow follows a circular falloff rather than a rectangular gradient.
	for y in range(50, SHORE):
		for x in range(SUN.x - 113, SUN.x + 113):
			var d := Vector2i(x, y).distance_to(SUN)
			if d > 112: continue
			var glow := 1.0 - smoothstep(32, 112, d)
			var color := canvas.get_pixel(x, y).lerp(Color("ffdf85"), glow * 0.87)
			if d < 36: color = Color("fff9c2")
			canvas.set_pixel(x, y, color)
	_satellite(canvas)
	for i in 42:
		var x := _rng.randi_range(150, W)
		var y := _rng.randi_range(72, 181)
		if x > 422 and y < 111: continue
		var length := _rng.randi_range(14, 86)
		var color := canvas.get_pixel(mini(x, W - 1), y).lerp(Color("fff0ba"), 0.38)
		canvas.fill_rect(Rect2i(x - length / 2, y, length, 1), color)
		if i % 3 == 0: continue
		for j in 6:
			var h := _rng.randi_range(1, 6)
			canvas.fill_rect(Rect2i(x + _rng.randi_range(-21, 12), y - h, _rng.randi_range(7, 23), h), color)

func _satellite(canvas: Image) -> void:
	var center := Vector2i(530, 71)
	for y in range(-43, 44):
		for x in range(-75, 76):
			var p := center + Vector2i(x, y)
			var color := canvas.get_pixelv(p)
			var d := Vector2(x, y).length()
			var v := y + x * 0.38
			var ring := Vector2(x, v * 4.5).length()
			if d < 37:
				var light := clampf(0.24 - x * 0.011 + y * 0.007, 0.0, 1.0)
				var band := floorf((y + x * 0.38 + x * x * 0.006) * 0.33)
				var base := Color("21557a").lerp(Color("97dfd8"), light + 0.045 * sin(band * 8))
				color = color.lerp(base, 0.88)
				if d > 35.6: color = color.lerp(Color("f9f6be"), light)
			if (ring > 50 and ring < 62 or ring > 65 and ring < 68) and (d > 37 or v > 0):
				color = color.lerp(Color("ffe9bd"), 0.58 if v > 0 else 0.29)
			canvas.set_pixelv(p, color)

func _ridges(canvas: Image) -> void:
	var layers := [
		[Color("cc7980"), Color("f49e78"), 192, 34, 17],
		[Color("885e7c"), Color("bd737e"), 200, 39, 38],
		[Color("4e5576"), Color("786182"), 214, 55, 14],
		[Color("244360"), Color("45556f"), 224, 52, 32]]
	for i in layers.size():
		var row: Array = layers[i]
		var last := SHORE
		for x in range(0, W, 2):
			var distance := smoothstep(0, 139, absf(x - SUN.x))
			var peak := absf(sin((x + row[4]) * 0.036 + i * 0.78))
			var jagged := sin(x * 0.12 + i) * 0.08 + _rng.randf_range(-0.02, 0.02)
			var height := roundi((0.18 + peak * 0.82 + jagged) * row[3] * distance)
			var y := mini(SHORE, int(row[2]) - height + int((1.0 - distance) * 5))
			canvas.fill_rect(Rect2i(x, y, 2, SHORE - y), row[0])
			if x < SUN.x and last < y or x > SUN.x and last > y:
				canvas.fill_rect(Rect2i(x, y, 2, mini(SHORE - y, 1 + height / 3)), row[1])
			if i > 1 and x % 4 == 0 and height > 9:
				Cliff.pine(canvas, x, y + 3, _rng.randi_range(6, i * 5), row[0])
			last = y
	# Two stepped plateaus and a ribbon of falling water.
	for bank: Vector2i in [Vector2i(265, 150), Vector2i(301, 182)]:
		for i in 15:
			var top := bank.y + _rng.randi_range(-2, 2)
			var x := bank.x + i * 4
			canvas.fill_rect(Rect2i(x, top, 4, SHORE - top), Color("243950") if i % 3 else Color("313f5d"))
			canvas.fill_rect(Rect2i(x, top, 4, 3), Color("376367"))
			if i % 2: Cliff.pine(canvas, x, top, _rng.randi_range(10, 28), Color("24405a"))
	for x in range(341, 348):
		canvas.fill_rect(Rect2i(x, 182, 1, 44), Color("a0d4c3") if x % 3 else Color("6299a7"))
		canvas.fill_rect(Rect2i(x - 2, 224 - x % 3, 6, 4), Color("bed0bd"))

func _water(canvas: Image) -> void:
	for y in range(SHORE, H):
		var depth := float(y - SHORE) / (H - SHORE)
		var tint := Color("e29585").lerp(Color("21466a"), minf(1, sqrt(depth * 1.8)))
		canvas.fill_rect(Rect2i(0, y, W, 1), tint)
		for x in range(180, W, 4):
			var source := canvas.get_pixel(x, 225 - (y - SHORE) / 2)
			if source.b > source.r:
				canvas.fill_rect(Rect2i(x + _rng.randi_range(-2, 2), y, 5, 1), tint.lerp(source, 0.68))
		for j in 27:
			canvas.fill_rect(Rect2i(_rng.randi_range(225, W), y, _rng.randi_range(3, 21), 1),
				tint.lerp(Color("ffda9d"), _rng.randf_range(0.02, 0.19)))
		for j in 4:
			var width := int(10 + depth * 92)
			var offset := _rng.randi_range(-width, width)
			var shine := tint.lerp(Color("fff39e"), _rng.randf_range(0.49, 1) * (1.0 - depth))
			canvas.fill_rect(Rect2i(SUN.x + offset - 6, y, _rng.randi_range(4, 21), 1), shine)
