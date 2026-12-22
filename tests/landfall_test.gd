extends SceneTree
## Full controls and surface tests use the same test range as the title entry.
const Model = preload("res://space/testflight/flight_model.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
var flight: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, what: String) -> void:
	checks+=1
	if not ok:
		failures.append(what)
		push_error(what)

func _key(k: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode=k
	event.keycode=k
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(k: Key) -> void:
	_key(k,true)
	_key(k,false)

func _click(button: MouseButton, at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index=button
	e.position=at
	e.pressed=down
	root.push_input(e,true)

func _tick(frames: int) -> void:
	for i in frames: flight._physics_process(1./60)

func _arrive(m: RefCounted, mode: String) -> void:
	for j in 2400:
		if m.mode==mode: return
		if m==flight.model: _tick(1)
		else: m.advance(1./60)
	_check(false,"Timeout approaching "+mode)

func _run() -> void:
	var saves := root.get_node("SaveGameService")
	var count: int = saves.list_slots().size()
	change_scene_to_file("res://space/testflight/test_flight.tscn")
	await scene_changed
	flight=current_scene
	flight.set_physics_process(false)
	var m: RefCounted=flight.model
	var w: Dictionary=m.worlds[0]
	_check(w.radius>=12000.0,"Haven has room to explore")
	var start: Vector3=m.pos
	_tap(KEY_L)
	_tick(6)
	_check(m.mode=="survey" and not flight.view.ship.visible,"Surface selector from rest")
	var center: Vector2=flight.hud.size*0.5
	_click(MOUSE_BUTTON_LEFT,center,true)
	var drag := InputEventMouseMotion.new()
	drag.position=center+Vector2(310,142)
	root.push_input(drag,true)
	_click(MOUSE_BUTTON_LEFT,drag.position,false)
	_check(m.pin.distance_to(Vector3.UP)>0.5,"Drag turns the actual globe")
	var zoom: float=flight.view.zoom
	_click(MOUSE_BUTTON_WHEEL_UP,center,true)
	_check(flight.view.zoom<zoom,"Wheel changes orbital zoom")
	_tap(KEY_ESCAPE)
	_check(m.pos==start and m.mode=="pad" and w.site==Vector3.UP,"Escape discards the preview")
	_tap(KEY_SPACE)
	_arrive(m,"pilot")
	_tap(KEY_L)
	# Use a ground position, not a fraction of screen width. In the
	# headless square viewport that fraction would be out in the water.
	var shore := Vector3(-0.037933,0.991625,-0.123452).normalized()
	var at: Vector2=flight.view.camera.unproject_position(w.center+w.field.point(shore))
	_click(MOUSE_BUTTON_LEFT,at,true)
	_click(MOUSE_BUTTON_LEFT,at,false)
	var pin: Vector3=m.pin
	_check(pin.distance_to(shore)*w.radius<0.25 and not w.field.water(pin),"Wanted coast within a quarter metre")
	var lens: Camera3D=flight.view.camera
	var marker: Vector2=lens.unproject_position(w.center+w.field.point(pin))
	_check(marker.distance_to(at)<1.1 and pin.distance_to(Vector3.UP)*w.radius>750,"Projected pin is the clicked off-station location")
	_click(MOUSE_BUTTON_LEFT,Vector2.ZERO,true)
	_click(MOUSE_BUTTON_LEFT,Vector2.ZERO,false)
	_check(m.pin==pin,"A click on empty space leaves the choice intact")
	_tap(KEY_L)
	_arrive(m,"pad")
	_check(w.site==pin and m.pos.distance_to(w.field.point(pin,0.905))<0.03,"Touchdown at the selected coordinates")
	var parked: Vector3=m.pos
	_tap(KEY_E)
	_tick(5)
	_check(m.mode=="walk" and flight.view.astronaut.visible and m.walk.can_board(),"Exit next to ship")
	_tap(KEY_SPACE)
	_tick(8)
	_check(m.walk.lift>0.2,"Jump leaves solid ground")
	_key(KEY_W,true)
	_key(KEY_SHIFT,true)
	_tick(140)
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	_tick(18)
	_check(not m.walk.can_board() and m.walk.distance()>8 and m.pos==parked,"Vessel remains parked")
	_tap(KEY_E)
	_tap(KEY_J)
	_tap(KEY_L)
	_check(m.mode=="walk" and m.sector==0,"No remote board, jump or launch")
	var foot: Vector3=m.walk.foot
	_tap(KEY_M)
	_key(KEY_W,true)
	_tick(35)
	_key(KEY_W,false)
	_check(m.walk.foot==foot and flight.hud.chart.visible,"Chart freezes walker")
	_tap(KEY_M)
	_key(KEY_H,true)
	_tick(33)
	_key(KEY_H,false)
	_tick(2)
	_check(not m.walk.can_board() and m.walk.recall==0,"Short recall cancels")
	_key(KEY_H,true)
	_tick(87)
	_key(KEY_H,false)
	_check(m.walk.can_board() and m.pos==parked,"Return to the exact parked ship")
	_tap(KEY_E)
	_tap(KEY_J)
	_arrive(m,"pilot")
	_check(m.sector==1 and m.jumps==1,"Take off from new site and leave system")
	_tap(KEY_H)
	_arrive(m,"pilot")
	_tap(KEY_L)
	_tap(KEY_ENTER)
	_arrive(m,"pad")
	_check(m.worlds[m.local].site==pin and m.pos.distance_to(parked)<0.02,"Stored landing survives a round trip")
	_check(not saves.session_active and count==saves.list_slots().size(),"No campaign slot created")
	_model_routes()
	_tap(KEY_ESCAPE)
	flight.hud.find_child("ReturnToTitle",true,false).pressed.emit()
	await scene_changed
	print("LANDFALL_PASSED ",failures.is_empty()," checks=",checks," errors=",failures)
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _model_routes() -> void:
	var model := Model.new()
	var rng := RandomNumberGenerator.new()
	rng.seed=1234
	var wet := 0
	var dry := 0
	var axes := [Vector3.DOWN,Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD,
		Vector3.UP,Vector3(1,-1,1).normalized(),Vector3(1,-1,-1).normalized()]
	for n in 48:
		var s := floori(n/4.0)%4
		var b := n%4
		if model.sector==s and model.local==b: model.launch()
		else: model.travel(s,b)
		_arrive(model,"pilot")
		var d := Vector3(rng.randf_range(-1,1),rng.randf_range(-1,1),rng.randf_range(-1,1)).normalized()
		if n<axes.size(): d=axes[n]
		_check(model.land(d),"Select direction")
		_arrive(model,"pad")
		var body := model.worlds[b]
		var point: Vector3=body.center+body.field.point(d,0.905)
		_check(model.pos.distance_to(point)<0.04 and model.axis.y.dot(d)>0.999,"Anchored to local up including underside")
		model.board()
		var walk: RefCounted=model.walk
		if walk.wet: wet+=1
		else: dry+=1
		for i in 240: walk.move(1./60,Vector2.ZERO,1.0,true,Vector2.ZERO,false)
		_check(walk.distance()>11.0 and absf(walk.foot.length()-body.radius-body.field.height(walk.up))<0.012,"Walk or swim on the same field")
		_check(walk.up.dot(walk.frame.y)>0.999 and not model.board(),"Local frame follows the sphere")
		walk.teleport_to_ship()
		_check(model.board(),"Reboard on every terrain")
	_check(wet>0 and dry>0 and model.stamps.size()==16,"Water, land, moons and all systems")
	# Cross several seams in a continuous long walk without recentering.
	var w := model.worlds[model.local]
	model.walk.begin(w.field,Vector3.UP,Cube.frame(Vector3.UP))
	for i in 28000:
		model.walk.move(0.16,Vector2.ZERO,1.0,true,Vector2.ZERO,false)
	_check(model.walk.distance()>10000 and model.walk.foot.is_finite(),"Expedition beyond the initial region")
	print("LANDFALL ROUTES wet=",wet," dry=",dry," long walk=",model.walk.distance())
