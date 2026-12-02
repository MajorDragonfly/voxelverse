extends RefCounted
## Cycle-free paid infrastructure. Live physics supplies the certified corridor.
const Home = preload("res://world/home_group/home_group_state.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Recipes = preload("res://world/tribe/production_catalog.gd")
const FIELD: String = "local_path"
const KIND: String = "local_footpath"
const RECIPE: String = "infrastructure.local_footpath"
const SCHEMA: int = 1
const VILLAGE_SCHEMA: int = 8
const WORK_SECONDS: float = 4.0
const MAX_LENGTH: float = 12.0
const MAX_SECTIONS: int = 12
const MAX_POINTS: int = 64
const GEOMETRY_EPS: float = 0.00001

static func recipe() -> Dictionary:
	return Recipes.definition(RECIPE)

static func sections(data: Dictionary) -> Array:
	var value: Variant = data.get(FIELD, {})
	return value.sections if value is Dictionary and value.get("sections") is Array else []

static func completed(data: Dictionary) -> int:
	var value: Variant = data.get(FIELD, {})
	return value.receipts.size() if value is Dictionary and value.get("receipts") is Array else 0

static func paid_stone(data: Dictionary) -> int:
	return completed(data)

static func section_id(data: Dictionary, index: int) -> String:
	return Ids.scoped("path_section", str(data.id), str(index))

static func active(data: Dictionary) -> bool:
	return data.get("project") is Dictionary and data.project.get("kind") == KIND

static func bound(data: Dictionary, identity: String) -> bool:
	return active(data) and data.project.get("resident_id") == identity

static func unsupported(data: Variant) -> bool:
	if not data is Dictionary: return false
	if active(data) and (data.project.get("recipe_id") != RECIPE or data.project.get("recipe_revision") != 1): return true
	if not data.has(FIELD): return false
	var value: Variant = data[FIELD]
	return value is Dictionary and (value.get("schema") != SCHEMA or value.get("recipe_id") != RECIPE or value.get("recipe_revision") != 1)

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high

static func _quarry(data: Dictionary) -> Dictionary:
	var economy: Variant = data.get("economy")
	if not economy is Dictionary or not economy.get("stations") is Dictionary: return {}
	var quarry: Variant = economy.stations.get("quarry")
	return quarry if quarry is Dictionary else {}

static func _endpoint(point: Variant, site: Variant) -> bool:
	var offset: Vector3 = Home.local_offset(site, point)
	return Vector2(offset.x, offset.z).length() <= 0.10 and absf(offset.y) <= 3.0

static func _geometry_problem(data: Dictionary, value: Dictionary) -> String:
	var parts: Variant = value.get("sections")
	var quarry: Dictionary = _quarry(data)
	if quarry.is_empty() or not Home.local_place(quarry.get("position"), data.anchor) or value.get("quarry_id") != quarry.get("id") or not parts is Array or parts.is_empty() or parts.size() > MAX_SECTIONS: return "PATH_QUARRY"
	var total: float = 0.0
	var last: Variant = null
	for section_index in range(parts.size()):
		var part: Variant = parts[section_index]
		if not part is Dictionary or part.size() != 4 or not part.get("points") is Array or part.points.size() < 2 or part.points.size() > MAX_POINTS or (not _number(part.get("length"), 0.0, 1.0 + GEOMETRY_EPS) or part.length <= 0.0): return "PATH_GEOMETRY"
		if section_index < parts.size() - 1 and absf(float(part.length) - 1.0) > GEOMETRY_EPS: return "PATH_SECTION_LENGTH"
		var distance: float = 0.0
		for index in range(part.points.size()):
			if not Home.local_place(part.points[index], data.anchor): return "PATH_GEOMETRY"
			if index > 0: distance += Home.distance(part.points[index - 1], part.points[index])
		if not Home.local_place(part.get("from"), data.anchor) or not Home.local_place(part.get("to"), data.anchor) or Home.distance(part.from, part.points[0]) > GEOMETRY_EPS or Home.distance(part.to, part.points[-1]) > GEOMETRY_EPS or absf(distance - float(part.length)) > GEOMETRY_EPS * MAX_POINTS: return "PATH_GEOMETRY"
		if last != null and Home.distance(last, part.from) > GEOMETRY_EPS: return "PATH_DISCONNECTED"
		last = part.to
		total += float(part.length)
	if total > MAX_LENGTH + GEOMETRY_EPS or not _endpoint(parts[0].from, data.anchor) or not _endpoint(parts[-1].to, quarry.position): return "PATH_LENGTH"
	return ""

static func _same_sections(left: Array, right: Array) -> bool:
	if left.size() != right.size(): return false
	for index in range(left.size()):
		if absf(float(left[index].length) - float(right[index].length)) > GEOMETRY_EPS or left[index].points.size() != right[index].points.size(): return false
		for point in range(left[index].points.size()):
			if Home.distance(left[index].points[point], right[index].points[point]) > GEOMETRY_EPS: return false
	return true

static func validate(data: Dictionary) -> String:
	if not data.has(FIELD): return "PATH_MISSING" if data.get("schema") == VILLAGE_SCHEMA or active(data) else ""
	var value: Variant = data[FIELD]
	if data.get("schema") != VILLAGE_SCHEMA or not data.get("anchor") is Dictionary or not value is Dictionary or unsupported(data) or value.size() != 7 or value.get("id") != Ids.scoped("path", str(data.id), "quarry") or not value.get("receipts") is Array: return "PATH_CONTRACT"
	var problem: String = _geometry_problem(data, value)
	if not problem.is_empty(): return problem
	if value.receipts.size() > value.sections.size(): return "PATH_RECEIPTS"
	for index in range(value.receipts.size()):
		if value.receipts[index] != section_id(data, index): return "PATH_RECEIPTS"
	if active(data):
		var p: Dictionary = data.project
		var next: int = completed(data)
		if p.size() != 13 or next >= sections(data).size() or p.get("section_index") != next or p.get("id") != section_id(data, next) or p.get("recipe_id") != RECIPE or p.get("recipe_revision") != 1 or not _number(p.get("progress"), 0, WORK_SECONDS): return "PATH_PROJECT"
		if not Home.local_place(p.get("position"), data.anchor) or not Home.local_place(p.get("entrance"), data.anchor) or Home.distance(p.position, sections(data)[next].to) > GEOMETRY_EPS or Home.distance(p.entrance, p.position) > GEOMETRY_EPS: return "PATH_PROJECT"
	var workers: int = 0
	var owner_found: bool = not active(data)
	for resident: Dictionary in data.members:
		if active(data) and resident.id == data.project.get("resident_id"):
			owner_found = true
			if resident.order not in ["wait", KIND, "build"]: return "PATH_WORKER"
		if active(data) and resident.get("construction_id", "") == data.project.id and resident.id != data.project.get("resident_id"): return "PATH_WORKER"
		if resident.order == KIND:
			if resident.id != data.project.get("resident_id"): return "PATH_WORKER"
			workers += 1
			if not active(data): return "PATH_WORKER"
	return "PATH_WORKER" if workers > 1 or not owner_found else ""

static func _free(data: Dictionary, resident: Dictionary, body: Dictionary) -> bool:
	if resident.get("order") != "wait" or resident.get("paused_order", "") != "" or resident.get("blocked", false): return false
	for key: String in ["cargo", "construction_id", "care_pen_id", "resource_area_id", "resource_source_id", "workplace_id"]:
		if resident.get(key, "") != "": return false
	if data.get("resident_equipment", {}).get("job", {}).get("resident_id") == resident.id or data.get("cultivated_field", {}).get("draught", {}).get("handler_id") == resident.id: return false
	for animal: Dictionary in body.get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
		if animal.get("handler_id") == resident.id or animal.get("pending", {}).get("actor_id") == resident.id: return false
	var freight: Dictionary = body.get("site_transport", {}).get("job", {})
	if freight.get("status") in ["reserved", "moving", "arrived"] and freight.get("carrier_id") == resident.id: return false
	var neighbor: Dictionary = body.get("tribal_neighbor", {})
	if neighbor.get("aid", {}).get("shipments", {}).has(resident.id) or neighbor.get("barter", {}).get("carrier") == resident.id: return false
	return true

static func command(data: Dictionary, request: Dictionary, context: Dictionary) -> Dictionary:
	# Commands must not downgrade a future or malformed containing owner.
	var version: Variant = data.get("schema")
	if (version != 6 and version != 7 and version != VILLAGE_SCHEMA) or (version == VILLAGE_SCHEMA and not data.has(FIELD)): return {"ok": false, "code": "PATH_COMMAND"}
	var body: Variant = context.get("body")
	if not body is Dictionary: return {"ok": false, "code": "PATH_COMMAND"}
	if not context.get("near", false) or request.get("village_id") != data.get("id") or request.get("action") != "build" or not data.get("anchor") is Dictionary or context.get("body", {}).get("id") != data.get("body_id"): return {"ok": false, "code": "PATH_COMMAND"}
	var worker: Dictionary = {}
	for resident: Dictionary in data.members:
		if resident.id == request.get("resident_id"): worker = resident
	if worker.is_empty() or not _free(data, worker, context.body) or not data.project.is_empty(): return {"ok": false, "code": "PATH_BUSY"}
	if data.get("tools") != 1 or int(data.stock.get("stone", 0)) < 1: return {"ok": false, "code": "PATH_MATERIAL"}
	var geometry: Variant = context.get("geometry")
	if not geometry is Dictionary or geometry.get("ok") != true: return {"ok": false, "code": "PATH_UNCERTIFIED"}
	var problem: String = _geometry_problem(data, geometry)
	if not problem.is_empty(): return {"ok": false, "code": problem}
	if data.has(FIELD):
		if not validate(data).is_empty() or completed(data) >= sections(data).size(): return {"ok": false, "code": "PATH_COMPLETE"}
		if geometry.quarry_id != data[FIELD].quarry_id or not _same_sections(geometry.sections, sections(data)): return {"ok": false, "code": "PATH_CHANGED"}
	else:
		data[FIELD] = {"schema": SCHEMA, "id": Ids.scoped("path", str(data.id), "quarry"), "recipe_id": RECIPE, "recipe_revision": 1, "quarry_id": geometry.quarry_id, "sections": geometry.sections.duplicate(true), "receipts": []}
		data.schema = VILLAGE_SCHEMA
	var index: int = completed(data)
	var site: Variant = sections(data)[index].to
	data.stock.stone -= 1
	data.project = {"kind": KIND, "id": section_id(data, index), "resident_id": worker.id, "section_index": index, "recipe_id": RECIPE, "recipe_revision": 1, "position": site.duplicate(), "entrance": site.duplicate(), "progress": 0.0, "materials": {"stone": 1}, "delivered_materials": {"stone": 0}, "control": {"schema": 2, "state": "active"}, "attempt_id": Ids.create("construction")}
	worker.order = KIND
	worker.stage = "outbound"
	return {"ok": true, "code": "PATH_STARTED"}

static func advance(data: Dictionary, worker: Dictionary, delta: float, rate: float, effects: Array, context: Dictionary) -> void:
	if context.get("owner") != "near" or not active(data) or not bound(data, str(worker.id)) or worker.order not in [KIND, "build"] or not _number(delta, 0, 3600) or not _number(rate, 0, 100) or worker.get("blocked", false) or data.project.get("control", {}).get("state") != "active": return
	var offset: Vector3 = Home.local_offset(data.project.entrance, worker.position)
	if Vector2(offset.x, offset.z).length() > 0.50 or absf(offset.y) > 3.0 or worker.cargo != "" or worker.construction_id != "" or data.project.delivered_materials.get("stone") != 1: return
	data.project.progress = minf(WORK_SECONDS, float(data.project.progress) + delta * rate)
	if data.project.progress == WORK_SECONDS:
		data[FIELD].receipts.append(section_id(data, completed(data)))
		var owner: String = str(data.project.resident_id)
		data.project = {}
		for resident: Dictionary in data.members:
			if resident.order == KIND or resident.id == owner:
				resident.order = "wait"
				resident.stage = "outbound"
		effects.append({"kind": "path_completed"})
	effects.append({"kind": "changed"})
