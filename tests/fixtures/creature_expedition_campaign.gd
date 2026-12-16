extends "res://core/diagnostics/spherical_creature_probe.gd"
## Fixture placement bounds CI runtime. Discovery, studio saves, freshwater, home,
## confirmation, hauling and save/load use the same inputs and services as players.

const Parts = preload("res://creatures/editor/creature_part_library.gd")
const UiText = preload("res://core/localization/ui_text.gd")
const LandmarkView = preload("res://tests/fixtures/expedition_landmark_view.gd")
const STEPS := ["design", "nest", "forest", "water", "develop", "home", "tribe", "gather"]
# Seed 15838, face +X, measured from the spawn at u=0, v=-0.88. These fixed
# addresses are independent of the route implementation and its waypoint lookup.
const FOREST_U := 0.00015242183554
const FOREST_V := -0.88000696282423
const SHORE_U := 0.00014029575117
const WET_U := 0.00013987758201
const SHORE_V := -0.88001782492606
var guide: Node
var progression: Node
var start_address: Dictionary
var campaign_id: String
var slot: String
var earned_part: String
var started_ms: int
var reloaded_proof: Dictionary = {}

func _run() -> void:
	started_ms = Time.get_ticks_msec()
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	progression = tree.root.get_node("ProgressionService")
	guide = flow.get_node("FirstSteps")
	saves.session_managed = true
	saves.autosave_enabled = false
	tree.change_scene_to_file(flow.TITLE_SCENE)
	await tree.scene_changed
	if "--capture" in OS.get_cmdline_user_args(): print("EXPEDITION_CAPTURE_LOCALE ", TranslationServer.get_locale())
	var ordinary: String = saves.create_slot("Ordinary seed 15838", 15838, Cube.MODE)
	if _check(not ordinary.is_empty() and not saves.guidance.expedition_active(),
			"An ordinary slot with the same seed must remain independent of expedition guidance."):
		var before := FileAccess.get_file_as_string(ordinary)
		flow.enter_frontend()
		tree.current_scene._show_home()
		await _expedition()
		var receipts: Array = reloaded_proof.get("receipts", [])
		_expect(not slot.is_empty() and not campaign_id.is_empty() and reloaded_proof.get("slot") == slot
				and reloaded_proof.get("campaign") == campaign_id and receipts.size() == STEPS.size()
				and STEPS.all(func(step: String) -> bool: return step in receipts),
				"Expedition did not finish its same-slot village reload with all eight receipts: " + str(reloaded_proof))
		_expect(FileAccess.get_file_as_string(ordinary) == before, "The guided entry changed the original slot.")
		if failures.is_empty():
			_expect(saves.select_slot(ordinary) and not saves.guidance.expedition_active()
					and saves.guidance.expedition_step().is_empty(), "Ordinary slot inherited an expedition on reload.")
	if failures.is_empty():
		print("CREATURE_EXPEDITION_WORLD_PASSED ", JSON.stringify({"elapsed_ms": Time.get_ticks_msec() - started_ms,
			"mode": "fixture placement between landmarks, camera scan, real village work", "reload": reloaded_proof,
			"receipts": reloaded_proof.receipts}))
	tree.paused = false
	for failure: String in failures: push_error(failure)
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)

func _expedition() -> void:
	if not _activate(tree.current_scene.find_child("NewGame", true, false)): return
	var entry: Button = tree.current_scene.find_child("BeginCreatureExpedition", true, false)
	if not _check(entry != null, "The regular new-game form has no guided entry."): return
	tree.current_scene.find_child("AdventureName", true, false).text = "Creature expedition"
	tree.current_scene.find_child("WorldSeed", true, false).text = "23757"
	await _capture("01-new-game")
	if not _activate(entry): return
	await tree.scene_changed
	if not _activate(tree.current_scene.find_child("PlayCreature", true, false)) or not await _world_ready(): return
	if tree.current_scene.has_node("ChapterShot"): tree.current_scene.get_node("ChapterShot").finish()
	await tree.process_frame
	slot = saves.save_path
	campaign_id = state.campaign.data.id
	saves.autosave_enabled = false
	start_address = tree.current_scene.player.location().duplicate(true)
	if not _check(saves.guidance.expedition_active() and saves.guidance.expedition_step() == "design"
			and state.get_world_seed() == 15838 and state.current_phase == 0,
			"Guided entry failed to create a fresh creature expedition at its advertised seed."): return
	if not await _card_for("design"): return
	if not await _design(): return
	if not await _reached("nest"): return
	# Save the home now. Two genuine companions alone do not satisfy the return
	# objective before the forest and freshwater have been visited.
	var home: Node = tree.current_scene.get_node("Nest/HomeGroup")
	await _wait_physics_ready(func() -> bool: return home.can_use_panel() and tree.current_scene.player.is_on_floor(), 12)
	if not _missing_home_confirmation(tree.current_scene.get_node("Nest/Tribe")): return
	var home_result: Dictionary = home.establish_home()
	if not _check(home_result.ok and home.group_state().members.size() == 2, "Home setup failed: " + str(home_result)): return
	guide._process(0.6)
	_expect(not _done("home") and not _done("forest"), "Starting at a home completed the return or the forest.")
	if not await _early_handoff_help(): return
	if not await _card_for("forest"): return
	# The start is within five metres of the nest; the measured forest lies
	# 729.4 metres away. Check the displayed distance, independently of guide data.
	var distances: Array = range(724, 736)
	_expect(distances.any(func(m: int) -> bool:
		return guide._footer.text.contains(UiText.format_text("ATLAS_DISTANCE_M", {"distance": m}))),
		"The visible forest hint has no distance to the real woodland: " + guide._footer.text)
	await _capture("02b-route-at-nest")
	if not await _landmarks(): return
	if not await _develop(): return
	if not await _place(start_address) or not await _reached("home"): return
	if not await _village_and_delivery(): return
	await _resume()

func _early_handoff_help() -> bool:
	var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
	if not await _founders_ready(tribe): return false
	if not await _companion_ground_confirmation(tribe): return false
	var detail: String = tribe.panel._detail.text
	var progress = saves.guidance
	if not _check(detail.contains(tr("DEMO_STEP_FOREST")) and detail.contains(tr("DEMO_STEP_DEVELOP")) and not detail.contains(tr("DEMO_STEP_DESIGN")),
			"Early confirmation did not list just the remaining creature goals."): return false
	if not _activate(tribe.panel.cancel): return false
	flow.toggle_pause()
	if not _activate(flow.find_child("PauseFirstSteps", true, false)) or not _activate(flow.find_child("LeaveExpeditionHints", true, false)): return false
	if not _check(not progress.expedition_guiding() and state.current_phase == 0 and saves.save_path == slot and not _done("tribe"),
			"Leaving guided play switched campaign or phase."): return false
	flow.toggle_pause()
	if not _activate(flow.find_child("PauseFirstSteps", true, false)): return false
	if not _check(flow.find_child("GuideChapter_explore", true, false) != null, "Leaving the route hid the ordinary creature help."): return false
	if not _activate(flow.find_child("ResumeExpeditionHints", true, false)): return false
	return _check(progress.expedition_guiding() and progress.expedition_step() == "forest", "Resume lost the creature route position.")

func _missing_home_confirmation(tribe: Node) -> bool:
	var reasons: Array = tribe.blockers()
	if not _check(tribe.home.group_state().is_empty() and not reasons.is_empty(), "Expected an unestablished home."): return false
	var reason: String = preload("res://ui/tribe/tribe_presentation.gd").legacy_status(reasons[0])
	if not _check(tribe.panel.open_confirmation() and tribe.panel.confirm.disabled and tree.paused
			and not tribe.panel._waiting_for_founding_ground and tribe.panel._confirmation_problem == reasons[0]
			and tribe.panel._detail.is_visible_in_tree() and tribe.panel._detail.text.contains(reason),
			"Missing home did not show its founding blocker immediately."): return false
	return _activate(tribe.panel.cancel)

func _companion_ground_confirmation(tribe: Node) -> bool:
	var companion: Node3D = tribe.home.actors.values().front()
	await _wait_physics_ready(func() -> bool: return not tribe.confirmation_ground_pending() and tribe.home.has_ground(companion.global_position), 20)
	var hit: Dictionary = tribe.home._floor_hit(companion.global_position)
	var floor_body := hit.get("collider") as StaticBody3D
	if not _check(is_instance_valid(floor_body) and tree.current_scene.terrain.active.values().has(floor_body),
			"Founding fixture could not locate the companion's actual collision tile."): return false
	var shape := floor_body.shape_owner_get_owner(floor_body.shape_find_owner(hit.shape)) as CollisionShape3D
	if not _check(is_instance_valid(shape) and not shape.disabled, "The companion's ground shape is unavailable."): return false
	# Seed 15838 puts the two initial companions across a tile boundary from
	# the player and nest. Suspend their actual floor for this preflight only.
	var old_generation: int = tribe.navigation.generation
	shape.disabled = true
	var companion_missing: bool = not Space.ground_ready(self, companion.global_position) and Space.ground_ready(self, tribe.home.home_position()) \
		and Space.ground_ready(self, tribe.player.global_position) and tribe.blockers().is_empty()
	var waiting: bool = tribe.panel.open_confirmation() and tribe.panel.confirmation_open and tribe.panel.confirm.disabled \
		and tribe.panel._waiting_for_founding_ground and tree.paused and tribe.panel._detail.text == tr("TRIBE_AGE_LOADING_GROUND")
	var cancelled: bool = waiting and _activate(tribe.panel.cancel) and not tribe.panel.confirmation_open \
		and not tree.paused and state.current_phase == 0 and not _done("tribe")
	var reopened: bool = cancelled and tribe.panel.open_confirmation() and tribe.panel._waiting_for_founding_ground
	shape.disabled = false
	if not _check(companion_missing and reopened, "Missing companion floor did not offer a paused, cancellable founding check."): return false
	if not await _founding_confirmation_ready(tribe): return false
	print("EXPEDITION_FOUNDING_GROUND ", JSON.stringify({"companion_tile": str(floor_body.get_path()), "generation_before": old_generation,
		"generation_after": tribe.navigation.generation, "phase_before_click": state.current_phase}))
	return _check(tribe.navigation.generation > old_generation and tribe.navigation.is_ready()
			and state.current_phase == 0 and not _done("tribe"), "Restored ground did not recheck village paths before confirmation.")

func _founding_confirmation_ready(tribe: Node) -> bool:
	var panel: Node = tribe.panel
	if panel._waiting_for_founding_ground:
		if not _check(panel.confirmation_open and panel.confirm.disabled and tree.paused
				and panel._detail.text == tr("TRIBE_AGE_LOADING_GROUND"), "Founding terrain was not prepared in the paused dialog."): return false
		var clock: float = state.campaign.data.elapsed_seconds
		var player: CharacterBody3D = tribe.player
		var vitals := [player.current_health, player.current_hunger, player.current_thirst]
		await _wait_physics_ready(func() -> bool: return not panel._waiting_for_founding_ground, 20)
		if not _check(state.campaign.data.elapsed_seconds == clock and vitals == [player.current_health, player.current_hunger, player.current_thirst],
				"Campaign time or creature survival advanced while preparing founding terrain."): return false
	return _check(panel.confirmation_open and not panel.confirm.disabled and tree.paused and not tribe._token.is_empty(),
			"Founding preflight did not enable the normal confirmation: " + str(_handoff_state(tribe)))

func _design() -> bool:
	if not await _open_studio(): return false
	var editor: Node = flow.nest_studio
	_expect(not _done("design"), "Opening F2 counted as editing.")
	editor._creature_name_edit.text = "Expedition observer"
	if not _activate(editor.find_child("SaveCreature", true, false)): return false
	_expect(editor._last_save_ok and not _done("design"), "A name-only save earned the design milestone.")
	var old_body: Dictionary = editor.blueprint.body.duplicate(true)
	editor._apply_body_preset("grazer")
	_expect(editor.blueprint.body != old_body and not _done("design"), "An unsaved body edit earned design.")
	await _capture("02-shaped-creature")
	if not await _return_from_studio(): return false
	var worn: Dictionary = tree.current_scene.player.get_node("CreatureRuntimeVisual").blueprint
	return _check(float(worn.body.spine_length_scale) > 1.3, "Changed body failed to reach the live creature.") and await _reached("design")

func _landmarks() -> bool:
	var scene: Node3D = tree.current_scene
	var player: CharacterBody3D = scene.player
	player.current_thirst = 30
	player._try_drink_water(player.global_position)
	_expect(not _done("water") and player.current_thirst == 30, "Dry ground restored thirst or earned freshwater.")
	if not await _place(Cube.address(start_address.body_id, 0, FOREST_U, FOREST_V)): return false
	var sample: Dictionary = scene.terrain.surface.sample(player.location())
	if not _check(sample.biome in ["forest", "dense_forest"] and not sample.water,
			"Independent forest coordinates lost their dry woodland: " + str(sample)): return false
	var usual_orbit: Basis = player.camera_pivot.basis
	if not await _forest_view(scene) or not await _reached("forest"): return false
	if not await _card_for("water"): return false
	if not await _quiet_message(player): return false
	await _capture("03-forest")
	player.camera_pivot.basis = usual_orbit
	if not await _place(Cube.address(start_address.body_id, 0, SHORE_U, SHORE_V)): return false
	var wet: Dictionary = Cube.address(start_address.body_id, 0, WET_U, SHORE_V)
	var water_sample: Dictionary = scene.terrain.surface.sample(wet)
	if not _check(water_sample.water and water_sample.water_kind == "lake", "Expected freshwater west of the bank: " + str(water_sample)): return false
	wet.height = water_sample.water_level
	var point: Vector3 = scene.adapter.to_local(wet)
	var source: Dictionary = player.reachable_drink_source(point)
	if not _check(not source.is_empty(), "The placeable bank cannot reach the measured wet point."): return false
	guide._process(0.6)
	player.guidance_action.emit("drink", 1.0)
	_expect(not _done("water"), "Proximity or a generic signal counted as drinking.")
	player.current_thirst = player.maximum_thirst
	player._try_drink_water(point)
	_expect(not _done("water"), "Drinking at full thirst awarded freshwater.")
	player.current_thirst = 30
	player._try_drink_water(point)
	var message: Label = player.get_node("HUD/GameplayMessage")
	_expect(message.is_visible_in_tree() and message.text == tr("DRINK_SUCCESS") and message.text != "DRINK_SUCCESS",
			"Successful drinking did not show the current language: " + message.text)
	if not _check(player.current_thirst > 30, "Real freshwater did not replenish thirst.") or not await _reached("water"): return false
	if not await _card_for("develop") or not await _quiet_message(player): return false
	var towards_lake: Vector3 = (point - player.global_position).slide(player.up_direction).normalized()
	var water_view := point
	for distance: float in [6.0, 12.0, 18.0, 24.0]:
		var place: Dictionary = scene.adapter.offset(player.location(), towards_lake * distance)
		var lake: Dictionary = scene.terrain.surface.sample(place)
		if not lake.water or lake.water_kind != "lake": break
		place.height = lake.water_level
		water_view = scene.adapter.to_local(place)
	LandmarkView.turn_toward(player, water_view)
	await tree.physics_frame
	await tree.physics_frame
	if not _check(player.camera.is_position_in_frustum(water_view), "The current player camera cannot see the adjacent lake."): return false
	await _capture("04-freshwater")
	player.camera_pivot.basis = usual_orbit
	return true

func _quiet_message(player: CharacterBody3D) -> bool:
	var label: Label = player.get_node("HUD/GameplayMessage")
	var wait := await _wait_presentation(func() -> bool: return not label.is_visible_in_tree(), 7.0)
	return _check(not label.is_visible_in_tree(), "Stale action feedback remained over the current landmark: "
			+ str({"text": label.text, "timer": player._message_timer, "wait": wait}))

func _forest_view(scene: Node3D) -> bool:
	var began := Time.get_ticks_msec()
	var next_sample := began
	var report: Dictionary = {}
	var limit := 90000 if DisplayServer.get_name() == "headless" else 150000
	var first_frame := Engine.get_physics_frames()
	while Time.get_ticks_msec() - began < limit and Engine.get_physics_frames() - first_frame < 90 * Engine.physics_ticks_per_second:
		await tree.process_frame
		if Time.get_ticks_msec() < next_sample: continue
		next_sample = Time.get_ticks_msec() + 700
		report = LandmarkView.trees(scene)
		var found: Array = report.trees
		report.erase("trees")
		if report.within_24m < 2 or found.size() < 3: continue
		LandmarkView.look_into_woodland(scene.player, found)
		await tree.physics_frame
		await tree.physics_frame
		var seen := LandmarkView.visible_trees(scene.player, found)
		report["visible_crowns"] = seen
		if seen.size() >= 3:
			print("EXPEDITION_WOODLAND ", JSON.stringify(report))
			return true
	print("EXPEDITION_WOODLAND ", JSON.stringify(report))
	return _check(false, "No visible stand of real, ground-anchored trees at the forest waypoint: " + str(scene.flora.streaming_diagnostics()))

func _develop() -> bool:
	var scene: Node3D = tree.current_scene
	# Pick from real resident fauna. Start at the original habitat for repeatable
	# catalog access; home can be achieved here, independently of development.
	if not await _place(start_address): return false
	await _wait_physics_ready(func() -> bool: return not _reward_animals(scene).is_empty(), 25)
	var candidates := _reward_animals(scene)
	if not _check(not candidates.is_empty(), "No live local species offered a discoverable body part."): return false
	var actor: Node3D = await _aim_at_wildlife(scene, candidates.slice(0, 3))
	if not _check(is_instance_valid(actor), "Could not aim the real camera at a living local animal."): return false
	var player: CharacterBody3D = scene.player
	var scanner: Node = player.get_node("CreatureScanner")
	player.toggle_inspection_mode()
	scanner.set_physics_process(false)
	for frame in range(8): scanner._physics_process(0.1)
	var species_id: int = actor.species_seed
	_expect(scanner.target == actor and scanner.ratio() > 0 and not progression.has_species_scan(species_id)
			and not _done("develop"), "An unfinished scan revealed or developed the species.")
	for frame in range(24): scanner._physics_process(0.1)
	var species_key: String = progression.species_discovery_key(species_id)
	var record: Dictionary = progression.discovered_species.get(species_key, {})
	earned_part = str(record.get("unlocked_part", ""))
	if not _check(scanner.known and progression.has_species_scan(species_id) and not earned_part.is_empty()
			and progression.unlocked_parts.get(earned_part, {}).get("species_key") == species_key,
			"Aimed scan did not produce the learned part and its species provenance."): return false
	_expect(not _done("develop"), "An unequipped scan reward completed development.")
	await _capture("05-species-scan")
	player.toggle_inspection_mode()
	scanner.set_physics_process(true)
	return await _equip_scan_reward(earned_part)

func _equip_scan_reward(part_id: String) -> bool:
	if not await _open_studio(): return false
	var editor: Node = flow.nest_studio
	var category := ""
	for section: Dictionary in Parts.get_categories():
		if Parts.get_parts_for_category(section.id).any(func(part: Dictionary) -> bool: return part.id == part_id):
			category = section.id
			break
	if not _check(not category.is_empty(), "Scanned reward is missing from the studio catalog: " + part_id): return false
	editor._set_mode(category if category in ["body", "paint"] else "parts")
	if editor.current_category != category: editor._on_category_button_pressed(category)
	if not _activate(editor.find_child("Card_" + part_id, true, false)): return false
	if not _check(part_id in _part_ids(editor.blueprint) and not _done("develop"),
			"Studio failed to preview the earned reward before saving: " + part_id): return false
	if not await _return_from_studio(): return false
	var worn: Dictionary = tree.current_scene.player.get_node("CreatureRuntimeVisual").blueprint
	print("EXPEDITION_DEVELOPMENT ", JSON.stringify({"part": part_id, "category": category, "equipped": part_id in _part_ids(worn)}))
	return _check(part_id in _part_ids(worn), "Scanned reward was absent from the returned creature: " + part_id) and await _reached("develop")

func _reward_animals(scene: Node3D) -> Array:
	var result: Array = []
	for actor: Node3D in scene.population.animals.values():
		if not is_instance_valid(actor) or actor.is_dead: continue
		for id: String in _part_ids(actor.blueprint):
			if not id.is_empty() and not Parts.get_part(id).is_empty() and not progression.is_part_unlocked(id):
				result.append(actor)
				break
	return result

func _part_ids(design: Dictionary) -> Array:
	var ids: Array = [design.body.get("part_id", ""), design.paint.get("part_id", "")]
	for placement: Dictionary in design.parts: ids.append(placement.get("part_id", ""))
	return ids

func _village_and_delivery() -> bool:
	var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
	var home: Node = tree.current_scene.get_node("Nest/HomeGroup")
	await _wait_physics_ready(func() -> bool: return home.can_use_panel() and home.actors.size() == 2, 15)
	var recalled: Dictionary = home.issue_order("home")
	if not _check(recalled.ok, "Could not call the saved companions home: " + str(recalled)): return false
	if not await _founders_ready(tribe) or not _open_tribal_confirmation(tribe): return false
	if not await _founding_confirmation_ready(tribe): return false
	if not _check(tribe.panel.confirmation_open and not tribe.panel.confirm.disabled and state.current_phase == 0 and not _done("tribe"),
			"Guided help did not open the ordinary, available transition: " + str(_handoff_state(tribe))): return false
	await _capture("06-confirmation")
	if not _activate(tribe.panel.cancel): return false
	_expect(state.current_phase == 0 and not _done("tribe"), "Cancelling the transition founded a village.")
	if not _check(tribe.panel.open_confirmation(),
			"The handoff could not be reopened: " + str(_handoff_state(tribe))): return false
	if not await _founding_confirmation_ready(tribe): return false
	if not _activate(tribe.panel.confirm): return false
	# SaveGameService commits the campaign and emits its phase event inside the
	# confirmation callback. Only collision, navigation, actors and camera wait.
	var after_click := _handoff_state(tribe)
	print("EXPEDITION_HANDOFF ", JSON.stringify(after_click))
	if not _check(state.current_phase == 1 and after_click.receipt and not tribe.panel.confirmation_open,
			"The normal confirmation did not commit the village: " + str(after_click)): return false
	if not await _active_village(tribe) or not await _reached("tribe"): return false
	return await _order_first_wood(tribe)

func _open_tribal_confirmation(_tribe: Node) -> bool:
	flow.toggle_pause()
	return _activate(flow.find_child("PauseFirstSteps", true, false)) and _activate(flow.find_child("ExpeditionTribalAgeEntry", true, false))

func _founders_ready(tribe: Node) -> bool:
	var ready := func() -> bool: return tribe.home.actors.size() == 2 and tribe.blockers().is_empty()
	var wait := await _wait_physics_ready(ready, 20)
	return _check(ready.call(), "Founders could not assemble: " + str({"wait": wait, "village": _handoff_state(tribe)}))

func _active_village(tribe: Node) -> bool:
	var ready := func() -> bool:
		return tribe.is_active() and tribe.village().get("members", []).size() == 3 and tribe.actors.size() == 3 \
			and tribe.home.actors.is_empty() and tribe.navigation.is_ready() and is_instance_valid(tribe.camera) \
			and tree.root.get_camera_3d() == tribe.camera and not tribe.player.is_physics_processing()
	var wait := await _wait_physics_ready(ready, 30)
	var result := _handoff_state(tribe)
	result["wait"] = wait
	print("EXPEDITION_VILLAGE_ACTIVE ", JSON.stringify(result))
	return _check(ready.call(), "Confirmed group did not activate its three residents and camera: " + str(result))

func _handoff_state(tribe: Node) -> Dictionary:
	var home: Node = tribe.home
	var village: Dictionary = tribe.village()
	var home_anchor: Vector3 = home.home_position()
	var companions: Array = []
	for member: Dictionary in home.group_state().get("members", []):
		var actor: Node3D = home.actors.get(member.id)
		companions.append({"id": member.id, "order": member.order,
			"saved_from_home_m": snappedf(Space.resolve(tribe, member.position).distance_to(home_anchor), 0.01),
			"live_from_home_m": snappedf(actor.global_position.distance_to(home_anchor), 0.01) if is_instance_valid(actor) else -1.0})
	var receipt: bool = state.campaign.data.completed_transitions.values().any(func(row: Dictionary) -> bool:
		return row.get("confirmed") == true and row.get("from") == 0 and row.get("to") == 1 \
			and row.get("body_id") == state.active_body_id and row.get("tribe_id") == village.get("id", ""))
	return {"phase": state.current_phase, "receipt": receipt, "confirmation_open": tribe.panel.confirmation_open,
		"confirm_disabled": tribe.panel.confirm.disabled, "preflight": tribe.panel._confirmation_problem,
		"confirmation_error": tribe.panel._confirmation_error, "save_error": saves.last_error, "saving": saves._saving,
		"transition_busy": saves.is_phase_transition_active(), "prepared": not tribe._prepared.is_empty(),
		"same_signature": not tribe._token.is_empty() and tribe._current_signature() == tribe._signature,
		"companions": companions, "player_m": snappedf(tribe.player.global_position.distance_to(home_anchor), 0.01),
		"ground": home.has_ground(home_anchor), "loading": flow.loading, "paused": tree.paused,
		"village_members": village.get("members", []).size(), "village_actors": tribe.actors.size(), "active": tribe.is_active(),
		"nav_pending": tribe.navigation.pending, "nav_ready": tribe.navigation.is_ready(), "nav_points": tribe.navigation.graph.get_point_count(),
		"nav_generation": tribe.navigation.generation, "nav_complete": tribe.navigation.completed_generation,
		"tribal_camera": is_instance_valid(tribe.camera) and tree.root.get_camera_3d() == tribe.camera, "status": tribe.status}

func _order_first_wood(tribe: Node) -> bool:
	var village: Dictionary = tribe.village()
	var actor_id: String = village.members[0].id
	var stock: int = village.stock.wood
	var serial: int = village.delivered
	tribe.select_member(actor_id)
	var order_receipt: Dictionary = {}
	tribe.order_resolved.connect(func(kind: StringName, id: String, accepted: bool):
		order_receipt.assign({"kind": str(kind), "id": id, "accepted": accepted}), CONNECT_ONE_SHOT)
	if not _check(tribe.issue_order("wood") and order_receipt.get("accepted") == true
			and order_receipt.get("kind") == "wood" and not str(order_receipt.get("id", "")).is_empty()
			and tribe.selected == [actor_id] and tribe.member_record(actor_id).order == "wood",
			"A resident could not commit the wood order: " + str(order_receipt)): return false
	# A plausible sequence from an unknown actor or a resident who has only
	# received an assignment is insufficient before the trip and stock transaction.
	for alleged: String in ["unknown-resident", actor_id]:
		tribe.community_event.emit(&"delivery", {"member_id": alleged, "tribe_id": village.id,
			"resource": "wood", "amount": 1, "sequence": serial + 1})
	_expect(not _done("gather") and int(tribe.village().stock.wood) == stock, "A forged delivery or order alone earned wood.")
	return await _observe_wood_delivery(tribe, actor_id, order_receipt)

func _observe_wood_delivery(tribe: Node, actor_id: String, order_receipt: Dictionary) -> bool:
	var delivery: Dictionary = {}
	tribe.community_event.connect(func(kind: StringName, details: Dictionary):
		if kind == &"delivery" and details.member_id == actor_id and details.resource == "wood": delivery.assign(details))
	# Work.step needs three actual simulation seconds at the source, plus both
	# physical journeys. Count the engine's real physics ticks. The separate
	# wall guard also stops a paused game or a stalled renderer.
	var first_tick := Engine.get_physics_frames()
	var start_wall := Time.get_ticks_msec()
	var start_campaign: float = state.campaign.data.elapsed_seconds
	var wall_guard := 60000 if DisplayServer.get_name() == "headless" else 240000
	var ticks: int = 0
	var pickup: Dictionary = {}
	var initial := _wood_trip_state(tribe, actor_id)
	print("EXPEDITION_WOOD_WORK ", JSON.stringify(initial))
	var next_report: int = 3 * Engine.physics_ticks_per_second
	while delivery.is_empty() and ticks < 30 * Engine.physics_ticks_per_second and Time.get_ticks_msec() - start_wall < wall_guard:
		await tree.physics_frame
		ticks = Engine.get_physics_frames() - first_tick
		if pickup.is_empty() and tribe.member_record(actor_id).cargo == "wood":
			pickup = _wood_trip_state(tribe, actor_id)
		if ticks >= next_report:
			print("EXPEDITION_WOOD_WORK ", JSON.stringify({"physics_ticks": ticks, "wall_ms": Time.get_ticks_msec() - start_wall,
				"resident": _wood_trip_state(tribe, actor_id)}))
			next_report += 3 * Engine.physics_ticks_per_second
	var end := _wood_trip_state(tribe, actor_id)
	var trip := {"order_receipt": order_receipt, "initial": initial, "pickup": pickup, "delivery": delivery, "end": end,
		"physics_seconds": snappedf(float(ticks) / Engine.physics_ticks_per_second, 0.01),
		"campaign_seconds": snappedf(float(state.campaign.data.elapsed_seconds) - start_campaign, 0.01),
		"wall_ms": Time.get_ticks_msec() - start_wall}
	print("EXPEDITION_WOOD_TRIP ", JSON.stringify(trip))
	var valid_pickup: bool = pickup.get("stage") == "return" and pickup.get("remaining") == initial.remaining - 1 \
		and pickup.get("stock") == initial.stock and float(pickup.get("source_m", INF)) <= 3.01
	var valid_delivery: bool = delivery.get("tribe_id") == tribe.village().id and delivery.get("amount") == 1 \
		and int(delivery.get("sequence", -1)) == initial.delivered + 1 and end.stock == initial.stock + 1 and end.remaining == initial.remaining - 1 \
		and end.cargo == "" and end.order == "wood" and end.store_m <= 3.01
	if not valid_pickup or not valid_delivery: await _capture("diagnostic-wood-trip")
	if not _check(valid_pickup and valid_delivery, "Resident did not collect wood at the source and deliver it to storage: " + str(trip)) or not await _reached("gather"): return false
	var completion: Label = tribe.panel._guidance_hint
	if not _check(completion.is_visible_in_tree() and completion.text == tr("DEMO_ROUTE_FINISHED"),
			"First wood delivery did not announce expedition completion in the village HUD: " + completion.text): return false
	var stock_label: Label = tribe.panel.find_child("Stock_wood", true, false)
	var stock_shown := func() -> bool:
		return tree.root.get_camera_3d() == tribe.camera and stock_label.is_visible_in_tree() and stock_label.text.ends_with(" " + str(end.stock))
	await _wait_presentation(stock_shown, 4.0)
	if not _check(stock_shown.call(), "First wood delivery never reached the visible village stock: " + stock_label.text): return false
	await _capture("07-first-wood")
	return true

func _wood_trip_state(tribe: Node, actor_id: String) -> Dictionary:
	var village: Dictionary = tribe.village()
	var member: Dictionary = tribe.member_record(actor_id)
	var source: Dictionary = village.deposits.wood
	var weather: Node = tree.get_first_node_in_group(&"campaign_weather")
	return {"resident": actor_id, "order": member.order, "stage": member.stage, "cargo": member.cargo,
		"work": snappedf(member.work, 0.01), "blocked": member.blocked,
		"source_m": snappedf(Home.distance(member.position, source.position), 0.01),
		"store_m": snappedf(Home.distance(member.position, village.anchor), 0.01),
		"remaining": source.remaining, "stock": village.stock.wood, "delivered": village.delivered,
		"navigation_ready": tribe.navigation.is_ready(), "navigation_pending": tribe.navigation.pending,
		"navigation_generation": tribe.navigation.generation, "waypoints": tribe._routes.get(actor_id, PackedVector3Array()).size(),
		"owner": tribe.village_body().get("village_simulation", {}).get("owner", "near"), "paused": tree.paused,
		"weather_hold": weather != null and weather.suspends_resident_work(tribe.actors[actor_id], str(member.order)),
		"tribal_camera": tree.root.get_camera_3d() == tribe.camera, "status": tribe.status}

func _resume(expected_steps: Array = STEPS) -> void:
	for id: String in expected_steps: _expect(_done(id), "Missing independent expedition receipt: " + id)
	_expect(saves.guidance.expedition_step().is_empty(), "Finished expedition still offers a pending task.")
	flow.toggle_pause()
	if not _check(saves.save_now(), "Campaign checkpoint failed: " + saves.last_error): return
	var data: Dictionary = tree.current_scene.get_node("Nest/Tribe").village()
	var members: Array = data.members.map(func(member: Dictionary) -> String: return member.id)
	var wood: int = data.stock.wood
	flow.return_to_title()
	await tree.scene_changed
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(slot)
	if not await _world_ready(): return
	var loaded: Dictionary = state.get_current_body_record().get("tribe", {})
	_expect(state.campaign.data.id == campaign_id and state.current_phase == 1 and not loaded.is_empty()
			and int(loaded.stock.wood) == wood and loaded.members.map(func(member: Dictionary) -> String: return member.id) == members,
			"Loading the slot lost the residents, the previously delivered wood or the campaign identity.")
	for id: String in expected_steps: _expect(_done(id), "Loading the campaign lost its receipt for " + id)
	_expect(saves.guidance.expedition_step().is_empty(), "The completed route reopened after loading.")
	flow.resume()
	flow.toggle_pause()
	if not _activate(flow.find_child("PauseFirstSteps", true, false)): return
	if not _check(flow.find_child("GuideChapter_tribe_view", true, false) != null
			and flow.find_child("ResumeExpeditionHints", true, false) == null, "Completed route suppressed standard tribal help on reload."): return
	flow.resume()
	var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
	var stock_label: Label = tribe.panel.find_child("Stock_wood", true, false)
	var ready := func() -> bool:
		if not tribe.is_active() or tribe.navigation.pending or not is_instance_valid(tribe.camera): return false
		if tree.root.get_camera_3d() != tribe.camera or not tribe.camera.current or tribe.player.is_physics_processing(): return false
		if tribe.actors.size() != members.size() or not tribe.home.actors.is_empty(): return false
		for id: String in members:
			if not tribe.actors.has(id): return false
		var stored: int = tribe.village().stock.wood
		return stored >= wood and stock_label.is_visible_in_tree() and tribe.panel._top_bar.is_visible_in_tree() \
			and stock_label.text.ends_with(" " + str(stored)) and not tribe.panel._stock.text.is_empty()
	var wait := await _wait_physics_ready(ready, 40)
	if not _check(ready.call(), "Loaded village never took over the camera, residents and visible stock HUD: "
			+ str({"wait": wait, "village": _handoff_state(tribe), "actual_stock_label": stock_label.text})): return
	print("EXPEDITION_VILLAGE_VIEW ", JSON.stringify({"camera": str(tribe.camera.get_path()),
		"residents": tribe.actors.size(), "stock": stock_label.text, "header": tribe.panel._stock.text}))
	await _capture("08-loaded-village")
	var proof := {"slot": saves.save_path, "campaign": state.campaign.data.id,
		"receipts": saves.guidance.data.expedition.completed.duplicate()}
	flow.return_to_title()
	await tree.scene_changed
	reloaded_proof = proof

func _open_studio() -> bool:
	if tree.current_scene.player.global_position.distance_to(tree.current_scene.get_node("Nest").global_position) > 5.0:
		if not await _place(start_address): return false
	_key(KEY_F2)
	await tree.process_frame
	return _check(is_instance_valid(flow.nest_studio), "F2 did not open the studio at home.")

func _return_from_studio() -> bool:
	if not _activate(flow.nest_studio.find_child("PlayCreature", true, false)): return false
	await tree.process_frame
	if tree.current_scene.has_node("ChapterShot"): tree.current_scene.get_node("ChapterShot").finish()
	await tree.process_frame
	return flow.nest_studio == null and await _world_ready()

func _world_ready() -> bool:
	# Loading includes threaded disk IO and has SessionFlow's own wall deadline.
	var settled := func() -> bool:
		if flow.loading: return false
		if tree.current_scene != null and tree.current_scene.scene_file_path == Surface.SCENE and tree.current_scene.world_initialized: return true
		return flow.startup_diagnostics().get("status") == "failed"
	await super._until(settled, _load_timeout_ms())
	return _expect_world()

func _place(address: Dictionary) -> bool:
	var scene: Node3D = tree.current_scene
	var place := address.duplicate(true)
	place.height = scene.terrain.surface.sample(place).height + 0.12
	scene.player.place(place)
	await tree.physics_frame
	await tree.physics_frame
	await _wait_physics_ready(func() -> bool: return Space.ground_ready(self, scene.player.global_position) and scene.player.is_on_floor(), 15)
	return _check(Space.ground_ready(self, scene.player.global_position) and scene.player.is_on_floor(),
			"Staged observer did not settle on actual terrain: " + str(place))

func _done(id: String) -> bool:
	return saves.guidance.expedition_done(id)

func _card_for(step: String) -> bool:
	var key := "DEMO_STEP_" + step.to_upper()
	var title: String = tr(key)
	var matches := func() -> bool:
		return guide.visible and title != key and guide._title.text == title and not guide._hint.text.is_empty()
	var wait := await _wait_presentation(matches, 4.0)
	var details := {"step": step, "expected": title, "actual": guide._title.text, "hint": guide._hint.text,
		"visible": guide.visible, "next": saves.guidance.expedition_step(), "observe_timer": guide._observe_timer,
		"live": guide._live_session(), "paused": tree.paused, "inspect": tree.current_scene.player.inspection_mode_enabled,
		"dead": tree.current_scene.player.is_dead, "wait": wait}
	print("EXPEDITION_HUD ", JSON.stringify(details))
	if not matches.call(): await _capture("diagnostic-hud-" + step)
	return _check(matches.call(), "Current expedition objective was not visible in the HUD: " + str(details))

func _wait_presentation(ready: Callable, maximum_game_seconds: float) -> Dictionary:
	# Both the regular HUD poll and the player-message timer use process delta.
	# A software-rendered frame can take seconds of wall time while Godot caps
	# its simulation delta. Observe real frames without driving either system.
	var started := Time.get_ticks_msec()
	var game_seconds := 0.0
	var frames := 0
	var wall_guard := 30000 if DisplayServer.get_name() == "headless" else 90000
	while not ready.call() and game_seconds < maximum_game_seconds and Time.get_ticks_msec() - started < wall_guard:
		await tree.process_frame
		game_seconds += guide.get_process_delta_time()
		frames += 1
	return {"frames": frames, "game_seconds": snappedf(game_seconds, 0.01), "wall_ms": Time.get_ticks_msec() - started}

func _wait_physics_ready(ready: Callable, maximum_physics_seconds: int) -> Dictionary:
	var started := Time.get_ticks_msec()
	var first_tick := Engine.get_physics_frames()
	var max_ticks := maximum_physics_seconds * Engine.physics_ticks_per_second
	var wall_guard := 60000 if DisplayServer.get_name() == "headless" else 180000
	while not ready.call() and Engine.get_physics_frames() - first_tick < max_ticks and Time.get_ticks_msec() - started < wall_guard:
		await tree.process_frame
	return {"physics_ticks": Engine.get_physics_frames() - first_tick, "wall_ms": Time.get_ticks_msec() - started}

func _until(ready: Callable, milliseconds: int) -> void:
	# The inherited wildlife aiming helper also waits for physical terrain.
	await _wait_physics_ready(ready, ceili(milliseconds / 1000.0))

func _reached(id: String) -> bool:
	await _wait_presentation(func() -> bool: return _done(id), 4.0)
	print("EXPEDITION_STAGE ", JSON.stringify({"step": id, "elapsed_ms": Time.get_ticks_msec() - started_ms,
		"done": _done(id), "next": saves.guidance.expedition_step()}))
	return _check(_done(id), "Real gameplay did not earn expedition step " + id)

func _activate(button: BaseButton) -> bool:
	if not _check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,
			"Required game control is missing or unavailable: " + str(button)): return false
	var activated := [false]
	var mark := func() -> void: activated[0] = true
	var control_id: String = button.name
	button.pressed.connect(mark, CONNECT_ONE_SHOT)
	button.grab_focus()
	_key(KEY_ENTER)
	if is_instance_valid(button) and button.pressed.is_connected(mark): button.pressed.disconnect(mark)
	return _check(activated[0], "Keyboard activation did not reach " + control_id)

func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		tree.root.push_input(event, true)

func _check(condition: bool, message: String) -> bool:
	_expect(condition, message)
	return condition
