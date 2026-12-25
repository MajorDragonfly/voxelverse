extends "res://tests/creature_behavior_gameplay_test.gd"
## Real friend, terrain collision and ordinary movement. No permanent pet.
const OutingSight = preload("res://creatures/ai/wildlife_steering.gd")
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
	var body: String = state.get_current_body_record().id
	var seed_value: int = state.get_world_seed()
	progression.register_species_scan(wildlife.species_seed, wildlife.blueprint, seed_value)
	_expect(progression.purchase_behavior_node("creature.exploration.scent").ok, "Missing berry talent")
	paused = true
	behavior._process(2.0)
	behavior.walk_action()
	_expect(signs.is_empty() and outing.active(), "Paused trip advanced or ended")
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
	_expect(not progression.has_nest_scan("hidden_walk_den", body, seed_value), "Occluded nest was silently scanned")
	hidden_nest.queue_free()
	nest_wall.queue_free()
	await physics_frame
	await physics_frame
	_expect(_earned("exploration") == 5 and _earned("social") == 3, "Outing printed extra rewards")
	progression.register_nest_scan("walk_den",body,seed_value)
	outing.advance(1.0, false)
	_expect(outing.signal_target == null, "Known nest retained")
	behavior.friend_action(true)
	_expect(outing.tag_phase == "lead" and player.get_node("AdaptiveLocomotionAnimator")._gesture == "bow", "No invitation bow")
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
	outing.toggle_tag()
	_expect(saves.save_now() and saves.load_now(), "Reload failed")
	_expect(not outing.active() and wildlife.walk == null and social.entry().relation == "ally" and outing.tag_phase.is_empty(), "Reload resumed transient command or lost friend")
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
	floor_body.queue_free()
	await _dispose_wildlife()
	outing.advance(0.3,false)
	_expect(not outing.active() and outing.leader == null, "Streamed out friend left a live command")
	player.queue_free()
	await process_frame
	if failures.is_empty(): print("CREATURE_WALK_OK ", {"travel": moved,"signs":signs})
	await _finish()
