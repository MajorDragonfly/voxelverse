extends RefCounted
## Shared geometry for the editor, player and generated wildlife. One closed
## voxel skin follows the editable spine; attachments use world-space anatomy
## anchors exactly once. All visible pieces have hard cubic faces.

const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
const Parts = preload("res://creatures/editor/creature_part_library.gd")
const Spine = preload("res://creatures/editor/creature_spine_profile.gd")
const Voxels = preload("res://creatures/editor/creature_voxel_mesh.gd")
const SkinStyle = preload("res://creatures/editor/creature_skin_style.gd")
const WildForm = preload("res://creatures/wildlife/species_appearance.gd")
const BODY_CELL_SIZE: float = 0.035
const MAX_BODY_AXIS_CELLS: float = 128.0


# Natural colours of the original unpainted species. Never stamp these
# markings over an authored palette, another body or a selected skin.
static func river_coat(blueprint: Dictionary) -> bool:
	var a: Dictionary = blueprint.get("appearance", {})
	return Blueprint.get_body_part_id(blueprint) == "body_balanced_core" \
		and Blueprint.get_paint_part_id(blueprint) == "paint_plain" \
		and a.get("skin_type", "smooth") == "smooth" \
		and (a.get("river_companion", false) or (not a.has("base_color") and not a.has("accent_color") and not a.has("belly_color")))


static func colors(blueprint: Dictionary, use_natural_coat: bool = true) -> Array[Color]:
	var body: Dictionary = Parts.get_part(Blueprint.get_body_part_id(blueprint))
	var paint: Dictionary = Parts.get_part(Blueprint.get_paint_part_id(blueprint))
	var base: Color = body.get("color", Color("73b696")) * paint.get("base_tint", Color.WHITE)
	var accent: Color = paint.get("accent", Color("254d48"))
	var appearance: Dictionary = blueprint.get("appearance", {})
	if use_natural_coat and river_coat(blueprint):
		base = Color("c66231")
		accent = Color("39263a")
	if appearance.has("base_color"):
		base = Color.from_string(str(appearance["base_color"]), base)
	if appearance.has("accent_color"):
		accent = Color.from_string(str(appearance["accent_color"]), accent)
	return [base, accent]


static func section(blueprint: Dictionary, t: float) -> Dictionary:
	blueprint = WildForm.model(blueprint, false)
	var shape: Vector3 = Blueprint.get_body_shape(blueprint) * Blueprint.get_body_scale(blueprint)
	shape.z *= Spine.get_body_length_scale(blueprint)
	return _section(shape, Blueprint.get_body_scale(blueprint), Spine.sample(blueprint, t), t)


static func _section(shape: Vector3, scale: float, profile: Dictionary, t: float) -> Dictionary:
	var taper: float = absf(t - 0.5) * 0.46
	return {
		"center": Vector3(0.0, float(profile["y_offset"]) * scale, (t - 0.5) * shape.z),
		"radius": Vector2(shape.x * (1.0 - taper) * float(profile["width_scale"]) * 0.5,
			shape.y * (1.0 - taper * 0.52) * float(profile["height_scale"]) * 0.5),
	}


static func build_skin(blueprint: Dictionary) -> ArrayMesh:
	return Voxels.materialize(skin_data(capture_skin(blueprint)))


# Resolve shared libraries and editor defaults before handing data to a worker.
static func coat_strength(blueprint: Dictionary) -> float:
	var appearance: Dictionary = blueprint.get("appearance", {})
	if appearance.get("skin_type") != "fur" or Blueprint.get_paint_part_id(blueprint) != "paint_plain": return 0.0
	return Blueprint.get_paint_intensity(blueprint) * smoothstep(0.0, 0.42, float(appearance.get("skin_strength", 0.65)))


static func capture_skin(blueprint: Dictionary) -> Dictionary:
	blueprint = WildForm.model(blueprint, false)
	var palette: Array[Color] = colors(blueprint)
	var pattern: String = str(Parts.get_part(Blueprint.get_paint_part_id(blueprint)).get("pattern", "plain"))
	# These depend only on the blueprint, not on each sculpted row/cell.
	var belly_color: Color = SkinStyle.color(blueprint, "belly_color", palette[0].lightened(0.26))
	var paint_intensity: float = Blueprint.get_paint_intensity(blueprint)
	var coat := coat_strength(blueprint)
	if blueprint.has("_wild_coat"):
		pattern = blueprint._wild_coat
	elif river_coat(blueprint):
		pattern = "river"
		belly_color = Color("ffdfa0")
	elif coat > 0.0:
		pattern = "mantle"
		paint_intensity = coat
	var scale: float = Blueprint.get_body_scale(blueprint)
	var shape: Vector3 = Blueprint.get_body_shape(blueprint) * scale
	var length: float = shape.z * Spine.get_body_length_scale(blueprint)
	return {"palette": palette, "pattern": pattern, "wild_trim": SkinStyle.color(blueprint, "horn_color", Color.WHITE),
		"coat_variant": blueprint.get("_wild_variant", 0), "mantle": blueprint.get("_mantle", {}) if blueprint.has("_wild_origin") else {},
		"belly_color": belly_color, "paint_intensity": paint_intensity,
		"shape": shape, "length": length, "scale": scale, "segments": Spine.get_segments(blueprint).duplicate(true)}


# Draw in spine coordinates, in broad steps that survive the overhead camera.
# The stripe folds over the spine. Both cheeks use the same local coordinates.
static func _river(t: float, y: float, side: float, base: Color, ink: Color, cream: Color) -> Color:
	var u := floori(t * 32.0)
	var v := roundi(y * 10.0)
	var w := roundi(side * 10.0)
	if u < 8:
		if (v < 2 and u < 4) or v < -2 or (v <= 0 and u < 6): return cream
		if w >= 3 and v >= 2 and v < 9 and u < 5 - absi(v - 5) / 2: return ink
		if v >= 8 and w >= 3 and u < 4: return cream
		if v > 4 and w <= 1 and u <= 3: return cream
		if u in [4, 5] and v in [2, 3]: return Color("ffb448")
		if u >= 6 and v < 4: return base.darkened(0.13)
		return base.lightened(0.10)
	if v < -4 or (u < 12 and v < -2): return cream
	var fold := u + maxi(v, 0) / 3
	if fold == 11 or (fold == 12 and v > 0): return cream
	if fold == 10 or fold == 13: return ink.lerp(base, 0.28)
	if u > 28: return ink.lerp(base, 0.30)
	if v < 5:
		if absi(u - 20) + absi(v - 1) <= 2 or (u in [24, 25] and v in [2, 3]): return cream
		if v < 0: return base.lerp(cream, 0.27)
	if v >= 3 and (fold in [19, 20, 26, 27] or (v >= 7 and fold in [18, 25])):
		return ink.lerp(base, 0.31)
	return base.lightened(0.13) if v >= 8 else base


# The chest, swept eye patches, shoulder ruff and rump flecks are painted
# into the fur. No extra shell clips through attachments on bent spines.
static func _mantle(t: float, y: float, side: float, base: Color, trim: Color, cream: Color) -> Color:
	var u := floori(t * 36.0)
	var v := roundi(y * 10.0)
	var w := roundi(side * 10.0)
	if u <= 8:
		if v < -2 or (v <= 0 and u < 5): return cream
		if w >= 3 and v >= 1 and v <= 7 and u <= 5 - absi(v - 4): return trim
		if w >= 3 and v >= 7 and v <= 8 and u <= 4: return cream
		if w < 2 and u <= 4 and v > 1: return cream
		if v in [0, 1] and u in [5, 6]: return cream
	if v < -4: return cream
	var fold := u + maxi(v, 0) / 3
	if fold in [12, 13] or (v < 0 and u in [10, 11]): return cream
	if fold in [11, 14]: return trim.lerp(base, 0.24)
	if v > 1 and (fold in [23, 24, 29, 30] or (v > 6 and fold in [22, 28])): return trim
	if v < 5 and (absi(u - 19) + absi(v) <= 2 or (u in [23, 24] and v in [-1, 0])): return cream
	return base


# Pattern atlas in integer spine coordinates. Positive values mix the
# chosen trim, negative ones pick out the pale inset. No per-animal RNG.
static func _mark(pattern: String, u: int, v: int) -> float:
	if v < -3: return 0.0
	if u < 7:
		if v >= 2 and v < 8 and u <= 5 - absi(v - 5): return 0.79
		if v < 1 or (u < 4 and v > 9): return -0.85
		return 0.0
	var row := (v + 3) / 7
	var dx := absi((u + row * 4) % 9 - 4)
	var dy := absi((v + 3) % 7 - 3)
	match pattern:
		"spots":
			var d := dx * dx + dy * dy
			if d <= 1: return -0.8
			if d <= 8: return 0.96
		"stripes":
			var stripe := posmod(u + v / 3, 7)
			if stripe == 0: return -0.66
			if stripe <= (3 if v > 5 else 2): return 0.97
		"warning":
			var band := posmod(u + absi(v - 4) / 2, 9)
			if band < 3: return 1.0
			if band == 3: return -0.96
		"crystal":
			if dx + dy == 3: return 0.95
			if dx + dy < 3: return -0.87 if dx < dy else 0.46
	return 0.0


static func skin_data(input: Dictionary) -> Dictionary:
	var palette: Array[Color] = input.palette
	var pattern: String = input.pattern
	var belly_color: Color = input.belly_color
	var paint_intensity: float = input.paint_intensity
	var shape: Vector3 = input.shape
	var length: float = input.length
	var scale: float = input.scale
	var segments: Array = input.segments
	var coat_variant: int = input.get("coat_variant", 0)
	var mantle: Dictionary = input.get("mantle", {})
	var marking: int = mantle.get("mark",-1)
	var bands: int = mantle.get("band",0)
	var width: float = 0.0
	var bottom: float = INF
	var top: float = -INF
	for segment: Dictionary in segments:
		width = maxf(width, shape.x * float(segment["width_scale"]))
		var center: float = float(segment["y_offset"]) * scale
		var height: float = shape.y * float(segment["height_scale"]) * 0.5
		bottom = minf(bottom, center - height)
		top = maxf(top, center + height)
	# Equal-sized cubes in all three axes. Extreme designs coarsen within a
	# bounded grid rather than stretching the cells into rectangular slices.
	var extent_limit := maxf(length, maxf(width, top - bottom))
	var step: float = maxf(BODY_CELL_SIZE * scale, extent_limit / MAX_BODY_AXIS_CELLS)
	# Only the editor's transient drag mesh uses the coarser cubic lattice.
	if input.get("drag_preview", false):
		step = maxf(0.078 * scale, extent_limit / 52.0)
	# An elliptical cross-section consists of symmetric, solid X rows. Their
	# extents reveal the boundary without six lookups for every interior cell.
	var rows: Dictionary = {}
	var sections: Dictionary = {}
	for z in range(floori(-length * 0.5 / step), ceili(length * 0.5 / step)):
		var t: float = (float(z) + 0.5) * step / length + 0.5
		if t <= 0.0 or t >= 1.0:
			continue
		var cross: Dictionary = _section(Vector3(shape.x, shape.y, length), scale, Spine.sample_segments(segments, t), t)
		var center: Vector3 = cross["center"]
		var cap: float = sqrt(maxf(0.0, 1.0 - pow(absf(t * 2.0 - 1.0), 18.0)))
		var radius: Vector2 = cross["radius"] * cap
		# Keep thin sculpted necks represented on the symmetric cubic lattice.
		radius = radius.max(Vector2.ONE * step * 0.76)
		sections[z] = {"t": t, "center_y": center.y, "radius": radius}
		for y in range(floori((center.y - radius.y) / step), ceili((center.y + radius.y) / step)):
			var radial_y: float = ((float(y) + 0.5) * step - center.y) / radius.y
			if absf(radial_y) > 1.0:
				continue
			var extent: int = floori(radius.x * sqrt(maxf(0.0, 1.0 - radial_y * radial_y)) / step + 0.5)
			if extent > 0:
				rows[Vector2i(y, z)] = extent
	var cells: Dictionary = {}
	var surface_cells: Array[Vector3i] = []
	for row: Vector2i in rows:
		var extent: int = rows[row]
		var interior: int = extent - 1
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			interior = mini(interior, int(rows.get(row + offset, 0)))
		var cross: Dictionary = sections[row.y]
		var t: float = cross["t"]
		var radius: Vector2 = cross["radius"]
		var radial_y: float = ((float(row.x) + 0.5) * step - float(cross["center_y"])) / radius.y
		var belly: float = floorf(clampf(-radial_y, 0.0, 1.0) * 3.0) / 3.0
		var row_color: Color = palette[0].lerp(belly_color, belly * 0.7)
		for x in range(-extent, extent):
			var cell := Vector3i(x, row.x, row.y)
			if x >= -interior and x < interior:
				cells[cell] = Color.WHITE # Occupancy only: never a visible face.
				continue
			surface_cells.append(cell)
			var color: Color = row_color
			var side := absf((float(x) + 0.5) * step / radius.x)
			match pattern:
				"grazer", "predator", "forager", "scavenger", "climber", "swimmer":
					if marking >= 0:
						color = WildForm.Planet.pigment(coat_variant, marking, bands, t, radial_y, side, palette[0], palette[1], belly_color)
					else:
						color = WildForm.pigment(pattern, coat_variant, t, radial_y, side, palette[0], palette[1], belly_color)
				"river":
					color = row_color.lerp(_river(t, radial_y, side, palette[0], palette[1], belly_color), paint_intensity)
				"mantle":
					color = row_color.lerp(_mantle(t, radial_y, side, palette[0], palette[1], belly_color), paint_intensity)
				"spots", "stripes", "warning", "crystal":
					var v := roundi(atan2(radial_y, side) * 8.0)
					var mark := _mark(pattern, floori(t * 40.0), v)
					var accent := palette[1] if mark >= 0.0 else belly_color
					color = row_color.lerp(accent, absf(mark) * paint_intensity)
			# A small set of value bands replaces noisy speckles at game scale.
			if radial_y < -0.62: color = color.darkened(0.14)
			elif radial_y < -0.12: color = color.darkened(0.07)
			elif radial_y > 0.78: color = color.lightened(0.065)
			var variation: float = Voxels.shade(cell) * 0.52
			cells[cell] = color.lightened(variation) if variation > 0.0 else color.darkened(-variation)
	if not mantle.is_empty():
		WildForm.Planet.relief(input, sections, cells, surface_cells, step)
	elif coat_variant >= WildForm.Kind.STAG:
		WildForm.Land.relief(input, sections, cells, surface_cells, step)
	return Voxels.surface_data(cells, step, true, surface_cells)


static func material(color: Color, vertex_colors: bool = false, blueprint: Dictionary = {}) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.vertex_color_use_as_albedo = vertex_colors
	result.vertex_color_is_srgb = true
	result.roughness = 1.0
	result.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	# Wrap diffuse light over the tiny steps without moving a single voxel
	# or changing the face normals used by part placement.
	result.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	SkinStyle.apply(result, blueprint)
	return result


static func ellipsoid(parent: Node3D, node_name: String, position: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.position = position
	node.mesh = Voxels.primitive(size)
	node.material_override = material(color, true)
	parent.add_child(node)
	return node


static func bone(parent: Node3D, node_name: String, start: Vector3, end: Vector3, width: float, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.position = (start + end) * 0.5
	node.mesh = Voxels.primitive(Vector3(width, maxf(start.distance_to(end) + width, width), width), "capsule")
	node.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	node.material_override = material(color, true)
	parent.add_child(node)
	return node


static func make_part_piece(parent: Node3D, node_name: String, position: Vector3, size: Vector3, authored: Color, blueprint: Dictionary) -> void:
	var category: String = str(parent.get_meta("creature_part_category", ""))
	var skin: Color = colors(blueprint)[0]
	var color: Color = authored
	if category in ["legs", "arms", "tail", "mouth"] and authored.get_luminance() > 0.08:
		color = skin.lerp(authored, 0.32)
	if category == "eyes" and authored.get_luminance() < 0.12:
		var orb_size: Vector3 = size * 1.35
		ellipsoid(parent, node_name, position, orb_size, Color("f7eedb"))
		ellipsoid(parent, node_name + "Iris", position + Vector3(0.0, 0.0, -orb_size.z * 0.44), orb_size * Vector3(0.63, 0.67, 0.35), colors(blueprint)[1].lightened(0.15))
		ellipsoid(parent, node_name + "Pupil", position + Vector3(0.0, 0.0, -orb_size.z * 0.57), orb_size * Vector3(0.34, 0.44, 0.15), Color("101f28"))
		ellipsoid(parent, node_name + "Glint", position + Vector3(-orb_size.x * 0.09, orb_size.y * 0.13, -orb_size.z * 0.62), orb_size * 0.15, Color.WHITE)
	elif category == "eyes" and authored.b > 0.7:
		pass # The old bright pupil voxel is represented by the iris/glint above.
	elif category in ["horns", "spikes"]:
		var node := MeshInstance3D.new()
		node.name = node_name
		node.position = position
		node.mesh = Voxels.primitive(size * 1.2, "cone")
		node.material_override = material(color, true)
		parent.add_child(node)
	elif category in ["legs", "arms"] and size.y > size.x * 1.8:
		# Two overlapping segments give the adaptive knee rig real upper/lower
		# geometry, unlike one long mesh spanning the whole limb.
		var top: Vector3 = position + Vector3.UP * size.y * 0.43
		var knee: Vector3 = position + Vector3(0.0, 0.0, size.y * 0.12)
		var foot: Vector3 = position + Vector3.DOWN * size.y * 0.43
		bone(parent, node_name + "Upper", top, knee, size.x * 1.12, color)
		bone(parent, node_name + "Lower", knee, foot, size.x * 0.88, color.darkened(0.06))
		ellipsoid(parent, node_name + "Joint", knee, Vector3.ONE * size.x * 1.26, color)
	else:
		ellipsoid(parent, node_name, position, size * 1.08, color)
