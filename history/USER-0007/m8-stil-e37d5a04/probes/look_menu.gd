extends SceneTree
var path: String
func _initialize() -> void: call_deferred("_run")
func _snap(name_: String) -> void:
	for i: int in 6: await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	print(name_, " ", im.get_size()," ",im.save_png(path.path_join(name_+".png")))
func _run() -> void:
	var args := OS.get_cmdline_user_args()
	path = args[args.find("--capture-dir")+1]
	var flow := root.get_node("SessionFlow")
	root.get_node("LocaleManager")._apply("de")
	root.size = Vector2i(1600,900)
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	root.size=Vector2i(1600,900)
	await _snap("title")
	root.size=Vector2i(800,600)
	await _snap("small")
	root.size=Vector2i(1280,720)
	root.get_node("LocaleManager")._apply("en")
	await _snap("english")
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
