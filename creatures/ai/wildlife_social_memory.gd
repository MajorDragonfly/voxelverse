extends RefCounted
## Local familiarity, not player reputation. Keep only the last three successful
## partners by stable ID, never a scene reference or a second save ledger.
const MAX_PARTNERS := 3
const ROUTINES := ["circle", "echo", "trail", "groom"]
var _recent: Array[String] = []
var _bonds: Dictionary = {}
var last := ""

func clear() -> void:
	_recent.clear()
	_bonds.clear()
	last = ""

func visits(id: String) -> int:
	return int(_bonds.get(id, 0))

func remember(id: String, routine: String) -> void:
	if id.is_empty(): return
	last = routine
	_recent.erase(id)
	_recent.append(id)
	_bonds[id] = mini(3, visits(id) + 1)
	if _recent.size() > MAX_PARTNERS:
		_bonds.erase(_recent.pop_front())

func choose(a: Node3D, b: Node3D, family: bool, relaxed: bool) -> String:
	# Both remember the encounter even when a different animal initiates next.
	var other: String = b.social_memory.last
	if relaxed and last != "groom" and other != "groom": return "groom"
	if visits(b.play_key()) > 0 and last == other and not last.is_empty():
		return ROUTINES[(ROUTINES.find(last) + 1) % ROUTINES.size()]
	var seed_sum: int = a.individual_seed + b.individual_seed
	var start := posmod(seed_sum, 3) if family else 0
	for i in ROUTINES.size():
		var routine: String = ROUTINES[(start + i) % ROUTINES.size()]
		if routine != last and routine != other: return routine
	return "circle"
