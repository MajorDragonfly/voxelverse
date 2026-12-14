extends SceneTree
const Shelters=preload("res://world/tribe/village_shelters.gd")
const Industry=preload("res://world/tribe/village_industry_visuals.gd")
const Forms=preload("res://world/tribe/village_dressing.gd")
const Assembly=preload("res://creatures/editor/creature_assembly_blueprint_v7.gd")
const Companion=preload("res://world/home_group/home_companion.gd")
var stage=Node3D.new()
var cam=Camera3D.new()
var path: String
var right=Vector3(1,0,-0.46).normalized()
func _initialize(): call_deferred("_run")
func _snap(name_:String):
	RenderingServer.render_loop_enabled=true
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	print(name_, " ", im.get_size()," ",im.save_png(path.path_join(name_+".png")))
	RenderingServer.render_loop_enabled=false
const Nav=preload("res://world/tribe/village_navigation.gd")
const Roads=preload("res://world/tribe/village_streets.gd")
const Start=preload("res://assembly/exchange/creature_start_templates.gd")
const Controller=preload("res://world/home_group/home_group_controller.gd")
const Workshop=preload("res://world/tribe/village_workshop.gd")
const START=Vector3(0,100,0)
func pt(x,z): return [x,100,z]

func _run():
	RenderingServer.render_loop_enabled=false
	var args=OS.get_cmdline_user_args()
	path=args[args.find("--capture-dir")+1]
	root.content_scale_size=Vector2i.ZERO
	root.size=Vector2i(1680,960)
	root.add_child(stage)
	current_scene=stage
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("193142")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("efedf6")
	env.ambient_light_energy=0.32
	cam.environment=env
	stage.add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=11.6
	cam.current=true
	cam.position=Vector3(13.8,14.4,30)+Vector3.UP*3.55
	cam.look_at(Vector3.UP*3.55)
	var light=DirectionalLight3D.new()
	light.light_color=Color("ffedcb")
	light.light_energy=0.86
	light.rotation_degrees=Vector3(-44,-36,0)
	light.shadow_enabled=true
	stage.add_child(light)
	var fill=DirectionalLight3D.new()
	fill.light_energy=0.39
	fill.light_color=Color("fff2ed")
	fill.rotation_degrees=Vector3(-20,138,0)
	stage.add_child(fill)
	var state=root.get_node("GameState")
	root.get_node("SaveGameService").autosave_enabled=false
	state.start_world_with_seed(15838)
	var player=CharacterBody3D.new()
	stage.add_child(player)
	player.position=START
	var home=Controller.new()
	stage.add_child(home)
	home.set_process(false)
	home.player=player
	var ground=StaticBody3D.new()
	stage.add_child(ground)
	var collider=CollisionShape3D.new()
	collider.shape=BoxShape3D.new()
	collider.shape.size=Vector3(40,1,40)
	ground.add_child(collider)
	ground.position=START+Vector3.DOWN*.5
	var grass=Forms.new()
	for i in range(-13,14):
		for j in range(-9,10):
			if abs(i)+abs(j)>19: continue
			var h = abs(i*484+j*911+1)%6
			var c=[Color("68984a"),Color("68984a"),Color("729c4f"),Color("6fa553"),Color("73a04c"),Color("799e4e")][h]
			var off=START+Vector3(i,0,j)
			grass.box(off+Vector3(0,-0.15,0),Vector3(1,.30,1),c)
			grass.box(off+Vector3(0,-.52-h*.04,0),Vector3(1,.47+h*.08,1),Color("7d4835") if h%2 else Color("8c5139"))
			if (abs(i)>10 or abs(j)>7) and h<4:
				grass.box(off+Vector3(.1,.103,0),Vector3(.095,.21,.08),Color("538139"))
				grass.box(off+Vector3(-.07,.06,0),Vector3(.07,.12,.08),Color("adc341"))
				if h==2:grass.box(off+Vector3(.1,.24,0),Vector3(.1,.12,.12),Color("ffb821"))
	grass.timber(START+Vector3(-9,0,3),23)
	grass.roots(START+Vector3(8,0,4),40)
	grass.rocks(START+Vector3(-10,0,-4),20)
	grass.finish(stage,"Ground")
	var bench=Workshop.new()
	stage.add_child(bench)
	bench.position=START+Vector3(0,0,-1.55)
	var data={"id":"place","anchor":pt(0,0),"housing":{"homes":[]},"husbandry":{"pens":[]},"project":{},"economy":{"stations":{}},"deposits":{"wood":{"position":pt(-9,3)},"food":{"position":pt(8,4)},"stone":{"position":pt(-10,-4)}}}
	for m in [[-6,-4],[0,-6],[5,-4],[5,1]]:
		data.housing.homes.append({"kind":"hut","id":str(data.housing.homes.size()),"position":pt(m[0],m[1]),"entrance":pt(m[0],m[1]+2)})
	var buildings=Shelters.new()
	buildings.screen_labels=true
	stage.add_child(buildings)
	var roads=Roads.new()
	stage.add_child(roads)
	var industry=Industry.new()
	stage.add_child(industry)
	for index in 3:
		var resident=Companion.new()
		stage.add_child(resident)
		var spot=[pt(1,1),pt(-5,2),pt(4,3)][index]
		var form=Start.standard_form()
		if index>0: form=preload("res://world/home_group/living_companion.gd").individual_coat(form,index==1)
		resident.setup(stage,{"id":str(index),"name":"","position":spot},form,index)
		resident.set_physics_process(false)
		resident.rotation.y=[-2.37,1.52,2.1][index]
	var nav=Nav.new()
	await physics_frame
	nav.rebuild(home,START,data,12)
	cam.size=18.0
	cam.position=START+Vector3(7,28,30)
	cam.look_at(START+Vector3.UP*2.15)
	for phase in [1,2,3]:
		state.current_phase=phase
		if phase>=2: data.economy.stations={"wind_generator":{"position":pt(-9,-1),"id":"wind"},"smelter":{"position":pt(10,-4),"id":"kiln"}}
		buildings.sync(data,{})
		industry.sync(data.economy.stations,phase)
		industry.advance(.75,true)
		buildings.hearth_step(1.05)
		roads.sync(data,phase)
		await physics_frame
		for i in 600:
			if roads._plan==null: break
			roads.advance(nav)
		print("PHASE ",phase," ",roads.connections," lights ",roads._lamps.size()," graph ",nav.graph.get_point_count())
		await _snap(["","Stamm","Fachwerk","Stadt"][phase])
	cam.position=START+Vector3(6,11,26)
	cam.size=8.5
	cam.look_at(START+Vector3(0,1.05,0))
	await _snap("Markt")
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
