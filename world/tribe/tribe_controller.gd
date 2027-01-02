extends Node

signal guidance_action(action: String, amount: float)
signal order_resolved(order: StringName, command_id: String, accepted: bool)
var _order_sequence: int = 0

const Settlements = preload("res://world/tribe/settlement_collection.gd")
const SettlementRuntime = preload("res://world/tribe/settlement_runtime.gd")
var settlements: Node
const SiteTransport = preload("res://world/tribe/transport/site_transport_state.gd")
const SiteTransportRuntime = preload("res://world/tribe/transport/site_transport_runtime.gd")
var site_transport: Node
var resource_areas: Node3D
const Husbandry = preload("res://world/tribe/village_husbandry.gd")
const HusbandryRuntime = preload("res://world/tribe/husbandry_runtime.gd")
const Housing = preload("res://world/tribe/village_housing.gd")
const Shelters = preload("res://world/tribe/village_shelters.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Industry = preload("res://world/tribe/modern_industry.gd")
const Model = preload("res://world/tribe/tribe_state.gd")
const Modern = preload("res://world/tribe/modern_phase_handoff.gd")
const Medieval = preload("res://world/tribe/medieval_phase_handoff.gd")
const MedievalTechnology = preload("res://world/tribe/medieval_technology.gd")
const LocalPath = preload("res://world/tribe/local_path_model.gd")
const Work = preload("res://world/tribe/village_work.gd")
const Navigation = preload("res://world/tribe/village_navigation.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const HomeState = preload("res://world/home_group/home_group_state.gd")
const Companion = preload("res://world/home_group/home_companion.gd")
const Assembly = preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const TribePanel = preload("res://ui/tribe/tribe_panel.gd")
const Visuals = preload("res://world/tribe/village_visuals.gd")
const NeighborRuntime = preload("res://world/tribe/neighbors/neighbor_runtime.gd")
const MOVEMENT_ARRIVAL_RADIUS: float = 0.45
var neighbors: Node3D

var home: Node
var player: CharacterBody3D
var panel: CanvasLayer
var camera_rig: RefCounted
var camera: Camera3D
var actors: Dictionary = {}
var selected: Array[String] = []
var navigation := Navigation.new()
var domestication: Node
var field_plow: Node3D
var riding: Node3D
var local_path: Node3D
var husbandry := HusbandryRuntime.new()
const SELECTION_HINT := "Wähle Bewohner und erteile gemeinsame oder einzelne Aufträge."
const ECONOMY_SAVE_FAILURE := "Speichern fehlgeschlagen. Der bisherige Stand bleibt erhalten."
const GROWTH_ENTRANCE := "Dorfwachstum wartet auf einen freien, erreichbaren Eingang."
var status: String = ""
var _state: Node
var _saves: Node
var _active: bool = false
var _campaign_id: String = ""
var _body_id: String = ""
var _village_id := ""
var _village_phase := -1
var _prepared: Dictionary = {}
var _token: String = ""
var _signature: String = ""
var _epoch_focus := ""
var _medieval_token: String = ""
var _medieval_signature: String = ""
var _routes: Dictionary = {}
var _goals: Dictionary = {}
const Dressing = preload("res://world/tribe/village_dressing.gd")
var _visuals: Node3D
var _smelting_now := false
var _carried_loads: Dictionary = {}
var _shelters: Node3D
var _growth_retry: float = 0.0
var _player_processing: Dictionary = {}
var _hidden_layers: Array[CanvasLayer] = []
var _player_visible_before: bool = true
var _previous_time_scale: float = 1.0
var _original_camera: Camera3D
var _focus := Vector3.ZERO
var _zoom: float = preload("res://world/tribe/tribe_camera.gd").DEFAULT_ZOOM
## Last command diagnostics, independent from the campaign/save state.
var last_order_metrics: Dictionary = {}
# A tool order can use fewer carriers than the active selection.
var flint_carriers: Array[String] = []
var _timer: float = 0.0
var _transaction: bool = false
var gathering_pending := false
var placement: String = ""
var building_preview: Node3D
var _route_retry: float = 0.0
var _stalls: Dictionary = {}
signal community_event(kind: StringName, details: Dictionary)

func _ready() -> void:
	var surface: RefCounted = Space.adapter(self)
	if surface != null: surface.origin_shifted.connect(surface_origin_shifted)
	husbandry.controller = self
	home = get_parent().get_node("HomeGroup")
	_state = get_node("/root/GameState")
	_saves = get_node("/root/SaveGameService")
	neighbors = NeighborRuntime.new()
	neighbors.controller = self
	add_child(neighbors)
	panel = TribePanel.new()
	panel.controller = self
	add_child(panel)
	var markers := preload("res://ui/tribe/village_markers.gd").new()
	markers.controller = self
	panel.add_child(markers)
	panel.move_child(markers, 0)
	building_preview = preload("res://world/tribe/building_placement_preview.gd").new()
	building_preview.controller = self
	add_child(building_preview)
	_saves.game_loaded.connect(_invalidate)
	_state.phase_changed.connect(_on_phase_changed)
	_state.world_seed_changed.connect(_invalidate)
	add_to_group(&"tribe_controller")
	domestication = preload("res://world/domestication/campaign_domestication.gd").new()
	domestication.name = "Domestication"
	add_child(domestication)
	field_plow = preload("res://world/tribe/field_plow_runtime.gd").new()
	field_plow.controller = self
	add_child(field_plow)
	riding = preload("res://world/tribe/riding_runtime.gd").new()
	riding.controller = self
	add_child(riding)
	site_transport = SiteTransportRuntime.new()
	site_transport.controller = self
	add_child(site_transport)
	settlements = SettlementRuntime.new()
	settlements.controller = self
	add_child(settlements)
	resource_areas = preload("res://world/tribe/resource_area_runtime.gd").new()
	resource_areas.controller = self
	add_child(resource_areas)
	local_path = preload("res://world/tribe/local_path_runtime.gd").new()
	local_path.controller = self
	add_child(local_path)

func _process(delta: float) -> void:
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and flow.loading: return
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group(&"player") as CharacterBody3D
	if player == null:
		return
	var manager: Node = get_tree().current_scene.get_node_or_null("WorldManager") if get_tree().current_scene else null
	if manager == null or not bool(manager.get("world_initialized")):
		return
	if _active and (_campaign_id != str(_state.campaign.data["id"]) or _body_id != _state.active_body_id or int(_state.current_phase) not in [1, 2, 3]):
		_deactivate()
	if not _active and int(_state.current_phase) in [1, 2, 3] and not village().is_empty():
		_activate()
	if can_move_camera():
		camera_rig.advance(delta)
		riding.follow_camera(delta)
	_timer -= delta
	if _timer <= 0:
		_timer = 0.2
		if _active and is_instance_valid(_visuals): _visuals.update_stock(village())
		panel.refresh()

func _on_phase_changed(phase: int) -> void:
	# A committed epoch advances the same paused town. Keep its camera,
	# residents and paths live while the chapter borrows the viewport.
	if not _continues_village(phase):
		_invalidate(phase)
		return
	_clear_confirmations()
	_village_phase = phase
	var data := village()
	_visuals.rebuild(data)
	_shelters.sync(data, actors)
	settlements.refresh_visuals()
	panel.refresh()

func _continues_village(phase: int) -> bool:
	if phase not in [2, 3] or phase != _village_phase + 1 or not get_tree().paused: return false
	if not medieval_runtime_available() or village().id != _village_id: return false
	if not is_instance_valid(camera) or not is_instance_valid(_visuals) or not is_instance_valid(_shelters): return false
	var campaign: Dictionary = _state.campaign.data
	return Modern.owns_origin(campaign, _body_id) and (phase == 2 or Modern.has_committed_handoff(campaign))

func _clear_confirmations() -> void:
	_prepared.clear()
	_token = ""
	_epoch_focus = ""
	_medieval_token = ""
	_medieval_signature = ""
	panel.cancel_confirmation()

func _invalidate(_value: Variant) -> void:
	navigation.cancel()
	_clear_confirmations()
	if panel._owns_pause:
		get_tree().paused = false
		panel._owns_pause = false
	_deactivate()

func _exit_tree() -> void:
	navigation.cancel()
	_deactivate()

func body() -> Dictionary:
	return _state.get_current_body_record()

func village() -> Dictionary:
	var value: Variant = Settlements.village(body())
	return value if value is Dictionary else {}

func village_body() -> Dictionary:
	return Settlements.view(body())

func replace_village(data: Dictionary) -> void:
	Settlements.replace_village(body(), data)

func anchor() -> Vector3:
	return Space.resolve(self, village()["anchor"])

func is_active() -> bool:
	return has_loaded_village() and not _transaction and not get_tree().paused

func can_move_camera() -> bool:
	return is_active() or (gathering_pending and has_loaded_village() and not get_tree().paused)

func has_loaded_village() -> bool:
	# Read-only maps/save observers still need the loaded residents at pause and
	# at 0x speed. This does not authorize simulation or village commands.
	var flow := get_node_or_null("/root/SessionFlow")
	return _active and (flow == null or not flow.loading) and int(_state.current_phase) in [1, 2, 3] and _campaign_id == str(_state.campaign.data["id"])

func medieval_runtime_available() -> bool:
	# A paused chapter/confirmation reads readiness without authorizing work.
	if not has_loaded_village() or _transaction or _body_id != _state.active_body_id or not navigation.is_ready(): return false
	var origin: Dictionary = Settlements.village(body(), Settlements.origin_id(body()))
	if origin.is_empty() or origin.get("species_id") != _state.campaign.data.player_species_id or origin.get("faction_id") != _state.campaign.data.player_faction_id: return false
	var problem: String = Settlements.validate(body(), _state.campaign.data) if body().has("settlements") else Model.validate(origin, body(), _state.campaign.data)
	if not problem.is_empty(): return false
	for runtime: Variant in [panel, neighbors, field_plow, local_path, site_transport, settlements, resource_areas, domestication]:
		if not is_instance_valid(runtime): return false
	for member: Dictionary in village().members:
		if not is_instance_valid(actors.get(str(member.id))): return false
	return true

func modern_runtime_available() -> bool:
	return int(_state.current_phase) in [2, 3] and medieval_runtime_available() \
		and Modern.owns_origin(_state.campaign.data, _body_id) and get_tree().get_first_node_in_group(&"world_map") != null \
		and is_instance_valid(panel._neighbors) and is_instance_valid(panel._neighbors.council_button)

func medieval_blockers() -> Array[String]:
	if int(_state.current_phase) != 1: return ["Die Antike folgt auf die Stammesphase."]
	if not _state.campaign.data.pending_transition.is_empty() or _saves.is_phase_transition_active(): return ["Ein anderer Übergang wird noch abgeschlossen."]
	if not Model.Ride.trip(village()).is_empty(): return [preload("res://core/localization/ui_text.gd").text("RIDE_BUSY")]
	if not medieval_runtime_available(): return ["Kehre zu deiner vollständig geladenen eigenen Siedlung mit sicheren Arbeitswegen zurück."]
	return []

func _medieval_context_signature() -> String:
	return JSON.stringify([_state.campaign.export_state(), _state.current_phase, _state.active_body_id, village().get("id", ""), get_node("/root/ProgressionService").export_state()]).sha256_text()

func prepare_medieval_confirmation() -> Dictionary:
	return prepare_epoch_confirmation(2)

func prepare_epoch_confirmation(target: int, focus: String = "") -> Dictionary:
	_epoch_focus = ""
	_medieval_token = ""
	_medieval_signature = ""
	if not get_tree().paused: return {"ok": false, "token": "", "problem": "Öffne zuerst die angehaltene Epochenbestätigung."}
	if (target == 3 and focus not in Modern.Focus.OPTIONS) or target not in [2, 3] or (target == 2 and not focus.is_empty()):
		return {"ok": false, "token": "", "problem": Modern.Text.text("EPOCH_MODERN_SEQUENCE")}
	var reasons: Array[String] = Modern.blockers(_state) if target == 3 else Medieval.blockers(_state)
	if not reasons.is_empty(): return {"ok": false, "token": "", "problem": reasons[0]}
	_epoch_focus = focus
	_medieval_signature = _medieval_context_signature()
	_medieval_token = "%s:%s" % [_medieval_signature, Time.get_ticks_usec()]
	return {"ok": true, "token": _medieval_token, "problem": ""}

func cancel_medieval_confirmation(token: String) -> void:
	if token != _medieval_token: return
	_epoch_focus = ""
	_medieval_token = ""
	_medieval_signature = ""

func confirmed_medieval_handoff(token: String) -> Dictionary:
	if not _epoch_focus.is_empty() or not Medieval.blockers(_state).is_empty(): return {}
	return _confirmed_origin(token)

func confirmed_modern_handoff(token: String) -> Dictionary:
	if _epoch_focus not in Modern.Focus.OPTIONS or not Modern.blockers(_state).is_empty(): return {}
	var origin := _confirmed_origin(token)
	if not origin.is_empty(): origin["focus"] = _epoch_focus
	return origin

func _confirmed_origin(token: String) -> Dictionary:
	if token.is_empty() or token != _medieval_token or not get_tree().paused or _medieval_context_signature() != _medieval_signature: return {}
	var visible_confirmation: bool = false
	for view: Node in get_tree().get_nodes_in_group(&"medieval_phase_confirmation"):
		if view.has_method("epoch_confirmation_matches") and bool(view.epoch_confirmation_matches(token)): visible_confirmation = true
	if not visible_confirmation: return {}
	var origin: Dictionary = Settlements.village(body(), Settlements.origin_id(body()))
	return {"body_id": body().id, "tribe_id": origin.id, "species_id": origin.species_id, "faction_id": origin.faction_id}

func blockers() -> Array[String]:
	if int(_state.current_phase) != 0:
		return ["Dein Stamm befindet sich bereits in einem anderen Zeitalter."]
	if not home.can_use_panel() or not is_instance_valid(player) or bool(player.is_dead):
		return ["Kehre zuerst mit deiner Kreatur in die geladene Welt zurück."]
	var group: Dictionary = home.group_state()
	if group.is_empty():
		return ["Lege mit N einen Heimatplatz für deine Nestgruppe fest."]
	var problem: String = HomeState.validate(group, str(body()["id"]), str(_state.campaign.data["player_species_id"]))
	if not problem.is_empty():
		return [problem]
	if player.global_position.distance_to(home.home_position()) > 5.0:
		return ["Kehre zum Heimatplatz zurück, um mit deiner Gruppe fortzuschreiten."]
	for member: Dictionary in group["members"]:
		if not is_instance_valid(home.actors.get(member["id"])) or Space.resolve(self, member["position"]).distance_to(home.home_position()) > 6.0:
			return ["Rufe beide Gefährten mit N → Heimkehren zum Heimatplatz."]
	if not _state.campaign.data["pending_transition"].is_empty() or _transaction:
		return ["Ein anderer Übergang wird noch abgeschlossen."]
	return []

func confirmation_ground_pending() -> bool:
	# A returning party can straddle the edge of the current fine collision
	# cover. Keep actual order, distance or phase blockers actionable.
	if Space.adapter(self) == null or not blockers().is_empty(): return false
	if not Space.ground_ready(self, home.home_position()) or not Space.ground_ready(self, player.global_position):
		return true
	for actor: Node3D in home.actors.values():
		if not Space.ground_ready(self, actor.global_position): return true
	return false

func advance_confirmation_ground(delta: float) -> void:
	if not get_tree().paused or not panel.confirmation_open or not panel._waiting_for_founding_ground:
		return
	var surface: RefCounted = Space.adapter(self)
	if surface == null or not is_instance_valid(player): return
	# Only the technical tile/shape queue advances inside this modal. Ordinary
	# scene processing, including terrain presentation and actors, stays paused.
	var up: Vector3 = Space.up(self, player.global_position)
	surface.terrain.set_motion_hint(up, Vector3.ZERO)
	surface.terrain.stream_at(up)
	surface.terrain.advance_streaming(delta)

func prepare_confirmation() -> String:
	_prepared.clear()
	_token = ""
	var reasons: Array[String] = blockers()
	if not reasons.is_empty():
		return reasons[0]
	navigation.rebuild(home, home.home_position())
	var sites: Dictionary = navigation.sites()
	if sites.is_empty():
		return "Für das erste Dorf fehlen sichere Wege und fünf freie Arbeitsplätze. Verlege den Heimatplatz auf eine größere trockene Fläche."
	for actor: Node3D in home.actors.values():
		if not home.has_ground(actor.global_position) or navigation.route(actor.global_position, home.home_position()).is_empty():
			return "Ein Gefährte erreicht den Dorfplatz noch nicht. Hole ihn näher heran."
	if not home.has_ground(player.global_position) or navigation.route(player.global_position, home.home_position()).is_empty():
		return "Deine Kreatur erreicht den Dorfplatz noch nicht."
	_prepared = Model.create(home.group_state(), _state.campaign.data, player.export_runtime_state(), sites)
	var problem: String = Model.validate(_prepared, body(), _state.campaign.data)
	if not problem.is_empty():
		_prepared.clear()
		return problem
	_signature = _current_signature()
	_token = "%s:%s" % [_signature.sha256_text(), Time.get_ticks_usec()]
	return ""

func _current_signature() -> String:
	return JSON.stringify([_state.campaign.data["id"], _state.active_body_id, _state.current_phase, home.group_state(), player.export_runtime_state()])

func confirmed_handoff(token: String) -> Dictionary:
	if token.is_empty() or token != _token or _prepared.is_empty() or not panel.confirmation_open or not get_tree().paused or _current_signature() != _signature or not blockers().is_empty():
		return {}
	return _prepared.duplicate(true)

func _activate() -> void:
	var problem: String = Settlements.validate(body(), _state.campaign.data) if body().has("settlements") else Model.validate(village(), body(), _state.campaign.data)
	if not problem.is_empty():
		status = problem
		return
	# Wait for terrain collision and the home controller's reference to the player.
	if home.player == null or not home.has_ground(Space.resolve(self, village()["anchor"])):
		return
	if navigation.pending: return
	if navigation.completed_generation != navigation.generation:
		Model.upgrade(village())
		navigation.begin(home, Space.resolve(self, village()["anchor"]), village(), navigation_extent())
		return
	if navigation.graph.get_point_count() == 0:
		navigation.cancel()
		return
	# The home controller refreshes on a slower tick. Install the visible nest
	# with this runtime, so a cold start cannot briefly expose the default home.
	get_parent().global_position = Space.resolve(self, body().home_group.anchor)
	_campaign_id = str(_state.campaign.data["id"])
	_body_id = _state.active_body_id
	_village_id = village().id
	_village_phase = _state.current_phase
	_player_visible_before = player.visible
	_player_processing = {"process": player.is_processing(), "physics": player.is_physics_processing(), "input": player.is_processing_input(), "unhandled": player.is_processing_unhandled_input(), "collision_layer": player.collision_layer, "collision_mask": player.collision_mask}
	player.collision_layer = 0
	# The player is now a resident on the same navigation graph as companions.
	# Use their terrain/obstacle mask; a waiting animal must not pin only this
	# one carrier to a route which every other resident can traverse.
	player.collision_mask = 1 | 2
	player.set_process(false)
	player.set_physics_process(false)
	player.set_process_input(false)
	player.set_process_unhandled_input(false)
	_hide_creature_ui(player)
	_original_camera = player.get_viewport().get_camera_3d()
	var blueprint: Dictionary = Assembly.load_best_available()
	if blueprint.is_empty():
		blueprint = Assembly.create_default()
	for i in range(village()["members"].size()):
		var member: Dictionary = village()["members"][i]
		var actor: CharacterBody3D = player if member.id == _state.campaign.data.player_object_id else Companion.new()
		if actor != player:
			get_parent().get_parent().add_child(actor)
			# The two founding residents retain their nest colours when the
			# controller takes over. Identify them by ID even after a reload.
			var form := blueprint
			var founders: Array = home.group_state().get("members", [])
			for index in founders.size():
				if founders[index].id == member.id:
					actor.personality = "guardian" if index == 0 else "scout"
					form = preload("res://world/home_group/living_companion.gd").individual_coat(blueprint, index == 0)
					break
			actor.setup(self, member, form, i)
			actor.set_physics_process(false)
		actor.global_position = Space.resolve(self, member["position"])
		actor.velocity = Vector3.ZERO
		actors[member["id"]] = actor
		selected.append(str(member["id"]))
	player.visible = actors.has(str(_state.campaign.data.player_object_id))
	camera = Camera3D.new()
	get_parent().get_parent().add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 1200.0
	_focus = anchor()
	camera_rig = preload("res://world/tribe/tribe_camera.gd").new()
	camera_rig.setup(self)
	camera.make_current()
	_visuals = Visuals.new()
	_visuals.screen_labels = true
	_visuals.street_navigation = navigation
	get_parent().get_parent().add_child(_visuals)
	_visuals.rebuild(village())
	_shelters = Shelters.new()
	_shelters.screen_labels = true
	get_parent().get_parent().add_child(_shelters)
	_shelters.sync(village(), actors)
	_previous_time_scale = Engine.time_scale
	_active = true
	neighbors.refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	status = SELECTION_HINT
	panel.refresh()

func _hide_creature_ui(node: Node) -> void:
	if node is CanvasLayer and node.visible and not node.is_in_group(&"discovery_journal") and not node.is_in_group(&"minimap_hud"):
		_hidden_layers.append(node)
		node.hide()
	for child: Node in node.get_children():
		_hide_creature_ui(child)

func _deactivate() -> void:
	_growth_retry = 0.0
	if is_instance_valid(riding): riding.clear_runtime()
	if is_instance_valid(local_path): local_path.clear_runtime()
	if not _active:
		return
	_active = false
	if gathering_pending:
		gathering_pending = false
		_transaction = false
	Engine.time_scale = _previous_time_scale
	neighbors.clear_runtime()
	if is_instance_valid(player):
		var animator := player.get_node_or_null("AdaptiveLocomotionAnimator")
		if animator != null: animator.stop_meal()
	for actor: Node in actors.values():
		if is_instance_valid(actor) and actor != player:
			Space.untrack(actor)
			actor.queue_free()
	actors.clear()
	selected.clear()
	_routes.clear()
	_goals.clear()
	placement = ""
	_stalls.clear()
	if camera_rig != null:
		camera_rig.close()
		camera_rig = null
	if is_instance_valid(camera):
		Space.untrack(camera)
		camera.queue_free()
	if is_instance_valid(_visuals):
		Space.untrack(_visuals)
		_visuals.queue_free()
	if is_instance_valid(_shelters):
		Space.untrack(_shelters)
		_shelters.queue_free()
	if is_instance_valid(player):
		for child_name: String in ["TribeSelection", "TribeCargo"]:
			var indicator: Node = player.get_node_or_null(child_name)
			if indicator != null:
				indicator.queue_free()
		player.visible = _player_visible_before
		player.collision_layer = int(_player_processing.get("collision_layer", 1))
		player.collision_mask = int(_player_processing.get("collision_mask", 5))
		player.set_process(_player_processing.get("process", true))
		player.set_physics_process(_player_processing.get("physics", true))
		player.set_process_input(_player_processing.get("input", true))
		player.set_process_unhandled_input(_player_processing.get("unhandled", true))
	for layer_node: CanvasLayer in _hidden_layers:
		if is_instance_valid(layer_node):
			layer_node.show()
	_hidden_layers.clear()
	if is_instance_valid(_original_camera):
		_original_camera.make_current()

func _update_camera() -> void:
	if camera_rig != null: camera_rig.update_camera()

func zoom(amount: float) -> void:
	if not can_move_camera(): return
	_zoom = clampf(_zoom + amount, camera_rig.MIN_ZOOM, camera_rig.MAX_ZOOM)

func set_game_speed(multiplier: float) -> void:
	if _active and not _transaction and multiplier in [1.0, 2.0, 3.0]:
		# The persisted campaign factor is already applied by simulation_delta().
		# Clear the obsolete UI engine multiplier so a legacy 2x slot cannot become 6x.
		Engine.time_scale = 1.0
		# Deactivation/reload must not restore the obsolete multiplier captured
		# before this authoritative campaign-speed selection.
		_previous_time_scale = 1.0
		_state.set_simulation_speed(multiplier)
		panel.refresh()


func member_record(identity: String) -> Dictionary:
	for member: Dictionary in village().get("members", []):
		if member["id"] == identity:
			return member
	return {}

func select_member(identity: String, additive: bool = false) -> void:
	if gathering_pending: return
	if not actors.has(identity):
		return
	if not additive:
		selected.clear()
	if additive and identity in selected:
		selected.erase(identity)
	else:
		selected.append(identity)
	if is_active() and not selected.is_empty():
		guidance_action.emit("tribe_single" if selected.size() == 1 else "tribe_group", 1.0)
	panel.refresh()

func select_all() -> void:
	if gathering_pending: return
	selected.clear()
	for identity: String in actors:
		selected.append(identity)
	if is_active() and not selected.is_empty():
		guidance_action.emit("tribe_single" if selected.size() == 1 else "tribe_group", 1.0)
	panel.refresh()

func screen_select(rect: Rect2, additive: bool) -> bool:
	if gathering_pending: return false
	if not additive:
		selected.clear()
	var found: bool = false
	for identity: String in actors:
		var actor: Node3D = actors[identity]
		if not camera.is_position_behind(actor.global_position) and rect.has_point(camera.unproject_position(actor.global_position + Space.up(self, actor.global_position))):
			found = true
			if identity not in selected:
				selected.append(identity)
	if is_active() and not selected.is_empty():
		guidance_action.emit("tribe_single" if selected.size() == 1 else "tribe_group", 1.0)
	panel.refresh()
	return found

func project_at(position: Vector2) -> bool:
	if not is_active() or not placement.is_empty() or village().project.is_empty() or not is_instance_valid(camera):
		return false
	var site: Vector3 = Space.resolve(self, village().project.position)
	if camera.is_position_behind(site): return false
	var up: Vector3 = Space.up(self, site)
	var base: Vector2 = camera.unproject_position(site)
	var top: Vector2 = camera.unproject_position(site + up * 2.8)
	# The model and its label occupy a short vertical span in the overview.
	var segment: Vector2 = top - base
	var t: float = clampf((position - base).dot(segment) / maxf(segment.length_squared(), 1.0), 0.0, 1.0)
	if position.distance_to(base + segment * t) > 35.0: return false
	# Reject projected sites hidden on the far side of terrain. Labels can sit
	# above the ground, so allow the ray to land a few metres behind the site.
	var hit: Dictionary = ground_hit(position)
	return not hit.is_empty() and hit.position.distance_to(site) < 5.0

func resource_details(identity: String) -> Dictionary:
	for site: Dictionary in _resource_sites():
		if site.id != identity: continue
		var assigned: int = 0
		for member: Dictionary in village().members:
			if _works_at_resource(member, site): assigned += 1
		site.assigned = assigned
		return site
	return {}

func _works_at_resource(member: Dictionary, site: Dictionary) -> bool:
	if member.order != site.kind or member.get("resource_area_id", "") != "": return false
	if site.get("local", false): return member.get("resource_source_id", "") == site.id
	if member.get("resource_source_id", "") != "": return false
	var assigned_id: String = str(member.get("workplace_id", ""))
	return assigned_id == site.id or assigned_id.is_empty() and (not site.station or site.get("includes_base", false))

func _resource_sites() -> Array[Dictionary]:
	var data: Dictionary = village()
	var result: Array[Dictionary] = []
	if data.is_empty(): return result
	for kind: String in data.deposits:
		var primary: String = {"wood": "forester", "stone": "quarry", "water": "well", "fiber": "fiberbed"}.get(kind, "")
		if kind in ["water", "fiber"] and not data.economy.stations.has(primary):
			continue
		if not primary.is_empty() and data.economy.stations.has(primary):
			continue # The first station owns the same visible source.
		var deposit: Dictionary = data.deposits[kind]
		result.append({"id": deposit.id, "kind": kind, "position": deposit.position,
			"remaining": int(deposit.remaining), "station": false})
	for key: String in data.economy.stations:
		if Economy.station_kind(key) in Economy.PROCESSORS: continue
		var station: Dictionary = data.economy.stations[key]
		result.append({"id": station.id, "kind": Economy.STATIONS[Economy.station_kind(key)],
			"position": station.position, "remaining": int(Economy.station_source(data, key).remaining),
			"station": true, "includes_base": key in Economy.STATIONS})
	for source: Dictionary in Economy.LocalSources.entries(data).values():
		result.append({"id": source.id, "kind": source.resource_id, "position": source.position,
			"remaining": source.remaining, "station": false, "local": true, "prop_kind": source.prop_kind})
	return result

func resource_at(position: Vector2) -> Dictionary:
	if not is_active() or not placement.is_empty() or not is_instance_valid(camera): return {}
	var hit: Dictionary = ground_hit(position)
	if hit.is_empty(): return {}
	var best: Dictionary = {}
	var nearest: float = INF
	for site: Dictionary in _resource_sites():
		var point: Vector3 = Space.resolve(self, site.position)
		if camera.is_position_behind(point) or hit.position.distance_to(point) > 4.0: continue
		if site.get("local", false):
			if int(site.remaining) == 0 or hit.position.distance_to(point) > 0.65: continue
			var error: float = position.distance_to(camera.unproject_position(point + Space.up(self, point) * 0.1))
			if error < 18.0 and error < nearest: nearest = error; best = site
			continue
		var base: Vector2 = camera.unproject_position(point)
		var span: Vector2 = camera.unproject_position(point + Space.up(self, point) * 2.3) - base
		var t: float = clampf((position - base).dot(span) / maxf(span.length_squared(), 1.0), 0.0, 1.0)
		var error: float = position.distance_to(base + span * t)
		if error < 34.0 and error < nearest:
			nearest = error
			best = site
	return best

func adjust_resource_workers(identity: String, change: int) -> bool:
	var site: Dictionary = resource_details(identity)
	if not is_active() or site.is_empty() or change not in [-1, 1]: return false
	if site.get("local", false): return resource_areas.source_workers(identity, change)
	var chosen: String = ""
	if change > 0:
		# Fill a free resident first; never steal a constructor or freight carrier.
		for preferred: bool in [true, false]:
			for member: Dictionary in village().members:
				if SiteTransport.bound(body(), member.id) or Model.Equipment.bound(village(), str(member.id)) or Model.Field.PlowBinding.bound(village(), str(member.id)) or Model.Path.bound(village(), str(member.id)) or member.construction_id != "" or member.cargo != "": continue
				if _works_at_resource(member, site): continue
				if (member.order in ["wait", "move"]) == preferred:
					chosen = member.id
					break
			if not chosen.is_empty(): break
	else:
		for member: Dictionary in village().members:
			if _works_at_resource(member, site) and not SiteTransport.bound(body(), member.id) and not Model.Equipment.bound(village(), str(member.id)) and member.construction_id == "" and member.cargo == "":
				chosen = member.id
				break
	if chosen.is_empty():
		status = preload("res://core/localization/ui_text.gd").text("RESOURCE_AREA_NO_WORKER")
		panel.refresh()
		return false
	var prior: Array[String] = selected.duplicate()
	selected = [chosen]
	var accepted: bool = issue_workplace(site.id) if change > 0 and site.station else issue_order(site.kind if change > 0 else "move", Vector3.ZERO if change > 0 else anchor())
	selected = prior
	panel.refresh()
	return accepted

func ground_hit(position: Vector2) -> Dictionary:
	if not is_instance_valid(camera) or not is_instance_valid(player): return {}
	var origin: Vector3 = camera.project_ray_origin(position)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(position) * 200, 1)
	ray.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(ray)

func screen_command(position: Vector2) -> void:
	if not is_active(): return
	if placement.is_empty() and not selected.is_empty():
		var marker: String = panel.get_node("VillageMarkers").order_at(position)
		if not marker.is_empty():
			request_panel_order(marker)
			return
	var hit: Dictionary = ground_hit(position)
	if hit.is_empty():
		status = "Hier ist kein geladener Boden."
		_resolve_order("move", false)
		return
	var target: Vector3 = hit["position"]
	if placement == Model.Ride.KIND:
		riding.confirm(target)
		return
	if not placement.is_empty():
		if issue_order(placement, target):
			placement = ""
		return
	for site: Dictionary in village().economy.stations.values():
		if target.distance_to(Space.resolve(self, site.position)) < 1.8:
			issue_workplace(site.id)
			return
	for kind: String in village()["deposits"]:
		if kind in ["water", "fiber"] and not village()["economy"]["stations"].has("well" if kind == "water" else "fiberbed"):
			continue
		if target.distance_to(Space.resolve(self, village()["deposits"][kind]["position"])) < 1.8:
			request_panel_order(kind)
			return
	request_panel_order("move", target)

# Routine player commands can wait for disk while the camera moves.
# A transaction locks resident simulation and selection until the receipt.
# Programmatic commands keep their synchronous durable-result contract.
func request_panel_order(order: String, destination: Vector3 = Vector3.ZERO) -> void:
	if gathering_pending: return
	if order not in ["wood", "stone", "food", "water", "move", "wait", "resume"] or not _saves.session_active or not is_active() or selected.is_empty():
		issue_order(order, destination)
		return
	var origin: Dictionary = village()
	var started := Time.get_ticks_usec()
	last_order_metrics = {"order": order, "ok": false, "committed": false}
	if _saves.background_save_pending():
		# Wait for the existing writer before mutating this village. Do not
		# start a writer reentrantly inside the completion signal of a load.
		_set_gather_pending()
		while _saves.background_save_pending():
			await get_tree().process_frame
			if not _still_gathering(origin): return
		gathering_pending = false
		_transaction = false
		if not is_active() or not _saves.session_active:
			status = "Die Gruppe kann gerade keine Befehle annehmen."
			_resolve_order(order, false)
			_finish_order_timing(started, false)
			return
	var before: Dictionary = origin.duplicate(true)
	var ok := _prepare_order(order, destination, 18.0, "", before)
	if ok:
		_set_gather_pending()
		var save_start := Time.get_ticks_usec()
		ok = _saves.request_background_save()
		last_order_metrics["dispatch_ms"] = (Time.get_ticks_usec() - save_start) / 1000.0
		if ok and _saves.background_save_pending():
			ok = await _saves.background_save_finished
			if not _still_gathering(origin): return
		gathering_pending = false
		_finish_commit(ok, before, save_start)
	var feedback_started := Time.get_ticks_usec()
	_resolve_order(order, ok)
	last_order_metrics["feedback_ms"] = (Time.get_ticks_usec() - feedback_started) / 1000.0
	_finish_order_timing(started, ok)

func _still_gathering(origin: Dictionary) -> bool:
	if not gathering_pending: return false
	if is_same(village(), origin): return true
	# Never publish a receipt or roll back into another village.
	gathering_pending = false
	_transaction = false
	return false

func _set_gather_pending() -> void:
	gathering_pending = true
	_transaction = true
	status = "Wird gespeichert …"
	panel.refresh()

func camp_plan_available(data: Dictionary) -> bool:
	var phase := int(_state.current_phase)
	if phase not in [1, 2, 3] or not data.project.is_empty(): return false
	if data.id != Settlements.selected_id(body()): return false
	return phase == 1 or data.id != Settlements.origin_id(body())

## A group break is tied to the residents shown on the camp card, never to
## the current building selection. A delivery or a meal can change that list
## between button-down and release, so check the live receipts again.
func request_camp_break(kind: String, expected: Array) -> bool:
	if not is_active() or gathering_pending or kind not in ["drink", "feed"] or expected.is_empty(): return false
	var data := village()
	if not camp_plan_available(data): return false
	var supply: Dictionary = get_node("/root/ProgressionService").get_active_settlement_supply()
	if expected != supply.care.get(kind, []): return false
	return _commit_break(data, kind, expected)

func waiting_breaks() -> Dictionary:
	var data := village()
	var unavailable := []
	var neighbor: Dictionary = body().get("tribal_neighbor", {})
	for member: Dictionary in data.members:
		if member.order != "wait": continue
		if not _can_take_break(data, member.id) or neighbor.get("barter", {}).get("carrier") == member.id:
			unavailable.append(member.id)
	for animal: Dictionary in body().get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
		var id: String = animal.get("pending", {}).get("actor_id", "")
		if not id.is_empty(): unavailable.append(id)
	return Work.waiting_breaks(data, unavailable)

func request_waiting_break(kind: String, expected: Array) -> bool:
	if not is_active() or gathering_pending or kind not in ["drink", "feed"] or expected.is_empty(): return false
	if expected != waiting_breaks()[kind]: return false
	return _commit_break(village(), kind, expected)

func _can_take_break(data: Dictionary, id: String) -> bool:
	if not actors.has(id) or SiteTransport.bound(body(), id) or Model.Ride.owns(data, id) or LocalPath.bound(data, id): return false
	if Model.Field.PlowBinding.bound(data, id) or Model.Equipment.bound(data, id): return false
	return not body().get("tribal_neighbor", {}).get("aid", {}).get("shipments", {}).has(id)

func _commit_break(data: Dictionary, kind: String, expected: Array) -> bool:
	for id: String in expected:
		if not _can_take_break(data, id): return false
	var started := Time.get_ticks_usec()
	last_order_metrics = {"order": kind, "ok": false, "committed": false}
	var before := data.duplicate(true)
	_transaction = true
	Work.begin_care(data, kind, expected)
	var ok := _finish_commit(_saves.save_now(), before, started)
	# Follow the dispatched group. Receipts and route markers must use the
	# same people, even if a different team was selected before the click.
	if ok: selected.assign(expected)
	_resolve_order(kind, ok)
	return _finish_order_timing(started, ok)

func issue_order(order: String, destination: Vector3 = Vector3.ZERO, movement_limit: float = 18.0) -> bool:
	var started: int = Time.get_ticks_usec()
	last_order_metrics = {"order": order, "ok": false, "committed": false}
	if not is_active() or selected.is_empty():
		status = "Wähle zuerst mindestens einen Bewohner aus." if selected.is_empty() else "Die Gruppe kann gerade keine Befehle annehmen."
		_resolve_order(order, false)
		return _finish_order_timing(started, false)
	if order in Economy.BUILDINGS + Housing.BUILDS and destination == Vector3.ZERO and is_active():
		if int(village()["tools"]) == 0:
			status = "Zuerst ein Steinwerkzeug herstellen."
			_resolve_order(order, false)
			return _finish_order_timing(started, false)
		if not village()["project"].is_empty() and village()["project"]["kind"] == order:
			destination = Space.resolve(self, village()["project"]["position"])
		else:
			placement = order
			status = "Rechtsklick auf einen freien Bauplatz · Esc bricht die Platzierung ab."
			panel.refresh()
			return _finish_order_timing(started, true)
	var success: bool = _commit_order(order, destination, movement_limit)
	var feedback_started: int = Time.get_ticks_usec()
	_resolve_order(order, success)
	last_order_metrics["feedback_ms"] = (Time.get_ticks_usec() - feedback_started) / 1000.0
	return _finish_order_timing(started, success)

func _cultivation_problem(order: String) -> String:
	if selected.size() != 1: return "FIELD_SELECT_ONE"
	var member: Dictionary = member_record(str(selected[0]))
	if order == "resume" and member.get("paused_order", "") != "cultivate": return "FIELD_BUSY"
	var problem: String = Model.Field.preflight(village(), member)
	if not problem.is_empty(): return problem
	for animal: Dictionary in body().get("domesticated_animals", {}).get("registry", {}).get("animals", {}).values():
		if animal.get("handler_id") == member.id or animal.get("pending", {}).get("actor_id") == member.id: return "FIELD_BUSY"
	var neighbor: Dictionary = body().get("tribal_neighbor", {})
	if neighbor.get("aid", {}).get("shipments", {}).has(member.id) or (neighbor.get("barter", {}).get("leg", "") in ["outbound", "inbound", "return_wood", "return_food"] and neighbor.barter.get("carrier") == member.id): return "FIELD_BUSY"
	if not navigation.is_ready(): return "FIELD_UNREACHABLE"
	for index in range(Model.Field.CELLS):
		var target: Vector3 = Space.resolve(self, Model.Field.cell_position(village(), index))
		if navigation.route(actors[member.id].global_position, target).is_empty(): return "FIELD_UNREACHABLE"
	return ""

func _finish_order_timing(started: int, success: bool) -> bool:
	last_order_metrics["total_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	last_order_metrics["ok"] = success
	return success

func _resolve_order(order: String, success: bool) -> void:
	if order != "flint" or not success: flint_carriers.clear()
	_order_sequence += 1
	order_resolved.emit(StringName(order), "%d:%d" % [get_instance_id(), _order_sequence], success)
	panel.refresh()

func issue_workplace(identity: String) -> bool:
	var started: int = Time.get_ticks_usec()
	last_order_metrics = {"order": "workplace", "ok": false, "committed": false}
	if not is_active() or selected.is_empty():
		status = preload("res://core/localization/ui_text.gd").text("WORKPLACE_SELECT_RESIDENT")
		_resolve_order("workplace", false)
		return _finish_order_timing(started, false)
	var key: String = Economy.station_key(village(), identity)
	if key.is_empty():
		status = preload("res://core/localization/ui_text.gd").text("WORKPLACE_UNKNOWN")
		_resolve_order("workplace", false)
		return _finish_order_timing(started, false)
	var destination: Vector3 = Space.resolve(self, village().economy.stations[key].position)
	if not navigation.is_ready() or navigation.route(anchor(), destination).is_empty():
		status = preload("res://core/localization/ui_text.gd").text("WORKPLACE_UNREACHABLE")
		_resolve_order("workplace", false)
		return _finish_order_timing(started, false)
	for identity_selected: String in selected:
		if not actors.has(identity_selected) or navigation.route(actors[identity_selected].global_position, destination).is_empty():
			status = preload("res://core/localization/ui_text.gd").text("WORKPLACE_UNREACHABLE")
			_resolve_order("workplace", false)
			return _finish_order_timing(started, false)
	var success: bool = _commit_order(Economy.STATIONS[Economy.station_kind(key)], Vector3.ZERO, 18.0, identity)
	var feedback_started: int = Time.get_ticks_usec()
	_resolve_order("workplace", success)
	last_order_metrics["feedback_ms"] = (Time.get_ticks_usec() - feedback_started) / 1000.0
	return _finish_order_timing(started, success)

func control_construction(action: String) -> Dictionary:
	var text = preload("res://core/localization/ui_text.gd")
	if not is_active(): return {"ok": false, "code": "CONSTRUCTION_INACTIVE"}
	var before: Dictionary = village().duplicate(true)
	var result: Dictionary = Model.Construction.command(village(), action)
	if not result.ok:
		status = text.text(result.code)
		panel.refresh()
		return result
	MedievalTechnology.StorageLedger.observe(village(), before.stock)
	_transaction = true
	var success: bool = _saves.save_now()
	if not success:
		replace_village(before)
		result = {"ok": false, "code": "CONSTRUCTION_SAVE_FAILED"}
	_transaction = false
	_routes.clear()
	_goals.clear()
	if success:
		placement = ""
		_visuals.rebuild(village())
		if village().project.is_empty() and before.project.get("kind") in Housing.BUILDS:
			navigation.begin(home, anchor(), village(), navigation_extent())
	status = text.text(result.code)
	panel.refresh()
	return result

## Shared, non-committing preflight for the ghost and the actual click.
## The writer always checks again; a previously green ghost is not authorization.
func placement_check(kind: String, target: Vector3) -> Dictionary:
	var result := {"ok": false, "position": target, "reason": ""}
	if not is_active() or selected.is_empty():
		result.reason = "Wähle zuerst mindestens einen Bewohner aus." if selected.is_empty() else "Die Gruppe kann gerade keine Befehle annehmen."
		return result
	if kind not in Economy.BUILDINGS + Housing.BUILDS or not target.is_finite():
		result.reason = "Hier ist kein geladener Boden."
		return result
	for identity: String in selected:
		if SiteTransport.bound(body(), identity) or Model.Equipment.bound(village(), identity):
			result.reason = preload("res://core/localization/ui_text.gd").text("EQUIPMENT_BUSY" if Model.Equipment.bound(village(), identity) else "SITE_FREIGHT_BUSY")
			return result
	if not navigation.is_ready():
		result.reason = "Die Dorfwege werden geprüft. Bitte einen Moment warten."
		return result
	var data: Dictionary = village()
	result.reason = _construction_problem(kind, data)
	if not result.reason.is_empty(): return result
	if not data.project.is_empty():
		result.reason = "Schließe zuerst die laufende Arbeit ab."
		return result
	var snapped: Vector3 = navigation.snap(target)
	if not snapped.is_finite() or snapped.distance_to(target) > 1.8:
		result.reason = "Hier fehlen Platz, trockener Boden oder ein freier Weg zum Lager."
		return result
	result.position = snapped
	if neighbors.occupies(snapped) or (settlements != null and settlements.occupies(snapped)) or not (navigation.free_shelter(snapped, data, kind) if kind in Housing.BUILDS else navigation.free_workplace(snapped, data, kind)):
		result.reason = "Hier fehlen Platz, trockener Boden oder ein freier Weg zum Lager."
		return result
	for identity: String in selected:
		if not actors.has(identity) or navigation.route(actors[identity].global_position, snapped).is_empty():
			result.reason = "Ein ausgewählter Bewohner erreicht diesen Bauplatz nicht."
			return result
	result.ok = true
	return result

func _industry_problem(order: String, data: Dictionary) -> String:
	if order in ["ore", "smelt"]:
		return preload("res://core/localization/ui_text.gd").text("M8_MINE_LOCKED") if int(_state.current_phase) not in [2, 3] or not MedievalTechnology.unlocked(data, MedievalTechnology.STORAGE) else ""
	return _construction_problem(order, data) if order in ["mine", "smelter", "wind_generator"] else ""

## Unlocking mining permits construction. Sending people to work also
## requires a finished local mine, even through the profession controls.
func _can_mine(data: Dictionary) -> bool:
	var problem := _industry_problem("ore", data)
	if not problem.is_empty():
		status = problem
		return false
	if not data.economy.stations.has("mine"):
		status = preload("res://core/localization/ui_text.gd").text("M8_MINE_REQUIRED")
		return false
	return true

func _construction_problem(order: String, data: Dictionary) -> String:
	if order in ["mine", "smelter", "wind_generator"] and (int(_state.current_phase) not in [2, 3] or not MedievalTechnology.unlocked(data, MedievalTechnology.STORAGE)):
		return preload("res://core/localization/ui_text.gd").text("M8_MINE_LOCKED")
	if Model.Construction.state(data.project) == "recovering":
		return preload("res://core/localization/ui_text.gd").text("CONSTRUCTION_RECOVERING")
	if order in Economy.BUILDINGS and Economy.next_station(data, order).is_empty():
		return preload("res://core/localization/ui_text.gd").text("WORKPLACE_LIMIT")
	if (order == "tool" and int(data.tools) == 1) or (order in Housing.KINDS and data.housing.homes.size() >= Housing.MAX_HOMES) or (order == "garden" and int(data.garden) == 1) or (order in Housing.ANIMAL_SITES and data.husbandry.pens.size() >= Husbandry.MAX_PENS):
		return "Dieser Ausbau ist bereits abgeschlossen."
	if order != "tool" and int(data.tools) == 0:
		return "Stelle zuerst ein Steinwerkzeug her."
	if not data.project.is_empty() and data.project.kind != order:
		return "Schließe zuerst die laufende Arbeit ab."
	if data.project.is_empty():
		var costs: Dictionary = Model.order_costs(data)
		if order == "tool" and costs.tool.is_empty(): return "Nicht unterstützter Werkzeugvertrag."
		for resource: String in costs[order]:
			if int(data.stock[resource]) < int(costs[order][resource]):
				return "Es fehlen eingelagerte Materialien: %d %s." % [costs[order][resource], Economy.TITLES[resource]]
	return ""

func _commit_order(order: String, destination: Vector3 = Vector3.ZERO, movement_limit: float = 18.0, workplace_id: String = "") -> bool:
	var before: Dictionary = village().duplicate(true)
	var prepared := _prepare_order(order, destination, movement_limit, workplace_id, before)
	# Smelting already owns an economy transaction.
	if not prepared or order == Industry.ORDER: return prepared
	_transaction = true
	var started := Time.get_ticks_usec()
	return _finish_commit(_saves.save_now(), before, started)

func _prepare_order(order: String, destination: Vector3, movement_limit: float, workplace_id: String, before: Dictionary) -> bool:
	var started: int = Time.get_ticks_usec()
	if order == LocalPath.KIND:
		status = preload("res://core/localization/ui_text.gd").text("PATH_USE_CONTROLS")
		return false
	if order == "field_plow":
		status = preload("res://core/localization/ui_text.gd").text("PLOW_NEEDS_IMPLEMENT")
		return false
	for id: String in selected:
		if Model.Ride.owns(village(), id):
			status = preload("res://core/localization/ui_text.gd").text("RIDE_BUSY")
			return false
		if LocalPath.bound(village(), id):
			status = preload("res://core/localization/ui_text.gd").text("PATH_USE_CONTROLS")
			return false
		if is_instance_valid(field_plow) and field_plow.owns_handler(id):
			status = preload("res://core/localization/ui_text.gd").text("PLOW_BUSY")
			return false
		if SiteTransport.bound(body(), id) or Model.Equipment.bound(village(), id):
			status = preload("res://core/localization/ui_text.gd").text("EQUIPMENT_BUSY" if Model.Equipment.bound(village(), id) else "SITE_FREIGHT_BUSY")
			return false
	if not navigation.is_ready() and order in ["move", "flint"] + Economy.BUILDINGS + Housing.BUILDS:
		status = "Die Dorfwege werden geprüft. Bitte einen Moment warten."
		return false
	if not is_active() or selected.is_empty() or order not in Model.ORDERS + Economy.ORDERS + ["resume", "profession"]:
		return false
	var data: Dictionary = village()
	var smelting_worker: String = Industry.assigned_worker(data)
	if order != Industry.ORDER and not smelting_worker.is_empty() and smelting_worker in selected:
		status = preload("res://core/localization/ui_text.gd").text("M8_BATCH_BOUND")
		return false
	if order == "ore" and not _can_mine(data): return false
	if order in ["resume", "profession"]:
		for identity: String in selected:
			var person: Dictionary = member_record(identity)
			if person.is_empty(): return false
			var next_job: String = person.paused_order if order == "resume" and person.paused_order != "" else Economy.JOB_ORDER[person.profession]
			if next_job == "ore" and not _can_mine(data): return false
	if order in ["mine", "smelter", "smelt", "wind_generator"]:
		var industry_problem: String = _industry_problem(order, data)
		if not industry_problem.is_empty():
			status = industry_problem
			return false
	if order == Industry.ORDER:
		if selected.size() != 1:
			status = "Wähle genau einen Bewohner für die Schmelzhütte."
			return false
		var smelting_problem: String = Industry.start(data, str(selected[0]))
		if not smelting_problem.is_empty():
			status = smelting_problem
			return false
		return _save_economy(before)
	var cultivate: bool = order == "cultivate" or (order == "resume" and selected.any(func(identity: String) -> bool: return member_record(identity).get("paused_order", "") == "cultivate"))
	if cultivate:
		var problem: String = _cultivation_problem(order)
		if not problem.is_empty():
			status = preload("res://core/localization/ui_text.gd").text(problem)
			return false
		Model.Field.install(data)
	if order == "move":
		destination = navigation.snap(destination)
		if not destination.is_finite() or destination.distance_to(anchor()) > clampf(movement_limit, 0.0, 20.0):
			status = "Befehle bleiben zunächst in der sicheren Umgebung des Dorfes."
			return false
		for identity: String in selected:
			if navigation.route(actors[identity].global_position, destination).is_empty():
				status = "Mindestens ein ausgewählter Bewohner erreicht diesen Ort nicht."
				return false
	var costs: Dictionary = Model.order_costs(data)
	var flint_orders: Dictionary = {}
	if order == "flint":
		var amount := int(Housing.TOOL_COSTS.flint) if int(data.tools) == 0 else int(data.stock.get("flint", 0)) + selected.size()
		var plan := Economy.Areas.plan_flint(data, selected, amount, resource_areas.reachable)
		flint_orders = plan.orders
		flint_carriers.assign(flint_orders.keys())
		if flint_orders.is_empty():
			status = preload("res://core/localization/ui_text.gd").text("CAMP_FLINT_PENDING" if plan.covered else "CAMP_FLINT_UNAVAILABLE")
			return false
	if order in costs:
		var problem: String = _construction_problem(order, data)
		if not problem.is_empty():
			status = problem
			return false
		if data["project"].is_empty():
			if order in Economy.BUILDINGS + Housing.BUILDS:
				var checked: Dictionary = placement_check(order, destination)
				if not checked.ok:
					status = checked.reason
					return false
				destination = checked.position
			for kind: String in costs[order]:
				data["stock"][kind] -= costs[order][kind]
			data["project"] = {"kind": order, "progress": 0.0}
			if order == "tool" and costs.tool.has("flint"):
				data["project"] = Housing.tool_project(data)
			elif order in Housing.BUILDS:
				var index: int = data["husbandry"]["pens"].size() if order in Housing.ANIMAL_SITES else data["housing"]["homes"].size()
				data["project"].merge(Housing.site(data, order, Space.encode(self, destination), index))
				data["project"]["materials"] = costs[order].duplicate()
				data["project"]["delivered_materials"] = {}
				for kind: String in costs[order]:
					data["project"]["delivered_materials"][kind] = 0
			elif order in Economy.BUILDINGS:
				data["project"] = Economy.station_project(data, order, Space.encode(self, destination))
			data["project"]["attempt_id"] = Model.Ids.create("construction")
	for identity: String in selected:
		if order == "flint" and not flint_orders.has(identity): continue
		var member: Dictionary = member_record(identity)
		var next: String = order
		if order == "wait":
			if member["order"] != "wait":
				member["paused_order"] = member["order"]
		elif order == "resume" and member["paused_order"] != "":
			next = member["paused_order"]
			member["paused_order"] = ""
		elif order in ["resume", "profession"]:
			_leave_gathering(data, member)
			next = Economy.JOB_ORDER[member["profession"]]
			member["paused_order"] = ""
		else:
			member["paused_order"] = ""
			member["work"] = 0.0
			member["task"] = ""
			if member.get("resource_area_id", "") != "": Economy.Areas.release(data, member)
			member.erase("resource_source_id")
			member.erase("workplace_id")
			if not workplace_id.is_empty(): member["workplace_id"] = workplace_id
			if order == "flint":
				if flint_orders[identity] == "":
					next = "move"
					member.destination = data.anchor.duplicate()
				else:
					member.resource_source_id = flint_orders[identity]
		member["order"] = next
		member["blocked"] = false
		# Changing tasks never discards a carried unit of material.
		member["stage"] = "return" if member["cargo"] != "" else "outbound"
		if order == "move":
			member["destination"] = Space.encode(self, _workplace(destination, selected.find(identity)) if selected.size() > 1 else destination)
	last_order_metrics["prepare_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	MedievalTechnology.StorageLedger.observe(village(), before.stock)
	return true

func _finish_commit(success: bool, before: Dictionary, started: int) -> bool:
	last_order_metrics["save_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	last_order_metrics["committed"] = success
	if not success:
		replace_village(before)
	_transaction = false
	_routes.clear()
	_goals.clear()
	status = "Auftrag gespeichert." if success else "Speichern fehlgeschlagen. Der bisherige Auftrag bleibt erhalten."
	started = Time.get_ticks_usec()
	if success:
		placement = ""
		_visuals.rebuild(village())
		if Housing.obstacles(before) != Housing.obstacles(village()):
			navigation.begin(home, anchor(), village(), navigation_extent())
	last_order_metrics["visuals_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	# The public command emits its receipt and refreshes once in _resolve_order.
	return success

func _physics_process(delta: float) -> void:
	if navigation.pending:
		if navigation.advance():
			_routes.clear()
			_goals.clear()
			_route_retry = 2.0
		if not navigation.is_ready(): return
	if not is_active():
		return
	var simulation_delta: float = _state.simulation_delta(delta)
	if simulation_delta <= 0:
		return
	var owner: Dictionary = village_body().get("village_simulation", {})
	if not owner.is_empty():
		if owner.owner != "near": return
		owner.cursor = _state.campaign.data.elapsed_seconds
	_smelting_now = false
	var grew: bool = Model.grow(village(), simulation_delta)
	var renewed: bool = Economy.tick(village(), simulation_delta)
	if grew or renewed:
		_changed()
	_route_retry -= delta
	if _route_retry <= 0:
		_route_retry = 2.0
		var blocked: bool = not navigation.is_ready() or neighbors.has_blocked()
		for member: Dictionary in village()["members"]:
			blocked = blocked or bool(member["blocked"])
		if blocked and not navigation.pending:
			# A single stalled patrol must not suspend everybody's work while
			# the same topology is checked again. Hard building changes still
			# discard old routes through begin()'s default mode.
			navigation.begin(home, anchor(), village(), navigation_extent(), true)
	if not navigation.is_ready(): return
	for member: Dictionary in village()["members"]:
		if not navigation.is_ready(): break
		var actor: CharacterBody3D = actors[member["id"]]
		var weather: Node = get_tree().get_first_node_in_group(&"campaign_weather")
		var weather_order: String = "tool" if Model.Equipment.bound(village(), str(member.id)) or Model.Field.PlowBinding.active(village(), str(member.id)) else str(member.order)
		var stopping_ride: bool = member.order == Model.Ride.KIND and Model.Ride.trip(village()).get("stop",false)
		if not stopping_ride and weather != null and weather.has_method("suspends_resident_work") and weather.suspends_resident_work(actor, weather_order):
			# Reversible hold: do not dispatch, prepare, deliver or rewrite the order.
			actor.velocity = Vector3.ZERO
			continue
		if SiteTransport.bound(body(), member.id):
			site_transport.tick(member, actor, delta, simulation_delta)
			continue
		Work.prepare(village(), member, simulation_delta)
		if member.order == Model.Ride.KIND:
			riding.tick(member, actor, delta, simulation_delta)
			continue
		if field_plow.owns_handler(str(member.id)):
			field_plow.tick(member, actor, delta, simulation_delta)
			continue
		resource_areas.dispatch(member)
		var order: String = _effective_order(member)
		var path_worker: bool = LocalPath.bound(village(), str(member.id))
		var target: Vector3 = actor.global_position
		var construction: bool = false
		if member["construction_id"] != "" and order != "wait":
			target = anchor() if Model.Construction.state(village().project) == "recovering" else Space.resolve(self, village()["project"]["entrance"])
			construction = Model.Construction.state(village().project) != "recovering"
		elif member["care_pen_id"] != "" and order != "wait":
			target = husbandry.cargo_target(member)
			construction = target.distance_to(anchor()) > 0.1
		elif member["cargo"] != "" and order != "wait":
			target = anchor()
		elif member["stage"] in ["meal", "drink"]:
			target = anchor()
		elif order == Industry.ORDER:
			target = Space.resolve(self, Industry.target(village()))
		elif Economy.Resources.uses_batches(order):
			var batch: Dictionary = Economy.pickup(village(), order)
			target = Space.resolve(self, batch.position) if not batch.is_empty() and not Economy.at_target(village(), member, order) else anchor()
		elif order in Economy.RESOURCES or order in ["supply", "provision"]:
			var kind: String = Economy.gather_kind(village(), member)
			var source: Dictionary = Economy.source(village(), member, kind)
			target = Space.resolve(self, source.position) if not source.is_empty() and not kind.is_empty() and not Economy.at_target(village(), member, kind) else anchor()
		elif Model.Construction.idle(village(), member):
			target = actor.global_position
		elif Model.Construction.state(village().project) == "recovering" and village().project.get("kind") == order:
			target = Space.resolve(self, Model.Construction.recovery_target(village(), member))
			construction = target.distance_to(anchor()) > 0.1
		elif Model.Equipment.bound(village(), str(member.id)) or order in ["feed", "drink", "tool", "build", "tend"]:
			target = anchor()
		elif Housing.material_project(village().project) and village()["project"].get("kind") == order:
			construction = not Housing.pending(village()["project"])
			target = Space.resolve(self, village()["project"]["entrance"]) if construction else anchor()
		elif order == "cultivate":
			target = Space.resolve(self, Model.Field.target(village(), member))
		elif order == "garden":
			target = Space.resolve(self, village()["deposits"]["food"]["position"])
		elif order in Economy.BUILDINGS and not village()["project"].is_empty():
			target = Space.resolve(self, village()["project"]["position"])
		elif order == "move":
			target = Space.resolve(self, member["destination"])
		var neighbor_target: Vector3 = neighbors.target(member)
		if neighbor_target.is_finite():
			target = neighbor_target
		if not path_worker and order != "cultivate" and not Model.Construction.idle(village(), member) and (order != "wait" or Model.Equipment.bound(village(), str(member.id))) and (neighbor_target.is_finite() or member["cargo"] != "" or order != "move"):
			var index: int = village()["members"].find(member)
			target = _construction_workplace(target, index) if construction else _workplace(target, index)
		# A move or a fixed work order has no formation slot. Its meal stop
		# must end at a walkable storage sample, even if the exact centre is
		# between nodes. Keep the saved destination for the trip after the break.
		if member.stage in ["meal", "drink"] and target.is_equal_approx(anchor()):
			var access: PackedVector3Array = navigation.route(target, target)
			if not access.is_empty(): target = access[-1]
		# Fixed section endpoints and actual storage trips do not use a formation.
		var arrived: bool = _walk(actor, str(member["id"]), target, delta, minf(float(member["hunger"]), float(member["hydration"])), member, -1.0, 0.40 if path_worker else -1.0, false, neighbor_target.is_finite())
		member["position"] = Space.encode(self, actor.global_position)
		if arrived:
			_work(member, simulation_delta)
		if actor == player:
			# The resident owns both needs, including this tick's meal/drink.
			# Keep the exported traveler consistent with that authoritative state.
			player.current_hunger = player.maximum_hunger * float(member["hunger"]) / 100.0
			player.current_thirst = player.maximum_thirst * float(member["hydration"]) / 100.0
	_update_selection()
	_shelters.clear_entrances(actors)
	_shelters.hearth_step(simulation_delta)
	if is_instance_valid(_visuals): _visuals.industry_step(simulation_delta, _smelting_now)
	husbandry.tick(simulation_delta)
	_grow_residents(simulation_delta)
	neighbors.tick(delta, simulation_delta)
	get_node("/root/ProgressionService").record_tribal_tick(simulation_delta, self)

func _construction_workplace(entrance: Vector3, index: int) -> Vector3:
	var target: Vector3 = navigation.snap(Space.offset(self, entrance, Vector3(index % 3 - 1, 0, index / 3)))
	return target if target.distance_to(entrance) < 2.5 and not navigation.route(entrance, target).is_empty() else entrance

func _workplace(center: Vector3, index: int) -> Vector3:
	# Give residents separate work positions, keeping them visible/selectable.
	var offsets: Array[Vector3] = [Vector3(-1.5, 0, 1), Vector3(1.5, 0, 1), Vector3(0, 0, -1.6), Vector3(-1.5, 0, -1), Vector3(1.5, 0, -1), Vector3(0, 0, 2)]
	var target: Vector3 = navigation.snap(Space.offset(self, center, offsets[index % offsets.size()]))
	if target.is_finite() and target.distance_to(center) < 2.8 and not navigation.route(center, target).is_empty():
		return target
	return center

func _walk(actor: CharacterBody3D, identity: String, target: Vector3, delta: float, hunger: float, record: Dictionary = {}, speed_limit: float = -1.0, exact_arrival: float = -1.0, direct_cut: bool = false, courier: bool = false) -> bool:
	if record.is_empty():
		record = member_record(identity)
	if not home.has_ground(actor.global_position):
		record["blocked"] = true
		status = "Ein Bewohner wartet auf geladenen Boden."
		return false
	Space.orient(actor)
	var offset: Vector3 = (target - actor.global_position).slide(actor.up_direction)
	var field_work: bool = record.get("order") == "cultivate" and record.get("stage") == "outbound" and record.get("cargo") == ""
	var path_work: bool = LocalPath.bound(village(), identity)
	var arrival_radius: float = exact_arrival if exact_arrival > 0.0 else Model.Field.ARRIVAL * 0.9 if field_work else MOVEMENT_ARRIVAL_RADIUS
	var arrived: bool = offset.length() < arrival_radius
	var direction := Vector3.ZERO
	var lookahead: float = 1.2
	var try_alternate: bool = courier and (not record.get("blocked", false) or not _goals.has(identity))
	if not arrived:
		if direct_cut:
			# An entered plow furrow is already a physical straight target. Do
			# not turn through a nearby AStar sample inside its narrow footprint.
			direction = offset.normalized()
			lookahead = minf(1.2, offset.length())
		else:
			if not _goals.has(identity) or _goals[identity].distance_to(target) > 0.2:
				_routes[identity] = navigation.route(actor.global_position, target)
				if (field_work or path_work or speed_limit > 0.0) and not _routes[identity].is_empty():
					# The existing sampled graph ends at its nearest node. Only the
					# fixed garden cells/paid path sections get a checked final segment; safe_step
					# and move_and_slide still check every movement and collision.
					if _routes[identity][-1].distance_to(target) <= 1.8:
						_routes[identity].append(target)
					else: _routes[identity] = PackedVector3Array()
				_goals[identity] = target
			var route: PackedVector3Array = _routes.get(identity, PackedVector3Array())
			while not route.is_empty():
				var next_offset: Vector3 = route[0] - actor.global_position
				next_offset = next_offset.slide(actor.up_direction)
				if next_offset.length() > (arrival_radius * 0.75 if field_work or path_work or speed_limit > 0.0 else 0.25):
					direction = next_offset.normalized()
					# Stop the probe at the next waypoint; looking past a turn can
					# incorrectly test a tree or water outside the planned path.
					lookahead = minf(1.2, next_offset.length())
					break
				route.remove_at(0)
			_routes[identity] = route
		if direction != Vector3.ZERO and not home.safe_step(actor, direction, lookahead):
			# An assigned courier may be wider than the static graph probe.
			# Try once per obstruction or fresh route, never a search every tick.
			var alternate := PackedVector3Array()
			if try_alternate:
				alternate = navigation.courier_detour(actor, target, _routes.get(identity, PackedVector3Array()))
			if alternate.is_empty():
				direction = Vector3.ZERO
				status = "Weg blockiert · der Auftrag bleibt erhalten; neue Wege werden geprüft."
			else:
				_routes[identity] = alternate
				var stride := (alternate[0] - actor.global_position).slide(actor.up_direction)
				lookahead = stride.length()
				direction = stride.normalized()
		elif direction != Vector3.ZERO and status.begins_with("Weg blockiert"):
			status = "Die Bewohner setzen ihre Aufträge fort."
	record["blocked"] = not arrived and direction == Vector3.ZERO
	var speed: float = 3.8 * _state.simulation_delta(1.0) * (0.6 if hunger < 20.0 else 1.0)
	if is_instance_valid(local_path):
		var displacement_speed_cap: float = lookahead / maxf(delta, 0.000001) if field_work or path_work or speed_limit > 0.0 or direct_cut or courier else INF
		speed *= local_path.walking_factor(actor, direction, delta, speed, speed_limit, displacement_speed_cap, direct_cut)
	if speed_limit > 0.0: speed = minf(speed, speed_limit * _state.simulation_delta(1.0))
	if field_work or path_work or speed_limit > 0.0 or direct_cut or courier: speed = minf(speed, lookahead / maxf(delta, 0.000001))
	actor.velocity = direction * speed + actor.up_direction * (-0.5 if actor.is_on_floor() else maxf(-12.0, actor.velocity.dot(actor.up_direction) - 20.0 * delta))
	if actor.is_on_floor(): Space.step(actor, direction * speed * delta, 0.55, 0.15)
	var before_motion: Vector3 = actor.global_position
	actor.move_and_slide()
	var moved: Vector3 = actor.global_position - before_motion
	moved = moved.slide(actor.up_direction)
	if not arrived and direction != Vector3.ZERO and moved.length() < speed * delta * 0.1:
		_stalls[identity] = float(_stalls.get(identity, 0.0)) + delta
		if float(_stalls[identity]) >= 0.75:
			record["blocked"] = true
	else:
		_stalls[identity] = 0.0
	if actor.is_on_floor():
		actor.apply_floor_snap()
	if direction != Vector3.ZERO:
		var visual: Node3D = actor.get_node_or_null("CreatureRuntimeVisual")
		if visual != null:
			visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-(actor.global_basis.inverse() * direction).x, -(actor.global_basis.inverse() * direction).z), minf(delta * 7.0, 1.0))
	return arrived

func _effective_order(member: Dictionary) -> String:
	return str(village()["project"].get("kind", "build")) if member["order"] == "build" else str(member["order"])

func _work(member: Dictionary, delta: float) -> void:
	if member["order"] == "wait" and not Model.Equipment.bound(village(), str(member.id)): return
	var before: Dictionary = Work.snapshot(village(), member)
	var before_work: float = float(member["work"])
	var before_craft: float = float(Model.Equipment.job(village()).get("progress", 0.0))
	var before_field: float = Model.Field.total_work(village())
	var before_progress: float = float(village()["project"].get("progress", 0.0))
	var work_kind: String = Work.effective_order(village(), member)
	if not neighbors.work(member):
		_perform_work(member, delta)
	if MedievalTechnology.StorageLedger.active(village()):
		MedievalTechnology.StorageLedger.observe(village(), before.stock)
	if float(member["work"]) > before_work or float(village()["project"].get("progress", 0.0)) > before_progress or float(Model.Equipment.job(village()).get("progress", 0.0)) > before_craft or Model.Field.total_work(village()) > before_field:
		if is_instance_valid(_visuals) and actors.has(str(member["id"])):
			_visuals.show_work(actors[member["id"]], "tool" if Model.Equipment.bound(village(), str(member.id)) else work_kind)
	get_node("/root/ProgressionService").record_tribal_work(before, str(member["id"]), self)

func _perform_work(member: Dictionary, delta: float) -> void:
	var effects: Array = []
	Work.step(village(), member, delta, _work_rate(member), effects, {"owner": "near", "focus": Modern.Focus.read(_state.campaign.data, _state.current_phase) if int(_state.current_phase) == 3 else ""})
	_apply_work_effects(member, effects)

func _apply_work_effects(member: Dictionary, effects: Array) -> void:
	var changed: bool = false
	for effect: Dictionary in effects:
		if effect.kind == "construction_recovered":
			_visuals.rebuild(village())
			if effect.data.kind in Housing.BUILDS:
				navigation.begin(home, anchor(), village(), navigation_extent())
			_routes.clear()
			_goals.clear()
			status = preload("res://core/localization/ui_text.gd").text("CONSTRUCTION_RECOVERED")
		elif effect.kind == "path_completed":
			status = preload("res://core/localization/ui_text.gd").text("PATH_SECTION_FINISHED")
		elif effect.kind == "care_delivery": husbandry.deliver(member)
		elif effect.kind == "care_pickup": husbandry.pickup(member)
		elif effect.kind == "changed":
			changed = true
			if effect.get("smelting_seconds", 0.0) > 0.0: _smelting_now = true
		else:
			if effect.kind == "construction":
				_shelters.sync(village(), actors)
				if effect.data.kind in Housing.BUILDS:
					navigation.begin(home, anchor(), village(), navigation_extent())
				_routes.clear()
				_goals.clear()
				status = "Ausbau fertig · Bewohner mit Beruf setzen ihre Zuständigkeit fort."
			if effect.kind in ["meal", "drink"]:
				var resident: Node = actors.get(effect.data.member_id)
				if is_instance_valid(resident):
					var animator := resident.get_node_or_null("AdaptiveLocomotionAnimator")
					var role: String = "" if resident == player else resident.personality
					if animator != null: animator.show_meal(effect.kind, role, null, effect.data.get("resource", "water"))
			community_event.emit(StringName(effect.kind), effect.data)
	if changed: _changed()

func _food_reserve_ready() -> bool:
	return int(village()["stock"]["food"]) + Model.cargo_count(village(), "food") >= Economy.target(village(), "food")

func _eat(member: Dictionary) -> bool:
	var effects: Array = []
	var changed: bool = Work.eat(village(), member, effects)
	_apply_work_effects(member, effects)
	return changed

func _drink(member: Dictionary) -> bool:
	var effects: Array = []
	var changed: bool = Work.drink(village(), member, effects)
	_apply_work_effects(member, effects)
	return changed

func _leave_gathering(data: Dictionary, member: Dictionary) -> void:
	# A direct source (e.g. flint) has no area. Release the next pickup,
	# never the origin of cargo already being carried back to storage.
	if member.get("resource_area_id", "") != "" or member.get("resource_source_id", "") != "":
		Economy.Areas.release(data, member)

func assign_profession(profession: String) -> bool:
	if not is_active() or selected.is_empty() or profession not in Economy.JOBS:
		return false
	# Preflight the whole group. Its smelter worker may already have paid
	# for a batch, even when waiting after an interruption.
	if Industry.assigned_worker(village()) in selected:
		status = preload("res://core/localization/ui_text.gd").text("M8_BATCH_BOUND")
		return false
	if profession == "miner" and not _can_mine(village()): return false
	for id: String in selected:
		if member_record(id).is_empty(): return false
		if is_instance_valid(field_plow) and field_plow.owns_handler(id):
			status = preload("res://core/localization/ui_text.gd").text("PLOW_BUSY")
			return false
		if Model.Ride.owns(village(), id):
			status = preload("res://core/localization/ui_text.gd").text("RIDE_BUSY")
			return false
		if LocalPath.bound(village(), id):
			status = preload("res://core/localization/ui_text.gd").text("PATH_USE_CONTROLS")
			return false
		if SiteTransport.bound(body(), id) or Model.Equipment.bound(village(), id): return false
	var before: Dictionary = village().duplicate(true)
	for identity: String in selected:
		var member: Dictionary = member_record(identity)
		_leave_gathering(village(), member)
		member["profession"] = profession
		member["order"] = Economy.JOB_ORDER[profession]
		member["paused_order"] = ""
		member["work"] = 0.0
		member["task"] = ""
		member.erase("workplace_id")
		member["stage"] = "return" if member["cargo"] != "" else "outbound"
	var success: bool = _save_economy(before)
	if success and not placement.is_empty():
		placement = ""
		panel.refresh()
	if success and profession != "none": guidance_action.emit("tribe_profession", 1.0)
	return success

func receive_milk(batch: Dictionary) -> bool:
	if not is_active(): return false
	var adapted: Dictionary = Economy.Batch.canonical(village(), batch)
	return receive_resource_batch(adapted) if not adapted.is_empty() and adapted.resource_id == "milk" else false

func medieval_housing_status() -> Dictionary:
	return MedievalTechnology.status(village(), int(_state.current_phase)) if has_loaded_village() else {"implemented": true, "unlocked": false, "available": false, "cost": MedievalTechnology.Costs.HUT}

func acquire_medieval_housing() -> bool:
	if not is_active(): return false
	var before: Dictionary = village().duplicate(true)
	var result: Dictionary = MedievalTechnology.acquire(village(), int(_state.current_phase))
	if not result.ok:
		status = {"wrong_phase": "Wohnbau wird ab der Antike entwickelt.", "already_unlocked": "Wohnbau ist bereits entwickelt.", "insufficient_materials": "Für Wohnbau fehlen 6 Holz und 3 Stein."}.get(str(result.code), "Der Technikstand ist ungültig.")
		panel.refresh()
		return false
	var saved := _save_economy(before)
	if saved and is_instance_valid(_shelters): _shelters.sync(village(), actors)
	return saved

func medieval_storage_supply_ready() -> bool:
	var progression: Node = get_node_or_null("/root/ProgressionService")
	return progression != null and progression.has_tribal_milestone("sustained_supply", str(village().get("id", "")))

func medieval_storage_status() -> Dictionary:
	return MedievalTechnology.storage_status(village(), int(_state.current_phase), medieval_storage_supply_ready()) if has_loaded_village() else {"implemented": true, "unlocked": false, "available": false, "housing": false, "supply": false, "ledger": {"deliveries": 0, "withdrawals": 0}}

func acquire_medieval_storage() -> bool:
	if not is_active(): return false
	var before: Dictionary = village().duplicate(true)
	var result: Dictionary = MedievalTechnology.acquire_storage(village(), int(_state.current_phase), medieval_storage_supply_ready())
	if not result.ok:
		status = {"wrong_phase": "Das Lagerbuch wird erst im Mittelalter entwickelt.", "already_unlocked": "Das Lagerbuch ist bereits aktiv.", "housing_required": "Entwickle zuerst den Wohnbau.", "supply_required": "Die dauerhafte Versorgung dieser Siedlung ist noch nicht belegt."}.get(str(result.code), "Der Technikstand ist ungültig.")
		panel.refresh()
		return false
	return _save_economy(before)

func receive_resource_batch(batch: Dictionary) -> bool:
	if not is_active():
		return false
	var before: Dictionary = village().duplicate(true)
	var problem: String = Economy.receive_batch(village(), batch)
	# A durable receipt remains acknowledged even if its old pickup route is
	# now blocked or the milk has already been consumed.
	if problem.is_empty() and village() == before:
		return true
	if problem.is_empty() and navigation.route(anchor(), Space.resolve(self, batch["position"])).is_empty():
		problem = "Die Abholstelle ist nicht erreichbar."
	if not problem.is_empty():
		replace_village(before)
		status = problem
		return false
	return _save_economy(before)

func resident_equipment_command(request: Dictionary) -> Dictionary:
	return preload("res://world/tribe/resident_equipment_runtime.gd").command(self, request)

func _save_economy(before: Dictionary) -> bool:
	return _commit_economy(before, "Auftrag gespeichert.")

func _commit_economy(before: Dictionary, success_status: String) -> bool:
	MedievalTechnology.StorageLedger.observe(village(), before.get("stock", {}))
	_transaction = true
	var success: bool = _saves.save_now()
	if not success:
		replace_village(before)
	_transaction = false
	_routes.clear()
	_goals.clear()
	status = success_status if success else ECONOMY_SAVE_FAILURE
	if success:
		_visuals.rebuild(village())
	panel.refresh()
	return success

func _work_rate(member: Dictionary) -> float:
	var progression: Node = get_node("/root/ProgressionService")
	var legacy: Dictionary = progression.get_behavior_effect("group_cooperation", 1)
	return float(legacy["value"]) * (0.5 if minf(float(member["hunger"]), float(member["hydration"])) < 20.0 else 1.0)

func finish_navigation_for_departure() -> bool:
	if not _active or _transaction or _body_id != _state.active_body_id: return false
	var stamp: int = navigation.generation
	var id: String = _state.active_body_id
	var rebuilding: bool = navigation.pending
	var deadline: int = Time.get_ticks_msec() + 45000
	# SessionFlow pauses the tree but keeps source collision registered until
	# this preflight ends. PROCESS_MODE_DISABLED would remove those shapes.
	while navigation.pending:
		if Time.get_ticks_msec() >= deadline: return false
		navigation.advance()
		if id != _state.active_body_id or stamp != navigation.generation: return false
		if navigation.pending: await get_tree().physics_frame
	if not navigation.is_ready(): return false
	if rebuilding:
		_routes.clear()
		_goals.clear()
		_route_retry = 2.0
	return true

func prepare_far_simulation() -> Dictionary:
	# A frozen source is deliberately not is_active(): SessionFlow owns the
	# handoff while loading, with physics stopped and this exact host retained.
	if not _active or _transaction or navigation.pending or not navigation.is_ready() or _body_id != _state.active_body_id: return {}
	var stamp: int = navigation.generation
	var id: String = _state.active_body_id
	var Simulation = preload("res://world/tribe/village_simulation.gd")
	var data: Dictionary = village()
	var places: Array = [data.anchor]
	for deposit: Dictionary in data.deposits.values(): places.append(deposit.position)
	if data.has(Model.Field.FIELD):
		for index in range(Model.Field.CELLS): places.append(Model.Field.cell_position(data, index))
	for site: Dictionary in data.economy.stations.values(): places.append(site.position)
	for member: Dictionary in data.members:
		places.append(member.position)
		places.append(member.destination)
	for batch: Dictionary in data.economy.incoming: places.append(batch.position)
	for pen: Dictionary in data.husbandry.pens: places.append(pen.entrance)
	for record: Dictionary in data.husbandry.records.values(): places.append(record.pickup)
	if village_body().has("tribal_neighbor"):
		places.append(village_body().tribal_neighbor.anchor)
		for resident: Dictionary in village_body().tribal_neighbor.members:
			places.append(resident.position)
			places.append(resident.workplace)
	if not data.project.is_empty(): places.append(data.project.get("entrance", data.project.get("position", data.anchor)))
	# Keep existing endpoints and the existing route budget. Optional local
	# alternatives which do not fit remain unavailable to far dispatch.
	var existing_places: Dictionary = {}
	for place: Variant in places: existing_places[Simulation.key(place)] = true
	for source: Dictionary in Economy.LocalSources.entries(data).values():
		if int(source.remaining) == 0: continue
		var source_key: String = Simulation.key(source.position)
		if existing_places.has(source_key): continue
		if existing_places.size() >= Simulation.MAX_ROADS: break
		existing_places[source_key] = true
		places.append(source.position)
	var roads: Dictionary = {}
	var visited: Dictionary = {}
	for place: Variant in places:
		var key: String = Simulation.key(place)
		if visited.has(key): continue
		visited[key] = true
		if visited.size() > Simulation.MAX_ROADS: return {}
		var route: PackedVector3Array = navigation.route(anchor(), Space.resolve(self, place))
		if not route.is_empty() and route.size() + 2 <= Simulation.MAX_POINTS:
			var path: Array = [data.anchor.duplicate(true)]
			for point: Vector3 in route: path.append(Space.encode(self, point))
			path.append(place.duplicate(true))
			roads[key] = path
		if visited.size() % 2 == 0:
			await get_tree().physics_frame
			if id != _state.active_body_id or stamp != navigation.generation: return {}
	var attending: Array = []
	for pen: Dictionary in data.husbandry.pens:
		if husbandry.attendance(pen).error.is_empty(): attending.append(pen.animal_id)
	return Simulation.create(id, float(_state.campaign.data.elapsed_seconds), roads, attending, str(_state.campaign.data.player_object_id))

func _changed() -> void:
	_saves.schedule_autosave(1.0)
	_visuals.rebuild(village())

func _update_selection() -> void:
	for identity: String in actors:
		var actor: Node3D = actors[identity]
		var ring: MeshInstance3D = actor.get_node_or_null("TribeSelection")
		if ring == null:
			ring = MeshInstance3D.new()
			ring.name = "TribeSelection"
			var mesh := TorusMesh.new()
			mesh.rings = 40
			mesh.ring_segments = 6
			mesh.inner_radius = 0.65
			mesh.outer_radius = 0.74
			ring.mesh = mesh
			var material := StandardMaterial3D.new()
			material.albedo_color = Color("81dfb2")
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ring.material_override = material
			ring.position.y = 0.1
			actor.add_child(ring)
		ring.visible = identity in selected and not (riding.following and riding.owns(identity))
		var kind: String = member_record(identity)["cargo"]
		if SiteTransport.bound(body(), identity) and SiteTransport.job(body()).status != "reserved": kind = SiteTransport.job(body()).resource_id
		var cargo: MultiMeshInstance3D = actor.get_node_or_null("TribeCargo")
		if kind.is_empty():
			if cargo != null and cargo.visible: cargo.hide()
			continue
		if not _carried_loads.has(kind):
			var tint := Color(Economy.Resources.definition(kind).get("color", "ffffff"))
			_carried_loads[kind] = Dressing.new().carrier_load(kind, tint)
		if cargo == null:
			cargo = Dressing.instance(actor, "TribeCargo", _carried_loads[kind], false)
			cargo.position = Vector3(0, 1.43, 0.15)
		elif cargo.multimesh != _carried_loads[kind]:
			cargo.multimesh = _carried_loads[kind]
		if not cargo.visible: cargo.show()

func _shared_residents() -> int:
	var record := body()
	return Settlements.resident_count(record) if record.has("settlements") else 0

func growth_blocker(data: Dictionary) -> String:
	var reason := Housing.growth_blocker(data, _shared_residents())
	if not reason.is_empty(): return reason
	if _growth_retry > 0.0: return ECONOMY_SAVE_FAILURE
	if float(data.housing.clock) >= Housing.GROW_SECONDS: return GROWTH_ENTRANCE
	return ""

func _grow_residents(delta: float) -> void:
	if _shared_residents() >= Housing.MAX_RESIDENTS: return
	_growth_retry = maxf(0.0, _growth_retry - delta)
	if not Housing.tick(village(), delta) or _growth_retry > 0:
		return
	var location := Vector3.INF
	for shelter: Dictionary in village()["housing"]["homes"]:
		var entrance: Vector3 = Space.resolve(self, shelter["entrance"])
		var candidate: Vector3 = navigation.snap(entrance)
		if candidate.distance_to(entrance) > 0.45 or navigation.route(anchor(), candidate).is_empty() or not home._clear_space(candidate + Space.up(self, candidate) * 0.78):
			continue
		var occupied: bool = false
		for actor: Node3D in actors.values():
			occupied = occupied or actor.global_position.distance_to(candidate) < 1.2
		if not occupied:
			location = candidate
			break
	if not location.is_finite():
		status = GROWTH_ENTRANCE
		return
	var before: Dictionary = village().duplicate(true)
	var member: Dictionary = Housing.add_resident(village(), Space.encode(self, location), Settlements.next_resident_id(body()) if body().has("settlements") else "")
	if not _save_economy(before):
		_growth_retry = 5.0
		return
	var blueprint: Dictionary = Assembly.load_best_available()
	if blueprint.is_empty():
		blueprint = Assembly.create_default()
	var actor := Companion.new()
	get_parent().get_parent().add_child(actor)
	actor.setup(self, member, blueprint, village()["members"].size() - 1)
	actor.set_physics_process(false)
	actors[member["id"]] = actor
	status = "%s gehört jetzt zu deinem Stamm. Wähle einen Beruf oder Auftrag." % member["name"]
	community_event.emit(&"resident_added", {"member_id": member["id"], "tribe_id": village()["id"], "population": village()["members"].size()})
	panel.refresh()

func navigation_extent() -> int:
	if is_instance_valid(domestication) and domestication._ready_runtime:
		return 20
	return NeighborRuntime.Model.NAV_EXTENT if village_body().has("tribal_neighbor") else Navigation.RADIUS

func map_focus() -> Vector3:
	return _focus

func surface_origin_shifted(shift: Vector3) -> void:
	_focus += shift
	navigation.surface_origin_shifted(shift)
	if is_instance_valid(riding): riding.invalidate_route()
	for id in _goals: _goals[id] += shift
	for id in _routes:
		var route: PackedVector3Array = _routes[id]
		for i in range(route.size()): route[i] += shift
		_routes[id] = route
	if is_instance_valid(camera): camera.global_position += shift
	if is_instance_valid(domestication): domestication.surface_origin_shifted(shift)
	if is_instance_valid(local_path): local_path.surface_origin_shifted(shift)
