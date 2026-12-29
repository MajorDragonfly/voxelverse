extends RefCounted
## Synchronous owner adapter. Never retain a village/member/actor across a load.
const Model = preload("res://world/tribe/resident_equipment_model.gd")
const Barter = preload("res://world/tribe/neighbors/neighbor_barter.gd")

## Carriers and animal handlers may look idle during a stop. The body
## still owns their assignment until the delivery or handover ends.
static func workshop_reserved(controller: Node, identity: String) -> bool:
	var body: Dictionary = controller.body()
	if controller.SiteTransport.bound(body, identity): return true
	var neighbor: Dictionary = body.get("tribal_neighbor", {})
	if neighbor.get("aid", {}).get("shipments", {}).has(identity): return true
	if Barter.active(neighbor) and neighbor.barter.get("carrier") == identity: return true
	if Model.Economy.Industry.assigned_worker(controller.village()) == identity: return true
	for animal: Dictionary in controller.domestication.current_registry().get("animals", {}).values():
		if animal.get("handler_id") == identity or animal.get("pending", {}).get("actor_id") == identity: return true
	return false

static func command(controller: Node, request: Dictionary) -> Dictionary:
	if not controller.is_active(): return {"ok": false, "code": "EQUIPMENT_INACTIVE"}
	if controller.selected != [request.get("resident_id", "")]: return {"ok": false, "code": "EQUIPMENT_STALE"}
	if controller.SiteTransport.bound(controller.body(), str(request.resident_id)):
		return {"ok": false, "code": "EQUIPMENT_BUSY"}
	if request.get("action") == "craft" and workshop_reserved(controller, str(request.resident_id)):
		return {"ok": false, "code": "EQUIPMENT_BUSY"}
	var data: Dictionary = controller.village()
	var before: Dictionary = data.duplicate(true)
	var result: Dictionary = Model.command(data, request)
	if result.ok:
		# The existing host owns SaveGameService and restores the canonical
		# village (including stock, IDs and both owners) on an atomic write error.
		if not controller._save_economy(before): result = {"ok": false, "code": "EQUIPMENT_SAVE_FAILED"}
	controller.status = str(result.code)
	controller.panel.refresh()
	return result
