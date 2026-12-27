extends RefCounted
## Authored voxel anatomy, with explicit directions instead of treating every
## detail as an upright cone. End pieces belong to their moving limb socket.
const Surface = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
const SkinStyle = preload("res://creatures/editor/creature_skin_style.gd")
const Rig = preload("res://creatures/runtime/creature_limb_rig.gd")
const JointProfile = preload("res://creatures/editor/creature_joint_profile.gd")
const FinGeometry = preload("res://creatures/editor/creature_fin_geometry.gd")
const EarGeometry = preload("res://creatures/editor/creature_ear_geometry.gd")
const WingGeometry = preload("res://creatures/editor/creature_wing_geometry.gd")
const OrnamentGeometry = preload("res://creatures/editor/creature_ornament_geometry.gd")
const MouthGeometry = preload("res://creatures/editor/creature_mouth_geometry.gd")
const HandGeometry = preload("res://creatures/editor/creature_hand_geometry.gd")
const TailGeometry = preload("res://creatures/editor/creature_tail_geometry.gd")
const FootGeometry = preload("res://creatures/editor/creature_foot_geometry.gd")
const Revisions = preload("res://creatures/catalog/creature_part_revisions.gd")


# Walk the same recipes on a detached, owner-thread root. Collect only
# dimensions for the voxel worker, never scene objects or material resources.
class PrimitivePlan extends Node3D:
	var requests: Dictionary = {}
	func collect(size: Vector3, kind: String = "ellipsoid") -> void:
		Surface.Voxels.request_primitive(requests, size, kind)


static func missing_primitives(blueprint: Dictionary, ears: Dictionary = {}) -> Dictionary:
	var plan := PrimitivePlan.new()
	blueprint = Surface.WildForm.model(blueprint)
	for part: Dictionary in blueprint.get("parts", []):
		var definition := Surface.Parts.get_part(str(part.get("part_id", "")))
		if part.get("category") == "ears":
			var palette := Surface.colors(blueprint)
			EarGeometry.capture(ears, definition.id, palette[0], palette[1], Blueprint.get_part_shape(part))
		build(plan, definition, part, blueprint, true)
	var requests := plan.requests
	plan.free()
	return requests


# A standalone catalog part keeps the authored revision palette. The
# assembled model explicitly opts in to matching the body's natural coat.
static func build(root: Node3D, definition: Dictionary, placement: Dictionary, blueprint: Dictionary, on_creature: bool = false) -> void:
	var resolved: Dictionary = Revisions.resolve(str(definition.get("id", "")), placement)
	if resolved.is_empty(): return
	root.set_meta("part_shape", Blueprint.get_part_shape(placement))
	root.set_meta("skin_blueprint", blueprint)
	var id: String = resolved.geometry_id
	var revision: int = resolved.geometry_revision
	root.set_meta("geometry_id", id)
	root.set_meta("geometry_revision", revision)
	var category: String = str(placement["category"])
	if root is PrimitivePlan and (category in ["fins", "ears", "wings"] or not OrnamentGeometry.Catalog.get_profile(id, revision).is_empty() or (category in ["mouth", "head"] and revision == 2)):
		return
	var palette := Surface.colors(blueprint, on_creature)
	var natural := on_creature and Surface.river_coat(blueprint)
	var skin: Color = palette[0]
	var accent: Color = palette[1]
	var horn: Color = SkinStyle.color(blueprint, "horn_color", Color("e3d5b0"))
	if category == "fins":
		root.set_meta("part_articulation", FinGeometry.articulation(id, revision))
		var surfaces: Array[ArrayMesh] = FinGeometry.meshes(id, skin, accent, Blueprint.get_part_shape(placement), float(root.get_meta("creature_part_side", 1.0)), revision)
		for index in range(surfaces.size()):
			var surface := MeshInstance3D.new()
			surface.name = "FinSocket" if index == 0 else "FinSurface"
			surface.mesh = surfaces[index]
			surface.material_override = Surface.material(Color.WHITE, true, blueprint)
			root.add_child(surface)
		return
	if category == "ears":
		root.set_meta("part_articulation", EarGeometry.articulation(id, revision))
		var surfaces: Array[ArrayMesh] = EarGeometry.meshes(id, skin, accent, Blueprint.get_part_shape(placement), float(root.get_meta("creature_part_side", 1.0)), revision)
		for index in range(surfaces.size()):
			var surface := MeshInstance3D.new()
			surface.name = "EarSocket" if index == 0 else "EarSurface"
			surface.mesh = surfaces[index]
			surface.material_override = Surface.material(Color.WHITE, true, blueprint)
			root.add_child(surface)
		return
	if category == "wings":
		root.set_meta("part_articulation", WingGeometry.articulation(id))
		var surfaces: Array[ArrayMesh] = WingGeometry.meshes(id, skin, accent, Blueprint.get_part_shape(placement), float(root.get_meta("creature_part_side", 1.0)), revision)
		for index in range(surfaces.size()):
			var surface := MeshInstance3D.new()
			surface.name = "WingSocket" if index == 0 else "WingSurface"
			surface.mesh = surfaces[index]
			surface.material_override = Surface.material(Color.WHITE, true, blueprint)
			root.add_child(surface)
		return
	if not OrnamentGeometry.Catalog.get_profile(id, revision).is_empty():
		var surface := MeshInstance3D.new()
		surface.name = "OrnamentSurface"
		surface.mesh = OrnamentGeometry.mesh(id, skin, accent, horn, Blueprint.get_part_shape(placement), float(root.get_meta("creature_part_side", 1.0)))
		surface.material_override = Surface.material(Color.WHITE, true, blueprint)
		root.add_child(surface)
		return
	match category:
		"legs", "arms":
			_limb(root, id, placement, blueprint, palette, natural)
		"eyes":
			var size := Vector3(0.25, 0.25, 0.23)
			if id == "eyes_wide":
				size = Vector3(0.34, 0.30, 0.23)
			if id == "eyes_stalks":
				_bone(root, "EyeStalk", Vector3.ZERO, Vector3(0, 0.32, 0), 0.085, skin)
				_eye(root, Vector3(0, 0.34, -0.02), size, blueprint, "StalkEye", palette, natural)
			elif id == "eyes_cluster":
				for index in range(3):
					_eye(root, Vector3(float(index - 1) * 0.13, 0.07 if index != 1 else -0.07, 0), size * 0.64, blueprint, "Eye%d" % index, palette, natural)
			else:
				_eye(root, Vector3.ZERO, size, blueprint, "Eye", palette, natural)
		"mouth", "head":
			root.set_meta("part_articulation", MouthGeometry.articulation(id, revision))
			# Planetary hunters grow paired canines on the upper jaw. The same
			# dimensions are requested by PrimitivePlan before the live build.
			if placement.has("saber_length") and blueprint.get("_wild_rank") == "beast" and blueprint.has("_lineage"):
				var crocodile := id == "mouth_crocodile_snout"
				for side: float in [-1.0,1.0]:
					var start := Vector3((0.23 if crocodile else 0.18)*side,0.035,-0.48 if crocodile else -0.24)
					var tip := start + Vector3(0.07*side,-float(placement.saber_length),-0.09)
					_cone(root,"Canine%d" % int(side),start,tip,0.125,Color("ffe7b0"))
			if revision == 2:
				var coat := Surface.coat_strength(blueprint) if id == "mouth_grazer" else 0.0
				if id == "mouth_grazer" and natural: coat = Blueprint.get_paint_intensity(blueprint)
				var muzzle := skin.lerp(SkinStyle.color(blueprint, "belly_color", skin.lightened(0.4)), 0.95 * coat)
				var surfaces: Array[ArrayMesh] = MouthGeometry.SurfaceV2.meshes(id, muzzle, accent, horn,
						Blueprint.get_part_shape(placement), float(root.get_meta("creature_part_side", 1.0)), coat,
						bool(root.get_meta("catalog_thumbnail", false)))
				for index in range(surfaces.size()):
					var surface := MeshInstance3D.new()
					surface.name = "UpperJawSurface" if index == 0 else "LowerJawSurface"
					surface.mesh = surfaces[index]
					surface.material_override = Surface.material(Color.WHITE, true, blueprint)
					root.add_child(surface)
			elif id not in MouthGeometry.Catalog.LEGACY_IDS:
				for piece: Dictionary in MouthGeometry.recipe(id, skin, accent, horn, revision):
					if piece.kind == "cone":
						_cone(root, piece.name, piece.start, piece.end, piece.width, piece.color)
					else:
						_piece(root, piece.name, piece.position, piece.size, piece.color, piece.skin)
			elif id == "mouth_broad_beak":
				_cone(root, "UpperBeak", Vector3(0, 0.03, 0.04), Vector3(0, 0.0, -0.48), 0.43, horn)
				_cone(root, "LowerBeak", Vector3(0, -0.095, 0.02), Vector3(0, -0.075, -0.39), 0.32, horn.darkened(0.16))
			else:
				if id in ["mouth_grazer", "mouth_filter_snout"] and blueprint.has("_wild_coat"):
					_muzzle(root, id, skin, accent, blueprint)
					return
				var long_snout: bool = id == "mouth_filter_snout"
				var predator: bool = id == "mouth_predator_jaws"
				var length: float = 0.68 if long_snout else 0.38
				_piece(root, "Muzzle", Vector3(0, 0.025, -length * 0.35), Vector3(0.35 if long_snout else 0.60, 0.24, length), skin, true)
				_piece(root, "MouthLine", Vector3(0, -0.085, -length * 0.65), Vector3(0.36 if long_snout else 0.50, 0.035, length * 0.6), Color("23312c"))
				_piece(root, "LowerJaw", Vector3(0, -0.145, -length * 0.4), Vector3(0.36 if long_snout else 0.54, 0.10, length * 0.95), skin.darkened(0.12), true)
				for side: float in [-1.0, 1.0]:
					_piece(root, "Nostril%d" % int(side), Vector3(side * (0.11 if long_snout else 0.18), 0.09, -length * 0.70), Vector3(0.055, 0.045, 0.045), accent.darkened(0.45))
				if predator:
					for index in range(4):
						_cone(root, "Tooth%d" % index, Vector3(float(index) * 0.13 - 0.195, -0.035, -0.28), Vector3(float(index) * 0.13 - 0.195, -0.16, -0.29), 0.075, horn)
		"tail":
			var coat := Surface.coat_strength(blueprint) if id == "tail_balance" else 0.0
			var shape := Blueprint.get_part_shape(placement)
			var brush := smoothstep(1.0, 1.8, shape.x / shape.z) * coat
			for piece: Dictionary in TailGeometry.recipe(id, skin, accent, horn, revision):
				if id == "tail_balance" and natural:
					if piece.name == "TailTip": piece.color = accent
					elif piece.name == "TailPoint": piece.color = Color("ffdfa0")
				if piece.name == "TailPoint" and brush > 0.0:
					piece.color = skin.lerp(SkinStyle.color(blueprint, "belly_color", horn), coat)
					piece.width *= 1.0 + brush * 0.7
				if piece.name == "TailTip" and brush > 0.0:
					# A wide fur brush tapers on both ends. Retain the three
					# original parts and the same socket, hit grid and joint.
					var start := _point(root, piece.start)
					var end := _point(root, piece.end)
					var width: float = piece.width * minf(shape.x, shape.z) * (1.0 + brush * 1.40)
					var tuft_size := Vector3(width, width, start.distance_to(end) + 0.12 * shape.z)
					if root is PrimitivePlan:
						root.collect(tuft_size)
						continue
					var tuft := MeshInstance3D.new()
					tuft.name = piece.name
					tuft.position = (start + end) * 0.5
					tuft.quaternion = Quaternion(Vector3.BACK, (end - start).normalized())
					tuft.mesh = Surface.Voxels.primitive(tuft_size)
					tuft.material_override = Surface.material(skin.lerp(accent, brush * 0.86), true, blueprint)
					root.add_child(tuft)
					continue
				match piece.kind:
					"bone": _bone(root, piece.name, piece.start, piece.end, piece.width, piece.color, piece.skin)
					"cone": _cone(root, piece.name, piece.start, piece.end, piece.width, piece.color)
					"piece": _piece(root, piece.name, piece.position, piece.size, piece.color, piece.skin)
		"horns":
			_piece(root, "HornSocket", Vector3(0, 0.015, 0), Vector3(0.25, 0.10, 0.23), skin, true)
			if id == "horns_antlers":
				_bone(root, "AntlerStem", Vector3.ZERO, Vector3(0.14, 0.46, 0.02), 0.105, horn, false)
				for index in range(3):
					var start := Vector3(0.07 + float(index) * 0.03, 0.18 + float(index) * 0.13, 0.01)
					_cone(root, "AntlerBranch%d" % index, start, start + Vector3(0.19, 0.22, -0.07 - float(index) * 0.02), 0.09, horn)
				_cone(root, "AntlerTip", Vector3(0.14, 0.44, 0.02), Vector3(0.18, 0.75, -0.07), 0.10, horn)
			elif id == "horns_crest":
				for index in range(3):
					_cone(root, "Crest%d" % index, Vector3(0, 0, float(index) * 0.12), Vector3(0, 0.54 - float(index) * 0.08, float(index) * 0.12 - 0.10), 0.17, horn)
			else:
				_bone(root, "HornBase", Vector3.ZERO, Vector3(0, 0.22, -0.03), 0.14, horn, false)
				_cone(root, "HornTip", Vector3(0, 0.18, -0.025), Vector3(0, 0.51, -0.16), 0.15, horn)
		"spikes":
			for index in range(3):
				var base := Vector3(0, 0, float(index - 1) * 0.31)
				_piece(root, "SpikeSocket%d" % index, base, Vector3(0.19, 0.085, 0.21), skin, true)
				var direction := Vector3(0.44, 0.08, -0.05) if id == "spikes_side" else Vector3(0.025, 0.38 + (0.12 if index == 1 else 0), -0.09)
				_cone(root, "Spike%d" % index, base, base + direction, 0.16, horn)
		"plates":
			for index in range(3 if id == "plates_dorsal" else 4):
				var position := Vector3(0, 0.16, float(index - 1) * 0.30) if id == "plates_dorsal" else Vector3(-0.18 if index % 2 == 0 else 0.18, 0.045, -0.18 if index < 2 else 0.18)
				var size := Vector3(0.12, 0.43, 0.30) if id == "plates_dorsal" else Vector3(0.42, 0.19, 0.44)
				_piece(root, "Armor%d" % index, position, size, accent, true)
				_piece(root, "ArmorRidge%d" % index, position + Vector3(0, size.y * 0.27, 0), size * Vector3(0.68, 0.48, 0.80), skin.lightened(0.12), true)
		"decor":
			for index in range(3):
				var position := Vector3(float(index - 1) * 0.16, 0.18 + (0.05 if index == 1 else 0), 0)
				var color: Color = skin.lerp(accent, float(index) * 0.4)
				if id == "decor_crystals":
					_piece(root, "Crystal%d" % index, position, Vector3(0.19, 0.46, 0.19), color, false, "diamond")
				else:
					_piece(root, "Feather%d" % index, position, Vector3(0.11, 0.49, 0.055), color, true)
					_bone(root, "FeatherStem%d" % index, position - Vector3.UP * 0.23, position + Vector3.UP * 0.22, 0.024, horn, false)


static func _muzzle(root: Node3D, id: String, skin: Color, accent: Color, design: Dictionary) -> void:
	var cream := SkinStyle.color(design, "belly_color", skin.lightened(0.34))
	var length := 0.65 if id == "mouth_filter_snout" else 0.42
	var width := 0.34 if id == "mouth_filter_snout" else 0.54
	var nose := accent.lerp(Color("181623"), 0.66)
	_piece(root, "Muzzle", Vector3(0, 0.015, -0.11), Vector3(width, 0.32, 0.43), skin, true)
	_piece(root, "Bridge", Vector3(0, 0.019, -length * 0.54), Vector3(width * 0.84, 0.24, length), skin.lerp(cream, 0.61), true)
	_piece(root, "Nose", Vector3(0, 0.04, -length * 0.94), Vector3(width * 0.64, 0.155, 0.145), nose)
	_piece(root, "MouthLine", Vector3(0, -0.083, -length * 0.65), Vector3(width * 0.67, 0.036, length * 0.60), nose)
	_piece(root, "LowerJaw", Vector3(0, -0.128, -length * 0.43), Vector3(width * 0.75, 0.13, length * 0.94), cream, true)


static func _eye(root: Node3D, position: Vector3, size: Vector3, blueprint: Dictionary, prefix: String, palette: Array[Color], natural: bool) -> void:
	# A dark limbus, recessed iris and one small catchlight stay legible in
	# profile. Preserve all four moving nodes for the existing eyelid solver.
	var iris := SkinStyle.color(blueprint, "eye_color", Color("edab4f"))
	var rim := palette[1].lerp(Color("16121d"), 0.79)
	size *= Vector3(0.82, 0.65, 0.58)
	_piece(root, prefix + "Sclera", position, size, rim)
	_piece(root, prefix + "Iris", position + Vector3(0, 0, -size.z * 0.405), size * Vector3(0.66, 0.72, 0.28), iris)
	_piece(root, prefix + "Pupil", position + Vector3(0, 0, -size.z * 0.52), size * Vector3(0.37, 0.56, 0.15), Color("101422"))
	_piece(root, prefix + "Glint", position + Vector3(-size.x * 0.11, size.y * 0.14, -size.z * 0.612), size * Vector3(0.107, 0.13, 0.09), Color("fffbdf"))
	if prefix == "Eye":
		_piece(root, "Brow", position + Vector3(0, size.y * 0.48, size.z * 0.14), size * Vector3(1.28, 0.37, 1.03), palette[0].lerp(palette[1], 0.40), true)
	if root is PrimitivePlan: return
	var lining := palette[0].darkened(0.22).lerp(palette[1], 1.0 if natural else Surface.coat_strength(blueprint))
	preload("res://creatures/runtime/creature_eye_expression.gd").prepare(root, prefix, lining, blueprint)


static func _limb(root: Node3D, id: String, placement: Dictionary, blueprint: Dictionary, palette: Array[Color], natural: bool) -> void:
	var shape: Vector3 = Blueprint.get_part_shape(placement)
	var side: float = root.get_meta("creature_part_side", 1.0)
	var ankle := JointProfile.rest_vector(id, shape, side)
	var length := -ankle.y
	var width: float = (0.22 if id == "legs_stubby" else 0.15) * shape.x
	var layout: Dictionary = JointProfile.layout(ankle, id, placement.get("joint", {}), side)
	ankle = layout["ankle"]
	var default_end: String = Revisions.default_terminal(id, str(placement["category"]))
	var end_id: String = str(placement.get("end_part_id", ""))
	var resolved: Dictionary = Revisions.resolve(default_end if end_id.is_empty() else end_id, placement, "end_")
	var muscle := blueprint.has("_wild_coat") or Surface.coat_strength(blueprint) > 0.0
	var volume := Vector3(width * 1.43, length * 0.55 + width, width * 1.73)
	if root is PrimitivePlan:
		if muscle: root.collect(volume)
		var middle: Vector3 = layout["knee"]
		root.collect(Vector3(width, middle.length() + width, width), "capsule")
		root.collect(Vector3(width * 0.82, ankle.distance_to(middle) + width * 0.82, width * 0.82), "capsule")
		root.collect(Vector3.ONE * width * 1.16)
		if not resolved.is_empty():
			root.set_meta("part_shape", Blueprint.get_part_shape(placement, "end_shape_scale") * float(placement.get("end_scale", 1.0)))
			_terminal(root, resolved.geometry_id, palette[0], palette[1], resolved.geometry_revision)
		return
	var knee := Node3D.new()
	knee.name = "RuntimeKneePivot"
	knee.position = layout["knee"]
	root.add_child(knee)
	var skin: Color = palette[0]
	var upper: MeshInstance3D = Surface.bone(root, "UpperLimb", Vector3.ZERO, knee.position, width, skin)
	var lower: MeshInstance3D = Surface.bone(knee, "LowerLimb", Vector3.ZERO, ankle - knee.position, width * 0.82, skin.darkened(0.05))
	upper.material_override = Surface.material(skin, true, blueprint)
	if muscle:
		# Follow the upper segment when the shared knee solver bends the leg.
		var haunch := Surface.ellipsoid(upper, "Haunch", Vector3.DOWN * knee.position.length() * 0.24, volume, skin)
		haunch.material_override = upper.material_override
	var socks := Blueprint.get_paint_intensity(blueprint) if natural else Surface.coat_strength(blueprint)
	if blueprint.has("_wild_coat"): socks = 0.84
	var boot := skin.darkened(0.05).lerp(palette[1], socks)
	lower.material_override = Surface.material(boot, true, blueprint)
	var joint: MeshInstance3D = Surface.ellipsoid(root, "Joint", knee.position, Vector3.ONE * width * 1.16, skin)
	joint.material_override = Surface.material(skin, true, blueprint)
	var socket := Node3D.new()
	socket.name = "LimbEnd"
	socket.position = ankle - knee.position
	socket.set_meta("creature_part_side", root.get_meta("creature_part_side", 1.0))
	socket.set_meta("part_shape", Blueprint.get_part_shape(placement, "end_shape_scale") * float(placement.get("end_scale", 1.0)))
	socket.set_meta("skin_blueprint", blueprint)
	knee.add_child(socket)
	if not resolved.is_empty():
		socket.set_meta("geometry_id", resolved.geometry_id)
		socket.set_meta("geometry_revision", resolved.geometry_revision)
		var claw := SkinStyle.color(blueprint, "horn_color", Color("d7cba9"))
		if blueprint.has("_wild_coat") and resolved.geometry_id == "feet_hooves":
			claw = boot.darkened(0.32)
		_terminal(socket, resolved.geometry_id, boot if socks > 0.0 else skin, claw, resolved.geometry_revision)
	var rotation: Vector3 = Blueprint._as_vector3(placement.get("end_rotation", Vector3.ZERO)) * Vector3(1, float(root.get_meta("creature_part_side", 1.0)), float(root.get_meta("creature_part_side", 1.0)))
	Rig.configure(root, upper, lower, knee, joint, socket, width, rotation * PI / 180.0)
	if layout.custom_bend:
		root.get_meta("sculpt_limb_rig").custom_reach = ankle.length()
	root.set_meta("joint_reference_length", layout["reference_length"])


static func _terminal(root: Node3D, id: String, skin: Color, horn: Color, revision: int = 1) -> void:
	if id.begins_with("feet_"):
		for piece: Dictionary in FootGeometry.recipe(id, skin, horn, revision):
			if piece.kind == "cone":
				_cone(root, piece.name, piece.start, piece.end, piece.width, piece.color)
			else:
				_piece(root, piece.name, piece.position, piece.size, piece.color, piece.skin)
	else:
		for piece: Dictionary in HandGeometry.recipe(id, skin, horn, revision):
			match piece.kind:
				"cone": _cone(root, piece.name, piece.start, piece.end, piece.width, piece.color)
				"bone": _bone(root, piece.name, piece.start, piece.end, piece.width, piece.color, piece.skin)
				"piece": _piece(root, piece.name, piece.position, piece.size, piece.color, piece.skin)
		root.set_meta("part_articulation", HandGeometry.articulation(id, revision))


static func _point(root: Node3D, point: Vector3) -> Vector3:
	var result: Vector3 = point * root.get_meta("part_shape", Vector3.ONE)
	result.x *= float(root.get_meta("creature_part_side", 1.0))
	return result


static func _piece(root: Node3D, name: String, position: Vector3, size: Vector3, color: Color, skin: bool = false, kind: String = "ellipsoid") -> MeshInstance3D:
	var dimensions: Vector3 = size * root.get_meta("part_shape", Vector3.ONE)
	if root is PrimitivePlan:
		root.collect(dimensions, kind)
		return null
	var node := MeshInstance3D.new()
	node.name = name
	node.position = _point(root, position)
	node.mesh = Surface.Voxels.primitive(dimensions, kind)
	node.material_override = Surface.material(color, true, root.get_meta("skin_blueprint", {}) if skin else {})
	root.add_child(node)
	return node


static func _bone(root: Node3D, name: String, start: Vector3, end: Vector3, width: float, color: Color, skin: bool = true) -> void:
	var shape: Vector3 = root.get_meta("part_shape", Vector3.ONE)
	var diameter: float = width * minf(shape.x, shape.z)
	var a := _point(root, start)
	var b := _point(root, end)
	if root is PrimitivePlan:
		root.collect(Vector3(diameter, a.distance_to(b) + diameter, diameter), "capsule")
		return
	var node: MeshInstance3D = Surface.bone(root, name, a, b, diameter, color)
	node.material_override = Surface.material(color, true, root.get_meta("skin_blueprint", {}) if skin else {})


static func _cone(root: Node3D, name: String, base: Vector3, tip: Vector3, width: float, color: Color) -> void:
	var start: Vector3 = _point(root, base)
	var end: Vector3 = _point(root, tip)
	var shape: Vector3 = root.get_meta("part_shape", Vector3.ONE)
	var dimensions := Vector3(width * shape.x, start.distance_to(end), width * shape.z)
	if root is PrimitivePlan:
		root.collect(dimensions, "cone")
		return
	var node := MeshInstance3D.new()
	node.name = name
	node.position = (start + end) * 0.5
	node.quaternion = Quaternion(Vector3.UP, (end - start).normalized())
	node.mesh = Surface.Voxels.primitive(dimensions, "cone")
	node.material_override = Surface.material(color, true)
	root.add_child(node)
