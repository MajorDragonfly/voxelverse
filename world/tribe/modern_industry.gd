extends RefCounted
## Saved M8 processor contract. Inputs are reserved once when a batch starts;
## simulation time at the built workplace is the only progress author.
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Energy = preload("res://world/tribe/modern_energy.gd")
const Areas = preload("res://world/tribe/resource_area_model.gd")
const EquipmentBinding = preload("res://world/tribe/resident_equipment_binding.gd")
const Freight = preload("res://world/tribe/transport/freight_ledger.gd")
const SCHEMA: int = 1
const BUILD_KIND: String = "smelter"
const ORDER: String = "smelt"
const INPUT_ORE: int = 12
const OUTPUT_METAL: int = 6
const WORK_SECONDS: float = 12.0

static func install(economy: Dictionary) -> void:
	economy["industry"] = {"schema": SCHEMA, "next_batch": 1, "completed_batches": 0, "batch": {}}

static func empty(value: Variant) -> bool:
	return value is Dictionary and value == {"schema": SCHEMA, "next_batch": 1, "completed_batches": 0, "batch": {}}

static func unsupported(value: Variant) -> bool:
	if not value is Dictionary: return false
	if value.get("schema") != SCHEMA: return true
	var batch: Variant = value.get("batch")
	return batch is Dictionary and not batch.is_empty() and (batch.get("schema") != SCHEMA or batch.get("recipe_id") != "smelting.ore_to_metal" or batch.get("recipe_revision") != 1)

static func site(data: Dictionary) -> Dictionary:
	return data.get("economy", {}).get("stations", {}).get(BUILD_KIND, {})

static func target(data: Dictionary) -> Variant:
	return site(data).get("position", data.get("anchor"))

static func active(data: Dictionary) -> bool:
	return not data.get("economy", {}).get("industry", {}).get("batch", {}).is_empty()

static func _metal_capacity_used(data: Dictionary) -> int:
	var used: int = int(data.get("stock", {}).get("metal", 0)) + Freight.amount(data, "held", "metal") + EquipmentBinding.reserved(data, "metal")
	var recovering: bool = data.get("project", {}).get("control", {}).get("state") == "recovering"
	if recovering: used += int(data.project.get("delivered_materials", {}).get("metal", 0))
	for member: Dictionary in data.get("members", []):
		if member.get("cargo") != "metal": continue
		if member.get("construction_id", "") == "" or recovering: used += 1
	return used

static func start_problem(data: Dictionary, worker_id: String) -> String:
	if site(data).is_empty(): return "Baue zuerst eine Schmelzhütte."
	if active(data):
		if str(data.economy.industry.batch.get("worker_id", "")) != worker_id: return "Ein Schmelzauftrag läuft bereits."
		return "" if data.get("members", []).any(func(member: Dictionary) -> bool: return str(member.get("id", "")) == worker_id) else "Der Schmelzauftrag gehört keinem Bewohner."
	if int(data.get("stock", {}).get("ore", 0)) < INPUT_ORE: return "Für den Schmelzauftrag fehlen 12 Erz."
	if _metal_capacity_used(data) + OUTPUT_METAL > 48: return "Im Lager ist kein Platz für 6 Metall."
	if not data.get("members", []).any(func(member: Dictionary) -> bool: return str(member.get("id", "")) == worker_id): return "Wähle einen Bewohner für die Schmelzhütte."
	return ""

static func start(data: Dictionary, worker_id: String) -> String:
	var problem: String = start_problem(data, worker_id)
	if not problem.is_empty(): return problem
	if active(data):
		for member: Dictionary in data.members:
			if str(member.id) == worker_id:
				_assign(data, member)
				return ""
	var industry: Dictionary = data.economy.industry
	var sequence: int = int(industry.next_batch)
	data.stock.ore -= INPUT_ORE
	industry.next_batch = sequence + 1
	industry.batch = {"schema": SCHEMA, "id": Ids.scoped("smelting_batch", data.id, str(sequence)), "sequence": sequence,
		"recipe_id": "smelting.ore_to_metal", "recipe_revision": 1, "worker_id": worker_id,
		"ore_reserved": INPUT_ORE, "metal_output": OUTPUT_METAL, "progress": 0.0}
	for member: Dictionary in data.members:
		if str(member.id) == worker_id:
			# Only a running shift returns to the mine. A paused miner, an
			# unassigned gatherer and batches saved before this flag stay idle.
			if member.get("profession") == "miner" and member.get("order") == "ore" and data.economy.stations.has("mine"):
				industry.batch["resume_mining"] = true
			_assign(data, member)
			break
	return ""

static func assigned_worker(data: Dictionary) -> String:
	return str(data.get("economy", {}).get("industry", {}).get("batch", {}).get("worker_id", ""))

static func _assign(data: Dictionary, member: Dictionary) -> void:
	if member.get("resource_area_id", "") != "": Areas.release(data, member)
	member.erase("resource_source_id")
	member.order = ORDER
	member.paused_order = ""
	member.work = 0.0
	member.stage = "return" if member.get("cargo", "") != "" else "outbound"
	member.workplace_id = site(data).id

static func advance(data: Dictionary, member: Dictionary, delta: float, rate: float, effects: Array) -> void:
	var industry: Dictionary = data.economy.industry
	var batch: Dictionary = industry.batch
	if batch.is_empty() or str(batch.worker_id) != str(member.id) or delta <= 0.0: return
	if Home.distance(member.position, target(data)) > 3.0: return
	if not is_finite(delta) or not is_finite(rate) or rate <= 0.0: return
	var needed := maxf(0.0, WORK_SECONDS - float(batch.progress)) / rate
	var active_seconds := minf(delta, needed)
	# Completing an already full batch recovers the output without awarding
	# time again. Clamp the final step exactly even with a fractional rate.
	# A scheduler delta is the difference of two (potentially large) clock
	# readings. Ignore sub-nanosecond cancellation, never bill extra energy.
	batch.progress = WORK_SECONDS if needed - delta <= 1.0e-9 else float(batch.progress) + active_seconds * rate
	Energy.observe_powered_work(data, BUILD_KIND, active_seconds)
	effects.append({"kind": "changed", "smelting_seconds": active_seconds})
	if float(batch.progress) < WORK_SECONDS: return
	data.stock.metal += int(batch.metal_output)
	industry.completed_batches += 1
	industry.batch = {}
	member.order = "ore" if batch.get("resume_mining", false) and member.get("profession") == "miner" and data.economy.stations.has("mine") else "wait"
	member.workplace_id = ""
	member.work = 0.0
	member.stage = "outbound"
	effects.append({"kind": "smelting", "data": {"tribe_id": data.id, "worker_id": member.id, "metal": OUTPUT_METAL}})

static func ore_spent(data: Dictionary) -> int:
	return (int(data.get("economy", {}).get("industry", {}).get("next_batch", 1)) - 1) * INPUT_ORE

static func metal_produced(data: Dictionary) -> int:
	return int(data.get("economy", {}).get("industry", {}).get("completed_batches", 0)) * OUTPUT_METAL

static func validate(data: Dictionary) -> String:
	var industry: Variant = data.get("economy", {}).get("industry")
	if not industry is Dictionary or industry.get("schema") != SCHEMA or not _integer(industry.get("next_batch"), 1, 1000000000) or not _integer(industry.get("completed_batches"), 0, 999999999) or not industry.get("batch") is Dictionary:
		return "Ungültiger Industrievertrag."
	var batch: Dictionary = industry.batch
	var has_batch: int = 0 if batch.is_empty() else 1
	if int(industry.next_batch) - 1 != int(industry.completed_batches) + has_batch: return "Schmelzfolgen widersprechen sich."
	if not batch.is_empty():
		var sequence: int = int(industry.next_batch) - 1
		if not batch.get("resume_mining", false) is bool: return "Ungültige Bergarbeit nach der Schmelze."
		if batch.get("resume_mining", false):
			if not data.economy.stations.has("mine") or not data.members.any(func(member: Dictionary) -> bool: return member.get("id") == batch.get("worker_id") and member.get("profession") == "miner"):
				return "Für die Rückkehr zur Mine fehlt die Arbeitsstelle oder der Beruf."
		if batch.get("schema") != SCHEMA or batch.get("id") != Ids.scoped("smelting_batch", data.id, str(sequence)) or batch.get("sequence") != sequence or batch.get("recipe_id") != "smelting.ore_to_metal" or batch.get("recipe_revision") != 1 or batch.get("ore_reserved") != INPUT_ORE or batch.get("metal_output") != OUTPUT_METAL or not _number(batch.get("progress"), 0.0, WORK_SECONDS): return "Ungültiger Schmelzauftrag."
		if not data.members.any(func(member: Dictionary) -> bool: return str(member.get("id", "")) == str(batch.get("worker_id", ""))): return "Der Schmelzauftrag gehört keinem Bewohner."
	if int(data.stock.get("metal", 0)) > metal_produced(data) + Freight.net(data, "metal"): return "Metall wurde vervielfacht."
	return ""

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))
