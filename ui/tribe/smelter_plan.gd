extends VBoxContainer
## Read-only route from this village's own ledger to powered smelting.
## Placement, gathering, reservation and saving stay with the ordinary orders.
const Economy = preload("res://world/tribe/village_economy.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const Energy = preload("res://world/tribe/modern_energy.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/progression_style.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")

var controller: Node
var present_order: Callable
var status: Label
var action: Button
var offer := {}
var _pressed := {}

func _ready() -> void:
	status = Style.label("", 16, Style.SOCIAL)
	status.name = "SmelterProgress"
	add_child(status)
	action = Style.button("")
	action.name = "SmelterNext"
	action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	action.button_down.connect(func() -> void: _pressed = offer)
	action.pressed.connect(_request)
	add_child(action)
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
	var step := next_step(data, int(get_node("/root/GameState").current_phase))
	visible = not step.is_empty()
	if not visible: return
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
		status.text += "  ·  " + Presentation.power_meter(Energy.progress(data))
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
	status.text = Text.format_text("M8_FURNACE_ACTIVE", {"name": worker.get("name", ""), "ore": batch.ore_reserved,
		"metal": batch.metal_output, "percent": floori(100.0 * float(batch.progress) / Industry.WORK_SECONDS)})
	action.disabled = true
	action.text = Text.text("M8_SMELTING")
	if worker.get("order") == "wait":
		action.text = Text.format_text("M8_FURNACE_RESUME", {"name": worker.name})
		action.disabled = controller.selected != [step.worker] or controller.gathering_pending or get_tree().paused

func _request() -> void:
	var shown := _pressed
	_pressed = {}
	if shown.is_empty() or not action.is_visible_in_tree() or not controller.is_active(): return
	refresh(controller.village())
	if shown == offer and not action.disabled:
		controller.request_panel_order(shown.order)
