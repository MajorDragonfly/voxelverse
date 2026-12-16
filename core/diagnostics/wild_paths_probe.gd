extends "res://core/diagnostics/spherical_campaign_probe.gd"
## Start in the public book. Resolve one real flower circuit on the streamed
## sphere, moving the player by canonical addresses between physics ticks.
const Space = preload("res://world/surface/gameplay_space.gd")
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
	await _place(0)
	await _until(func() -> bool: return field.trial != null and field.trial.stage=="circuit", "No pollen challenge.")
	for i in [3,1,2,0]:
		if not failures.is_empty(): break
		var previous: int = field.trial.cursor
		await _place(i)
		await _until(func() -> bool: return paths.data.step==1 or (field.trial != null and field.trial.cursor>previous), "Flower did not register %d."%i)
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
	if failures.is_empty(): await _reunion(origin,book)
	await _finish()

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
	tree.paused = false
	for failure in failures: push_error(failure)
	if failures.is_empty(): print("WILD_PATHS_WORLD_PASSED: sphere, book, HUD, pollen circuit, pause, save, three chick calls and reunion.")
	await preload("res://core/runtime_shutdown.gd").finish(tree,0 if failures.is_empty() else 1)
