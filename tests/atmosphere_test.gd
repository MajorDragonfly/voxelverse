extends SceneTree
## No chart or chosen anchor on the approach. Real flight inputs and radial
## dynamics are driven separately to cover both interaction and geometry.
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

func _tick(frames: int) -> void:
	for i in frames: flight._physics_process(1./60)

func _run() -> void:
	var saves:=root.get_node("SaveGameService")
	var count: int=saves.list_slots().size()
	change_scene_to_file("res://space/testflight/test_flight.tscn")
	await scene_changed
	flight=current_scene
	flight.set_physics_process(false)
	var m: RefCounted=flight.model
	var w: Dictionary=m.worlds[0]
	var ship: Node3D=flight.view.ship
	_tap(KEY_SPACE)
	_tick(448)
	_check(m.mode=="pilot" and m.height(0)>3200 and flight.view.air==0.0,"Get to open space")
	_key(KEY_W,true)
	# Headless has no captured pointer. Exercise the physical yaw key.
	for i in 590:
		if i==40: _key(KEY_A,true)
		if i==45: _key(KEY_A,false)
		_tick(1)
		if i in [125,210,405,589]:
			_check(m.mode=="pilot" and w.site==Vector3.UP and not flight.hud.chart.visible,"No picker, no reserved site")
		if i==125:
			_check(m.helm.heat>0.1 and flight.view.entry.hot.visible,"Air friction during entry")
	_key(KEY_W,false)
	_key(KEY_X,true)
	_tick(18)
	_key(KEY_X,false)
	_check(m.pos.x<-100 and m.height(0)<40 and m.height(0)>1 and m.velocity.length()<0.01,"Steer off-axis and brake over a clearing")
	_check(flight.view.air>0.95 and ship.gear.visible,"Air and gear respond before touchdown")
	_key(KEY_CTRL,true)
	_tick(29)
	_key(KEY_CTRL,false)
	_tick(3)
	var caught: Vector3=m.pos
	_tick(40)
	_check(m.mode=="pilot" and m.pos.distance_to(caught)<0.03 and w.site==Vector3.UP,"Release descent above the ground")
	_key(KEY_SPACE,true)
	_tick(36)
	_key(KEY_SPACE,false)
	_key(KEY_X,true)
	_tick(20)
	_key(KEY_X,false)
	_check(m.mode=="pilot" and m.pos.length()>caught.length()+2.0,"Go around without a forced landing")
	_tap(KEY_M)
	var stop: Vector3=m.pos
	_key(KEY_CTRL,true)
	_tick(30)
	_key(KEY_CTRL,false)
	_check(m.pos==stop and flight.hud.chart.visible and flight.view.entry._wind.stream_paused,"Menu freezes approach and wind")
	_tap(KEY_ESCAPE)
	var intended: Vector3=m.pos.normalized()
	var heading: Vector3=m.forward().slide(intended).normalized()
	_key(KEY_CTRL,true)
	for j in 470:
		_tick(1)
		if m.mode!="pilot": break
	_key(KEY_CTRL,false)
	_check(m.mode=="pad" and m.pos==m.pad(0) and m.velocity==Vector3.ZERO,"Contact ends only the manual flight")
	_check(w.site.distance_to(intended)*w.radius<0.25 and m.forward().dot(heading)>0.995,"Heading and footprint match the pilot's last hover")
	_check(ship.gear.visible and not ship.floats.visible,"Dry landing struts")
	var parked: Vector3=m.pos
	_tap(KEY_E)
	_tick(4)
	_check(m.mode=="walk" and m.walk.can_board() and m.pos==parked,"Step out next to the newly parked vessel")
	_tap(KEY_E)
	_key(KEY_SPACE,true)
	_tick(83)
	_key(KEY_SPACE,false)
	_tick(25)
	_check(m.mode=="pilot" and m.height(0)>3 and m.height(0)<60,"Hold space for controlled low takeoff")
	_key(KEY_CTRL,true)
	_tick(370)
	_key(KEY_CTRL,false)
	_check(m.mode=="pad" and m.pos.distance_to(parked)<0.7,"Touch down again after vertical takeoff")
	_tap(KEY_J)
	_tick(640)
	_check(m.mode=="pilot" and m.sector==1,"Jump remains available")
	_tap(KEY_H)
	_tick(235)
	_check(m.sector==0 and m.pos==m.approach(0) and w.site.distance_to(intended)*w.radius<0.8,"Round trip remembers manual touchdown")
	_tap(KEY_L)
	_check(m.mode=="survey","Landing assist still optional")
	_tap(KEY_ESCAPE)
	_check(m.mode=="pilot","Cancel assist")
	_check(not saves.session_active and count==saves.list_slots().size(),"No campaign slot created")
	_model_routes()
	_tap(KEY_ESCAPE)
	flight.hud.find_child("ReturnToTitle",true,false).pressed.emit()
	await scene_changed
	# Exit with a running wind loop, as when closing the window in flight.
	_check(current_scene.has_method("_start_flight"),"Back at title")
	current_scene.find_child("TestFlight",true,false).pressed.emit()
	await scene_changed
	for i in 12: await process_frame
	_check(current_scene.view.entry._wind.playing,"Wind channel active on new flight")
	print("ATMOSPHERE_PASSED ",failures.is_empty()," checks=",checks," errors=",failures)
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _model_routes() -> void:
	var m:=Model.new()
	var wet:=0
	var dry:=0
	var obstacles:=0
	var axes: Array[Vector3]=[Vector3.DOWN,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,
		Vector3(1,-1,1).normalized(),Vector3(-1,1,1).normalized(),Vector3.UP]
	var rng:=RandomNumberGenerator.new()
	rng.seed=7436
	for n in 48:
		var dt: float=1.0/[30.0,60.0,120.0][floori(n/16.0)]
		m.sector=floori(n/4.0)%4
		m.worlds=m.systems[m.sector].worlds
		m.local=n%4
		m.target=(m.local+1)%4
		var w:=m.worlds[m.local]
		var up:=axes[n] if n<axes.size() else Vector3(rng.randfn(),rng.randfn(),rng.randfn()).normalized()
		# Find a clear start for the vertical test. Obstructed samples
		# must hold above the object, without modifying the saved site.
		for tries in 32:
			m.pos=w.center+w.field.point(up,28.0)
			m.mode="pilot"
			m.velocity=Vector3.ZERO
			m.axis=Cube.frame(up)
			m.pitch=0
			m.yaw=0
			var last: Vector3=w.site
			m.advance(dt)
			if not m.helm.blocked: break
			for i in roundi(6.0/dt): m.advance(dt,Vector2.ZERO,0,-1)
			_check(m.mode=="pilot" and m.helm.blocked and w.site==last and m.height(m.local)>1.0,"Blocked by a real prop")
			obstacles+=1
			up=(up+m.axis.x*(18.0/w.radius)).normalized()
		m.pos=w.center+w.field.point(up,w.radius*.32)
		m.velocity=-up*700
		var valid:=true
		var heat:=0.0
		for i in ceili(19.0/dt):
			m.advance(dt,Vector2.ZERO,0,-1)
			heat=maxf(heat,m.helm.heat)
			valid=valid and m.mode in ["pilot","pad"] and m.height(m.local)>.84 and m.axis.is_finite()
			if m.mode=="pad": break
		_check(valid and m.mode=="pad" and m.pos.is_equal_approx(m.pad(m.local)),"Manual contact on body %s at %s Hz" % [w.id,roundi(1.0/dt)])
		_check(w.site.distance_to(up)*w.radius<0.65 and m.axis.y.dot(up)>.999,"Radial descent over poles and seams")
		if w.kind=="moon": _check(heat==0,"Airless moon")
		if w.field.water(up): wet+=1
		else: dry+=1
		_check(m.board() and m.walk.can_board() and m.walk.wet==w.field.water(m.walk.up) and m.board(),"Exit and reboard at the local surface")
	_check(wet>0 and dry>0 and obstacles>0 and m.stamps.size()==16,"Water, land and obstructed approaches in all systems")
	print("ATMOSPHERE_ROUTES wet=",wet," dry=",dry," blocked=",obstacles)
