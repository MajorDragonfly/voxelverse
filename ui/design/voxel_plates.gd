extends RefCounted
## Small, original sprite plates for the field guide. A shared sunset palette
## keeps stamps legible on both the navy tabs and the ochre action buttons.
const PALETTE := {
	"#":"211a2d", "b":"583038", "r":"9f4031", "o":"e7682e", "a":"ff9b3b",
	"y":"ffcf60", "w":"fff2c7", "p":"e3ac72", "l":"97e5d6", "t":"35a999",
	"g":"166366", "i":"264365", "s":"6687a0", "h":"abc3c4", "v":"885478"
}
const PLATES := {
"farcall":[
	"..ll........ww..",
	"..ll........ww..",
	"....llll......ww",
	"....llll......ww",
	"llttggll..ll..ww",
	"llttggll..ll..ww",
	"llttggll..ll..ww",
	"llttggll..ll..ww",
	"....llll......ww",
	"....llll......ww",
	"..ll........ww..",
	"..ll........ww..",
	"................"],
"listen":[
	"....llllllll....",
	"....llllllll....",
	"..lltt....ttll..",
	"..lltt....ttll..",
	"..ll..llll..ll..",
	"..ll..llll..ll..",
	"......lltt..ll..",
	"......lltt..ll..",
	"....llgg..llll..",
	"....llgg..llll..",
	"....tt..ll......",
	"....tt..ll......",
	"....llll........"],
"rhythm":[
	"......wwyy......",
	"......wwyy......",
	"....wwyy........",
	"....wwyy........",
	"....yy......ll..",
	"....yy......ll..",
	"..wwyy....lltt..",
	"..wwyy....lltt..",
	"..yy....lltt....",
	"..yy....lltt....",
	"wwyyyyyyll......",
	"wwyyyyyyll......",
	"tttttttttttttt.."],
"crush":[
	"ooaaaaaaaaaaoo..",
	"ooaaaaaaaaaaoo..",
	"oowwww..wwwwrr..",
	"oowwww..wwwwrr..",
	"..wwyy..yyww....",
	"..wwyy..yyww....",
	"....yy..yy......",
	"....yy..yy......",
	"......yy........",
	"......yy........",
	"..yyyy..yyyy....",
	"..yyyy..yyyy....",
	"oorroorroorroo.."],
"frenzy":[
	"......wwwwyy....",
	"......wwwwyy....",
	"....wwwwyy......",
	"....wwwwyy......",
	"..wwyyyy........",
	"..wwyyyy........",
	"..aaaaaaaaoo....",
	"..aaaaaaaaoo....",
	"......aaoo......",
	"......aaoo......",
	"....oooo........",
	"....oooo........",
	"..oo............"],
"brace":[
	"......ww........",
	"......ww........",
	"..wwwwyyaaoo....",
	"..wwwwyyaaoo....",
	"wwyyyyyyaaaaoo..",
	"wwyyyyyyaaaaoo..",
	"wwyywwyyaaoooo..",
	"wwyywwyyaaoooo..",
	"..wwyyaaoooo....",
	"..wwyyaaoooo....",
	"....yyaaoo......",
	"....yyaaoo......",
	"......oo........"],
"stride":[
	"........wwaa....",
	"........wwaa....",
	"..wwww....wwaa..",
	"..wwww....wwaa..",
	"..........yywwaa",
	"..........yywwaa",
	"wwwwyyyyyyaaaaoo",
	"wwwwyyyyyyaaaaoo",
	"..........yyaaoo",
	"..........yyaaoo",
	"..yyyy....aaoo..",
	"..yyyy....aaoo..",
	"........aaoo...."],
"wind":[
	"........wwww....",
	"........wwww....",
	"......ww....ww..",
	"......ww....ww..",
	"..wwwwwwwwwwww..",
	"..wwwwwwwwwwww..",
	"................",
	"................",
	"yyyyyyaaaaaaoo..",
	"yyyyyyaaaaaaoo..",
	"..........aaoo..",
	"..........aaoo..",
	"........oooo...."],
"reserve":[
	"......ww........",
	"......ww........",
	"....wwllll......",
	"....wwllll......",
	"....wwlltt......",
	"....wwlltt......",
	"..wwlllltttt....",
	"..wwlllltttt....",
	"..wwlllltttt....",
	"..wwlllltttt....",
	"..yyllllggtt....",
	"..yyllllggtt....",
	"....yyyyyy......"],
"chase":[
	".......##..##...",
	"......#ww##ww#..",
	"......#wy##wy#..",
	"....##.##..##...",
	"...#wy#......##.",
	"...#ya#.####.#y#",
	"...###.#lwwl##a#",
	".##...#lltttl##.",
	"#lg###lltttttl#.",
	".##.#llttgggtt#.",
	"..###lttg##ggt#.",
	".#lt##gg#..###..",
	"..##..##........"],
"duet":[
	"............##..",
	".........###w#..",
	"......###wyya#..",
	"......#yyaab##..",
	"......#ob###t#..",
	"......#t#..#t#..",
	"......#t#..#t#..",
	"......#t#.##t#..",
	"....###t##wll#..",
	"...#wllt##ltg#..",
	"...#ltgg#.###...",
	"...#tgg#........",
	"....###.........",
],
"harmony":[
	".......##.......",
	".....##ll##.....",
	"...##l#tt#l##...",
	"..#ltg####gtl#..",
	".#lt##.##.##tl#.",
	".#t#.##yy##.#t#.",
	".##.#wyaaaa#.##.",
	".##.#yaooor#.##.",
	".#t#.#aorr#.#t#.",
	".#lt#.####.#tl#.",
	"..#lt#....#tl#..",
	"...##l####l##...",
	".....#ltgt#.....",
	"......####......",
],
"counter":[
	".......##.......",
	"......#yy#......",
	".....#ywwy#.....",
	"....#ya##ay#....",
	"...#aa#..#aa#...",
	"..#oo######oo#..",
	".#o#.#ywwy#.#o#.",
	".##..#yaaay#.##.",
	"....#aaoo#......",
	"...#aoor#.......",
	"..#orr##........",
	"..###.........#.",
],
"combo":[
	"..#####..#####..",
	".#wwww####wwww#.",
	".#wwppbb##wwpp#.",
	".#wp#bbbbbb#pp#.",
	".#p#.#rrrr#.#p#.",
	"..#...####...#..",
	"...##......##...",
	"..#oa#....#ao#..",
	"...##.####.##...",
	"..#..#obbb#..#..",
	".#w##roooor##w#.",
	".#pw########wp#.",
	"..#pppppppppp#..",
	"...##########...",
],
"scent":[
	".......##.......",
	"......#ww#......",
	".....#wyya#.....",
	".....#wyya#.....",
	"...##wy##ya##...",
	"..#wyy#ii#yaa#..",
	".#wwy#illt#yaa#.",
	".#yya#itgg#orr#.",
	"..#yaa#gg#orb#..",
	"...##aa##or##...",
	".....#aorr#.....",
	".....#aorr#.....",
	"......#or#......",
	".......##.......",
],
"nectar":[
	".........####...",
	"...###..#lllt#..",
	"...#lt##ltgg#...",
	"....#gt#gg##....",
	".....##g##......",
	"...###b#b####...",
	"..#waor#waoor#..",
	".#yaoor#aoorr#..",
	".#aorrb#orrbb#..",
	"..#rrb#rr#bb#...",
	"...###waor##....",
	".....#aorr#.....",
	".....#rrbb#.....",
	"......####......",
],
"forager":[
	"...........###..",
	"........###lt#..",
	"......##llltg#..",
	"....##ltllgtg#..",
	"...#lttll#gtt#..",
	"..#ltttl#gtgg#..",
	"..#lttl#gtgg#...",
	"..#ttl#ttggg#...",
	"..#lt#ttggg#....",
	"..#t#gtgg##.....",
	"...#gtg##.......",
	"..#p###.........",
	".#p#............",
	".##.............",
],
"trail":[
	"....##....##....",
	"...#ww#..#ww#...",
	"...#yy#..#yy#...",
	"....##....##....",
	"......####......",
	".....#wwww#.....",
	".#..#wyyyyy#..#.",
	".#a##yyyyya##a#.",
	".#ao##aaao##oa#.",
	"..#oa######ao#..",
	"..#raaooroaor#..",
	"...#rrroooor#...",
	"....#bbbbbb#....",
	".....######.....",
],
"focus":[
	"......##........",
	".....#yy#.......",
	"......##..#.....",
	"....######......",
	"..##lwwlllg##...",
	".#lw#llll#gtg#..",
	".#w#i#wlii#gtt#.",
	"..#t#iiiig#gt#..",
	"...##ggggg###...",
	".....#####......",
	"......#....##...",
	"..........#yy#..",
	"...........##...",
],
"ward":[
	".......##.......",
	".....##yy##.....",
	"...##ywyyya##...",
	".##aayywyyaaa##.",
	".#a##ooaaoo##o#.",
	".#a#it#yy#ii#o#.",
	".#o#it#yy#ii#r#.",
	".#o#it#yy#ii#r#.",
	"..#r#t#ya#i#b#..",
	"..#r#t#ya#i#b#..",
	"...#r##oa##b#...",
	"....#r#or#b#....",
	".....#r##b#.....",
	"......####......",
],
"creature":[
	".##........##...",
	".#o#......#o#...",
	".#ao######oa#...",
	".#awoaaaoowo#...",
	".#braaaaoorb#...",
	"#ooaaaaoooorr#..",
	"#aaw#oao#wwor#..",
	"#aww#aoo#wwwr#..",
	".#wwww##wwpp#...",
	"..#pwwwwppp#....",
	"...#gttttg#.....",
	"....##gg#lt#....",
	"......##.##....."],
"nest_group":[
	"..........#.....",
	"......#..#t##...",
	".....#tg#gttg#..",
	"......#gb###....",
	"...###.#b###....",
	"..#wwp###wlth#..",
	".#wwwpp#wwllt#..",
	".#wypap#wlltt#..",
	"##pappb#llttg###",
	"#oyyabbbggbayyo#",
	".#rooyyyyaoobr#.",
	"..#brooaaorb##..",
	"...##bbbbb##....",
	".....#####......"],
"tribe":[
	"......#.#.......",
	"......#b#.......",
	".....#oyo#......",
	"....#oywyo#.....",
	"...#ayyyyao#....",
	"..#ayaaayaar#...",
	".#yyaoyaaaoor#..",
	"#aororrrroorrb#.",
	".#bbppbbpppb#...",
	".#opw#bb#ppb#...",
	".#ppp####ppb#...",
	".#app####pob#...",
	"##ttg#bb#ggg##..",
	".############..."],
"medieval":[
	".......#####....",
	".......#oaoo#...",
	".......#b###....",
	"......#oar#.....",
	".#.#.#oaaar#.#.#",
	"#h#h#h#ppp#h#h#h",
	"#wwhhi#p#p#wwhhi",
	".#hhs#hphp#hhsi#",
	".#h#s#hhhh#h#si#",
	".#hhs#i##s#hhsi#",
	".#hhs##bb##hhsi#",
	".#hss##bb##hssi#",
	"#ssii##br##ssii#",
	"################"],
"modern":[
	".........hh.s...",
	"........s.......",
	".......####.....",
	".......#op#.....",
	".......#ww#..###",
	".......#rr#..#o#",
	"....##.#op#.##p#",
	"..##lh##rr##lh##",
	"##lltg##p#llttg#",
	"#siiiiiiiiiiiii#",
	"#orwwbwwbwwbwwr#",
	"#rryybaabaybyyr#",
	"#obbb####bbbbbr#",
	"#iiss#hh#ssissi#",
	"################"],
"space":[
	"............w...",
	"....####...wyw..",
	"..##lltt##..w...",
	".#llttgggi#...##",
	".#ltgggiii###yw#",
	"#ltgggi##pwypp#.",
	"#ggii#pwwwp#b#..",
	"#g##ywwyp#is#...",
	"#oywyp#iiisi#...",
	"yyp##iisssi#....",
	"##..#sssii#.....",
	"....######..l..."],
"journal":[
	".....##########.",
	"...##wwwwwwwwp#.",
	".##ppppppppppb#.",
	"#br############.",
	"#oo#ggttttttgg#.",
	"#rr#gtggyyggtg#.",
	"#or#gtgywwygtg#.",
	"#or#gtywwwwytg#.",
	"#rr#gtgyyyogtg#.",
	"#or#gtggbbggtg#.",
	"#or#ggttttttgg#.",
	"#bb###########..",
	"#bpwwwwwwwoo#...",
	".#########or#...",
	"..........#.#..."],
"social":[
	".###########....",
	"#llllllllllt#...",
	"#ltgggggggtt#...",
	"#ltwwggwwgtt#...",
	"#ltwwwwwwgtt###.",
	"#ltgwwwwggtt#vo#",
	"#ltggwwgggtt#vo#",
	"#ltttttttttg#vo#",
	".##ttg######vvo#",
	"..#lg#bpppppppo#",
	"..#g#.#yyyyyyyo#",
	"..##...#####oy#.",
	"............#o#.",
	".............##."],
"aggression":[
	".......##.......",
	"......#yy#..#...",
	".....#yyyr##o#..",
	"...#.#ayyo#ar#..",
	"..#o#oaayyyyo#..",
	"..#roaaaayyyyr#.",
	".#roaaawyayyyr#.",
	".#rooawwwaaaor#.",
	".#roaywwwwyaor#.",
	".#rooawwwyaorr#.",
	"..#broayyorrb#..",
	"...#brrorrbb#...",
	"....########...."],
"support":[
	"...###....###...",
	"..#wwy#..#wpp#..",
	".#wyyyy##ypppa#.",
	".#yyyyaaaappao#.",
	"..#yyyaaaaaao#..",
	"...#yyaaaaao#...",
	".##.#yaaaao#.##.",
	"#lt#.#aoor#.#tl#",
	"#ltg#.####.#gtl#",
	"#gltg######gtlg#",
	".#gllttttttllg#.",
	"..#ggllllllgg#..",
	"...##########..."],
"hunter":[
	".....##...##....",
	"....#yy#.#yy#...",
	"....#oa#.#ao#...",
	".##.#or#.#ro#.##",
	"#ww#.##...##.#ww",
	"#yo#..####...#ya",
	"#or#.#yyaa#..#or",
	".##.#ayyyya#..#.",
	"...#ayyaaaoo#...",
	"..#oyaaaarorr#..",
	"..#ooorrbroor#..",
	"...###bb#bb##...",
	"......##.##....."],
"endurance":[
	"........#####...",
	".......#wwwy#...",
	"......#wwwy#....",
	".....#wwyy#.....",
	"....#wwyyy#.....",
	"...#wyyyya####..",
	"..#wyyyyyyyya#..",
	"..###aayyyya#...",
	".....#ayyaa#....",
	"....#aayaa#.....",
	"....#ayaa#......",
	"...#ayao#.......",
	"...#aoo#........",
	"..#oo##.........",
	"..###..........."],
"fleet":[
	".......##.......",
	".......#p#......",
	"......h#wh#.....",
	".....hh#wwh#....",
	"....hlh#wwwh#...",
	"...hllh#wwpwh#..",
	"..hlllh#wwwwwp#.",
	".#ggggg#pppppp#.",
	"##baaaa#oooorr##",
	".#obbrrroorrbb#.",
	"..#bbboooobb##..",
	"ggtt########lttg",
	"..glttttttttg..."],
"new_game":[
	"..........###...",
	"........##yyw#..",
	"....#..#yywww#..",
	"...#w#.#yyyyy#..",
	"...#ww#.#yyy#...",
	"..#wwwp#.#i#....",
	".#swshhs#slg#...",
	".#ssihss#ttgg#..",
	"#issiiisgggggg#.",
	"#gtttttgggtggg#.",
	".#ggbbrrbbbbr#..",
	"..##bbbirbb##...",
	"....###bb##.....",
	".......##......."],
"save":[
	"...##########...",
	".##pyyypppppb##.",
	"#yyo#oaaaao#oor#",
	"#poo#ooooor#rrb#",
	"#ypp#ooooor#rrb#",
	"#bbb########bbb#",
	"#ppybb#ww#bbpyp#",
	"#rrrbb#yy#bbbbr#",
	"#oaoob####boorr#",
	"#oorobrrrrobrrb#",
	"#rroobbbbbobbrb#",
	".##############."],
"settings":[
	"......####......",
	"..##..#wh#..##..",
	".#ww##whhh##wh#.",
	".#hwwhhhhhhhhs#.",
	"..#whh####hhs#..",
	".#whh#oyyo#hhs#.",
	"##hh#oy##yo#hhs#",
	"#whh#oy##ao#hhs#",
	"##ss#roaao#hsss#",
	"..#hs#rrrr#ss#..",
	".#hhss####sshb#.",
	".#hhsisssssihs#.",
	"..##..#hs#..##..",
	"......####......"],
"controls":[
	"..####....####..",
	".#wwwh####hllh#.",
	".#hhhhhsshhlhh#.",
	"#hh#hhhhhhhrohs#",
	"#h###hhsshtthhs#",
	"#hh#hhhsshhlhhs#",
	"#hhhhsshhssssss#",
	"#hsss######sssi#",
	"#ssi#......#sii#",
	".###........###."],
"quit":[
	"...#########....",
	"...#wwwpppp#....",
	"...#pbbbbbp#....",
	"...#pbooobp#....",
	"...#pborrbp#.#..",
	"...#pboob###ya#.",
	"...#pbrb#wwyyya#",
	"...#pbrr####ya#.",
	"...#pbrrrbp#.#..",
	"...#pbrrrbp#....",
	"..#hhhhhhhhs#...",
	".#ssssssssssi#..",
	".#############.."],
"play":[
	".....##.........",
	"....#wl#........",
	"....#wll##......",
	"....#wlllt##....",
	"....#wlllltt#...",
	"....#wllllltg#..",
	"....#wlllttg#...",
	"....#llttg##....",
	"....#ltg##......",
	"....#tg#........",
	".....##........."]
}
static var _cache: Dictionary = {}

static func _stamp(im: Image, id: String, x: int, y: int) -> void:
	var rows: Array = PLATES[id]
	for j in rows.size():
		var row: String = rows[j]
		for i in row.length():
			if row[i] != ".": im.set_pixel(x + i, y + j, Color(PALETTE[row[i]]))

static func icon(id: String) -> Texture2D:
	if _cache.has(id): return _cache[id]
	var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	_stamp(im, id, 0, (16 - PLATES[id].size()) / 2)
	_cache[id] = ImageTexture.create_from_image(im)
	return _cache[id]

static func talent(id: String) -> Texture2D:
	if id == "creature.aggression.legacy": return icon("ward")
	return skill(id.get_slice(".", 2))


static func skill(id: String) -> Texture2D:
	var symbol: String = {"approach":"social", "teamwork":"nest_group", "practice":"journal", "legacy":"tribe"}.get(id, id)
	return icon(symbol if PLATES.has(symbol) else "journal")


static func view(id: String, extent: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon(id)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2.ONE * extent
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return rect

## Extend the chapter plate over the width of the reference spread. The
## slopes at either end are continuous, with the landmark on the right.
static func horizon(id: String) -> Texture2D:
	var key := "horizon_" + id
	if _cache.has(key): return _cache[key]
	var im := Image.create(232, 28, false, Image.FORMAT_RGBA8)
	var night := id == "space"
	var lake := panorama(id).get_image()
	im.blit_rect(lake, Rect2i(0, 0, 96, 28), Vector2i(136, 0))
	for x in 138:
		for y in 28:
			im.set_pixel(x, y, lake.get_pixel(30, y) if y < 5 else lake.get_pixel(22, y))
		var ridge := roundi(14 + sin(x * 0.19) * 2.4 + cos(x * 0.08) * 4.0)
		im.fill_rect(Rect2i(x, ridge, 1, 28 - ridge), Color("664460" if night else "975960"))
		var slope := roundi(18 + sin(x * 0.18) * 1.8 + cos(x * 0.12) * 2.0)
		im.fill_rect(Rect2i(x, slope, 1, 28 - slope), Color("383451"))
		if x % 9 == 0: im.set_pixel(x, (x * 7) % 8, Color("f6e8c1"))
	for tree in 24:
		var x := 4 + tree * 5 + tree % 3
		var height := 4 + (tree * 7) % 11
		for i in height:
			var span := int(i * 0.21) + (1 if i % 3 == 2 else 0)
			im.fill_rect(Rect2i(x - span, 22 - height + i, span * 2 + 1, 1), Color("162839"))
	for x in 138:
		var y := 21 + roundi(sin(0.13 * x) * 1.8)
		im.fill_rect(Rect2i(x, y, 1, 28 - y), Color("241e31"))
		im.set_pixel(x, y, Color("c68144") if x % 4 else Color("f6c159"))
	_stamp(im, "creature", 23, 8)
	_cache[key] = ImageTexture.create_from_image(im)
	return _cache[key]

## A miniature of the lake on the title screen, revisited in every chapter.
static func panorama(id: String) -> Texture2D:
	var key := "lake_" + id
	if _cache.has(key): return _cache[key]
	var im := Image.create(96, 28, false, Image.FORMAT_RGBA8)
	var sky := ["315677","477e95","77b0ab","ffbe77","f59759","d97153","814455"]
	if id == "space": sky = ["201e39","2f2950","44335c","714069","a95860","c26658","8d4c55"]
	for row in 7:
		im.fill_rect(Rect2i(0, 4 * row, 96, 4), Color(sky[row]))
	for i in 22:
		im.set_pixel((i * 43) % 96, (i * 41) % 10, Color("f5e1bc"))
	for i in 11:
		var half := [2, 4, 4, 5, 5, 5, 5, 5, 4, 4, 2]
		im.fill_rect(Rect2i(34 - half[i], 6 + i, half[i] * 2 + 1, 1), Color("fff3ae"))
	for ridge in 2:
		for x in 96:
			var y := 16 + ridge * 3 - roundi(3.0 * sin(x * 0.18 + ridge * 1.1) + 1.7 * cos(x * 0.38))
			im.fill_rect(Rect2i(x, y, 1, 28 - y), Color("9a5962") if ridge == 0 else Color("423853"))
	im.fill_rect(Rect2i(0, 20, 96, 8), Color("37617a"))
	for i in 8:
		im.fill_rect(Rect2i(23 + (i * 5) % 9, 20 + i, 16 - i, 1), Color("ffe198") if i % 2 == 0 else Color("aa7e68"))
	for x in [3, 10, 15, 20, 48, 84, 89, 92]:
		var height: int = 6 + x % 9
		for i in height:
			var span: int = int(i * 0.23) + (1 if i % 3 == 2 else 0)
			im.fill_rect(Rect2i(x - span, 22 - height + i, 2 * span + 1, 1), Color("162839"))
	for x in 96:
		if x > 18 and x < 42: continue
		var y := 21 + roundi(sin(0.24 * x) * 2.0)
		im.fill_rect(Rect2i(x, y, 1, 28 - y), Color("241e31"))
		im.set_pixel(x, y, Color("c68144") if x % 4 else Color("f6c159"))
		if x % 4 == 0: im.set_pixel(x, y + 1, Color("874130"))
	if id in ["tribe","medieval","modern"]: _stamp(im, "tribe" if id != "modern" else "medieval", 50, 7)
	_stamp(im, id, 64, 21 - PLATES[id].size() if id != "space" else 2)
	# Square notches. Leave the underlying paper visible at the corners.
	for x in [0, 95]:
		for y in [0, 27]:
			im.fill_rect(Rect2i(0 if x == 0 else 94, 0 if y == 0 else 26, 2, 2), Color.TRANSPARENT)
	_cache[key] = ImageTexture.create_from_image(im)
	return _cache[key]
