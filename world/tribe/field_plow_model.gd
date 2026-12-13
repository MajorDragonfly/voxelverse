extends RefCounted
## Pure village commands and productive joint proof; D2 remains read-only.
const Home = preload("res://world/home_group/home_group_state.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Recipes = preload("res://world/tribe/production_catalog.gd")
const D1 = preload("res://world/fauna/domestication/domestication_contract.gd")
const D2 = preload("res://world/domestication/animal_state.gd")
const Binding = preload("res://world/tribe/field_plow_binding.gd")
const FIELD: String = "cultivated_field"
const KIND: String = "field_plow"
const RECIPE: String = "field.wooden_plow"
const SCHEMA: int = 2
const BUILD_SECONDS: float = 15.0
const CELL_WORK: float = 4.0
const WORK_MULTIPLIER: float = 2.0
const CELL_ORDER: Array = [0, 4, 1, 5, 2, 6, 3, 7]
const STROKE_LENGTH: float = 0.7
const WIDTH: float = 0.20

static func result(ok: bool, code: String) -> Dictionary:
	return {"ok": ok, "code": code}

static func receipt_id(data: Dictionary) -> String:
	return Ids.scoped("implement", str(data.id), "wooden_plow")

static func recipe() -> Dictionary:
	return Recipes.definition(RECIPE)

static func member(data: Dictionary, identity: String) -> Dictionary:
	for resident: Dictionary in data.members:
		if resident.id == identity: return resident
	return {}

static func cell_position(data: Dictionary, index: int) -> Variant:
	return Home.offset_place(data.deposits.food.position, Vector3((index % 4 - 1.5) * 0.4, 0, (index / 4 - 0.5) * 0.75))

static func next_cell(data: Dictionary) -> int:
	for index: int in CELL_ORDER:
		if index < data.get(FIELD, {}).get("work", []).size() and float(data[FIELD].work[index]) < CELL_WORK: return index
	return -1

static func can_continue_stroke(previous: int, next: int) -> bool:
	return previous >= 0 and previous < 4 and next == previous + 4

static func stroke(data: Dictionary, index: int) -> Dictionary:
	var center: Variant = cell_position(data, index)
	return {"start": Home.offset_place(center, Vector3(0, 0, -STROKE_LENGTH / 2.0)), "end": Home.offset_place(center, Vector3(0, 0, STROKE_LENGTH / 2.0)), "length": STROKE_LENGTH}

static func parked_position(data: Dictionary) -> Variant:
	return Home.offset_place(data.anchor, Vector3(0, 0, 1.3))

static func _project_site_valid(data: Dictionary) -> bool:
	# Existing experimental garden projects keep their paid site and progress.
	for site: Variant in [parked_position(data), Home.offset_place(data.deposits.food.position, Vector3(0, 0, 1.3))]:
		if Home.distance(data.project.position, site) <= 0.01 and Home.distance(data.project.entrance, site) <= 0.01: return true
	return false

static func _install(data: Dictionary) -> void:
	if not data.has(FIELD): data[FIELD] = {"schema": 1, "work": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]}
	if data[FIELD].schema == 1: data[FIELD].merge({"schema": SCHEMA, "plow_receipt": {}, "draught": {}}, true)
	data.schema = maxi(int(data.get("schema", 0)), 7)

static func project(data: Dictionary) -> Dictionary:
	var inputs: Dictionary = recipe().inputs
	var delivered: Dictionary = {}
	for resource: String in inputs: delivered[resource] = 0
	return {"kind": KIND, "id": Ids.scoped("craft", str(data.id), KIND), "recipe_id": RECIPE, "recipe_revision": recipe().revision,
		"position": parked_position(data), "entrance": parked_position(data), "progress": 0.0,
		"materials": inputs.duplicate(true), "delivered_materials": delivered,
		"control": {"schema": 2, "state": "active"}, "attempt_id": Ids.create("construction")}

static func _free(resident: Dictionary, data: Dictionary, allow_blocked: bool = false) -> bool:
	if resident.is_empty() or resident.get("order") != "wait" or resident.get("paused_order", "") != "" or (resident.get("blocked", false) and not allow_blocked): return false
	for key in ["cargo", "construction_id", "care_pen_id", "resource_area_id", "resource_source_id", "workplace_id"]:
		if resident.get(key, "") != "": return false
	return data.get("resident_equipment", {}).get("job", {}).get("resident_id", "") != resident.id

static func _animal(data: Dictionary, body: Dictionary, identity: String) -> Dictionary:
	return body.get("domesticated_animals", {}).get("registry", {}).get("animals", {}).get(identity, {})

static func _traits(body: Dictionary, identity: String) -> Dictionary:
	return body.get("domesticated_animals", {}).get("sources", {}).get(identity, {}).get("blueprint", {}).get("species", {}).get("domestication", {})

static func _eligible(data: Dictionary, animal: Dictionary, traits: Dictionary, handler: String) -> bool:
	return not animal.is_empty() and animal.get("body_id") == data.body_id and animal.get("status") == "tamed" and float(animal.get("health", 0)) > 0 and animal.get("owner_faction_id") == data.faction_id and animal.get("species_id") != data.species_id and animal.get("pending", {}).is_empty() and animal.get("order") == "follow" and animal.get("handler_id") == handler and D1.validate(traits).is_empty() and "draught" in traits.get("roles", [])

static func _reserved(body: Dictionary, data: Dictionary, handler: String, animal_id: String = "") -> bool:
	for animal: Dictionary in body.get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
		if animal.get("object_id") == animal_id: continue
		if animal.get("handler_id") == handler or animal.get("pending", {}).get("actor_id") == handler: return true
	var villages: Array = []
	if body.get("tribe") is Dictionary: villages.append(body.tribe)
	for entry: Dictionary in body.get("settlements", {}).get("entries", {}).values():
		if entry.get("village") is Dictionary: villages.append(entry.village)
	for village: Dictionary in villages:
		if village.get("id") == data.id: continue
		if Binding.bound(village, handler) or (animal_id != "" and Binding.animal_bound(village, animal_id)): return true
		for pen: Dictionary in village.get("husbandry", {}).get("pens", []):
			if animal_id != "" and pen.get("animal_id") == animal_id: return true
	for pen: Dictionary in data.get("husbandry", {}).get("pens", []):
		if animal_id != "" and pen.get("animal_id") == animal_id: return true
	var shipment: Dictionary = body.get("site_transport", {}).get("job", {})
	if shipment.get("status") in ["reserved", "moving", "arrived"] and shipment.get("carrier_id") == handler: return true
	return body.get("tribal_neighbor", {}).get("aid", {}).get("shipments", {}).has(handler) or (body.get("tribal_neighbor", {}).get("barter", {}).get("carrier") == handler and body.get("tribal_neighbor", {}).get("barter", {}).get("leg") in ["outbound", "inbound", "return_wood", "return_food"])

static func command(data: Dictionary, request: Dictionary, context: Dictionary) -> Dictionary:
	if request.get("village_id") != data.get("id"): return result(false, "PLOW_STALE")
	var resident: Dictionary = member(data, str(request.get("resident_id", "")))
	if resident.is_empty(): return result(false, "PLOW_STALE")
	if not data.get("anchor") is Dictionary or data.get("garden") != 1: return result(false, "PLOW_NEEDS_GARDEN")
	if data.has(FIELD) and (not data[FIELD] is Dictionary or unsupported(data)): return result(false, "PLOW_INVALID")
	var action: String = str(request.get("action", ""))
	var bound: Dictionary = Binding.draught(data)
	if action in ["pause", "detach"]:
		if bound.is_empty() or bound.handler_id != resident.id: return result(false, "PLOW_STALE")
		if action == "detach":
			data[FIELD].draught = {}
			resident.stage = "outbound"
		else: bound.state = "paused"
		resident.order = "wait"
		resident.paused_order = ""
		return result(true, "PLOW_DETACHED" if action == "detach" else "PLOW_PAUSED")
	if not context.get("near", false): return result(false, "PLOW_INACTIVE")
	if action == "build":
		if data.get("tools") != 1: return result(false, "PLOW_NEEDS_TOOLS")
		if not _free(resident, data) or not data.project.is_empty() or _reserved(context.get("body", {}), data, str(resident.id)): return result(false, "PLOW_BUSY")
		if data.get(FIELD, {}).get("plow_receipt", {}).size() > 0: return result(false, "PLOW_BUILT")
		for worker: Dictionary in data.members:
			if worker.order == "cultivate": return result(false, "PLOW_BUSY")
		for resource: String in recipe().inputs:
			if int(data.stock.get(resource, 0)) < int(recipe().inputs[resource]): return result(false, "PLOW_MATERIALS")
		if data.has(FIELD) and next_cell(data) < 0: return result(false, "PLOW_COMPLETE")
		_install(data)
		for resource: String in recipe().inputs: data.stock[resource] -= int(recipe().inputs[resource])
		data.project = project(data)
		resident.order = KIND
		resident.work = 0.0
		return result(true, "PLOW_BUILD_STARTED")
	if action not in ["assign", "resume"]: return result(false, "PLOW_INVALID")
	if data.get(FIELD, {}).get("plow_receipt", {}).is_empty(): return result(false, "PLOW_NEEDS_IMPLEMENT")
	# A saved blocked flag is an observation of the previous physical interval.
	# The same paused pair may retry movement; resume never clears that flag
	# and productive work still needs a fresh unblocked joint proof.
	var resuming_pair: bool = action == "resume" and not bound.is_empty() and bound.get("handler_id") == resident.id and bound.get("state") == "paused"
	if not data.project.is_empty() or not _free(resident, data, resuming_pair): return result(false, "PLOW_BUSY")
	if action == "assign" and not bound.is_empty(): return result(false, "PLOW_BUSY")
	if action == "resume" and (bound.is_empty() or bound.handler_id != resident.id or bound.state != "paused"): return result(false, "PLOW_STALE")
	if next_cell(data) < 0: return result(false, "PLOW_COMPLETE")
	var animal_id: String = str(bound.animal_id) if action == "resume" else str(request.get("animal_id", ""))
	var body: Dictionary = context.get("body", {})
	if not _eligible(data, _animal(data, body, animal_id), _traits(body, animal_id), str(resident.id)): return result(false, "PLOW_ANIMAL")
	if _reserved(body, data, str(resident.id), animal_id): return result(false, "PLOW_BUSY")
	if not context.get("harness_ready", false): return result(false, "PLOW_HARNESS")
	for worker: Dictionary in data.members:
		if worker.order == "cultivate": return result(false, "PLOW_BUSY")
	data[FIELD].draught = {"animal_id": animal_id, "handler_id": str(resident.id), "state": "working"}
	return result(true, "PLOW_RESUMED" if action == "resume" else "PLOW_ASSIGNED")

static func complete(data: Dictionary, effects: Array) -> void:
	if data.project.get("kind") != KIND: return
	data[FIELD].plow_receipt = {"id": receipt_id(data), "recipe_id": RECIPE, "recipe_revision": recipe().revision}
	data.project = {}
	for worker: Dictionary in data.members:
		if worker.order == KIND: worker.order = "wait"
		if worker.get("paused_order", "") == KIND: worker.paused_order = ""
	effects.append({"kind": "changed"})

static func suspend_far(data: Dictionary) -> bool:
	var pair: Dictionary = Binding.draught(data)
	if pair.is_empty() or pair.state != "working": return false
	pair.state = "paused"
	return true

static func reconcile(data: Dictionary, registry: Dictionary) -> bool:
	var pair: Dictionary = Binding.draught(data)
	if pair.is_empty() or pair.state != "working": return false
	var animal: Dictionary = registry.get("animals", {}).get(pair.animal_id, {})
	if animal.get("status") == "tamed" and animal.get("owner_faction_id") == data.faction_id and animal.get("order") == "follow" and animal.get("handler_id") == pair.handler_id: return false
	pair.state = "paused"
	return true

static func unsupported(data: Variant) -> bool:
	if not data is Dictionary or not data.get(FIELD) is Dictionary: return false
	var field: Dictionary = data[FIELD]
	if field.get("schema") != 1 and field.get("schema") != SCHEMA: return true
	var receipt: Variant = field.get("plow_receipt", {})
	if receipt is Dictionary and not receipt.is_empty() and (receipt.get("recipe_id") != RECIPE or receipt.get("recipe_revision") != recipe().revision): return true
	var pending: Variant = data.get("project", {})
	return pending is Dictionary and pending.get("kind") == KIND and (pending.get("recipe_id") != RECIPE or pending.get("recipe_revision") != recipe().revision)

static func validate(data: Dictionary, body: Dictionary = {}) -> String:
	var field: Dictionary = data.get(FIELD, {})
	if field.get("schema") != SCHEMA:
		return "Pflugbaustelle benötigt Feldvertrag 2." if data.project.get("kind") == KIND else ""
	if unsupported(data) or field.size() != 4 or not field.get("plow_receipt") is Dictionary or not field.get("draught") is Dictionary: return "Ungültiger Pflugvertrag."
	var receipt: Dictionary = field.plow_receipt
	if not receipt.is_empty() and (receipt.size() != 3 or receipt.get("id") != receipt_id(data) or receipt.get("recipe_id") != RECIPE or receipt.get("recipe_revision") != recipe().revision): return "Ungültiger bezahlter Pflugbeleg."
	if data.project.get("kind") == KIND:
		if data.project.size() != 11 or not Home.local_place(data.project.get("position"), data.anchor) or not Home.local_place(data.project.get("entrance"), data.anchor) or not _project_site_valid(data): return "Ungültiger Pflugbauplatz."
		if not receipt.is_empty() or data.project.get("id") != Ids.scoped("craft", str(data.id), KIND) or data.project.get("recipe_id") != RECIPE or data.project.get("recipe_revision") != recipe().revision: return "Ungültige Pflugbaustelle."
	var pair: Dictionary = field.draught
	if pair.is_empty(): return ""
	var resident: Dictionary = member(data, str(pair.get("handler_id", "")))
	if receipt.is_empty() or pair.size() != 3 or not D2.identity(pair.get("animal_id")) or resident.is_empty() or pair.get("state") not in ["working", "paused"] or not _free(resident, data, true): return "Ungültige Zugtierbindung."
	if pair.state == "working" and not body.is_empty() and (not _eligible(data, _animal(data, body, str(pair.animal_id)), _traits(body, str(pair.animal_id)), str(pair.handler_id)) or _reserved(body, data, str(pair.handler_id), str(pair.animal_id))): return "Aktiver Pflug ohne passenden D2-Besitzer."
	return ""

static func advance(data: Dictionary, resident: Dictionary, delta: float, rate: float, effects: Array, joint: Dictionary = {}) -> void:
	if not Binding.active(data, str(resident.id)) or not is_finite(delta) or not is_finite(rate) or delta <= 0 or rate <= 0: return
	if resident.get("stage") != "outbound" or resident.get("cargo") != "" or resident.get("blocked", false): return
	var pair: Dictionary = Binding.draught(data)
	var index: int = next_cell(data)
	if index < 0: pair.state = "paused"; return
	if joint.get("schema") != 1 or joint.get("owner") != "near" or joint.get("animal_id") != pair.animal_id or joint.get("handler_id") != resident.id or joint.get("cell") != index or not joint.get("harness_ready", false) or not joint.get("grounded", false) or joint.get("blocked", true): return
	if not _eligible(data, joint.get("animal", {}), joint.get("traits", {}), str(resident.id)): return
	for key in ["animal_from", "animal_to", "handler_from", "handler_to", "blade_from", "blade_to", "stroke_ground_from", "stroke_ground_to"]:
		if not Home.local_place(joint.get(key), data.anchor): return
	if Home.distance(joint.handler_to, resident.position) > 0.05 or Home.distance(joint.animal_to, joint.animal.position) > 0.05: return
	var nominal: Dictionary = stroke(data, index)
	for key in ["start", "end"]:
		var ground: Variant = joint.stroke_ground_from if key == "start" else joint.stroke_ground_to
		var offset: Vector3 = Home.local_offset(nominal[key], ground)
		if Vector2(offset.x, offset.z).length() > 0.05 or absf(offset.y) > 3.0: return
	var center: Variant = cell_position(data, index)
	var from: Vector3 = Home.local_offset(center, joint.blade_from)
	var to: Vector3 = Home.local_offset(center, joint.blade_to)
	if absf(from.x) > WIDTH or absf(to.x) > WIDTH: return
	var ground_from: Vector3 = Home.local_offset(center, joint.stroke_ground_from)
	var ground_to: Vector3 = Home.local_offset(center, joint.stroke_ground_to)
	for point: Vector3 in [from, to]:
		var fraction: float = clampf((point.z + STROKE_LENGTH / 2.0) / STROKE_LENGTH, 0, 1)
		if absf(point.y - lerpf(ground_from.y, ground_to.y, fraction)) > 0.30: return
	var animal_step: Vector3 = Home.local_offset(center, joint.animal_to) - Home.local_offset(center, joint.animal_from)
	var handler_step: Vector3 = Home.local_offset(center, joint.handler_to) - Home.local_offset(center, joint.handler_from)
	# Only newly covered soil beyond the saved frontier can earn time. Both
	# canonical actors AND the blade must translate forward this interval.
	if to.z <= from.z or animal_step.z <= 0.0 or handler_step.z <= 0.0: return
	var work: Array = data[FIELD].work
	var previous: float = float(work[index])
	var frontier: float = -STROKE_LENGTH / 2.0 + previous / CELL_WORK * STROKE_LENGTH
	# The declared approach/overrun margin is physical, never productive soil.
	if from.z < -STROKE_LENGTH / 2.0 - 0.15 or to.z > STROKE_LENGTH / 2.0 + 0.15 or from.z > frontier + 0.15: return
	var covered: float = clampf((to.z + STROKE_LENGTH / 2.0) / STROKE_LENGTH, 0.0, 1.0) * CELL_WORK
	if covered <= previous: return
	var time_cap: float = delta * rate * WORK_MULTIPLIER
	var earned: float = minf(time_cap, covered - previous)
	work[index] = CELL_WORK if covered == CELL_WORK and CELL_WORK - previous <= time_cap else minf(CELL_WORK, previous + earned)
	if next_cell(data) < 0: pair.state = "paused"
	effects.append({"kind": "changed"})
