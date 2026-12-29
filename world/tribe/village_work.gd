extends RefCounted
## Shared arrived-work rules. State in, state plus committed effects out; no scene,
## physics, UI or autoload dependency. Physical/far arrival belongs to the caller.
const Model = preload("res://world/tribe/tribe_state.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const Focus = preload("res://core/progression/modern_focus.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")

static func effective_order(data: Dictionary, member: Dictionary) -> String:
	return str(data["project"].get("kind", "build")) if member["order"] == "build" else str(member["order"])

static func snapshot(data: Dictionary, member: Dictionary) -> Dictionary:
	# A synchronous before-image for ONE arrived work step, not a durable save
	# or a general rollback. Unchanged branches are shared until observe returns.
	# The step/care/neighbor adapters may change stock and this resident. Building
	# completion can also reset other workers and invalidate all far routes.
	var order: String = effective_order(data, member)
	var building: bool = not data.project.is_empty() and data.project.kind == order \
		and (order in Model.COSTS or order in Economy.BUILDINGS or order in Housing.BUILDS or order == Model.Field.Plow.KIND or order == Model.Path.KIND)
	var recovering: bool = Model.Construction.state(data.project) == "recovering" and member.construction_id != ""
	var before: Dictionary = data.duplicate()
	before.members = data.members.duplicate()
	for index in range(data.members.size()):
		if building or recovering or data.members[index].id == member.id:
			before.members[index] = data.members[index].duplicate(true)
	if Model.Equipment.bound(data, str(member.id)):
		before[Model.Equipment.FIELD] = data[Model.Equipment.FIELD].duplicate(true)
	if (order == "cultivate" or order == Model.Field.Plow.KIND or Model.Field.PlowBinding.bound(data, str(member.id))) and data.has(Model.Field.FIELD):
		before[Model.Field.FIELD] = data[Model.Field.FIELD].duplicate(true)
	if Model.Path.active(data): before[Model.Path.FIELD] = data[Model.Path.FIELD].duplicate(true)
	before.stock = data.stock.duplicate()
	before.economy = data.economy.duplicate()
	if data.economy.has("industry"): before.economy.industry = data.economy.industry.duplicate(true)
	if data.economy.has("energy"): before.economy.energy = data.economy.energy.duplicate(true)
	if data.economy.has(Economy.LocalSources.FIELD):
		before.economy[Economy.LocalSources.FIELD] = data.economy[Economy.LocalSources.FIELD].duplicate(true)
	if member.get("resource_area_id", "") != "":
		# Area selection can address a second station without workplace_id.
		before.economy.stations = data.economy.stations.duplicate(true)
	if order in Economy.RESOURCES or order in ["supply", "provision"]:
		# gather_kind may choose a provider's task; capture must not change it.
		var resource: String = Economy.gather_kind(data, member.duplicate())
		if data.deposits.has(resource):
			before.deposits = data.deposits.duplicate()
			before.deposits[resource] = data.deposits[resource].duplicate()
			var key: String = Economy.station_key(data, str(member.get("workplace_id", "")))
			if not key.is_empty() and key not in Economy.STATIONS:
				before.economy.stations = data.economy.stations.duplicate()
				before.economy.stations[key] = data.economy.stations[key].duplicate()
		elif resource in Economy.RESOURCES:
			# Batch resources have no deposit. Preserve remaining units/removal;
			# receipt payloads themselves are immutable during arrived work.
			before.economy.incoming = data.economy.incoming.duplicate(true)
	if building or member.construction_id != "":
		before.project = data.project.duplicate(true)
	if building:
		before.housing = data.housing.duplicate()
		before.housing.homes = data.housing.homes.duplicate()
		before.economy.stations = data.economy.stations.duplicate()
		if order in Economy.STATIONS:
			var resource: String = Economy.STATIONS[order]
			before.deposits = data.deposits.duplicate()
			before.deposits[resource] = data.deposits[resource].duplicate()
	if building or order == "tend" or member.care_pen_id != "":
		before.husbandry = data.husbandry.duplicate()
		before.husbandry.pens = data.husbandry.pens.duplicate(true)
		for key in ["withdrawn", "delivered", "returned"]:
			before.husbandry[key] = data.husbandry[key].duplicate()
	return before

## An idle resident keeps the wait order until the player explicitly
## requests a break. Do not promise portions already claimed by a trip.
static func waiting_breaks(data: Dictionary, unavailable: Array) -> Dictionary:
	var meals := int(data.stock.food) + int(data.stock.get("milk", 0)) + int(data.stock.get("eggs", 0))
	var drinks := int(data.stock.water)
	var hungry := []
	var thirsty := []
	for member: Dictionary in data.members:
		if member.order == "feed" or member.stage == "meal": meals -= 1
		if member.order == "drink" or member.stage == "drink": drinks -= 1
		if member.id in unavailable or member.order != "wait" or member.stage != "outbound" or member.cargo != "": continue
		if member.get("paused_order", "") != "" or member.get("care_pen_id", "") != "" or member.get("construction_id", "") != "": continue
		if member.hunger < Economy.CARE_THRESHOLD: hungry.append(member)
		if member.hydration < Economy.CARE_THRESHOLD: thirsty.append(member)
	hungry.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.hunger < b.hunger)
	thirsty.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.hydration < b.hydration)
	var groups := {"feed": [], "drink": []}
	for member: Dictionary in hungry.slice(0, maxi(0, meals)): groups.feed.append(member.id)
	for member: Dictionary in thirsty.slice(0, maxi(0, drinks)): groups.drink.append(member.id)
	return groups

## Use a normal needs detour on working residents. It leaves the gathering
## assignment, workplace and pending work in place until the resident returns.
## Idle participants use the existing one-off order and go back to waiting.
static func begin_care(data: Dictionary, kind: String, residents: Array) -> void:
	for member: Dictionary in data.members:
		if member.id not in residents: continue
		if member.order == "wait":
			member.order = kind
		else:
			member.stage = "meal" if kind == "feed" else "drink"
		member.blocked = false

static func prepare(data: Dictionary, member: Dictionary, delta: float) -> void:
	member.hunger = maxf(0.0, float(member.hunger) - delta * 0.08)
	member.hydration = maxf(0.0, float(member.hydration) - delta * 0.06)
	var order: String = effective_order(data, member)
	if member.cargo != "" or order in ["feed", "drink", Model.Ride.KIND] or (order == "wait" and not Model.Field.PlowBinding.active(data, str(member.id))): return
	if member.stage not in ["meal", "drink"]:
		if member.hydration < Economy.CARE_THRESHOLD and int(data.stock.water) > 0: member.stage = "drink"
		elif member.hunger < Economy.CARE_THRESHOLD and Economy.has_food(data): member.stage = "meal"
	elif (member.stage == "meal" and not Economy.has_food(data)) or (member.stage == "drink" and int(data.stock.water) == 0):
		member.stage = "outbound"

static func target(data: Dictionary, member: Dictionary) -> Variant:
	var order: String = effective_order(data, member)
	if order == Model.Path.KIND and Model.Path.active(data) and not Model.Path.bound(data, str(member.id)): return
	if Model.Equipment.bound(data, str(member.id)): return data.anchor
	if order == "wait": return member.position
	if member.construction_id != "": return data.anchor if Model.Construction.state(data.project) == "recovering" else data.project.entrance
	if member.cargo != "" or member.stage in ["meal", "drink"]: return data.anchor
	if order == Industry.ORDER: return Industry.target(data)
	if Economy.Resources.uses_batches(order):
		var batch: Dictionary = Economy.pickup(data, order)
		return batch.position if not batch.is_empty() and not Economy.at_target(data, member, order) else data.anchor
	if order in Economy.RESOURCES or order in ["supply", "provision"]:
		var kind: String = Economy.gather_kind(data, member)
		var source: Dictionary = Economy.source(data, member, kind)
		return source.position if not source.is_empty() and not kind.is_empty() and not Economy.at_target(data, member, kind) else data.anchor
	if Model.Construction.idle(data, member): return member.position
	if Model.Construction.state(data.project) == "recovering" and data.project.get("kind") == order: return Model.Construction.recovery_target(data, member)
	if Housing.material_project(data.project) and data.project.get("kind") == order:
		return data.anchor if Housing.pending(data.project) else data.project.entrance
	if order == "cultivate": return Model.Field.target(data, member)
	if order == "garden": return data.deposits.food.position
	if order in Economy.STATIONS and not data.project.is_empty(): return data.project.position
	if order == "move": return member.destination
	return data.anchor

static func step(data: Dictionary, member: Dictionary, delta: float, rate: float, effects: Array, joint: Dictionary = {}) -> void:
	var order: String = effective_order(data, member)
	if order == Model.Path.KIND and Model.Path.active(data) and not Model.Path.bound(data, str(member.id)): return
	if Model.Field.PlowBinding.bound(data, str(member.id)):
		if Model.Field.PlowBinding.active(data, str(member.id)) and member.stage in ["meal", "drink"]:
			# The runtime physically brings only the handler to the warehouse.
			# A needs interval never also credits a soil sweep.
			if Home.distance(member.position, data.anchor) > 3.0: return
			if member.stage == "meal": eat(data, member, effects)
			else: drink(data, member, effects)
			member.stage = "outbound"
			effects.append({"kind": "changed"})
			return
		Model.Field.Plow.advance(data, member, delta, rate, effects, joint)
		return
	if Model.Equipment.bound(data, str(member.id)):
		Model.Equipment.advance(data, member, delta, rate, effects)
		return
	if order == "wait":
		return
	if member["construction_id"] != "" and Model.Construction.state(data.project) == "recovering":
		Model.Construction.recovery_step(data, member, effects)
		return
	if member["construction_id"] != "":
		var project: Dictionary = data["project"]
		if Home.distance(member["position"], project["entrance"]) <= 3.0:
			project["delivered_materials"][member["cargo"]] += 1
			member["cargo"] = ""
			member["construction_id"] = ""
			member["stage"] = "outbound"
			effects.append({"kind": "changed"})
		return
	if member["care_pen_id"] != "":
		effects.append({"kind": "care_delivery"})
		return
	if member["cargo"] != "":
		# Arrived work adapters must reach storage before crediting any held unit.
		if Home.distance(member.position, data.anchor) > 3.0: return
		var kind: String = member["cargo"]
		data["stock"][kind] += 1
		data["delivered"] += 1
		member["cargo"] = ""
		member.erase("cargo_source_id")
		member["stage"] = "outbound"
		effects.append({"kind": "delivery", "data": {"resource": kind, "amount": 1, "member_id": member["id"], "sequence": data["delivered"], "tribe_id": data["id"]}})
		effects.append({"kind": "changed"})
		return
	if member["stage"] in ["meal", "drink"]:
		if member["stage"] == "meal":
			eat(data, member, effects)
		else:
			drink(data, member, effects)
		member["stage"] = "outbound"
		effects.append({"kind": "changed"})
		return
	if order == Industry.ORDER:
		Industry.advance(data, member, delta, rate * Focus.rate(joint.get("focus", ""), order, data), effects)
	elif order == "cultivate":
		Model.Field.advance(data, member, delta, rate, effects)
	elif order == "tend":
		effects.append({"kind": "care_pickup"})
	elif Economy.Resources.uses_batches(order):
		if Economy.collect(data, member, order): effects.append({"kind": "changed"})
	elif order in Economy.RESOURCES or order in ["supply", "provision"]:
		var kind: String = Economy.gather_kind(data, member)
		if kind.is_empty() or Economy.at_target(data, member, kind):
			return
		var deposit: Dictionary = Economy.source(data, member, kind)
		if deposit.is_empty() or int(deposit["remaining"]) == 0:
			return # Keep ownership of work across empty sources and full stores.
		if Home.distance(member["position"], deposit["position"]) > 3.0:
			return
		var tool_rate: float = Model.Equipment.work_rate(data, str(member.id), kind)
		if kind == "ore": tool_rate *= Focus.rate(joint.get("focus", ""), kind, data)
		member["work"] = minf(4.0, float(member["work"]) + delta * rate * tool_rate)
		if float(member["work"]) >= 3.0:
			if deposit.has("prop_kind"):
				if not Economy.LocalSources.take(deposit): return
			else: deposit["remaining"] -= 1
			member["cargo"] = kind
			if data.economy.schema >= 3: member["cargo_source_id"] = deposit.id
			member["stage"] = "return"
			member["work"] = 0.0
			effects.append({"kind": "changed"})
	elif order in ["feed", "drink"]:
		if eat(data, member, effects) if order == "feed" else drink(data, member, effects):
			effects.append({"kind": "changed"})
		member["order"] = "wait"
	elif order in Model.COSTS or order in Economy.BUILDINGS or order == Model.Field.Plow.KIND or order == Model.Path.KIND:
		var project: Dictionary = data["project"]
		if project.is_empty() or project["kind"] != order:
			if member["order"] != "build":
				member["order"] = "wait"
			return
		if Model.Construction.state(project) == "paused": return
		if Model.Construction.state(project) == "recovering":
			Model.Construction.recovery_step(data, member, effects)
			return
		if Housing.material_project(project):
			if Housing.pending(project):
				if Home.distance(member["position"], data["anchor"]) <= 3.0:
					for kind: String in project["materials"]:
						if int(project["materials"][kind]) > 0:
							project["materials"][kind] -= 1
							member["cargo"] = kind
							member["construction_id"] = project["id"]
							member["stage"] = "return"
							effects.append({"kind": "changed"})
							break
				return
			if not Housing.supplied(project) or Home.distance(member["position"], project["entrance"]) > 3.0:
				return
		if order == Model.Path.KIND:
			Model.Path.advance(data, member, delta, rate, effects, joint)
			return
		project["progress"] = minf(20.0, float(project["progress"]) + delta * rate)
		if float(project["progress"]) >= float(Model.WORK.get(order, 15.0)):
			if order == Model.Field.Plow.KIND:
				Model.Field.Plow.complete(data, effects)
				return
			if order in Housing.KINDS:
				data["housing"]["homes"].append(Housing.site(data, order, project["position"], data["housing"]["homes"].size()))
				if order == "hut":
					data["huts"] += 1
			elif order in Housing.ANIMAL_SITES:
				var p: Dictionary = Housing.site(data, order, project["position"], data["husbandry"]["pens"].size())
				p.merge({"animal_id": "", "food": 0.0, "water": 0.0})
				data["husbandry"]["pens"].append(p)
			elif order in Economy.BUILDINGS:
				Economy.complete_station(data, project)
			else:
				data[{"tool": "tools", "hut": "huts", "garden": "garden"}[order]] += 1
			var completed_id: String = str(project.get("id", Model.Ids.scoped("workplace", data["id"], order)))
			data["project"] = {}
			for worker: Dictionary in data["members"]:
				if worker["order"] == order:
					worker["order"] = Economy.JOB_ORDER[worker["profession"]]
					worker["stage"] = "return" if worker["cargo"] != "" else "outbound"
			effects.append({"kind": "construction", "data": {"kind": order, "tribe_id": data["id"], "huts": data["huts"], "building_id": completed_id}})
			effects.append({"kind": "changed"})
	elif order == "move":
		member["order"] = "wait"

static func eat(data: Dictionary, member: Dictionary, effects: Array) -> bool:
	if float(member["hunger"]) >= Economy.FULL_THRESHOLD or not Economy.has_food(data):
		return false
	var food: String = Economy.food_kind(data)
	var resource: Dictionary = Economy.consume(data, food)
	data["meals"] += 1
	effects.append({"kind": "meal", "data": {"resource": food, "sequence": data["meals"], "tribe_id": data["id"], "member_id": member["id"]}})
	member["hunger"] = minf(100.0, float(member["hunger"]) + float(resource.nutrition))
	return true

static func drink(data: Dictionary, member: Dictionary, effects: Array) -> bool:
	if float(member["hydration"]) >= Economy.FULL_THRESHOLD or int(data["stock"]["water"]) <= 0:
		return false
	var resource: Dictionary = Economy.consume(data, "water")
	member["hydration"] = minf(100.0, float(member["hydration"]) + float(resource.hydration))
	effects.append({"kind": "drink", "data": {"sequence": data["economy"]["drinks"], "tribe_id": data["id"], "member_id": member["id"]}})
	return true
