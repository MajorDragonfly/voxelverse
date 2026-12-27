extends RefCounted
## Render-only profiles of wild land species. The first six bits of the
## species seed already participate in diet and migration. Fold in the high
## bits so that, for instance, predators are not all the same quadruped.
enum Kind { STAG = 10, BISON, BOAR, REEDNECK, SHIELD, SAIL, BEAR, LYNX, MARSH, WOLF,
	RUNNER, RAPTOR, CROWN, CINDER, BURROWER }
const KINDS := {
	"grazer": [Kind.STAG, Kind.BISON, Kind.BOAR, Kind.REEDNECK, Kind.SHIELD, Kind.SAIL],
	"predator": [Kind.BEAR, Kind.LYNX, Kind.MARSH, Kind.WOLF],
	"scavenger": [Kind.RUNNER, Kind.RAPTOR, Kind.BURROWER],
}
# Nose, skull, nape, shoulder, ribs, rump and dock. Independent profiles of
# girth, depth and height keep the feet below the weight-bearing part.
const KNOTS := [0.0, 0.099, 0.242, 0.413, 0.618, 0.814, 1.0]
const FORMS := {
	Kind.STAG: [2.67, [0.46,0.66,0.42,0.82,0.76,0.94,0.35], [0.38,0.60,0.57,0.95,0.78,0.93,0.40], [0.78,0.91,0.65,0.12,0.06,0.08,0.02]],
	Kind.BISON: [2.87, [0.66,1.08,1.28,1.44,1.13,1.07,0.43], [0.57,1.00,1.30,1.56,1.12,1.03,0.55], [0.01,0.12,0.17,0.19,0.03,0.01,-0.05]],
	Kind.BOAR: [2.32, [0.60,0.91,1.02,1.20,1.15,1.16,0.50], [0.50,0.79,1.00,1.17,1.02,1.06,0.48], [-0.12,0.04,0.12,0.08,0.03,0.02,0.04]],
	Kind.REEDNECK: [3.47, [0.45,0.54,0.37,0.86,1.12,1.18,0.46], [0.37,0.50,0.71,1.34,1.17,1.04,0.44], [1.50,1.58,1.04,0.24,0.03,0.02,0.12]],
	Kind.SHIELD: [2.70, [0.59,1.00,0.87,1.27,1.40,1.31,0.55], [0.50,0.93,0.78,1.06,1.15,1.04,0.46], [0.03,0.16,0.12,0.04,0.07,0.0,0.05]],
	Kind.SAIL: [3.14, [0.42,0.56,0.60,0.97,1.33,1.14,0.47], [0.34,0.49,0.57,0.85,1.28,1.09,0.49], [-0.12,-0.03,-0.06,0.0,0.21,0.14,0.08]],
	Kind.BEAR: [2.48, [0.86,1.11,1.06,1.32,1.24,1.47,0.69], [0.68,0.94,0.90,1.38,1.17,1.28,0.61], [0.10,0.22,0.15,0.15,0.03,0.08,0.02]],
	Kind.LYNX: [2.38, [0.55,0.87,0.60,0.89,0.70,1.02,0.38], [0.52,0.73,0.64,0.94,0.68,0.91,0.38], [0.31,0.42,0.27,0.02,0.08,0.10,0.11]],
	Kind.MARSH: [3.21, [0.79,0.94,0.74,1.05,1.12,1.06,0.64], [0.42,0.61,0.54,0.72,0.77,0.70,0.35], [-0.01,0.05,0.00,0.00,0.01,0.02,0.03]],
	Kind.WOLF: [2.94, [0.54,0.82,0.67,0.92,0.70,0.94,0.32], [0.45,0.72,0.80,1.09,0.74,0.97,0.40], [0.25,0.38,0.26,0.11,0.11,0.06,0.08]],
	Kind.RUNNER: [2.01, [0.46,0.62,0.38,0.76,1.00,0.76,0.22], [0.43,0.57,0.49,0.84,0.91,0.71,0.29], [0.70,0.77,0.44,0.15,0.02,0.04,0.30]],
	Kind.RAPTOR: [2.83, [0.54,0.75,0.41,0.67,0.91,0.76,0.38], [0.39,0.67,0.48,0.79,0.90,0.71,0.37], [0.59,0.67,0.51,0.13,0.02,0.13,0.17]],
	Kind.BURROWER: [2.28, [0.42,0.65,0.74,1.31,1.44,1.24,0.46], [0.35,0.52,0.71,1.13,1.35,1.12,0.45], [-0.16,-0.05,0.03,0.11,0.17,0.08,-0.03]],
	Kind.CROWN: [3.38, [0.53,0.79,0.54,1.12,1.04,1.25,0.45], [0.48,0.67,0.85,1.42,1.12,1.23,0.51], [1.04,1.19,0.86,0.23,0.01,0.09,0.08]],
	Kind.CINDER: [3.28, [0.96,1.21,0.95,1.46,1.06,1.25,0.66], [0.72,0.97,1.03,1.45,0.94,1.13,0.54], [0.01,0.18,0.19,0.25,0.08,0.09,0.12]],
}
# Main coat, dark markings, underside, iris, horns. The second coat is
# independent of the body plan and the population's rank lottery.
const COLORS := {
	Kind.STAG: ["b37042 472e29 ffe7b9 35241d d3ac72","98724e 463129 fce3bb 432c1d edd2a2"],
	Kind.BISON: ["82523b 34282b c69565 ffbd62 e7d4a9","644841 2d242b c2986c d79b4d c9b997"],
	Kind.BOAR: ["8b7056 483439 e3bc92 281919 ffe4b0","795243 392627 dcb084 411f15 f0d79e"],
	Kind.REEDNECK: ["82a27c 305c55 f4dfa3 cf9939 d6a350","a3a06b 535437 f9db9a a57032 e0ba72"],
	Kind.SHIELD: ["bc7645 643d36 f3cb84 ffbd59 ffe2b0","74917c 32494a f4dba3 f3a742 f5d298"],
	Kind.SAIL: ["668363 294c42 e4d497 ecb54b c96c3a","648588 284755 edcf92 efb235 d38735"],
	Kind.BEAR: ["80543c 392a24 e1bf91 271711 fbe1b9","584338 271f20 d7ad78 43290e e6c59c"],
	Kind.LYNX: ["c78b4b 5f392d f6dba9 f0ae3f f8dfac","a49982 4d4240 f0e5c7 dcae44 f6ddb3"],
	Kind.MARSH: ["556e54 243933 c2bd82 eec047 e5d8a0","526f75 203845 dbcb92 ffad42 e4d5ad"],
	Kind.WOLF: ["77808a 343743 ece1c7 eeb94f e5d3b8","b86137 492c27 fbd39b eeba40 dcb888"],
	Kind.RUNNER: ["4f7e82 213548 ddd9b5 39231d de713c","b5543b 452933 f1d391 4b2618 e9af5d"],
	Kind.RAPTOR: ["b5623b 512e2c eac792 fabc48 e3ac58","438377 1c4141 dcca87 ff9b34 e8bc59"],
	Kind.BURROWER: ["aa8051 4c3830 e7ca96 f9bd42 edd9b6","7a7b71 373537 c5b5a2 f3a343 eed5a0"],
	Kind.CROWN: ["ded3ac 276161 fff3cf 1f7568 e7ac43"],
	Kind.CINDER: ["463e47 241e2a a25337 ff8f19 efc189"],
}


static func select_kind(role: String, seed_value: int) -> int:
	var options: Array = KINDS[role]
	return options[posmod(seed_value ^ (seed_value >> 7) ^ (seed_value >> 14), options.size())]


static func apply(design: Dictionary, role: String, seed_value: int, override_kind := -1) -> void:
	var kind := select_kind(role, seed_value) if override_kind < 0 else override_kind
	var rank: String = design.get("_wild_rank", "")
	if override_kind < 0 and rank == "beast": kind = Kind.CROWN if role == "grazer" else Kind.CINDER
	var coat: PackedStringArray = COLORS[kind][((seed_value >> 18) ^ (seed_value >> 8)) % COLORS[kind].size()].split(" ")
	var bulk := 0.94 + 0.025 * ((seed_value >> 15) & 7)
	var form: Array = FORMS[kind]
	design.body.shape = Vector3(bulk, lerpf(1.0, bulk, 0.55), form[0] * (0.96 + 0.02 * ((seed_value >> 9) % 5)))
	design.body.spine_length_scale = 1.0
	design.body.spine = []
	for i in KNOTS.size():
		var depth: float = form[2][i]
		if rank == "alpha" and i in [2,3]: depth *= 1.14
		design.body.spine.append({"t":KNOTS[i], "width_scale":form[1][i], "height_scale":depth, "y_offset":form[3][i]})
	design.paint = {"part_id":"paint_plain", "intensity":1.0}
	design.appearance = {"base_color":coat[0], "accent_color":coat[1], "belly_color":coat[2],
		"eye_color":coat[3], "horn_color":coat[4], "skin_type":"fur" if kind in [Kind.STAG,Kind.BISON,Kind.BOAR,Kind.BEAR,Kind.LYNX,Kind.WOLF,Kind.CROWN] else "smooth",
		"skin_strength":0.31, "skin_scale":0.82}
	design["_wild_coat"] = role
	design["_wild_variant"] = kind


static func pigment(kind: int, t: float, y: float, x: float, body: Color, dark: Color, light: Color) -> Color:
	var ridge := y - 0.07 * sin(t * TAU * 3.0)
	if t < 0.22:
		if kind == Kind.CINDER:
			if x > 0.55 and absf(y - 0.09 - t * 1.7) < 0.15: return light
			return dark if y < -0.5 else body
		if kind == Kind.CROWN:
			if absf(x - (0.12 + t*2.7)) < 0.13: return dark
			return light
		if kind in [Kind.BEAR, Kind.BISON, Kind.BOAR]:
			if t < 0.034 and y < 0.13: return light
			if kind == Kind.BISON and y < 0.33: return dark
			return body.lerp(dark, 0.24) if y < -0.19 else body
		if y < -0.29: return light
		if x > 0.53 and t < 0.18 and absf(y - 0.14 - t*0.99) < 0.15: return dark
		return body
	if kind == Kind.BEAR:
		if t < 0.30 and y < -0.54 and y > -0.73: return light
		return body.lerp(dark, 0.32) if y < -0.48 else body
	if kind == Kind.BISON:
		if t < 0.49 + y*0.12: return dark.lerp(body, 0.26 if y > 0.48 else 0.0)
		return body.lerp(dark, 0.36) if y < -0.20 else body
	if kind == Kind.CINDER:
		var slash := fposmod((t - 0.082 * y) * 8.0, 1.0)
		if y > 0.04 and slash < y * 0.40: return light
		return dark if y > 0.42 or y < -0.51 else body
	if y < -0.45 + sin(TAU*t)*0.07: return light
	match kind:
		Kind.LYNX, Kind.STAG:
			var spot := Vector2(fposmod(t*10.0 + floorf(y*3.4)*0.5, 1.0)-0.50, fposmod(y*3.4,1.0)-0.50)
			if y > -0.02 and y < 0.79 and t > 0.4 and spot.length_squared() < 0.064: return dark if kind == Kind.LYNX else light
		Kind.BOAR, Kind.MARSH, Kind.BURROWER:
			if ridge > 0.55: return dark.lerp(body,0.44)
			if absf(ridge-0.18) < 0.078: return light.lerp(body,0.35)
		Kind.REEDNECK, Kind.RAPTOR, Kind.SAIL:
			if y > 0.7 or (y > -0.2 and fposmod(t*8.0+y*0.41,1.0)<0.12+0.29*y): return dark
		Kind.CROWN:
			if y > 0.66 or (t < 0.50 and y > 0.10 - 1.7*(0.43-t)): return dark
			if absf(ridge - 0.33) < 0.07: return light
		Kind.RUNNER:
			if t < 0.34: return light
			if y > 0.10: return dark
		Kind.SHIELD, Kind.WOLF:
			if ridge > 0.51 - t*0.36: return dark.lerp(body,0.26)
			if kind == Kind.SHIELD and absf(ridge - 0.46 + t*0.36) < 0.07: return light
	return body


# Extend the actual occupied rows. The ridge follows the animated spine
# and shares its voxel grid, material, cache and hidden-face culling.
static func relief(input: Dictionary, sections: Dictionary, cells: Dictionary, shell: Array[Vector3i], step: float, override_kind := -1) -> void:
	var mantle: Dictionary = input.get("mantle", {})
	var kind: int = input.coat_variant if override_kind < 0 else override_kind
	if kind not in [Kind.SAIL, Kind.CINDER, Kind.SHIELD, Kind.BURROWER, Kind.MARSH, Kind.CROWN, Kind.BISON]: return
	var scale: float = input.scale
	var coat: Color = input.palette[0]
	var shade: Color = input.palette[1]
	var trim: Color = input.wild_trim
	var flare := float(mantle.get("flare",1.0))
	var bands := float(mantle.get("count",10))
	var relief_height := float(mantle.get("height",1.0))
	for z: int in sections:
		var s: Dictionary = sections[z]
		var t: float = s.t
		var r: Vector2 = s.radius / scale
		var unit := step / scale
		var cy: float = s.center_y / scale
		if kind == Kind.SHIELD:
			# A flared neck shield. A fine ochre margin follows the outer
			# edge and a row of dark eye-spots breaks up its large surface.
			if t < 0.13 or t > 0.34: continue
			for yi in range(floori((cy-0.18)/unit), ceili((cy+1.00)/unit)):
				var y := (yi+0.5)*unit - cy
				var offset := (t-0.183-0.101*y)/0.042
				if absf(offset) > 1.0: continue
				for xi in range(ceili(0.82/unit)):
					var x := (xi+0.5)*unit
					var ring := Vector2(x/0.75,(y-0.27)/0.65) / flare
					var angle := atan2(ring.x,ring.y)
					var d := ring.length()+offset*offset*0.095-0.045*cos(9.0*angle)
					if d > 1.0: continue
					var hue := coat.lerp(shade,0.22)
					if d > 0.90: hue = trim
					elif d > 0.78: hue = shade
					elif Vector2(x-0.37,y-0.49).length() < 0.10: hue = input.belly_color
					_pair(cells,shell,xi,yi,z,hue)
			continue
		if kind == Kind.BURROWER or kind == Kind.MARSH:
			if t < 0.25 or t > 0.93: continue
			# Raised transverse bands, tapered into the flanks.
			var arc := fposmod((t-0.25)*bands,1.0)
			var depth := (0.12 if kind == Kind.BURROWER else 0.064) * sin(PI*arc) * relief_height
			for xi in range(ceili(r.x / unit)):
				var x := (xi+0.5)*unit
				var u := x/r.x
				if u >= 1.0: continue
				var base := cy+r.y*sqrt(1.0-u*u)
				var rise := depth*(1.0-0.44*u)
				if kind == Kind.MARSH: rise *= 0.5+absf(cos(8.0*u))
				var col := shade.lerp(coat,0.20+0.42*arc)
				for yi in range(floori(base/unit)-1,roundi((base+rise)/unit)):
					_pair(cells,shell,xi,yi,z,col)
			continue
		var start := 0.29 if kind != Kind.BISON else 0.16
		var end := 0.98 if kind != Kind.BISON else 0.57
		if t <= start or t >= end: continue
		var phase := (t-start)/(end-start)
		var count := 7 if kind == Kind.SAIL else 10
		var width := 0.097 if kind == Kind.SAIL else 0.076
		var size := sin(phase*PI)
		var h := 0.18 + size*0.61
		var color := trim
		match kind:
			Kind.CINDER:
				h = 0.13 + (1.0-phase)*0.68
				color = Color("ac4324")
			Kind.CROWN:
				h = 0.10 + (1.0-phase)*0.45
				color = shade
			Kind.BISON:
				h = size*0.15
				color = shade
		var top := cy+r.y
		for yi in range(floori(top/unit)-2, ceili((top+h)/unit)):
			var f := clampf(((yi+0.5)*unit-top)/h,0.0,1.0)
			var blade := absf(fposmod(phase*count - f*(0.66 if kind == Kind.CINDER else 0.24),1.0)-0.50)*2.0
			if blade > 1.0 - pow(f,1.65)*0.89 and f>0.08: continue
			var w := maxi(1,roundi(width*(1.0-0.64*f)/unit))
			var band := color.lerp(shade,0.72-0.55*f)
			if f > 0.72: band = color
			if f > 0.91 and kind in [Kind.CROWN,Kind.CINDER]: band = trim
			for xi in w: _pair(cells,shell,xi,yi,z,band)


static func _pair(cells: Dictionary, shell: Array[Vector3i], x: int, y: int, z: int, color: Color) -> void:
	for cell: Vector3i in [Vector3i(x,y,z), Vector3i(-1-x,y,z)]:
		if cells.has(cell): continue
		cells[cell] = color
		shell.append(cell)
