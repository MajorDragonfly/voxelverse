extends RefCounted
## Compact, two-tone silhouettes for the in-world overlay. Each texture has a
## single screen-independent source, shared by supplies, orders and map tags.
const Symbols := preload("res://ui/design/game_symbols.gd")
const GLYPHS := {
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
