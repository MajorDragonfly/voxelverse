extends SceneTree
## Address and clearance invariants plus a journey entirely through player input.
const Model = preload("res://space/testflight/flight_model.gd")
const Clearance = preload("res://space/testflight/landing_clearance.gd")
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


func _catalog(model: RefCounted) -> void:
	var fresh := Model.new()
	var probe := Clearance.new()
	var seen := {}
	var kinds := {}
	var sea := 0
	for s in model.systems.size():
		for i in model.systems[s].worlds.size():
			var w: Dictionary=model.systems[s].worlds[i]
			var other: Dictionary=fresh.systems[s].worlds[i]
			_check(w.field.sites.size()==3 and w.field.sites==other.field.sites,"Reproducible addresses "+w.id)
			var local := {}
			for item: Dictionary in w.field.sites:
				_check(not seen.has(item.id) and not local.has(item.kind),"Distinct "+item.id)
				seen[item.id]=true
				local[item.kind]=true
				kinds[item.kind]=true
				if w.field.water(item.up): sea+=1
				_check(item.up.is_normalized() and item.landing.is_normalized(),"Unit directions")
				_check(probe.clearance(w,item.up)>12,"Protect landmark "+item.id)
				_check(probe.clearance(w,item.landing)==0,"Clear approach "+item.id)
				_check(absf(model.research.distance(w,item.landing,item)-18)<.12,"Walk from chart "+item.id)
				_check(w.field.reserved(item.up) and w.field.reserved(item.landing),"Clear vegetation "+item.id)
				_check(w.field.point(item.up)==item.base,"Same ground "+item.id)
			var first: Dictionary=w.field.sites[0]
			_check(not w.field.water(first.up) and model.research.distance(w,Vector3.UP,first)<55,"Walkable first stop "+w.id)
			_check(w.field.sites[2].up.y<0,"Far hemisphere "+w.id)
	_check(seen.size()==48 and model.research.total==48 and kinds.size()==6 and sea>0,"Full range")
	print("SIGNALS_CATALOG sites=",seen.size()," water=",sea," types=",kinds.size())

func _run() -> void:
	var saves:=root.get_node("SaveGameService")
	var count: int=saves.list_slots().size()
	change_scene_to_file("res://space/testflight/test_flight.tscn")
	await scene_changed
	flight=current_scene
	flight.set_physics_process(false)
	var m: RefCounted=flight.model
	var w: Dictionary=m.worlds[0]
	var r: RefCounted=m.research
	var first: Dictionary=w.field.sites[0]
	var second: Dictionary=w.field.sites[1]
	var third: Dictionary=w.field.sites[2]
	var book: Control=flight.hud.book
	_catalog(m)
	_key(KEY_R,true)
	_tick(102)
	_key(KEY_R,false)
	_check(r.target==first.id and r.records.is_empty() and m.mode=="pad","Ship pings without surveying")
	_tap(KEY_R)
	_check(r.target=="","Untrack")
	_tap(KEY_E)
	_key(KEY_R,true)
	_tick(104)
	_key(KEY_R,false)
	_check(r.target==first.id and r.progress==0 and r.records.is_empty(),"No remote scan")
	_key(KEY_W,true)
	_key(KEY_SHIFT,true)
	_tick(277)
	_key(KEY_W,false)
	_key(KEY_SHIFT,false)
	_tick(20)
	_check(r.in_reach(m)==first,"Direct path from outpost")
	_key(KEY_R,true)
	_tick(42)
	_check(r.progress>0.3 and r.records.is_empty() and flight.view.astronaut._rays.visible,"Instrument and partial scan")
	_key(KEY_R,false)
	_tick(2)
	_check(r.progress==0 and not flight.view.astronaut._rays.visible,"Release interrupts")
	_key(KEY_R,true)
	_tick(10)
	_tap(KEY_B)
	_tick(125)
	_key(KEY_R,false)
	_check(book.visible and r.progress==0 and r.records.is_empty(),"No progress while in journal")
	var before: Vector3=m.walk.up
	_key(KEY_W,true)
	_tick(25)
	_key(KEY_W,false)
	_tap(KEY_J)
	_tap(KEY_E)
	_tap(KEY_M)
	_check(before==m.walk.up and m.sector==0 and not flight.hud.chart.visible,"Modal blocks actions")
	_tap(KEY_LEFT)
	_check(book._buttons[0].disabled and book._page==15,"Remote page locked")
	_tap(KEY_RIGHT)
	_check(not book._buttons[0].disabled and book._page==0,"Local page actionable")
	_tap(KEY_ESCAPE)
	_key(KEY_R,true)
	_tick(215)
	_key(KEY_R,false)
	_check(r.records.has(first.id) and r.count(w)==1 and r.target=="" and r.progress==0,"Log once and clear target")
	_tap(KEY_B)
	book._buttons[1].pressed.emit()
	_check(not book.visible and r.target==second.id,"Track site from journal")
	_key(KEY_H,true)
	_tick(97)
	_key(KEY_H,false)
	_tap(KEY_E)
	_tick(3)
	_check(m.mode=="pad" and r.target==second.id,"Recall and board")
	_tap(KEY_L)
	_check(m.mode=="survey" and m.pin==second.landing and w.site==Vector3.UP,"Optional pin without moving ship")
	_check(m.chart_landing(third.up)==third.landing,"Chart avoids a physical landmark")
	_tap(KEY_ESCAPE)
	_check(m.mode=="pad" and w.site==Vector3.UP,"Cancel chart keeps position")
	_tap(KEY_L)
	_tap(KEY_ENTER)
	_tick(1100)
	_check(m.mode=="pad" and w.site==second.landing and r.records.size()==1,"Land beside signal")
	_tap(KEY_E)
	_key(KEY_W,true)
	_tick(95)
	_key(KEY_W,false)
	_key(KEY_R,true)
	_tick(107)
	_key(KEY_R,false)
	_check(r.records.has(second.id) and r.count(w)==2,"Second discovery")
	_key(KEY_H,true)
	_tick(99)
	_key(KEY_H,false)
	_tap(KEY_E)
	_tap(KEY_J)
	_tick(660)
	_check(m.sector==1 and r.records.size()==2 and r.count(m.worlds[m.local])==0,"No cross-world credit")
	_tap(KEY_H)
	_tick(246)
	_check(m.sector==0 and r.count(w)==2 and w.site==second.landing,"Return retains observations")
	_tap(KEY_R)
	_tap(KEY_L)
	_check(m.pin==third.landing and r.target==third.id,"Far-side address")
	_tap(KEY_ENTER)
	_tick(1280)
	_check(m.mode=="pad" and w.site==third.landing and w.field.water(w.site),"Reef landing")
	_tap(KEY_E)
	_key(KEY_W,true)
	_tick(169)
	_key(KEY_W,false)
	_key(KEY_R,true)
	_tick(111)
	_key(KEY_R,false)
	_check(m.walk.wet and r.count(w)==3 and r.records.size()==3,"Survey while swimming")
	_tap(KEY_ESCAPE)
	flight.hud.find_child("ReturnToTitle",true,false).pressed.emit()
	await scene_changed
	current_scene.find_child("TestFlight",true,false).pressed.emit()
	await scene_changed
	for i in 6: await process_frame
	_check(current_scene.model.research.records.is_empty(),"Fresh flight starts empty")
	_check(not saves.session_active and count==saves.list_slots().size(),"No campaign slot created")
	print("SIGNALS_PASSED ",failures.is_empty()," checks=",checks," errors=",failures)
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)
