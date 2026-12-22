extends Node3D
## The title entry remains a disposable range. A running campaign uses the same
## flight controls around its own deterministic catalog and lands through the
## existing body-transfer transaction.
const Flight = preload("res://space/testflight/flight_model.gd")
const FlightView = preload("res://space/testflight/flight_view.gd")
const FlightHUD = preload("res://space/testflight/flight_hud.gd")
var model: RefCounted
var view := FlightView.new()
var hud := FlightHUD.new()
var _mouse := Vector2.ZERO
var _leaving := false
var _drag := Vector2.ZERO
var _grab := false
var _moved := false
var _last_beat := 0
var _campaign_mode := false

func _enter_tree() -> void:
	var saves := get_node("/root/SaveGameService")
	_campaign_mode = saves.session_active and not saves._body_transfer.is_empty()
	if _campaign_mode:
		var state := get_node("/root/GameState")
		var contract: Dictionary = state.campaign.ensure_space_catalog(state.system_seed, state.active_body_id)
		model = Flight.new(contract, state.get_current_body_record(), state.campaign.body_record(str(contract.home_body_id)))
	else:
		get_node("/root/SessionFlow").enter_frontend()
		model = Flight.new()

func _ready() -> void:
	add_child(view)
	# Stop the looping stream before the mixer drains on window close.
	get_node("/root/AudioManager").tree_exiting.connect(view.engine.stop)
	get_node("/root/AudioManager").tree_exiting.connect(view.entry.stop)
	view.frame(model, 1.0 / 60.0)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.setup(model, view.camera)
	hud.resume.connect(_toggle_chart)
	hud.return_to_title.connect(_leave)
	hud.destination.connect(_route)
	hud.book.close.connect(_toggle_book)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if "--test-flight" in OS.get_cmdline_user_args():
		print("TEST_FLIGHT_READY ", model.worlds[model.local].id, " systems=", model.systems.size())

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _leave() -> void:
	if _leaving: return
	_leaving = true
	if _campaign_mode:
		if not get_node("/root/SessionFlow").cancel_campaign_flight_to_title() and is_inside_tree():
			_leaving = false
		return
	view.engine.stop()
	view.entry.stop()
	get_tree().change_scene_to_file("res://ui/frontend/main_menu.tscn")


func _land_campaign() -> void:
	if not _leaving or not _campaign_mode or model.mode != "pad": return
	get_node("/root/SessionFlow").request_campaign_flight_landing(model.campaign_destination(), self)


func campaign_landing_failed() -> void:
	if is_inside_tree(): _leaving = false


func _request_campaign_landing() -> void:
	if _leaving or not _campaign_mode or model.mode != "pad": return
	_leaving = true
	get_viewport().set_input_as_handled()
	call_deferred("_land_campaign")

func _toggle_book() -> void:
	_mouse=Vector2.ZERO
	model.research.reset_reading()
	if hud.book.visible:
		hud.book.hide()
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	else:
		hud.book.open()
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	view.engine.stream_paused=hud.book.visible or model.mode=="walk"
	view.entry.pause(view.engine.stream_paused)
	hud.queue_redraw()

func _toggle_chart() -> void:
	model.research.reset_reading()
	_mouse = Vector2.ZERO
	if hud.chart.visible:
		hud.chart.hide()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		hud.open_chart()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	view.engine.stream_paused = hud.chart.visible or model.mode=="walk"
	view.entry.pause(view.engine.stream_paused)
	hud.queue_redraw()

func _route(system: int, index: int) -> void:
	if not model.travel(system, index): return
	if hud.chart.visible: _toggle_chart()

func _pick_site() -> void:
	if not model.survey():
		if model.mode=="pilot": hud.far_from_port()
		return
	_grab = false
	_mouse = Vector2.ZERO
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	view.frame(model,0.0)
	hud.queue_redraw()

func _close_picker(land: bool) -> void:
	if land: model.confirm()
	else: model.cancel()
	_grab=false
	_mouse=Vector2.ZERO
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	view.frame(model,0.0)
	hud.queue_redraw()

func _survey_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode if event.physical_keycode else event.keycode:
			KEY_L,KEY_ENTER,KEY_KP_ENTER: _close_picker(true)
			KEY_ESCAPE,KEY_X,KEY_M: _close_picker(false)
			KEY_EQUAL,KEY_KP_ADD: view.magnify(0.7,model)
			KEY_MINUS,KEY_KP_SUBTRACT: view.magnify(1.43,model)
			_: return
	elif event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			if event.pressed:
				_grab=true
				_drag=event.position
				_moved=false
			else:
				if _grab and not _moved and event.button_index==MOUSE_BUTTON_LEFT:
					view.select_pixel(model,event.position)
				_grab=false
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			view.magnify(0.70 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.43,model)
	elif event is InputEventMouseMotion and _grab:
		if not _moved and _drag.distance_to(event.position)<3.0: return
		_moved=true
		view.rotate_globe(event.position-_drag)
		_drag=event.position
		model.pin=view.chart_basis.y
	else: return
	if model.mode=="survey": view.frame(model,0.0)
	hud.queue_redraw()
	get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if _leaving or get_tree().paused or get_node("/root/DisplaySettings").is_menu_open(): return
	if hud.book.visible:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode if event.physical_keycode else event.keycode:
				KEY_B,KEY_ESCAPE: _toggle_book()
				KEY_A,KEY_LEFT: hud.book.change(-1)
				KEY_D,KEY_RIGHT: hud.book.change(1)
				_: return
			get_viewport().set_input_as_handled()
		return
	if model.mode=="survey":
		_survey_input(event)
		return
	if event is InputEventMouseMotion:
		if model.mode in ["pilot","walk"] and not hud.chart.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse += get_node("/root/DisplaySettings").camera_motion(event.screen_relative, 0.0025)
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if key in [KEY_ESCAPE, KEY_M]:
		_toggle_chart()
	elif hud.chart.visible:
		return
	elif key==KEY_B and model.mode in ["pad","pilot","walk"]:
		_toggle_book()
	elif key==KEY_R:
		model.research.ping(model)
	elif key==KEY_E:
		model.research.reset_reading()
		if _campaign_mode and model.mode=="pad":
			_mouse=Vector2.ZERO
			_request_campaign_landing()
			return
		elif not model.board() and model.mode=="walk": hud.need_ship()
		else: _last_beat=0
		_mouse=Vector2.ZERO
	elif model.mode=="walk":
		if key==KEY_SPACE: model.walk.jump()
		else: return
	else:
		match key:
			KEY_SPACE: model.launch()
			KEY_TAB: model.select_next()
			KEY_X: model.cancel()
			KEY_F:
				if model.mode == "pilot" and model.target == model.local and model.near_port():
					_pick_site()
				else:
					_route(model.sector, model.target)
			KEY_J: _route((model.sector + 1) % model.systems.size(), 0)
			KEY_H: _route(model.home_sector, model.home_local)
			KEY_L: _pick_site()
			_: return
	get_viewport().set_input_as_handled()

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _physics_process(dt: float) -> void:
	if _leaving or hud.chart.visible or hud.book.visible: return
	var stick := Vector2(clampf(_key(KEY_D)-_key(KEY_A)+_key(KEY_RIGHT)-_key(KEY_LEFT),-1,1),
		_key(KEY_UP)-_key(KEY_DOWN))
	var thrust := _key(KEY_W)-_key(KEY_S)
	if model.mode=="survey":
		if stick!=Vector2.ZERO:
			view.rotate_globe(Vector2(-stick.x,-stick.y)*dt*374)
			model.pin=view.chart_basis.y
			view.frame(model,dt)
			hud.tick(dt)
		return
	if model.mode=="walk":
		_mouse.x+=(_key(KEY_RIGHT)-_key(KEY_LEFT))*dt*2.1
		model.walk.move(dt,Vector2(_key(KEY_D)-_key(KEY_A),stick.y),thrust,
			Input.is_physical_key_pressed(KEY_SHIFT),_mouse,Input.is_physical_key_pressed(KEY_H))
		var first: bool = model.research.progress == 0
		if model.research.step(model,dt,Input.is_physical_key_pressed(KEY_R)):
			get_node("/root/AudioManager").play_ui(&"discovery")
		elif first and model.research.progress>0:
			get_node("/root/AudioManager").play_ui(&"scan_acquire")
		_footfalls()
		_mouse=Vector2.ZERO
		view.frame(model,dt)
		hud.tick(dt)
		return
	var lift := _key(KEY_SPACE)-_key(KEY_CTRL)
	var brake := Input.is_physical_key_pressed(KEY_X)
	if model.mode == "course" and (brake or thrust or stick or lift):
		model.cancel()
	var piloting: bool = model.mode == "pilot"
	model.research.step(model,dt,false)
	model.advance(dt, stick, thrust, lift, Input.is_physical_key_pressed(KEY_SHIFT), brake, _mouse)
	if piloting and model.mode=="pad":
		var w: Dictionary = model.worlds[model.local]
		var contact:=&"water_surface" if w.field.water(w.site) else &"land"
		get_node("/root/AudioManager").play_world(contact,model.pos,-2.0,0.82,view.ship.get_instance_id())
	_mouse = Vector2.ZERO
	view.look_back = Input.is_physical_key_pressed(KEY_C)
	view.frame(model, dt)
	hud.tick(dt)

func _footfalls() -> void:
	var w: RefCounted = model.walk
	var beat := floori(w.stride / (TAU if w.wet else PI))
	if beat==_last_beat: return
	_last_beat=beat
	if w.lift>0.06 or w.speed.length()<0.5: return
	var world: Dictionary = model.worlds[model.local]
	var event := &"step_grass"
	if w.wet: event = &"swim"
	elif world.climate==3: event = &"step_snow"
	elif world.kind=="moon" or world.climate==4: event = &"step_stone"
	elif world.climate==1 or world.field.zone(w.up)=="LAND_BEACH": event = &"step_sand"
	get_node("/root/AudioManager").play_world(event,world.center+w.foot,-4.0,1.0,view.astronaut.get_instance_id())
