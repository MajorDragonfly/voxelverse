extends RefCounted
## Each animal keeps a short ordered history on its existing needs or home
## record. Never store active sessions, scene references or player relations.
const MAX_PARTNERS := 3
const ROUTINES := ["circle", "echo", "trail", "groom", "vigil", "mirror", "lesson", "spar"]
const SCHEMA := 1
var _recent: Array[Dictionary] = []
var last: String:
	get: return "" if _recent.is_empty() else _recent.back().routine

func clear() -> void:
	_recent.clear()

func _find(id: String) -> Dictionary:
	for item in _recent:
		if item.id == id: return item
	return {}

func visits(id: String) -> int:
	return int(_find(id).get("visits", 0))

func last_with(id: String) -> String:
	return _find(id).get("routine", "")

func remember(id: String, routine: String) -> void:
	if id.is_empty() or routine not in ROUTINES: return
	var old := _find(id)
	if not old.is_empty(): _recent.erase(old)
	_recent.append({"id": id, "visits": mini(3, int(old.get("visits", 0)) + 1), "routine": routine})
	if _recent.size() > MAX_PARTNERS: _recent.pop_front()

static func _valid(data: Variant, identity: String) -> bool:
	if not data is Dictionary or data.get("schema") != SCHEMA or data.get("owner") != identity: return false
	if not data.get("partners") is Array or data.partners.size() > MAX_PARTNERS: return false
	var seen := {}
	for item in data.partners:
		if not item is Dictionary or not item.get("id") is String or item.id.is_empty() or item.id.length() > 128: return false
		if item.id == identity or seen.has(item.id) or item.get("routine") not in ROUTINES: return false
		var count: Variant = item.get("visits")
		if not (count is int or count is float) or not is_finite(count) or count < 1 or count > 3 or count != floorf(count): return false
		seen[item.id] = true
	return true

func restore(record: Dictionary, identity: String) -> void:
	clear()
	var data: Variant = record.get("playmates")
	if identity.is_empty() or not _valid(data, identity): return
	for item: Dictionary in data.partners:
		_recent.append({"id": item.id, "visits": int(item.visits), "routine": item.routine})

func persist(record: Dictionary, identity: String) -> void:
	if record.is_empty() or identity.is_empty() or _recent.is_empty(): return
	# A missing extension is an old save. Leave unknown or damaged data intact.
	if record.has("playmates") and not _valid(record.playmates, identity): return
	var data := {"schema": SCHEMA, "owner": identity, "partners": _recent.duplicate(true)}
	if _valid(data, identity): record.playmates = data

func familiarity(a: Node3D, b: Node3D) -> int:
	return mini(visits(b.play_key()), b.social_memory.visits(a.play_key()))

func choose(a: Node3D, b: Node3D, family: bool, relaxed: bool) -> String:
	# Continue this particular pair's last activity even if one of them
	# has met another partner in the meantime.
	var other: String = b.social_memory.last
	var previous := last_with(b.play_key())
	var shared := familiarity(a, b)
	if previous == "lesson": return "groom" if relaxed else "trail"
	if previous == "spar": return "groom" if relaxed else "echo"
	if relaxed and previous != "groom" and previous != "vigil": return "groom"
	if shared >= 2 and previous == "groom": return "vigil"
	if shared >= 2 and previous == "vigil": return "mirror"
	if previous == "mirror" and shared > 0: return "circle"
	if shared > 0:
		return ROUTINES[(ROUTINES.find(previous) + 1) % 4]
	var seed_sum: int = a.individual_seed + b.individual_seed
	var start := posmod(seed_sum, 3) if family else 0
	for i in 4:
		var routine: String = ROUTINES[(start + i) % 4]
		if routine != last and routine != other: return routine
	return "circle"
