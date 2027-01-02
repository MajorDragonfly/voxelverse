extends Node
const Model = preload("res://world/tribe/transport/site_transport_state.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Text = preload("res://core/localization/ui_text.gd")
var controller: Node
var message: String = ""
var _checked_graph: int = -1

func _loading_point(identity: String = "") -> Dictionary:
	var resident: Dictionary = controller.member_record(controller.selected[0] if identity.is_empty() else identity)
	if resident.is_empty() or Model.Home.distance(resident.position, controller.village().anchor) <= 1.0: return {}
	var access: Vector3 = controller.navigation.snap(controller.anchor())
	if not access.is_finite(): return {}
	var point: Dictionary = Space.encode(self, access)
	return point if Model.Home.distance(point, controller.village().anchor) > 0.1 else {}

func reason(destination: String) -> String:
	if not controller.is_active() or not controller.navigation.is_ready(): return "SITE_FREIGHT_NOT_READY"
	var body: Dictionary = controller.body()
	if body.get("settlements", {}).get("entries", {}).size() != 2 or destination == controller.village().id: return "SITE_FREIGHT_DESTINATION"
	if Model.active(body): return "SITE_FREIGHT_BUSY"
	if controller.selected.size() != 1 or not Model.available(body, controller.village().id, controller.selected[0], controller._state.campaign.data.player_object_id, _loading_point()): return "SITE_FREIGHT_CARRIER"
	return ""

## Prefer the player's idle selection. Otherwise offer the closest free
## resident, never interrupting another order or moving the player.
func loading_candidate() -> Dictionary:
	if not controller.is_active() or controller.gathering_pending or not controller.navigation.is_ready(): return {}
	var body: Dictionary = controller.body()
	var source: Dictionary = controller.village()
	var player: String = controller._state.campaign.data.player_object_id
	var best := {}
	var nearest := INF
	for person: Dictionary in source.members:
		if not controller.actors.has(person.id) or not Model.idle_carrier(body, source.id, person.id, player): continue
		var distance := Model.Home.distance(person.position, source.anchor)
		var chosen: bool = controller.selected.size() == 1 and person.id == controller.selected[0]
		if not chosen and distance >= nearest: continue
		best = {"id": person.id, "ready": Model.available(body, source.id, person.id, player, _loading_point(person.id))}
		if chosen: break
		nearest = distance
	return best

func relief_id(destination: String) -> String:
	if reason(destination) != "SITE_FREIGHT_CARRIER" or controller.gathering_pending or not loading_candidate().is_empty(): return ""
	if controller.village().has("saddle_trip") or not controller.placement.is_empty(): return ""
	var id := Model.relief(controller.body(), controller.village().id, controller._state.campaign.data.player_object_id)
	if id.is_empty() or not controller.actors.has(id): return ""
	if controller.navigation.route(controller.actors[id].global_position, controller.anchor()).is_empty(): return ""
	return id

func call_relief(destination: String, id: String) -> bool:
	# Revalidate the exact person and job before changing selection or orders.
	if id.is_empty() or id != relief_id(destination): return false
	var selected: Array = controller.selected.duplicate()
	controller.select_member(id)
	if controller.selected != [id]: return false
	if controller.issue_order("move", controller.anchor()):
		message = ""
		return true
	controller.selected.assign(selected)
	controller.panel.refresh()
	return false

func call_carrier(destination: String) -> bool:
	if reason(destination) != "SITE_FREIGHT_CARRIER": return false
	var choice := loading_candidate()
	if choice.is_empty(): return false
	controller.select_member(choice.id)
	if controller.selected.size() != 1 or controller.selected[0] != choice.id: return false
	message = ""
	if choice.ready: return true
	if controller.issue_order("move", controller.anchor()): return true
	message = "SITE_FREIGHT_ROUTE"
	return false

func send(destination: String, kind: String, amount: int) -> bool:
	message = reason(destination)
	if not message.is_empty(): return false
	var body: Dictionary = controller.body()
	var source: String = controller.village().id
	var start: Vector3 = controller.anchor()
	var end: Vector3 = Space.resolve(self, Model.village(body, destination).anchor)
	var points: PackedVector3Array = controller.navigation.route(start, end)
	if points.is_empty(): message = "SITE_FREIGHT_ROUTE"; return false
	var path: Array = [controller.village().anchor.duplicate(true)]
	for point: Vector3 in points:
		var place: Dictionary = Space.encode(self, point)
		if Model.Home.distance(path.back(), place) > 0.1: path.append(place)
	if Model.Home.distance(path.back(), Model.village(body, destination).anchor) < 0.1: path.pop_back()
	path.append(Model.village(body, destination).anchor.duplicate(true))
	var network: Dictionary = Model.graph(body, source, destination, path)
	if network.is_empty(): message = "SITE_FREIGHT_ROUTE"; return false
	controller.domestication._flush("")
	var before: Dictionary = body.duplicate(true)
	var result: Dictionary = Model.reserve(body, controller._state.campaign.data, source, destination, controller.selected[0], kind, amount, network, _loading_point())
	if not result.ok:
		body.clear(); body.merge(before)
		message = "SITE_FREIGHT_CAPACITY" if result.code == "capacity" else ("SITE_FREIGHT_STOCK" if result.code == "stock" else "SITE_FREIGHT_ROUTE")
		return false
	return _save(before, "SITE_FREIGHT_SENT")

func cancel() -> bool:
	if not controller.is_active() or not Model.active(controller.body()): return false
	controller.domestication._flush("")
	var before: Dictionary = controller.body().duplicate(true)
	if not Model.cancel(controller.body()): return false
	return _save(before, "SITE_FREIGHT_RETURN_REQUESTED")

func _save(before: Dictionary, success: String) -> bool:
	controller._transaction = true
	var saved: bool = controller._saves.save_now()
	controller._transaction = false
	if not saved:
		var body: Dictionary = controller.body()
		body.clear(); body.merge(before)
	message = success if saved else "SITE_FREIGHT_SAVE_FAILED"
	controller._routes.clear()
	controller._goals.clear()
	controller.panel.refresh()
	return saved

func tick(member: Dictionary, actor: CharacterBody3D, delta: float, simulation_delta: float) -> void:
	var body: Dictionary = controller.body()
	if not Model.handoff(body, "near"): return
	var value: Dictionary = Model.job(body)
	if value.status == "reserved": Model.depart(body); value = Model.job(body)
	if value.status != "moving": Model.settle(body); return
	if value.blocked.is_empty(): _checked_graph = controller.navigation.completed_generation
	elif value.blocked == "route.blocked" and _recover(body, value):
		value = Model.job(body)
		controller._routes.erase(member.id)
		controller._goals.erase(member.id)
	member.hunger = maxf(0, float(member.hunger) - simulation_delta * 0.08)
	member.hydration = maxf(0, float(member.hydration) - simulation_delta * 0.06)
	var target: Vector3 = Space.resolve(self, value.route.nodes[int(value.leg) + 1].place)
	var arrived: bool = controller._walk(actor, member.id, target, delta, minf(member.hunger, member.hydration))
	member.position = Space.encode(self, actor.global_position)
	# A 0.5 m stair is measured tangentially by _walk. The regional observer
	# still checks its physical position and rejects a different endpoint.
	Model.observe(body, member.position, controller._state.campaign.data.elapsed_seconds, arrived, bool(member.blocked))
	controller._saves.schedule_autosave(1.0)

## A house near the far depot can load after dispatch. The ordinary
## navigation retry publishes a complete new graph. Check it once, never
## on every physics frame and never against a partial rebuild.
func _recover(body: Dictionary, value: Dictionary) -> bool:
	var nav = controller.navigation
	if not value.at_gateway or nav.pending or not nav.is_ready() or _checked_graph == nav.completed_generation: return false
	_checked_graph = nav.completed_generation
	var gate: Dictionary = value.route.nodes[int(value.leg)].place
	var end: Dictionary = value.route.nodes.back().place
	var points: PackedVector3Array = nav.route(Space.resolve(self, gate), Space.resolve(self, end))
	if points.is_empty(): return false
	var via: Array = []
	var previous := gate
	for point: Vector3 in points:
		var place: Dictionary = Space.encode(self, point)
		if Model.Home.distance(previous, place) <= 0.1: continue
		if Model.Home.distance(place, end) <= 0.1: break
		via.append(place)
		previous = place
	return Model.detour(body, via)

func occupies(position: Vector3) -> bool:
	if not Model.active(controller.body()): return false
	for point: Dictionary in Model.job(controller.body()).route.nodes:
		if position.distance_to(Space.resolve(self, point.place)) < 2.0: return true
	return false
