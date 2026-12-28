extends "res://tests/creature_behavior_gameplay_test.gd"
## Real friend, terrain collision and ordinary movement. No permanent pet.
const OutingSight = preload("res://creatures/ai/wildlife_steering.gd")
const WalkLayout = preload("res://ui/hud_layout.gd")
const WalkText = preload("res://core/localization/ui_text.gd")
const WildNest = preload("res://world/resources/nests/wildlife_nest.gd")
class Fruit extends Node3D:
	var ripe := true
	func has_food_available() -> bool: return ripe

class Den extends Node3D:
	var colony := {"id": "walk_den"}

var signs: Array[String] = []

func _box(position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.position = position
	return body

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.save_path = "user://outing_test.json"
	saves.autosave_enabled = false
	saves._loaded_once = true
	state.start_world_with_seed(12345)
	var floor_body := _box(Vector3(0,29.5,0), Vector3(90,1,90))
	player = load("res://creatures/player/player.tscn").instantiate()
	root.add_child(player)
	player.position = Vector3(0,30.05,0)
	behavior = player.get_node("BehaviorController")
	behavior.set_process(false)
	var social := await _spawn(11)
	var outing: RefCounted = behavior.outing
	outing.found.connect(func(_animal: Node3D, icon: String) -> void: signs.append(icon))
	_expect(outing.invite(player,wildlife) == "WALK_NEAR" and not outing.active(), "Stranger joined the outing")
	_befriend(social)
	_expect(outing.invite(player,wildlife) == "WALK_LOCKED", "Friend bypassed the social talent")
	_expect(progression.purchase_behavior_node("creature.social.approach").ok, "Could not learn Openness")
	var entry: Dictionary = social.entry()
	var wall := _box(player.position + Vector3(0,0.6,-1.2), Vector3(4,3,0.25))
	await physics_frame
	_expect(outing.invite(player,wildlife) == "WALK_NEAR", "Invite crossed a wall")
	wall.queue_free()
	await physics_frame
	await physics_frame
	behavior.walk_action()
	_expect(outing.active() and wildlife.walk == outing, "Aimed invitation did not start an outing")
	var start: Vector3 = wildlife.global_position
	social._process(2.0)
	if "--review-finds" in OS.get_cmdline_user_args():
		await _review_finds(floor_body)
		outing.finish()
		player.queue_free()
		await _dispose_wildlife()
		await _finish()
		return
	wildlife.set_physics_process(true)
	player.position += Vector3(5,0,0)
	for i in 65:
		await physics_frame
		behavior._process(1.0/60.0)
	var moved: float = start.distance_to(wildlife.global_position)
	_expect(outing.active() and moved > 0.9 and moved < 7.5 and wildlife.is_on_floor(), "Friend did not walk on real ground: " + str([moved,wildlife.ai_state,wildlife.global_position]))
	_expect(wildlife.global_position.distance_to(player.global_position) < start.distance_to(player.global_position), "Friend moved away from leader")
	wildlife.set_physics_process(false)
	player.position = wildlife.position + Vector3(0,0,2.2)
	var fruit := Fruit.new()
	root.add_child(fruit)
	fruit.add_to_group(&"berry_bush")
	fruit.position = wildlife.position + Vector3.RIGHT * 5.0
	outing.advance(1.0, false)
	_expect(signs.is_empty(), "Fruit was revealed without Witterung")
	behavior.search_action()
	_expect(outing.search_hint().is_empty() and outing.search_mode == "auto", "Offered a search without a learned sense")
	var body: String = state.get_current_body_record().id
	var seed_value: int = state.get_world_seed()
	progression.register_species_scan(wildlife.species_seed, wildlife.blueprint, seed_value)
	_expect(progression.purchase_behavior_node("creature.exploration.scent").ok, "Missing berry talent")
	behavior.search_action()
	_expect(outing.search_mode == "heel", "A locked nest search was selectable")
	behavior.search_action()
	paused = true
	behavior._process(2.0)
	behavior.walk_action()
	behavior.search_action()
	_expect(signs.is_empty() and outing.active() and outing.search_mode == "auto", "Paused trip advanced or ended")
	paused = false
	var underfoot := Fruit.new()
	root.add_child(underfoot)
	underfoot.add_to_group(&"berry_bush")
	underfoot.position = wildlife.position + Vector3.BACK
	var hidden := Fruit.new()
	root.add_child(hidden)
	hidden.add_to_group(&"berry_bush")
	hidden.position = wildlife.position + Vector3.LEFT * 3.5
	var scent_wall := _box(wildlife.position + Vector3(-2,1,0), Vector3(0.25,3,1.5))
	await physics_frame
	await physics_frame
	_expect(wildlife.position.distance_to(underfoot.position) < wildlife.position.distance_to(fruit.position)
		and player.position.distance_to(underfoot.position) < 3.0, "Underfoot fruit fixture is not nearer and already within reach")
	_expect(wildlife.position.distance_to(hidden.position) < wildlife.position.distance_to(fruit.position)
		and player.position.distance_to(hidden.position) >= 3.0
		and not OutingSight.clear_sight(wildlife, hidden, player)
		and OutingSight.clear_sight(wildlife, fruit, player), "Expected a nearer occluded bush and a clear alternate")
	outing.advance(1.0, false)
	_expect(signs == ["nectar"] and outing.signal_target == fruit and wildlife._desired_heading().x > 0.8, "Closer hidden or underfoot fruit hid a valid find")
	underfoot.queue_free()
	hidden.queue_free()
	scent_wall.queue_free()
	await physics_frame
	await physics_frame
	fruit.ripe = false
	outing.advance(1.0, false)
	_expect(outing.signal_target == null, "Friend pursued spent fruit")
	var nest := Den.new()
	root.add_child(nest)
	nest.add_to_group(&"wildlife_nest")
	nest.position = wildlife.position + Vector3.LEFT * 6.0
	var hidden_nest := Den.new()
	hidden_nest.colony.id = "hidden_walk_den"
	root.add_child(hidden_nest)
	hidden_nest.add_to_group(&"wildlife_nest")
	hidden_nest.position = wildlife.position + Vector3.RIGHT * 3.5
	var nest_wall := _box(wildlife.position + Vector3(2,1,0), Vector3(0.25,3,1.5))
	await physics_frame
	await physics_frame
	_expect(wildlife.position.distance_to(hidden_nest.position) < wildlife.position.distance_to(nest.position)
		and player.position.distance_to(hidden_nest.position) >= 3.0
		and not OutingSight.clear_sight(wildlife, hidden_nest, player)
		and OutingSight.clear_sight(wildlife, nest, player), "Expected a nearer occluded nest and a clear alternate")
	_expect(progression.register_nest_scan("prior_den",body,seed_value), "Nest fixture missing")
	_expect(progression.purchase_behavior_node("creature.exploration.trail").ok, "Missing nest talent")
	outing.advance(1.0, true)
	_expect(signs.size() == 1, "Find interrupted a duet")
	outing.advance(1.0, false)
	_expect(signs == ["nectar","trail"] and outing.signal_target == nest and not progression.has_nest_scan("walk_den",body,seed_value), "Friend silently scanned a nest or missed it")
	behavior._refresh_hud()
	_expect(behavior._hud.visible and behavior._hud._view.task_icon == "trail" and behavior._hud._view.task == WalkText.text("WALK_NEST"), "Missing nest guide")
	_expect(not progression.has_nest_scan("hidden_walk_den", body, seed_value), "Occluded nest was silently scanned")
	hidden_nest.queue_free()
	nest_wall.queue_free()
	await physics_frame
	await physics_frame
	_expect(_earned("exploration") == 5 and _earned("social") == 3, "Outing printed extra rewards")
	progression.register_nest_scan("walk_den",body,seed_value)
	outing.advance(1.0, false)
	_expect(outing.signal_target == null, "Known nest retained")
	await _guide_checks(outing, body, seed_value)
	behavior.friend_action(true)
	_expect(outing.tag_phase == "lead" and player.get_node("AdaptiveLocomotionAnimator")._gesture == "bow", "No invitation bow")
	behavior.search_action()
	_expect(outing.search_mode == "auto" and outing.search_hint().is_empty(), "Scouting interrupted a game of tag")
	behavior._refresh_hud()
	_expect(behavior._hud.visible and not behavior._hud._view.tag.is_empty(), "Missing game hint")
	behavior._process(0.01)
	_expect(behavior._signs.visible and outing.tag_progress() == 0.0, "No distance cue at start")
	var clock: float = outing.tag_left
	paused = true
	behavior._process(2.0)
	behavior.friend_action(true)
	paused = false
	_expect(outing.tag_left == clock and outing.tag_phase == "lead", "Paused game changed")
	behavior.friend_action(false)
	_expect(not behavior.echo_game.playing() and outing.heading().is_zero_approx(), "Game collided with duet")
	player.position += Vector3(0,0,3.3)
	outing.advance(0.1, false)
	_expect(outing.tag_phase == "follow" and outing.heading().z > 0.9, "Friend did not give chase")
	wildlife.set_physics_process(true)
	for tick in 240:
		await physics_frame
		behavior._process(1.0 / 60.0)
		if outing.tag_phase == "catch": break
	wildlife.set_physics_process(false)
	_expect(outing.tag_phase == "catch" and wildlife.position.distance_to(player.position) >= 4.9, "No real chase and role swap: " + str([outing.tag_phase, player.position, wildlife.position]))
	player.position = wildlife.position + Vector3(0,0,2.2)
	behavior.stamina = 10.0
	outing.advance(0.1, false)
	_expect(outing.tag_phase.is_empty() and outing.active() and behavior.stamina == 100.0 and player.get_node("AdaptiveLocomotionAnimator")._gesture == "cheer", "Catch did not celebrate and resume outing")
	_expect(_earned("social") == 3, "Playing tag printed progression points")
	outing.toggle_tag()
	behavior.stamina = 11.0
	outing.advance(31.0, false)
	_expect(outing.active() and outing.tag_phase.is_empty() and behavior.stamina == 11.0, "Timeout paid reward or lost friend")
	outing.toggle_tag()
	outing.toggle_tag()
	_expect(outing.tag_phase.is_empty() and outing.active(), "Cancelled game did not return to walk")
	behavior.walk_action()
	_expect(not outing.active() and wildlife.walk == null and social.entry().relation == entry.relation, "Dismissal damaged friendship")
	# Reset only spatial fixture state, never the saved relationship.
	wildlife._anchor = wildlife.global_position
	wildlife._returning = false
	wildlife._intent = "rest"
	_expect(outing.invite(player,wildlife) == "WALK_HELLO", "Could not invite again")
	outing.toggle_tag()
	wildlife._threat_timer = 2.0
	outing.advance(0.1,false)
	_expect(not outing.active() and wildlife.walk == null and outing.tag_phase.is_empty(), "Threat did not release friend to normal AI")
	wildlife._threat_timer = 0.0
	_expect(outing.invite(player,wildlife) == "WALK_HELLO", "Second outing rejected")
	behavior.search_action()
	_expect(outing.search_mode == "berry_bush", "Could not request a search before reload")
	outing.toggle_tag()
	_expect(saves.save_now() and saves.load_now(), "Reload failed")
	_expect(not outing.active() and wildlife.walk == null and social.entry().relation == "ally" and outing.tag_phase.is_empty(), "Reload resumed transient command or lost friend")
	_expect(outing.search_mode == "auto" and not outing.waiting and not outing.showing_find(), "Reload retained a stale guide")
	player.position = wildlife.position + Vector3(0,0,2.2)
	_expect(outing.invite(player,wildlife) == "WALK_HELLO", "Reloaded friend could not join")
	wall = _box(player.position + Vector3(0,0.6,-1.2), Vector3(4,3,0.25))
	await physics_frame
	outing.advance(0.35,false)
	_expect(outing.active() and outing.heading() == Vector3.ZERO, "Occluded friend tracked player through a wall")
	outing.advance(3.0,false)
	_expect(not outing.active() and wildlife.walk == null, "Lost sight did not end outing")
	wall.queue_free()
	await physics_frame
	await physics_frame
	_expect(outing.invite(player,wildlife) == "WALK_HELLO", "Reunited ally could not join")
	player.position += Vector3(25,0,0)
	outing.advance(0.25,false)
	_expect(not outing.active(), "Separation exceeded the local leash")
	player.position = wildlife.position + Vector3(0,0,2.2)
	_expect(outing.invite(player,wildlife) == "WALK_HELLO", "Last invitation failed")
	fruit.queue_free()
	nest.queue_free()
	social._process(2.0)
	await _corner_checks(outing)
	await _overshoot_checks(outing)
	await _dispose_wildlife()
	outing.advance(0.3,false)
	_expect(not outing.active() and outing.leader == null, "Streamed out friend left a live command")
	await _recall_checks(outing)
	floor_body.queue_free()
	await _dispose_wildlife()
	player.queue_free()
	await process_frame
	if failures.is_empty(): print("CREATURE_WALK_OK ", {"travel": moved,"signs":signs})
	await _finish()

func _recall_checks(outing: RefCounted) -> void:
	# A separate encounter leaves the previous guide's hunger and route intact.
	player.collision_mask = 1 | 2 | 4 # Same wildlife collisions as spherical_campaign.gd.
	player.position = Vector3(0,30.05,0)
	player.velocity = Vector3.ZERO
	player.camera_pivot.rotation = Vector3.ZERO
	var social := await _spawn(18)
	_befriend(social)
	var trust: float = social.entry().trust
	_expect(outing.invite(player,wildlife) == "WALK_HELLO", "Could not invite the returning guide")
	social._process(2.0)
	var fruit := Fruit.new()
	root.add_child(fruit)
	fruit.add_to_group(&"berry_bush")
	fruit.position = wildlife.position + Vector3.FORWARD * 7.0
	wildlife._anchor = wildlife.position
	wildlife.set_physics_process(true)
	for tick in 220:
		await physics_frame
		behavior._process(1.0/60.0)
		if outing.waiting: break
	var gap: float = player.position.distance_to(wildlife.position)
	var reports := signs.size()
	var remaining: float = outing.guide_left
	behavior._refresh_hud()
	_expect(outing.waiting and gap >= 4.7 and outing.signal_target == fruit and "C" in behavior._hud._view.effect, "No recall offered for the waiting guide")
	_expect(behavior._hud._view.task_icon == "nectar" and behavior._hud._view.trust < 0 and behavior._hud._view.tag.is_empty(), "Guide covered by the full encounter panel")
	_expect(behavior._guide_prompt(player, null).is_empty() and behavior._guide_prompt(null, player).is_empty(), "Guide hid an unrelated encounter or answer")
	_expect(behavior.call_animal() and behavior._answer_target() == wildlife and outing.returning, "Call did not reach our guide")
	behavior._refresh_hud()
	_expect(behavior._hud._view.task == WalkText.text("WALK_RESUME_FRUIT") and "5 m" in behavior._hud._view.effect, "Missing destination or reply distance")
	paused = true
	behavior._process(5.0)
	social._process(5.0)
	paused = false
	_expect(outing.returning and outing.guide_left == remaining and social.attention_remaining > 0.0, "Pause spent the return call")
	var closest := gap
	var last: Vector3 = wildlife.position
	for tick in 420:
		await physics_frame
		behavior._process(1.0/60.0)
		social._process(1.0/60.0)
		_expect(last.distance_to(wildlife.position) < 0.25, "Guide jumped to the caller")
		last = wildlife.position
		closest = minf(closest, player.position.distance_to(last))
		if outing.waiting or not outing.showing_find(): break
	_expect(closest <= 3.0 and wildlife.is_on_floor(), "Friend answered without approaching within singing range")
	_expect(outing.waiting and not outing.returning and outing.signal_target == fruit and outing.guide_left < remaining, "Call lost or restarted the trail")
	behavior._refresh_hud()
	var cue: String = WalkText.text("WALK_RECALL") if behavior._call_left <= 0.0 else WalkText.format_text("WALK_COOLDOWN", {"s":ceili(behavior._call_left)})
	_expect(behavior._hud._view.effect == cue, "Unrelated hint replaced the waiting guide")
	_expect(social.entry().trust == trust and signs.size() == reports and fruit.ripe, "Recall duplicated trust, a discovery or a meal")
	print("WALK_RECALL ", {"from":gap, "closest":closest, "resumed":outing.waiting, "repeat_reports":signs.size()-reports})
	# Approach on the guide's exact line, without steering around the body.
	# Keep physical collisions enabled even as the guide makes room.
	player.global_basis = Basis.IDENTITY
	var mask: int = player.collision_mask
	var layer: int = wildlife.collision_layer
	Input.action_press("move_forward")
	for tick in 240:
		await physics_frame
		behavior._process(1.0/60.0)
		_expect(last.distance_to(wildlife.position) < 0.25, "Guide teleported to make room")
		last = wildlife.position
		if player.position.distance_to(fruit.position) <= 1.65 or not outing.showing_find(): break
	Input.action_release("move_forward")
	await physics_frame
	_expect(outing._arrived and player.position.distance_to(fruit.position) <= 1.7 and absf(wildlife.position.x) > 0.75, "Guide blocked the approach to the fruit")
	_expect((mask & layer) != 0 and player.collision_mask == mask and wildlife.collision_layer == layer and not player.get_collision_exceptions().has(wildlife), "Approach skipped collisions")
	behavior._refresh_hud()
	_expect(behavior._hud._view.task == WalkText.text("WALK_RIPE") and not "G " in behavior._hud._view.effect, "Picking was offered without a nest")
	print("WALK_PASSAGE ", {"distance":player.position.distance_to(fruit.position), "flank":absf(wildlife.position.x)})
	fruit.ripe = false
	behavior._process(0.35)
	behavior._refresh_hud()
	_expect(not outing.returning and not outing.showing_find() and behavior._hud._view.task.is_empty(), "Harvest left stale guide directions")
	outing.finish()
	fruit.queue_free()

func _corner_checks(outing: RefCounted) -> void:
	# A visible bend, then a right turn behind a rock. Hold the animal
	# only while setting up the separation. It must regain sight on foot.
	var origin: Vector3 = wildlife.position
	wildlife._anchor = origin
	var rock := _box(origin + Vector3(5,1.3,3), Vector3(6,3,0.6))
	var fruit := Fruit.new()
	root.add_child(fruit)
	fruit.add_to_group(&"berry_bush")
	fruit.position = origin + Vector3(-5,0,4)
	player.position = origin + Vector3.BACK * 5.2
	player.camera_pivot.rotation = Vector3.ZERO
	await physics_frame
	await physics_frame
	behavior._process(0.7)
	var reports := signs.size()
	_expect(OutingSight.clear_sight(wildlife, player) and outing.signal_target == fruit, "No visible turn or find")
	Input.action_press("move_right")
	for tick in 90:
		await physics_frame
		if player.position.x - origin.x >= 5.0: break
	Input.action_release("move_right")
	await physics_frame
	behavior._process(0.31)
	_expect(not OutingSight.clear_sight(wildlife, player) and not behavior._signs.visible, "Rock did not hide the trail")
	var heading: Vector3 = outing.heading()
	_expect(heading.z > 0.96 and outing.looking_at() == null, "Tracked hidden player instead of last visible turn")
	var shift := Vector3(32,0,-12)
	wildlife.position += shift
	wildlife.surface_origin_shifted(shift)
	_expect(outing.heading().is_equal_approx(heading), "Surface rebase moved the remembered turn")
	wildlife.position -= shift
	wildlife.surface_origin_shifted(-shift)
	paused = true
	behavior._process(4.0)
	paused = false
	_expect(outing.active() and outing.heading().is_equal_approx(heading), "Pause spent the reunion window")
	wildlife.set_physics_process(true)
	var regained := -1
	for tick in 210:
		await physics_frame
		behavior._process(1.0 / 60.0)
		if not outing.active(): break
		if outing.showing_find() and OutingSight.clear_sight(wildlife, player):
			regained = tick
			break
	wildlife.set_physics_process(false)
	var travel: float = wildlife.position.distance_to(origin)
	_expect(regained >= 0 and travel > 1.0 and wildlife.is_on_floor(), "Friend did not round the rock on foot")
	_expect(outing.signal_target == fruit and signs.size() == reports and behavior._signs.visible, "Resumed find lost or paid twice")
	# A second obstacle now closes the observed approach itself.
	var barrier := _box(wildlife.position.lerp(player.position, 0.5), Vector3(0.3,4,8))
	await physics_frame
	await physics_frame
	behavior._process(0.31)
	_expect(outing.active() and outing.heading().is_zero_approx(), "Followed a newly blocked approach")
	fruit.queue_free()
	barrier.queue_free()
	rock.queue_free()
	await physics_frame
	await physics_frame
	behavior._process(0.31)
	_expect(outing.active() and not outing.showing_find() and outing.signal_target == null, "Restored a vanished find")
	print("WALK_CORNER ", {"regained_tick":regained, "travel_m":travel, "repeat_reports":signs.size()-reports})

func _overshoot_checks(outing: RefCounted) -> void:
	# Replay the separation from a wider turn. The animal has passed
	# the opening by the time its next sight check detects the rock.
	var origin: Vector3 = wildlife.position
	var rock := _box(origin + Vector3(5,1.3,3), Vector3(6,3,0.65))
	wildlife._anchor = origin
	player.position = origin + Vector3.BACK * 7.2
	await physics_frame
	await physics_frame
	for tick in 4: outing.advance(0.31, false)
	wildlife.position = origin + Vector3(0.5,0,1.1)
	player.position.x += 3.0
	_expect(OutingSight.clear_sight(wildlife, player), "Missing approach before the wide turn")
	outing.advance(0.31, false)
	wildlife.position = origin + Vector3(2.9,0,2.1)
	player.position.x += 4.0
	outing.advance(0.31, false)
	_expect(not OutingSight.clear_sight(wildlife, player) and outing.heading().x < -0.7,
		"Friend did not retrace its own approach after passing the corner")
	wildlife.set_physics_process(true)
	for tick in 190:
		await physics_frame
		outing.advance(1.0 / 60.0, false)
		if not outing.active() or outing._clear: break
	wildlife.set_physics_process(false)
	_expect(outing.active() and OutingSight.clear_sight(wildlife, player) and wildlife.is_on_floor(),
		"Friend could not regain sight after backtracking")
	rock.queue_free()

func _guide_checks(outing: RefCounted, body: String, seed_value: int) -> void:
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	bush.position = wildlife.position + Vector3.FORWARD * 9.0
	root.add_child(bush)
	var den := WildNest.new()
	root.add_child(den)
	den.position = wildlife.position + Vector3.RIGHT * 5.0
	den.setup({"id":"guide_den", "name":"Kieselrücken", "seed":17}, {}, "grassland")
	player.current_hunger = 30.0
	var origin: Vector3 = wildlife.position
	wildlife._anchor = origin
	await process_frame
	await physics_frame
	await physics_frame
	var amount: float = bush.get_food_remaining()
	var before := _earned("exploration")
	behavior._process(0.7)
	_expect(outing.signal_target == bush and amount > 0.0, "Hungry leader did not get the real ripe shrub first")
	behavior.search_action()
	_expect(outing.search_mode == "berry_bush" and outing.signal_target == bush, "Compatible request broke the trail")
	behavior.search_action()
	behavior._process(0.7)
	_expect(outing.search_mode == "wildlife_nest" and outing.signal_target == den and behavior._signs.visible, "Explicit nest search ignored or missing its sign")
	den.set_scannable(false)
	behavior._process(0.3)
	_expect(not outing.showing_find() and not behavior._signs.visible, "Far landmark kept a stale find sign")
	behavior._process(1.0)
	_expect(not outing.showing_find(), "Explicit nest search fell back to berries")
	den.set_scannable(true)
	behavior.search_action()
	behavior._process(2.0)
	_expect(outing.search_mode == "heel" and not outing.showing_find() and outing.active(), "Stay close dismissed the friend or found food")
	player.current_hunger = player.maximum_hunger
	behavior.search_action()
	behavior._process(0.7)
	_expect(outing.signal_target == den and not progression.has_nest_scan("guide_den",body,seed_value), "Automatic search failed to prefer an unknown nest when fed")
	var wall := _box(origin + Vector3(2.0,1.0,0.0), Vector3(0.25,3,1.5))
	await physics_frame
	await physics_frame
	behavior._process(0.3)
	_expect(not outing.showing_find() and not behavior._signs.visible, "A new wall did not interrupt the active signal")
	wall.queue_free()
	den.queue_free()
	behavior.search_action()
	player.current_hunger = 30.0
	behavior._process(0.7)
	_expect(outing.signal_target == bush and signs == ["nectar","trail","nectar","trail"], "Switching repeated a wild-path event")
	await _hint_checks()
	# Real steering on a clear floor. Let the animal walk ahead unaided.
	wildlife.set_physics_process(true)
	for tick in 230:
		await physics_frame
		behavior._process(1.0/60.0)
		if outing.waiting or not outing.showing_find(): break
	var stop: Vector3 = wildlife.position
	_expect(outing.waiting and outing.looking_at() == player and outing.heading().is_zero_approx()
		and stop.distance_to(origin) > 2.0 and behavior._signs.visible, "Guide did not stop to look back: " + str([origin,stop,outing.signal_group,wildlife.ai_state]))
	paused = true
	var clock: float = outing.guide_left
	behavior._process(25.0)
	paused = false
	_expect(outing.waiting and outing.guide_left == clock, "Pause spent the catch-up interval")
	for tick in 40:
		await physics_frame
		behavior._process(1.0/60.0)
	var facing: Vector3 = -wildlife._visual_root.global_basis.z
	_expect(stop.distance_to(wildlife.position) < 0.15 and facing.dot((player.position - stop).normalized()) > 0.7, "Waiting friend did not physically turn toward the player")
	# After the old five-second timeout the same animal should still guide.
	behavior._process(5.1)
	player.camera_pivot.rotation = Vector3.ZERO
	Input.action_press("move_forward")
	for tick in 90:
		await physics_frame
		behavior._process(1.0/60.0)
		if not outing.waiting: break
	_expect(not outing.waiting and outing.signal_target == bush and outing.heading().z < -0.8, "Catching up did not resume the same trail")
	# Pass beside the guiding creature rather than forcing it off the path.
	Input.action_press("move_right")
	for tick in 210:
		await physics_frame
		behavior._process(1.0/60.0)
		if player.position.x - bush.position.x >= 1.3: Input.action_release("move_right")
		if player.position.z - bush.position.z <= 0.6: Input.action_release("move_forward")
		if outing._arrived or not outing.showing_find(): break
	Input.action_release("move_right")
	Input.action_release("move_forward")
	wildlife.set_physics_process(false)
	_expect(wildlife.position.distance_to(bush.position) < 2.7 and outing.signal_target == bush and outing._arrived,
		"Guide did not reach the shrub with the player: " + str([wildlife.position, player.position, bush.position, outing.waiting, outing.signal_group]))
	# Walk within eating range from the side, without moving the friend.
	Input.action_press("move_forward")
	for tick in 60:
		await physics_frame
		behavior._process(1.0/60.0)
		if player.position.z - bush.position.z < 0.4: break
	Input.action_release("move_forward")
	await physics_frame
	await physics_frame
	behavior._process(0.31)
	_expect(outing._arrived and bush.get_food_remaining() == amount and _earned("exploration") == before
		and not progression.has_nest_scan("guide_den",body,seed_value), "Joint arrival consumed food, granted a scan or missed its gesture")
	bush.interact(player)
	behavior._process(0.31)
	_expect(bush.get_food_remaining() < amount and player.current_hunger > 40.0 and not outing.showing_find() and outing.active(), "Real meal did not release guide back to ordinary walk")
	bush.queue_free()
	behavior.search_action()
	behavior.search_action()
	behavior.search_action()
	player.position = wildlife.position + Vector3.BACK * 2.2
	wildlife._anchor = wildlife.position
	# A closer find beyond the home boundary must not hide a valid one.
	var old_anchor: Vector3 = wildlife._anchor
	wildlife._anchor += Vector3.RIGHT * (wildlife.territory_radius + 5.0)
	var outside := Fruit.new()
	root.add_child(outside)
	outside.add_to_group(&"berry_bush")
	outside.position = wildlife.position + Vector3.LEFT * 3.8
	_expect(wildlife.outside_walk_range(outside.position) and not wildlife.outside_walk_range(player.position), "Expected a nearby boundary")
	# Hold the actor in place to simulate a visible but unwalkable path.
	var stale := Fruit.new()
	root.add_child(stale)
	stale.add_to_group(&"berry_bush")
	stale.position = wildlife.position + Vector3.RIGHT * 6.0
	behavior._process(0.7)
	_expect(outing.signal_target == stale, "A closer out-of-territory find won")
	behavior._process(3.1)
	_expect(not outing.showing_find() and outing.active(), "No-progress guide did not resume walking")
	wildlife._anchor = old_anchor
	outside.queue_free()
	stale.queue_free()
	await physics_frame
	await physics_frame
	print("WALK_GUIDE ", {"walk_to_wait_m":origin.distance_to(stop), "wait_test_s":5.1, "hunger_after_meal":player.current_hunger})

# Also run as a short graphical resource review. The flat fixture isolates
# the shared player HUD and the two real find targets from the biome.
func _review_finds(floor_body: StaticBody3D) -> void:
	var args := OS.get_cmdline_user_args()
	var output := args[args.find("--capture")+1] if "--capture" in args else ""
	var surface := MeshInstance3D.new()
	surface.mesh = BoxMesh.new()
	surface.mesh.size = Vector3(90,1,90)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("55765a")
	surface.material_override = material
	floor_body.add_child(surface)
	var sunlight := DirectionalLight3D.new()
	sunlight.rotation_degrees = Vector3(-55,-35,0)
	sunlight.shadow_enabled = true
	floor_body.add_child(sunlight)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("9dc4db")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("bbdadf")
	floor_body.add_child(environment)
	var stamp: int = state.get_world_seed()
	progression.register_species_scan(wildlife.species_seed, wildlife.blueprint, stamp)
	progression.register_nest_scan("prior_den",state.get_current_body_record().id,stamp)
	for id: String in ["creature.exploration.scent", "creature.exploration.trail"]:
		_expect(progression.purchase_behavior_node(id).ok, "Could not learn " + id)
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	bush.position = wildlife.position + Vector3(-3.2,0,-3.0)
	root.add_child(bush)
	var nest := WildNest.new()
	root.add_child(nest)
	nest.position = wildlife.position + Vector3(3.0,0,-4.5)
	nest.setup({"id":"review_nest","seed":44,"name":"Kieselrücken"}, {}, "forest")
	player.camera_pivot.rotation = Vector3(-0.2,0,0)
	wildlife.position += Vector3(-1.25,0,-0.6)
	await process_frame
	await physics_frame
	await physics_frame
	for group: String in ["berry_bush", "wildlife_nest"]:
		if output.is_empty():
			behavior.search_action()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			var command := InputEventKey.new()
			command.physical_keycode = KEY_H
			command.pressed = true
			command.ctrl_pressed = true
			behavior._unhandled_input(command)
		behavior._process(0.7)
		_expect(behavior.outing.signal_group == group and behavior._signs.visible, "Missing review find " + group)
		player._update_message(5.0)
		await _hint_checks(output,group)
	floor_body.queue_free()
	bush.queue_free()
	nest.queue_free()
	if failures.is_empty(): print("WALK_RESOURCE_REVIEW_OK")

func _hint_checks(output := "", group := "berry_bush") -> void:
	var manager := root.get_node("LocaleManager")
	var locale: String = manager.locale
	var size := root.size
	var settings := root.get_node("DisplaySettings")
	var scale: float = settings.ui_scale
	for language: String in ["de", "en"]:
		manager._apply(language)
		for screen: Vector2i in [Vector2i(1280,720), Vector2i(1920,1080)]:
			root.size = screen
			for factor: float in [1.0,1.5]:
				if not output.is_empty() and (factor > 1.0) != (screen.x == 1920): continue
				settings.ui_scale = factor
				await process_frame
				behavior._refresh_hud()
				var hud: Control = behavior._hud
				var label: String = hud._view.search
				var bounds := WalkLayout.physical_rect(hud)
				var word := "Beeren" if language == "de" else "Berries"
				if group == "wildlife_nest": word = "Nester" if language == "de" else "Nests"
				_expect(hud.visible and word in label and Rect2(Vector2.ZERO,WalkLayout.screen_size(hud)).encloses(bounds),
					"Localized search outside the visible HUD: " + str([screen,factor,language,label,bounds]))
				if not output.is_empty():
					await process_frame
					await RenderingServer.frame_post_draw
					var image := root.get_texture().get_image()
					var file := "%s-%s-%d.png" % [group,language,screen.x]
					_expect(image.get_size() == screen and image.save_png(output.path_join(file)) == OK, "Capture failed " + file)
	manager._apply(locale)
	root.size = size
	settings.ui_scale = scale
	await process_frame
