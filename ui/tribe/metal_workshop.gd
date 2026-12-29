extends VBoxContainer
## Short route to the existing series recipe. A click selects a resident,
## calls one to the warehouse, starts a job OR equips one specific item.
const Gear = preload("res://world/tribe/resident_equipment_model.gd")
const Runtime = preload("res://world/tribe/resident_equipment_runtime.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")
const Style = preload("res://ui/progression_style.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")

signal show_job

var controller: Node
var status: Label
var action: Button
var offer := {}
var _pressed := {}

func _ready() -> void:
	status = Style.label("", 16, Style.SOCIAL)
	status.name = "MetalToolsStatus"
	add_child(status)
	action = Style.button("")
	action.name = "MetalToolsNext"
	Symbols.apply(action, "tools", 18)
	action.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	action.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	action.button_down.connect(func() -> void: _pressed = offer)
	action.pressed.connect(_request)
	add_child(action)
	hide()

## Only the series units count toward the research goal. Legacy single
## tools remain usable and never get silently exchanged.
static func tools(data: Dictionary) -> Dictionary:
	var recipe := Gear.recipe("metal_tool")
	var owners := {}
	var free: Array[Dictionary] = []
	for item: Dictionary in Gear.items(data).values():
		if item.recipe_id != recipe.item_recipe_id or item.kind != "metal_tool": continue
		if item.owner_id == "": free.append(item)
		else: owners[item.owner_id] = true
	free.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.sequence) < int(b.sequence))
	return {"owners": owners, "free": free, "goal": int(recipe.outputs), "cost": int(recipe.inputs.metal)}

static func next_action(data: Dictionary, summary: Dictionary, selected: Array, unavailable: Array) -> Dictionary:
	if summary.owners.size() >= summary.goal: return {}
	var job := Gear.job(data)
	if not job.is_empty():
		return {"action": "job", "resident_id": job.resident_id, "work_id": job.id}
	var craft: bool = summary.free.is_empty()
	if craft and int(data.stock.metal) < summary.cost: return {"action": "stock"}
	var choices := []
	for member: Dictionary in data.members:
		if member.id in unavailable or member.blocked or member.cargo != "" or member.paused_order != "": continue
		if member.construction_id != "" or member.care_pen_id != "" or member.stage in ["meal", "drink"]: continue
		if not craft and summary.owners.has(member.id): continue
		if Gear.Economy.Path.bound(data, member.id) or Gear.Economy.PlowBinding.bound(data, member.id): continue
		if member.order not in ["wait", "wood", "stone", "fiber", "ore"]: continue
		if member.get("resource_area_id", "") != "" or member.get("workplace_id", "") != "": continue
		var near := Gear.Economy.Home.distance(member.position, data.anchor) <= 3.0
		var direct: bool = near and (not craft or member.order == "wait")
		var rank: int = 0 if direct else (1 if member.order == "wait" else 2)
		if selected == [member.id]: rank = -1
		choices.append({"id": member.id, "rank": rank, "direct": direct, "order": member.order})
	if choices.is_empty(): return {"action": "busy"}
	var best: Dictionary = choices[0]
	for candidate: Dictionary in choices:
		if candidate.rank < best.rank: best = candidate
	if selected != [best.id]: return {"action": "select", "resident_id": best.id}
	if not best.direct: return {"action": "call", "resident_id": best.id, "order": best.order}
	if craft: return {"action": "craft", "resident_id": best.id, "kind": "metal_tool"}
	return {"action": "equip", "resident_id": best.id, "item_id": summary.free[0].id, "slot": "tool"}

func refresh(data: Dictionary) -> void:
	offer = {}
	visible = int(get_node("/root/GameState").current_phase) in [2, 3] \
		and data.economy.stations.has("smelter") and Gear.Economy.MedievalTechnology.unlocked(data, Gear.Economy.MedievalTechnology.STORAGE) \
		and (int(data.stock.metal) > 0 or int(data.economy.industry.completed_batches) > 0)
	if not visible: return
	var summary := tools(data)
	var unavailable := []
	for resident: Dictionary in data.members:
		if not controller.actors.has(resident.id) or Runtime.workshop_reserved(controller, resident.id):
			unavailable.append(resident.id)
	var choice := next_action(data, summary, controller.selected, unavailable)
	status.text = Text.format_text("M8_TOOLS_STATUS", {"used": summary.owners.size(), "goal": summary.goal, "free": summary.free.size()})
	action.visible = not choice.is_empty()
	if choice.is_empty(): return
	var id: String = choice.get("resident_id", "")
	var person := Gear.member(data, id)
	var values := {"name": person.get("name", ""), "cost": summary.cost, "count": summary.goal}
	var request := choice.merged({"village_id": data.id})
	action.disabled = controller.gathering_pending or get_tree().paused
	action.tooltip_text = Text.text("EQUIPMENT_EFFECTS_HINT")
	var previous := ""
	match choice.action:
		"stock":
			action.disabled = true
			action.text = Text.format_text("M8_TOOLS_STOCK", {"missing": int(summary.cost) - int(data.stock.metal)})
		"busy":
			action.disabled = true
			action.text = Text.text("M8_TOOLS_BUSY")
		"job":
			var job := Gear.job(data)
			values["item"] = Text.text("EQUIPMENT_KIND_" + str(job.kind).to_upper())
			values["percent"] = floori(float(job.progress) * 100.0 / Gear.WORK_SECONDS)
			action.text = Text.format_text("M8_TOOLS_JOB_PAUSED" if job.state == "paused" else "M8_TOOLS_JOB", values)
		"select": action.text = Text.format_text("M8_TOOLS_SELECT", values)
		"call":
			action.disabled = action.disabled or not controller.navigation.is_ready()
			values["order"] = Presentation.activity_title(choice.order)
			action.text = Text.format_text("M8_TOOLS_CALL" if choice.order == "wait" else "M8_TOOLS_CHANGE", values)
		"craft", "equip":
			var reason := Gear.preflight(data, request)
			if not reason.is_empty():
				action.disabled = true
				action.text = Text.text(reason)
			elif choice.action == "craft":
				action.text = Text.format_text("M8_TOOLS_CRAFT", values)
			else:
				var prior := Gear.owned(data, id, "tool")
				previous = prior.get("id", "")
				values["number"] = int(summary.free[0].sequence)
				if not prior.is_empty(): values["old"] = Text.text("EQUIPMENT_KIND_" + str(prior.kind).to_upper())
				action.text = Text.format_text("M8_TOOLS_EQUIP" if prior.is_empty() else "M8_TOOLS_REPLACE", values)
	offer = {"request": request, "selected": controller.selected.duplicate(), "previous": previous}

func _request() -> void:
	var shown := _pressed
	_pressed = {}
	if shown.is_empty() or not action.is_visible_in_tree() or not controller.is_active(): return
	refresh(controller.village())
	if shown != offer or action.disabled: return
	var request: Dictionary = offer.request
	match request.action:
		"select": controller.select_member(request.resident_id)
		"call": controller.request_panel_order("move", controller.anchor())
		"job":
			controller.select_member(request.resident_id)
			if controller.selected == [request.resident_id]: show_job.emit()
		"craft", "equip": controller.resident_equipment_command(request)
