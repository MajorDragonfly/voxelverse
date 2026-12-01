extends RefCounted
## Body-fixed route on the original living planet. Map offsets are east/south
## metres from its canonical spawn, independent of the current floating origin.
const Progress = preload("res://core/onboarding_progress.gd")
const SurfaceMapProjection = preload("res://core/map/surface_map_projection.gd")
const FOREST := Vector2(729.0, 25.0)
const SHORE := Vector2(671.0, 64.0)
const FOREST_RANGE: float = 20.0
const SHORE_RANGE: float = 22.0
const HOME_RANGE: float = 5.0

var projection := SurfaceMapProjection.new()
var body_id: String = ""
var forest: Dictionary = {}
var shore: Dictionary = {}

func configure(body: Dictionary) -> bool:
	var context: Dictionary = body.get("surface_context", {})
	var spawn: Dictionary = context.get("spawn", {})
	if body.get("seed") != Progress.EXPEDITION_SEED or context.get("generation") != "living_planet_v2" \
			or context.get("radius") != 6371000.0 or spawn.get("body_id") != body.get("id") or spawn.get("face") != 0 \
			or spawn.get("u") != 0.0 or not is_equal_approx(float(spawn.get("v", 0.0)), -0.88) \
			or not projection.configure(spawn, float(context.radius)):
		body_id = ""
		return false
	body_id = str(body.id)
	forest = projection.address_at(FOREST)
	shore = projection.address_at(SHORE)
	return true

func target(step: String, body: Dictionary) -> Dictionary:
	if body_id.is_empty() or body.get("id") != body_id: return {}
	match step:
		"forest": return forest
		"water": return shore
		"nest", "home", "tribe": return body.get("home_group", {}).get("anchor", projection.origin)
	return {}

func offset_to(origin: Dictionary, destination: Dictionary) -> Vector2:
	if body_id.is_empty() or destination.is_empty(): return Vector2(INF, INF)
	var a: Vector2 = projection.project(origin)
	var b: Vector2 = projection.project(destination)
	return b - a if a.is_finite() and b.is_finite() else Vector2(INF, INF)

func distance_to(origin: Dictionary, destination: Dictionary) -> float:
	return offset_to(origin, destination).length()

func bearing_key(offset: Vector2, camera_forward: Vector3) -> String:
	var ahead: Vector2 = projection.heading(camera_forward)
	if not offset.is_finite() or ahead.is_zero_approx(): return ""
	var turn: float = ahead.angle_to(offset)
	if absf(turn) <= PI * 0.22: return "DEMO_DIR_AHEAD"
	if absf(turn) >= PI * 0.78: return "DEMO_DIR_BACK"
	return "DEMO_DIR_RIGHT" if turn > 0 else "DEMO_DIR_LEFT"

static func equipped(design: Dictionary, part_id: String) -> bool:
	if part_id.is_empty(): return false
	for field: String in ["body", "paint"]:
		if design.get(field, {}).get("part_id") == part_id: return true
	for item: Dictionary in design.get("parts", []):
		if item.get("part_id") == part_id or item.get("end_part_id") == part_id: return true
	return false
