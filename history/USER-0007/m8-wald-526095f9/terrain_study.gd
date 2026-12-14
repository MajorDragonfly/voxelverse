extends SceneTree
# Native material study on two actual radial cells. Patches, palette, flora
# positions and terrain faces come from the game. Fixed camera, sun and fog.
const Context = preload("res://core/campaign/surface_context.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Job = preload("res://world/surface/surface_population_job.gd")
const Terrain = preload("res://world/surface/surface_terrain.gd")
const Layout = preload("res://world/planet_lab/planet_tile_layout.gd")
const Patch = preload("res://world/planet_lab/planet_patch_mesh.gd")
const Assets = preload("res://world/visuals/scenery/authored_environment_assets.gd")
const Buffer = preload("res://core/multimesh_buffer.gd")
const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
const Forms = preload("res://world/surface/visuals/verge_forms.gd")
var body: Dictionary
var area: Node3D
var cam: Camera3D
var origin: Array
var frame: Basis
var land: Node3D
var plants := {}
var shader := ShaderMaterial.new()
var output: String
var failed := false
func _initialize(): call_deferred("_run")
func _run():
	RenderingServer.render_loop_enabled=false
	root.get_node("SaveGameService").autosave_enabled=false
	var args = OS.get_cmdline_user_args()
	output=args[args.find("--capture-dir")+1]
	root.size=Vector2i(1440,810)
	body=Context.descriptor({"id":"wald","seed":15838,"surface_context":{"radius":6371000.0,"gravity":9.81,"generation":"living_planet_v2","terrain_revision":4}})
	shader.shader=preload("res://world/surface/visuals/verge.gdshader")
	var growth:=PackedFloat32Array()
	growth.resize(24)
	growth.fill(1.0)
	shader.set_shader_parameter("growth",growth)
	for key in ["walker","wake","home"]:shader.set_shader_parameter(key,Vector3(0,300,0))
	for location in [[2,51980,112750,"Wald"],[0,173639,147850,"Fels"]]:
		if "--one" in args and location[3]!=args[-1]:continue
		await _region(location[0],location[1],location[2],location[3])
	print("DONE ",not failed)
	await preload("res://core/runtime_shutdown.gd").finish(self,1 if failed else 0)

func _region(face:int,x:int,y:int,label:String):
	area=Node3D.new()
	root.add_child(area)
	current_scene=area
	land=Terrain.new()
	land.configure(body)
	var surface=land.surface
	var step=2.0/(1<<Job.level_for(body.radius))
	var focus=Cube.address(body.id,face,-1.0+(x+0.5)*step,-1.0+(y+0.5)*step)
	focus.height=surface.sample(focus).height
	frame=Cube.frame(Cube.vector(Cube.direction(face,focus.u,focus.v)))
	origin=Cube.cartesian(focus,body.radius)
	land.presentation.rebase(origin)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	env.environment=e
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color("acd5ea")
	e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color=Color("d4e5fa")
	e.ambient_light_energy=0.58
	e.ambient_light_sky_contribution=0.0
	e.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	e.fog_enabled=true
	e.fog_mode=Environment.FOG_MODE_DEPTH
	e.fog_depth_begin=22
	e.fog_depth_end=56
	e.fog_depth_curve=1.7
	e.fog_light_color=Color("c4dbe3")
	e.fog_density=1.0
	area.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.basis=frame*Basis.from_euler(Vector3(deg_to_rad(-44),deg_to_rad(50),0))
	sun.light_energy=1.15
	sun.light_color=Color("fff1d2")
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=62
	area.add_child(sun)
	cam=Camera3D.new()
	cam.fov=55
	area.add_child(cam)
	cam.make_current()
	var level=Layout.new(body.radius).max_level
	var s=Scatter.new(body)
	s.surface=surface
	for dy in range(-3,3):
		for dx in range(-3,3):
			var t=Layout.patch(face,level,2*x+1+dx,2*y+1+dy)
			t.mask=0
			t.anchor=surface.point(face,t.uv.x+t.width*0.5,t.uv.y+t.width*0.5)
			var p=Cube.local_position(t.anchor,origin)
			var arrays=Patch.build_arrays(t,surface)
			var mesh=Patch.upload(arrays)
			_place(mesh.mesh,land.land_material,p)
			if mesh.water: _place(mesh.water,land.ocean_material,p)
			if p.length()<36:
				s.prepare(t.id,t.anchor,Patch.collision_faces(arrays.land_arrays),mesh.water!=null)
				s.run()
				for form in s.batches:
					if form==Scatter.Form.FLIGHT:continue
					if not plants.has(form):plants[form]=Forms.new().build(form)
					_batch(plants[form],s.batches[form],shader,p,true)
	print("SITE ",label," ",focus, " ",surface.sample(focus).biome)
	var counts:={}
	for cell in Job.nearby(body,focus).values():
		var own=cell.x==x and cell.y==y
		if abs(cell.x-x)>1 or abs(cell.y-y)>1:continue
		var j=Job.new()
		j.surface=surface
		j.body=body
		j.cell=cell
		j.run()
		var p=Cube.local_position(j.result.anchor,origin)
		for batch in j.result.batches:
			var id=batch.asset_id
			var variant=batch.species.geometry_variant
			var mesh=Assets.get_mesh(id,0,variant)
			_batch(mesh,Buffer.pack(batch.transforms,batch.custom),Assets.get_material(surface.terrain,batch.species),p,false)
			if not id in ["ancient_oak_v2","tall_pine_v2","layered_rock_v2","dense_bush_v2"]:continue
			counts[id]=counts.get(id,0)+batch.transforms.size()
			if own:
				var pos=[]
				for tf in batch.transforms:pos.append((frame.inverse()*(tf.origin+p)).snapped(Vector3.ONE*0.1))
				print("GROUP ",id, " ",variant," ",pos)
	print("COUNT ",label," ",counts)
	await process_frame
	await process_frame
	await _snap(label+"1",Vector3(10,18,21),Vector3(-1,1,-1))
	await _snap(label+"2",Vector3(3.2,1.9,10.2),Vector3(-2,2.6,-4))
	await _snap(label+"3",Vector3(-12,3,-3.3),Vector3(-2,1.6,1))
	await _snap(label+"4",Vector3(6,4.1,-13),Vector3(-4,1.8,-6))
	land.free()
	area.free()
func _place(mesh:Mesh,mat:Material,p:Vector3):
	var n=MeshInstance3D.new()
	n.mesh=mesh
	n.material_override=mat
	n.position=p
	area.add_child(n)
func _batch(mesh:Mesh,packed:PackedFloat32Array,mat:Material,p:Vector3,white:bool):
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=white
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=packed.size()/(20 if white else 16)
	mm.buffer=packed
	var n=MultiMeshInstance3D.new()
	n.multimesh=mm
	n.material_override=mat
	n.position=p
	area.add_child(n)
func _snap(name_:String,eye:Vector3,at:Vector3):
	cam.look_at_from_position(frame*eye,frame*at,frame.y)
	cam.force_update_transform()
	await physics_frame
	await process_frame
	await process_frame
	RenderingServer.force_draw(false)
	var picture=root.get_texture().get_image()
	var result=picture.save_png(output.path_join(name_+".png"))
	print("CAPTURE ",name_," ",result)
	failed=failed or result!=OK
	RenderingServer.render_loop_enabled=false
