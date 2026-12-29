extends RefCounted
## Observes M6 work and active simulation. Never produces, consumes or transports.
const Economy = preload("res://world/tribe/village_economy.gd")
const Tribe = preload("res://world/tribe/tribe_state.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")
const SCHEMA: int = 1
const SUPPLY_SECONDS: float = 180.0
const JOBS: Dictionary = {"provider": ["food", "water"], "forester": ["wood"], "mason": ["stone"], "weaver": ["fiber"]}
const SOURCES: Dictionary = {"water": "well", "wood": "forester", "stone": "quarry", "fiber": "fiberbed"}

static func supported(village: Dictionary) -> bool:
	return Rules.is_integer(village.get("schema"), 3, Tribe.SCHEMA) and village.get("economy") is Dictionary and int(village["economy"].get("schema", 0)) in [1, 2, 3, 4, 5, 6, 7, Economy.SCHEMA]

static func create(village: Dictionary) -> Dictionary:
	return {"schema": SCHEMA, "delivery_cursor": int(village["delivered"]), "meal_cursor": int(village["meals"]),
		"drink_cursor": int(village["economy"]["drinks"]), "pending": {}, "jobs": {}, "fed": {}, "drunk": {}, "healthy_seconds": 0.0}

static func observe_work(record: Dictionary, before: Dictionary, after: Dictionary, previous: Dictionary, member: Dictionary) -> bool:
	var original: Dictionary = record.duplicate(true)
	var actor: String = member["id"]
	var cargo: String = previous["cargo"]
	var picked: String = member["cargo"]
	# An entire cycle must be witnessed: work at a renewable workplace, pickup,
	# and later delivery. Legacy cargo and changing professions earn no free work.
	if int(after["delivered"]) >= int(record["delivery_cursor"]) and cargo.is_empty() and not picked.is_empty() and picked in Economy.RESOURCES and not Economy.Resources.uses_batches(picked):
		var profession: String = previous["profession"]
		var assigned: bool = previous.order == picked and not Economy.station_key(before, str(previous.get("workplace_id", ""))).is_empty()
		if JOBS.has(profession) and picked in JOBS[profession] and (previous["order"] == Economy.JOB_ORDER[profession] or assigned) and _renewable(after, picked) and not Economy.LocalSources.entries(after).has(Economy.source(after, member, picked).id) and int(Economy.source(after, member, picked).remaining) == int(Economy.source(before, previous, picked).remaining) - 1:
			record["pending"][actor] = {"resource": picked, "profession": profession, "source_id": Economy.source(after, member, picked).id}
	var sequence: int = int(after["delivered"])
	if sequence == int(before["delivered"]) + 1 and sequence > int(record["delivery_cursor"]) and not cargo.is_empty() and picked.is_empty() and int(after["stock"][cargo]) == int(before["stock"][cargo]) + 1:
		record["delivery_cursor"] = sequence
		var pending: Dictionary = record["pending"].get(actor, {})
		if pending.get("resource", "") == cargo:
			var profession: String = pending["profession"]
			if not record["jobs"].has(profession):
				record["jobs"][profession] = {"units": 0, "workers": {}}
			var job: Dictionary = record["jobs"][profession]
			job["units"] = mini(3, int(job["units"]) + 1)
			job["workers"][actor] = true
		record["pending"].erase(actor)
	var meals: int = int(after["meals"])
	if meals == int(before["meals"]) + 1 and meals > int(record["meal_cursor"]) and _food(after) == _food(before) - 1 and float(member["hunger"]) > float(previous["hunger"]):
		record["meal_cursor"] = meals
		record["fed"][actor] = true
	var drinks: int = int(after["economy"]["drinks"])
	if drinks == int(before["economy"]["drinks"]) + 1 and drinks > int(record["drink_cursor"]) and int(after["stock"]["water"]) == int(before["stock"]["water"]) - 1 and float(member["hydration"]) > float(previous["hydration"]):
		record["drink_cursor"] = drinks
		record["drunk"][actor] = true
	return original != record

## Only for the active simulation's own village. A paid supply window
## cannot change while it stays full and healthy, or empty and unhealthy.
## Even a single unmet need must still reset the live window.
static func supply_unchanged(record: Dictionary, village: Dictionary) -> bool:
	if record.is_empty(): return false
	var seconds := float(record.healthy_seconds)
	if seconds == SUPPLY_SECONDS: return _healthy(village)
	return seconds == 0.0 and record.fed.is_empty() and record.drunk.is_empty() and not _healthy(village)

static func tick(record: Dictionary, village: Dictionary, delta: float) -> bool:
	if not is_finite(delta) or delta <= 0.0:
		return false
	if not _healthy(village):
		var changed: bool = float(record["healthy_seconds"]) > 0.0 or not record["fed"].is_empty() or not record["drunk"].is_empty()
		record["healthy_seconds"] = 0.0
		record["fed"].clear()
		record["drunk"].clear()
		return changed
	var before: float = float(record["healthy_seconds"])
	record["healthy_seconds"] = minf(SUPPLY_SECONDS, before + delta)
	return before != float(record["healthy_seconds"])

static func progress(record: Dictionary, village: Dictionary) -> Dictionary:
	var ready_jobs: int = 0
	var workers: Dictionary = {}
	var deliveries: Dictionary = {}
	var job_details: PackedStringArray = []
	for profession: String in JOBS:
		var job: Dictionary = record.get("jobs", {}).get(profession, {})
		var units: int = int(job.get("units", 0))
		deliveries[profession] = units
		job_details.append("%s %d/3" % [Economy.JOBS[profession], units])
		if units >= 3:
			ready_jobs += 1
			workers.merge(job["workers"])
	var seconds: float = float(record.get("healthy_seconds", 0.0))
	# Founders keep their history at home. Only current residents count
	# toward this settlement's live supply window.
	var fed := 0
	var drunk := 0
	for resident: Dictionary in village.get("members", []):
		if record.get("fed", {}).has(resident.id): fed += 1
		if record.get("drunk", {}).has(resident.id): drunk += 1
	var count: int = village.get("members", []).size()
	var food: int = _food(village) if supported(village) else 0
	var water: int = int(village.get("stock", {}).get("water", 0))
	var maintained := seconds >= SUPPLY_SECONDS and _healthy(village)
	var care := {}
	if maintained and (fed < count or drunk < count):
		care = _care_groups(record, village, food, water)
	return {"supply": {"met": maintained and fed == count and drunk == count and food >= 12 and water >= 6, "care": care,
		"seconds": seconds, "fed": fed, "drunk": drunk, "count": count, "food": food, "water": water, "text": "%d/180 Spielsekunden · gegessen %d/%d · getrunken %d/%d · Nahrung %d/12 · Wasser %d/6" % [mini(180, floori(seconds + 0.001)), fed, count, drunk, count, food, water]},
		"professions": {"met": ready_jobs >= 2 and workers.size() >= 2, "completed": ready_jobs,
			"workers": workers.size(), "deliveries": deliveries, "text": ", ".join(job_details)}}

## New residents may still be missing from the current supply window even
## when the clock is full. Offer only unpaid meals, never a second receipt.
static func _care_groups(record: Dictionary, village: Dictionary, food: int, water: int) -> Dictionary:
	var groups := {"feed": [], "drink": []}
	for member: Dictionary in village.members:
		if member.stage != "outbound" or not member.cargo.is_empty(): continue
		if member.order not in ["wait", "provision", "supply", "food", "water", "wood", "stone", "fiber"]: continue
		if member.order == "wait" and member.get("paused_order", "") != "": continue
		if not record.get("fed", {}).has(member.id) and member.hunger < Economy.FULL_THRESHOLD and groups.feed.size() < food:
			groups.feed.append(member.id)
		if not record.get("drunk", {}).has(member.id) and member.hydration < Economy.FULL_THRESHOLD and groups.drink.size() < water:
			groups.drink.append(member.id)
	return groups

static func _food(village: Dictionary) -> int:
	return int(village["stock"].get("food", 0)) + int(village["stock"].get("milk", 0)) + int(village["stock"].get("eggs", 0))

static func _renewable(village: Dictionary, resource: String) -> bool:
	if resource == "food":
		return int(village.get("garden", 0)) > 0 and int(village.get("grown", 0)) > 0
	return SOURCES.has(resource) and village["economy"]["stations"].has(SOURCES[resource]) and int(village["economy"]["produced"].get(resource, 0)) > 0

static func _healthy(village: Dictionary) -> bool:
	if not supported(village) or not _renewable(village, "food") or not _renewable(village, "water") or _food(village) <= 0 or int(village["stock"]["water"]) <= 0:
		return false
	for member: Dictionary in village["members"]:
		if float(member["hunger"]) < 20.0 or float(member["hydration"]) < 20.0:
			return false
	return not village["members"].is_empty()

static func validate(record: Variant, members: Dictionary) -> String:
	if not record is Dictionary:
		return "Ungültiger Wirtschaftsnachweis."
	if record.is_empty():
		return ""
	if not Rules.is_integer(record.get("schema"), SCHEMA, SCHEMA):
		return "Nicht unterstützte Wirtschaftsnachweisversion."
	for counter: String in ["delivery_cursor", "meal_cursor", "drink_cursor"]:
		if not Rules.is_integer(record.get(counter), 0, 1000000000):
			return "Ungültiger Wirtschaftsereigniszähler."
	var seconds: Variant = record.get("healthy_seconds")
	if not (seconds is int or seconds is float) or not is_finite(float(seconds)) or float(seconds) < 0.0 or float(seconds) > SUPPLY_SECONDS:
		return "Ungültige Versorgungsdauer."
	for key: String in ["fed", "drunk"]:
		if not _workers(record.get(key), members):
			return "Ungültige versorgte Bewohner."
	if not record.get("pending") is Dictionary or record["pending"].size() > members.size() or not record.get("jobs") is Dictionary or record["jobs"].size() > JOBS.size():
		return "Ungültiger Berufsnachweis."
	for actor: Variant in record["pending"]:
		var cargo: Variant = record["pending"][actor]
		if not members.has(actor) or not cargo is Dictionary or not JOBS.has(cargo.get("profession")) or cargo.get("resource") not in JOBS[cargo["profession"]] or not cargo.get("source_id") is String or cargo["source_id"].is_empty() or cargo["source_id"].length() > 256:
			return "Ungültige Berufs-Fracht."
	for profession: Variant in record["jobs"]:
		var job: Variant = record["jobs"][profession]
		if not JOBS.has(profession) or not job is Dictionary or not Rules.is_integer(job.get("units"), 1, 3) or not _workers(job.get("workers"), members) or job["workers"].is_empty():
			return "Ungültige abgeschlossene Berufsarbeit."
	return ""

static func _workers(value: Variant, members: Dictionary) -> bool:
	if not value is Dictionary or value.size() > members.size():
		return false
	for id: Variant in value:
		if not members.has(id) or not value[id] is bool or not value[id]:
			return false
	return true
