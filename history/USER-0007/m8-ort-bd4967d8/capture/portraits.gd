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
	await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	print(name_, " ", im.get_size()," ",im.save_png(path.path_join(name_+".png")))
func platform(at:Vector3):
	var grass=Forms.new()
	for i in range(-4,5):
		for j in range(-4,5):
			if absi(i)+absi(j)>6: continue
			var h = abs(i*484+j*911+1)%6
			var c=[Color("68984a"),Color("68984a"),Color("729c4f"),Color("6fa553"),Color("73a04c"),Color("799e4e")][h]
			var off=at+Vector3(i*0.52,0,j*0.52)
			grass.box(off+Vector3(0,-0.12,0),Vector3(.52,.24,.52),c)
			grass.box(off+Vector3(0,-.365-h*.04,0),Vector3(.50,.25+h*.08,.50),Color("7d4835") if h%2 else Color("8c5139"))
			if absi(i)>2 and j<3 and h<3:
				grass.box(off+Vector3(.1,.103,0),Vector3(.095,.21,.08),Color("538139"))
				grass.box(off+Vector3(-.07,.06,0),Vector3(.07,.12,.08),Color("adc341"))
				if h==2:grass.box(off+Vector3(.1,.24,0),Vector3(.1,.12,.12),Color("ffb821"))
	grass.finish(stage,"Ground")
	var member=Companion.new()
	stage.add_child(member)
	var pos=at+Vector3(-.85,0,1.59)
	member.setup(stage,{"id":"test","name":"","position":[pos.x,pos.y,pos.z]},preload("res://assembly/exchange/creature_start_templates.gd").standard_form(),0)
	member.set_physics_process(false)
	member.rotate_y(-2.2)
func _run():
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
	var source=Shelters.new()
	stage.add_child(source)
	var at=Vector3.ZERO
	root.get_node("GameState").current_phase=3
	platform(at)
	var actor=stage.get_child(-1)
	var model=Node3D.new()
	source.add_child(model)
	source.add_model(model,"hut",false,3)
	var eye=actor.global_position+Vector3.UP*.75
	cam.size=2.48
	cam.position=eye+Vector3(4,4.2,12)
	cam.look_at(eye)
	var preview=actor.get_node("CreatureRuntimeVisual/BlueprintCreatureVisual")
	print("FORM ",preview.blueprint.appearance)
	for n in preview.find_children("*","MeshInstance3D",true,false):
		print("PART ", n.name," ",preview.to_local(n.global_position), " ", n.get_aabb().size)
	await _snap("Bewohner")
	actor.rotation.y=PI
	await _snap("Vorne")
	actor.rotation.y=-1.24
	await _snap("Seite")
	actor.rotation.y=-2.2
	cam.size=4.75
	eye+=Vector3(.6,.65,-.25)
	cam.position=eye+Vector3(4,4.2,12)
	cam.look_at(eye)
	await _snap("Haustuer")
	actor.free()
	for kind in ["plain","paint_forest_spots","paint_sand_stripes","paint_warning_marks","paint_crystal_bloom"]:
		var look=Assembly.create_default()
		if kind!="plain":
			Assembly.BaseBlueprint.set_paint_part(look,kind)
		var m=Companion.new()
		stage.add_child(m)
		m.setup(stage,{"id":"test","name":"","position":[-.85,0,1.59]},look,0)
		m.set_physics_process(false)
		m.rotation.y=-2.2
		eye=m.global_position+Vector3.UP*.56
		cam.position=eye+Vector3(4,4.2,12)
		cam.look_at(eye)
		cam.size=2.15
		await _snap(kind)
		m.free()
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
