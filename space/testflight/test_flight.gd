extends Node3D
## Disposable flight range. No GameState, campaign travel or save transaction.
const Flight = preload("res://space/testflight/flight_model.gd")
const FlightView = preload("res://space/testflight/flight_view.gd")
const FlightHUD = preload("res://space/testflight/flight_hud.gd")
var model := Flight.new()
var view := FlightView.new()
var hud := FlightHUD.new()
var _mouse := Vector2.ZERO
var _leaving := false

func _enter_tree() -> void:
	get_node("/root/SessionFlow").enter_frontend()

func _ready() -> void:
	add_child(view)
	# Stop the looping stream before the mixer drains on window close.
	get_node("/root/AudioManager").tree_exiting.connect(view.engine.stop)
	view.frame(model, 1.0 / 60.0)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.setup(model, view.camera)
	hud.resume.connect(_toggle_chart)
	hud.return_to_title.connect(_leave)
	hud.destination.connect(_route)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if "--test-flight" in OS.get_cmdline_user_args():
		print("TEST_FLIGHT_READY ", model.worlds[model.local].id, " systems=", model.systems.size())

func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _leave() -> void:
	if _leaving: return
	_leaving = true
	view.engine.stop()
	get_tree().change_scene_to_file("res://ui/frontend/main_menu.tscn")

func _toggle_chart() -> void:
	_mouse = Vector2.ZERO
	if hud.chart.visible:
		hud.chart.hide()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		hud.open_chart()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	view.engine.stream_paused = hud.chart.visible
	hud.queue_redraw()

func _route(system: int, index: int) -> void:
	if not model.travel(system, index): return
	if hud.chart.visible: _toggle_chart()

func _input(event: InputEvent) -> void:
	if _leaving or get_tree().paused or get_node("/root/DisplaySettings").is_menu_open(): return
	if event is InputEventMouseMotion:
		if model.mode == "pilot" and not hud.chart.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_mouse += get_node("/root/DisplaySettings").camera_motion(event.screen_relative, 0.0025)
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key: int = event.physical_keycode if event.physical_keycode else event.keycode
	if key in [KEY_ESCAPE, KEY_M]:
		_toggle_chart()
	elif hud.chart.visible:
		return
	else:
		match key:
			KEY_SPACE: model.launch()
			KEY_TAB: model.select_next()
			KEY_X: model.cancel()
			KEY_F:
				if model.mode == "pilot" and model.target == model.local and model.near_port():
					model.land()
				else:
					_route(model.sector, model.target)
			KEY_J: _route((model.sector + 1) % model.systems.size(), 0)
			KEY_H: _route(0, 0)
			KEY_L:
				if not model.land() and model.mode == "pilot": hud.far_from_port()
			_: return
	get_viewport().set_input_as_handled()

func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0

func _physics_process(dt: float) -> void:
	if _leaving or hud.chart.visible: return
	var stick := Vector2(clampf(_key(KEY_D)-_key(KEY_A)+_key(KEY_RIGHT)-_key(KEY_LEFT),-1,1),
		_key(KEY_UP)-_key(KEY_DOWN))
	var thrust := _key(KEY_W)-_key(KEY_S)
	var lift := _key(KEY_SPACE)-_key(KEY_CTRL)
	var brake := Input.is_physical_key_pressed(KEY_X)
	if model.mode == "course" and (brake or thrust or stick or lift):
		model.cancel()
	model.advance(dt, stick, thrust, lift, Input.is_physical_key_pressed(KEY_SHIFT), brake, _mouse)
	_mouse = Vector2.ZERO
	view.look_back = Input.is_physical_key_pressed(KEY_C)
	view.frame(model, dt)
	hud.tick(dt)
