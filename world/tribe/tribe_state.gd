extends RefCounted
## The village owns its original residents, deposits and outstanding work.
## Orders and cargo live in the same save snapshot as stock and construction.
const Home = preload("res://world/home_group/home_group_state.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const Husbandry = preload("res://world/tribe/village_husbandry.gd")
const Construction = preload("res://world/tribe/village_construction.gd")
const Equipment = preload("res://world/tribe/resident_equipment_model.gd")
const Field = preload("res://world/tribe/cultivated_field.gd")
const Path = preload("res://world/tribe/local_path_model.gd")
const Ride = preload("res://world/tribe/riding_order.gd")
const SCHEMA: int = 8
const FIELD_SCHEMA: int = 7
const RADIAL_BASE_SCHEMA: int = 6
const LEGACY_SCHEMA: int = 5
const KINDS: Array[String] = ["wood", "stone", "food"]
const ORDERS: Array[String] = ["wait", "move", "wood", "stone", "food", "tool", "hut", "tent", "pen", "feed", "garden", "supply", "cultivate", "field_plow", Path.KIND]
# Legacy prepaid costs remain the reader contract for unmarked saved projects.
const COSTS: Dictionary = {"tool": {"wood": 3, "stone": 2}, "hut": {"wood": 6, "stone": 3}, "tent": {"wood": 3, "fiber": 2}, "pen": {"wood": 4, "fiber": 2}, "laying_site": {"wood": 4, "fiber": 2}, "garden": {"wood": 4, "stone": 1}}
const WORK: Dictionary = {"tool": 10.0, "hut": 20.0, "tent": 15.0, "pen": 15.0, "laying_site": 15.0, "garden": 15.0, "smelter": 15.0, "wind_generator": 15.0}
const STORAGE: int = 48
const FOOD_TARGET: int = 12
const GROW_SECONDS: float = 20.0
const GARDEN_CAPACITY: int = Economy.GARDEN_CAPACITY

static func order_costs(data: Dictionary) -> Dictionary:
	var current: Dictionary = COSTS.duplicate()
	# Only the supported planar address format keeps new legacy commands.
	# Unknown radial/economy formats must not silently fall back to stone.
	if not data.get("anchor") is Array:
		current.tool = Housing.TOOL_COSTS if data.get("anchor") is Dictionary and int(data.get("economy", {}).get("schema", 0)) in [6, Economy.SCHEMA] else {}
	return current.merged(Economy.COSTS)

static func create(home: Dictionary, campaign: Dictionary, player: Dictionary, sites: Dictionary) -> Dictionary:
	var members: Array = []
	var originals: Array = [{"id": campaign["player_object_id"], "name": "Deine Kreatur", "position": player.get("surface_address", player.get("position"))}]
	originals.append_array(home["members"])
	for original: Dictionary in originals:
		var satiety := 100.0 if Home.fed(original, float(campaign.get("elapsed_seconds", 0.0))) else 75.0
		if members.is_empty(): satiety = clampf(float(player.get("hunger_ratio", 1.0)) * 100.0, 0.0, 100.0)
		var hydration := Home.hydration(original)
		if members.is_empty(): hydration = clampf(float(player.get("thirst_ratio", 1.0)) * 100.0, 0.0, 100.0)
		members.append({"id": original["id"], "name": original["name"], "position": original["position"].duplicate(),
			"order": "wait", "destination": original["position"].duplicate(), "stage": "outbound", "work": 0.0,
			"cargo": "", "hunger": satiety, "hydration": hydration})
	var deposits: Dictionary = {}
	for kind: String in KINDS:
		deposits[kind] = {"id": Ids.scoped("resource", home["id"], kind), "position": sites[kind].duplicate(), "remaining": 48}
	var data: Dictionary = {"schema": RADIAL_BASE_SCHEMA if home.anchor is Dictionary else LEGACY_SCHEMA, "id": Ids.scoped("tribe", home["id"], "settled"), "home_group_id": home["id"],
		"body_id": home["body_id"], "species_id": home["species_id"], "faction_id": campaign["player_faction_id"],
		"anchor": home["anchor"].duplicate(), "members": members, "deposits": deposits,
		"stock": {"wood": 0, "stone": 0, "food": 0}, "tools": 0, "huts": 0,
		"sites": sites["huts"].duplicate(true), "project": {}, "delivered": 0, "meals": 0,
		"garden": 0, "growth": 0.0, "grown": 0}
	Economy.install(data)
	Housing.install(data)
	Husbandry.install(data)
	Equipment.install(data)
	return data

static func upgrade(data: Dictionary) -> bool:
	# Validation precedes migration; never refill old deposits or replace IDs.
	var old: int = int(data.get("schema", 0))
	var target: int = (SCHEMA if data.has(Path.FIELD) else FIELD_SCHEMA if data.has(Field.FIELD) else RADIAL_BASE_SCHEMA) if data.get("anchor") is Dictionary else LEGACY_SCHEMA
	if old == target:
		var economy_changed: bool = Economy.upgrade(data)
		var husbandry_changed: bool = Husbandry.upgrade(data)
		var equipment_changed: bool = Equipment.install(data)
		return economy_changed or husbandry_changed or equipment_changed
	if old < 1 or old > target:
		return false
	if old == 1:
		data.merge({"garden": 0, "growth": 0.0, "grown": 0}, true)
	if old < 3:
		Economy.install(data)
	if old < 4:
		Housing.install(data)
	if old < 5: Husbandry.install(data)
	Economy.upgrade(data)
	Husbandry.upgrade(data)
	Equipment.install(data)
	data["schema"] = target
	return true

static func cargo_count(data: Dictionary, kind: String) -> int:
	var count: int = 0
	for member: Dictionary in data["members"]:
		count += 1 if member["cargo"] == kind and member.get("construction_id", "") == "" else 0
	return count

static func available_storage(data: Dictionary, kind: String) -> int:
	return STORAGE - int(data["stock"][kind]) - cargo_count(data, kind) - Economy.Freight.amount(data, "held", kind) - Economy.recovery_reserved(data, kind) - Equipment.Binding.reserved(data, kind)

static func grow(data: Dictionary, delta: float) -> bool:
	# Simulation time only: no harvest on load, wall clock or while paused.
	if int(data["garden"]) == 0 or int(data["deposits"]["food"]["remaining"]) >= GARDEN_CAPACITY:
		return false
	data["growth"] = float(data["growth"]) + maxf(0.0, delta) * Field.growth_rate(data)
	var changed: bool = false
	while float(data["growth"]) >= GROW_SECONDS and int(data["deposits"]["food"]["remaining"]) < GARDEN_CAPACITY:
		data["growth"] -= GROW_SECONDS
		data["deposits"]["food"]["remaining"] += 1
		data["grown"] += 1
		changed = true
	if int(data["deposits"]["food"]["remaining"]) >= GARDEN_CAPACITY:
		data["growth"] = 0.0
	return changed

static func validate(value: Variant, body: Dictionary, campaign: Dictionary) -> String:
	return _validate(value, body, campaign)

## ARCH-26 instance contract only; the live legacy save still uses validate().
## The collection validator owns cross-settlement identity/ownership checks.
static func validate_settlement(value: Variant, body: Dictionary, campaign: Dictionary, settlement_id: String) -> String:
	if not Economy.text_id(settlement_id): return "Ungültige Siedlungskennung."
	return _validate(value, body, campaign, settlement_id)

static func _validate(value: Variant, body: Dictionary, campaign: Dictionary, settlement_id: String = "") -> String:
	var instanced: bool = not settlement_id.is_empty()
	if not value is Dictionary or not integer(value.get("schema"), 1, SCHEMA):
		return "Nicht unterstützter Stammesstand."
	if body.get("surface_mode") == Home.Cube.MODE and not radial_schema(value.schema): return "Radiales Dorf benötigt Stammesformat 6, 7 oder 8."
	if radial_schema(value.schema) and body.get("surface_mode") != Home.Cube.MODE: return "Radiales Stammesformat benötigt einen Kugelkörper."
	var growing: bool = int(value["schema"]) >= 4
	var expanded: bool = int(value["schema"]) >= 3
	var renewable: bool = int(value["schema"]) >= 2
	if expanded:
		if not value.get("economy") is Dictionary or not value["economy"].get("produced") is Dictionary or not value["economy"].get("stations") is Dictionary:
			return "Ungültiger Wirtschaftsvertrag."
	if renewable and (not integer(value.get("garden"), 0, 1) or not number(value.get("growth"), 0, GROW_SECONDS) or not integer(value.get("grown"), 0, 1000000000)):
		return "Ungültiger Gartenstand."
	if renewable and int(value["garden"]) == 0 and (float(value["growth"]) != 0 or int(value["grown"]) != 0):
		return "Nahrung wächst erst nach dem Gartenbau."
	var home: Variant = body.get("home_group")
	if not Home.validate(home, str(body.get("id", "")), str(campaign.get("player_species_id", ""))).is_empty():
		return "Dem Stamm fehlt seine ursprüngliche Nestgruppe."
	var origin_id: String = Ids.scoped("tribe", home["id"], "settled")
	if value.get("home_group_id") != home["id"] or value.get("id") != (settlement_id if instanced else origin_id) or value.get("body_id") != body["id"] or value.get("species_id") != campaign["player_species_id"] or value.get("faction_id") != campaign["player_faction_id"]:
		return "Stamm und Herkunft stimmen nicht überein."
	if (not instanced and value.get("anchor") != home["anchor"]) or not Home.place_valid(value.get("anchor"), str(home.surface_mode), str(body.id)):
		return "Ungültiger Dorfplatz."
	var members: Variant = value.get("members")
	if not members is Array or members.size() < (1 if instanced else 3) or members.size() > (Housing.MAX_RESIDENTS if growing else 3):
		return "Der Stamm benötigt seine drei ursprünglichen Mitglieder."
	var ids: Array = [campaign["player_object_id"], home["members"][0]["id"], home["members"][1]["id"]]
	for i in range(3, members.size()):
		ids.append(Housing.resident_id(value, i))
	var seen: Dictionary = {}
	for i in range(members.size()):
		var member: Variant = members[i]
		if not member is Dictionary or not Economy.text_id(member.get("id")) or seen.has(member.id) or (not instanced and member.id != ids[i]) or not member.get("name") is String or member["name"].is_empty() or member["name"].length() > 32:
			return "Ungültiges Stammesmitglied."
		seen[member.id] = true
		if not local_point(member.get("position"), value["anchor"]) or not local_point(member.get("destination"), value["anchor"]) or member.get("order") not in (ORDERS + Economy.ORDERS + [Ride.KIND] if expanded else ORDERS) or member.get("stage") not in (["outbound", "return", "meal", "drink"] if expanded else ["outbound", "return", "meal"]) or member.get("cargo") not in ([""] + Economy.RESOURCES if expanded else ["", "wood", "stone", "food"]) or not number(member.get("work"), 0, 4) or not number(member.get("hunger"), 0, 100):
			return "Ungültiger Auftrag oder Zustand eines Bewohners."
		if not growing and member["order"] == "tent":
			return "Zelte benötigen Stammesformat 4."
		if int(value["schema"]) < 5 and (member["order"] in ["pen", "tend"] or member.get("paused_order", "") in ["pen", "tend"] or member.get("profession", "") == "keeper"):
			return "Tierpflege benötigt Stammesformat 5."
		if not renewable and (member["order"] in ["garden", "supply", "cultivate", "field_plow", Path.KIND] or member["stage"] == "meal"):
			return "Versorgungsauftrag benötigt Stammesformat 2."
		if member["stage"] in ["meal", "drink"] and (member["cargo"] != "" or member["order"] == "feed" or (member["order"] == "wait" and not Field.PlowBinding.bound(value, str(member.id)))):
			return "Ungültige Essenspause."
	if not value.get("deposits") is Dictionary or not value.get("stock") is Dictionary:
		return "Ungültige Dorfvorräte."
	# Check the optional receipt before counting it in either material budget.
	if value.get("economy", {}).has("nest_food"):
		if not expanded or value.id != origin_id or not integer(value.economy.nest_food, 1, Home.CAPACITY) or value.economy.nest_food != home.get("portions", 0):
			return "Die übernommene Nahrung stimmt nicht mit dem Nest überein."
	if not instanced and value.get("economy", {}).has("freight"): return "Lagertransporte benötigen zwei Siedlungen."
	if value.get("economy", {}).has("freight") and not Economy.Freight.valid(value.economy.freight): return "Ungültige Lagertransportbilanz."
	var source_problem: String = Economy.LocalSources.validate(value)
	if not source_problem.is_empty(): return source_problem
	for kind: String in KINDS:
		var deposit: Variant = value["deposits"].get(kind)
		var deposit_owner: String = settlement_id if instanced and settlement_id != origin_id else str(home.id)
		if not deposit is Dictionary or deposit.get("id") != Ids.scoped("resource", deposit_owner, kind) or not local_point(deposit.get("position"), value["anchor"]) or not integer(deposit.get("remaining"), 0, 48) or not integer(value["stock"].get(kind), 0, 48):
			return "Ungültiger Materialbestand."
		var carried: int = 0
		for member: Dictionary in members:
			carried += 1 if member["cargo"] == kind else 0
		var produced: int = int(value.get("grown", 0)) if kind == "food" and renewable else 0
		if expanded and kind in ["wood", "stone"]:
			produced = int(value.get("economy", {}).get("produced", {}).get(kind, 0))
		var available := Economy.starting_stock(value, kind) + produced + Economy.LocalSources.withdrawn(value, kind) + Economy.Freight.net(value, kind)
		if int(deposit["remaining"]) + int(value["stock"][kind]) + carried > available or int(value["stock"][kind]) + cargo_count(value, kind) + Economy.Freight.amount(value, "held", kind) + Economy.recovery_reserved(value, kind) + Equipment.Binding.reserved(value, kind) > STORAGE:
			return "Material wurde vervielfacht."
	for key in ["tools", "huts", "delivered", "meals"]:
		if not integer(value.get(key), 0, 1000000000 if renewable else 144):
			return "Ungültiger Dorffortschritt."
	if int(value["tools"]) > 1 or int(value["huts"]) > (Housing.MAX_HOMES if growing else 2) or not value.get("sites") is Array or value["sites"].size() != 2:
		return "Ungültige Dorfgebäude."
	if renewable and int(value["garden"]) == 1 and int(value["tools"]) != 1:
		return "Ein Wurzelgarten benötigt ein Steinwerkzeug."
	for site: Variant in value["sites"]:
		if not local_point(site, value["anchor"]):
			return "Ungültiger Bauplatz."
	var project: Variant = value.get("project")
	if not project is Dictionary:
		return "Ungültige Baustelle."
	if not project.is_empty():
		if project.get("kind") not in (["tool", "hut", "garden", "tent", "pen", "laying_site", "field_plow", Path.KIND] + Economy.BUILDINGS if int(value["schema"]) >= 5 else ["tool", "hut", "garden", "tent"] + Economy.BUILDINGS if growing else ["tool", "hut", "garden"] + Economy.BUILDINGS if expanded else ["tool", "hut", "garden"]) or not number(project.get("progress"), 0, 20):
			return "Ungültiger Baufortschritt."
		if (project["kind"] == "tool" and int(value["tools"]) != 0) or (project["kind"] == "hut" and (int(value["tools"]) != 1 or (not growing and int(value["huts"]) >= 2))):
			return "Baustelle ist bereits abgeschlossen oder ohne Werkzeug."
		if project["kind"] == "garden" and (not renewable or int(value["tools"]) != 1 or int(value["garden"]) != 0):
			return "Ungültiger Gartenbau."
		if expanded and project["kind"] in Economy.BUILDINGS:
			var key: String = str(project.get("station_key", project.kind))
			if int(value["tools"]) != 1 or not local_point(project.get("position"), value["anchor"]) or key != Economy.next_station(value, project.kind):
				return "Ungültige Arbeitsplatzbaustelle."
			if project.has("station_key"):
				if int(value.economy.get("schema", 0)) < 3 or project.get("id") != Ids.scoped("workplace", value.id, key) or project.get("entrance") != project.position: return "Ungültige Arbeitsplatzbaustellenkennung."
				for site: Variant in value.economy.stations.values():
					if not site is Dictionary or not local_point(site.get("position"), value.anchor): return "Ungültiger Arbeitsplatz."
					if Home.distance(project.position, site.position) < 3.0: return "Arbeitsplatzbaustelle überlagert einen bestehenden Platz."
			elif key not in Economy.STATIONS: return "Arbeitsplatzinstanz ohne Baumaterialvertrag."
	var path_problem: String = Path.validate(value)
	if not path_problem.is_empty(): return path_problem
	var field_problem: String = Field.validate(value)
	if not field_problem.is_empty(): return field_problem
	for worker: Dictionary in members:
		if worker.order not in ["cultivate", Path.KIND]: continue
		for animal: Dictionary in body.get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
			if animal.get("handler_id") == worker.id or animal.get("pending", {}).get("actor_id") == worker.id: return "Feldbewohner ist zugleich Tierbetreuer."
		var neighbor: Dictionary = body.get("tribal_neighbor", {})
		if neighbor.get("aid", {}).get("shipments", {}).has(worker.id) or (neighbor.get("barter", {}).get("leg", "") in ["outbound", "inbound", "return_wood", "return_food"] and neighbor.barter.get("carrier") == worker.id): return "Feldbewohner trägt zugleich Nachbarfracht."
	var plow_problem: String = Field.Plow.validate(value, body)
	if not plow_problem.is_empty(): return plow_problem
	var ride_problem := Ride.validate(value, body)
	if not ride_problem.is_empty(): return ride_problem
	var equipment_problem: String = Equipment.validate(value)
	if not equipment_problem.is_empty(): return equipment_problem
	var pending_equipment: Dictionary = Equipment.job(value)
	if not pending_equipment.is_empty():
		for animal: Dictionary in body.get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
			if animal.get("handler_id") == pending_equipment.resident_id or animal.get("pending", {}).get("actor_id") == pending_equipment.resident_id: return "Werkbankbewohner ist zugleich Tierbetreuer."
		if body.get("tribal_neighbor", {}).get("aid", {}).get("shipments", {}).has(pending_equipment.resident_id): return "Werkbankbewohner trägt zugleich Nachbarhilfe."
	var control_problem: String = Construction.validate(value)
	if not control_problem.is_empty(): return control_problem
	if expanded:
		var resource_owner: String = settlement_id if instanced and settlement_id != origin_id else str(home.id)
		if value.economy.has("nest_water") and value.economy.nest_water != Home.founding_water(home):
			return "Die übernommene Wassermenge stimmt nicht mit dem Nest überein."
		var problem: String = Economy.validate(value, resource_owner)
		if not problem.is_empty():
			return problem
	if growing:
		var problem: String = Housing.validate(value)
		if not problem.is_empty():
			return problem
	if int(value["schema"]) >= 5:
		return Husbandry.validate(value)
	return ""

static func number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func integer(value: Variant, low: int, high: int) -> bool:
	return number(value, low, high) and float(value) == floorf(float(value))

static func point(value: Variant) -> bool:
	return Home.place_valid(value, Home.Cube.MODE, str(value.get("body_id", ""))) if value is Dictionary else Home.valid_position(value)

static func local_point(value: Variant, anchor: Variant) -> bool:
	return Home.local_place(value, anchor)

static func radial_schema(value: Variant) -> bool:
	# JSON numbers may arrive as integral floats; compare numerically.
	return value == RADIAL_BASE_SCHEMA or value == FIELD_SCHEMA or value == SCHEMA
