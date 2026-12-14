extends SceneTree
var path: String
var ui: CanvasLayer
var state: Node
func _initialize(): call_deferred("_run")
func _snap(name_:String):
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	print(name_, " ", im.get_size()," ",im.save_png(path.path_join(name_+".png")))
func _run():
	var args=OS.get_cmdline_user_args()
	path=args[args.find("--capture-dir")+1]
	var loc:=root.get_node("LocaleManager")
	loc._apply("de")
	var settings:=root.get_node("DisplaySettings")
	var saves:=root.get_node("SaveGameService")
	saves.autosave_enabled=false
	state=root.get_node("GameState")
	state.start_world_with_seed(15838)
	var scene:=Node3D.new()
	root.add_child(scene)
	current_scene=scene
	root.size=Vector2i(1600,900)
	var player:Node3D=load("res://creatures/player/player.tscn").instantiate()
	player.position=Vector3(0,100,0)
	scene.add_child(player)
	for i in 5: await process_frame
	ui=scene.find_child("PlayerProgression",true,false)
	ui.open_panel()
	await _snap("Skills")
	ui._select_phase(2)
	await _snap("Era")
	ui._show_development()
	ui._development.select_chapter("modern")
	await _snap("Design")
	ui._development.select_chapter("creature")
	await _snap("Start")
	ui.close_panel()
	for i in 4: await process_frame
	print("OPEN ", ui.journal.open_journal())
	await _snap("Journal")
	ui.journal._tabs.current_tab=1
	await _snap("Parts")
	ui.journal.close_journal()
	for i in 4: await process_frame
	ui.open_panel()
	ui._show_development()
	for size_ in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		for scale_ in [1.0,1.5]:
			settings.display_mode=0
			settings.resolution=size_
			settings.ui_scale=scale_
			settings._apply_settings(false)
			root.size=size_
			ui._layout()
			ui._development.select_chapter("medieval")
			await _snap("Buch-%d-%d"%[size_.x,int(scale_*100)])
			print(ui._index.size, " ",ui._index.get_v_scroll_bar().max_value, " ",ui._index.get_v_scroll_bar().page," ",ui._scroll.size)
	ui.close_panel()
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
