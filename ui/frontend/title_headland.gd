extends RefCounted
## Pixel-scale silhouettes for the title scene, drawn once on its canvas.

static func pine(canvas: Image, x: int, y: int, h: int, color: Color) -> void:
	if h < 4: return
	var w := maxi(1, h / 60)
	canvas.fill_rect(Rect2i(x - w + 1, y - h + 1, w * 2 - 1, h - 1), color)
	# Overlapping boughs taper to one tip even on the tallest silhouettes.
	for level in 5:
		var top := roundi(h * level * 0.125)
		var depth := maxi(2, roundi(h * (0.25 + 0.024 * level)))
		var span := maxi(1, roundi(h * (0.058 + 0.029 * level)))
		for j in range(depth):
			var radius := roundi(span * float(j) / depth)
			var fringe := posmod(level * 13 + x + j * 7, 5)
			var left := radius + (1 if fringe < 2 and j > 3 else 0)
			canvas.fill_rect(Rect2i(x - left, y - h + top + j, left + radius + 1, 1), color)

static func paint(canvas: Image, rng: RandomNumberGenerator) -> void:
	# Shores curl inwards from either side. Keep the open water in the middle.
	for x in range(0, 640, 3):
		if x > 367 and x < 484: continue
		var distance := maxf(367 - x, x - 484)
		var y := 298 - roundi(sin(x * 0.034) * 9 + minf(distance * 0.54, 74))
		var shade := Color("123347")
		canvas.fill_rect(Rect2i(x, y, 3, 360 - y), shade)
		if x % 9 == 0:
			pine(canvas, x, y + 6, int(minf(84, 0.81 * distance) * rng.randf_range(0.42, 1.1)), shade)
	for tree: Vector3i in [Vector3i(604, 248, 109), Vector3i(638, 245, 180), Vector3i(261, 319, 147)]:
		pine(canvas, tree.x, tree.y, tree.z, Color("102538"))
	for i in 28:
		var x := 454 + i * 7
		var y := 257 - int(i * 0.84) + rng.randi_range(-2, 1)
		var offset := 0
		if i < 5: offset = 19 - i * 3
		canvas.fill_rect(Rect2i(x, y, 7, 26), Color("432e44"))
		canvas.fill_rect(Rect2i(x + offset, y + 12, 8, 120), Color("10192c"))
		for j in 3:
			var tone := [Color("74404b"), Color("402d45"), Color("27233b")][j] as Color
			canvas.fill_rect(Rect2i(x + offset, y + 5, 6, rng.randi_range(10, 44) + j * 8), tone.darkened(i * 0.022))
			offset += 2
		canvas.fill_rect(Rect2i(x, y, 8, 8), Color("98494a"))
		canvas.fill_rect(Rect2i(x, y - 2, 7, 6), Color("e68143").lerp(Color("264044"), i * 0.038))
		canvas.fill_rect(Rect2i(x, y - 2, 7, 2), Color("ffcd62").lerp(Color("398270"), i * 0.037))
		for j in 4:
			var h := rng.randi_range(1, 6)
			canvas.fill_rect(Rect2i(x + rng.randi_range(0, 6), y - h, 1, h), Color("fdb548").lerp(Color("176557"), i * 0.036))
		if i % 4 == 0:
			for j in 5:
				canvas.fill_rect(Rect2i(x + j, y + 3, 2, rng.randi_range(4, 22)), Color("194340"))
	for x in range(0, 640, 3):
		var y := roundi(367 - maxf(0.0, x - 518) * 0.76 - maxf(0.0, 365 - x) * 0.50 + sin(x * 0.051) * 8)
		for j in 2:
			var h := rng.randi_range(2, 17)
			var color := Color("155054") if j == 0 else Color("081827")
			canvas.fill_rect(Rect2i(x, y - h, 3, 144), color)
			for k in 6:
				canvas.fill_rect(Rect2i(x + k, y - h - k, 1, h), color)
		if rng.randf() < 0.13: _flower(canvas, x, y, rng.randi_range(19, 34))
	for x in [474, 482, 582, 587, 597, 619]: _flower(canvas, x, 256 - (x - 462) / 9, rng.randi_range(8, 18))
	_creature(canvas)

static func _flower(canvas: Image, x: int, y: int, h: int) -> void:
	canvas.fill_rect(Rect2i(x, y - h, 1, h), Color("408165"))
	canvas.fill_rect(Rect2i(x - 3, y - h / 2 - 3, 3, 3), Color("51916a"))
	canvas.fill_rect(Rect2i(x - 2, y - h, 5, 2), Color("e97038"))
	canvas.fill_rect(Rect2i(x - 1, y - h - 2, 3, 3), Color("ffb73e"))
	canvas.fill_rect(Rect2i(x, y - h - 2, 2, 2), Color("fff3a1"))

static func _creature(canvas: Image) -> void:
	# One small scout in profile, with a bright ruff and a banded brush tail.
	var colors := {"k":"1e2033", "s":"552738", "b":"913137", "r":"c7492e", "o":"ef702d",
		"y":"ffa83c", "l":"ffdb7c", "c":"fff1bf", "w":"fffdf1", "t":"2d5861", "a":"66d3bc"}
	var rows := [
		"      ll              ll",
		"      lyll           lyl",
		"      lyooll       llyob",
		"      lyoorrl     lyoorb",
		"      lyosbrolyylyoskorb",
		"     lyyorrroooyyoskksrb",
		"    lyyooooooooyorbbbsrb",
		"   lyyooooooooooooorrrrb",
		"   lyooooyyoooooooorrrrb",
		"  lyooollllyooorrroorrrb",
		"  loollllyoooorrrrroorrb",
		"  looolkkoooooorrrrroorbs",
		"  lyookwkkoyyooorrbbrrrbs",
		"  lyookkkkoyyooorrrbbrrrs",
		" lccookttkoolyooorrrbbbbss",
		"lcccccokkooolllyoorrrrrbbbss",
		"kkcccccccccllllllyyoorrrbbss",
		"skccccccccclllcllllyyooorbss",
		"  slccccccccclcccllllyoorbbs",
		"    sllccccllccclllllyoorrbbs",
		"     ttaattttttttttbbrrroorbbs",
		"     ltaaaattttttssbbrrroorrbs",
		"    lclytaatttssbbrrroooorrrbss",
		"    lccclccllyrbbrrooooorrrbbss",
		"     lcclllyyorbbrrrooorrrrbbss",
		"     lclyyooorbbrrroooorrrrbbss",
		"      llyyooorbbrrrooorrrrbbsss",
		"       lyooorrbbrrroorrrrbbbsss",
		"        lyoorrsbrrroorrrbbbssss",
		"        lyoorrssbrrrrrrbbssssss",
		"        lyorrbssbbrrrbbbssssss",
		"        loorbbsssbrrbbbssssss",
		"        lorsss  sbbbbssssss",
		"       lbbsss  sbssssssss",
		"      lccsssk lccssssssk",
		"      kkkkkkk kkkkkkkkkk"]
	var tail := [
		"                 llcccll",
		"              lllcccccccl",
		"            llyyylccccclll",
		"          llooooyylcccclll",
		"         lyooorrooylccclll",
		"        lyooorrrrooylclll",
		"       lyoobbbrrrrooylll",
		"      lyoobbbbrrrrooyll",
		"     lyoobbbrrrooorryll",
		"    lyoobbbrrrooorrryl",
		"  llyoobbbrrroooorrbs",
		"lyyooobbbrrroooorrbbs",
		"ooorrrbbrrroooorrbbs",
		"rrrbbbrrrroooorrbbs",
		"bbbbrrrroooorrbbss",
		"brrrrroooorrbbbss",
		"rrrrooorrrbbbss",
		"rrorrrrrbbbss",
		"rrrrrbbbsss",
		"bbbbssss"]
	for section in [[tail, Vector2i(543, 207)], [rows, Vector2i(493, 177)]]:
		var lines: Array = section[0]
		for y in lines.size():
			var line: String = lines[y]
			for x in line.length():
				if line[x] == " ": continue
				canvas.fill_rect(Rect2i(section[1] + Vector2i(x, y) * 2, Vector2i(2, 2)), Color(colors[line[x]]))
