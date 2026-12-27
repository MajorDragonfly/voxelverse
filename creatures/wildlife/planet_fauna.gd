extends RefCounted
## A planet passes a family of skeletal traits to each of its local species.
## All decisions are pure functions of birthplace, not of the order of visits.
const Land = preload("res://creatures/wildlife/wild_land_forms.gd")
const Kind = Land.Kind
enum Ridge { NONE, MANE, FAN, QUILLS, SHIELDS, VANES }

# Related species draw from a restricted part of the food web. The order is
# anatomical, not alphabetical. Successive ranges overlap at their edges.
const STOCK := {
	"grazer": [Kind.STAG, Kind.BISON, Kind.SHIELD, Kind.BOAR, Kind.SAIL, Kind.REEDNECK],
	"predator": [Kind.LYNX, Kind.BEAR, Kind.MARSH, Kind.WOLF],
	"scavenger": [Kind.RAPTOR, Kind.BURROWER, Kind.RUNNER]
}
const SOVEREIGNS := [Kind.CROWN, Kind.REEDNECK, Kind.BISON, Kind.SHIELD]
const HUNTERS := [Kind.CINDER, Kind.BEAR, Kind.RAPTOR, Kind.LYNX, Kind.MARSH]
# Coat, roots, throat, iris, crest. Use fixed value contrasts for readability
# in daylight and shade. The undercoat also picks up the local vegetation.
const LIVERIES := [
	"b56b38 542f35 f9dfa1 6cd5bc f2b75e", "547e73 173445 e5ddac ffc55b e18248",
	"927569 392c44 f6ddb3 ffbc54 b4dbcd", "447792 192e49 fce4ac fda958 98e4cf",
	"a94e36 502538 fbd08c 91f3d9 f1a83c", "87984d 293e34 f1e5ab ffcf67 e4bb62",
	"806596 312840 f9d4c1 ffc46a de9271", "c69259 704045 ffe2a1 7de1de b74836",
	"6b8787 24384f f2eedf e9974d d7ebf1", "8e5146 34283b f4c79e f89c57 eac988",
	"558d85 173f53 ebf3c6 ffd478 ef9450", "ba8c78 4a3041 fceac9 82d8c9 eab65c"
]
const REGIONAL := {
	"arid":"d28a3c", "volcanic":"c85c34", "frozen":"b2d8e6", "airless":"8a74a7",
	"forest":"54996b", "dense_forest":"39826b", "grassland":"999a5d", "savanna":"d7a24f",
	"coast":"62aea8", "desert":"d68a4b", "alpine":"789ca8", "snow":"c1e3e3",
	"rocky_highlands":"927770"
}


static func _stock(role: String, origin: Dictionary, beast: bool, roll: int) -> int:
	var planet: int = origin.world
	if beast:
		var list := SOVEREIGNS if role == "grazer" else HUNTERS
		return list[((planet >> 5) ^ (planet >> 21)) % list.size()]
	var bases: Array = STOCK[role]
	var start := (planet ^ (planet >> (bases.size() + 1))) % bases.size()
	var pool := 3 if role == "grazer" else 2
	var local := roll % pool
	# Ecological preference, not exclusion. A woodland herd can still roam
	# to the coast. Mountain builds favour stocky, low-slung species.
	if role == "grazer" and roll % 7 == 0:
		match origin.biome:
			"coast", "forest", "dense_forest": return Kind.REEDNECK
			"snow", "alpine", "rocky_highlands": return Kind.BISON
	var direction := 1 if planet & (1 << 20) else -1
	return bases[posmod(start + direction*local, bases.size())]


static func apply(d: Dictionary, role: String, code: int) -> void:
	var o: Dictionary = d._wild_origin
	var world: int = o.world
	var beast: bool = d.get("_wild_rank", "") == "beast"
	# A private stream per species. Never advance the campaign or AI RNG.
	var rng := RandomNumberGenerator.new()
	rng.seed = (world << 28) ^ code
	var k := _stock(role, o, beast, rng.randi())
	Land.apply(d, role, code, k)
	var cold: bool = o.climate == "frozen" or o.biome in ["snow", "alpine"]
	var dry: bool = o.climate in ["arid","volcanic"] or o.biome in ["desert","savanna"]
	var brush: bool = o.biome in ["forest","dense_forest"]
	var weight := clampf((float(o.gravity) - 9.81) / 7.0, -1.0, 1.0)
	var lineage := (world >> 9) % 6
	var head := ((world >> 16) + k + rng.randi_range(0, 2)) % 6
	var pairs := 1 if k in [Kind.RUNNER, Kind.RAPTOR] else 2
	if pairs == 2:
		var support := rng.randf() + (0.25 if lineage in [2,4] else 0.0) + weight * 0.17
		if support > 0.96 and k in [Kind.BURROWER, Kind.MARSH, Kind.SAIL, Kind.SHIELD, Kind.CINDER]:
			pairs = 4
		elif support > 0.72: pairs = 3
	var ridge: int = [Ridge.MANE,Ridge.FAN,Ridge.SHIELDS,Ridge.QUILLS,Ridge.VANES,Ridge.NONE][lineage]
	if not beast and rng.randf() < 0.46:
		ridge = [Ridge.NONE, Ridge.MANE, Ridge.QUILLS, Ridge.SHIELDS, Ridge.VANES][rng.randi_range(0,4)]
	if k == Kind.SAIL: ridge = Ridge.FAN
	if k == Kind.BURROWER: ridge = Ridge.SHIELDS
	if beast and ridge == Ridge.NONE: ridge = Ridge.VANES if role == "grazer" else Ridge.QUILLS
	if beast and k in [Kind.BEAR, Kind.LYNX, Kind.RAPTOR]: ridge = Ridge.QUILLS
	if beast and k == Kind.REEDNECK: ridge = Ridge.FAN
	var height := rng.randf_range(0.82,1.14) * (1.54 if beast else 1.0)
	var leg := rng.randf_range(0.83,1.19) - weight * 0.18
	if cold: leg *= 0.93
	if dry and not brush: leg *= 1.09
	if pairs > 2: leg *= 0.86
	var ornament := rng.randf_range(0.83,1.22) * (1.34 if beast else 1.0)
	if brush: ornament *= 0.86
	var build := rng.randf_range(0.91,1.10) + weight * 0.12 + (0.09 if cold else 0.0)
	var stretch := rng.randf_range(0.93,1.12) + maxf(0,pairs-2) * 0.13
	var jaw := rng.randf_range(0.77,1.28)
	if beast and role != "grazer": jaw = maxf(jaw,1.04)
	var lift := rng.randf_range(-0.15,0.27) + (0.13 if brush else 0.0)
	if k in [Kind.MARSH,Kind.BURROWER,Kind.SAIL]: lift *= 0.44
	if beast:
		lift += 0.31 if role == "grazer" else 0.12
		if role != "grazer": build += 0.12
		if k == Kind.REEDNECK: stretch *= 1.14
	d.body.shape *= Vector3(build, 0.5 + build * 0.5, stretch)
	var vertebrae: Array = d.body.spine
	for i in vertebrae.size():
		var v: Dictionary = vertebrae[i]
		if i <= 2:
			v.y_offset += lift * (0.53 if i == 2 else 1.0)
			v.width_scale *= 0.88 + 0.23 * (head % 3) * 0.5
			v.height_scale *= 1.08 if head in [1,3,4] else 0.91
		if i in [3,4]:
			v.height_scale *= build * (1.10 if beast else 1.0)
			v.y_offset += (0.12 if beast else 0.0) + (0.07 if lineage in [1,2] else -0.02)
		if i == 5: v.width_scale *= rng.randf_range(0.89,1.12)
		if beast and k in [Kind.BEAR, Kind.LYNX, Kind.RAPTOR] and i < 3:
			v.width_scale *= 1.20
			v.height_scale *= 1.14
	d["_lineage"] = {"beast": beast, "head": head, "pairs": pairs, "leg": leg, "build": build,
		"jaw": jaw, "ornament": ornament, "tail": (rng.randi_range(0,2) + (world >> 25)) % 5, "cold": cold}
	d["_mantle"] = {"ridge": ridge, "height":height, "count":rng.randi_range(4,9),
		"sweep":rng.randf_range(-0.15,0.54), "mark": (lineage + rng.randi_range(0,3)) % 6,
		"band":rng.randi_range(4,9), "flare":rng.randf_range(0.84,1.14)}
	var idx := ((world >> 12) + (world >> 26) + rng.randi_range(0,2) * 3) % LIVERIES.size()
	_paint(d, o, idx, beast, role)


static func _paint(d: Dictionary, origin: Dictionary, index: int, beast: bool, role: String) -> void:
	var palette := str(LIVERIES[index]).split(" ")
	var hair: Dictionary = d.appearance
	var local := Color(str(REGIONAL.get(origin.biome,"959574")))
	var climate := Color(str(REGIONAL.get(origin.climate, local.to_html(false))))
	var coat := Color(palette[0]).lerp(Color(str(hair.base_color)),0.23).lerp(local,0.16)
	var accent := Color(palette[1])
	var trim := Color(palette[4])
	if origin.climate == "frozen": coat = coat.lerp(climate,0.43)
	elif origin.climate != "earth_temperate": coat = coat.lerp(climate,0.27)
	if beast:
		if role == "grazer":
			coat = coat.lerp(Color(palette[2]),0.59)
			trim = trim.lerp(Color("ffbd51"),0.54)
		else:
			coat = coat.lerp(accent,0.77)
			trim = trim.lerp(Color("f77737"),0.67)
			accent = accent.darkened(0.40)
			hair.eye_color = "ffb848"
	hair.base_color = coat.to_html(false)
	hair.accent_color = accent.to_html(false)
	hair.belly_color = palette[2]
	if not beast or role == "grazer": hair.eye_color = palette[3]
	hair.horn_color = trim.to_html(false)


# Broad, mirrored markings follow the same spine as the jaw and limb anchors.
static func pigment(k: int, mark: int, count: int, t: float, y: float, side: float,
		coat: Color, dark: Color, light: Color) -> Color:
	if t < 0.26 or mark == 0:
		return Land.pigment(k,t,y,side,coat,dark,light)
	var h := y - 0.12 * sin(TAU * t * 1.5)
	if h < -0.47: return light
	if h < -0.36: return coat.lerp(light,0.43)
	match mark:
		1: # Broken chevrons
			var distance := absf(fposmod(t*count + 0.51*absf(h-0.18),1.0)-0.5)
			if distance < 0.12 + h * 0.15: return dark
			if distance < 0.19 and h < 0.24: return light
		2: # Frosted mantle and dark lateral border
			if h > 0.56: return light
			if h > 0.33: return dark
			if h > 0.14: return coat.lerp(dark,0.25)
		3: # Chain of ocelli
			var cell := Vector2(fposmod(t*count,1.0)-0.5, (h-0.24)*1.1)
			var r := cell.length_squared()
			if r < 0.019: return light
			if r < 0.086 or h > 0.80: return dark
		4: # Tapered bands
			if h < -0.18: return light
			if fposmod(t*count - h*0.42,1.0) < 0.08 + h*0.40: return dark
			if h > 0.73: return coat.lerp(dark,0.55)
		5: # Long lateral ribbons
			if absf(h-0.08) < 0.07 or absf(h-0.48) < 0.052: return light
			if h > 0.11 and h < 0.50: return dark
	return coat


# Grow display structures from occupied columns on the same cubic grid.
# A separate prop here would shear away from the animal as it walked.
static func relief(input: Dictionary, sections: Dictionary, cells: Dictionary, shell: Array[Vector3i], step: float) -> void:
	var m: Dictionary = input.mantle
	var ridge: int = m.ridge
	var kind: int = input.coat_variant
	if kind == Kind.SHIELD or ridge == Ridge.SHIELDS:
		Land.relief(input,sections,cells,shell,step,Kind.SHIELD if kind == Kind.SHIELD else Kind.BURROWER)
	if ridge in [Ridge.NONE,Ridge.SHIELDS]: return
	var unit: float = step / input.scale
	var shade: Color = input.palette[1]
	var trim: Color = input.wild_trim
	var crest: Color = input.palette[0].lerp(trim,0.42)
	var first := 0.18 if ridge == Ridge.MANE else (0.32 if kind == Kind.SHIELD else 0.28)
	var last := 0.64 if ridge == Ridge.MANE else 0.935
	for z: int in sections:
		var s: Dictionary = sections[z]
		var phase := inverse_lerp(first,last,s.t)
		if phase <= 0.0 or phase >= 1.0: continue
		var r: Vector2 = s.radius / input.scale
		var top: float = s.center_y / input.scale + r.y
		var arc := sin(phase*PI)
		var height: float = m.height * (0.08 + arc * 0.32)
		var half_width := 0.07
		match ridge:
			Ridge.FAN: height *= 1.80 if kind == Kind.SAIL else 1.34
			Ridge.VANES: height *= 1.23
			Ridge.MANE:
				height *= 0.75
				half_width = minf(r.x*0.64,0.16)
			Ridge.QUILLS: height *= 1.38 - 0.85*phase
		for yi in range(floori((top - half_width*0.63)/unit)-1,ceili((top+height)/unit)):
			var f := clampf(((yi+0.5)*unit-top)/height,0.0,1.0)
			var dist := absf(fposmod(phase*m.count - f*m.sweep,1.0)-0.5)*2.0
			if f > 0.08 and dist > 1.0 - pow(f,1.65)*0.90: continue
			var n := maxi(1,roundi(half_width*(1.0-0.66*f)/unit))
			var offset := 0
			if ridge == Ridge.VANES: offset = roundi(f*height*0.48/unit)
			var hue := shade.lerp(crest,0.66*f)
			if f > 0.74: hue = trim
			elif f > 0.56 and ridge != Ridge.MANE: hue = crest
			for xi in range(offset,offset+n): Land._pair(cells,shell,xi,yi,z,hue)
