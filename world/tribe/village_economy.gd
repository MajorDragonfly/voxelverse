extends RefCounted
const PlowBinding = preload("res://world/tribe/field_plow_binding.gd")
const Path = preload("res://world/tribe/local_path_model.gd")
const EquipmentBinding = preload("res://world/tribe/resident_equipment_binding.gd")
const Freight = preload("res://world/tribe/transport/freight_ledger.gd")
## Village-only economy. No species, ownership, taming or animal production here.
const Home = preload("res://world/home_group/home_group_state.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Resources = preload("res://world/tribe/resource_catalog.gd")
const Batch = preload("res://world/tribe/resource_batch.gd")
const MedievalTechnology = preload("res://world/tribe/medieval_technology.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const Energy = preload("res://world/tribe/modern_energy.gd")
const RESOURCES: Array[String] = Resources.IDS
const Areas = preload("res://world/tribe/resource_area_model.gd")
const SCHEMA: int = 11
const LocalSources = Areas.LocalSources
const MAX_PER_KIND: int = 2
const EXTRA: Array[String] = ["water", "fiber", "milk", "eggs", "flint", "ore", "metal"]
const STATIONS: Dictionary = {"well": "water", "forester": "wood", "quarry": "stone", "fiberbed": "fiber", "mine": "ore"}
const PROCESSORS: Dictionary = {"smelter": "smelt", "wind_generator": ""}
const BUILDINGS: Array[String] = ["well", "forester", "quarry", "fiberbed", "mine", "smelter", "wind_generator"]
const COSTS: Dictionary = {"well": {"wood": 3, "stone": 2}, "forester": {"wood": 4, "stone": 1}, "quarry": {"wood": 4, "stone": 2}, "fiberbed": {"wood": 2, "stone": 1}, "mine": {"wood": 6, "stone": 4}, "smelter": {"wood": 6, "stone": 6}, "wind_generator": {"wood": 4, "stone": 4, "metal": 2}}
const INTERVALS: Dictionary = {"water": 5.0, "wood": 12.0, "stone": 15.0, "fiber": 12.0, "ore": 18.0}
const TITLES: Dictionary = Resources.TITLES
const JOBS: Dictionary = {"none": "Ohne Beruf", "provider": "Versorger", "forester": "Holzarbeiter", "mason": "Steinmetz", "weaver": "Fasersammler", "builder": "Baumeister", "milk_carrier": "Milchträger", "keeper": "Tierpfleger", "egg_carrier": "Eierträger", "miner": "Bergarbeiter"}
const JOB_ORDER: Dictionary = {"none": "wait", "provider": "provision", "forester": "wood", "mason": "stone", "weaver": "fiber", "builder": "build", "milk_carrier": "milk", "keeper": "tend", "egg_carrier": "eggs", "miner": "ore"}
const ORDERS: Array[String] = ["flint", "water", "fiber", "milk", "eggs", "ore", "smelt", "laying_site", "drink", "provision", "build", "well", "forester", "quarry", "fiberbed", "mine", "smelter", "wind_generator", "tend"]
const TARGETS: Dictionary = {"flint": 16, "food": 12, "water": 12, "wood": 16, "stone": 16, "fiber": 12, "milk": 12, "eggs": 12, "ore": 12}
const CAPACITY: int = 8
const GARDEN_CAPACITY: int = 8
const CARE_THRESHOLD: float = 55.0
const FULL_THRESHOLD: float = 95.0

static func install(data: Dictionary) -> void:
	data["economy"] = {"schema": SCHEMA, "eggs_received": 0, "eggs_meals": 0, "stations": {}, "clocks": {}, "produced": {}, "incoming": [], "receipts": {}, "drinks": 0, "milk_meals": 0, "milk_received": 0}
	MedievalTechnology.install(data["economy"])
	Industry.install(data["economy"])
	Energy.install(data["economy"])
	for kind: String in EXTRA:
		data["stock"][kind] = 0
	for kind: String in INTERVALS:
		data["economy"]["clocks"][kind] = 0.0
		data["economy"]["produced"][kind] = 0
	for kind: String in ["water", "fiber", "ore"]:
		data["deposits"][kind] = {"id": Ids.scoped("resource", data["home_group_id"], kind), "position": data["anchor"].duplicate(), "remaining": 0}
	for member: Dictionary in data["members"]:
		var hydration: float = float(member.get("hydration", 100.0))
		member.merge({"hydration": 100.0, "profession": "none", "paused_order": "", "task": "", "blocked": false}, true)
		member.hydration = hydration

static func upgrade(data: Dictionary) -> bool:
	var version: int = int(data.get("economy", {}).get("schema", 0))
	if version not in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]: return false
	if data.economy.has("energy") or not data.economy.get("stations") is Dictionary or data.economy.stations.has(Energy.SOURCE): return false
	if version < 7 and data.economy.has("technology") and not MedievalTechnology.empty(data.economy.technology): return false
	if version == 7 and (not data.economy.has("technology") or not MedievalTechnology.upgrade(data)): return false
	# No source is admitted/refilled on migration; old cargo and IDs stay intact.
	if version < 6: data.stock["flint"] = 0
	if version == 1:
		data.economy["eggs_received"] = 0
		data.economy["eggs_meals"] = 0
		data.stock["eggs"] = 0
	# Schema 5 protects area bindings from clients without bounded source search.
	# Migration changes only the version; areas are installed on explicit create.
	# The first workplace keeps its original ID, source and clock. Paid legacy
	# projects remain paid; migration never refills or moves a resource.
	if not data.economy.has("technology"): MedievalTechnology.install(data.economy)
	if version <= 8:
		# M8 migration admits the new identity with empty, inert state only.
		# The player must build the mine before any ore can be produced.
		data.stock["ore"] = 0
		var origin_id: String = Ids.scoped("tribe", str(data["home_group_id"]), "settled")
		var resource_owner: String = str(data["home_group_id"]) if str(data["id"]) == origin_id else str(data["id"])
		data.deposits["ore"] = {"id": Ids.scoped("resource", resource_owner, "ore"), "position": data["anchor"].duplicate(), "remaining": 0}
		data.economy.clocks["ore"] = 0.0
		data.economy.produced["ore"] = 0
		var storage: Variant = data.economy.get("technology", {}).get("storage")
		if storage is Dictionary and not storage.is_empty():
			storage.deliveries["ore"] = 0
			storage.withdrawals["ore"] = 0
	if version <= 9:
		data.stock["metal"] = 0
		Industry.install(data.economy)
		var storage: Variant = data.economy.get("technology", {}).get("storage")
		if storage is Dictionary and not storage.is_empty():
			storage.deliveries["metal"] = 0
			storage.withdrawals["metal"] = 0
	Energy.install(data.economy)
	data.economy.schema = SCHEMA
	return true

static func station_kind(key: String) -> String:
	if key in BUILDINGS: return key
	return key.trim_suffix(":2") if key.ends_with(":2") and key.trim_suffix(":2") in STATIONS else ""

static func next_station(data: Dictionary, kind: String) -> String:
	if kind in PROCESSORS: return kind if not data.economy.stations.has(kind) else ""
	if kind not in STATIONS: return ""
	for index in range(MAX_PER_KIND):
		var key: String = kind if index == 0 else kind + ":2"
		if not data.economy.stations.has(key): return key
	return ""

static func station_key(data: Dictionary, identity: String) -> String:
	for key: String in data.economy.stations:
		if data.economy.stations[key].id == identity: return key
	return ""

static func station_source(data: Dictionary, key: String) -> Dictionary:
	# One shared writer: the original source is retained in deposits; the new
	# instance owns its source next to its position. Callers never copy this view.
	return data.deposits[STATIONS[key]] if key in STATIONS else data.economy.stations.get(key, {})

static func source(data: Dictionary, member: Dictionary, resource: String) -> Dictionary:
	if member.get("resource_area_id", "") != "": return Areas.source_for(data, member, resource)
	if member.get("resource_source_id", "") != "":
		var local: Dictionary = LocalSources.get_source(data, member.resource_source_id)
		return local if local.get("resource_id") == resource else {}
	var key: String = station_key(data, str(member.get("workplace_id", "")))
	if not key.is_empty() and STATIONS.get(station_kind(key)) == resource:
		return station_source(data, key)
	return data.deposits.get(resource, {})

static func remaining(data: Dictionary, resource: String) -> int:
	var total: int = int(data.deposits.get(resource, {}).get("remaining", 0)) + LocalSources.remaining(data, resource)
	for key: String in data.economy.stations:
		if key not in STATIONS and STATIONS.get(station_kind(key)) == resource:
			total += int(data.economy.stations[key].remaining)
	return total

static func station_project(data: Dictionary, kind: String, position: Variant) -> Dictionary:
	var key: String = next_station(data, kind)
	if key.is_empty(): return {}
	var delivered: Dictionary = {}
	for resource: String in COSTS[kind]: delivered[resource] = 0
	return {"kind": kind, "station_key": key, "id": Ids.scoped("workplace", data.id, key),
		"position": position.duplicate(true), "entrance": position.duplicate(true),
		"progress": 0.0, "materials": COSTS[kind].duplicate(), "delivered_materials": delivered}

static func complete_station(data: Dictionary, project: Dictionary) -> void:
	var key: String = str(project.get("station_key", project.kind))
	var site: Dictionary = {"id": Ids.scoped("workplace", data.id, key), "position": project.position.duplicate(true)}
	if key in STATIONS:
		data.deposits[STATIONS[key]].position = project.position.duplicate(true)
	elif key not in PROCESSORS:
		site.merge({"clock": 0.0, "remaining": 0})
	data.economy.stations[key] = site

static func tick(data: Dictionary, delta: float) -> bool:
	if delta <= 0 or not is_finite(delta):
		return false
	var economy: Dictionary = data["economy"]
	var changed: bool = false
	for station: String in economy["stations"]:
		if station_kind(station) in PROCESSORS: continue
		var kind: String = STATIONS[station_kind(station)]
		var deposit: Dictionary = station_source(data, station)
		var clocks: Dictionary = economy.clocks if station in STATIONS else deposit
		var clock_key: String = kind if station in STATIONS else "clock"
		if int(deposit["remaining"]) >= CAPACITY:
			clocks[clock_key] = 0.0
			continue
		clocks[clock_key] = minf(float(INTERVALS[kind]) * CAPACITY, float(clocks[clock_key]) + delta)
		while float(clocks[clock_key]) >= float(INTERVALS[kind]) and int(deposit["remaining"]) < CAPACITY and int(economy.produced[kind]) < 1000000000:
			clocks[clock_key] -= INTERVALS[kind]
			economy["produced"][kind] += 1
			deposit["remaining"] += 1
			changed = true
		if int(deposit["remaining"]) >= CAPACITY or int(economy.produced[kind]) >= 1000000000:
			clocks[clock_key] = 0.0
	return changed

static func carried(data: Dictionary, kind: String) -> int:
	var count: int = 0
	for member: Dictionary in data["members"]:
		count += 1 if member["cargo"] == kind and member.get("construction_id", "") == "" else 0
	return count

static func reserve(data: Dictionary, kind: String) -> int:
	return int(data["stock"].get(kind, 0)) + carried(data, kind) + Freight.amount(data, "held", kind) + recovery_reserved(data, kind) + EquipmentBinding.reserved(data, kind)

static func recovery_reserved(data: Dictionary, kind: String) -> int:
	var project: Variant = data.get("project", {})
	if not project is Dictionary or not project.get("control") is Dictionary or project.control.get("state") != "recovering": return 0
	var delivered: Variant = project.get("delivered_materials", {})
	if not delivered is Dictionary: return 0
	var count: int = int(delivered.get(kind, 0))
	for member: Dictionary in data.members:
		if member.get("construction_id", "") != "" and member.get("cargo") == kind: count += 1
	return count

static func personal_spent(data: Dictionary, kind: String) -> int:
	# Paid items and permanent installations share a single material budget.
	var total: int = EquipmentBinding.reserved(data, kind) + PlowBinding.spent(data, kind) + MedievalTechnology.spent(data, kind) + (Path.paid_stone(data) if kind == "stone" else 0)
	if data.economy.stations.has(Energy.SOURCE):
		total += int(COSTS[Energy.SOURCE].get(kind, 0))
	for item: Dictionary in data.get("resident_equipment", {}).get("items", {}).values():
		total += int(EquipmentBinding.Recipes.definition(str(item.get("recipe_id", ""))).get("inputs", {}).get(kind, 0))
	return total

static func starting_stock(data: Dictionary, kind: String) -> int:
	if kind == "water": return int(data.economy.get("nest_water", 0))
	# The original food deposit remains intact. Legacy villages have no receipt.
	if kind == "food": return 48 + int(data.get("economy", {}).get("nest_food", 0))
	return 48 if kind in ["wood", "stone"] else 0

static func goods(data: Dictionary, kind: String) -> int:
	return int(data["stock"].get(kind, 0)) + carried(data, kind)

static func has_food(data: Dictionary) -> bool:
	return not food_kind(data).is_empty()

static func food_kind(data: Dictionary) -> String:
	for kind: String in Resources.FOODS:
		if int(data.stock.get(kind, 0)) > 0: return kind
	return ""

static func consume(data: Dictionary, kind: String) -> Dictionary:
	var resource: Dictionary = Resources.definition(kind)
	if resource.is_empty() or (resource.nutrition <= 0 and resource.hydration <= 0) or int(data.stock.get(kind, 0)) <= 0: return {}
	data.stock[kind] -= 1
	Resources.add(data.economy, kind, "consumed", 1)
	return resource

static func gather_kind(data: Dictionary, member: Dictionary) -> String:
	var order: String = member["order"]
	if order == "supply":
		return "food"
	if order != "provision":
		return order if order in RESOURCES else ""
	# Persist the selected leg while walking/working; concurrent workers still
	# check the shared target at pickup, so neither food nor water overshoots.
	var task: String = member["task"]
	if task in ["food", "water"] and reserve(data, task) < target(data, task) and int(source(data, member, task)["remaining"]) > 0:
		return task
	var food_ratio: float = float(reserve(data, "food")) / target(data, "food")
	var water_ratio: float = float(reserve(data, "water")) / target(data, "water")
	var choices: Array = ["water", "food"] if water_ratio <= food_ratio else ["food", "water"]
	for kind: String in choices:
		if reserve(data, kind) < target(data, kind) and int(source(data, member, kind)["remaining"]) > 0:
			member["task"] = kind
			return kind
	# After both regular needs, make room for the first new root. A fresh
	# garden can still contain the original 48 wild roots. Recheck at pickup.
	if _first_harvest(data, member):
		member.task = "food"
		return "food"
	member["task"] = ""
	return ""

static func first_harvest_left(data: Dictionary) -> int:
	if int(data.get("garden", 0)) == 0 or int(data.get("grown", 0)) > 0: return 0
	return maxi(0, int(data.deposits.food.remaining) - GARDEN_CAPACITY + 1)

static func _first_harvest(data: Dictionary, member: Dictionary) -> bool:
	if first_harvest_left(data) == 0 or not is_same(source(data, member, "food"), data.deposits.food): return false
	return reserve(data, "food") + pending(data, "food") < int(Resources.definition("food").capacity)

static func target(data: Dictionary, kind: String) -> int:
	return maxi(int(TARGETS[kind]), data["members"].size() * 4) if kind in ["food", "water"] else int(TARGETS[kind])

static func at_target(data: Dictionary, member: Dictionary, kind: String) -> bool:
	var area: Dictionary = Areas.get_area(data, str(member.get("resource_area_id", "")))
	if not area.is_empty(): return reserve(data, kind) >= mini(48, int(area.target))
	if member.order == "provision" and kind == "food" and _first_harvest(data, member): return false
	var limit: int = target(data, kind) if member["order"] in ["supply", "provision"] or member["profession"] != "none" else 48
	return reserve(data, kind) >= limit

static func pending(data: Dictionary, kind: String) -> int:
	# Output of an active batch already owns its six spaces, even if a
	# courier arrives while the smelter is still working.
	if kind == "metal": return Industry.OUTPUT_METAL if Industry.active(data) else 0
	var total: int = 0
	for batch: Dictionary in data.economy.incoming:
		if Batch.resource_id(batch) == kind: total += int(batch.remaining)
	return total

static func pickup(data: Dictionary, kind: String) -> Dictionary:
	for batch: Dictionary in data.economy.incoming:
		if Batch.resource_id(batch) == kind: return batch
	return {}

static func collect(data: Dictionary, member: Dictionary, kind: String) -> bool:
	var batch: Dictionary = pickup(data, kind)
	if batch.is_empty() or member.cargo != "" or at_target(data, member, kind) or Home.distance(member.position, batch.position) > 3.0: return false
	batch.remaining -= 1
	if int(batch.remaining) == 0: data.economy.incoming.erase(batch)
	member.cargo = kind
	member.stage = "return"
	return true

static func milk_pending(data: Dictionary) -> int:
	return pending(data, "milk") # Compatibility API for existing D3/UI/tests.

static func receive_milk(data: Dictionary, value: Dictionary) -> String:
	var batch: Dictionary = Batch.canonical(data, value)
	if batch.is_empty() or batch.resource_id != "milk": return "Ungültige Milchlieferung."
	return receive_batch(data, batch)

static func receive_batch(data: Dictionary, value: Dictionary) -> String:
	# Inbox, receipt and producer acknowledgment share the campaign transaction.
	var batch: Dictionary = Batch.canonical(data, value)
	if batch.is_empty(): return "Ungültiger Ressourcenbatch oder unbekannte Revision."
	var kind: String = batch.resource_id
	if kind == "eggs" and data.economy.schema < 2: return "Eier benötigen das aktuelle Wirtschaftsformat."
	if not Resources.uses_batches(kind): return "Diese Ressource besitzt keinen Produktionsanschluss."
	var receipts: Dictionary = data.economy.receipts
	var identity: String = batch.source_id
	var saved: Dictionary = receipts.get(identity, {})
	var last: Dictionary = Batch.canonical(data, saved)
	if not saved.is_empty() and last.is_empty(): return "Gespeicherter Lieferbeleg ist ungültig."
	if not last.is_empty() and int(batch.sequence) == int(last.sequence):
		return "" if batch == last else "Veränderte Lieferung mit gleicher Nummer."
	if not last.is_empty() and (batch.resource_id != last.resource_id or batch.recipe_id != last.recipe_id or batch.recipe_revision != last.recipe_revision): return "Produktionsquelle hat ihren Vertrag geändert."
	if int(batch.sequence) != int(last.get("sequence", 0)) + 1 or (not receipts.has(identity) and receipts.size() >= 64): return "Lieferung außerhalb der erwarteten Reihenfolge."
	if reserve(data, kind) + pending(data, kind) + int(batch.amount) > int(Resources.definition(kind).capacity): return "Für diese Lieferung fehlt Lagerplatz."
	if Resources.total(data.economy, kind, "received") + int(batch.amount) > 1000000000: return "Produktionsnachweis ist ausgeschöpft."
	Resources.add(data.economy, kind, "received", int(batch.amount))
	receipts[identity] = batch.duplicate(true)
	var incoming: Dictionary = batch.duplicate(true)
	incoming.remaining = int(batch.amount)
	data.economy.incoming.append(incoming)
	return ""

static func has_unsupported_contract(value: Variant) -> bool:
	if not value is Dictionary: return false
	if int(value.get("schema", 0)) not in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, SCHEMA]: return true
	if value.has("industry") and Industry.unsupported(value.industry): return true
	if value.has("energy") and Energy.unsupported(value.energy): return true
	if Areas.unsupported(value) or LocalSources.unsupported(value): return true
	if int(value.get("schema", 0)) < 3 and value.get("stations") is Dictionary:
		for key: Variant in value.stations:
			if key not in STATIONS: return true
	if value.get("freight") is Dictionary and not Freight.supports(value.freight.get("schema")): return true
	if value.has("technology") and (MedievalTechnology.unsupported(value.technology) or (int(value.get("schema", 0)) < 7 and not MedievalTechnology.empty(value.technology))): return true
	if value.get("receipts") is Dictionary:
		for receipt: Variant in value.receipts.values():
			if Batch.unsupported(receipt): return true
	if value.get("incoming") is Array:
		for batch: Variant in value.incoming:
			if Batch.unsupported(batch): return true
	return false

static func validate(data: Dictionary, resource_owner: String = "") -> String:
	if resource_owner.is_empty(): resource_owner = str(data.get("home_group_id", ""))
	var e: Variant = data.get("economy")
	if e is Dictionary and e.has("freight") and not Freight.valid(e.freight): return "Ungültige Lagertransportbilanz."
	if not e is Dictionary or int(e.get("schema", 0)) not in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, SCHEMA]:
		return "Ungültige Dorfwirtschaft."
	# A finite founding receipt is independent of wells and local deposits.
	var origin := Ids.scoped("tribe", str(data.get("home_group_id", "")), "settled")
	if e.has("nest_water") and (not integer(e.nest_water, 1, Home.WATER_CAPACITY) or data.get("id") != origin):
		return "Ungültiger Wasservorrat aus dem Nest."
	if e.has("nest_food") and (not integer(e.nest_food, 1, Home.CAPACITY) or data.get("id") != origin):
		return "Ungültiger Nahrungsvorrat aus dem Nest."
	var local_problem: String = LocalSources.validate(data)
	if not local_problem.is_empty(): return local_problem
	if e.schema < 6 and (data.stock.has("flint") or e.has(LocalSources.FIELD)): return "Örtliche Quellen benötigen Wirtschaftsformat 6."
	if e.schema < 9 and (data.stock.has("ore") or data.deposits.has("ore") or e.clocks.has("ore") or e.produced.has("ore") or e.stations.keys().any(func(key: String) -> bool: return station_kind(key) == "mine")):
		return "Erzgewinnung benötigt Wirtschaftsformat 9."
	if e.schema < 10 and (data.stock.has("metal") or e.has("industry") or e.stations.has("smelter") or data.members.any(func(member: Dictionary) -> bool: return member.get("order") == Industry.ORDER or member.get("paused_order") == Industry.ORDER)):
		return "Metallverarbeitung benötigt Wirtschaftsformat 10."
	if e.schema >= 10:
		var industry_problem: String = Industry.validate(data)
		if not industry_problem.is_empty(): return industry_problem
	if e.schema < 11 and (e.has("energy") or e.stations.has(Energy.SOURCE) or data.get("project", {}).get("kind") == Energy.SOURCE
			or data.members.any(func(member: Dictionary) -> bool: return member.get("order") == Energy.SOURCE or member.get("paused_order") == Energy.SOURCE)):
		return "Energie benötigt Wirtschaftsformat 11."
	if e.schema >= 11:
		var energy_problem: String = Energy.validate(e.get("energy"))
		if not energy_problem.is_empty(): return energy_problem
		if float(e.energy.powered_seconds) > 0.0 and (not e.stations.has(Energy.SOURCE) or not e.stations.has(Energy.WORKPLACE) or int(e.industry.next_batch) == 1):
			return "Energiebilanz ohne Generator oder Schmelzauftrag."
	if e.schema < 7 and e.has("technology") and not MedievalTechnology.empty(e.technology): return "Mittelalterliche Technik benötigt Wirtschaftsformat 7."
	if e.schema >= 7:
		var technology_problem: String = MedievalTechnology.validate_legacy(data) if e.schema == 7 else MedievalTechnology.validate(data)
		if not technology_problem.is_empty(): return technology_problem
	for field in ["stations", "clocks", "produced", "receipts"]:
		if not e.get(field) is Dictionary:
			return "Ungültiger Wirtschaftsvertrag."
	if not integer(e.get("milk_received"), 0, 1000000000) or not integer(e.get("drinks"), 0, 1000000000) or not integer(e.get("milk_meals"), 0, 1000000000):
		return "Ungültiger Verbrauch."
	if e.schema >= 2:
		for counter in ["eggs_received", "eggs_meals"]:
			if not integer(e.get(counter), 0, 1000000000): return "Ungültige Eierbilanz."
	elif data.stock.has("eggs") or e.has("eggs_received") or e.has("eggs_meals"):
		return "Eier benötigen Wirtschaftsformat 2."
	for kind: String in EXTRA:
		if kind == "eggs" and e.schema == 1: continue
		if kind == "flint" and e.schema < 6: continue
		if kind == "ore" and e.schema < 9: continue
		if kind == "metal" and e.schema < 10: continue
		if not integer(data["stock"].get(kind), 0, 48) or reserve(data, kind) + (pending(data, kind) if kind == "metal" else 0) > 48:
			return "Ungültiger Zusatzvorrat."
	for kind: String in INTERVALS:
		if kind == "ore" and e.schema < 9: continue
		if not number(e["clocks"].get(kind), 0, INTERVALS[kind]) or not integer(e["produced"].get(kind), 0, 1000000000):
			return "Ungültiger Rohstofftakt."
		var deposit: Variant = data["deposits"].get(kind)
		if not deposit is Dictionary or deposit.get("id") != Ids.scoped("resource", resource_owner, kind) or not local_point(deposit.get("position"), data["anchor"]) or not integer(deposit.get("remaining"), 0, 48):
			return "Ungültiger Rohstoffplatz."
	for station: String in e["stations"]:
		var site: Variant = e["stations"][station]
		var kind: String = station_kind(station)
		if kind.is_empty() or not site is Dictionary or site.get("id") != Ids.scoped("workplace", data["id"], station) or not local_point(site.get("position"), data["anchor"]) or int(data["tools"]) != 1:
			return "Ungültiger Arbeitsplatz."
		if kind in PROCESSORS:
			if station != kind or site.has("remaining") or site.has("clock"): return "Ungültiger Prozessor."
		elif station not in STATIONS:
			if e.schema < 3 or not e.stations.has(kind) or not integer(site.get("remaining"), 0, CAPACITY) or not number(site.get("clock"), 0, INTERVALS[STATIONS[kind]]): return "Ungültige Arbeitsplatzinstanz."
			var first: Variant = e.stations[kind]
			if not first is Dictionary or not local_point(first.get("position"), data.anchor): return "Ungültiger ursprünglicher Arbeitsplatz."
			if Home.distance(site.position, first.position) < 3.0: return "Arbeitsplätze überlagern sich."
		elif site["position"] != data["deposits"][STATIONS[station]]["position"]:
			return "Arbeitsplatz und Rohstoffquelle widersprechen sich."
		elif site.has("remaining") or site.has("clock"):
			return "Ursprünglicher Arbeitsplatz besitzt bereits eine Rohstoffquelle."
	for kind: String in INTERVALS:
		if kind == "ore" and e.schema < 9: continue
		var initial := starting_stock(data, kind)
		if remaining(data, kind) + goods(data, kind) + personal_spent(data, kind) > initial + int(e.produced[kind]) + LocalSources.initial(data, kind) + Freight.net(data, kind): return "Rohstoff wurde vervielfacht."
		var built: bool = e["stations"].has(STATIONS.find_key(kind))
		if not built and (float(e["clocks"][kind]) != 0 or int(e["produced"][kind]) != 0):
			return "Rohstoffe entstehen erst nach dem Arbeitsplatzbau."
	if e.schema >= 6 and remaining(data, "flint") + goods(data, "flint") > LocalSources.initial(data, "flint") + Freight.net(data, "flint"): return "Feuerstein wurde vervielfacht."
	if e.schema >= 9 and remaining(data, "ore") + goods(data, "ore") + personal_spent(data, "ore") + Industry.ore_spent(data) > int(e.produced.ore) + LocalSources.initial(data, "ore") + Freight.net(data, "ore"): return "Erz wurde vervielfacht."
	if e.schema >= 10 and goods(data, "metal") + personal_spent(data, "metal") > Industry.metal_produced(data) + Freight.net(data, "metal"): return "Metall wurde vervielfacht."
	for member: Dictionary in data["members"]:
		if e.schema < 6 and (member.order == "flint" or member.paused_order == "flint" or member.cargo == "flint"): return "Feuerstein benötigt Wirtschaftsformat 6."
		for field: String in ["workplace_id", "cargo_source_id"]:
			if not member.get(field, "") is String: return "Ungültige Arbeitsplatzzuordnung."
			if member.get(field, "") != "" and e.schema < 3: return "Arbeitsplatzzuordnung benötigt Wirtschaftsformat 3."
		if member.get("workplace_id", "") != "" and station_key(data, member.workplace_id).is_empty(): return "Arbeitsplatz gehört nicht zu dieser Siedlung."
		if member.get("cargo_source_id", "") != "":
			var resource: String = str(LocalSources.get_source(data, member.cargo_source_id).get("resource_id", ""))
			for key: String in e.stations:
				if station_kind(key) in PROCESSORS: continue
				if station_source(data, key).id == member.cargo_source_id: resource = STATIONS[station_kind(key)]
			for key: String in data.deposits:
				if data.deposits[key].id == member.cargo_source_id: resource = key
			if resource.is_empty() or member.cargo != resource or member.get("construction_id", "") != "" or member.get("care_pen_id", "") != "": return "Fracht und Rohstoffquelle widersprechen sich."
		if not number(member.get("hydration"), 0, 100) or member.get("profession") not in JOBS or not member.get("paused_order") is String or (member["paused_order"] != "" and member["paused_order"] not in (["wait", "move", "wood", "stone", "food", "tool", "hut", "tent", "pen", "feed", "garden", "supply", "cultivate", "field_plow"] + ORDERS)) or member.get("task") not in ["", "water", "food"] or not member.get("blocked") is bool:
			return "Ungültiger Beruf oder unterbrochener Auftrag."
		if e.schema == 1 and (member.get("order") in ["eggs", "laying_site"] or member.get("paused_order") in ["eggs", "laying_site"] or member.get("cargo") == "eggs" or member.get("profession") == "egg_carrier"): return "Eierauftrag benötigt Wirtschaftsformat 2."
		if member["paused_order"] != "" and member["order"] != "wait":
			return "Unterbrochener Auftrag wird bereits ausgeführt."
	if not e.get("incoming") is Array or e["incoming"].size() > 48 or e["receipts"].size() > 64:
		return "Ungültiges Milchlieferbuch."
	for identity: Variant in e.receipts:
		var receipt: Dictionary = Batch.canonical(data, e.receipts[identity])
		if not receipt.is_empty() and e.schema == 1 and receipt.resource_id == "eggs": return "Eierbeleg benötigt Wirtschaftsformat 2."
		if receipt.is_empty() or receipt.source_id != identity or e.receipts[identity].has("remaining"):
			return "Ungültiger Ressourcenbeleg."
	var keys: Array[String] = []
	for value: Variant in e.incoming:
		var batch: Dictionary = Batch.canonical(data, value)
		if not batch.is_empty() and e.schema == 1 and batch.resource_id == "eggs": return "Eierlieferung benötigt Wirtschaftsformat 2."
		if batch.is_empty() or not e.receipts.has(batch.source_id) or not integer(value.get("remaining"), 1, int(batch.amount)): return "Ungültige offene Ressourcenlieferung."
		var last: Dictionary = Batch.canonical(data, e.receipts[batch.source_id])
		if int(batch.sequence) > int(last.sequence) or batch.resource_id != last.resource_id or batch.recipe_id != last.recipe_id or batch.recipe_revision != last.recipe_revision: return "Lieferung widerspricht ihrem Produktionsbeleg."
		if int(batch.sequence) == int(last.sequence) and batch != last: return "Offene Lieferung wurde nach Annahme verändert."
		if batch.receipt_id in keys: return "Doppelte offene Ressourcenlieferung."
		keys.append(batch.receipt_id)
	for kind: String in RESOURCES:
		if not Resources.uses_batches(kind): continue
		if kind == "eggs" and pending(data, kind) + goods(data, kind) + Resources.total(e, kind, "consumed") != Resources.total(e, kind, "received") + Freight.net(data, kind): return "Eier wurden verloren oder doppelt gebucht."
		if pending(data, kind) + goods(data, kind) + Resources.total(e, kind, "consumed") > Resources.total(e, kind, "received") + Freight.net(data, kind): return "Ressource wurde vervielfacht."
		if pending(data, kind) + reserve(data, kind) > int(Resources.definition(kind).capacity): return "Ressource überschreitet Lagerkapazität."
	return Areas.validate(data)

static func number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func integer(value: Variant, low: int, high: int) -> bool:
	return number(value, low, high) and float(value) == floorf(float(value))

static func text_id(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length() <= 200

static func local_point(value: Variant, anchor: Variant) -> bool:
	return Home.local_place(value, anchor)
