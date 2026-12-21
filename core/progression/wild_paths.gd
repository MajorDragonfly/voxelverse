extends RefCounted
## Compact route ledger, owned and snapshotted by ProgressionService.
## Only completed sites are permanent. A timed attempt is always transient.
const Cube = preload("res://world/space/cube_sphere.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")
const VERSION := 1
const PER_CHAPTER := 4
# Three journeys and two alternative final journeys per chapter. The
# alphabet maps to the field mechanics in wild_trial.gd, not a random roll.
const ROUTES := [
	["PCGDEH", "DAPEHGCS", "CEHGATPM", "HCGPAEHK", "TGDMJSTN"],
	["DCMATGPH", "MEDGPACS", "GATPDHMC", "AMECPHRGI", "SMTGJEDPK"],
	["PELGHMCD", "GKPSLEAG", "SLTPDEHMC", "HPLCGEHPF", "LTSMGJELK"],
	["SGDCJHET", "VSTPEBMGD", "CIMHSGDAV", "SGHVPMEHN", "BJTVDGSBW"],
	["TGJMDENPL", "DBMJCTGSE", "JEPTLSHBT", "MGJHACGPW", "TJBSGTJLN"],
	["ACRMPEHGD", "MGDRACSPH", "ECMKGRDVA", "HRGAMCEAI", "RAMSVDMBW"],
	["HPSCLFSEM", "DGNEHMVPT", "CSLHATJPE", "PHLCGEPLK", "VBLTMEJSN"],
	["DVGSTBHCE", "JMBTSWVGA", "ESVIJGRDM", "HEGMSACVK", "BSVTDJMBW"],
	["LPKTJHEMD", "BGLRMTNEC", "HSWPLVADC", "PLHCAEMLF", "LTGBRSJTN"],
	["GDMIASECTH", "MTCDHRJPSG", "ESRVNGMHBA", "ACEHGRPMCN", "RVDJTMSBGW"],
	["VKHSGETDMC", "SJDVWTBHPL", "HLFPCVJBRG", "CVSMHEAGVK", "BTJVLSDBTW"],
	["MEGNHRJPLC", "DGVJIMSHBP", "CFHBRTVEGA", "HCAERMPLGK", "VJGBMTRDLI"]
]
const AWARDS := [[0,1],[0,3],[2,1],[0,2],[1,3],[0,1],[2,3],[0,2],[1,3],[0,2],[2,3],[1,3]]
# Field notes are optional for a pre-expedition save. Only completed acts
# enter the book. Never persist an actor, a current attempt or a local pose.
const NOTES := ["trail","pace","lead","rest","food","water","young","guard"]
const HELP := ["auto","water","food","rest"]
const MAX_FAMILIES := 64
const STATIONS := "PCGDEHASTMLBJRVKNIFW"
const TOTAL := 12 * PER_CHAPTER
var data: Dictionary = defaults()
var revision := 0
var bonuses := [0,0,0,0]

static func defaults() -> Dictionary:
	return {"version": VERSION, "body": "", "finished": 0, "choices": [], "side": -1, "step": 0,
		"active": false, "target": {}, "attempt": 0, "replay": -1, "seconds": 0.0, "animals": 0}

static func future(value: Variant) -> bool:
	return value is Dictionary and Rules.is_newer_version(value.get("version"), VERSION)

static func route(index: int, side: int = -1) -> String:
	var chapter := floori(index / float(PER_CHAPTER))
	return ROUTES[chapter][index % PER_CHAPTER + maxi(side, 0)]

static func validate(value: Variant) -> bool:
	if not value is Dictionary or not Rules.is_integer(value.get("version"), VERSION, VERSION): return false
	var notes: Variant = value.get("herds", {})
	if not notes is Dictionary or notes.size() > NOTES.size(): return false
	for key in notes:
		if key not in NOTES or not Rules.is_integer(notes[key], 1, 999): return false
	if value.get("herd_request","auto") not in HELP: return false
	var families: Variant = value.get("families",[])
	if not families is Array or families.size()>MAX_FAMILIES: return false
	var ids := {}
	for family in families:
		if not family is Dictionary or family.size()!=2 or not valid_herd(family.get("id")): return false
		if ids.has(family.id) or not family.get("deeds") is Array or family.deeds.is_empty() or family.deeds.size()>NOTES.size()-1: return false
		ids[family.id] = true
		for note in family.deeds:
			if not note is String or note=="trail" or not notes.has(note) or family.deeds.count(note)!=1: return false
	if not value.get("active") is bool or not value.get("body") is String or value.body.length() > 128: return false
	if not value.get("choices") is Array or not value.get("target") is Dictionary: return false
	for key in ["attempt","animals","step","finished"]:
		if not Rules.is_integer(value.get(key), 0, 2147483647): return false
	if not Rules.is_integer(value.get("side"), -1, 1) or not Rules.is_integer(value.get("replay"), -1, TOTAL - 1): return false
	var seconds: Variant = value.get("seconds")
	if not (seconds is int or seconds is float) or not is_finite(seconds) or seconds < 0: return false
	if value.finished > TOTAL or value.choices.size() != floori(value.finished / float(PER_CHAPTER)): return false
	for side in value.choices:
		if not Rules.is_integer(side, 0, 1): return false
	if value.body.is_empty() and (value.finished != 0 or value.active or value.step != 0 or value.side != -1): return false
	if value.replay >= 0 and (value.finished != TOTAL or int(value.replay)%PER_CHAPTER!=3 or value.side < 0): return false
	var index := int(value.replay if value.replay >= 0 else value.finished)
	if index == TOTAL:
		return not value.active and value.side == -1 and value.step == 0 and value.target.is_empty()
	if index % PER_CHAPTER != 3 and value.side != -1: return false
	if index % PER_CHAPTER == 3 and value.side == -1 and (value.active or value.step != 0 or not value.target.is_empty()): return false
	if value.step >= route(index, int(value.side)).length(): return false
	if not value.target.is_empty() and (value.body.is_empty() or not Cube.valid(value.target, value.body) or absf(value.target.height) > 20000.0): return false
	return true

func restore(value: Dictionary) -> void:
	data = value.duplicate(true)
	for key in ["version","attempt","step","finished","side","replay","animals"]:
		data[key] = int(data[key])
	for i in data.choices.size(): data.choices[i] = int(data.choices[i])
	for note in data.get("herds",{}): data.herds[note] = int(data.herds[note])
	_recount()
	revision += 1

func record_herd(note: String) -> bool:
	if note not in NOTES: return false
	if not data.has("herds"): data.herds = {}
	var before := int(data.herds.get(note, 0))
	data.herds[note] = mini(before + 1, 999)
	return before == 0

static func valid_herd(id: Variant) -> bool:
	if not id is String or id.length()!=38 or not id.begins_with("group_"): return false
	for c in id.substr(6):
		if c not in "0123456789abcdef": return false
	return true

func shared(id: String) -> int:
	for family: Dictionary in data.get("families",[]):
		if family.id==id: return family.deeds.size()
	return 0

func remember(id: String, note: String) -> int:
	if not valid_herd(id) or note=="trail" or not data.get("herds",{}).has(note): return shared(id)
	if not data.has("families"): data.families = []
	var list: Array = data.families
	var entry := {"id":id,"deeds":[]}
	for i in list.size():
		if list[i].id==id:
			entry = list.pop_at(i)
			break
	if not entry.deeds.has(note): entry.deeds.append(note)
	list.append(entry)
	if list.size()>MAX_FAMILIES: list.pop_front()
	return entry.deeds.size()

func field_rank() -> int:
	return mini(3, floori(data.get("herds", {}).size() / 2.0))

func _recount() -> void:
	bonuses = [0,0,0,0]
	for i in data.choices.size():
		bonuses[AWARDS[i][data.choices[i]]] += 1

func index() -> int:
	return data.replay if data.replay >= 0 else data.finished

func chapter() -> int:
	return mini(ROUTES.size() - 1, floori(index() / float(PER_CHAPTER)))

func fork() -> bool:
	return index() % PER_CHAPTER == 3 and data.side < 0

func station() -> String:
	if index() == TOTAL or fork(): return ""
	return route(index(), data.side)[data.step]

func begin(body: String, side: int = -1, replay: int = -1) -> bool:
	if body.is_empty() or data.body not in ["",body] or side not in [-1,0,1]: return false
	if data.active: return side == -1 and replay < 0
	if replay >= 0:
		if replay >= TOTAL or data.finished != TOTAL or data.replay >= 0: return false
		if replay % PER_CHAPTER != 3 or side < 0: return false
		data.replay = replay
	if index() == TOTAL or fork() != (side >= 0): return false
	if side >= 0: data.side = side
	data.body = body
	data.active = true
	revision += 1
	return true

func suspend() -> void:
	data.active = false
	revision += 1

func relocate() -> void:
	data.target = {}
	data.attempt = (data.attempt + 1) % 10000
	revision += 1

func complete(expected: int, animal: bool = false) -> String:
	if revision != expected or not data.active or station().is_empty(): return ""
	if animal: data.animals = mini(2147483647, data.animals + 1)
	data.step += 1
	data.attempt = 0
	data.target = {}
	revision += 1
	if data.step < route(index(), data.side).length(): return "station"
	data.step = 0
	var choice: int = data.side
	data.side = -1
	if data.replay >= 0:
		data.replay = -1
		data.active = false
		return "replay"
	data.finished += 1
	if choice != -1:
		data.choices.append(choice)
		_recount()
		data.active = false
		return "ending" if data.finished == TOTAL else "chapter"
	if fork():
		data.active = false
		return "decision"
	return "leg"

func serial() -> int:
	return index() * 997 + (data.side + 1) * 131 + data.step * 43 + data.attempt * 71
