extends RefCounted
## Render-only anatomy for the original seeded V7 fauna. Never put this model
## in a save, scan or stats calculation. The archive owns the original design.
const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")

# From nose to tail: muzzle bridge, skull, neck, rib cage, tuck, pelvis, dock.
# Each knot stores width, depth and elevation in unscaled local units.
const KNOTS := [0.0, 0.115, 0.26, 0.415, 0.625, 0.815, 1.0]
const FORMS := {
	"grazer": [2.78, [
		Vector3(0.52, 0.49, 0.44), Vector3(0.79, 0.71, 0.57), Vector3(0.54, 0.67, 0.35),
		Vector3(1.09, 1.10, 0.05), Vector3(1.06, 1.00, 0.01), Vector3(1.13, 1.10, 0.05), Vector3(0.42, 0.50, 0.06)]],
	"predator": [2.87, [
		Vector3(0.57, 0.49, 0.18), Vector3(0.87, 0.70, 0.25), Vector3(0.68, 0.67, 0.14),
		Vector3(1.00, 0.98, 0.02), Vector3(0.77, 0.69, 0.08), Vector3(1.00, 0.97, 0.08), Vector3(0.39, 0.45, 0.10)]],
	"forager": [2.16, [
		Vector3(0.52, 0.48, 0.16), Vector3(0.89, 0.76, 0.32), Vector3(0.58, 0.60, 0.19),
		Vector3(0.91, 0.93, 0.01), Vector3(1.03, 0.97, 0.04), Vector3(1.21, 1.10, 0.12), Vector3(0.37, 0.48, 0.08)]],
	"scavenger": [2.38, [
		Vector3(0.43, 0.41, 0.50), Vector3(0.69, 0.59, 0.60), Vector3(0.43, 0.49, 0.41),
		Vector3(0.89, 0.99, 0.08), Vector3(0.95, 0.98, 0.04), Vector3(0.76, 0.72, 0.09), Vector3(0.26, 0.29, 0.12)]],
	"climber": [1.94, [
		Vector3(0.60, 0.50, 0.71), Vector3(0.94, 0.77, 0.83), Vector3(0.62, 0.69, 0.56),
		Vector3(0.93, 1.00, 0.28), Vector3(0.86, 0.92, 0.03), Vector3(1.01, 0.92, -0.01), Vector3(0.37, 0.45, 0.05)]],
	"swimmer": [2.94, [
		Vector3(0.51, 0.36, 0.02), Vector3(0.91, 0.69, 0.07), Vector3(1.10, 0.87, 0.06),
		Vector3(1.17, 0.96, 0.03), Vector3(0.87, 0.72, -0.01), Vector3(0.53, 0.45, -0.04), Vector3(0.29, 0.26, 0.02)]],
}

# Midtone, roots, throat, iris, keratin. Readable under both warm and cool skies.
const COATS := {
	"grazer": ["b56639 492935 ffd89c d4e880 e4c689", "7b9464 224540 f7d99d ffbc54 dfb675", "a87849 3c3346 ffebc2 6be3cc ebd7a9"],
	"predator": ["4d7484 202236 bcd8d7 ffa932 e0bf87", "bc592e 402131 f4cf85 7aedd4 e6d6ba", "7e6483 281f38 ebba92 ffbc52 e4c098"],
	"forager": ["bc8244 562c36 ffe5b4 80e2bc d5ad70", "548874 183a40 fee6ad ffcb58 f6c275", "bd6246 512d41 ffda99 b9e989 dfc8a9"],
	"scavenger": ["72648d 291e37 f9ce97 ffcc5c d68a43", "527475 22303f efe3b5 ffbf48 d5814d", "ab593f 412637 eec086 f3de78 d7b469"],
	"climber": ["b55b40 422539 fbd69a 96ece1 e3c796", "588285 292840 d2e6c6 f5bc36 d2a477", "9c783e 382e34 ffd893 97ecd5 e8d89c"],
	"swimmer": ["387e8e 153553 bfe3ca ffc066 f1cc87", "4975a3 22244b c4e7de f0c95e e39266", "348882 143745 deefbf f9c64b f1b980"],
}


static func model(source: Dictionary, include_parts := true) -> Dictionary:
	var species: Dictionary = source.get("species", {}) if source.get("species") is Dictionary else {}
	if source.has("_wild_coat") or not (species.get("species_seed") is int or species.get("species_seed") is float):
		return source
	var role := str(species.get("ecological_role", ""))
	var code := int(species.species_seed)
	if not FORMS.has(role) or not source.get("assembly") is Dictionary or source.assembly.get("revision", 0) != 0:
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
	if role == "grazer" and variant == 1: stock *= 1.16
	if role == "predator" and variant == 1: length *= 0.94
	result.body.shape = Vector3(stock, lerpf(1.0, stock, 0.55), length)
	for i in KNOTS.size():
		var profile: Vector3 = FORMS[role][1][i]
		if role == "grazer" and variant == 1:
			# A broad-shouldered, low-horned herd type with high withers.
			if i <= 2: profile.z -= 0.25
			if i in [2, 3]:
				profile.y *= 1.16
				profile.x *= 1.13
		elif role == "predator" and variant == 1:
			if i in [0, 1, 2]: profile *= Vector3(1.09, 1.08, 1.14)
		elif role == "scavenger" and variant == 1:
			if i <= 2: profile.z -= 0.28
			if i in [3, 4]: profile.x *= 1.18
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


static func _features(design: Dictionary, role: String, variant: int) -> void:
	var hunter := role == "predator"
	var yaw := -44.0 if hunter else -57.0
	var width := 0.73 if hunter else 0.77
	_add(design, "eyes_beady", Vector3(width, 0.19, 0.048), 0.77 if role == "swimmer" else 0.92,
		Vector3(0, yaw, 11 if hunter else 3), Vector3(1.0, 0.78 if hunter else 0.94, 0.76))
	match role:
		"grazer":
			_add(design, "mouth_grazer", Vector3(0, -0.24, 0.007), 0.79, Vector3(-10, 0, 0), Vector3(0.87, 1.1, 1.32))
			_add(design, "ears_cat_pointed", Vector3(0.74, 0.44, 0.156), 0.61, Vector3(28, -12, -57))
			_add(design, "horns_antlers" if variant == 2 else "horns_small", Vector3(0.39, 0.73, 0.125),
				0.89 if variant == 2 else 1.0, Vector3([48, 19, 21][variant], 0, [-21, -42, -14][variant]))
			var heavy := variant == 1
			_legs(design, 0.405, 0.67 if heavy else 0.82, 1.64 if heavy else 1.31, "feet_hooves", true)
			_legs(design, 0.814, 0.72 if heavy else 0.84, 1.72 if heavy else 1.44, "feet_hooves")
			_add(design, "tail_balance", Vector3(0, 0.06, 0.98), 0.73, Vector3(53, 0, 0), Vector3(1.45, 1.28, 1.0))
		"predator":
			_add(design, "mouth_feline_snout" if variant == 1 else "mouth_canine_snout",
				Vector3(0, -0.18, 0.013), 0.84, Vector3(-5, 0, 0), Vector3(1, 1, 0.84))
			_add(design, "ears_bear_round" if variant == 1 else "ears_cat_pointed",
				Vector3(0.65, 0.58, 0.15), 0.76, Vector3([28, 12, 57][variant], -6, -14))
			_legs(design, 0.395, 0.71, 1.46, "feet_feline_paws", true)
			_legs(design, 0.81, 0.76, 1.63, "feet_feline_paws")
			if variant == 2:
				_add(design, "tail_balance", Vector3(0, 0.10, 0.976), 1.04, Vector3(16, 0, 0), Vector3(1.92, 1.80, 1.2))
			else:
				_add(design, "tail_reptile", Vector3(0, 0.10, 0.976), 0.96, Vector3(13, 0, 0))
		"forager":
			_add(design, "mouth_grazer", Vector3(0, -0.19, 0.01), 0.72)
			_add(design, "ears_rabbit_long" if variant != 1 else "ears_bear_round",
				Vector3(0.55, 0.64, 0.156), 0.68, Vector3(28 + 9 * variant, 0, -12))
			_legs(design, 0.405, 0.57, 1.23, "feet_pads", true)
			_legs(design, 0.795, 0.67, 1.42, "feet_pads")
			_add(design, "tail_balance", Vector3(0, 0.18, 0.975), 0.90, Vector3(-27, 0, 0), Vector3(2.0, 1.65, 1.12))
		"scavenger":
			_add(design, "mouth_broad_beak", Vector3(0, -0.16, 0.005), 0.95, Vector3(-7, 0, 0))
			_add(design, "horns_crest", Vector3(0, 0.67, 0.082), 0.86, Vector3([47, 27, 64][variant], 0, 0))
			_legs(design, 0.592, 0.91, 1.17, "feet_claws")
			_add(design, "tail_reptile", Vector3(0, 0, 0.96), 0.81, Vector3(-8, 0, 0))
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
