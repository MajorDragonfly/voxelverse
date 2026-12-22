extends "res://tests/herd_crossing_test.gd"
## Full visitor path. Use the same control port as the headless field tests.
const A := "group_0123456789abcdef0123456789abcdef"
const B := "group_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
var walker: CharacterBody3D
var trip: RefCounted
var head: CharacterBody3D
var other: CharacterBody3D
var east: RefCounted
var west: RefCounted

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://herd_transfer.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.remove_from_group("player")
	walker = load("res://creatures/player/player.tscn").instantiate()
	scene.add_child(walker)
	walker.position = HERE + Vector3(-3.65, 0.1, 11)
	trip = walker.get_node("BehaviorController").expedition
	await _frames(5)
	await _journey(true)
	await _journey(false)
	scene.queue_free()
	await _frames(4)
	print(JSON.stringify({"test":"herd_transfer","observations":observations,"checks":checks,"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _key(code: Key) -> void:
	if DisplayServer.get_name() == "headless":
		if code == KEY_V: trip.toggle()
		elif code == KEY_B: trip.request()
		return
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.shift_pressed = true
	event.pressed = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	walker.get_node("BehaviorController")._unhandled_input(event)

func _start_walk() -> void:
	east = Route.new()
	west = Route.new()
	head = _grazer(88147949, A, "alpha", Vector3(-3.65,0,0), east)
	east._target_stop(head, "rest", head.position)
	await _ticks(14)
	_key(KEY_V)
	for i in 200:
		if trip.still >= trip.LOOK: break
		await physics_frame
	_key(KEY_B)
	await _ticks(6)

func _incoming() -> void:
	other = _grazer(771, B, "alpha", Vector3(3.65,0,0), west)
	east._target_stop(head, "trail", HERE + Vector3.RIGHT * 14)
	west._target_stop(other, "trail", HERE + Vector3.LEFT * 14)
	head._sense_remaining = 0.0
	head._visual_root.rotation.y = -PI * 0.5
	other._visual_root.rotation.y = PI * 0.5

func _journey(change: bool) -> void:
	await _start_walk()
	_expect(trip.joined and trip.route == east and east.visitor() == trip, "Original walk never started")
	if not trip.joined: return
	_incoming()
	var before: Dictionary = trip.book.data.duplicate(true)
	await _ticks(27)
	_expect(head.crossing != null and not trip.transfer.offered, "Leader never met or allowed an early change")
	_key(KEY_B)
	await _ticks(4)
	_expect(trip.route == east and west.visitor() == null and not east.guided(), "Premature reply transferred a route or gave an order")
	for i in 170:
		if trip.transfer.offered: break
		await physics_frame
	_expect(trip.transfer.offered and trip.panel().bearing.length() > 0.95 and trip.leader == head, "No timed directional invitation")
	observations[str(change)] = [trip.task, trip.hint, head._formation, other._formation]
	if change:
		trip.metres = 4.25
		var origin := walker.position
		state.set_simulation_speed(0.0)
		await _ticks(9)
		_expect(trip.transfer.offered and trip.route == east, "Paused invitation changed")
		state.set_simulation_speed(1.0)
		_key(KEY_B)
		await _ticks(5)
		_expect(trip.joined and trip.route == west and trip.leader == other and trip.group == B and trip.metres < 0.01, "Did not change leaders cleanly")
		_expect(east.visitor() == null and west.visitor() == trip and other.accepts_guest() and not head.accepts_guest(), "Two visitor owners")
		_expect(walker.position.distance_to(origin) < 0.4 and trip.book.data == before, "Switch granted progress or displaced the player")
		await _ticks(96)
		_expect(not trip.transfer.offered and trip.route == west, "One meeting enabled a loop")
	else:
		# An obstruction appears between displaying the invitation and accepting.
		var wall := _box(Vector3(2.6,3,0.5), HERE + Vector3(0,1.1,5.5))
		await _ticks(2)
		_key(KEY_B)
		await _ticks(4)
		_expect(trip.route == east and not trip.transfer.offered and west.visitor() == null and not east.guided(), "Occluded reply attached or rerouted the herd")
		wall.queue_free()
		await _ticks(18)
		other.queue_free()
		await _ticks(26)
		_expect(trip.joined and trip.route == east and not trip.transfer.offered, "Departed visitor broke original journey")
	_key(KEY_V)
	await _ticks(4)
	_expect(not trip.joined and east.visitor() == null and west.visitor() == null, "Leaving kept a reservation")
	await _clear()
