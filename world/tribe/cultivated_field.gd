extends RefCounted
## Soil work belongs to the existing garden, never to a second food inventory.
## Cell addresses and IDs derive from its unchanged deposit; only work is saved.
const Home = preload("res://world/home_group/home_group_state.gd")
const Path = preload("res://world/tribe/local_path_model.gd")
const Binding = preload("res://world/tribe/resident_equipment_binding.gd")
const FIELD: String = "cultivated_field"
const Plow = preload("res://world/tribe/field_plow_model.gd")
const PlowBinding = preload("res://world/tribe/field_plow_binding.gd")
const SCHEMA: int = 2
const LEGACY_SCHEMA: int = 1
const VILLAGE_SCHEMA: int = 7
const CELLS: int = 8
const WORK_SECONDS: float = 4.0
const ARRIVAL: float = 0.20
const MAX_BONUS: float = 0.25

static func unsupported(data: Variant) -> bool:
	return data is Dictionary and data.get(FIELD) is Dictionary and Plow.unsupported(data)

static func work(data: Dictionary) -> Array:
	return data.get(FIELD, {}).get("work", [])

static func cell_offset(index: int) -> Vector3:
	return Vector3((index % 4 - 1.5) * 0.4, 0, (index / 4 - 0.5) * 0.75)

static func cell_position(data: Dictionary, index: int) -> Variant:
	return Home.offset_place(data.deposits.food.position, cell_offset(index))

static func cell_id(data: Dictionary, index: int) -> String:
	return str(data.deposits.food.id) + ":soil:" + str(index)

static func next_cell(data: Dictionary) -> int:
	for index in range(work(data).size()):
		if float(work(data)[index]) < WORK_SECONDS: return index
	return -1

static func completed(data: Dictionary) -> int:
	var count: int = 0
	for seconds: float in work(data):
		if seconds >= WORK_SECONDS: count += 1
	return count

static func total_work(data: Dictionary) -> float:
	var total: float = 0.0
	for seconds: float in work(data): total += seconds
	return total

static func growth_rate(data: Dictionary) -> float:
	return 1.0 + MAX_BONUS * float(completed(data)) / CELLS

static func equipped(data: Dictionary, identity: String) -> bool:
	for item: Dictionary in data.get("resident_equipment", {}).get("items", {}).values():
		if item.get("owner_id") == identity and item.get("kind") == "stone_tool": return true
	return false

static func preflight(data: Dictionary, member: Dictionary, allow_blocked: bool = false) -> String:
	if not data.get("anchor") is Dictionary or int(data.get("garden", 0)) != 1: return "FIELD_NEEDS_GARDEN"
	if not equipped(data, str(member.get("id", ""))): return "FIELD_NEEDS_TOOL"
	if data.get("project", {}).get("kind") == Plow.KIND or not PlowBinding.draught(data).is_empty(): return "FIELD_BUSY"
	if Path.bound(data, str(member.get("id", ""))) or Binding.bound(data, str(member.get("id", ""))) or member.get("cargo", "") != "" or member.get("construction_id", "") != "" or member.get("care_pen_id", "") != "" or (member.get("blocked", false) and not allow_blocked): return "FIELD_BUSY"
	for other: Dictionary in data.members:
		if other.order == "cultivate" and other.id != member.id: return "FIELD_BUSY"
	if data.has(FIELD) and next_cell(data) < 0: return "FIELD_COMPLETE"
	return ""

static func install(data: Dictionary) -> void:
	if data.has(FIELD): return
	data[FIELD] = {"schema": LEGACY_SCHEMA, "work": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]}
	# Older binaries must refuse this save before considering an older backup.
	data.schema = maxi(int(data.get("schema", 0)), VILLAGE_SCHEMA)

static func target(data: Dictionary, member: Dictionary) -> Variant:
	var index: int = next_cell(data)
	return cell_position(data, index) if index >= 0 else member.position

static func advance(data: Dictionary, member: Dictionary, delta: float, rate: float, effects: Array) -> void:
	if member.order != "cultivate" or not preflight(data, member).is_empty() or not is_finite(delta) or not is_finite(rate) or delta <= 0.0 or rate <= 0.0: return
	var index: int = next_cell(data)
	if index < 0: return
	var offset: Vector3 = Home.local_offset(cell_position(data, index), member.position)
	# Match physical tangential arrival while allowing the standing body origin
	# above the soil, within the existing three-metre gathering reach.
	if Vector2(offset.x, offset.z).length() > ARRIVAL or absf(offset.y) > 3.0: return
	var seconds: Array = work(data)
	# An arrived step works exactly one real cell. Excess time cannot skip travel.
	seconds[index] = minf(WORK_SECONDS, float(seconds[index]) + delta * rate)
	if next_cell(data) < 0:
		member.order = "wait"
		member.paused_order = ""
	effects.append({"kind": "changed"})

static func _linear_work(seconds: Array) -> bool:
	var partial: bool = false
	for amount: float in seconds:
		if partial and amount != 0.0: return false
		if amount < WORK_SECONDS: partial = true
	return true

static func _same_work(left: Array, right: Array) -> bool:
	for index in range(CELLS):
		if left[index] != right[index]: return false
	return true

static func _reachable_paid_work(seconds: Array) -> bool:
	# A paid plow can inherit any manual prefix, including its partial cell.
	# Reconstruct that baseline plus one real furrow prefix; never accept holes.
	for completed_prefix in range(CELLS + 1):
		var partials: Array = [0.0]
		if completed_prefix < CELLS and seconds[completed_prefix] > 0.0 and seconds[completed_prefix] < WORK_SECONDS:
			partials.append(seconds[completed_prefix])
		for inherited_partial: float in partials:
			var candidate: Array = []
			for index in range(CELLS):
				candidate.append(WORK_SECONDS if index < completed_prefix else inherited_partial if index == completed_prefix else 0.0)
			var possible: bool = true
			for index: int in Plow.CELL_ORDER:
				if seconds[index] < candidate[index]:
					possible = false
					break
				candidate[index] = seconds[index]
				if candidate[index] < WORK_SECONDS: break
			if possible and _same_work(candidate, seconds): return true
	return false

static func validate(data: Dictionary) -> String:
	if not data.has(FIELD):
		for member: Dictionary in data.members:
			if member.order == "cultivate" or member.get("paused_order", "") == "cultivate": return "Feldauftrag ohne Feldvertrag."
		return "Fehlender Feldvertrag." if data.get("schema") == VILLAGE_SCHEMA else ""
	var value: Variant = data[FIELD]
	if (data.get("schema") != VILLAGE_SCHEMA and data.get("schema") != 8) or not data.get("anchor") is Dictionary or data.get("garden") != 1 or not value is Dictionary or value.size() != (4 if value.get("schema") == SCHEMA else 2) or (value.get("schema") != LEGACY_SCHEMA and value.get("schema") != SCHEMA) or not value.get("work") is Array or value.work.size() != CELLS: return "Ungültiger Feldvertrag."
	var plow_problem: String = Plow.validate(data)
	if not plow_problem.is_empty(): return plow_problem
	for seconds: Variant in value.work:
		if not (seconds is int or seconds is float) or not is_finite(float(seconds)) or seconds < 0 or seconds > WORK_SECONDS: return "Ungültiger Feldfortschritt."
	var paid: bool = value.schema == SCHEMA and not value.plow_receipt.is_empty()
	if not (_reachable_paid_work(value.work) if paid else _linear_work(value.work)): return "Feldzellen wurden ohne Wegarbeit übersprungen."
	var workers: int = 0
	for member: Dictionary in data.members:
		if member.order != "cultivate": continue
		workers += 1
		if not preflight(data, member, true).is_empty() or member.get("resource_area_id", "") != "" or member.get("resource_source_id", "") != "" or member.get("workplace_id", "") != "": return "Feldbewohner ist doppelt zugewiesen."
	return "Mehrere Feldbewohner." if workers > 1 else ""
