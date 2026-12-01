extends RefCounted
## Reads normal play in the selected campaign. Movement, discoveries, purchases,
## village commands and inventory continue to belong to their original owners.
const Route = preload("res://core/creature_expedition_route.gd")
const Progress = preload("res://core/onboarding_progress.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Keys = preload("res://core/input_preferences.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Atlas = preload("res://ui/world_map/atlas_presentation.gd")
const Registry = preload("res://core/campaign/body_registry.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Journal = preload("res://ui/discovery/journal_presentation.gd")

var route := Route.new()
var guide: CanvasLayer
var player: Node
var tribe: Node
var scanner: Node
var progression: Node
var state: Node
var viewed_body: String = ""
var scan_complete: bool = false
var available_part: String = ""
var development_dirty: bool = true
var at_forest_edge: bool = false
var card: Dictionary = {}
var return_planet: int = -1
var delivery_notice_until: int = 0

func _init(owner: CanvasLayer) -> void:
	guide = owner
	state = guide.get_node("/root/GameState")
	progression = guide.get_node("/root/ProgressionService")

func bind(next_player: Node, next_tribe: Node) -> void:
	if next_player != player:
		if is_instance_valid(player) and player.has_signal("freshwater_drank"):
			player.disconnect("freshwater_drank", _drink)
		if is_instance_valid(scanner): scanner.scan_completed.disconnect(_scan)
		if progression.behavior_node_purchased.is_connected(_skill):
			progression.behavior_node_purchased.disconnect(_skill)
		player = next_player
		scanner = null
		if is_instance_valid(player) and player.has_signal("freshwater_drank"):
			player.connect("freshwater_drank", _drink)
			scanner = player.get_node_or_null("CreatureScanner")
			if is_instance_valid(scanner): scanner.scan_completed.connect(_scan)
			progression.behavior_node_purchased.connect(_skill)
		invalidate()
	if next_tribe != tribe:
		if is_instance_valid(tribe):
			tribe.community_event.disconnect(_work)
		tribe = next_tribe
		if is_instance_valid(tribe): tribe.community_event.connect(_work)

func invalidate() -> void:
	at_forest_edge = false
	return_planet = -1
	delivery_notice_until = 0
	viewed_body = ""
	scan_complete = false
	available_part = ""
	development_dirty = true
	card = {}

func _scan(_identity: String) -> void:
	development_dirty = true

func _skill(_identity: String) -> void:
	development_dirty = true

func _live() -> bool:
	return is_instance_valid(player) and guide._live_session() and not guide.get_tree().paused \
		and guide._saves.guidance.expedition_active() and player.has_method("location")

func _record(step: String) -> bool:
	if not guide._saves.guidance.complete_expedition_step(step): return false
	guide._saves.schedule_autosave(0.3)
	return true

func announcing_delivery() -> bool:
	return delivery_notice_until > Time.get_ticks_msec()

func _route_body() -> Dictionary:
	var body: Dictionary = state.get_current_body_record()
	if viewed_body != str(body.get("id", "")):
		viewed_body = str(body.get("id", ""))
		route.configure(body)
		development_dirty = true
	return body if not route.body_id.is_empty() and route.body_id == viewed_body else {}

func observe() -> void:
	card = {}
	at_forest_edge = false
	return_planet = -1
	if not _live(): return
	var progress = guide._saves.guidance
	if progress.expedition_done("gather"): return
	if int(state.current_phase) == 1:
		var founding: Dictionary = _founding_receipt()
		if founding.is_empty(): return
		_record("tribe")
		if not progress.expedition_guiding(): return
		if founding.body_id != state.active_body_id:
			_return_card(state.campaign.data.bodies.get(founding.body_id, {}))
		elif is_instance_valid(tribe) and tribe.is_active():
			_tribal_card(tribe.village())
		return
	if int(state.current_phase) != 0: return
	var body: Dictionary = _route_body()
	if body.is_empty():
		_return_card(Registry.by_seed(state.campaign.data, Progress.EXPEDITION_SEED, state.active_system_id))
		return
	var here: Dictionary = player.location()
	var home: Node = guide._home
	if is_instance_valid(home) and home.can_use_panel() and player.global_position.distance_to(home.home_position()) <= Route.HOME_RANGE \
			and Space.ground_ready(player, player.global_position):
		_record("nest")
		if progress.expedition_done("forest") and progress.expedition_done("water") and home.group_state().get("members", []).size() >= 2:
			_record("home")
	if not progress.expedition_done("forest") and route.distance_to(here, route.forest) <= Route.FOREST_RANGE:
		var sample: Dictionary = player.terrain.surface.sample(here)
		if not sample.water and sample.biome in ["forest", "dense_forest"] and absf(float(here.height) - float(sample.height)) <= 3.0 \
				and Space.ground_ready(player, player.global_position):
			at_forest_edge = true
			var flora: Node = player.get_parent().get("flora")
			if is_instance_valid(flora) and flora.has_woodland_at(player.global_position):
				_record("forest")
	if development_dirty and not progress.expedition_done("develop"):
		_observe_development(body)
	_present_creature(progress.expedition_step(), body, here)

func _founding_receipt() -> Dictionary:
	for receipt: Dictionary in state.campaign.data.completed_transitions.values():
		if receipt.get("from") == 0 and receipt.get("to") == 1 and receipt.get("confirmed") == true \
				and not str(receipt.get("body_id", "")).is_empty() and not str(receipt.get("tribe_id", "")).is_empty():
			return receipt
	return {}

func _return_card(body: Dictionary) -> void:
	if not guide._saves.guidance.expedition_guiding() or body.get("id") == state.active_body_id or not body.get("visit", {}).has("planet_index"): return
	return_planet = int(body.visit.planet_index)
	var step: String = guide._saves.guidance.expedition_step()
	card = {"heading": heading(), "title": Text.text("DEMO_STEP_" + step.to_upper()), "hint": hint(step), "footer": Text.text("GUIDE_FOOTER")}

func _drink(point: Vector3) -> void:
	if not _live() or int(state.current_phase) != 0 or _route_body().is_empty(): return
	if guide._saves.guidance.expedition_done("water"): return
	var place: Dictionary = Space.address(player, point)
	if route.distance_to(place, route.shore) > Route.SHORE_RANGE: return
	var source: Dictionary = player.reachable_drink_source(point)
	if source.get("kind") == "lake" and _record("water"):
		# Drinking earns its receipt between world observations. Show the next
		# objective with the action feedback, even when streaming slows frames.
		guide._observe_world()

func _observe_development(body: Dictionary) -> void:
	development_dirty = false
	scan_complete = false
	available_part = ""
	for identity: String in progression.discovered_species:
		var entry: Dictionary = progression.discovered_species[identity]
		if entry.get("body_id") != body.id or entry.get("world_seed") != body.seed \
				or not progression.has_species_scan(int(entry.get("species_seed", 0)), int(body.seed)): continue
		scan_complete = true
		var part_id: String = str(entry.get("unlocked_part", ""))
		if part_id.is_empty() or progression.unlocked_parts.get(part_id, {}).get("species_key") != identity: continue
		if Route.equipped(player.creature_design, part_id):
			_record("develop")
			return
		if available_part.is_empty(): available_part = part_id
	if scan_complete:
		for node: Dictionary in progression.get_behavior_nodes(0):
			if node.purchased:
				_record("develop")
				return

func _work(kind: StringName, details: Dictionary) -> void:
	if kind != &"delivery" or details.get("resource") != "wood" or details.get("amount") != 1: return
	if not _live() or int(state.current_phase) != 1 or not is_instance_valid(tribe) or not tribe.is_active(): return
	if _founding_receipt().get("body_id") != state.active_body_id: return
	var village: Dictionary = tribe.village()
	if details.get("tribe_id") != village.get("id") or int(village.get("delivered", 0)) <= 0 \
			or details.get("sequence") != village.delivered or int(village.stock.get("wood", 0)) <= 0: return
	var resident: Dictionary = tribe.member_record(str(details.get("member_id", "")))
	# Every founding resident starts on wait. The wood order is the persisted
	# accepted assignment, so a save/reload between pickup and delivery works.
	if resident.get("order") != "wood" or resident.get("cargo") != "" or resident.get("stage") != "outbound": return
	if Home.distance(resident.position, village.anchor) > 3.0: return
	_record("tribe")
	var was_guiding: bool = guide._saves.guidance.expedition_guiding()
	if _record("gather") and was_guiding:
		delivery_notice_until = Time.get_ticks_msec() + 5000
		tribe.panel.set_guidance(Text.text("DEMO_ROUTE_FINISHED"), heading())

func heading() -> String:
	var progress = guide._saves.guidance
	var count: int = 0
	for step: String in Progress.EXPEDITION_STEPS:
		if progress.expedition_done(step): count += 1
	return Text.format_text("GUIDE_CARD_COUNT", {"chapter": Text.text("DEMO_ROUTE_TITLE"), "done": count, "total": Progress.EXPEDITION_STEPS.size()})

func hint(step: String) -> String:
	if return_planet >= 0:
		return Text.format_text("DEMO_RETURN_PLANET", {"travel": Text.text("PT17_TRAVEL_CHOOSE"), "planet": Text.text("PT17_TRAVEL_PLANET") % (return_planet + 1)})
	match step:
		"forest": return Text.text("DEMO_FOREST_EDGE" if at_forest_edge else "DEMO_HINT_FOREST")
		"water": return Text.format_text("DEMO_HINT_WATER", {"interact": Keys.binding_label("primary_action")})
		"develop":
			if not scan_complete:
				return Text.format_text("DEMO_HINT_SCAN", {"scan": Keys.binding_label("inspection_mode")})
			if not available_part.is_empty():
				return Text.format_text("DEMO_HINT_EQUIP", {"part": Journal.part(available_part)})
			return Text.format_text("DEMO_HINT_SKILL", {"book": Keys.binding_label("open_development")})
		"tribe": return Text.text("DEMO_HINT_TRIBE")
		"gather": return Text.format_text("DEMO_HINT_GATHER", {"order": Text.text("TRIBE_ORDER_WOOD")})
		"": return Text.text("DEMO_ROUTE_FINISHED")
	return Text.text("DEMO_HINT_" + step.to_upper())

func _present_creature(step: String, body: Dictionary, here: Dictionary) -> void:
	if step.is_empty() or not guide._saves.guidance.expedition_guiding(): return
	var destination: Dictionary = route.target(step, body)
	if step == "develop" and not scan_complete:
		var scene: Node = player.get_parent()
		var nearest: Node3D
		var distance_squared: float = INF
		for animal: Node3D in scene.population.animals.values():
			if not is_instance_valid(animal) or animal.is_dead: continue
			var distance: float = player.global_position.distance_squared_to(animal.global_position)
			if distance < distance_squared:
				nearest = animal
				distance_squared = distance
		if nearest != null: destination = Space.address(player, nearest.global_position)
	var offset: Vector2 = route.offset_to(here, destination)
	var footer: String = Text.text("GUIDE_FOOTER")
	if offset.is_finite() and offset.length() >= 2.0:
		var direction: String = route.bearing_key(offset, -player.camera.global_basis.z)
		footer = Text.format_text("DEMO_ROUTE_BEARING", {"direction": Text.text(direction), "distance": Atlas.distance_text(offset.length())})
	card = {"heading": heading(), "title": Text.text("DEMO_STEP_" + step.to_upper()), "hint": hint(step), "footer": footer}

func _tribal_card(village: Dictionary) -> void:
	if not is_instance_valid(tribe.panel): return
	var step: String = guide._saves.guidance.expedition_step()
	var detail: String = hint(step)
	if step == "gather":
		for resident: Dictionary in village.members:
			if resident.order != "wood": continue
			if resident.blocked:
				detail = Text.text("TG_BLOCKED_NEXT")
			elif resident.cargo.is_empty() and int(Economy.source(village, resident, "wood").get("remaining", 0)) <= 0:
				detail = Text.text("TG_ASSIGNED_SOURCE_EMPTY_NEXT")
			else:
				detail = Text.text("DEMO_HINT_DELIVERY")
			break
	tribe.panel.set_guidance(detail, heading())
