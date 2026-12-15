extends RefCounted
## Compact, two-tone silhouettes for the in-world overlay. Each texture has a
## single screen-independent source, shared by supplies, orders and map tags.
const Symbols := preload("res://ui/design/game_symbols.gd")
const GLYPHS := {
	"outpost": ["c8753e","7c4837","f5b054","fff1b2",
		["     wwhhh  ","     hooos  ","     h      ","   hhwwo    ","  hwooooh   "," hwooossoh  ","hwhhhhhhhoh "," soowwwhos  "," soowsshos  "," soowsshos  "," ssshhhhss  "]],
	"shipment": ["cf7341","803e2c","ffbf60","fff1c1",
		["    hhh     ","  hhwwwhh   ","hhwoowwoohh ","ohhhwoohhhs ","oosswhhwoos ","oohhooowhos ","ooshhwoohos ","oossoowhhos "," soohhooss  ","  ssooss    ","    ss      "]],
	"health": ["ff6556","ae314c","ffaca0","fff0d6",
		["  ooo  ooo  "," ohhh oohho ","ohwwhooohhoo","ohwhoooooooo","ohooooooooos","ooooooooooss"," ooooooooss ","  ooooooss  ","   ooooss   ","    ooss    ","     ss     "]],
	"water": ["45c6f4","3587d0","88eeff","efffff",
		["     hh     ","     ho     ","    hhoo    ","   hhhooo   ","   hhoooo   ","  hwhooooo  ","  hwooooos  ","  hwooooos  ","  hhwoooss  ","   ooooss   ","    ssss    "]],
	"food": ["64b45a","3a7850","b6e76b","f2ffac",
		["         hhh"," hh     hwhh"," hwhh  hwhho"," hhhho hhooo","  ooho hoos ","   oos oss  ","      o     ","   hhhho    ","  hhhhoo    ","  hooos     ","  oss o     ","      s     "]],
	"wood": ["ce7643","8d4835","f2b15d","ffe4a3",
		["       hhh  ","     hhhhho ","   hhhhohoos","  hhooooosss"," ooosssoooos"," hhhhoooosss","hwwwhoossss ","hwsswhoss   ","hwshwhs     ","hwowwh      "," hhhh       "]],
	"metal": ["b4d2e3","48567a","85a5bc","fff7ce",
		["            ","    wwwwwwo ","   whhhhhow ","  whhhhhoow "," wwwwwwosss "," ooooohsss  "," hhhhhssss  ","    wwwwwwo ","   wohhooos ","  wwwwwsss  ","  oooohss   ","  hhhhhs    "]],
	"stone": ["9bb1c4","5f7696","c4d6e4","f3fbff",
		["     hhh    ","   hwwwho   ","  hhhhhooo  "," ohhhhoooos "," oohhooooos ","oosooooossss","ooosssssssss","ooossssssss "," oossssss   ","  ossss     "]],
	"creature": ["e36939","933846","ffbc59","fff2bd",
		["h          h","hh        hh","hshhhhhhhhsh","hssoooooossh","hooooooooosh","hoowooowooos","ho  oo  ooos","ho  oo  ooos"," whooooohww ","  www  www  ","   wwwwww   ","     ss     "]],
	"journal": ["d98139","a74e34","ffbf59","fff3c9",
		["  hhhhhhhhh "," hoooooooos ","whosoooooos "," hosowwwoos ","whosoooooos "," hosowwooos ","whosoooooos "," hosoooooos "," hsssssssss "," hwwwwwwwws ","  ssssoosss ","      oo    "]],
	"map": ["74cea7","418991","ffcd78","ffedb9",
		["    h    ww ","  hwwhh wwh "," hwooowwhhh "," hwooowhooh "," hwooowhooh "," hwhwowoooh "," hwoowwowoh "," hwoooowwoh "," hwwwoooooo "," whhhwwoww  ","     hhh    "]],
	"tribe": ["e89844","ba5739","ffcd7d","fff1c0",
		["    w  w    ","     ww     ","    whhw    ","    hhhw    ","   hooooh   ","   ohhhho   ","  hooooooh  ","  ooosssoo  "," hooos ssoh "," ooos   soo ","hwwhh   hwwh"]],
	"all_parts": ["57acdf","37558c","98defd","fbf9ec",
		["           "," wwww  wwww"," whho  whho"," ohoo  ohoo"," osss  osss","           ","           "," wwww  wwww"," whho  whho"," ohoo  ohoo"," osss  osss"]],
	"mouth": ["dd6149","93344e","ff9670","fff0cd",
		["           ","    hhhhhh  ","  hhooooooh "," hoooooooooo"," hwwswwswwos","  w  ww  ws ","        ss  ","  w  ww ss  "," hwwswwso   "," hoooooss   ","  sssss     "]],
	"head": ["4abe94","196477","8cf0c0","f2ffc4",
		["      hhh   ","    hhwwhh  ","   hhooooos ","   hoo  oos ","  hwoo  oos "," hhooooooos ","hoosooooss  ","hooooooos   "," ssssshoo   ","      hooos ","      sssss "]],
	"eyes": ["57acdf","37558c","98defd","fbf9ec",
		["            ","            ","   hhhhhh   ","  hwwwwwwh  "," hwwhooswwh ","owwho woswwo","owwho  oswwo"," owwsooswwo ","  oowwwwoo  ","    ssss    "]],
	"legs": ["4abe94","196477","8cf0c0","f2ffc4",
		["   hh  hh   ","  hwho hho  ","  hooo hoo  ","  oos  hos  ","  hoo   os  ","   ho   os  ","   os   hos ","  ho   hho  ","  os   os   "," hho   hoo  "," ooos  ooss "]],
	"arms": ["dd6149","93344e","ff9670","fff0cd",
		["       hh   ","      hwho  ","     hhoos  ","     hoos   ","     hoos   ","  hhhoos    "," hhwooss    "," hoosss     "," hos        "," hoos       ","  oss       "]],
	"feet": ["e69736","98462b","ffcc68","fff5c8",
		["     hh     ","    hwho    ","    hhoo    ","     hoo    ","     oos    ","     oos    ","    hhhos   ","  hhwhooss  "," hooooooos  ","wwowwowwos  ","wsswsswss   "]],
	"hands": ["d7a975","915345","f5d399","fff6dc",
		["     w      ","  w  h w    ","  h  h h w  ","  ho h h h  ","  ho h h h  ","  hohhohos  ","w hhohooos  ","hohoooooos  "," oooooooss  ","  oooooss   ","   sooss    "]],
	"tail": ["4abe94","196477","8cf0c0","f2ffc4",
		["h           ","hho         "," hho      h "," hwoo     h ","  hhoo    ho","   hoos   ho","   hwoos hos","    hhhoooss","     ooooos ","      ssss  "]],
	"horns": ["d7a975","915345","f5d399","fff6dc",
		["w          w","wh        hw"," wh      hw "," whh    hhw "," hhoo  oohh "," hhoossoohh ","  hooosooo  ","   oossoo   ","    ssss    "]],
	"plates": ["a17adc","535591","d6b8ff","fff3ff",
		["     hh     ","  hhhwwoh   "," hhooooshhh "," hoossshhwoh"," soshhhoooso","  ohhhoooss ","  shoossshho","   sshhhooos","    hoooooos","     osssso ","       ss   "]],
	"spikes": ["d7a975","915345","f5d399","fff6dc",
		["     w      ","     wh     ","    hwho  w "," w  hwho ww "," wh hhoo hw "," hh hhoo ho "," hhohooohho "," ooooosooos ","  sssoosss  ","    sss     "]],
	"decor": ["a17adc","535591","d6b8ff","fff3ff",
		["      hh    ","     hwhh   ","     hhho   ","  hh hoo hh "," hwhooshhwhh"," ohoooshhhho","  sssoossss ","    hooh    ","   hoosoh   ","  hos  soh  ","  ss    ss  "]],
	"fins": ["57acdf","37558c","98defd","fbf9ec",
		["         ww ","       hhwh ","     hwhhho ","    hhohho  ","   hhoohho  ","  hhoohhos  "," hhoohhoos  "," hoohhoooo  ","hoohoooosss ","sssssssss   "]],
	"ears": ["dd6149","93344e","ff9670","fff0cd",
		["     hhhh   ","   hhwwhhh  ","  hhhooooho ","  hhoosssoo ","  hoos  soo ","  hhos hos  ","   hoohos   ","   hhoos    ","    hoos    ","    hhos    ","     ss     "]],
	"wings": ["57acdf","37558c","98defd","fbf9ec",
		["          ww","        hwwh","     hhwwhho","   hhwwhhoos","  hhwhhooww "," hwhhoohhho "," hhoooosss  "," hooshhhho  "," hoooosss   ","  osss      "]],
	"speed": ["4abe94","196477","8cf0c0","f2ffc4",
		["      hwwww ","     hwwwh  ","    hwwhh   ","   hwwho    ","  hwwhhhhhh "," hhhhhhooh  ","     hooh   ","    hooh    ","   hoos     ","  hos       ","  s         "]],
	"attack": ["dd6149","93344e","ff9670","fff0cd",
		["    w  w  w ","   hh hh hh ","  hw hw hwh ","  hh hh hho "," hwh hwhoo  "," ho hho ho  "," ho ho oo   ","oo oo oo    ","os os os    ","s  s  s     "]],
	"defense": ["57acdf","37558c","98defd","fbf9ec",
		["     ww     ","   hhwwhh   "," hhwwwwwwhh "," hwsshhsswh "," hwsohhsoho "," hwsohhsoho "," ohsohhsoho ","  ohshhoho  ","   ohhhoo   ","    ohos    ","     ss     "]],
	"complexity": ["e69736","98462b","ffcc68","fff5c8",
		["     ww     ","    wwhh    ","   wwhhho   ","  wwhhhhoo  "," wwhhwhoooo ","whhhwwwwhoos"," hoohwhooss ","  hoohooss  ","   hohoss   ","    hoss    ","     ss     "]],
	"ore": ["8393a8","425372","c9d2dc","e5ffff",
		["       ww   ","      whho  ","  hhh hhoo  "," hwwhohhso  "," hhooshhoss ","hhoosssosss ","oooosswhhoo ","sssshwhhoos ","  hhoohosss "," oooossss   ","  sss       "]],
	"flint": ["a17adc","535591","d6b8ff","fff3ff",
		["       hh   ","      hwho  ","     hwhos  ","    hwhhos  ","   hwhhoos  ","  hwhhhoos  "," hwhooooos  "," hoooosss   ","  oosss     ","   ss       "]],
	"fiber": ["4abe94","196477","8cf0c0","f2ffc4",
		["          hh","  hh     hwh","  whh   hho ","  hho  hoo  ","   ho hos   ","    ooh     ","  hhho   wh "," hhoohhhhho "," hoosoosss  "," hos sso    ","  sss       "]],
	"eggs": ["d7a975","915345","f5d399","fff6dc",
		["   hh       ","  hwwh      ","  hwwho hh  "," hwhhhohwwh "," hwhooohwwho"," hhooohwhhho"," ooooshwhooo","  oosshhooos","   sss oooss","       ssss "]],
	"milk": ["57acdf","37558c","98defd","fbf9ec",
		["    hhhh    ","    oooo    ","    wwww    ","   wwhhhh   ","  wwwhhhho  ","  wwwwwwho  ","  wwwwwwho  ","  whwwwwho  ","  whwwwwho  ","  whhhhhho  ","   oooooo   "]],
}
static var _cache: Dictionary = {}

static func icon(key: String, pixels: int, fallback: Color = Color.WHITE) -> Texture2D:
	if not GLYPHS.has(key): return Symbols.texture(key, fallback, pixels)
	var id := key + str(pixels)
	if _cache.has(id): return _cache[id]
	var definition: Array = GLYPHS[key]
	var colors := {"o": Color(definition[0]), "s": Color(definition[1]), "h": Color(definition[2]), "w": Color(definition[3])}
	var lines: Array = definition[4]
	var image := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for y in lines.size():
		var line: String = lines[y]
		for x in line.length():
			if line[x] != " ": image.set_pixel(x, y, colors[line[x]])
	image.resize(pixels, pixels, Image.INTERPOLATE_NEAREST)
	var texture := ImageTexture.create_from_image(image)
	_cache[id] = texture
	return texture

static func view(key: String, extent: int, fallback: Color) -> TextureRect:
	if not GLYPHS.has(key): return Symbols.view(key, extent, fallback)
	var sprite := TextureRect.new()
	sprite.custom_minimum_size = Vector2.ONE * extent
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.texture = icon(key, extent)
	return sprite
