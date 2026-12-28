extends Node

signal order_committed(order: String)

const State = preload("res://world/home_group/home_group_state.gd")
const Companion = preload("res://world/home_group/living_companion.gd")
const GroupPanel = preload("res://ui/home_group/home_group_panel.gd")
const Assembly = preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Leaf = preload("res://world/home_group/water_leaf.gd")
const Shore = preload("res://creatures/ai/shore_water_search.gd")

var player: Node3D
var panel: CanvasLayer
var actors: Dictionary = {}
var problem: String = ""
var problem_code: String = ""
var _campaign_id: String = ""
var _body_id: String = ""
var _timer: float = 0.0
var _ready_for_world: bool = false
var _transaction: bool = false
var _nest: Node3D
var _saves: Node
var _state: Node
var _generator: Node
var _manager: Node
var _heading := Vector3.ZERO
var _call_cooldown := 0.0
var _drink_player: Node
var _deposit_retry := 0.0
var _leaves: Array[Node3D] = []
var _showing_loads := false

func _ready() -> void:
	_nest = get_parent() as Node3D
	_state = get_node("/root/GameState")
	_saves = get_node("/root/SaveGameService")
	_generator = get_node("/root/WorldGenerator")
	panel = GroupPanel.new()
	panel.controller = self
	add_child(panel)
	_saves.game_loaded.connect(_on_loaded)
	_state.world_seed_changed.connect(_on_world_changed)
	_state.phase_changed.connect(_on_phase_changed)
	add_to_group(&"home_group_controller")

func _physics_process(delta: float) -> void:
	if actors.is_empty() or not is_active(): return
	var dt: float = _state.simulation_delta(delta)
	if dt <= 0.0: return
	_call_cooldown = maxf(0.0, _call_cooldown - dt)
	# Keep the last travel direction while looking around. Both residents
	# turn together, even across a face seam or a local-origin shift.
	var up := Space.up(self, player.global_position)
	_heading = _heading.slide(up).normalized()
	if _heading.is_zero_approx(): _heading = -Space.frame(self, player.global_position).z
	var travel: Vector3 = player.velocity.slide(up)
	if travel.length_squared() > 0.36:
		var turn := _heading.signed_angle_to(travel.normalized(), up)
		_heading = _heading.rotated(up, clampf(turn, -dt * 4.5, dt * 4.5))

func follow_target(guardian: bool) -> Vector3:
	var up := Space.up(self, player.global_position)
	var heading := _heading if not _heading.is_zero_approx() else -Space.frame(self, player.global_position).z
	var right := heading.cross(up)
	var flank := -right * 2.25 + heading * 0.35 if guardian else right * 2.1 + heading * 2.0
	return player.global_position + flank

func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as Node3D
		_bind_player_drink()
	if not is_instance_valid(_manager) and get_tree().current_scene != null:
		_manager = get_tree().current_scene.get_node_or_null("WorldManager")
	if player == null or _manager == null or not bool(_manager.get("world_initialized")):
		return
	var body: Dictionary = _body_record()
	var campaign_id: String = str(_state.campaign.data["id"])
	if not _ready_for_world or campaign_id != _campaign_id or str(body["id"]) != _body_id:
		_campaign_id = campaign_id
		_body_id = str(body["id"])
		_ready_for_world = true
		_refresh_runtime()
	if is_active():
		_deposit_retry = maxf(0.0, _deposit_retry - 0.25)
		if _deposit_retry <= 0.0 and _can_share() and State.carried(group_state()) > 0:
			_store_arrivals()
		if not actors.is_empty(): _show_leaves(group_state())
		# Rest heals slowly, without replacing food/water or awarding behavior.
		if not group_state().is_empty() and player.global_position.distance_to(home_position()) < 3.5:
			if float(player.get("current_hunger")) > 25.0 and float(player.get("current_thirst")) > 25.0:
				player.set("current_health", minf(float(player.get("maximum_health")), float(player.get("current_health")) + 0.25))
	panel.refresh_status()

func is_active() -> bool:
	return _ready_for_world and problem.is_empty() and is_instance_valid(player) and not bool(player.get("is_dead")) and int(_state.current_phase) == 0 and not get_tree().paused

func can_use_panel() -> bool:
	return _ready_for_world and is_instance_valid(player) and not bool(player.get("is_dead")) and int(_state.current_phase) == 0

func _body_record() -> Dictionary:
	return _state.get_current_body_record()

func group_state() -> Dictionary:
	var value: Variant = _body_record().get("home_group", {})
	return value if value is Dictionary else {}

func member_record(identity: String) -> Dictionary:
	for member in group_state().get("members", []):
		if str(member["id"]) == identity:
			return member
	return {}

func home_position() -> Vector3:
	var group: Dictionary = group_state()
	return Space.resolve(self, group["anchor"]) if group.has("anchor") else _nest.global_position

func _validate_group() -> String:
	var body: Dictionary = _body_record()
	problem_code = ""
	if body.has("home_group"):
		problem_code = State.validation_code(body["home_group"], str(body["id"]), str(_state.campaign.data["player_species_id"]))
	return State.VALIDATION_MESSAGES.get(problem_code, "")

func _refresh_runtime() -> void:
	_clear_actors()
	problem = _validate_group()
	if not problem.is_empty() or group_state().is_empty():
		return
	var group: Dictionary = group_state()
	_nest.global_position = Space.resolve(self, group["anchor"])
	Space.orient(_nest)
	if int(_state.current_phase) != 0:
		return
	var blueprint: Dictionary = Assembly.load_best_available()
	if blueprint.is_empty():
		blueprint = Assembly.create_default()
	for i in range(group["members"].size()):
		var member: Dictionary = group["members"][i]
		var actor := Companion.new()
		# Actors use absolute positions and are siblings of the nest; relocating
		# the home never teleports residents or applies the nest transform twice.
		_nest.get_parent().add_child(actor)
		actor.setup(self, member, blueprint, i)
		actors[member["id"]] = actor

func _clear_actors() -> void:
	_deposit_retry = 0.0
	for leaf in _leaves:
		if is_instance_valid(leaf): leaf.queue_free()
	_leaves.clear()
	if _showing_loads and is_instance_valid(player): Leaf.carry(player, false)
	_showing_loads = false
	if is_instance_valid(panel): panel.tracking_shore = false
	_heading = Vector3.ZERO
	_call_cooldown = 0.0
	for actor in actors.values():
		if is_instance_valid(actor):
			Space.untrack(actor)
			actor.set_physics_process(false)
			actor.queue_free()
	actors.clear()

func _exit_tree() -> void:
	_unbind_player_drink()
	_clear_actors()

func _on_loaded(_path: String) -> void:
	# React to ownership changes next frame, regardless of the old UI poll.
	_timer = 0.0
	_ready_for_world = false
	_clear_actors()
	if is_instance_valid(panel):
		panel.close_panel()

func _on_world_changed(_seed: int) -> void:
	# React to ownership changes next frame, regardless of the old UI poll.
	_timer = 0.0
	_ready_for_world = false
	_clear_actors()
	if is_instance_valid(panel):
		panel.close_panel()

func _on_phase_changed(_phase: int) -> void:
	_clear_actors()
	_ready_for_world = false
	panel.close_panel()

func record_position(identity: String, position: Vector3) -> void:
	if _transaction or not problem.is_empty():
		return
	var member: Dictionary = member_record(identity)
	if not member.is_empty():
		member["position"] = Space.encode(self, position)

func establish_home() -> Dictionary:
	if not can_use_panel() or _transaction:
		return _result(false, "home.unavailable", "Der Heimatplatz ist gerade nicht verfügbar.")
	problem = _validate_group()
	if not problem.is_empty():
		return _result(false, problem_code, problem)
	var location: Vector3 = player.global_position
	var hit: Dictionary = _floor_hit(location)
	var up: Vector3 = Space.up(self, location)
	if hit.is_empty() or hit["normal"].dot(up) < 0.9:
		return _result(false, "home.flat_ground_required", "Wähle festen, möglichst ebenen Boden.")
	location = Vector3(hit["position"]) + up * 0.02
	if not _dry(location):
		return _result(false, "home.dry_ground_required", "Der Heimatplatz muss auf trockenem Boden liegen.")
	# Check the full footprint and initial resident positions, not only the
	# centre ray; refuse ledges, water and obstructed spawn points.
	for offset in [Vector3(2.5, 0, 2.5), Vector3(-2.5, 0, 2.5), Vector3(0, 0, -2.0), Vector3(2.0, 0, 0), Vector3(-2.0, 0, 0)]:
		var sample: Dictionary = _floor_hit(Space.offset(self, location, offset))
		if sample.is_empty() or absf((Vector3(sample["position"]) - location).dot(up)) > 0.45 or sample["normal"].dot(up) < 0.9 or not _dry(sample["position"]):
			return _result(false, "home.insufficient_space", "Hier ist zu wenig ebene, trockene Fläche für die Gruppe.")
		if not _clear_space(Vector3(sample["position"]) + up * 0.8):
			return _result(false, "home.obstructed", "Bäume oder andere Hindernisse versperren den Heimatplatz.")
	var candidate: Dictionary = group_state().duplicate(true)
	if candidate.is_empty():
		candidate = State.create(str(_body_record()["id"]), str(_state.campaign.data["player_species_id"]), Vector3.ZERO)
		candidate.surface_mode = _body_record().surface_mode
		if candidate.surface_mode == State.Cube.MODE: candidate.schema = State.SCHEMA
		candidate.anchor = Space.encode(self, location)
		for member in candidate["members"]:
			var point: Vector3 = Space.offset(self, location, State.vector(member["position"]))
			point = Vector3(_floor_hit(point)["position"]) + up * 0.08
			member["position"] = Space.encode(self, point)
	else:
		candidate["anchor"] = Space.encode(self, location)
	var result: Dictionary = _commit(candidate)
	if result["ok"]:
		_refresh_runtime()
		result["code"] = "home.established"
		result["message"] = "Heimatplatz gespeichert. Deine beiden Gefährten gehören dauerhaft zu dieser Nestgruppe."
	return result

func rename_member(identity: String, proposed: String) -> Dictionary:
	if not can_use_panel() or _transaction: return _result(false, "home.unavailable", "")
	problem = _validate_group()
	if not problem.is_empty(): return _result(false, problem_code, problem)
	var chosen := proposed.strip_edges()
	if chosen.is_empty() or chosen.length() > 32 or chosen != chosen.strip_escapes():
		return _result(false, "home.invalid_name", "")
	var candidate: Dictionary = group_state().duplicate(true)
	for member: Dictionary in candidate.get("members", []):
		if member.id != identity: continue
		member.name = chosen
		var result := _commit(candidate)
		if not result.ok: return result
		var actor: Node = actors.get(identity)
		if is_instance_valid(actor): actor._label.text = chosen
		return _result(true, "home.renamed", "")
	return _result(false, "home.member_unavailable", "")

func is_fed(member: Dictionary) -> bool:
	return State.fed(member, float(_state.campaign.data.elapsed_seconds))

func needs_berries() -> bool:
	var group := group_state()
	var hungry := 0
	for member: Dictionary in group.get("members", []):
		if not is_fed(member): hungry += 1
	return hungry > int(group.get("portions", 0))

func nearest_food(seeker: Node3D) -> Node3D:
	# A scout can point out a shrub from a distance. Only the player can
	# pick, and must satisfy the shrub's normal ground and sight checks.
	var picking := seeker == player
	var for_self: bool = not picking and player.current_hunger < 65.0
	if not picking and not for_self and not needs_berries(): return null
	var closest: Node3D
	var best := 49.0
	for food: Node3D in get_tree().get_nodes_in_group(&"wildlife_plant_food"):
		if food.is_queued_for_deletion(): continue
		var distance := player.global_position.distance_squared_to(food.global_position)
		if distance > best: continue
		if for_self:
			if not food.has_food_available(): continue
		elif not food.has_method("pack_portion") or food.get_food_remaining() < State.PORTION_SIZE: continue
		if picking:
			if not player.can_perform_action(food.required_ability) or not food.can_feed(player): continue
		elif not Steering.clear_sight(seeker, food): continue
		closest = food
		best = distance
	return closest

func _can_share() -> bool:
	return is_active() and not _transaction and _state.simulation_delta(1.0) > 0.0 and not actors.is_empty()

func packing_status(food: Node3D) -> Dictionary:
	# Read one indicated shrub. G still checks the nearest usable plant and
	# commits the actual portion with the ordinary collection transaction.
	if not _can_share() or not is_instance_valid(food) or food.is_queued_for_deletion(): return {}
	if not food.is_in_group(&"wildlife_plant_food") or not food.has_method("pack_portion"): return {}
	if not player.can_perform_action(food.required_ability): return {}
	var count := int(group_state().get("portions", 0))
	if count >= State.CAPACITY: return {"code":"WALK_PACK_FULL"}
	if food.get_food_remaining() < State.PORTION_SIZE: return {"code":"WALK_FEW_BERRIES"}
	if not food.can_feed(player): return {"code":"WALK_CLOSER"}
	return {"code":"WALK_PACK", "params":{"count":count, "max":State.CAPACITY}}

func collect_portion() -> Dictionary:
	if not _can_share(): return _result(false, "home.unavailable", "")
	var count := int(group_state().get("portions", 0))
	if count >= State.CAPACITY: return _result(false, "home.full", "")
	var food := nearest_food(player)
	if food == null: return _result(false, "home.no_berries", "")
	var candidate := group_state().duplicate(true)
	candidate.portions = count + 1
	if not food.pack_portion(player, State.PORTION_SIZE, func() -> bool: return _commit(candidate).ok):
		return _result(false, "home.save_failed", "")
	var animator := player.get_node_or_null("AdaptiveLocomotionAnimator")
	if animator != null: animator.trigger_gesture("bow", food)
	var result := _result(true, "home.picked", "")
	result.params = {"count": candidate.portions, "max": State.CAPACITY}
	return result

func near_nest(identity: String) -> bool:
	var actor: Node3D = actors.get(identity)
	return is_instance_valid(actor) and actor.is_visible_in_tree() and not actor.is_queued_for_deletion() \
		and player.global_position.distance_to(home_position()) <= State.NEST_RADIUS \
		and actor.global_position.distance_to(home_position()) <= State.NEST_RADIUS \
		and actor.global_position.distance_to(player.global_position) <= State.NEST_RADIUS

func offer_portion(identity: String) -> Dictionary:
	if not _can_share(): return _result(false, "home.unavailable", "")
	var count := int(group_state().get("portions", 0))
	if count == 0: return _result(false, "home.no_berries", "")
	if not near_nest(identity): return _result(false, "home.too_far", "")
	var actor: Node3D = actors[identity]
	if not actor.can_accept_offer() or not Steering.clear_sight(actor, player):
		return _result(false, "home.busy", "")
	var member := member_record(identity)
	var accepts := not is_fed(member)
	if accepts:
		var candidate := group_state().duplicate(true)
		candidate.portions = count - 1
		for record: Dictionary in candidate.members:
			if record.id != identity: continue
			record.fed_until = float(_state.campaign.data.elapsed_seconds) + State.SATIETY_SECONDS
			record.health = minf(actor.maximum_health, actor.current_health + State.PORTION_SIZE)
		var saved := _commit(candidate)
		if not saved.ok: return saved
		actor.current_health = member_record(identity).health
	actor.respond_to_offer(accepts)
	var animator := player.get_node_or_null("AdaptiveLocomotionAnimator")
	if animator != null: animator.trigger_gesture("greet", actor)
	var result := _result(accepts, "home.shared" if accepts else "home.declined", "")
	result.params = {"name": member.name}
	return result

func call_group() -> Dictionary:
	if not is_active() or _transaction or _state.simulation_delta(1.0) <= 0.0 or _call_cooldown > 0.0:
		return _result(false, "home.order_unavailable", "")
	if actors.is_empty(): return _result(false, "home.required", "")
	# Calling an already following pair is a gesture, not a disk write.
	var following := true
	for actor: Node in actors.values():
		if member_record(actor.member_id).get("order") != "follow": following = false
	if following:
		_notify_order("follow", "")
	else:
		var result := issue_order("follow")
		if not result.ok: return result
	_call_cooldown = 2.5
	var animator := player.get_node_or_null("AdaptiveLocomotionAnimator")
	if animator != null and animator.has_method("trigger_gesture"): animator.trigger_gesture("greet")
	return _result(true, "home.called", "")

func _notify_order(order: String, identity: String) -> void:
	for actor: Node in actors.values():
		if identity.is_empty() or identity == actor.member_id:
			actor.on_nest_order(order)

func issue_order(order: String, identity: String = "") -> Dictionary:
	if order not in State.ORDERS or not can_use_panel() or _transaction:
		return _result(false, "home.order_unavailable", "Dieser Befehl ist gerade nicht verfügbar.")
	problem = _validate_group()
	if not problem.is_empty():
		return _result(false, problem_code, problem)
	var candidate: Dictionary = group_state().duplicate(true)
	if candidate.is_empty():
		return _result(false, "home.required", "Lege zuerst einen Heimatplatz fest.")
	var found: bool = false
	for member in candidate["members"]:
		if identity.is_empty() or member["id"] == identity:
			member["order"] = order
			if order != "follow": member.erase("water_trip")
			found = true
	if not found:
		return _result(false, "home.member_unavailable", "Dieses Gruppenmitglied ist nicht verfügbar.")
	var result: Dictionary = _commit(candidate)
	if result.ok:
		_notify_order(order, identity)
		order_committed.emit(order)
	return result

func _bind_player_drink() -> void:
	if player == _drink_player: return
	_unbind_player_drink()
	if is_instance_valid(player) and player.has_signal("freshwater_drank"):
		player.freshwater_drank.connect(_on_freshwater_drank)
		_drink_player = player

func _unbind_player_drink() -> void:
	if is_instance_valid(_drink_player) and _drink_player.has_signal("freshwater_drank") and _drink_player.freshwater_drank.is_connected(_on_freshwater_drank):
		_drink_player.freshwater_drank.disconnect(_on_freshwater_drank)
	_drink_player = null

func water_provider() -> Node:
	if get_tree().current_scene != null:
		var water := get_tree().current_scene.get_node_or_null("Water")
		if water != null: return water
	return _generator

func _safe_shore(point: Vector3) -> Dictionary:
	var provider := water_provider()
	if not is_instance_valid(provider) or not player.is_on_floor(): return {}
	var fresh: Dictionary = player.reachable_drink_source(point)
	return _shore_at(player, player.global_position, fresh, provider)

func _shore_at(actor: CharacterBody3D, at: Vector3, fresh: Dictionary, provider: Node) -> Dictionary:
	if fresh.get("kind") not in ["lake", "river"]: return {}
	var floor := Shore.dry_floor(actor, provider, at)
	if floor.is_empty(): return {}
	var bank: Vector3 = floor.position
	var up := Space.up(self, fresh.point)
	var offset: Vector3 = bank - fresh.point
	if offset.length() > Shore.REACH or offset.dot(up) < 0.15 or offset.dot(up) > 1.25: return {}
	if not Shore.loaded_water(actor, fresh.point) or not Shore.visible(actor, bank + up * 0.65, fresh.point + up * 0.12): return {}
	return {"bank": Space.encode(self, bank), "water": Space.encode(self, fresh.point), "kind": fresh.kind}

func _companion_shore(actor: CharacterBody3D, shore: Dictionary) -> Dictionary:
	# Two short lateral probes once per invitation. Keep the known safe bank
	# as fallback on narrow bends. All final reach checks still run in person.
	var bank := Space.resolve(self, shore.bank)
	var water := Space.resolve(self, shore.water)
	var up := Space.up(self, bank)
	var side := (water - bank).cross(up).normalized() * (-1.0 if actor.personality == "guardian" else 1.0)
	var provider := water_provider()
	for width: float in [2.05, 1.55]:
		var place := bank + side * width
		var point := water + side * width
		if not Space.ground_ready(self, place) or not Space.ground_ready(self, point): continue
		var fresh := Shore.freshwater(provider, point)
		if fresh.get("kind") != shore.kind: continue
		var spot := _shore_at(actor, place, fresh, provider)
		if spot.is_empty(): continue
		var feet := Space.resolve(self, spot.bank)
		if not _dry(feet) or not _clear_space(feet + up * 0.8): continue
		if not Shore.visible(actor, bank + up * 0.65, feet + up * 0.65): continue
		return spot
	return shore.duplicate(true)

func _on_freshwater_drank(point: Vector3) -> void:
	if not _can_share(): return
	var shore := _safe_shore(point)
	if not shore.is_empty(): _invite_to_shore(shore, false)

func _nearby_shore() -> Dictionary:
	# Bounded sampling on explicit input only, including when already hydrated.
	var group := group_state()
	if group.has("spring"):
		var point := Space.resolve(self, group.spring.water)
		if player.global_position.distance_to(point) < 4.0:
			var known := _safe_shore(point)
			if not known.is_empty(): return known
	var frame := Space.frame(self, player.global_position)
	for radius: float in [2.4, 1.35, 2.85]:
		for i in 12:
			var angle := TAU * float(i) / 12.0
			var candidate := _safe_shore(player.global_position + frame * Vector3(cos(angle), 0, sin(angle)) * radius)
			if not candidate.is_empty(): return candidate
	return {}

func fetch_water() -> Dictionary:
	if not _can_share() or Space.adapter(self) == null or not player.can_perform_action(&"drink"):
		return _result(false, "home.unavailable", "")
	var group := group_state()
	if int(group.get("water_store", 0)) >= State.WATER_CAPACITY: return _result(false, "home.water_full", "")
	if State.reserved(group) >= State.WATER_CAPACITY: return _result(false, "home.water_return", "")
	var shore := _nearby_shore()
	if shore.is_empty(): return _result(false, "home.water_dry_bank", "")
	return _invite_to_shore(shore, true)

func _invite_to_shore(shore: Dictionary, fetch: bool) -> Dictionary:
	var candidate := group_state().duplicate(true)
	var before := State.reserved(candidate)
	var known: Dictionary = candidate.get("spring", {})
	var changed := known.is_empty() or State.distance(known.bank, shore.bank) > 1.5
	if changed: candidate.spring = shore.duplicate(true)
	# A small sideways step at the same water sample must not rotate both
	# companions' places into the lake. Only use the old frame for sampling.
	# The player's reach and both dry landing spots are still checked live.
	var formation := shore
	if not changed and State.distance(known.water, shore.water) < 0.10 and State.distance(known.bank, shore.bank) < 0.85:
		formation = known
	var free := State.WATER_CAPACITY - before
	if fetch and not candidate.get("water_load", false) and free > 0:
		candidate.water_load = true
		changed = true
		free -= 1
	for member: Dictionary in candidate.members:
		if member.order != "follow": continue
		var actor: CharacterBody3D = actors.get(member.id)
		if not is_instance_valid(actor) or not actor.is_visible_in_tree() or actor.current_health <= 0.0: continue
		var trip: Dictionary = member.get("water_trip", {})
		var pack: bool = fetch and free > 0 and not member.get("water_load", false) and not trip.get("fetch", false)
		if not pack and (State.hydration(member) >= State.DRINK_THRESHOLD or not trip.is_empty()): continue
		if actor.global_position.distance_to(player.global_position) > 18.0: continue
		if not trip.is_empty() and State.distance(trip.bank, shore.bank) > 3.0: continue
		if trip.is_empty(): member.water_trip = _companion_shore(actor, formation)
		if pack:
			member.water_trip.fetch = true
			free -= 1
		changed = true
	if fetch and State.reserved(candidate) == before: return _result(false, "home.water_return", "")
	if not changed: return _result(false, "home.order_unavailable", "")
	var saved := _commit(candidate)
	if not saved.ok or not fetch: return saved
	var animator := player.get_node_or_null("AdaptiveLocomotionAnimator")
	if animator != null and animator.has_method("trigger_gesture"): animator.trigger_gesture("bow")
	return _result(true, "home.water_packed", "")

func _show_leaves(group: Dictionary) -> void:
	var loaded := State.carried(group) > 0
	if loaded or _showing_loads:
		Leaf.carry(player, group.get("water_load", false))
		for member: Dictionary in group.members:
			if is_instance_valid(actors.get(member.id)):
				Leaf.carry(actors[member.id], member.get("water_load", false))
	_showing_loads = loaded
	var count := int(group.get("water_store", 0))
	while _leaves.size() > count:
		var old: Node3D = _leaves.pop_back()
		old.queue_free()
	while _leaves.size() < count:
		var angle := (float(_leaves.size()) - 1.0) * 0.40
		var point := _nest.to_global(Vector3(sin(angle), 0.0, cos(angle)) * 1.72)
		var floor := _floor_hit(point)
		if floor.is_empty(): break
		var leaf := Leaf.create(_nest)
		leaf.position = _nest.to_local(floor.position) + Vector3.UP * 0.105
		leaf.rotation.y = angle
		leaf.scale = Vector3.ONE * 1.25
		_leaves.append(leaf)

func _arrived(actor: CharacterBody3D) -> bool:
	if not is_instance_valid(actor) or not actor.is_visible_in_tree() or not actor.is_on_floor(): return false
	# The wider social radius can overlap a nearby bay. A delivery needs
	# the same close approach as resting at the nest.
	if actor.global_position.distance_to(home_position()) > 3.5: return false
	var up := Space.up(self, actor.global_position)
	return has_ground(actor.global_position) and Shore.visible(actor, actor.global_position + up * 0.7, home_position() + up * 0.7)

func _store_arrivals() -> void:
	var group := group_state()
	var arrivals: Array[String] = []
	for member: Dictionary in group.members:
		if member.get("water_load", false) and _arrived(actors.get(member.id)): arrivals.append(member.id)
	var here: bool = group.get("water_load", false) and _arrived(player)
	if not here and arrivals.is_empty(): return
	var candidate := group.duplicate(true)
	if here: candidate.erase("water_load")
	for member: Dictionary in candidate.members:
		if member.id in arrivals: member.erase("water_load")
	candidate.water_store = int(candidate.get("water_store", 0)) + arrivals.size() + int(here)
	var result := _commit(candidate)
	if result.ok:
		for identity in arrivals: actors[identity].water_delivered()
		result.code = "home.water_stored"
		result.params = {"count": candidate.water_store, "max": State.WATER_CAPACITY}
	else:
		_deposit_retry = 5.0
	panel.announce_water(result)

func offer_water() -> Dictionary:
	if not _can_share(): return _result(false, "home.unavailable", "")
	var candidate := group_state().duplicate(true)
	if int(candidate.get("water_store", 0)) <= 0: return _result(false, "home.water_empty", "")
	var chosen := {}
	var lowest := State.DRINK_THRESHOLD
	for member: Dictionary in candidate.members:
		if State.hydration(member) >= lowest or not near_nest(member.id): continue
		var actor: Node = actors[member.id]
		if not member.get("water_trip", {}).is_empty() or not actor.can_accept_offer() or not Steering.clear_sight(actor, player): continue
		lowest = State.hydration(member)
		chosen = member
	if chosen.is_empty(): return _result(false, "home.water_wait", "")
	candidate.water_store -= 1
	chosen.hydration = minf(100.0, lowest + State.WATER_PORTION)
	var result := _commit(candidate)
	if not result.ok: return result
	actors[chosen.id].take_water()
	result.code = "home.water_shared"
	result.params = {"name": chosen.name}
	return result

func finish_water_trip(identity: String) -> bool:
	if not is_active() or _transaction: return false
	var candidate := group_state().duplicate(true)
	for member: Dictionary in candidate.get("members", []):
		if member.id != identity or member.get("water_trip", {}).is_empty(): continue
		var actor: CharacterBody3D = actors.get(identity)
		if not is_instance_valid(actor) or member.order != "follow" or not actor.is_visible_in_tree(): return false
		var source := {"water": Space.resolve(self, member.water_trip.water), "bank": Space.resolve(self, member.water_trip.bank)}
		if not Shore.valid_source(actor, water_provider(), source) or not Shore.can_drink(actor, water_provider(), source): return false
		if member.water_trip.get("fetch", false): member.water_load = true
		if State.hydration(member) < State.DRINK_THRESHOLD: member.hydration = 100.0
		member.erase("water_trip")
		return bool(_commit(candidate).ok)
	return false

func cancel_water_trip(identity: String) -> bool:
	if _transaction: return false
	var candidate := group_state().duplicate(true)
	for member: Dictionary in candidate.get("members", []):
		if member.id != identity or member.get("water_trip", {}).is_empty(): continue
		member.erase("water_trip")
		return bool(_commit(candidate).ok)
	return false

func _commit(candidate: Dictionary) -> Dictionary:
	var body: Dictionary = _body_record()
	var had_value: bool = body.has("home_group")
	var previous: Variant = body.get("home_group")
	_transaction = true
	body["home_group"] = candidate
	var saved: bool = bool(_saves.save_now())
	if not saved:
		if had_value:
			body["home_group"] = previous
		else:
			body.erase("home_group")
	_transaction = false
	return _result(saved, "home.order_saved" if saved else "home.save_failed", "Befehl gespeichert." if saved else "Speichern fehlgeschlagen. Die bisherige Gruppe und ihre Befehle bleiben erhalten.")

func _result(ok: bool, code: String, diagnostic: String) -> Dictionary:
	# The panel uses code/params. Keep message for existing diagnostic callers.
	return {"ok": ok, "code": code, "params": {}, "message": diagnostic}

func _floor_hit(position: Vector3) -> Dictionary:
	if not is_inside_tree() or _nest.get_world_3d() == null:
		return {}
	if not Space.ground_ready(self, position): return {}
	var up: Vector3 = Space.up(self, position)
	var ray := PhysicsRayQueryParameters3D.create(position + up * 1.2, position - up * 2.4, 1)
	ray.exclude = [player.get_rid()] if player is CollisionObject3D else []
	return _nest.get_world_3d().direct_space_state.intersect_ray(ray)

func has_ground(position: Vector3) -> bool:
	return not _floor_hit(position).is_empty()

func _dry(position: Vector3) -> bool:
	return Space.dry(self, position, 0.2)

func _clear_space(position: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Space.frame(self, position), position)
	query.collision_mask = 1 | 2
	query.exclude = [player.get_rid()] if player is CollisionObject3D else []
	return _nest.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func safe_step(actor: CharacterBody3D, direction: Vector3, distance: float = 1.2) -> bool:
	var next: Vector3 = actor.global_position + direction * distance
	var hit: Dictionary = _floor_hit(next)
	if hit.is_empty() or hit["normal"].dot(actor.up_direction) < 0.7 or not _dry(hit["position"]):
		return false
	var difference: float = (Vector3(hit["position"]) - actor.global_position).dot(actor.up_direction)
	if difference > 0.58 or difference < -0.85:
		return false
	var raised: Transform3D = actor.global_transform.translated(actor.up_direction * 0.56)
	return not actor.test_move(raised, direction * distance)
