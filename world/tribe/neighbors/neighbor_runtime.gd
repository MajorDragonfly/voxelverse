extends Node3D
const Settlements = preload("res://world/tribe/settlement_collection.gd")
const Model = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Companion = preload("res://world/home_group/home_companion.gd")
const Assembly = preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const Market = preload("res://world/tribe/neighbors/river_market.gd")
const Props = preload("res://world/tribe/village_visuals.gd")
const StorageLedger = preload("res://world/tribe/medieval_storage_ledger.gd")
var controller: Node
var actors: Dictionary = {}
var props: Node3D
var _appearance: String = ""
const SERVICE_RANGE := 5.2
const AISLE_CLEARANCE := 2.5
# A broad arrival radius lets the next diagonal step cut a corner
# through a shrub even if the surveyed route itself was clear.
const STALL_ARRIVAL := 0.10
var _counter: Market
var _market_graph: int = 0
var _stalls: Dictionary = {}
var _dwell: Dictionary = {}
# Ephemeral command feedback; never part of a campaign snapshot.
var last_result: Dictionary = {}

func clear_runtime() -> void:
	for child: Node in get_children():
		if child is Node3D: Space.untrack(child)
		remove_child(child)
		child.queue_free()
	actors.clear()
	props = null
	_appearance = ""
	_counter = null
	_market_graph = 0
	_stalls.clear()
	_dwell.clear()
	last_result.clear()

func data() -> Dictionary:
	return Settlements.view(controller.body()).get("tribal_neighbor", {})

func refresh() -> void:
	if data().is_empty():
		return
	if actors.is_empty():
		var blueprint: Dictionary = Assembly.load_best_available()
		if blueprint.is_empty():
			blueprint = Assembly.create_default()
		for member: Dictionary in data()["members"]:
			var actor := Companion.new()
			add_child(actor)
			actor.setup(controller, member, blueprint, actors.size() + 10)
			actor.set_physics_process(false)
			actor._label.hide()
			actor.global_position = Space.resolve(self, member["position"])
			actors[member["id"]] = actor
	var market_open := Model.Barter.signed(data())
	var allied := Model.Barter.Council.allied(data().get("barter", {}))
	var signature := ("market" if market_open else str(data().stock)) + str(data().technology) + str(allied)
	if signature == _appearance:
		if _counter != null: _counter.restock(data().stock)
		return
	_counter = null
	_appearance = signature
	if is_instance_valid(props):
		Space.untrack(props)
		remove_child(props)
		props.queue_free()
	props = Props.new()
	add_child(props)
	var display: Dictionary = data()
	if Space.adapter(self) != null:
		props.global_position = Space.resolve(self, data().anchor)
		props.global_basis = Space.frame(self, props.global_position)
		Space.track(props, str(data().id) + ":props")
		display = Space.visual_data(props, data())
	else: props.global_transform = Transform3D.IDENTITY
	var center: Vector3 = Home.vector(display.anchor)
	var market := Market.new() if market_open else null
	if market != null: props._dressing = market
	props._box(center + Vector3(0, 0.12, 0), Vector3(2.5, 0.24, 2.5), Color("765130"))
	# The amber banner identifies another faction; the body blueprint stays yours.
	props._box(center + Vector3(1.4, 1.4, 0), Vector3(0.12, 2.8, 0.12), Color("785031"))
	props._box(center + Vector3(1.8, 2.3, 0), Vector3(0.75, 0.55, 0.12), Color("d9b878"))
	if int(data()["technology"]["shelter"]) == 1:
		var raised: Vector3 = center
		for ground: Array in display["foundation"]:
			raised.y = maxf(raised.y, float(ground[1]))
		props._box(raised + Vector3(0, 0.1, 0), Vector3(2.2, 0.2, 2.2), Color("785031"))
		for ground: Array in display["foundation"]:
			var floor_point: Vector3 = Home.vector(ground)
			var height: float = raised.y - floor_point.y + 0.2
			props._box(floor_point + Vector3(0, height * 0.5, 0), Vector3(0.24, height, 0.24), Color("785031"))
		props._hut(raised + Vector3(0, 0.2, 0))
		if market != null:
			market.dress(raised, center)
			if allied: market.dress_alliance(raised)
			_counter = market
			var stand := market.open_counter(props, raised, display.stock)
			if allied: market.lanterns(stand, raised)
			props._dressing = null
			return
	else:
		for index in range(int(data()["stock"]["wood"])):
			props._box(center + Vector3(-0.8 + index * 0.45, 0.4, 0), Vector3(0.3, 0.3, 1.3), Color("95643e"))
	for index in range(int(data()["stock"]["food"])):
		props._box(center + Vector3(-1.0 + (index % 3) * 0.35, 0.35 + (index / 3) * 0.25, 1.1), Vector3(0.25, 0.25, 0.25), Color("ab7857"))

func _publish(outcome: Dictionary) -> Dictionary:
	last_result = outcome.duplicate(true)
	controller.status = str(outcome.code)
	return outcome

# Boolean ports remain available for existing gameplay callers.
func contact() -> bool:
	return contact_result().ok

func contact_result() -> Dictionary:
	if get_tree().paused or not controller.is_active() or (controller.body().has("settlements") and controller.village().id != Settlements.origin_id(controller.body())):
		return _publish(Model.result(false, "neighbor.unavailable"))
	if not data().is_empty():
		return _publish(Model.result(false, "neighbor.already_known"))
	controller.navigation.rebuild(controller.home, controller.anchor(), controller.village(), controller.navigation_extent())
	var center: Vector3 = Vector3.INF
	var places: Array[Vector3] = []
	var foundation: Array = []
	var nearest: float = INF
	# Bounded deterministic scan of the existing loaded graph; no distant spawn,
	# terrain replacement or fallback inside water/obstacles.
	for point_id: int in controller.navigation.graph.get_point_ids():
		var candidate: Vector3 = controller.navigation.graph.get_point_position(point_id)
		var distance: float = candidate.distance_to(controller.anchor())
		if distance < 6.0 or distance >= nearest or not controller.navigation.free_workplace(candidate, controller.village(), "neighbor", Model.SITE_RADIUS, 0.75):
			continue
		var project: Dictionary = controller.village()["project"]
		if project.has("position") and candidate.distance_to(Space.resolve(self, project["position"])) < 3.5:
			continue
		var first: Vector3 = controller.navigation.snap(Space.offset(self, candidate, Vector3(-1, 0, 1)))
		var second: Vector3 = controller.navigation.snap(Space.offset(self, candidate, Vector3(1, 0, 1)))
		if first.distance_to(second) < 1.0 or first.distance_to(candidate) > 2.0 or second.distance_to(candidate) > 2.0:
			continue
		center = candidate
		nearest = distance
		places = [first, second]
	if not center.is_finite():
		controller.navigation.rebuild(controller.home, controller.anchor(), controller.village(), controller.navigation_extent())
		return _publish(Model.result(false, "neighbor.no_site"))
	for corner: Vector3 in [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(-1,0,1), Vector3(1,0,1)]:
		foundation.append(Space.encode(self, controller.navigation.snap(Space.offset(self, center, corner))))
	controller.body()["tribal_neighbor"] = Model.create(controller._state.campaign.data, controller.village(), Space.encode(self, center), places.map(func(p: Vector3) -> Variant: return Space.encode(self, p)), foundation)
	controller._transaction = true
	var saved: bool = controller._saves.save_now()
	controller._transaction = false
	if not saved:
		controller.body().erase("tribal_neighbor")
		controller.navigation.rebuild(controller.home, controller.anchor(), controller.village(), controller.navigation_extent())
		return _publish(Model.result(false, "neighbor.contact_save_failed"))
	refresh()
	return _publish(Model.result(true, "neighbor.contacted", {"name": data().name, "food": Model.COST.food, "wood": Model.COST.wood}))

func start_aid() -> bool:
	return start_aid_result().ok

func start_aid_result() -> Dictionary:
	if get_tree().paused or not controller.is_active() or (controller.body().has("settlements") and controller.village().id != Settlements.origin_id(controller.body())):
		return _publish(Model.result(false, "neighbor.unavailable"))
	if data().is_empty():
		return _publish(Model.result(false, "neighbor.not_known"))
	for id: String in controller.selected:
		if controller.SiteTransport.bound(controller.body(), id): return _publish(Model.result(false, "neighbor.carriers_busy"))
		if not controller.actors.has(id) or not is_instance_valid(controller.actors[id]):
			return _publish(Model.result(false, "neighbor.carriers_busy"))
		if controller.navigation.route(controller.actors[id].global_position, controller.anchor()).is_empty() or controller.navigation.route(controller.anchor(), Space.resolve(self, data()["anchor"])).is_empty():
			return _publish(Model.result(false, "neighbor.route_blocked"))
	var previous: Dictionary = data().duplicate(true)
	var village_before: Dictionary = controller.village().duplicate(true)
	var outcome: Dictionary = Model.begin_result(data(), controller.village(), controller.selected)
	if not outcome.ok:
		return _publish(outcome)
	controller._transaction = true
	var saved: bool = controller._saves.save_now()
	controller._transaction = false
	if not saved:
		controller.body()["tribal_neighbor"] = previous
		Settlements.replace_village(controller.body(), village_before)
	controller._routes.clear()
	controller._goals.clear()
	return _publish(outcome if saved else Model.result(false, "neighbor.aid_save_failed"))

func start_trade() -> bool:
	return start_trade_result().ok

static func record_trade_withdrawal(village: Dictionary, before_stock: Dictionary) -> void:
	StorageLedger.observe(village, before_stock)

func sign_market_result() -> Dictionary:
	return _agreement(false)

func council_result(action: String, trips: int = 0, carrier: String = "") -> Dictionary:
	if action == "ally" and trips == 0: return _agreement(true)
	if action not in ["food", "wood"] or trips < 1:
		return _publish(Model.result(false, "neighbor.trade_invalid"))
	return _start_trade(action == "wood", [carrier], trips)

func _agreement(ally: bool) -> Dictionary:
	if get_tree().paused or not controller.is_active() or controller._transaction or data().is_empty():
		return _publish(Model.result(false, "neighbor.unavailable"))
	var village: Dictionary = controller.village()
	if village.id != Settlements.origin_id(controller.body()):
		return _publish(Model.result(false, "neighbor.unavailable"))
	var previous := data().duplicate(true)
	var campaign: Dictionary = controller._state.campaign.data
	var phase: int = controller._state.current_phase
	var outcome := Model.council_result(data(), village, campaign, phase, [], "ally") if ally else Model.sign_market_result(data(), village, campaign, phase)
	if not outcome.ok: return _publish(outcome)
	controller._transaction = true
	var saved: bool = controller._saves.save_now()
	controller._transaction = false
	if not saved:
		controller.body().tribal_neighbor = previous
		return _publish(Model.result(false, "neighbor.market_save_failed"))
	refresh()
	return _publish(outcome)

func start_trade_result(buy_wood: bool = false) -> Dictionary:
	return _start_trade(buy_wood, controller.selected, 0)

func _start_trade(buy_wood: bool, selected: Array, trips: int) -> Dictionary:
	if controller._transaction or ((buy_wood or trips > 0) and controller._state.current_phase not in [2, 3]):
		return _publish(Model.result(false, "neighbor.unavailable"))
	if get_tree().paused or not controller.is_active() or (controller.body().has("settlements") and controller.village().id != Settlements.origin_id(controller.body())):
		return _publish(Model.result(false, "neighbor.unavailable"))
	if data().is_empty(): return _publish(Model.result(false, "neighbor.not_known"))
	if selected.size() != 1: return _publish(Model.result(false, "neighbor.trade_select_one"))
	var id: String = str(selected[0])
	if controller.SiteTransport.bound(controller.body(), id) or not controller.actors.has(id) or not is_instance_valid(controller.actors[id]): return _publish(Model.result(false, "neighbor.carriers_busy"))
	if controller.actors[id].get("is_dead") == true: return _publish(Model.result(false, "neighbor.carriers_busy"))
	if controller.navigation.route(controller.actors[id].global_position, controller.anchor()).is_empty() or controller.navigation.route(controller.anchor(), Space.resolve(self, data().anchor)).is_empty(): return _publish(Model.result(false, "neighbor.route_blocked"))
	var previous := data().duplicate(true)
	var village_before: Dictionary = controller.village().duplicate(true)
	var outcome: Dictionary
	if trips > 0:
		outcome = Model.council_result(data(), controller.village(), controller._state.campaign.data,
			controller._state.current_phase, selected, "wood" if buy_wood else "food", trips)
	else:
		outcome = Model.begin_trade_result(data(), controller.village(), selected, buy_wood)
	if not outcome.ok: return _publish(outcome)
	record_trade_withdrawal(controller.village(), village_before.stock)
	controller._transaction = true
	var saved: bool = controller._saves.save_now()
	controller._transaction = false
	if not saved:
		controller.body()["tribal_neighbor"] = previous
		Settlements.replace_village(controller.body(), village_before)
	controller._routes.clear()
	controller._goals.clear()
	return _publish(outcome if saved else Model.result(false, "neighbor.trade_save_failed"))

func target(member: Dictionary) -> Vector3:
	return Space.resolve(self, Model.target(data(), controller.village(), member)) if not data().is_empty() else Vector3.INF

func cancel_trade() -> bool:
	if get_tree().paused or not controller.is_active() or controller._transaction:
		return _publish(Model.result(false, "neighbor.unavailable")).ok
	if data().is_empty(): return _publish(Model.result(false, "neighbor.not_known")).ok
	var previous: Dictionary = data().duplicate(true)
	var village_before: Dictionary = controller.village().duplicate(true)
	var outcome: Dictionary = Model.cancel_trade_result(data(), controller.village())
	if not outcome.ok: return _publish(outcome).ok
	controller._transaction = true
	var saved: bool = controller._saves.save_now()
	controller._transaction = false
	if not saved:
		controller.body()["tribal_neighbor"] = previous
		Settlements.replace_village(controller.body(), village_before)
	controller._routes.clear()
	controller._goals.clear()
	return _publish(outcome if saved else Model.result(false, "neighbor.trade_save_failed")).ok

func work(member: Dictionary) -> bool:
	if data().is_empty():
		return false
	var before: Dictionary = data().duplicate(true)
	var handled: bool = Model.work(data(), controller.village(), member)
	if handled and before != data():
		controller._saves.schedule_autosave(1.0)
		controller._visuals.rebuild(controller.village())
		if before.get("barter", {}).get("leg", "") in Model.Barter.ACTIVE and data().get("barter", {}).get("leg", "") in ["completed", "cancelled"]:
			var wood := Model.Barter.reverse(data().barter)
			var code := "neighbor.wood_completed" if wood else "neighbor.trade_completed"
			if data().barter.leg == "cancelled": code = "neighbor.wood_cancelled" if wood else "neighbor.trade_cancelled"
			var plan := Model.Barter.Council.order(before.barter)
			if not plan.is_empty():
				var delivered := Model.Barter.Council.receipt(data().barter, wood) - int(plan.baseline)
				code = "neighbor.council_completed" if delivered == int(plan.amount) else "neighbor.council_stopped"
			_publish(Model.result(true, code))
		refresh()
	return handled

## The original construction positions lie inside the awning. Once open,
## each trader walks a short aisle beside it. Cache grounded addresses until
## navigation changes, independent of stock redraws and camera rebasing.
func _market_aisles(partner: Dictionary) -> void:
	var nav: RefCounted = controller.navigation
	if not nav.is_ready() or _market_graph == nav.graph.get_instance_id(): return
	_market_graph = nav.graph.get_instance_id()
	_stalls.clear()
	_dwell.clear()
	var center := Space.resolve(self, partner.anchor)
	var frame := Space.frame(self, center)
	for index in partner.members.size():
		var person: Dictionary = partner.members[index]
		var side := -1.0 if index == 0 else 1.0
		var previous := Space.resolve(self, person.position)
		var stops: Array = []
		for z: float in [1.0, -1.5, 2.0, -2.0, 3.0]:
			var ideal := center + frame * Vector3(side * 3.1, 0, z)
			var point: Vector3 = nav.snap(ideal)
			if not point.is_finite() or point.distance_to(ideal) > 1.15: continue
			if point.distance_to(controller.anchor()) > Model.MEMBER_RADIUS - 1.0: continue
			if (point - center).dot(frame.x) * side < AISLE_CLEARANCE: continue
			if not stops.is_empty() and point.distance_to(previous) < 1.8: continue
			var path: PackedVector3Array = nav.route(previous, point)
			if path.is_empty() or path.size() > 8: continue
			if not stops.is_empty():
				# A turn that fits the graph can still catch the raised
				# capsule under a branch. Test both directions before pacing.
				var back: PackedVector3Array = nav.route(point, previous)
				if not _aisle_clear(actors[person.id], path, center, frame, side): continue
				if not _aisle_clear(actors[person.id], back, center, frame, side): continue
			stops.append(Space.encode(self, point))
			previous = point
			if stops.size() == 2: break
		if not stops.is_empty(): _stalls[person.id] = stops

## Graph points are 6 cm above the floor. Sweep at the same raised height
## as HomeGroup.safe_step without moving the real body or changing the graph.
static func _aisle_clear(actor: CharacterBody3D, path: PackedVector3Array, center: Vector3, frame: Basis, side: float) -> bool:
	if path.size() < 2 or path.size() > 8: return false
	for i in path.size():
		if (path[i] - center).dot(frame.x) * side < AISLE_CLEARANCE: return false
		if i == 0: continue
		var pose := Transform3D(frame, path[i - 1] + frame.y * 0.50)
		var motion := (path[i] - path[i - 1]).slide(frame.y)
		if actor.test_move(pose, motion): return false
	return true

func _visitor(partner: Dictionary) -> Node3D:
	var trade: Dictionary = partner.barter
	if trade.leg not in ["outbound", "inbound"]: return null
	var runner: Node3D = controller.actors.get(trade.carrier)
	if not is_instance_valid(runner): return null
	var center := Space.resolve(self, partner.anchor)
	return runner if runner.global_position.distance_squared_to(center) <= SERVICE_RANGE * SERVICE_RANGE else null

## Only turn the visual of a stationary trader. The radial body, collision,
## goods and timing of the courier's real exchange remain authoritative.
static func _face(actor: CharacterBody3D, target: Vector3, dt: float) -> void:
	var visual: Node3D = actor.get_node_or_null("CreatureRuntimeVisual")
	if visual == null: return
	var offset := actor.global_basis.inverse() * (target - actor.global_position)
	if offset.x * offset.x + offset.z * offset.z < 0.01: return
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-offset.x, -offset.z), 1.0 - exp(-7.0 * dt))

func tick(delta: float, simulation_delta: float) -> void:
	var partner := data()
	if partner.is_empty() or simulation_delta <= 0.0: return
	# Only a construction tick can complete aid. Avoid copying the
	# entire signed ledger and order history every physics tick.
	var building: bool = partner.aid.status == "building"
	var before: Dictionary = partner.duplicate(true) if building else {}
	var market := Model.Barter.signed(partner)
	var visitor: Node3D
	if market:
		_market_aisles(partner)
		if _counter != null: _counter.advance(simulation_delta)
		visitor = _visitor(partner)
	for member: Dictionary in partner.members:
		var actor: CharacterBody3D = actors[member.id]
		var goal: Vector3 = Space.resolve(self, member.workplace)
		var stops: Array = _stalls.get(member.id, []) if market else []
		var destination := 0
		if not stops.is_empty():
			# Stop 0 serves the counter. When a courier arrives, finish the
			# walk to it and face them until they leave the trading area.
			if visitor == null and not member.blocked: destination = int(member.walk) % stops.size()
			if float(_dwell.get(member.id, 0.0)) > 0.0 and (visitor == null or member.walk == 1):
				_dwell[member.id] = maxf(0.0, _dwell[member.id] - simulation_delta)
				_face(actor, visitor.global_position if visitor != null else goal, simulation_delta)
				continue
			_dwell.erase(member.id)
			goal = Space.resolve(self, stops[destination])
		elif not building and int(member.walk) == 1:
			goal = controller.navigation.snap(Space.offset(self, goal, Vector3(0, 0, -2)))
		elif Model.within_workplace(member):
			goal = actor.global_position
		var arrived: bool = controller._walk(actor, member.id, goal, delta, 100.0, member,
			1.8 if not stops.is_empty() else -1.0, STALL_ARRIVAL if not stops.is_empty() else -1.0, false, not stops.is_empty())
		member.position = Space.encode(self, actor.global_position)
		# Newly streamed obstacles can close the optional rear aisle.
		# Fall back to the counter until the next navigation rebuild.
		# Only a real walk can clear the blocked flag.
		if member.blocked and destination == 1: stops.resize(1)
		if not arrived: continue
		if partner.aid.status == "building":
			Model.build(partner, member.id, simulation_delta)
		elif not stops.is_empty():
			member.walk = 1 - destination
			_dwell[member.id] = 2.4 if destination == 1 else 3.8
			_face(actor, visitor.global_position if visitor != null else Space.resolve(self, member.workplace), simulation_delta)
		else:
			member.walk = 1 - int(member.walk)
	if building and partner.aid.status != "building":
		get_node("/root/ProgressionService").record_neighbor_help(before, controller)
		controller._saves.schedule_autosave(1.0)
		_publish(Model.result(true, "neighbor.shelter_completed", {"name": partner.name}))
		refresh()

func has_blocked() -> bool:
	return not data().is_empty() and data()["members"].any(func(member: Dictionary) -> bool: return member["blocked"])

func occupies(point: Vector3) -> bool:
	return not data().is_empty() and point.distance_to(Space.resolve(self, data()["anchor"])) < 3.5

func focus(own: bool = false) -> void:
	if controller.is_active() and (own or not data().is_empty()):
		controller._focus = controller.anchor() if own else Space.resolve(self, data()["anchor"])
		controller._update_camera()

func focus_carrier() -> bool:
	if not controller.is_active() or not Model.Barter.active(data()): return false
	var id: String = data().barter.carrier
	var actor: CharacterBody3D = controller.actors.get(id)
	if not is_instance_valid(actor): return false
	controller._focus = actor.global_position
	controller._update_camera()
	controller.panel.get_node("VillageMarkers").show_route(id)
	return true
