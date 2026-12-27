extends RefCounted
## Render-only anatomy for the original seeded V7 fauna. Never put this model
## in a save, scan or stats calculation. The archive owns the original design.
const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")

const Land = preload("res://creatures/wildlife/wild_land_forms.gd")
const Kind = Land.Kind
const Planet = preload("res://creatures/wildlife/planet_fauna.gd")

# From nose to tail: muzzle bridge, skull, neck, rib cage, tuck, pelvis, dock.
# Each knot stores width, depth and elevation in unscaled local units.
const KNOTS := [0.0, 0.115, 0.26, 0.415, 0.625, 0.815, 1.0]
const FORMS := {
	"forager": [2.16, [
		Vector3(0.52, 0.48, 0.16), Vector3(0.89, 0.76, 0.32), Vector3(0.58, 0.60, 0.19),
		Vector3(0.91, 0.93, 0.01), Vector3(1.03, 0.97, 0.04), Vector3(1.21, 1.10, 0.12), Vector3(0.37, 0.48, 0.08)]],
	"climber": [1.94, [
		Vector3(0.60, 0.50, 0.71), Vector3(0.94, 0.77, 0.83), Vector3(0.62, 0.69, 0.56),
		Vector3(0.93, 1.00, 0.28), Vector3(0.86, 0.92, 0.03), Vector3(1.01, 0.92, -0.01), Vector3(0.37, 0.45, 0.05)]],
	"swimmer": [2.94, [
		Vector3(0.51, 0.36, 0.02), Vector3(0.91, 0.69, 0.07), Vector3(1.10, 0.87, 0.06),
		Vector3(1.17, 0.96, 0.03), Vector3(0.87, 0.72, -0.01), Vector3(0.53, 0.45, -0.04), Vector3(0.29, 0.26, 0.02)]],
}

# Midtone, roots, throat, iris, keratin. Readable under both warm and cool skies.
const COATS := {
	"forager": ["bc8244 562c36 ffe5b4 80e2bc d5ad70", "548874 183a40 fee6ad ffcb58 f6c275", "bd6246 512d41 ffda99 b9e989 dfc8a9"],
	"climber": ["b55b40 422539 fbd69a 96ece1 e3c796", "588285 292840 d2e6c6 f5bc36 d2a477", "9c783e 382e34 ffd893 97ecd5 e8d89c"],
	"swimmer": ["387e8e 153553 bfe3ca ffc066 f1cc87", "4975a3 22244b c4e7de f0c95e e39266", "348882 143745 deefbf f9c64b f1b980"],
}


static func model(source: Dictionary, include_parts := true) -> Dictionary:
	var species: Dictionary = source.get("species", {}) if source.get("species") is Dictionary else {}
	if source.has("_wild_coat") or not (species.get("species_seed") is int or species.get("species_seed") is float):
		return source
	var role := str(species.get("ecological_role", ""))
	var code := int(species.species_seed)
	if (not FORMS.has(role) and not Land.KINDS.has(role)) or not source.get("assembly") is Dictionary or source.assembly.get("revision", 0) != 0:
		return source
	if source.get("design_id") != Ids.scoped("design", "legacy-design-v1", "species-v7:%d:%s" % [code, role]):
		return source
	if species.get("domestication") is Dictionary:
		return _domestic(source, species, include_parts)
	if not source.get("appearance", {}) is Dictionary: return source
	var appearance: Dictionary = source.get("appearance", {})
	for key in ["base_color", "accent_color", "belly_color", "eye_color", "horn_color"]:
		if appearance.has(key): return source
	if appearance.get("skin_type", "smooth") != "smooth": return source
	if Land.KINDS.has(role):
		var animal := source.duplicate()
		animal.body = source.body.duplicate()
		if source.has("_wild_origin"): Planet.apply(animal, role, code)
		else: Land.apply(animal, role, code)
		if include_parts:
			animal.parts = []
			_land_features(animal, animal._wild_variant)
			if animal.has("_lineage"): _planet_parts(animal, animal._wild_variant)
		return animal
	var variant := posmod(code ^ (code >> 13), 3)
	var color_index := posmod(floori(code / 7.0), 3)
	var palette: PackedStringArray = COATS[role][color_index].split(" ")
	var result := source.duplicate()
	result.body = source.body.duplicate()
	result.body.spine = []
	result.body.spine_length_scale = 1.0
	# Bulk and skull height vary with the type, independently of colour.
	var stock := 0.92 + 0.04 * posmod(floori(code / 13.0), 6)
	var length: float = FORMS[role][0] * (0.96 + 0.02 * posmod(floori(code / 31.0), 5))
	result.body.shape = Vector3(stock, lerpf(1.0, stock, 0.55), length)
	for i in KNOTS.size():
		var profile: Vector3 = FORMS[role][1][i]
		var height := profile.z
		if i <= 2 and role != "swimmer": height += (variant - 1) * (0.06 if i == 2 else 0.10)
		result.body.spine.append({"t": KNOTS[i], "width_scale": profile.x, "height_scale": profile.y, "y_offset": height})
	result.paint = {"part_id": "paint_plain", "intensity": 1.0}
	result.appearance = {"base_color": palette[0], "accent_color": palette[1], "belly_color": palette[2],
		"eye_color": palette[3], "horn_color": palette[4], "skin_type": "smooth" if role == "swimmer" else "fur",
		"skin_strength": 0.45, "skin_scale": 0.8}
	result["_wild_coat"] = role
	result["_wild_variant"] = variant
	if include_parts:
		result.parts = []
		_features(result, role, variant)
	return result


# Blueprint.add_part resolves the same model providers as the editor. Limb
# lengths, sockets and jaws remain articulated, including on mirrored sides.
static func _add(design: Dictionary, id: String, anchor: Vector3, size: float,
		angles := Vector3.ZERO, shape := Vector3.ONE) -> Dictionary:
	var index := Blueprint.add_part(design, id)
	var part: Dictionary = design.parts[index]
	part.anchor_t = anchor.z
	part.anchor_vertical = anchor.y
	part.anchor_side = anchor.x
	part.anchor_locked = true
	part.manual_offset = Vector3.ZERO
	part.mirrored = anchor.x > 0.0
	part.scale = size * Blueprint.get_body_scale(design)
	part.rotation = angles
	part.shape_scale = shape
	return part


static func _legs(design: Dictionary, t: float, length: float, width: float, foot: String, front := false) -> void:
	var leg := _add(design, "legs_walker" if front else "legs_sprinter", Vector3(0.65, -0.40, t), 1.0,
		Vector3.ZERO, Vector3(width, length / (0.64 if front else 0.85), 1.0))
	leg.end_part_id = foot
	leg.end_scale = 0.86 if foot == "feet_hooves" else 0.92
	leg.joint = {"offset": Vector3(0, 0, -0.09 if front else 0.025)}


# Land silhouettes use the game's real jaw, eye, ear, leg and tail rigs.
# Anchors are measured along each spine. A calf retains its parents' feet.
static func _land_features(d: Dictionary, kind: int) -> void:
	var alpha: bool = d.get("_wild_rank", "") == "alpha"
	var fierce := kind in [Kind.LYNX,Kind.WOLF,Kind.CINDER,Kind.RAPTOR,Kind.MARSH]
	var eye_height := 0.30 if kind == Kind.MARSH else 0.19
	var eye_size := 0.68 if kind in [Kind.BEAR, Kind.BISON, Kind.BOAR] else 0.76
	_add(d, "eyes_beady", Vector3(0.75, eye_height, 0.053), eye_size,
		Vector3(0, -44 if fierce else -53, 14 if fierce else 3), Vector3(1,0.78 if fierce else 0.9,0.78))
	match kind:
		Kind.STAG, Kind.CROWN:
			var giant := kind == Kind.CROWN
			_snout(d, "mouth_grazer", 0.77, Vector3(0.79, 0.96, 1.26))
			_ears(d, "ears_cat_pointed", 0.60, -59)
			_add(d,"horns_stag_antlers", Vector3(0.46,0.73,0.101), 1.32 if giant else 0.81,
				Vector3(16,-9,-18), Vector3(1.32 if giant else 1.0,1.0,1.0))
			if giant:
				_add(d,"horns_moose_antlers",Vector3(0.64,0.43,0.157),0.94,Vector3(44,0,-38))
				_pairs(d, 1.14, 1.08, 1.84, "feet_hooves")
			else: _pairs(d, 1.05, 1.1, 1.15, "feet_hooves")
			_tail(d,"tail_balance",1.30 if giant else 0.76,56,1.48)
		Kind.BISON:
			_snout(d,"mouth_grazer",0.97,Vector3(1.33,1.22,0.95))
			_ears(d, "ears_bear_round",0.67,-67)
			_add(d, "horns_small", Vector3(0.75,0.62,0.117),1.26,Vector3(-19,0,-65),Vector3(1.5,1.0,1.3))
			_pairs(d,0.80,0.74,2.1,"feet_hooves")
			_tail(d,"tail_balance",0.87,67,1.21)
		Kind.BOAR:
			_snout(d,"mouth_pig_snout",0.83,Vector3(1.09,0.95,1.04))
			_ears(d,"ears_cat_pointed",0.59,-32)
			_add(d,"horns_small",Vector3(0.63,-0.39,0.035),0.64,Vector3(-56,0,-28))
			_pairs(d,0.52,0.56,1.63,"feet_hooves")
			_tail(d,"tail_stump",0.90,-20,1.22)
		Kind.REEDNECK:
			_snout(d,"mouth_grazer",0.58,Vector3(0.90,0.92,1.2))
			_add(d,"decor_head_crest",Vector3(0,0.81,0.098),0.48,Vector3(36,0,0))
			_pairs(d,1.02,0.88,1.9,"feet_pads",0.46)
			_tail(d,"tail_reptile",1.33,16,1.41)
		Kind.SHIELD:
			_snout(d,"mouth_broad_beak",0.84,Vector3(1.2,1.05,1.07))
			_add(d,"horns_small",Vector3(0.54,0.66,0.079),1.21,Vector3(-46,0,-14),Vector3(1.32,1.12,1.35))
			_add(d,"horns_small",Vector3(0,0.55,0.01),0.59,Vector3(-23,0,0))
			_pairs(d,0.60,0.64,1.96,"feet_pads")
			_tail(d,"tail_club",1.16,18,1.32)
		Kind.SAIL:
			_snout(d,"mouth_grazer",0.64,Vector3(0.91,0.89,1.2))
			_pairs(d,0.59,0.78,1.75,"feet_pads")
			_tail(d,"tail_reptile",1.07,18,1.25)
		Kind.BEAR:
			_snout(d,"mouth_bear_snout",0.85,Vector3(1.09,0.98,0.82))
			_ears(d,"ears_bear_round",0.68,-17)
			_pairs(d,0.78,0.73,2.36,"feet_feline_paws",0.365)
			_tail(d,"tail_stump",0.89,24,1.3)
		Kind.LYNX:
			_snout(d,"mouth_feline_snout",0.84,Vector3(1.06,1.07,0.85))
			_ears(d,"ears_cat_pointed",0.90,-12)
			_pairs(d,0.72,0.81,1.46,"feet_feline_paws")
			_tail(d,"tail_stump",1.19,24,1.25)
		Kind.MARSH:
			_snout(d,"mouth_crocodile_snout",1.05,Vector3(1.12,0.92,1.03))
			_pairs(d,0.39,0.44,1.53,"feet_claws",0.365)
			_tail(d,"tail_reptile",1.21,9,1.44)
		Kind.WOLF:
			_snout(d,"mouth_canine_snout",0.90,Vector3(0.96,0.97,0.90))
			_ears(d,"ears_cat_pointed",0.82,-17)
			_pairs(d,0.85,0.88,1.49,"feet_feline_paws")
			_tail(d,"tail_balance",1.15,33,1.97)
		Kind.RUNNER, Kind.RAPTOR:
			var beak := kind == Kind.RUNNER
			_snout(d, "mouth_broad_beak" if beak else "mouth_predator_jaws", 0.86,Vector3(0.94,1.0,1.19))
			_add(d,"decor_head_crest",Vector3(0,0.72,0.12),0.85 if beak else 0.61,Vector3(37,0,0))
			if not beak:
				var talon := _add(d,"arms_claws",Vector3(0.78,-0.24,0.407),0.60,Vector3(38,0,8),Vector3(1.12,0.89,1.0))
				talon.end_scale = 0.75
			_legs(d,0.605,0.91 if beak else 1.05,1.21 if beak else 1.60,"feet_claws")
			_tail(d,"tail_beaver_paddle" if beak else "tail_reptile",0.97 if beak else 1.35,-15 if beak else 5,1.08)
		Kind.BURROWER:
			_snout(d,"mouth_filter_snout",0.79,Vector3(0.94,1.0,1.15))
			_ears(d,"ears_bear_round",0.54,-44)
			_pairs(d,0.41,0.49,1.73,"feet_claws")
			_tail(d,"tail_beaver_paddle",1.01,18,1.15)
		Kind.CINDER:
			_snout(d,"mouth_crocodile_snout",1.16,Vector3(1.27,1.39,0.87))
			_add(d,"horns_small",Vector3(0.63,0.62,0.095),1.39,Vector3(51,0,-24),Vector3(1.63,1.25,1.47))
			_pairs(d,0.95,0.83,2.18,"feet_claws",0.38)
			_tail(d,"tail_reptile",1.49,11,1.36)
	for part: Dictionary in d.parts:
		if alpha and part.category in ["horns","decor"]: part.scale *= 1.16
		if part.category == "legs" and kind in [Kind.BEAR, Kind.BISON, Kind.CINDER, Kind.SHIELD]:
			part.end_scale = 1.17


# Preserve the socket layout of each ancestor. Only compatible attachments
# share an anchor. Extra legs grow on the rib cage, never on a neck or tail.
static func _planet_parts(d: Dictionary, kind: int) -> void:
	var traits: Dictionary = d._lineage
	var head: int = traits.head
	var pairs: int = traits.pairs
	var beast: bool = traits.beast
	var hunter: bool = d._wild_coat == "predator" or kind == Kind.RAPTOR or (beast and d._wild_coat == "scavenger")
	var ears := ["ears_cat_pointed","ears_bear_round","ears_bat_large",
		"ears_rabbit_long","ears_elephant_broad","ears_cat_pointed"]
	var tails := ["tail_balance", "tail_beaver_paddle", "tail_club", "tail_reptile", "tail_balance"]
	var sockets: Array[Dictionary] = []
	var crown := false
	for p: Dictionary in d.parts:
		match p.category:
			"mouth":
				if kind not in [Kind.MARSH,Kind.CINDER]:
					if hunter:
						p.part_id = ["mouth_predator_jaws","mouth_feline_snout","mouth_canine_snout",
							"mouth_bear_snout","mouth_predator_jaws","mouth_canine_snout"][head]
					elif kind in [Kind.SAIL,Kind.SHIELD,Kind.REEDNECK,Kind.RUNNER]:
						p.part_id = "mouth_broad_beak" if head % 2 == 0 else "mouth_grazer"
					else:
						p.part_id = ["mouth_grazer","mouth_pig_snout","mouth_filter_snout",
							"mouth_grazer","mouth_broad_beak","mouth_grazer"][head]
				if beast and hunter:
					if kind in [Kind.BEAR,Kind.LYNX,Kind.RAPTOR]:
						p.part_id = "mouth_canine_snout"
						p.scale *= 1.24
					p["saber_length"] = 0.44 if kind in [Kind.LYNX,Kind.BEAR] else 0.33
				p.shape_scale *= Vector3(1.0,1.15 if beast else 1.0,traits.jaw)
			"ears":
				p.part_id = "ears_bear_round" if traits.cold and head == 3 else ears[head]
				if beast and hunter: p.part_id = "ears_cat_pointed"
				p.rotation.z = -42.0 - head * 5.2
				p.scale *= 0.83 if head in [2,3,4] else 1.05
			"decor":
				p.part_id = ["decor_head_crest","decor_frill","decor_saw_crest"][head % 3]
				if p.part_id == "decor_frill": p.rotation.x = 8.0
				p.scale *= traits.ornament * (0.72 if head % 3 == 1 else 1.0)
				crown = true
			"horns":
				crown = true
				if kind in [Kind.CROWN,Kind.STAG] and p.part_id == "horns_stag_antlers" and head % 2:
					p.part_id = "horns_moose_antlers"
				p.rotation.x += (head - 2.5) * 8.0
				p.shape_scale *= Vector3(1.2 if head in [1,4] else 0.92,1.18 if head == 5 else 1.0,1.0)
				p.scale *= traits.ornament * (0.79 if kind == Kind.CROWN else 1.0)
			"legs":
				sockets.append(p)
			"tail":
				if kind not in [Kind.RAPTOR,Kind.MARSH,Kind.CINDER] and traits.tail != 0:
					p.part_id = tails[traits.tail]
				if beast and hunter and kind not in [Kind.MARSH,Kind.CINDER,Kind.RAPTOR]: p.part_id = "tail_stinger"
				if p.part_id == "tail_balance" and traits.tail == 4:
					p.shape_scale.x = 1.78
					p.shape_scale.y = 1.54
				p.rotation.x = clampf(p.rotation.x + (traits.tail - 2) * 7.0,-32,37)
				p.scale *= 0.89 + traits.tail * 0.07
	if not crown:
		if beast and hunter:
			_add(d,"horns_small",Vector3(0.66,0.6,0.108),1.22*traits.ornament,Vector3(54,0,-36),Vector3(1.3,1.3,1.4))
		elif head in [0,5] or beast:
			var id := "horns_small" if hunter or head == 0 else "horns_stag_antlers"
			var factor: float = traits.ornament * (0.97 if beast else 0.64)
			_add(d,id,Vector3(0.52,0.70,0.108),factor,Vector3(23+head*6,-10,-22),Vector3(1.15,1.2,1.15))
		elif head in [2,4]:
			_add(d,"decor_head_crest",Vector3(0,0.78,0.114),0.72*traits.ornament,Vector3(43,0,0))
	elif beast and kind in [Kind.BISON,Kind.REEDNECK,Kind.RAPTOR]:
		_add(d,"horns_moose_antlers" if kind != Kind.RAPTOR else "horns_small",
			Vector3(0.54,0.78,0.15),0.97*traits.ornament,Vector3(21,0,-10))
	if pairs > 2:
		var a: Dictionary = sockets.front()
		var b: Dictionary = sockets.back()
		a.anchor_t = 0.37
		b.anchor_t = 0.845
		for i in range(1,pairs-1):
			var t := float(i)/(pairs-1)
			var length := lerpf(a.shape_scale.y * 0.64,b.shape_scale.y * 0.85,t)
			_legs(d,lerpf(a.anchor_t,b.anchor_t,t), length, a.shape_scale.x, a.end_part_id, t < 0.5)
			sockets.append(d.parts.back())
	var girth: float = traits.build * [1.0,1.0,1.0,0.76,0.62][pairs]
	for p in sockets:
		p.shape_scale *= Vector3(girth,traits.leg,0.83 if pairs > 2 else 1.0)
		if pairs > 2: p.end_scale *= 0.87
		if d._wild_origin.biome == "coast" and not hunter: p.end_part_id = "feet_webbed"


static func _snout(d: Dictionary, id: String, size: float, shape: Vector3) -> void:
	_add(d,id,Vector3(0,-0.18,0.011),size,Vector3(-6,0,0),shape)


static func _ears(d: Dictionary, id: String, size: float, tilt: float) -> void:
	_add(d,id,Vector3(0.64,0.56,0.145),size,Vector3(16,-9,tilt))


static func _pairs(d: Dictionary, front: float, back: float, width: float, foot: String, t := 0.405) -> void:
	_legs(d,t,front,width,foot,true)
	_legs(d,0.81,back,width*1.04,foot)


static func _tail(d: Dictionary, id: String, size: float, angle: float, width: float) -> void:
	_add(d,id,Vector3(0,0.08,0.974),size,Vector3(angle,0,0),Vector3(width,width*0.94,1.0))


static func _features(design: Dictionary, role: String, variant: int) -> void:
	_add(design, "eyes_beady", Vector3(0.77, 0.19, 0.048), 0.77 if role == "swimmer" else 0.92,
		Vector3(0, -57, 3), Vector3(1.0, 0.94, 0.76))
	match role:
		"forager":
			_add(design, "mouth_grazer", Vector3(0, -0.19, 0.01), 0.72)
			_add(design, "ears_rabbit_long" if variant != 1 else "ears_bear_round",
				Vector3(0.55, 0.64, 0.156), 0.68, Vector3(28 + 9 * variant, 0, -12))
			_legs(design, 0.405, 0.57, 1.23, "feet_pads", true)
			_legs(design, 0.795, 0.67, 1.42, "feet_pads")
			_add(design, "tail_balance", Vector3(0, 0.18, 0.975), 0.90, Vector3(-27, 0, 0), Vector3(2.0, 1.65, 1.12))
		"climber":
			_add(design, "mouth_feline_snout", Vector3(0, -0.18, 0.008), 0.78)
			_add(design, "ears_bear_round" if variant == 1 else "ears_bat_large",
				Vector3(0.71, 0.49, 0.14), 0.85 if variant == 1 else 0.63, Vector3(15, -3, -23))
			_add(design, "arms_climber", Vector3(0.85, 0.0, 0.412), 0.80, Vector3(17, 0, 8), Vector3(1.32, 1, 1))
			_legs(design, 0.681, 0.65, 1.46, "feet_pads")
			_add(design, "tail_balance", Vector3(0, 0.12, 0.97), 1.26, Vector3(9, 0, 0), Vector3(1.55, 1.6, 1.28))
		"swimmer":
			_add(design, "mouth_filter_snout", Vector3(0, -0.08, 0.008), 0.70, Vector3.ZERO, Vector3(1.21, 0.80, 0.86))
			_add(design, "fins_tall_dorsal", Vector3(0, 0.79, 0.385), 0.67 + 0.09 * variant)
			_add(design, "fins_slender_steering", Vector3(0.85, -0.24, 0.30), 0.88, Vector3(0, -27, -14))
			_add(design, "tail_horizontal_fluke", Vector3(0, 0, 0.965), 1.0)


# Farm animals already carry persistent saddle/harness coordinates and measured
# feet. Only sculpt outside that load-bearing span. Keep the actual leg UIDs,
# anchors, joint profiles, scale and terminals, even on a rejected mount.
static func _domestic(source: Dictionary, species: Dictionary, include_parts: bool) -> Dictionary:
	if not species.domestication.get("roles") is Array: return source
	var roles: Array = species.domestication.roles
	if roles.is_empty() or not species.has("body_id") or not species.has("id"): return source
	var group := str(roles[0])
	if group not in ["companion", "eggs", "milk", "draught"]: return source
	var bird := group == "eggs"
	var small := group == "companion"
	var role := "scavenger" if bird else ("forager" if small else "grazer")
	var design := source.duplicate()
	design.body = source.body.duplicate()
	if include_parts: design.parts = source.parts.duplicate(true)
	design["_wild_coat"] = role
	design["_wild_variant"] = posmod(int(species.species_seed), 3)
	design.paint = {"part_id": "paint_plain", "intensity": 1.0}
	var knots := [0.0, 0.086, 0.168, 0.25, 0.54, 0.80, 1.0]
	var head := 0.39 if small else (0.62 if bird else 0.54)
	var width := 0.77 if small else 0.56
	var profile := [Vector3(width * 0.62, 0.46, head - 0.08), Vector3(width, 0.72, head),
		Vector3(width * 0.72, 0.65, head * 0.68), Vector3(1, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 0), Vector3(0.35, 0.43, 0.03)]
	design.body.spine = []
	for i in knots.size():
		var v: Vector3 = profile[i]
		design.body.spine.append({"t": knots[i], "width_scale": v.x, "height_scale": v.y,
			"y_offset": v.z})
	if not include_parts: return design
	for part: Dictionary in design.parts:
		match part.category:
			"eyes":
				part.scale = 0.84 if part.part_id == "eyes_beady" else 0.67
				part.anchor_t = 0.042
				part.anchor_surface_offset = Vector3.ZERO
				part.anchor_side = 0.72
				part.anchor_vertical = 0.23
				part.rotation = Vector3(0, -52, 3)
			"mouth":
				if bird: part.part_id = "mouth_broad_beak"
				part.anchor_t = 0.012
				part.anchor_vertical = -0.22
				part.anchor_surface_offset = Vector3.ZERO
				part.rotation = Vector3(-8, 0, 0)
				part.scale = 0.66 if small or bird else 0.94
			"legs":
				var shape := Blueprint.get_part_shape(part)
				shape.x = 1.28 if small or bird else 1.59
				part.shape_scale = shape
			"tail":
				part.rotation = Vector3(-27 if bird or small else 58, 0, 0)
				part.shape_scale = Vector3(1.62, 1.6, 1.18)
				part.scale = 0.69 if bird else 0.94
	if bird:
		_add(design, "horns_crest", Vector3(0, 0.72, 0.067), 0.63, Vector3(55, 0, 0))
	else:
		_add(design, "ears_cat_pointed", Vector3(0.68, 0.49, 0.103), 0.71, Vector3(28, 0, -9 if small else -54))
		if group == "milk":
			_add(design, "horns_small", Vector3(0.50, 0.68, 0.07), 0.91, Vector3(24, 0, -42))
	return design


# Symmetric fields in body space. The face mask joins the sockets, the pale
# throat follows the neck, and the back pattern survives changes of voxel size.
static func pigment(role: String, variant: int, t: float, y: float, side: float,
		base: Color, ink: Color, light: Color) -> Color:
	if variant >= Kind.STAG: return Land.pigment(variant, t, y, side, base, ink, light)
	var lower := -0.41 - 0.13 * sin(t * TAU * 2.0)
	if t < 0.24:
		if y < -0.22 + t * 0.65: return light
		var brow := 0.21 + (t - 0.08) * 1.7
		if side > 0.53 and t < 0.20:
			if absf(y - brow) < 0.19 - t * 0.43: return ink
			if absf(y - brow - 0.26) < 0.08: return light
		if side < 0.21 and role in ["grazer", "forager"]: return light
		if y > 0.72: return base.lerp(ink, 0.42)
		return base
	if y < lower: return light
	var ridge := y - 0.10 * cos(t * TAU * 3.0)
	match role:
		"grazer":
			var z := t + 0.028 * y
			if variant == 1 and t > 0.47 and absf(ridge - 0.29) < 0.075: return light
			if y > 0.72 or z < 0.29: return base.lerp(ink, 0.72)
			if absf(z - 0.375) < 0.024 and y > -0.35: return light
			if variant != 1 and y > -0.06 and y < 0.65 and t > 0.49 and t < 0.925:
				var row := floorf((y + 0.06) * 3.0)
				var spot := Vector2((fposmod(t * (8.0 + variant) + row * 0.5, 1.0) - 0.50) * 3.8,
					(fposmod((y + 0.06) * 3.0, 1.0) - 0.50) * 3.3)
				if spot.length_squared() < 1.0: return light
		"predator":
			if variant == 1:
				if ridge > 0.74: return ink
				var ring := Vector2(fposmod(t*7.0 + 0.3*y, 1.0)-0.50, fposmod(y*2.35, 1.0)-0.50)
				if ring.length_squared() < 0.054 and y > -0.21: return ink
				return base
			if variant == 2:
				if t < 0.37 and ridge < 0.59: return light
				if ridge > 0.14 - 0.24 * sin(t*TAU): return ink.lerp(base, 0.2)
				return base
			var stripe := fposmod((t - 0.065 * y + 0.028 * y * y) * (6 + variant), 1.0)
			if y > 0.78 or (stripe < 0.17 + 0.30 * y and y > -0.25): return ink
			if y > 0.25: return base.lerp(ink, 0.26)
		"forager", "climber":
			if ridge > 0.67 or (t < 0.45 and y > 0.02): return ink
			if ridge > 0.48 or (role == "climber" and t > 0.74 and y < -0.16): return light
			if role == "climber" and absf(t - 0.54 + y * 0.1) < 0.06: return ink
		"swimmer":
			if ridge > 0.33: return ink
			if absf(ridge - 0.16) < 0.066: return light
			if t < 0.4 and fposmod(t * 27.0 + y * 0.35, 1.0) < 0.32: return ink
		"scavenger":
			if t < 0.35: return light
			if ridge > 0.52 or absf(t - 0.62 - y * 0.18) < 0.064: return ink
	return base
