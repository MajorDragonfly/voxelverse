extends "res://tests/wildlife_drinking_test.gd"
## Real feeding and shore physics. Only the shoreline and start conditions
## are fixed. A place itself cannot add satiety or hydration.
const Route = preload("res://creatures/ai/herd_route.gd")
const Colony = preload("res://world/surface/wildlife_colony.gd")
var checks := 0
var seen := {}

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://herd_route.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	var field := preload("res://world/surface/herd_clearing.gd").new()
	field.position = Vector3(-12,100.5,0)
	scene.add_child(field)
	field.add_to_group("wildlife_rest_site")
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	bush.position = Vector3(-3.0,100.5,-4.0)
	scene.add_child(bush)
	await _frames(3)
	_expect(Colony.migratory(88147949,"grazer") and not Colony.migratory(133,"grazer") and not Colony.migratory(88147949,"predator"),"Species assignment is not distinct")
	var route := Route.new()
	var adult := _join(route, "alpha", Vector3(-1,100.55,0))
	var young := _join(route, "young", Vector3(-1,100.55,3))
	var bank := {}
	for start in range(0, Shore.SAMPLES, Shore.BATCH):
		bank = Shore.find_batch(adult, provider, adult.position, start, {})
		if not bank.is_empty(): break
	_expect(not bank.is_empty() and Shore.valid_source(adult,provider,bank), "Large adult could not find a shore")
	var origin := adult.position
	var stock: float = bush.get_food_remaining()
	await _until(func(): return adult._formation == "sentry" and young._formation == "nap", 780)
	_expect(route.plan.kind == "rest" and route.plan.settled and adult.position.distance_to(field.position)<2.1, "The family never gathered on its meadow")
	_expect(young._formation == "nap" and young.get_expression_context().get("vigil")=="nap" and adult.get_expression_context().get("vigil")=="guard", "Resting postures were lost")
	_expect(bush.get_food_remaining()==stock, "Visiting the meadow consumed food")
	_expect(adult.get_inspection_data().get("lifestyle") == "wander", "Inspection lost the way of life")
	var previous := route.snapshot()
	var at := adult.position
	state.set_simulation_speed(0.0)
	for i in 12: await physics_frame
	_expect(route.plan == previous and adult.position == at,"Rest advanced while paused")
	state.set_simulation_speed(1.0)
	adult.satiety = 36.0
	adult._needs.satiety = 36.0
	adult._needs.seeking = true
	await _until(func(): return adult.satiety > 40.0, 960)
	_expect(seen.has("food") and adult.satiety > 40.0 and bush.get_food_remaining() < stock, "The herd did not use the finite shared berry supply")
	_expect(adult.position.distance_to(bush.position) <= bush.feeding_distance()+0.1,"Animal ate remotely")
	_expect(young.position.distance_to(field.position) > 2.0, "Sated youngster did not follow to food")
	# Let the meal and its short digestion end before starting a water trip.
	await _until(func(): return not adult._needs.seeking or not bush.has_food_available(), 390)
	_thirsty(young, 29.0)
	var sipped := false
	for i in 1250:
		await physics_frame
		seen[route.plan.kind] = true
		if young.hydration > 30.0:
			sipped = true
			break
	_expect(sipped and seen.has("water"), "Follower's thirst did not bring the family to the bank")
	_expect(young.position.x < 6.0 and young.position.y > provider.level + 0.15 and young.ai_state == "drink", "Drinking did not use dry land")
	_expect(adult.position.distance_to(origin) > 1.0 and adult.position.distance_to(young.position)<9.0, "Guide left the drinking animal behind")
	# A live threat interrupts a stop. A dead guide cannot keep ownership.
	provider.enabled = false
	var hunter := _animal(young.position+Vector3(0,0,-5),2458,"predator")
	young._visual_root.rotation.y = 0.0
	young._sense()
	_expect(young._intent=="flee","Itinerary overrode predator escape")
	hunter.queue_free()
	adult.queue_free()
	await _frames(3)
	await _until(func(): return route._guide != null and route._guide.get_ref() == young, 390)
	_expect(route._guide != null and route._guide.get_ref() == young,"Retired leader still directed the group")
	var before: float = young.hydration
	for i in 100: await physics_frame
	_expect(young.hydration <= before, "Dry water source supplied phantom hydration")
	young.queue_free()
	field.queue_free()
	bush.queue_free()
	await _frames(3)
	await _cross_country()
	scene.queue_free()
	await _frames(3)
	print(JSON.stringify({"test":"herd_route","checks":checks,"stops":seen.keys(),"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _cross_country() -> void:
	_box(Vector3(156,1,156),Vector3(-150,100,0))
	await _frames(3)
	var trip := Route.new()
	var start := Vector3(-150,100.55,0)
	var adult := _join(trip,"alpha",start)
	var young := _join(trip,"young",start + Vector3(0,0,3))
	await _until(func(): return start.distance_to(adult.position)>31.0,1700)
	_expect(start.distance_to(adult.position)>30.0 and trip.plan.leg >= 3, "Wanderers stayed near their birth cell without a meadow")
	_expect(young.position.distance_to(adult.position)<12.0 and young.route == adult.route, "The family split on the trail")
	_expect(adult._anchor.distance_to(adult.position)<4.0 and not adult._returning, "A travelling guide returned to a fixed home")

func _until(condition: Callable, limit: int) -> void:
	for i in limit:
		await physics_frame
		var point: Node = get_first_node_in_group("wildlife")
		if is_instance_valid(point) and point.route != null:
			seen[point.route.plan.kind] = true
		if condition.call(): return

func _join(route: RefCounted, rank: String, point: Vector3) -> CharacterBody3D:
	var a: CharacterBody3D = wildlife.instantiate()
	a.configure(88147949,121 if rank=="alpha" else 124,Vector2i.ZERO,"grazer")
	a.colony_id = "walking"
	a.wild_rank = rank
	a.water_provider = provider
	a.position = point
	scene.add_child(a)
	a.current_health = a.maximum_health
	a._play_cooldown = 120.0
	a.satiety = 90.0
	a._needs.satiety = 90.0
	a._needs.seeking = false
	a.hydration = 90.0
	a._drinking.hydration = 90.0
	a._drinking.seeking = false
	route.join(a,Route.initial())
	return a

func _expect(condition: bool, message: String) -> void:
	checks += 1
	super._expect(condition,message)
