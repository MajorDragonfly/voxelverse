extends RefCounted
## Body-owned extension: existing campaign readers preserve the complete bodies
## dictionary. No second save file, encounter ledger or campaign schema is used.

const Ids = preload("res://core/campaign/campaign_ids.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const SCHEMA: int = 2
const MEMBER_COUNT: int = 2
const CAPACITY := 2
const PORTION_SIZE := 15.0
const SATIETY_SECONDS := 120.0
# New companions start supplied, just like original village residents.
# A later founding still transfers each companion's actual remaining water.
const INITIAL_HYDRATION := 100.0
const DRINK_THRESHOLD := 60.0
const WATER_CAPACITY := MEMBER_COUNT + 1
const WATER_PORTION := 30.0
const NEST_RADIUS := 6.0
const FIRST_NAMES := ["Koru", "Lumi"]
const ORDERS: Array[String] = ["follow", "wait", "home"]

static func fed(member: Dictionary, elapsed: float) -> bool:
	return float(member.get("fed_until", 0.0)) > elapsed

static func hydration(member: Dictionary) -> float:
	return clampf(float(member.get("hydration", 100.0)), 0.0, 100.0)

static func carried(group: Dictionary) -> int:
	var total := int(group.get("water_load", false))
	for member: Dictionary in group.get("members", []):
		total += int(member.get("water_load", false))
	return total

static func founding_water(group: Dictionary) -> int:
	# Confirmation already requires all three carriers at the nest. A leaf
	# that arrived just before the pause may still await the next 250 ms tick.
	return int(group.get("water_store", 0)) + carried(group)

static func founding_supplies(group: Dictionary) -> Dictionary:
	# Only packed portions are available. Berries already shared are reflected
	# in the residents' satiety, and a pending water trip is not a full leaf.
	return {"food": int(group.get("portions", 0)), "water": founding_water(group)}

static func reserved(group: Dictionary) -> int:
	var total := founding_water(group)
	for member: Dictionary in group.get("members", []):
		total += int(member.get("water_trip", {}).get("fetch", false))
	return total

static func _shore_valid(source: Variant, mode: String, body_id: String, anchor: Variant) -> bool:
	if not source is Dictionary or source.get("kind") not in ["lake", "river"]: return false
	if not place_valid(source.get("bank"), mode, body_id) or not place_valid(source.get("water"), mode, body_id): return false
	if mode == Cube.MODE and (source.bank.radius != anchor.radius or source.water.radius != anchor.radius): return false
	return distance(source.bank, source.water) <= 4.0

static func create(body_id: String, species_id: String, position: Vector3) -> Dictionary:
	var group_id: String = Ids.scoped("group", body_id, species_id + ":home")
	var members: Array = []
	for i in range(MEMBER_COUNT):
		members.append({"id": Ids.scoped("object", group_id, str(i)),
			"name": FIRST_NAMES[i], "order": "wait",
			"hydration": INITIAL_HYDRATION,
			"position": vector_array(position + Vector3(-2.5 if i == 0 else 2.5, 1.0, 2.5))})
	return {"schema": 1, "id": group_id, "body_id": body_id,
		"species_id": species_id, "surface_mode": "legacy_plane_v9",
		"anchor": vector_array(position), "members": members}

static func vector_array(position: Vector3) -> Array:
	return [position.x, position.y, position.z]

static func vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

static func place_valid(value: Variant, mode: String, body_id: String) -> bool:
	if not Space.valid_place(value, mode, body_id): return false
	return mode != Cube.MODE or ((value.get("radius") is float or value.get("radius") is int) and is_finite(float(value.radius)) and float(value.radius) >= 50000.0 and float(value.radius) <= 1.0e10)

static func displacement(a: Variant, b: Variant) -> Vector3:
	if a is Dictionary and b is Dictionary:
		return Cube.local_position(Cube.cartesian(a, a.radius), Cube.cartesian(b, b.radius))
	return vector(a) - vector(b)

static func distance(a: Variant, b: Variant) -> float:
	return displacement(a, b).length()

static func offset_place(value: Variant, local: Vector3) -> Variant:
	if value is Array: return vector_array(vector(value) + local)
	var origin: Array = Cube.cartesian(value, value.radius)
	var delta: Vector3 = Cube.frame(Cube.vector(Cube.direction(value.face, value.u, value.v))) * local
	var result: Dictionary = Cube.from_cartesian(value.body_id, [origin[0] + delta.x, origin[1] + delta.y, origin[2] + delta.z], value.radius)
	result["radius"] = value.radius
	return result

static func place(value: Variant) -> Variant:
	return vector_array(value) if value is Vector3 else value

static func local_offset(anchor: Variant, point: Variant) -> Vector3:
	var delta: Vector3 = displacement(point, anchor)
	if anchor is Dictionary:
		return Cube.frame(Cube.vector(Cube.direction(anchor.face, anchor.u, anchor.v))).inverse() * delta
	return delta

static func local_place(value: Variant, anchor: Variant, limit: float = 22.0) -> bool:
	if anchor is Dictionary:
		if not place_valid(anchor, Cube.MODE, str(anchor.get("body_id", ""))) or not place_valid(value, Cube.MODE, anchor.body_id) or value.radius != anchor.radius: return false
	elif not valid_position(anchor) or not valid_position(value): return false
	return distance(value, anchor) <= limit

static func valid_position(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for number in value:
		if not (number is int or number is float) or not is_finite(float(number)) or absf(float(number)) > 1.0e7:
			return false
	return true

const VALIDATION_MESSAGES := {
	"home.invalid_record": "Der gespeicherte Gruppenstand ist nicht lesbar.",
	"home.unsupported_version": "Diese Gruppenversion wird noch nicht unterstützt. Der gespeicherte Stand bleibt erhalten.",
	"home.radial_surface_required": "Radiales Gruppenformat benötigt eine Kugeloberfläche.",
	"home.surface_mismatch": "Gruppe und aktueller Lebensraum passen nicht zusammen.",
	"home.invalid_anchor": "Der gespeicherte Heimatplatz ist ungültig.",
	"home.invalid_members": "Die gespeicherten Gruppenmitglieder sind ungültig.",
	"home.invalid_member_record": "Ein Gruppenmitglied ist nicht lesbar.",
	"home.invalid_member_order": "Identität oder Befehl eines Gruppenmitglieds ist ungültig.",
	"home.invalid_member_place": "Name oder Standort eines Gruppenmitglieds ist ungültig.",
}

static func validate(value: Variant, body_id: String, species_id: String) -> String:
	# Compatibility diagnostics for SaveService and existing validators.
	return VALIDATION_MESSAGES.get(validation_code(value, body_id, species_id), "")

static func validation_code(value: Variant, body_id: String, species_id: String) -> String:
	if not value is Dictionary:
		return "home.invalid_record"
	if value.get("schema") != 1 and value.get("schema") != SCHEMA:
		return "home.unsupported_version"
	var mode: String = str(value.get("surface_mode", ""))
	if value.schema == SCHEMA and mode != Cube.MODE: return "home.radial_surface_required"
	if value.get("body_id") != body_id or value.get("species_id") != species_id or mode not in ["legacy_plane_v9", Cube.MODE] or (mode == Cube.MODE and value.schema != SCHEMA):
		return "home.surface_mismatch"
	if value.get("id") != Ids.scoped("group", body_id, species_id + ":home") or not place_valid(value.get("anchor"), mode, body_id):
		return "home.invalid_anchor"
	var members: Variant = value.get("members")
	var count: Variant = value.get("portions", 0)
	if not (count is int or count is float) or not is_finite(count) or count < 0 or count > CAPACITY or count != floorf(count):
		return "home.invalid_record"
	if not members is Array or members.size() != MEMBER_COUNT:
		return "home.invalid_members"
	# Optional on existing saves. A reserved leaf becomes cargo only at the bank.
	var stored: Variant = value.get("water_store", 0)
	if not (stored is int or stored is float) or not is_finite(stored) or stored < 0 or stored > WATER_CAPACITY or stored != floorf(stored):
		return "home.invalid_record"
	if not value.get("water_load", false) is bool: return "home.invalid_record"
	if value.has("spring") and not _shore_valid(value.spring, mode, body_id, value.anchor):
		return "home.invalid_record"
	var ids: Array[String] = []
	for i in range(members.size()):
		var member: Variant = members[i]
		if not member is Dictionary:
			return "home.invalid_member_record"
		var expected: String = Ids.scoped("object", str(value["id"]), str(i))
		if member.get("id") != expected or expected in ids or member.get("order") not in ORDERS:
			return "home.invalid_member_order"
		if not member.get("name") is String or member["name"].is_empty() or member["name"].length() > 32 or not place_valid(member.get("position"), mode, body_id):
			return "home.invalid_member_place"
		if member.has("health") and (not (member.health is float or member.health is int) or not is_finite(float(member.health)) or float(member.health) < 0.0 or float(member.health) > 100.0):
			return "home.invalid_member_record"
		var until: Variant = member.get("fed_until", 0.0)
		if not (until is int or until is float) or not is_finite(until) or until < 0.0 or until > 1.0e12:
			return "home.invalid_member_record"
		var water: Variant = member.get("hydration", 100.0)
		if not (water is int or water is float) or not is_finite(water) or water < 0.0 or water > 100.0:
			return "home.invalid_member_record"
		var trip: Variant = member.get("water_trip", {})
		if not member.get("water_load", false) is bool or not trip is Dictionary or not trip.get("fetch", false) is bool:
			return "home.invalid_member_record"
		if not trip.is_empty():
			if not _shore_valid(trip, mode, body_id, value.anchor):
				return "home.invalid_member_record"
			if trip.get("fetch", false) and (member.order != "follow" or member.get("water_load", false)):
				return "home.invalid_member_record"
		ids.append(expected)
	if reserved(value) > WATER_CAPACITY: return "home.invalid_record"
	return ""
