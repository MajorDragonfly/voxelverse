extends "res://tests/modern_energy_test.gd"
const Dressing = preload("res://world/tribe/village_dressing.gd")
const View = preload("res://world/tribe/village_visuals.gd")

func _run() -> void:
	root.get_node("GameState").set_process(false)
	root.get_node("SaveGameService").autosave_enabled = false
	var args := OS.get_cmdline_user_args()
	var fixture := _ready_fixture()
	var data: Dictionary = fixture.body.tribe
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var terrain := Ground.TerrainFixture.new()
	scene.add_child(terrain)
	terrain.surface.body.id = fixture.body.id
	terrain.surface.body.radius = data.anchor.radius
	terrain.origin = Home.Cube.cartesian(data.anchor, data.anchor.radius)
	var adapter := Ground.Adapter.new(terrain)
	scene.set_meta("campaign_surface",adapter)
	var world := Node3D.new()
	scene.add_child(world)
	world.basis = Ground.Space.frame(world, Vector3.ZERO)
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-50, 37, 0)
	light.light_energy = 0.63
	light.shadow_enabled = true
	var sky := WorldEnvironment.new()
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9bd3e7")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e6f4ff")
	env.ambient_light_energy = 0.37
	sky.environment = env
	world.add_child(sky)
	var base := Dressing.new()
	base.box(Vector3(0,-0.28,0),Vector3(50,0.5,50),Color("557e43"))
	for i in 12:
		base.box(Vector3(0,-0.07,0.5*i),Vector3(1.2 + 0.1 * (i%2),0.14,0.52),Color("986a3d"))
	for x in [-2.4,2.4]:
		base.box(Vector3(x,-0.06,5.4),Vector3(3.9,0.13,3.8),Color("85633a"))
	base.finish(world,"Floor")
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	camera.fov = 36.0
	for key: String in ["wind_generator","smelter"]:
		var x := -2.35 if key == "wind_generator" else 2.35
		var place: Dictionary = Ground.Space.encode(world,world.to_global(Vector3(x,0,5.4)))
		Tribe.Economy.complete_station(data, Tribe.Economy.station_project(data,key,place))
	var visuals := View.new()
	visuals.screen_labels = true
	scene.add_child(visuals)
	visuals.rebuild(data)
	for key: String in ["pair","work","overhead"]:
		camera.position = Vector3(3.2,5.1,17.4)
		if key == "overhead": camera.position = Vector3(-5.4,11.1,12)
		camera.look_at(world.to_global(Vector3(0,1.52,5.4)),world.global_basis.y)
		for j in 8:
			if key != "pair" and visuals.has_method("industry_step"): visuals.call("industry_step",0.075,true)
			await process_frame
		await RenderingServer.frame_post_draw
		var output: String = args[0]+"-"+key+".png"
		var error := root.get_texture().get_image().save_png(output)
		print("ENERGY_VIEW ",output," ",error," ",visuals.get_child_count())
	adapter.close()
	scene.free()
	current_scene=null
	await _finish()
