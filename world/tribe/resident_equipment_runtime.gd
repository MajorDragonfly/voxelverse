extends RefCounted
## Synchronous owner adapter. Never retain a village/member/actor across a load.
const Model = preload("res://world/tribe/resident_equipment_model.gd")
const StorageLedger = preload("res://world/tribe/medieval_storage_ledger.gd")

static func command(controller: Node, request: Dictionary) -> Dictionary:
	if not controller.is_active(): return {"ok": false, "code": "EQUIPMENT_INACTIVE"}
	if controller.selected != [request.get("resident_id", "")]: return {"ok": false, "code": "EQUIPMENT_STALE"}
	if controller.SiteTransport.bound(controller.body(), str(request.resident_id)):
		return {"ok": false, "code": "EQUIPMENT_BUSY"}
	# A handler's reservation is body-owned, not copied into the equipment job.
	var identity: String = str(request.get("resident_id", ""))
	if request.get("action") == "craft":
		for animal: Dictionary in controller.domestication.current_registry().get("animals", {}).values():
			if animal.get("handler_id") == identity or animal.get("pending", {}).get("actor_id") == identity: return {"ok": false, "code": "EQUIPMENT_BUSY"}
		var neighbor: Dictionary = controller.body().get("tribal_neighbor", {})
		if neighbor.get("aid", {}).get("shipments", {}).has(identity) or neighbor.get("aid", {}).get("shipments", {}).has(identity): return {"ok": false, "code": "EQUIPMENT_BUSY"}
	var data: Dictionary = controller.village()
	var before: Dictionary = data.duplicate(true)
	var before_stock: Dictionary = data.get("stock", {}).duplicate(true)
	var result: Dictionary = Model.command(data, request)
	if result.ok:
		if data.get("stock", {}) != before_stock and StorageLedger.active(data) and not StorageLedger.observe(data, before_stock):
			data.clear()
			data.merge(before, true)
			result = {"ok": false, "code": "EQUIPMENT_SAVE_FAILED"}
		# The existing host owns SaveGameService and restores the canonical
		# village (including stock, IDs and both owners) on an atomic write error.
		if result.ok and not controller._save_economy(before): result = {"ok": false, "code": "EQUIPMENT_SAVE_FAILED"}
	controller.status = str(result.code)
	controller.panel.refresh()
	return result
