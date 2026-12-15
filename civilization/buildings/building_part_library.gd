extends RefCounted
class_name BuildingPartLibrary

const CATEGORY_BLOCK: String = "block"
const CATEGORY_MASS: String = "mass"
const CATEGORY_ROOF: String = "roof"
const CATEGORY_TOWER: String = "tower"
const CATEGORY_OPENING: String = "opening"
const CATEGORY_BALCONY: String = "balcony"
const CATEGORY_SUPPORT: String = "support"
const CATEGORY_UTILITY: String = "utility"
const CATEGORY_DECOR: String = "decor"

const STONE := Color(0.56, 0.54, 0.49, 1.0)
const LIGHT_STONE := Color(0.72, 0.69, 0.61, 1.0)
const DARK_STONE := Color(0.34, 0.35, 0.34, 1.0)
const TIMBER := Color(0.34, 0.20, 0.11, 1.0)
const PLASTER := Color(0.82, 0.75, 0.62, 1.0)
const ROOF_RED := Color(0.50, 0.20, 0.12, 1.0)
const ROOF_DARK := Color(0.18, 0.22, 0.23, 1.0)
const METAL := Color(0.32, 0.38, 0.39, 1.0)
const GLASS := Color(0.28, 0.58, 0.70, 1.0)
const ACCENT := Color(0.72, 0.48, 0.18, 1.0)


static var _catalog: Dictionary = {}


static func get_categories() -> Array:
	return [
		{"id": CATEGORY_MASS, "name": "Structure"},
		{"id": CATEGORY_ROOF, "name": "Roofs"},
		{"id": CATEGORY_TOWER, "name": "Towers"},
		{"id": CATEGORY_OPENING, "name": "Doors / Windows"},
		{"id": CATEGORY_BALCONY, "name": "Balconies"},
		{"id": CATEGORY_SUPPORT, "name": "Supports"},
		{"id": CATEGORY_UTILITY, "name": "Utility"},
		{"id": CATEGORY_DECOR, "name": "Decor"},
	]


static func get_parts_for_category(category_id: String) -> Array:
	var result: Array = []
	for definition in _catalogue().values():
		if str(definition.get("category", "")) == category_id:
			result.append(definition.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	return result


static func get_part(part_id: String) -> Dictionary:
	return _catalogue().get(part_id, {}).duplicate(true)


static func get_all_parts() -> Dictionary:
	return _catalogue().duplicate(true)


static func _catalogue() -> Dictionary:
	if _catalog.is_empty():
		for definition in _definitions():
			_catalog[definition.id] = definition
	return _catalog


static func get_default_part_id() -> String:
	return "mass_house_core"


static func _definitions() -> Array:
	return [
		_part("block_timber", "Oak", CATEGORY_BLOCK, "Oak building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("965a32")),
		], {"cost": 1}),
		_part("block_plaster", "Plaster", CATEGORY_BLOCK, "Plaster building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("d4c5a5")),
		], {"cost": 1}),
		_part("block_slate", "Slate", CATEGORY_BLOCK, "Slate building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("435667")),
		], {"cost": 1}),
		_part("block_brick", "Brick", CATEGORY_BLOCK, "Brick building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("a14732")),
		], {"cost": 1}),
		_part("block_sandstone", "Sandstone", CATEGORY_BLOCK, "Sandstone building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("c99e6e")),
		], {"cost": 1}),
		_part("block_glass", "Glass", CATEGORY_BLOCK, "Glass building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("4798b4")),
		], {"cost": 1}),
		_part("block_moss", "Moss", CATEGORY_BLOCK, "Moss building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("6f904b")),
		], {"cost": 1}),
		_part("block_basalt", "Basalt", CATEGORY_BLOCK, "Basalt building block.", [
			_box(Vector3(0, .5, 0), Vector3.ONE, Color("414049")),
		], {"cost": 1}),
		_part("mass_house_core", "House Core", CATEGORY_MASS, "Balanced residential volume.", [
			_box(Vector3(0, 1.5, 0), Vector3(4.0, 3.0, 4.0), PLASTER),
			_box(Vector3(0, 0.35, 0), Vector3(4.3, 0.7, 4.3), STONE),
			_box(Vector3(0, .68, 0), Vector3(4.34, .1, 4.34), DARK_STONE),
			_box(Vector3(0, 2.71, 0), Vector3(4.15, .16, 4.15), TIMBER),
		], {"cost": 18, "housing": 8, "defense": 2, "prestige": 1}),
		_part("mass_long_hall", "Long Hall", CATEGORY_MASS, "Wide civic or residential hall.", [
			_box(Vector3(0, 1.6, 0), Vector3(7.0, 3.2, 3.5), PLASTER),
			_box(Vector3(0, 0.35, 0), Vector3(7.3, 0.7, 3.8), STONE),
			_box(Vector3(0, .68, 0), Vector3(7.35, .1, 3.85), DARK_STONE),
			_box(Vector3(0, 2.91, 0), Vector3(7.19, .16, 3.7), TIMBER),
		], {"cost": 28, "housing": 12, "commerce": 2, "prestige": 2}),
		_part("mass_tall_block", "Tall Block", CATEGORY_MASS, "Vertical urban building mass.", [
			_box(Vector3(0, 2.8, 0), Vector3(3.5, 5.6, 3.5), LIGHT_STONE),
			_box(Vector3(0, 0.4, 0), Vector3(3.8, 0.8, 3.8), DARK_STONE),
			_box(Vector3(0, 2.93, 0), Vector3(3.78, .17, 3.78), TIMBER),
			_box(Vector3(0, 5.34, 0), Vector3(3.8, .14, 3.8), METAL),
		], {"cost": 30, "housing": 14, "defense": 3, "prestige": 2}),
		_part("mass_market_wing", "Market Wing", CATEGORY_MASS, "Open commercial side wing.", [
			_box(Vector3(0, 1.4, 0), Vector3(5.0, 2.8, 2.5), TIMBER),
			_box(Vector3(0, 2.55, 0), Vector3(5.3, 0.5, 2.8), PLASTER),
		], {"cost": 20, "commerce": 8, "housing": 2, "prestige": 1}),
		_part("mass_workshop", "Workshop", CATEGORY_MASS, "Industrial production volume.", [
			_box(Vector3(0, 1.6, 0), Vector3(5.5, 3.2, 4.0), DARK_STONE),
			_box(Vector3(0, 3.0, 0), Vector3(5.8, 0.35, 4.3), METAL),
		], {"cost": 27, "industry": 9, "energy": -2, "pollution": 2}),

		_part("roof_gable_red", "Red Gable Roof", CATEGORY_ROOF, "Stepped warm tiled roof.", _gable_roof(4.5, 4.5, ROOF_RED), {"cost": 8, "prestige": 2}),
		_part("roof_gable_dark", "Dark Gable Roof", CATEGORY_ROOF, "Stepped slate-like roof.", _gable_roof(4.5, 4.5, ROOF_DARK), {"cost": 9, "defense": 1, "prestige": 2}),
		_part("roof_flat_garden", "Garden Roof", CATEGORY_ROOF, "Flat planted roof platform.", [
			_box(Vector3(0, 0.12, 0), Vector3(4.5, 0.24, 4.5), DARK_STONE),
			_box(Vector3(0, 0.30, 0), Vector3(4.0, 0.18, 4.0), Color(0.30, 0.52, 0.18, 1.0)),
		], {"cost": 10, "prestige": 3, "housing": 1}),
		_part("roof_pyramid", "Pyramid Roof", CATEGORY_ROOF, "Four-sided stepped roof.", _pyramid_roof(4.2, ROOF_RED), {"cost": 10, "prestige": 3}),
		_part("roof_dome", "Voxel Dome", CATEGORY_ROOF, "Rounded ceremonial roof.", _dome(3.8, LIGHT_STONE), {"cost": 15, "prestige": 7, "defense": 1}),

		_part("tower_square", "Square Tower", CATEGORY_TOWER, "Tall defensive tower.", [
			_box(Vector3(0, 2.8, 0), Vector3(2.5, 5.6, 2.5), STONE),
			_box(Vector3(0, 5.55, 0), Vector3(2.9, 0.45, 2.9), DARK_STONE),
			_box(Vector3(0, .36, 0), Vector3(2.83, .72, 2.83), DARK_STONE),
			_box(Vector3(0, 3.51, 0), Vector3(2.7, .19, 2.7), METAL),
			_box(Vector3(0, 3.72, 0), Vector3(2.8, .23, 2.8), DARK_STONE),
		], {"cost": 26, "defense": 8, "prestige": 4}),
		_part("tower_timber", "Timber Lookout", CATEGORY_TOWER, "Light wooden lookout tower.", [
			_box(Vector3(-0.75, 2.2, -0.75), Vector3(0.3, 4.4, 0.3), TIMBER),
			_box(Vector3(0.75, 2.2, -0.75), Vector3(0.3, 4.4, 0.3), TIMBER),
			_box(Vector3(-0.75, 2.2, 0.75), Vector3(0.3, 4.4, 0.3), TIMBER),
			_box(Vector3(0.75, 2.2, 0.75), Vector3(0.3, 4.4, 0.3), TIMBER),
			_box(Vector3(0, 4.4, 0), Vector3(2.4, 0.5, 2.4), TIMBER),
		], {"cost": 18, "defense": 4, "prestige": 2}),
		_part("tower_roundish", "Octagonal Tower", CATEGORY_TOWER, "Voxel approximation of a round tower.", _roundish_tower(), {"cost": 34, "defense": 9, "prestige": 6}),

		_part("opening_door_wood", "Wood Door", CATEGORY_OPENING, "Heavy wooden entrance.", [
			_box(Vector3(0, 1.0, -.06), Vector3(1.25, 2.0, .32), TIMBER),
			_box(Vector3(-.54, 1, -.23), Vector3(.09, 2, .06), Color("965e30")),
			_box(Vector3(.54, 1, -.23), Vector3(.09, 2, .06), Color("965e30")),
			_box(Vector3(0, 1.92, -.23), Vector3(1.3, .16, .08), Color("965e30")),
			_box(Vector3(-.35, 1.56, -.24), Vector3(.45, .09, .06), METAL),
			_box(Vector3(-.35, .39, -.24), Vector3(.45, .09, .06), METAL),
			_box(Vector3(0.4, 1.0, -0.25), Vector3(0.10, 0.10, 0.10), ACCENT),
		], {"cost": 2, "housing": 1}),
		_part("opening_gate", "City Gate", CATEGORY_OPENING, "Large reinforced gateway.", [
			_box(Vector3(-1.15, 1.7, 0), Vector3(0.45, 3.4, 0.5), STONE),
			_box(Vector3(1.15, 1.7, 0), Vector3(0.45, 3.4, 0.5), STONE),
			_box(Vector3(0, 3.2, 0), Vector3(2.7, 0.5, 0.5), STONE),
		], {"cost": 12, "defense": 5, "prestige": 2}),
		_part("opening_window_small", "Small Window", CATEGORY_OPENING, "Simple glass window.", [
			_box(Vector3(0, 0, 0), Vector3(0.8, 0.95, 0.16), GLASS),
			_box(Vector3(0, 0, -.09), Vector3(.085, 0.95, .08), TIMBER),
			_box(Vector3(0, .07, -.09), Vector3(0.8, .085, .085), TIMBER),
			_box(Vector3(0, -0.475, -.08), Vector3(1.0, .11, .29), TIMBER),
			_box(Vector3(0, 0, 0.05), Vector3(0.10, 1.15, 0.22), TIMBER),
		], {"cost": 2, "housing": 1, "prestige": 1}),
		_part("opening_window_wide", "Wide Window", CATEGORY_OPENING, "Commercial glass opening.", [
			_box(Vector3(0, 0, 0), Vector3(1.8, 1.15, 0.14), GLASS),
			_box(Vector3(0, 0, -.09), Vector3(.085, 1.15, .08), METAL),
			_box(Vector3(0, .07, -.09), Vector3(1.8, .085, .085), METAL),
			_box(Vector3(0, -0.575, -.08), Vector3(2.0, .11, .29), METAL),
			_box(Vector3(0, 0, 0.04), Vector3(0.10, 1.35, 0.20), METAL),
		], {"cost": 4, "commerce": 2, "prestige": 1}),

		_part("balcony_wood", "Wood Balcony", CATEGORY_BALCONY, "Projected timber balcony.", [
			_box(Vector3(0, 0, -0.65), Vector3(2.4, 0.22, 1.3), TIMBER),
			_box(Vector3(-1.05, 0.55, -1.2), Vector3(0.18, 1.1, 0.18), TIMBER),
			_box(Vector3(1.05, 0.55, -1.2), Vector3(0.18, 1.1, 0.18), TIMBER),
			_box(Vector3(0, 1.0, -1.2), Vector3(2.3, 0.16, 0.16), TIMBER),
		], {"cost": 6, "housing": 2, "prestige": 2}),
		_part("balcony_stone", "Stone Balcony", CATEGORY_BALCONY, "Heavy civic balcony.", [
			_box(Vector3(0, 0, -0.65), Vector3(2.6, 0.28, 1.3), LIGHT_STONE),
			_box(Vector3(0, 0.62, -1.2), Vector3(2.6, 0.75, 0.18), STONE),
		], {"cost": 9, "defense": 1, "prestige": 4}),

		_part("support_column_stone", "Stone Column", CATEGORY_SUPPORT, "Vertical stone support.", [
			_box(Vector3(0, 1.5, 0), Vector3(0.55, 3.0, 0.55), LIGHT_STONE),
			_box(Vector3(0, 0.12, 0), Vector3(0.8, 0.24, 0.8), STONE),
			_box(Vector3(0, 2.88, 0), Vector3(0.8, 0.24, 0.8), STONE),
		], {"cost": 4, "defense": 2, "prestige": 1}),
		_part("support_buttress", "Buttress", CATEGORY_SUPPORT, "Stepped exterior support.", [
			_box(Vector3(0, 0.6, 0), Vector3(1.0, 1.2, 1.2), STONE),
			_box(Vector3(0, 1.5, 0.22), Vector3(0.75, 0.8, 0.75), STONE),
			_box(Vector3(0, 2.2, 0.42), Vector3(0.5, 0.7, 0.5), LIGHT_STONE),
		], {"cost": 5, "defense": 3}),
		_part("support_arch", "Arch", CATEGORY_SUPPORT, "Voxel arch for arcades.", _arch(), {"cost": 7, "commerce": 1, "prestige": 2}),

		_part("utility_chimney", "Chimney", CATEGORY_UTILITY, "Production chimney stack.", [
			_box(Vector3(0, 1.8, 0), Vector3(0.8, 3.6, 0.8), Color(0.42, 0.24, 0.15, 1.0)),
			_box(Vector3(0, 2.92, 0), Vector3(.9, .15, .9), Color("a55834")),
			_box(Vector3(0, 3.25, 0), Vector3(.9, .12, .9), Color("b16c4a")),
			_box(Vector3(0, 3.84, 0), Vector3(.66, .05, .66), Color("211c21")),
			_box(Vector3(0, 3.65, 0), Vector3(1.0, 0.35, 1.0), DARK_STONE),
		], {"cost": 6, "industry": 3, "pollution": 2}),
		_part("utility_water_tank", "Water Tank", CATEGORY_UTILITY, "Elevated utility tank.", [
			_box(Vector3(0, 1.0, 0), Vector3(0.25, 2.0, 0.25), METAL),
			_box(Vector3(0, 2.4, 0), Vector3(1.8, 1.2, 1.8), METAL),
		], {"cost": 8, "housing": 1, "industry": 2}),
		_part("utility_antenna", "Antenna", CATEGORY_UTILITY, "Future communication mast.", [
			_box(Vector3(0, 1.6, 0), Vector3(0.16, 3.2, 0.16), METAL),
			_box(Vector3(0, 2.8, 0), Vector3(1.2, 0.12, 0.12), ACCENT),
		], {"cost": 7, "energy": -1, "prestige": 1}),

		_part("support_pier", "Landing stage", CATEGORY_SUPPORT, "A planked walkway with mooring posts.", _pier(), {"cost": 4}),
		_part("utility_workbench", "Workbench", CATEGORY_UTILITY, "Plank worktop with a shelf and tools.", _bench(), {"cost": 3}),
		_part("utility_hearth", "Forge hearth", CATEGORY_UTILITY, "Banked coals inside a brick hearth.", _hearth(), {"cost": 5}),
		_part("decor_lantern", "Wall lantern", CATEGORY_DECOR, "Amber glass on an iron bracket.", [
			_box(Vector3(0, .38, -.2), Vector3(.1, .1, .54), METAL),
			_box(Vector3(0, .24, -.36), Vector3(.07, .27, .07), ACCENT),
			_box(Vector3(0, .08, -.36), Vector3(.38, .08, .38), METAL),
			_box(Vector3(0, -.13, -.36), Vector3(.29, .39, .29), Color("ffb849")),
			_box(Vector3(0, -.35, -.36), Vector3(.36, .07, .36), METAL),
		], {"cost": 1}),
		_part("decor_planter", "Flower box", CATEGORY_DECOR, "A timber trough with foliage and flowers.", _planter(), {"cost": 1}),
		_part("decor_crate", "Cargo crate", CATEGORY_DECOR, "Timber crate held by two iron bands.", [
			_box(Vector3(0, .4, 0), Vector3(1, .8, .8), Color("a96e39")),
			_box(Vector3(-.32, .42, 0), Vector3(.1, .84, .86), METAL),
			_box(Vector3(.32, .42, 0), Vector3(.1, .84, .86), METAL),
			_box(Vector3(0, .72, 0), Vector3(1.05, .09, .83), TIMBER),
		], {"cost": 1}),
		_part("decor_frame", "Timber framing", CATEGORY_DECOR, "Dark corner beams and a cornice for one facade.", [
			_box(Vector3(-1.9, 1.5, 0), Vector3(.21, 3, .24), TIMBER),
			_box(Vector3(1.9, 1.5, 0), Vector3(.21, 3, .24), TIMBER),
			_box(Vector3(0, 2.85, 0), Vector3(4.14, .25, .26), TIMBER),
			_box(Vector3(0, 2.56, 0), Vector3(4.11, .13, .22), Color("956538")),
		], {"cost": 2}),
		_part("decor_sign", "Hanging Sign", CATEGORY_DECOR, "Commercial hanging sign.", [
			_box(Vector3(0, 0.55, 0), Vector3(1.3, 0.9, 0.18), TIMBER),
			_box(Vector3(0, .56, -.095), Vector3(1.12, .68, .06), Color("215954")),
			_box(Vector3(0, .56, -.14), Vector3(.45, .2, .06), ACCENT),
			_box(Vector3(0, .56, -.145), Vector3(.19, .47, .07), ACCENT),
			_box(Vector3(-0.72, 1.05, 0), Vector3(0.12, 0.9, 0.12), TIMBER),
		], {"cost": 2, "commerce": 2, "prestige": 1}),
		_part("decor_awning", "Market Awning", CATEGORY_DECOR, "Bright market canopy.", [
			_box(Vector3(0, 0, -0.6), Vector3(2.6, 0.16, 1.2), Color("ae4231")),
			_box(Vector3(0, -.13, -1.15), Vector3(2.6, .22, .1), Color("963726")),
			_box(Vector3(-.75, -.05, -.62), Vector3(.3, .285, 1.25), Color("e9be78")),
			_box(Vector3(.75, -.05, -.62), Vector3(.3, .285, 1.25), Color("e9be78")),
		], {"cost": 3, "commerce": 3, "prestige": 1}),
		_part("decor_banner", "Banner", CATEGORY_DECOR, "Civic color banner.", [
			_box(Vector3(0, 0.8, 0), Vector3(0.75, 1.6, 0.10), Color(0.22, 0.38, 0.68, 1.0)),
			_box(Vector3(0, 1.65, 0), Vector3(1.0, 0.10, 0.10), METAL),
			_box(Vector3(0, .13, 0), Vector3(.78, .14, .14), ACCENT),
			_box(Vector3(0, 1.03, 0), Vector3(.41, .18, .13), ACCENT),
			_box(Vector3(0, 1.02, 0), Vector3(.17, .46, .14), ACCENT),
		], {"cost": 2, "prestige": 3}),
	]


static func _part(
	id: String,
	name: String,
	category: String,
	description: String,
	geometry: Array,
	stats: Dictionary
) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"category": category,
		"description": description,
		"geometry": geometry,
		"stats": stats,
		"default_scale": Vector3.ONE,
	}


static func _box(position: Vector3, size: Vector3, color: Color) -> Dictionary:
	return {"position": position, "size": size, "color": color}


static func _gable_roof(width: float, depth: float, color: Color) -> Array:
	var boxes: Array = []
	for level in range(5):
		var factor: float = 1.0 - float(level) * 0.17
		boxes.append(_box(
			Vector3(0, float(level) * 0.30, 0),
			Vector3(width * factor, 0.30, depth),
			color.lightened(float(level) * 0.025)
		))
		# Alternating courses of raised slate and recessed end boards.
		for side in [-1, 1]:
			var x: float = side * (width * factor * .5 - .17)
			var z: float = ((level * 3 + side + 5) % 7 - 3) * .54
			boxes.append(_box(Vector3(x, level * .30 + .15, z),
				Vector3(.31, .038, .45), color.lightened(.13)))
			boxes.append(_box(Vector3(x, level * .30 + .15, -z * .65 + .22),
				Vector3(.32, .03, .32), color.darkened(.11)))
			boxes.append(_box(Vector3(0, level * .30 - .07, side * depth * .5),
				Vector3(width * factor, .13, .04), color.darkened(.23)))
	boxes.append(_box(Vector3(0, 1.44, 0), Vector3(.48, .19, depth + .08), color.darkened(.14)))
	return boxes


static func _pyramid_roof(size: float, color: Color) -> Array:
	var boxes: Array = []
	for level in range(6):
		var factor: float = 1.0 - float(level) * 0.15
		boxes.append(_box(
			Vector3(0, float(level) * 0.28, 0),
			Vector3(size * factor, 0.28, size * factor),
			color.lightened(float(level) * 0.02)
		))
		var span: float = size * factor + .054
		boxes.append(_box(Vector3(0, level * .28 - .07, 0), Vector3(span, .11, span), color.darkened(.24)))
	boxes.append(_box(Vector3(0, 1.58, 0), Vector3(.45, .28, .45), ACCENT))
	return boxes


static func _dome(size: float, color: Color) -> Array:
	return [
		_box(Vector3(0, 0.15, 0), Vector3(size, 0.30, size), color),
		_box(Vector3(0, 0.50, 0), Vector3(size * 0.84, 0.40, size * 0.84), color.lightened(0.04)),
		_box(Vector3(0, 0.90, 0), Vector3(size * 0.62, 0.40, size * 0.62), color.lightened(0.08)),
		_box(Vector3(0, 1.25, 0), Vector3(size * 0.35, 0.30, size * 0.35), color.lightened(0.10)),
	]


static func _roundish_tower() -> Array:
	var boxes: Array = []
	boxes.append(_box(Vector3(0, 2.5, 0), Vector3(2.2, 5.0, 2.8), STONE))
	boxes.append(_box(Vector3(0, 2.5, 0), Vector3(2.8, 5.0, 2.2), STONE))
	boxes.append(_box(Vector3(0, 5.1, 0), Vector3(3.0, 0.35, 3.0), DARK_STONE))
	for y in [.49, 3.17, 4.79]:
		boxes.append(_box(Vector3(0, y, 0), Vector3(2.38, .21, 2.96), METAL))
		boxes.append(_box(Vector3(0, y, 0), Vector3(2.96, .20, 2.38), METAL))
	return boxes


static func _arch() -> Array:
	return [
		_box(Vector3(-1.0, 1.5, 0), Vector3(0.45, 3.0, 0.55), STONE),
		_box(Vector3(1.0, 1.5, 0), Vector3(0.45, 3.0, 0.55), STONE),
		_box(Vector3(-0.65, 2.8, 0), Vector3(0.55, 0.45, 0.55), STONE),
		_box(Vector3(0.65, 2.8, 0), Vector3(0.55, 0.45, 0.55), STONE),
		_box(Vector3(0, 3.1, 0), Vector3(0.9, 0.45, 0.55), LIGHT_STONE),
	]


static func _pier() -> Array:
	var boxes: Array = []
	for row in 9:
		boxes.append(_box(Vector3(0, .31, -.15 - row * .33), Vector3(2.75, .2, .322),
			Color("9b643e").lightened(.04 * (row % 3))))
	for x in [-1.18, 1.18]:
		boxes.append(_box(Vector3(x, .15, -1.5), Vector3(.18, .2, 3), TIMBER))
		for z in [-.36, -2.72]:
			boxes.append(_box(Vector3(x, .46, z), Vector3(.25, .92, .25), TIMBER))
			boxes.append(_box(Vector3(x, .78, z), Vector3(.28, .12, .28), ACCENT))
	return boxes


static func _bench() -> Array:
	var boxes: Array = [
		_box(Vector3(0, .86, 0), Vector3(2.2, .18, 1), Color("af7542")),
		_box(Vector3(0, .23, 0), Vector3(2, .1, .83), TIMBER),
		_box(Vector3(.64, 1.02, .13), Vector3(.56, .15, .33), METAL),
		_box(Vector3(-.45, 1, -.13), Vector3(.85, .11, .11), TIMBER),
		_box(Vector3(-.77, 1.08, -.13), Vector3(.19, .23, .53), METAL),
	]
	for x in [-.9, .9]:
		for z in [-.35, .35]:
			boxes.append(_box(Vector3(x, .42, z), Vector3(.18, .84, .18), TIMBER))
	return boxes


static func _hearth() -> Array:
	var boxes: Array = [
		_box(Vector3(0, .39, 0), Vector3(2.1, .78, 1.4), DARK_STONE),
		_box(Vector3(0, 1.14, .5), Vector3(2.08, 1.2, .4), STONE),
		_box(Vector3(0, .82, -.14), Vector3(1.61, .13, .92), Color("e5481c")),
	]
	for x in [-.9, .9]:
		boxes.append(_box(Vector3(x, 1, 0), Vector3(.37, .57, 1.37), STONE))
	for i in 5:
		boxes.append(_box(Vector3(-.56 + i * .28, .94, -.1), Vector3(.23, .25 + .28 * (i % 2), .42),
			Color("ff9c31") if i % 2 else Color("de3913")))
	return boxes


static func _planter() -> Array:
	var boxes: Array = [_box(Vector3(0, 0, -.16), Vector3(1.35, .28, .44), TIMBER)]
	for i in 6:
		var x := -.52 + .21 * i
		boxes.append(_box(Vector3(x, .2, -.19), Vector3(.24, .24, .36), Color("547237").lightened(.07 * (i % 3))))
		boxes.append(_box(Vector3(x, .33, -.22), Vector3(.12, .14, .14), Color("ffbd51") if i % 2 else Color("cc4453")))
	return boxes
