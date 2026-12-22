extends SceneTree
## The title path and the chart use real controls. Only elapsed flight time
## is advanced explicitly, so the complete round trip fits in a CI test.
const Model = preload("res://space/testflight/flight_model.gd")
const TITLE := "res://ui/frontend/main_menu.tscn"
var failures: Array[String] = []
var flight: Node
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error(message)

func _key(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = k
	event.keycode = k
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(k: Key) -> void:
	_key(k,true)
	_key(k,false)

func _step(count: int) -> void:
	for i in count:
		flight._physics_process(1.0/60.0)

func _wait_for(state: String) -> void:
	for i in 1800:
		if flight.model.mode == state: return
		_step(1)
	_expect(false,"Timed out waiting for %s at %s" % [state,flight.model.pos])

func _run() -> void:
	var saves := root.get_node("SaveGameService")
	root.get_node("SessionFlow").enter_frontend()
	var original: String = saves.create_slot("Before flight", 10435)
	var before := FileAccess.get_file_as_bytes(original)
	var count: int = saves.list_slots().size()
	_expect(before.size() > 0,"Real save fixture")
	change_scene_to_file(TITLE)
	await scene_changed
	var start := current_scene.find_child("TestFlight",true,false) as Button
	_expect(start != null and start.is_visible_in_tree() and not start.disabled,"Title offers flight without progression")
	start.pressed.emit()
	await scene_changed
	flight = current_scene
	flight.set_physics_process(false)
	var m: RefCounted = flight.model
	_expect(not saves.session_active and not saves.autosave_enabled,"No campaign running during flight")
	_expect(m.mode=="pad" and m.worlds[m.local].id=="m1:haven" and m.pos==m.pad(0),"Start on Haven pad")
	_tap(KEY_SPACE)
	_step(274)
	_expect(m.mode=="ascend" and m.height(0)>60.0 and flight.view.air<0.2,"Atmosphere fades with height")
	_wait_for("pilot")
	var old: Vector3 = m.pos
	_key(KEY_W,true)
	_key(KEY_D,true)
	_key(KEY_SHIFT,true)
	_step(65)
	_key(KEY_D,false)
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	_expect(m.yaw > 1.0 and m.pos.distance_to(old)>40.0 and m.velocity.length()>86.0,"Turn and boost with real keys")
	_key(KEY_X,true)
	_step(50)
	_key(KEY_X,false)
	_expect(m.velocity.is_zero_approx(),"Brake")
	var angle: float = m.yaw
	var elevation: float = m.pitch
	m.advance(1.0/60,Vector2.ZERO,0,0,false,false,Vector2(-0.2,-0.12))
	_expect(m.yaw<angle and m.pitch>elevation and m.bank>0,"Mouse steers, pitches and banks ship")
	_tap(KEY_F)
	_step(45)
	_expect(m.mode=="course" and m.pos.distance_to(m.approach(1))>150.0,"Travel crosses space")
	_tap(KEY_M)
	old = m.pos
	_step(30)
	_expect(flight.hud.chart.visible and m.pos==old and flight.view.engine.stream_paused,"Chart freezes ship and engine")
	_tap(KEY_ESCAPE)
	_tap(KEY_X)
	_expect(m.mode=="pilot" and not flight.hud.chart.visible,"Resume and cancel course")
	_tap(KEY_F)
	_wait_for("pilot")
	_expect(m.local==1 and m.pos==m.approach(1) and m.jumps==0,"Interplanetary approach")
	_tap(KEY_L)
	_expect(m.mode=="survey","Landing offer opens the local globe")
	_tap(KEY_ENTER)
	_wait_for("pad")
	_expect(m.pos==m.pad(1) and m.stamps.has("m1:ember"),"Touchdown")
	_tap(KEY_J)
	_wait_for("jump")
	_step(80)
	_expect(m.sector==0 and m.jumps==0,"System swap has a lead-in")
	_step(31)
	_expect(m.sector==1 and m.jumps==1 and flight.view._sector==1,"Exactly one rendered system swap")
	_wait_for("pilot")
	_tap(KEY_M)
	await process_frame
	flight.hud.find_child("System2",true,false).pressed.emit()
	flight.hud.find_child("Destination2",true,false).pressed.emit()
	_wait_for("pilot")
	_expect(m.sector==2 and m.local==2 and m.worlds[2].kind=="moon","Chart chooses a moon in a different system")
	_tap(KEY_L)
	_expect(m.mode=="survey","Landing offer opens the local globe")
	_tap(KEY_ENTER)
	_wait_for("pad")
	_tap(KEY_H)
	_wait_for("pilot")
	_tap(KEY_L)
	_expect(m.mode=="survey","Landing offer opens the local globe")
	_tap(KEY_ENTER)
	_wait_for("pad")
	_expect(m.worlds[m.local].id=="m1:haven" and m.pos==m.pad(0) and m.jumps==3,"Return home")
	_tap(KEY_ESCAPE)
	flight.hud.find_child("ReturnToTitle",true,false).pressed.emit()
	await scene_changed
	_expect(current_scene.scene_file_path==TITLE and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"Back to title")
	_expect(saves.list_slots().size()==count and FileAccess.get_file_as_bytes(original)==before,"Existing slot unchanged and no test save")
	for hz: int in [30,60,120]:
		_all_sites(1.0/hz)
	_clearance()
	print("TEST_FLIGHT_PASSED ",failures.is_empty()," checks=",checks," errors=",failures)
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _settle(m: RefCounted, dt: float, state: String) -> void:
	for frame in ceili(32.0/dt):
		m.advance(dt)
		if m.mode==state: return
	_expect(false,"No arrival at %s in %s" % [m.route_label(),state])

func _all_sites(dt: float) -> void:
	var m := Model.new()
	_expect(m.systems.size()==4 and not m.travel(-1,1) and not m.travel(0,4),"Reachable range and bounds")
	for s in m.systems.size():
		for w in m.systems[s].worlds.size():
			# Visit each system in turn, ending back in Solis.
			var arrival := (s+1)%m.systems.size()
			_expect(m.travel(arrival,w),"Select valid destination")
			_settle(m,dt,"pilot")
			_expect(m.sector==arrival and m.local==w and m.pos==m.approach(w),"Correct approach and system")
			_expect(m.land(),"Begin landing")
			_settle(m,dt,"pad")
			_expect(m.pos==m.pad(w) and m.velocity.is_zero_approx(),"Stopped on requested surface")
	_expect(m.jumps==4 and m.stamps.size()==16,"Sixteen unique landing sites")

func _clearance() -> void:
	var m := Model.new()
	m.launch()
	m.travel(2,2)
	m.cancel()
	_settle(m,1.0/60.0,"pilot")
	_expect(m.sector==0,"Cancel queued jump during launch")
	m.pos = Vector3.DOWN * (m.worlds[0].radius+15.0)
	m.velocity = Vector3.UP*228.0
	for i in 20: m.advance(1.0/60.0)
	_expect(m.safety>0 and m.height(0)>=m.FLOOR-0.01,"No penetration on far side")
	m.travel(0,0)
	_settle(m,1.0/60.0,"pilot")
	_expect(m.pos==m.approach(0),"Route avoids planet from below")
	m.pos=Vector3.RIGHT*(m.BORDER-1.0)
	m.velocity=Vector3.RIGHT*152.0
	m.advance(1.0/30.0)
	_expect(m.pos.length()<=m.BORDER+0.01 and not m.land(),"Boundary and distant landing guard")
