extends RefCounted
## Only the use of a building constrains it. Neither size, materials, stats nor
## a particular template are required. The first alternative is the quick add.
const Parts = preload("res://civilization/buildings/building_part_library.gd")

const TYPES: Array[String] = [
	"residential", "commercial", "industrial", "civic", "military", "harbor",
	"market", "smithy",
]
const RULES := {
	"residential": ["body", "door"],
	"commercial": ["body", "delivery"],
	"industrial": ["body", "work"],
	"civic": ["body", "entrance"],
	"military": ["tower"],
	"harbor": ["body", "landing"],
	"market": ["body", "stall"],
	"smithy": ["body", "chimney"],
}
const CHOICES := {
	"door": ["opening_door_wood"],
	"delivery": ["opening_gate", "opening_door_wood"],
	"work": ["utility_workbench", "utility_chimney"],
	"entrance": ["opening_door_wood", "opening_gate"],
	"landing": ["support_pier", "opening_door_wood"],
	"stall": ["decor_awning", "decor_sign"],
	"chimney": ["utility_chimney"],
}
const FOUNDATIONS := {
	"commercial": "mass_long_hall", "industrial": "mass_workshop",
	"civic": "mass_long_hall", "market": "mass_market_wing", "smithy": "mass_workshop",
}


static func checklist(blueprint: Dictionary) -> Array[Dictionary]:
	var kind: String = str(blueprint.get("building", {}).get("type", "residential"))
	var found := {}
	var definitions: Dictionary = Parts._catalogue()
	for i in blueprint.get("parts", []).size():
		var part: Variant = blueprint.parts[i]
		if not part is Dictionary or not str(part.get("missing_part_id", "")).is_empty():
			continue
		var id: String = str(part.get("part_id", ""))
		if not definitions.has(id): continue
		var category: String = definitions[id].category
		if category in [Parts.CATEGORY_MASS, Parts.CATEGORY_TOWER, Parts.CATEGORY_BLOCK]:
			found.get_or_add("body", i)
		if category == Parts.CATEGORY_TOWER: found.get_or_add("tower", i)
		found.get_or_add(id, i)
	var checks: Array[Dictionary] = []
	for rule: String in RULES.get(kind, []):
		var options: Array = CHOICES.get(rule, [rule])
		var target: String = options.front()
		if rule == "body": target = FOUNDATIONS.get(kind, "mass_house_core")
		if rule == "tower": target = "tower_square"
		var index: int = -1
		for option: String in options:
			if found.has(option):
				index = found[option]
				break
		checks.append({"rule": rule, "index": index, "suggestion": target})
	return checks
