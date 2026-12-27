extends "res://tests/creature_behavior_gameplay_test.gd"
## Real actions, isolated player, real service, save boundary and fresh process.
const Model = preload("res://core/progression/behavior_progression.gd")
const Event = preload("res://core/campaign/game_event.gd")
const Rules = preload("res://core/progression/behavior_catalog.gd")

class Fruit extends Node3D:
	var ripe := true
	func has_food_available() -> bool:
		return ripe

class Nest extends Node3D:
	var colony := {"id": "test_nest"}

func _run() -> void:
	state = root.get_node("GameState")
	progression = root.get_node("ProgressionService")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://creature_instincts_test.json"
	if "--instinct-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Restart could not open the saved character")
		_expect(_earned("exploration") == 20 and progression.get_behavior_wallet(0).available.exploration == 2, "Scan balance did not survive restart")
		for id: String in ["creature.social.harmony", "creature.aggression.combo", "creature.exploration.focus", "creature.exploration.forager"]:
			_expect(progression.creature_talent(id), "Restart lost " + id)
		if failures.is_empty(): print("INSTINCT_RESTART_OK")
		await _finish()
		return
	# Previews may discard a whole scene before _ready or deferred HUD setup.
	# No Control may depend on that setup for its lifetime.
	var orphan_count := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for script in [
		preload("res://ui/creature_inspection_hud.gd"),
		preload("res://ui/behavior_skill_tree.gd"),
		preload("res://creatures/behavior/player_behavior_controller.gd"),
	]:
		script.new().free()
	_expect(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == orphan_count, "Unopened creature UI left orphan nodes")
	state.start_world_with_seed(12345)
	await process_frame
	player = load("res://creatures/player/player.tscn").instantiate()
	root.add_child(player)
	player.position = Vector3(0, 30, 0)
	player.fall_acceleration = 0.0
	behavior = player.get_node("BehaviorController")
	behavior.set_process(false)
	player.get_node("CreatureScanner").set_physics_process(false)
	await physics_frame
	await process_frame
	await _friend_game()
	await _defend()
	await _survey()
	await _wild_calls()
	await _sites_and_ranks()
	_expect(saves.save_now(), "Could not save mixed build")
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/creature_instincts_test.gd", "--", "--instinct-restart"], output, true)
	_expect(code == 0 and "INSTINCT_RESTART_OK" in "\n".join(output), "Restart failed: " + "\n".join(output))
	await _dispose_wildlife()
	player.queue_free()
	await process_frame
	if failures.is_empty(): print("CREATURE_INSTINCTS_OK")
	await _finish()

func _event(target: String, combat: bool) -> void:
	var event = state.campaign.next_event(Event.Kind.CONFLICT_RESULT if combat else Event.Kind.INTERACTION, target, 0, "won" if combat else "befriended")
	event.encounter_id = "meet_" + target
	event.behavior_context = {"target_relation": "hostile" if combat else "neutral", "conflict_reason": "self_defense"}
	_expect(state.record_campaign_event(event), "Fixture event rejected")

func _buy(id: String) -> void:
	_expect(progression.purchase_behavior_node("creature." + id).ok, "Purchase failed: " + id)

func _f(high: bool) -> void:
	# The dummy display cannot capture the mouse. Windowed runs also exercise
	# the real physical-key mapping and mouse-mode guard.
	if DisplayServer.get_name() == "headless":
		behavior.friend_action(high)
		return
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.pressed = true
	key.shift_pressed = high
	behavior._unhandled_input(key)

func _friend_game() -> void:
	var social := await _spawn(11)
	_expect(not behavior.echo_game.begin(player, wildlife), "A stranger accepted the duet")
	_befriend(social)
	for i in 3: _event("ally_%d" % i, false)
	_buy("social.approach")
	# Rules 1 had the two original balances. Save it, then load it through
	# the actual reader before learning anything new.
	_expect(saves.save_now(), "Missing fixture save")
	var old: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(saves.save_path))
	var original: Dictionary = old.progression.behavior
	original.rules_version = 1
	original.phases["0"].earned.erase("exploration")
	original.phases["0"].spent.erase("exploration")
	Atomic.write(saves.save_path, old, false)
	_expect(saves.load_now() and _earned("exploration") == 0 and _earned("social") == 12, "Rules 1 migration invented or lost points")
	_expect(progression.creature_talent("creature.social.approach") and progression.get_behavior_wallet(0).available.social == 10, "Rules 1 purchase did not migrate")
	_buy("social.duet")
	_buy("social.harmony")
	player._gameplay_camera.look_at(wildlife.global_position + Vector3.UP*0.56)
	await physics_frame
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var game = behavior.echo_game
	_f(false)
	_expect(game.playing() and game.partner == wildlife, "F missed the real friend")
	if not game.playing(): return
	var before := _earned("social")
	_f(true)
	_expect(game.answered == 0, "Answered before hearing the sequence")
	paused = true
	behavior._process(0.9)
	_expect(game.heard == 0 and game.playing(), "Pause consumed a note or ended play")
	paused = false
	for i in 4: game.advance(player, 0.81)
	_expect(not game.listening and game.heard == 3, "Partner missed a note")
	_f(game.notes[0] == 0)
	_expect(game.listening and game.answered == 0 and game.tailwind == 0.0, "Mistake awarded the buff")
	game.advance(player, 1.01)
	for i in 3: game.advance(player, 0.81)
	for note in game.notes.duplicate(): _f(note == 1)
	_expect(not game.playing() and game.tailwind == 50.0 and _earned("social") == before, "Duet timing or repeat reward incorrect")
	behavior.stamina = 0.0
	behavior.advance_recovery(1.0)
	_expect(is_equal_approx(behavior.stamina, 22.5), "Harmony did not change recovery")
	_expect(game.begin(player, wildlife), "Second game did not start")
	wildlife.position.x += 8.0
	game.advance(player, 0.2)
	_expect(not game.playing(), "Conversation continued out of range")
	for i in 2: _event("more_ally_%d" % i, false)
	_buy("social.support")
	_buy("social.legacy")
	_expect(social.sharing_cost(player, "ally") == 9.0 and social.sharing_cost(player, "wild") == 12.0, "Incorrect discount for helping a friend")
	behavior.clear_outing()
	_expect(game.tailwind == 0.0, "An old temporary bonus leaked into a new outing")

func _defend() -> void:
	for i in 6: _event("predator_%d" % i, true)
	_buy("aggression.hunter")
	_buy("aggression.counter")
	_buy("aggression.combo")
	await _spawn(21, "predator")
	player.recovery.end_protection()
	var original: float = player.current_health
	player.receive_wildlife_bite(2.0, wildlife)
	var taken: float = original - player.current_health
	_buy("aggression.endurance")
	_buy("aggression.legacy")
	var after: float = player.current_health
	player.receive_wildlife_bite(2.0, wildlife)
	_expect(taken > 0.0 and absf(after-player.current_health-taken*0.9) < 0.001, "Wildlife bite resistance incorrect")
	_expect(is_equal_approx(behavior.damage_factor(wildlife), 1.35) and behavior.damage_factor(player) == 1.0, "Counter applied to wrong creature")
	_expect(behavior.attack_windows(wildlife) == {"counter": 1.0} and behavior.attack_windows(player).is_empty(), "Counter indicator did not follow its actual attacker")
	paused = true
	behavior._process(2.0)
	paused = false
	_expect(behavior.attack_windows(wildlife) == {"counter": 1.0}, "Pause drained attack window")
	behavior._process(1.5)
	_expect(is_equal_approx(behavior.attack_windows(wildlife).counter, 0.5), "Counter display and remaining duration diverged")
	behavior.stamina = 18.0
	player._bite_cooldown_timer = 0.0
	var hp: float = wildlife.current_health
	var base: float = player.get_bite_damage()
	_expect(player.perform_bite_on_target(wildlife) and is_equal_approx(hp-wildlife.current_health, base*1.35), "Counter failed in actual bite")
	_expect(behavior.damage_factor(wildlife) == 1.0 and behavior.stamina == 6.0, "Counter was reusable")
	_expect(behavior.attack_windows(wildlife) == {"combo": 1.0}, "First bite did not replace counter with follow-up")
	behavior.struck_by(wildlife)
	_expect(behavior.attack_windows(wildlife).size() == 2, "Overlapping windows suppressed each other")
	_expect(not behavior.spend_bite(player), "Wrong animal received combo discount")
	player._bite_cooldown_timer = 0.0
	_expect(player.perform_bite_on_target(wildlife) and behavior.stamina == 0.0, "Second bite did not cost 6")
	_expect(behavior.attack_windows(wildlife).is_empty(), "Used attacks left an active window")
	behavior.stamina = 6.0
	_expect(not behavior.spend_bite(wildlife), "Third bite still discounted")
	behavior.struck_by(wildlife)
	behavior._process(3.1)
	_expect(behavior.damage_factor(wildlife) == 1.0, "Expired counter stayed active")

func _survey() -> void:
	var body: String = state.get_current_body_record().id
	var seed_value: int = state.get_world_seed()
	await _spawn(33)
	var id: int = wildlife.species_seed
	progression.register_species_discovery(id, wildlife.blueprint, seed_value)
	_expect(_earned("exploration") == 0, "Sighting awarded a full scan")
	for i in 2: progression.register_species_scan(id, wildlife.blueprint, seed_value)
	_expect(_earned("exploration") == 2, "Repeated species scan paid twice")
	_buy("exploration.scent")
	for i in 6:
		for repeat in 2:
			_expect(progression.register_nest_scan("nest_%d" % i, body, seed_value), "Nest scan was not recorded")
	_expect(_earned("exploration") == 20, "Nest scans paid incorrectly")
	_buy("exploration.trail")
	_buy("exploration.focus")
	_buy("exploration.nectar")
	_buy("exploration.forager")
	player.current_thirst = 30.0
	player.berry_meal(null, 20.0)
	_expect(is_equal_approx(player.current_thirst, 40.0), "No hydration from berries")
	player.current_hunger = 60.0
	player._update_survival(5.0)
	_expect(is_equal_approx(player.current_hunger, 60.0 - 4.0*player.hunger_loss_per_second), "Passive hunger saving incorrect")
	var fruit := Fruit.new()
	root.add_child(fruit)
	fruit.add_to_group(&"berry_bush")
	fruit.position = player.position + Vector3.RIGHT*15.0
	var nest := Nest.new()
	root.add_child(nest)
	nest.add_to_group(&"wildlife_nest")
	nest.position = player.position + Vector3.LEFT*40.0
	var guide: Control = player.get_node("CreatureInspectionHUD")._scents
	guide.advance(true, 1.0)
	_expect(guide.targets.get("berry_bush") == fruit and guide.targets.get("wildlife_nest") == nest, "Did not find loaded fruit and unscanned nest")
	fruit.ripe = false
	nest.position.x -= 100.0
	guide.advance(true, 1.0)
	_expect(guide.targets.is_empty(), "Empty bush or distant nest indicated")
	fruit.queue_free()
	nest.queue_free()
	guide.advance(false, 0.0)
	var model := Model.new()
	for i in 20: model.complete_scan("species_scan", str(i), 0)
	_expect(model.wallet(0).earned.exploration == Rules.PHASE_POINT_CAP, "Exploration cap exceeded")
	var damaged := model.export_state()
	damaged.phases["0"].rewards.values()[0].outcome = "won"
	_expect(not model.import_state(damaged), "Accepted forged survey credit")
	var future := model.export_state()
	future.rules_version = Rules.RULES_VERSION + 1
	_expect(Model.has_unsupported_contract(future), "New rules were not protected")


func _wild_calls() -> void:
	behavior.reset_stamina()
	var social := await _spawn(64)
	wildlife.wild_rank = "beast"
	_expect(not social.befriend(player).ok and not behavior.echo_game.court(player, wildlife), "Beast accepted friendship")
	_expect(not social.hear_call(player, 18.0, 4.0), "Beast lost its guard to a call")
	wildlife.wild_rank = "alpha"
	wildlife.global_position = player.global_position + Vector3.FORWARD * 12.0
	wildlife._intent = "flee"
	wildlife.ai_state = "flee"
	_expect(behavior.call_animal() and social.controls_movement(), "Unhurt fleeing animal ignored the player's call")
	_expect(not behavior.call_animal(), "Call had no cooldown")
	wildlife._threat_timer = 2.0
	_expect(not social.controls_movement() and not social.hear_call(player, 18.0, 4.0), "A call bypassed a threat")
	wildlife._threat_timer = 0.0
	wildlife._intent = "rest"
	wildlife.ai_state = "rest"
	wildlife.global_position = player.global_position + Vector3.FORWARD * 2.2
	await physics_frame
	_expect(not social.befriend(player).ok, "Alpha accepted a normal greeting")
	var game: RefCounted = behavior.echo_game
	for step in 3:
		behavior.sing_to(wildlife)
		_expect(game.notes.size() == 4 + step, "Incorrect alpha challenge length %d" % step)
		if not game.playing(): break
		for i in game.notes.size() + 1: game.advance(player, 1.01)
		if step == 0:
			_f(game.notes[0] == 0)
			_expect(social.social_status().step == 0, "A mistake gave trust")
			for i in game.notes.size() + 1: game.advance(player, 1.01)
		for note in game.notes.duplicate(): _f(note == 1)
		_expect(social.social_status().step == step + 1, "Melody did not advance trust once")
		social._process(3.0)
	_expect(social.entry().relation == "ally", "All three songs did not befriend an alpha")
	behavior.reset_stamina()
	_expect(behavior.sprint_factor(1.0, true) > 1.0 and is_equal_approx(behavior.stamina, 79.0), "Sprint did not use stamina")
	behavior.stamina = 0.0
	_expect(behavior.sprint_factor(0.1, true) == 1.0, "Sprint without stamina")
	behavior.reset_stamina()
	_expect(behavior.brace() and not behavior.brace(), "Guard did not respect cooldown")
	_expect(is_equal_approx(behavior.guarded_damage(10.0), 2.0) and behavior.guarded_damage(10.0) == 10.0, "Guard did not block exactly once")
	await _spawn(73, "predator")
	player._bite_cooldown_timer = 0
	var old_health: float = wildlife.current_health
	_expect(behavior.heavy_bite() and wildlife.current_health < old_health and is_equal_approx(behavior.stamina, 50.0), "Heavy bite did not connect or charge 32")
	_expect(not behavior.heavy_bite(), "Consecutive heavy bite ignored cooldown")


func _sites_and_ranks() -> void:
	const Site = preload("res://world/surface/resonant_site.gd")
	var population = load("res://world/surface/campaign_population.gd")
	const Ids = preload("res://core/campaign/campaign_ids.gd")
	var record := {"id": Ids.scoped("object", "family", "1"), "individual_seed": 280, "colony_id": "family"}
	_expect(population.wild_rank(record) == "alpha", "No alpha at the stable family slot")
	record.individual_seed = 12
	_expect(population.wild_rank(record).is_empty(), "Every family still has an alpha")
	record.erase("colony_id")
	_expect(population.wild_rank(record).is_empty(), "Old one-in-four giant roll is still live")
	var giants := 0
	var alphas := 0
	for n in range(1, 2801):
		record.individual_seed = n
		if population.wild_rank(record) == "beast": giants += 1
		record.colony_id = "family"
		if population.wild_rank(record) == "alpha": alphas += 1
		record.erase("colony_id")
	_expect(giants == 70 and alphas == 400, "Rare rank frequency changed")
	_expect(population.wild_rank(record) == "beast", "Solitary giant not reproducible")
	record.encounter = {"relation": "ally"}
	_expect(population.wild_rank(record).is_empty(), "Existing friend became a beast")
	await _dispose_wildlife()
	for rank: String in ["alpha", "beast"]:
		wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
		wildlife.configure(2771337, 152, Vector2i.ZERO, "predator")
		wildlife.wild_rank = rank
		root.add_child(wildlife)
		wildlife.set_physics_process(false)
		var radius: float = wildlife.get_node("CollisionShape3D").shape.radius
		_expect(wildlife.predator_attack_distance > radius + 0.4, "Large body prevents melee")
		_expect(wildlife._preview.scale.x > 1.0 and " · " in wildlife.get_inspection_data().name, "Missing visible rank")
		await _dispose_wildlife()
	var found := {}
	behavior.reset_stamina()
	for index in Site.NAMES.size():
		var marker := Site.new()
		marker.kind = index
		marker._player = player
		marker._seen = found
		root.add_child(marker)
		marker.build()
		_expect(not marker.answer(player, behavior), "Distant site answered")
		marker.global_position = player.global_position
		behavior.stamina = 10.0
		behavior._call_left = 0.0
		_expect(behavior.call_animal() and found.has(index), "Nearby song not found")
		marker.answer(player, behavior)
		_expect(behavior.stamina == 40.0, "A repeated echo paid twice")
		for beat in 3: marker._process(0.5)
		marker.free()
	_expect(behavior.echo_game.tailwind == 60.0, "Missing field trip reward")
