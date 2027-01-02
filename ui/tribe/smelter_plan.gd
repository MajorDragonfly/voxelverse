extends VBoxContainer
## Read-only route from this village's own ledger to powered smelting.
## Placement, gathering, reservation and saving stay with the ordinary orders.
const Economy = preload("res://world/tribe/village_economy.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const Sites = preload("res://world/tribe/settlement_collection.gd")
const Freight = Sites.SiteTransport
const Energy = preload("res://world/tribe/modern_energy.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/progression_style.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")
const Focus = preload("res://core/progression/modern_focus.gd")
const Assignments = preload("res://world/tribe/resident_equipment_runtime.gd")
const Icons = preload("res://ui/design/field_icons.gd")

var controller: Node
var present_order: Callable
var status: Label
var action: Button
var offer := {}
var _pressed := {}
var reserve: Button
var _reserve_offer := {}
var _reserve_pressed := {}
var partner: Button
var _link := {}
var _link_pressed := {}

func _ready() -> void:
	status = Style.label("", 16, Style.SOCIAL)
	status.name = "SmelterProgress"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(status)
	action = Style.button("")
	action.name = "SmelterNext"
	action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	action.button_down.connect(func() -> void: _pressed = offer)
	action.pressed.connect(_request)
	add_child(action)
	reserve = Style.button("")
	reserve.name = "OreReserve"
	reserve.icon = Icons.icon("ore", 18)
	reserve.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reserve.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	reserve.button_down.connect(func() -> void: _reserve_pressed = _reserve_offer)
	reserve.pressed.connect(_request_reserve)
	add_child(reserve)
	partner = Style.button("")
	partner.name = "FoundryPartner"
	partner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	partner.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	partner.button_down.connect(func() -> void: _link_pressed = _link)
	partner.pressed.connect(_request_link)
	add_child(partner)
	hide()

static func next_step(data: Dictionary, phase: int) -> Dictionary:
	if phase not in [2, 3] or not Economy.MedievalTechnology.unlocked(data, Economy.MedievalTechnology.STORAGE): return {}
	if Industry.active(data):
		var batch: Dictionary = data.economy.industry.batch
		return {"order": Industry.ORDER, "target": "batch", "missing": 0, "batch": batch.id, "worker": batch.worker_id}
	if not data.project.is_empty() or int(data.tools) == 0: return {}
	var stations: Dictionary = data.economy.stations
	# Imported ore can feed an existing furnace even without a local mine.
	if not stations.has("mine") and int(data.stock.ore) < Industry.INPUT_ORE: return _building(data, "mine")
	if not stations.has(Industry.BUILD_KIND): return _building(data, Industry.BUILD_KIND)
	if not stations.has(Energy.SOURCE) and int(data.stock.metal) >= int(Economy.COSTS[Energy.SOURCE].metal):
		return _building(data, Energy.SOURCE)
	var need := maxi(0, Industry.INPUT_ORE - int(data.stock.ore))
	return {"order": "ore" if need > 0 else Industry.ORDER, "target": Industry.BUILD_KIND, "missing": need}

static func _building(data: Dictionary, kind: String) -> Dictionary:
	var step := Housing.next_material(data, kind, Economy.COSTS[kind])
	if step.is_empty(): step = {"order": kind, "missing": 0, "target": kind}
	step["build"] = true
	return step

static func _price(data: Dictionary, kind: String) -> String:
	var parts := PackedStringArray([Text.text(Presentation.PROJECTS[kind])])
	for item: String in Economy.COSTS[kind]:
		parts.append("%s %d/%d" % [Presentation.resource_title(item), data.stock[item], Economy.COSTS[kind][item]])
	return "  ·  ".join(parts)

func refresh(data: Dictionary) -> void:
	offer = {}
	_reserve_offer = {}
	_link = {}
	var state := get_node("/root/GameState")
	var step := next_step(data, int(state.current_phase))
	visible = not step.is_empty()
	if not visible: return
	_refresh_reserve(data)
	status.tooltip_text = ""
	var focus: String = state.industrial_focus()
	_show_order(data, step)
	_show_rates(data, step, focus)
	if step.target == "mine" and not focus.is_empty():
		_show_link(data, state.campaign.data)
	partner.visible = not _link.is_empty()

## An alternative to the local mine. Construction and transport remain
## ordinary orders. Switching management never sends a shipment by itself.
static func partner_step(data: Dictionary, source: Dictionary) -> Dictionary:
	if not Freight.shared_mine(source, data) or not data.project.is_empty() or Industry.active(data): return {}
	if int(data.tools) == 0 or int(data.stock.ore) >= Industry.INPUT_ORE: return {}
	if Industry.site(data).is_empty(): return _building(data, Industry.BUILD_KIND)
	var metal := Freight.return_metal(data)
	return {"order": "metal" if metal > 0 else "ore", "remaining": metal}

func _show_link(data: Dictionary, campaign: Dictionary) -> void:
	var body: Dictionary = controller.body()
	if not body.has("settlements") or "ore" not in Freight.kinds(body, campaign): return
	for id: String in Sites.ids(body):
		if id == data.id: continue
		var plan := partner_step(data, Sites.village(body, id))
		if plan.is_empty(): continue
		var values := {"site": Text.text("SETTLEMENT_HOME" if id == Sites.origin_id(body) else "SETTLEMENT_OUTPOST")}
		var order: String = plan.order
		if plan.get("build", false):
			order = present_order.call(partner, data, plan)
			values["action"] = partner.text
			values["wood"] = Economy.COSTS.smelter.wood
			values["stone"] = Economy.COSTS.smelter.stone
			partner.text = Text.format_text("M8_LINK_BUILD", values)
		else:
			var moving := Freight.active(body)
			partner.disabled = moving or controller.gathering_pending or get_tree().paused
			values["have"] = int(data.stock.ore)
			values["total"] = Industry.INPUT_ORE
			values["left"] = plan.remaining
			var key := "M8_LINK_BACK" if order == "metal" else "M8_LINK_SOURCE"
			partner.text = Text.format_text("M8_LINK_SHIPPING" if moving else key, values)
			partner.icon = Icons.icon(order, 18)
			partner.set_meta("plan_order", "")
		partner.disabled = partner.disabled or controller.settlements.busy
		partner.tooltip_text = Text.text("M8_LINK_ABOUT")
		_link = {"site": data.id, "source": id, "order": order, "build": plan.get("build", false),
			"residents": controller.selected.duplicate()}
		return

func _request_link() -> void:
	var shown := _link_pressed
	_link_pressed = {}
	if shown.is_empty() or not partner.is_visible_in_tree() or not controller.is_active(): return
	refresh(controller.village())
	if shown != _link or partner.disabled: return
	if shown.build:
		controller.request_panel_order(shown.order)
	elif shown.order == "metal":
		controller.panel.open_regional_place(false, shown.source, "metal")
	elif await controller.settlements.select(shown.source):
		if controller.is_active() and controller.village().id == shown.source:
			controller.panel.open_regional_place(false, shown.site, "ore")

func _show_order(data: Dictionary, step: Dictionary) -> void:
	var order: String = present_order.call(action, data, step)
	offer = {"site": data.id, "order": order, "target": step.target, "residents": controller.selected.duplicate(), "batch": step.get("batch", "")}
	action.tooltip_text = ""
	if step.target == "batch":
		_show_batch(data, step)
		return
	if step.get("build", false):
		status.text = _price(data, step.target)
		if order == step.target: action.tooltip_text = Text.text("TRIBE_STATION_HINT")
		return
	status.text = Text.format_text("M8_FURNACE_STOCK", {"ore": int(data.stock.ore), "required": Industry.INPUT_ORE, "metal": int(data.stock.metal)})
	if data.economy.stations.has(Energy.SOURCE):
		var power := Energy.progress(data)
		status.text += "\n" + Text.format_text("M8_FURNACE_WIND", {"time": Text.number(power.powered_seconds, 1)})
		status.tooltip_text = Presentation.power_meter(power)
	if order == Industry.ORDER:
		action.tooltip_text = Text.text("M8_SMELT_HINT")
		if controller.selected.size() != 1:
			action.disabled = true
			action.text = Text.text("M8_SMELT_ONE")
		elif not Industry.start_problem(data, controller.selected[0]).is_empty():
			action.disabled = true
			action.text = Text.text("M8_SMELT_SPACE")
	elif order == "ore" and not action.disabled and controller.selected.all(func(id: String) -> bool: return controller.member_record(id).get("order") == "ore"):
		action.disabled = true
		action.text = Text.text("M8_ORE_IN_PROGRESS")

func _show_batch(data: Dictionary, step: Dictionary) -> void:
	var worker: Dictionary = controller.member_record(step.worker)
	var batch: Dictionary = data.economy.industry.batch
	status.text = Text.format_text("M8_FURNACE_ACTIVE", {"name": worker.get("name", ""), "ore": int(batch.ore_reserved),
		"metal": int(batch.metal_output), "percent": floori(100.0 * float(batch.progress) / Industry.WORK_SECONDS)})
	action.disabled = true
	action.text = Text.text("M8_SMELTING")
	if worker.get("order") == "wait":
		action.text = Text.format_text("M8_FURNACE_RESUME", {"name": worker.name})
		action.disabled = controller.selected != [step.worker] or controller.gathering_pending or get_tree().paused

## Work time excludes walking and stops for food or water. Use the same
## worker rate, recipe and local research as the live village simulation.
static func work_seconds(data: Dictionary, focus: String, worker_rate: float) -> float:
	var progress := float(data.economy.industry.batch.get("progress", 0.0))
	return maxf(0.0, Industry.WORK_SECONDS - progress) / (worker_rate * Focus.rate(focus, Industry.ORDER, data))

func _show_rates(data: Dictionary, step: Dictionary, focus: String) -> void:
	var working: bool = step.target == "batch"
	if working or (step.order == Industry.ORDER and not action.disabled):
		var worker: Dictionary = controller.member_record(step.worker if working else controller.selected[0])
		if not worker.is_empty():
			var seconds := work_seconds(data, focus, controller._work_rate(worker))
			status.text += "  ·  " + Text.format_text("M8_SMELT_TIME" if working else "M8_SMELT_YIELD",
				{"amount": Industry.OUTPUT_METAL, "time": Text.number(ceilf(seconds * 10.0) / 10.0, 1)})
	var gain := roundi((Focus.RATE - 1.0) * 100.0)
	if Focus.rate(focus, "ore", data) > 1.0:
		status.text += "\n" + Text.format_text("M8_MINE_GAIN", {"percent": gain})
	elif Focus.rate(focus, Industry.ORDER, data) > 1.0:
		status.text += "\n" + Text.format_text("M8_SMELT_GAIN", {"percent": gain})
	if not reserve.visible: return
	var workers := 0
	for person: Dictionary in data.members:
		if person.profession == "miner" and person.order == "ore": workers += 1
	if workers > 0: status.text += "\n" + reserve_status(data, workers)

static func reserve_status(data: Dictionary, workers: int) -> String:
	var stored := int(data.stock.ore)
	var held := Economy.reserve(data, "ore") - stored
	var target := Economy.target(data, "ore")
	if stored >= target:
		return Text.format_text("M8_RESERVE_FULL", {"workers": workers, "target": target})
	var line := Text.format_text("M8_RESERVE_COUNT", {"workers": workers, "stored": stored, "target": target})
	if held > 0: line += "  ·  " + Text.format_text("M8_RESERVE_HELD", {"held": held})
	return line

## Do not silently override another occupation, a paused trip or a carried
## resource. The ordinary profession list remains available for job changes.
static func reserve_order(person: Dictionary) -> String:
	if person.is_empty() or person.profession not in ["none", "miner"]: return ""
	if person.order not in ["wait", "ore"] or person.get("paused_order", "") not in ["", "ore"]: return ""
	if person.cargo != "" or person.construction_id != "" or person.care_pen_id != "": return ""
	if person.get("resource_area_id", "") != "" or person.get("resource_source_id", "") != "": return ""
	return "none" if person.profession == "miner" and person.order == "ore" else "miner"

func _refresh_reserve(data: Dictionary) -> void:
	reserve.visible = data.economy.stations.has("mine")
	if not reserve.visible: return
	reserve.text = Text.text("M8_RESERVE_NEED")
	reserve.tooltip_text = Text.text("M8_RESERVE_HINT")
	reserve.disabled = true
	if controller.selected.size() != 1: return
	var id: String = controller.selected[0]
	var person: Dictionary = controller.member_record(id)
	if person.is_empty() or not controller.actors.has(id): return
	var name_text := Presentation.resident_title(person, controller.actors[id] == controller.player)
	if Industry.assigned_worker(data) == id and data.economy.industry.batch.get("resume_mining", false):
		reserve.text = Text.format_text("M8_RESERVE_RETURN", {"name": name_text})
		return
	var job := reserve_order(person)
	if job.is_empty():
		if person.order == "ore" and person.cargo == "ore":
			reserve.text = Text.format_text("M8_RESERVE_DELIVER", {"name": name_text})
		return
	if not is_instance_valid(controller.domestication) or Economy.EquipmentBinding.bound(data, id) or Assignments.workshop_reserved(controller, id): return
	_reserve_offer = {"site": data.id, "worker": id, "job": job, "order": person.order, "profession": person.profession}
	reserve.text = Text.format_text("M8_RESERVE_STOP" if job == "none" else "M8_RESERVE_HIRE",
		{"name": name_text, "count": Economy.target(data, "ore")})
	reserve.disabled = controller.gathering_pending or get_tree().paused

func _request_reserve() -> void:
	var shown := _reserve_pressed
	_reserve_pressed = {}
	if shown.is_empty() or not reserve.is_visible_in_tree() or not controller.is_active(): return
	refresh(controller.village())
	if shown == _reserve_offer and not reserve.disabled:
		controller.assign_profession(shown.job)

func _request() -> void:
	var shown := _pressed
	_pressed = {}
	if shown.is_empty() or not action.is_visible_in_tree() or not controller.is_active(): return
	refresh(controller.village())
	if shown == offer and not action.disabled:
		controller.request_panel_order(shown.order)
