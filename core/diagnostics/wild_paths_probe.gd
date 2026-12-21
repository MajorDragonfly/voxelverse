extends "res://core/diagnostics/spherical_campaign_probe.gd"
## Start in the public book. Resolve one real flower circuit on the streamed
## sphere, moving the player by canonical addresses between physics ticks.
const Flock = preload("res://creatures/behavior/lightwing_flock.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Event = preload("res://core/campaign/game_event.gd")
var actor: CharacterBody3D
var field: Node
var paths: RefCounted

func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	var path: String = saves.create_slot("Wildpfade", 15838, Cube.MODE)
	await _open(path)
	if not _expect_world(): await _finish(); return
	if DisplayServer.get_name() == "headless":
		tree.root.content_scale_size = Vector2i.ZERO
		tree.root.size = Vector2i(1280,720)
		await tree.process_frame
	actor = tree.current_scene.player
	# This stationary fixture waits through several real call cooldowns.
	# Keep roaming predators from killing it mid-assertion. Recovery is
	# transient and the normal campaign never starts this probe.
	actor.recovery.stage = "protected"
	actor.recovery.remaining = 120.0
	field = actor.get_node_or_null("BehaviorController/WildPath")
	var book: Node = actor.find_child("PlayerProgression",true,false)
	paths = tree.root.get_node("ProgressionService").paths
	_expect(field != null and book != null and book.open_panel(), "Missing trail or development book.")
	if not failures.is_empty(): await _finish(); return
	book._trail_tab.pressed.emit()
	for i in 6: await tree.process_frame
	var start: Button = book.find_child("TrailStart",true,false)
	_expect(start != null and start.is_visible_in_tree() and tree.paused, "No usable start button in the paused book.")
	_expect(book._panel.position.y >= 0.0, "Opening the trail book exceeds the viewport. " + str(book._panel.get_global_rect()))
	if not failures.is_empty(): await _finish(); return
	start.pressed.emit()
	for i in 3: await tree.process_frame
	_expect(not tree.paused and paths.data.active, "Departing did not return to the creature.")
	await _until(func() -> bool: return field.positions.size()==4, "No flower circuit on loaded ground.")
	if not failures.is_empty(): await _finish(); return
	_expect(Cube.valid(paths.data.target,state.active_body_id), "Missing canonical address.")
	var guide: Button = actor.find_child("TrailGuide",true,false)
	await _until(func() -> bool: return guide != null and guide.visible and "m" in guide.text, "No active direction or distance.")
	var origin: Dictionary = paths.data.target.duplicate(true)
	var controller: Node = field.get_parent()
	_expect(controller.call_animal(true) and not controller.call_animal(true), "No guide or missing call cooldown.")
	_expect(field.flock != null and field.flock.flight == Flock.Flight.TRAIL, "Missing trail guide.")
	_expect(paths.data.target == origin and paths.data.step == 0, "A bearing completed a site.")
	if not failures.is_empty(): await _finish(); return
	await _place(0)
	await _until(func() -> bool: return field.trial != null and field.trial.stage=="circuit", "No pollen challenge.")
	_expect(field.flock != null and field.flock.flight == Flock.Flight.POLLEN, "Guide did not yield to the flower circuit.")
	if not failures.is_empty(): await _finish(); return
	var flock: Node = field.flock
	var t: float = flock.clock
	_expect(flock._bodies.instance_count == 3 and flock.get_child_count() == 2, "Unbounded pollinator batches.")
	_expect(book.open_panel(), "Cannot pause the pollinators.")
	for i in 4: await tree.process_frame
	_expect(flock.clock == t and flock.collected == 0, "Pollinators moved with the book open.")
	book.close_panel()
	# _place rebases the terrain at each address. Visit out of order, then
	# double back without collecting the same lightwing twice.
	var picked := 0
	for i in [3,1,2,0]:
		if not failures.is_empty(): break
		var previous: int = field.trial.cursor
		if i == 3:
			await _until(func() -> bool: return controller._call_left<=0.0,"Call did not recover near flowers.")
			var heading: Vector3 = (field.positions[3]-field.positions[0]).slide(actor.up_direction).normalized()
			var nearby := Space.address(actor,field.positions[0]+heading*3.1)
			nearby.height += 0.65
			actor.place(nearby,-heading)
			for j in 3: await tree.physics_frame
			_expect(not controller.call_animal(true), "Called a lightwing behind the camera.")
			actor.camera_pivot.rotation.y = PI
			_expect(field.trial.cursor==0 and controller.call_animal(true),"No pollinator answered a directed call.")
			actor.camera_pivot.rotation.y = 0.0
			# Input changes the trial immediately. Its flight follows in physics.
			for j in 2: await tree.physics_frame
		elif i == 1:
			await _far_call(controller)
			if not failures.is_empty(): await _finish(); return
		else:
			await _place(i)
		await _until(func() -> bool: return paths.data.step==1 or (field.trial != null and field.trial.cursor>previous), "Flower did not register %d."%i)
		if i != 0 and failures.is_empty():
			picked |= 1 << i
			_expect(field.flock == flock and flock.collected == picked, "Wrong pollinator joined after a rebase.")
			if i == 3:
				await _place(0)
				await _place(3)
				_expect(field.trial.cursor == 1 and flock.collected == 8, "Visited flower paid twice.")
	_expect(is_instance_valid(flock) and flock.flight == Flock.Flight.RELEASE, "Missing return flight.")
	_expect(paths.data.step==1 and paths.station()=="C", "No handoff to answered calls.")
	if failures.is_empty():
		_expect(book.open_panel(), "Cannot pause a running trail.")
		var before: float = paths.data.seconds
		for i in 5: await tree.process_frame
		_expect(before == paths.data.seconds, "Trail time advanced in a paused book.")
		book._trails._pause()
		book.close_panel()
		for i in 4: await tree.process_frame
		_expect(not paths.data.active and field.markers.is_empty() and paths.data.step==1, "Suspend lost progress or left a live marker.")
		_expect(saves.save_now(), "Trail save failed. "+saves.last_error)
	if failures.is_empty(): await _home_flight(controller)
	if failures.is_empty(): await _reunion(origin,book)
	await _finish()

func _far_call(controller: Node) -> void:
	# Eight metres beyond the petal is sixteen metres from the centre.
	# With no talent that asks for guidance. Far call should collect instead.
	await _until(func() -> bool: return controller._call_left<=0.0, "No second pollen call.")
	var outwards: Vector3 = (field.positions[1]-field.positions[0]).slide(actor.up_direction).normalized()
	var address := Space.address(actor,field.positions[1]+outwards*8.0)
	address.height += 1.4
	actor.place(address,-outwards)
	for j in 3: await tree.physics_frame
	_expect(field._metres>15.0 and field.call_guides() and field.flock.flight==Flock.Flight.TRAIL and field.trial.cursor==1, "Short call did not guide beyond the ring.")
	var progression := tree.root.get_node("ProgressionService")
	for i in 2:
		var event = state.campaign.next_event(Event.Kind.INTERACTION, "wildpath_ally_%d"%i, 0, "befriended")
		event.encounter_id = "meet_%d"%i
		event.behavior_context = {"target_relation":"neutral"}
		_expect(state.record_campaign_event(event), "Missing social event.")
	for id in ["creature.social.approach","creature.social.farcall"]:
		_expect(progression.purchase_behavior_node(id).ok, "Could not learn "+id)
	_expect(controller.call_animal(true) and field.trial.cursor==2, "Far call guided instead of gathering pollen beyond 15 m.")
	for j in 2: await tree.physics_frame
	_expect(field.flock.flight==Flock.Flight.POLLEN and field.flock.collected==10, "Guide did not rejoin the flower circuit.")

func _home_flight(controller: Node) -> void:
	var return_to: Dictionary = actor.location()
	var record: Dictionary = paths.data.duplicate(true)
	await _until(func() -> bool: return controller._call_left<=0.0, "Trail guide did not recover.")
	_expect(controller.call_animal(true), "No way back to the nest on a suspended path.")
	if not failures.is_empty(): return
	var nest: Node3D = tree.current_scene.get_node("Nest")
	_expect(field.flock != null and field.flock.flight==Flock.Flight.HOME, "Wrong guide after suspension.")
	if not failures.is_empty(): return
	await _until(func() -> bool: return field.flock.clock>2.0, "Home guide did not depart.")
	var lead: Vector3 = field.flock.global_position + field.flock.poses[0].origin
	var heading := (nest.global_position-actor.global_position).slide(actor.up_direction).normalized()
	_expect((lead-actor.global_position).dot(heading)>4.5, "Leader flew away from home.")
	var home := Space.address(actor,nest.global_position)
	home.height += 0.65
	actor.place(home)
	await _until(func() -> bool: return field.flock==null, "Flock did not leave after returning home.")
	_expect(paths.data==record, "Returning home changed the suspended trail.")
	await _until(func() -> bool: return controller._call_left<=0.0, "No call after returning home.")
	actor.place(return_to)
	for i in 3: await tree.physics_frame

func _reunion(origin: Dictionary, book: Node) -> void:
	# Enter the first finale via a saved fork, using the same tested patch.
	var fork: Dictionary = paths.defaults()
	fork.body = state.active_body_id
	fork.finished = 3
	paths.restore(fork)
	_expect(book.open_panel(), "Cannot revisit the fork.")
	var decision := book.find_child("TrailChoice0",true,false) as Button
	_expect(decision!=null, "Missing first choice.")
	if decision==null: return
	decision.pressed.emit()
	for i in 3: await tree.process_frame
	_expect(paths.data.active and paths.data.side==0, "Choice did not start a finale.")
	var finale: Dictionary = paths.data.duplicate(true)
	finale.step = paths.route(3,0).length()-1
	finale.target = origin
	paths.restore(finale)
	await _until(func() -> bool: return field.chicks.size()==3 and field.trial.stage=="circuit", "No chicks at the nest.")
	if not failures.is_empty(): return
	var controller: Node = field.get_parent()
	_expect(controller.call_animal() and field.trial.cursor==0, "Calling at a distance skipped a chick.")
	for i in 3:
		await _place(field.trial.goal())
		await _until(func() -> bool: return controller._call_left<=0.0, "Call did not recover.")
		_expect(controller.call_animal() and field.trial.cursor==i+1, "Nearby chick did not answer.")
		if not failures.is_empty(): return
	await _place(0)
	await _until(func() -> bool: return paths.data.finished==4, "No reunion at the nest.")
	_expect(paths.data.choices==[0] and paths.bonuses==[1,0,0,0] and field.chicks.is_empty(), "Missing gift or lingering flock.")
	_expect(state.current_phase==0 and not paths.data.active, "Chapter completion forced a transition.")

func _place(i: int) -> void:
	if i >= field.positions.size(): _expect(false, "Marker vanished."); return
	var target := Space.address(actor,field.positions[i])
	target.height += 0.65
	actor.place(target)
	await tree.physics_frame
	await tree.physics_frame

func _until(condition: Callable, message: String) -> void:
	var deadline: int = Time.get_ticks_msec()+18000
	while not condition.call() and Time.get_ticks_msec()<deadline: await tree.process_frame
	_expect(condition.call(),message)

func _finish() -> void:
	if is_instance_valid(actor): actor.recovery.end_protection()
	tree.paused = false
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("WILD_PATHS_WORLD_PASSED: sphere, book, HUD, lightwings, home flight, pollen circuit, pause, save, three chick calls and reunion.")
	await preload("res://core/runtime_shutdown.gd").finish(tree,0 if failures.is_empty() else 1)
