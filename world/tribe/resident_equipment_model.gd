extends RefCounted
## One persisted item, one location: free village stock OR one resident's slot.
## Material stock, cargo, escrow and village unlocks stay with their existing owners.
const Economy = preload("res://world/tribe/village_economy.gd")
const Recipes = preload("res://world/tribe/production_catalog.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Path = preload("res://world/tribe/local_path_model.gd")
const FIELD: String = "resident_equipment"
const SCHEMA: int = 2
const LEGACY_SCHEMA: int = 1
const WORK_SECONDS: float = 8.0
const Binding = preload("res://world/tribe/resident_equipment_binding.gd")
const MAX_ITEMS: int = 48
const SLOTS: Array[String] = ["tool", "clothing"]
const KINDS: Dictionary = {"stone_tool": "tool", "wooden_tool": "tool", "fiber_tunic": "clothing", "metal_tool": "tool"}
const METAL_WORK_RATE: float = 1.25
const METAL_WORK_RESOURCES: Array[String] = ["wood", "stone", "fiber", "flint", "ore"]

static func install(data: Dictionary) -> bool:
	if data.has(FIELD): return false # Never replace unknown/future state.
	data[FIELD] = {"schema": LEGACY_SCHEMA, "next_sequence": 1, "items": {}}
	return true

static func job(data: Dictionary) -> Dictionary:
	return Binding.job(data)

static func bound(data: Dictionary, identity: String) -> bool:
	return Binding.bound(data, identity)

static func _work_contract(data: Dictionary) -> void:
	if data[FIELD].schema == LEGACY_SCHEMA:
		data[FIELD].merge({"schema": SCHEMA, "job": {}, "next_work": 1}, true)

static func recipe(kind: String) -> Dictionary:
	return Recipes.definition(_craft_recipe_id(kind)) if kind in KINDS else {}

static func _craft_recipe_id(kind: String) -> String:
	return "equipment.metal_tool_series" if kind == "metal_tool" else "equipment." + kind

static func _receipt_recipe(identity: String, kind: String) -> Dictionary:
	var definition: Dictionary = Recipes.definition(identity)
	if definition.is_empty(): return {}
	var output_kind: String = str(definition.get("output_kind", identity.trim_prefix("equipment.")))
	return definition if output_kind == kind else {}

static func _outputs(definition: Dictionary) -> int:
	return int(definition.get("outputs", 1))

static func items(data: Dictionary) -> Dictionary:
	return data.get(FIELD, {}).get("items", {})

static func member(data: Dictionary, identity: String) -> Dictionary:
	var result: Dictionary = {}
	for candidate: Dictionary in data.get("members", []):
		if candidate.get("id") != identity: continue
		if not result.is_empty(): return {} # Ambiguous identity never owns anything.
		result = candidate
	return result

static func owned(data: Dictionary, identity: String, slot: String) -> Dictionary:
	for item: Dictionary in items(data).values():
		if item.owner_id == identity and KINDS.get(item.kind) == slot: return item
	return {}

static func work_rate(data: Dictionary, identity: String, resource: String) -> float:
	var tool: Dictionary = owned(data, identity, "tool")
	return METAL_WORK_RATE if resource in METAL_WORK_RESOURCES and tool.get("kind") == "metal_tool" else 1.0

static func free_items(data: Dictionary, slot: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in items(data).values():
		if item.owner_id == "" and KINDS.get(item.kind) == slot: result.append(item.duplicate(true))
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.sequence) < int(b.sequence))
	return result

static func snapshot(data: Dictionary, identity: String) -> Dictionary:
	if not data.has(FIELD) or not validate(data).is_empty() or member(data, identity).is_empty(): return {}
	var result: Dictionary = {}
	for slot: String in SLOTS: result[slot] = _item_snapshot(owned(data, identity, slot))
	return result

static func inventory_snapshot(data: Dictionary) -> Dictionary:
	if not validate(data).is_empty(): return {}
	var result: Dictionary = {}
	for identity: String in items(data): result[identity] = _item_snapshot(items(data)[identity])
	return result

static func _item_snapshot(item: Dictionary) -> Dictionary:
	var result: Dictionary = item.duplicate(true)
	# JSON numbers change Variant type. Preserve validated integer receipt values
	# in the read model without rewriting imported or live authoritative records.
	if not result.is_empty():
		result.sequence = int(result.sequence)
		result.recipe_revision = int(result.recipe_revision)
	return result

static func preflight(data: Dictionary, request: Dictionary) -> String:
	if not validate(data).is_empty(): return "EQUIPMENT_INVALID"
	if request.get("village_id") != data.get("id"): return "EQUIPMENT_STALE"
	var resident: Dictionary = member(data, str(request.get("resident_id", "")))
	if resident.is_empty(): return "EQUIPMENT_STALE"
	var action: String = str(request.get("action", ""))
	if action in ["pause_craft", "resume_craft", "cancel_craft"]:
		var pending: Dictionary = job(data)
		if pending.is_empty() or pending.resident_id != resident.id or request.get("work_id") != pending.id: return "EQUIPMENT_STALE"
		if action == "pause_craft" and pending.state != "working": return "EQUIPMENT_BUSY"
		if action == "resume_craft" and pending.state != "paused": return "EQUIPMENT_BUSY"
		return ""
	if Path.bound(data, str(resident.id)) or bound(data, str(resident.id)) or Economy.PlowBinding.bound(data, str(resident.id)) or resident.get("order") == "cultivate": return "EQUIPMENT_BUSY"
	# Equipment changes and hand work remain local to the existing warehouse.
	# No teleporting freight, interrupted building delivery or off-body actor copy.
	if resident.get("cargo", "") != "" or resident.get("construction_id", "") != "" or resident.get("care_pen_id", "") != "" or Economy.Home.distance(resident.position, data.anchor) > 3.0: return "EQUIPMENT_AT_WAREHOUSE"
	match request.get("action"):
		"craft":
			var definition: Dictionary = recipe(str(request.get("kind", "")))
			if definition.is_empty(): return "EQUIPMENT_INVALID"
			if int(data.get("tools", 0)) != 1: return "EQUIPMENT_NEEDS_TOOLS"
			if not job(data).is_empty(): return "EQUIPMENT_BUSY"
			if int(data.get(FIELD, {}).get("next_work", 1)) >= 1000000000: return "EQUIPMENT_FULL"
			if data.anchor is Dictionary and (resident.get("blocked", false) or resident.order != "wait" or resident.get("paused_order", "") not in [""] + Economy.RESOURCES + ["move", "wait", "supply", "provision"] or resident.get("workplace_id", "") != ""): return "EQUIPMENT_BUSY"
			if items(data).size() + _outputs(definition) > MAX_ITEMS: return "EQUIPMENT_FULL"
			for resource: String in definition.inputs:
				# Existing construction/transport reserve by removing stock first.
				# Their capacity holds and pending/cargo are not spendable materials.
				if int(data.stock.get(resource, 0)) < int(definition.inputs[resource]): return "EQUIPMENT_MATERIALS"
		"equip":
			var item: Dictionary = items(data).get(request.get("item_id", ""), {})
			if item.is_empty() or item.owner_id != "" or request.get("slot") != KINDS[item.kind]: return "EQUIPMENT_CLAIMED"
		"return":
			var slot: String = str(request.get("slot", ""))
			if slot not in SLOTS or owned(data, str(resident.id), slot).is_empty(): return "EQUIPMENT_EMPTY"
		_: return "EQUIPMENT_INVALID"
	return ""

static func command(data: Dictionary, request: Dictionary) -> Dictionary:
	var problem: String = preflight(data, request)
	if not problem.is_empty(): return {"ok": false, "code": problem}
	install(data)
	var result: Dictionary = {"ok": true, "code": "EQUIPMENT_SAVED"}
	match request.action:
		"craft":
			var definition: Dictionary = recipe(request.kind)
			for resource: String in definition.inputs: data.stock[resource] -= int(definition.inputs[resource])
			if data.anchor is Dictionary:
				var worker: Dictionary = member(data, str(request.resident_id))
				Economy.Areas.release(data, worker)
				worker.order = "wait"
				worker.paused_order = ""
				worker.stage = "outbound"
				worker.work = 0.0
				_work_contract(data)
				var sequence: int = int(data[FIELD].next_work)
				var identity: String = Ids.scoped("equipment_work", data.id, str(sequence))
				data[FIELD].job = {"id": identity, "sequence": sequence, "resident_id": request.resident_id,
					"kind": request.kind, "recipe_id": _craft_recipe_id(request.kind), "recipe_revision": definition.revision,
					"state": "working", "progress": 0.0}
				data[FIELD].next_work = sequence + 1
				result.work_id = identity
				result.code = "EQUIPMENT_WORK_STARTED"
			else:
				# Existing planar fixtures retain their supported paid receipt path.
				var created: Array[String] = _complete_recipe(data, request.kind, _craft_recipe_id(request.kind))
				result.item_id = created[0]
				result.item_ids = created
		"pause_craft", "resume_craft":
			job(data).state = "paused" if request.action == "pause_craft" else "working"
			result.code = "EQUIPMENT_WORK_PAUSED" if request.action == "pause_craft" else "EQUIPMENT_WORK_STARTED"
		"cancel_craft":
			var pending_recipe: Dictionary = _receipt_recipe(str(job(data).recipe_id), str(job(data).kind))
			for resource: String in pending_recipe.inputs:
				data.stock[resource] += int(pending_recipe.inputs[resource])
			data[FIELD].job = {}
			result.code = "EQUIPMENT_WORK_CANCELLED"
		"equip":
			var previous: Dictionary = owned(data, request.resident_id, request.slot)
			if not previous.is_empty(): previous.owner_id = ""
			items(data)[request.item_id].owner_id = request.resident_id
			result.item_id = request.item_id
		"return":
			var item: Dictionary = owned(data, request.resident_id, request.slot)
			result.item_id = item.id
			item.owner_id = ""
	return result

static func _create_item(data: Dictionary, kind: String, recipe_id: String = "") -> String:
	var sequence: int = int(data[FIELD].next_sequence)
	var identity: String = Ids.scoped("equipment", data.id, str(sequence))
	if recipe_id.is_empty(): recipe_id = "equipment." + kind
	var definition: Dictionary = _receipt_recipe(recipe_id, kind)
	items(data)[identity] = {"id": identity, "sequence": sequence, "kind": kind,
		"recipe_id": recipe_id, "recipe_revision": definition.revision, "owner_id": ""}
	data[FIELD].next_sequence = sequence + 1
	return identity

static func _complete_recipe(data: Dictionary, kind: String, recipe_id: String) -> Array[String]:
	var definition: Dictionary = _receipt_recipe(recipe_id, kind)
	var item_recipe_id: String = str(definition.get("item_recipe_id", recipe_id))
	var result: Array[String] = []
	for index: int in _outputs(definition):
		result.append(_create_item(data, kind, item_recipe_id))
	return result

static func advance(data: Dictionary, worker: Dictionary, delta: float, rate: float, effects: Array) -> void:
	var pending: Dictionary = job(data)
	if not bound(data, str(worker.id)) or pending.state != "working" or worker.order != "wait" or worker.cargo != "" or worker.blocked: return
	if worker.get("construction_id", "") != "" or worker.get("care_pen_id", "") != "" or Economy.Home.distance(worker.position, data.anchor) > 3.0: return
	if not is_finite(delta) or not is_finite(rate) or delta <= 0.0 or rate <= 0.0: return
	pending.progress = minf(WORK_SECONDS, float(pending.progress) + delta * rate)
	if float(pending.progress) < WORK_SECONDS: return
	_complete_recipe(data, str(pending.kind), str(pending.recipe_id))
	data[FIELD].job = {}
	effects.append({"kind": "changed"})

static func spent(data: Dictionary, resource: String) -> int:
	var total: int = Binding.reserved(data, resource)
	for item: Dictionary in items(data).values(): total += int(_receipt_recipe(str(item.recipe_id), str(item.kind)).get("inputs", {}).get(resource, 0))
	return total

static func unsupported(data: Variant) -> bool:
	if not data is Dictionary or not data.has(FIELD): return false
	var value: Variant = data[FIELD]
	if not value is Dictionary: return false # Malformed, rejected by validation.
	if value.get("schema") != LEGACY_SCHEMA and value.get("schema") != SCHEMA: return true
	var pending: Dictionary = Binding.job(data)
	if not pending.is_empty():
		var definition: Dictionary = _receipt_recipe(str(pending.get("recipe_id", "")), str(pending.get("kind", "")))
		if definition.is_empty() or pending.get("recipe_revision") != definition.get("revision"): return true
	if value.get("items") is Dictionary:
		for item: Variant in value.items.values():
			if not item is Dictionary: continue
			var definition: Dictionary = _receipt_recipe(str(item.get("recipe_id", "")), str(item.get("kind", "")))
			if definition.is_empty() or item.get("recipe_revision") != definition.get("revision"): return true
	return false

static func validate(data: Dictionary) -> String:
	if not data.has(FIELD): return "" # Old states have no equipment, no free gifts.
	var value: Variant = data[FIELD]
	if not value is Dictionary or (value.get("schema") != LEGACY_SCHEMA and value.get("schema") != SCHEMA) or not value.get("items") is Dictionary or value.items.size() > MAX_ITEMS or not Economy.integer(value.get("next_sequence"), 1, MAX_ITEMS + 1): return "Ungültiger persönlicher Ausrüstungsvertrag."
	if value.size() != (5 if value.schema == SCHEMA else 3) or int(value.next_sequence) != value.items.size() + 1: return "Ungültige Herstellungsfolge."
	if value.schema == SCHEMA:
		if not Economy.integer(value.get("next_work"), 1, 1000000000) or not value.get("job") is Dictionary: return "Ungültiger Werkbankauftrag."
		var pending: Dictionary = value.job
		if not pending.is_empty():
			var resident: Dictionary = member(data, str(pending.get("resident_id", "")))
			var definition: Dictionary = _receipt_recipe(str(pending.get("recipe_id", "")), str(pending.get("kind", "")))
			if pending.size() != 8 or resident.is_empty() or definition.is_empty() or not Economy.integer(pending.get("sequence"), 1, int(value.next_work) - 1) or pending.get("id") != Ids.scoped("equipment_work", str(data.id), str(int(pending.get("sequence", 0)))) or pending.get("recipe_revision") != definition.get("revision"): return "Ungültiger Werkbankbeleg."
			if int(pending.sequence) != int(value.next_work) - 1 or pending.get("state") not in ["working", "paused"] or not Economy.number(pending.get("progress"), 0, WORK_SECONDS) or float(pending.progress) >= WORK_SECONDS or items(data).size() + _outputs(definition) > MAX_ITEMS or int(data.get("tools", 0)) != 1: return "Ungültiger Werkbankfortschritt."
			for resource: String in definition.inputs:
				if Economy.reserve(data, resource) > 48: return "Werkbankmaterial hat keinen sicheren Rückgabeplatz."
			if resident.order != "wait" or resident.get("paused_order", "") != "" or resident.cargo != "" or resident.get("construction_id", "") != "" or resident.get("care_pen_id", "") != "" or resident.get("resource_area_id", "") != "" or resident.get("resource_source_id", "") != "" or resident.get("workplace_id", "") != "": return "Werkbankbewohner ist doppelt zugewiesen."
	var seen: Dictionary = {}
	var slots: Dictionary = {}
	for identity: Variant in value.items:
		var item: Variant = value.items[identity]
		if not item is Dictionary or item.size() != 6 or item.get("kind") not in KINDS or not Economy.integer(item.get("sequence"), 1, int(value.next_sequence) - 1): return "Ungültiger Ausrüstungsgegenstand."
		var definition: Dictionary = _receipt_recipe(str(item.get("recipe_id", "")), str(item.get("kind", "")))
		if definition.is_empty() or item.get("recipe_revision") != definition.revision: return "Nicht unterstützter Herstellungsbeleg."
		if item.get("id") != identity or identity != Ids.scoped("equipment", str(data.id), str(int(item.sequence))) or seen.has(int(item.sequence)) or not item.get("owner_id") is String: return "Ungültige Ausrüstungskennung."
		seen[int(item.sequence)] = true
		if item.owner_id == "": continue
		if member(data, item.owner_id).is_empty(): return "Ausrüstung gehört keinem eindeutigen Bewohner dieses Dorfes."
		var key: String = item.owner_id + ":" + KINDS[item.kind]
		if slots.has(key): return "Ein persönlicher Platz enthält zwei Gegenstände."
		slots[key] = true
	# Paid receipts consume the same original/produced resource budget. Copies
	# with new IDs cannot manufacture equipment while retaining those materials.
	for resource: String in ["wood", "stone", "fiber", "metal"]:
		var paid: int = spent(data, resource) + Economy.PlowBinding.spent(data, resource) + (Path.paid_stone(data) if resource == "stone" else 0)
		if paid == 0: continue
		var produced: int = Economy.Industry.metal_produced(data) if resource == "metal" else int(data.get("economy", {}).get("produced", {}).get(resource, 0))
		var original: int = 48 if resource in ["wood", "stone"] else 0
		if Economy.remaining(data, resource) + Economy.goods(data, resource) + paid > original + produced + Economy.LocalSources.initial(data, resource) + Economy.Freight.net(data, resource): return "Ausrüstung wurde ohne Materialverbrauch vervielfacht."
	return ""
