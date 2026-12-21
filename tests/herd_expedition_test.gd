extends "res://tests/herd_route_test.gd"
## Real movement, controls and need timers at an authored lakeshore.
const Album = preload("res://core/progression/wild_paths.gd")
const Field = preload("res://creatures/behavior/herd_field.gd")
var walker: CharacterBody3D
var behavior: Node
var trip: RefCounted
var head: CharacterBody3D
var kid: CharacterBody3D
var route: RefCounted

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://herd_expedition.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.remove_from_group("player")
	walker = load("res://creatures/player/player.tscn").instantiate()
	scene.add_child(walker)
	walker.position = Vector3(-12.0,100.51,9.0)
	behavior = walker.get_node("BehaviorController")
	trip = behavior.expedition
	await _frames(4)
	await _visit()
	await _supply()
	await _guidance()
	await _protect()
	_ledger()
	var result: Dictionary = trip.book.data.get("herds",{}).duplicate()
	scene.queue_free()
	await _frames(3)
	print(JSON.stringify({"test":"herd_expedition","checks":checks,"notes":result,"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _key(code: Key) -> void:
	# The headless display server cannot capture a hardware cursor.
	if DisplayServer.get_name() == "headless":
		if code == KEY_V: trip.toggle()
		elif code == KEY_B: trip.request()
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	event.shift_pressed = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	behavior._unhandled_input(event)

func _until_true(predicate: Callable, cap: int) -> void:
	for i in cap:
		if predicate.call(): return
		await physics_frame

func _move(point: Vector3) -> void:
	walker.global_position = point
	walker.velocity = Vector3.ZERO

func _arm() -> void:
	route = Route.new()
	head = _join(route,"alpha",Vector3(-12,100.55,0))
	kid = _join(route,"young",Vector3(-14.6,100.55,0))
	head.colony_id="group_0123456789abcdef0123456789abcdef"
	kid.colony_id=head.colony_id
	route._target_stop(head,"rest",head.position)

func _visit() -> void:
	_arm()
	_key(KEY_V)
	_expect(trip.enabled and not trip.joined, "Tracking did not start separately from a social call")
	_key(KEY_B)
	await _frames(4)
	_expect(not trip.joined and behavior._guard_left<=0.0,"A rushed or premature welcome succeeded")
	await _until_true(func(): return trip.still >= trip.LOOK,240)
	_expect(trip.still >= trip.LOOK and not trip.joined, "Could not observe the leader at a safe distance")
	_key(KEY_B)
	await _frames(5)
	_expect(trip.joined and route.visitor() == trip and head.accepts_guest(),"Adult did not accept a deliberate reply")
	_expect(head.get_node("SocialBehavior").entry().get("relation") != "ally","An invitation granted permanent friendship")
	var paused: float = trip.watching
	state.set_simulation_speed(0.0)
	await _frames(10)
	_expect(trip.watching == paused and trip.metres == 0.0,"Paused visit advanced")
	state.set_simulation_speed(1.0)
	await _until_true(func(): return trip.notes.has("rest"),245)
	_expect(trip.notes.has("rest") and trip.metres < 0.01,"Rest or pace stamp used a clock alone")
	_move(Vector3(-25,100.51,0))
	await _frames(4)
	_key(KEY_B)
	await _frames(6)
	_expect(route.guided() and route.plan.kind=="rest" and not trip.notes.has("lead"),"Signalling alone counted as arrival")
	var pace := Vector3.ZERO
	for i in 45: pace = trip.match_stride(Vector3.LEFT*5.0,1.0/60.0,true)
	_expect(pace.x < -1.0 and pace.length() < 4.0 and pace.z == 0.0, "Slow walk changed direction or did not slow")
	_expect(trip.match_stride(Vector3.ZERO,0.1,true).is_zero_approx(), "Slow walk moved an idle player")
	for i in 820:
		if trip.notes.has("lead"): break
		_move(head.position+Vector3(0,0,5.6))
		await physics_frame
	_expect(trip.notes.has("pace") and trip.metres>=9.0, "Shared distance did not register")
	_expect(trip.notes.has("lead") and head.position.x < -22,"No actual arrival at the suggested clearing")
	_expect(trip.tracks.marks.size() >= 4,"Moving animals left no tracks")
	var prints: Array = trip.tracks.marks.filter(func(m): return not m.young)
	_expect(prints.size() >= 4, "No continuous adult trail")
	if prints.size() >= 4:
		_move(prints[0].at)
		await _frames(14)
		_move(prints[-1].at)
		await _frames(14)
		_expect(trip.notes.has("trail"),"Following real hoofprints failed")
	await _outing()

func _outing() -> void:
	await _until_true(func(): return kid.position.distance_to(head.position) < 5.3,170)
	_move(kid.position + Vector3(0,0,1.8))
	await _frames(9)
	_key(KEY_B)
	await _frames(5)
	_expect(trip.calf==kid, "The youngster would not join")
	if trip.calf != kid: return
	var home := head.position
	for n in 180:
		_move(home + Vector3(-1.0,0,minf(11.0,2.0+0.071*n)))
		await physics_frame
	await _until_true(func(): return trip.returning,350)
	_expect(trip.returning and kid.position.distance_to(home)>6.5,"Going out without the calf earned progress")
	_expect(not trip.notes.has("young"),"Youngster rewarded before return")
	for n in 145:
		_move(home + Vector3(-1.0,0,maxf(1.7,11.0-0.07*n)))
		await physics_frame
	await _until_true(func(): return trip.notes.has("young"),320)
	_expect(trip.notes.has("young") and trip.calf==null and kid.position.distance_to(head.position)<4.0, "Escort did not reunite kin")
	_expect(kid.herd.nuzzle_left>0.0 and head.herd.nuzzle_left>0.0,"Missing shared reunion pose")

func _supply() -> void:
	_move(Vector3(-16,100.51,1.0))
	var bush: Node3D = load("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain=false
	bush.position=Vector3(-14,100.5,0)
	scene.add_child(bush)
	await _frames(12)
	trip.senses.update(walker,head,trip.tracks,0.35)
	_expect(trip.senses.spots.has("food") and trip.senses._pixels.visible_instance_count>0,"Field senses did not locate the full bush")
	trip.senses.clear()
	_expect(trip.senses._pixels.visible_instance_count==0,"Releasing the modifier left signs behind")
	var choice := Field.stop(walker,head)
	_expect(choice.get("kind")=="food", "Nearby bush was not recognized")
	var stock: float = bush.get_food_remaining()
	head.satiety = 62.0
	head._needs.satiety = 62.0
	_key(KEY_B)
	await _until_true(func(): return trip.notes.has("food"),780)
	_expect(trip.notes.has("food") and bush.get_food_remaining()<stock and head.satiety>62.0,"Feeding stamp without real consumption")
	_move(Vector3(4.5,100.51,0.0))
	await _frames(3)
	for i in 12: trip.senses.update(walker,head,trip.tracks,0.36)
	_expect(trip.senses.spots.has("water"), "No reachable shore found while scenting")
	trip.senses.clear()
	var shore := Field.stop(walker,head)
	_expect(shore.get("kind")=="water" and Shore.valid_source(head,provider,{"water":shore.get("water"),"bank":shore.get("point")}), "Loaded freshwater was not recognized")
	provider.enabled = false
	_expect(Field.stop(walker,head).get("kind")!="water","Dry lake offered as water")
	provider.enabled = true
	bush.queue_free()
	head.hydration = 64.0
	head._drinking.hydration = 64.0
	await _until_true(func(): return head._meal_rest<=0.0 and route.plan.kind!="food" and head.can_join_walk(),505)
	_key(KEY_B)
	await _frames(12)
	await _until_true(func(): return trip.notes.has("water"),1080)
	_expect(trip.notes.has("water") and head.hydration>64.0,"No actual sip after shore signal")

func _guidance() -> void:
	var before: Dictionary = trip.book.data.get("herds",{}).duplicate()
	_expect(trip.bonds>=3 and trip.book.shared(head.colony_id)>=3,"Shared actions did not build recognition")
	_expect(trip.book.shared("group_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa")==0,"A different family inherited the bond")
	var meadow := preload("res://world/surface/herd_clearing.gd").new()
	meadow.position = Vector3(-7.0,100.5,5)
	scene.add_child(meadow)
	meadow.add_to_group("wildlife_rest_site")
	await _until_true(func(): return head._water_rest<=0.0 and route.plan.kind!="water" and head.can_join_walk(),880)
	_move(head.position+Vector3(-1.5,0,4))
	trip.book.data.herd_request="rest"
	trip.guide.request(trip)
	await _frames(12)
	_expect(route.plan.kind=="rest" and route.guided() and trip.guide._leg==route.plan.leg, "Familiar leader did not accept a follow request")
	for i in 740:
		if trip.guide._leg<0: break
		_move(head.position+Vector3(0,0,-4.0))
		await physics_frame
	_expect(trip.guide._leg<0 and head.position.distance_to(meadow.position)<3.1, "The guide did not reach a real clearing")
	_expect(trip.book.data.herds.lead==before.lead,"Following the leader paid a second guide stamp")
	_key(KEY_V)
	_move(head.position+Vector3(0,0,-9.0))
	await _frames(5)
	_key(KEY_V)
	await _frames(14)
	_expect(trip.bonds>=3 and trip.still==trip.LOOK and not trip.joined, "Familiar herd did not recognize the returning player")
	_key(KEY_B)
	await _frames(8)
	_expect(trip.joined,"Reunion did not require a deliberate acceptance")
	meadow.queue_free()

func _protect() -> void:
	_move(head.position+Vector3(-4,0,2))
	var hunter := _animal(head.position+Vector3(-5,0,0),2458,"predator")
	await _frames(3)
	hunter._intent = "wander"
	hunter._threat_timer = 0.0
	_expect(Field.danger([hunter],walker,route.members()) == null,"Idle predator counted as an attack")
	hunter._intent = "hunt"
	hunter._hunt_target = kid
	if not trip.tracks.nearby.has(hunter): trip.tracks.nearby.append(hunter)
	behavior.stamina = 4.0
	trip.request()
	trip.tick(0.004)
	_expect(hunter._repelled <= 0.0 and not trip.notes.has("guard"),"Exhausted warning succeeded")
	behavior.stamina = 60.0
	trip.request()
	trip.tick(0.004)
	_expect(hunter._repelled>0.0 and hunter._hunt_target==null and hunter._intent=="flee" and trip.notes.has("guard"),"Warning did not interrupt a real pursuit")
	_expect(behavior.stamina == 38.0,"Alarm failed to spend its full cost")
	for i in 172:
		trip.tracks._record(kid,kid.position,kid.global_basis)
	_expect(trip.tracks.marks.size()==trip.tracks.LIMIT,"Trail memory has no cap")
	route._guided_leg = route.plan.leg
	_key(KEY_V)
	_expect(route._guided_leg<0, "A new visitor inherited control of a previous route")
	_expect(not trip.enabled and not head.accepts_guest() and route.visitor()==null,"Leaving a herd retained movement authority")
	hunter.queue_free()
	await _frames(4)

func _ledger() -> void:
	var prior := Album.defaults()
	_expect(Album.validate(prior),"Older albums require field notes")
	var album := Album.new()
	album.restore(prior)
	var before := album.revision
	for note in Album.NOTES:
		_expect(album.record_herd(note) and not album.record_herd(note),"Invalid first encounter "+note)
	_expect(album.revision==before and album.field_rank()==3 and album.data.finished==0,"Herd notes reset a wild trial or advanced a chapter")
	var payload: Dictionary = JSON.parse_string(JSON.stringify(album.data))
	_expect(Album.validate(payload),"Cannot roundtrip a complete ledger")
	album.restore(payload)
	_expect(album.data.herds.size()==8 and album.data.herds.lead==2,"Saved notes missing")
	for bad in [{"unknown":2},{"rest":-1},{"food":1.5},{"pace":1000},[],null]:
		payload.herds=bad
		_expect(not Album.validate(payload),"Malformed notes accepted")
	_expect(trip.book.data.get("herds",{}).size()==8,"Incomplete live fieldbook")
	var record: Dictionary = trip.book.data.duplicate(true)
	_expect(Album.validate(record), "Invalid live book")
	record.families.append(record.families.front())
	_expect(not Album.validate(record),"Duplicate herd memories accepted")
	record.families = [{"id":head.colony_id,"deeds":["pace","pace","pace"]}]
	_expect(not Album.validate(record),"Repeated deeds invented a new bond")
	record.families = []
	record.herd_request = "unknown"
	_expect(not Album.validate(record),"Unknown itinerary preference accepted")
	behavior.clear_outing()
	_expect(trip.tracks.marks.is_empty() and not trip.enabled,"Transient field state leaked across load")
