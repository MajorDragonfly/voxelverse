extends SceneTree
const UI = preload("res://tests/neighbor_localization_test.gd")
const Page = preload("res://ui/tribe/neighbor_panel.gd")
const Runtime = preload("res://world/tribe/neighbors/neighbor_runtime.gd")
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Dressing = preload("res://world/tribe/village_dressing.gd")
const Home = preload("res://world/home_group/home_group_state.gd")

class Host extends Node3D:
	var record: Dictionary
	func body() -> Dictionary: return record

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	var host := Host.new()
	root.add_child(host)
	current_scene = host
	var output: String = OS.get_cmdline_user_args()[0]
	var campaign := {"player_species_id":"creature_custom"}
	var village := {"body_id": "test", "id":"camp"}
	var data := Neighbor.create(campaign, village, Vector3.ZERO, [Vector3(-1,0,1), Vector3(1,0,1)])
	data.technology.shelter = 1
	data.stock = {"food": 3, "wood": 1}
	data.aid.status = "completed"
	data.relation = "friendly"
	data.barter = {"schema":2, "market":{"schema":1}}
	host.record = {"tribal_neighbor": data}
	var runtime := Runtime.new()
	host.add_child(runtime)
	runtime.controller = host
	# Keep the same unobstructed view of the props for visual comparisons.
	runtime.actors["isolated"] = host
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.83
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("98bdd4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d9ebff")
	env.ambient_light_energy = 0.29
	sky.environment = env
	host.add_child(sky)
	var light := DirectionalLight3D.new()
	host.add_child(light)
	light.rotation_degrees = Vector3(-44, 37, 0)
	light.light_energy = 0.48
	light.light_color = Color("ffedcf")
	light.shadow_enabled = true
	var ground := Dressing.new()
	ground.box(Vector3(0,-0.32,0),Vector3(20,0.6,20),Color("547450"))
	for i in range(-4,7):
		ground.box(Vector3(0, -0.035, 2.6+i*0.49), Vector3(2.5+0.12*(i%3),0.065,0.5),Color("977453"))
	for i in range(-3,4):
		ground.box(Vector3(i*0.51, -0.03,0),Vector3(0.52,0.063,3.8),Color("87684b"))
	ground.finish(host,"Ground")
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.current = true
	camera.fov = 33.0
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280,720)
	root.get_node("GameState").current_phase = 2
	var ctrl := UI.Controller.new()
	root.add_child(ctrl)
	ctrl.neighbors = runtime
	ctrl.panel = ctrl
	ctrl.selected = ["courier"]
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel",UI.Style.box())
	root.add_child(frame)
	frame.position = Vector2(26,45)
	frame.size = Vector2(545,630)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	frame.add_child(scroll)
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(tabs)
	var panel := Page.new()
	panel.controller = ctrl
	tabs.add_child(panel)
	camera.h_offset = -1.96
	data.aid.received = {"wood":4,"food":6}
	data.aid.carriers = {"first":5,"second":5}
	data.aid.build_seconds = 12.0
	for key in ["offer","open","trading","english"]:
		root.get_node("LocaleManager")._apply("en" if key=="english" else "de")
		data.stock = {"food":3,"wood":3 if key=="offer" else 1}
		data.barter = {"schema":1,"food_home":3,"exchanges":3,"leg":"completed"}
		if key != "offer":
			data.barter.schema=2
			data.barter.market={"schema":1,"reverse":key=="trading"}
			if key == "trading": data.barter.leg = "outbound"
		panel.refresh()
		if key == "wood": data.stock = {"food":0,"wood":4}
		if key == "food": data.stock = {"food":4,"wood":0}
		runtime.refresh()
		camera.position = Vector3(3.1,4.2,8.35) if key != "top" else Vector3(-2.6,8.0,6.35)
		camera.look_at(Vector3(0.0,1.28,0.6),Vector3.UP)
		for i in range(5): await process_frame
		await RenderingServer.frame_post_draw
		var error := root.get_texture().get_image().save_png(output+"-"+key+".png")
		print("UFERBUND_VIEW ",key," ",error," ",runtime.props.get_child_count())
	frame.free()
	ctrl.free()
	host.free()
	current_scene=null
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
