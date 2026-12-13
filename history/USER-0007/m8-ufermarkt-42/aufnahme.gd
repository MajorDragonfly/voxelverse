extends "res://tests/regional_market_world_test.gd"
## Capture the late return from the same world test in a graphical process.
func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	flow = root.get_node("SessionFlow")
	saves.autosave_enabled = false
	root.get_node("LocaleManager")._apply("de")
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	var check := Atomic.parse_dictionary(FileAccess.get_file_as_string(EXPECTED))
	await flow.load_game(check.path)
	if not await _wait_for_village(false):
		quit(2)
		return
	saves.autosave_enabled = false
	var record: Dictionary = tribe.neighbors.data()
	var props: Node3D = tribe.neighbors.props
	if not props.has_node("RiverMarket") or record.barter.market.id != check.agreement:
		quit(3)
		return
	await _frames(18)
	paused = true
	var camera := Camera3D.new()
	camera.fov = 43.0
	current_scene.add_child(camera)
	camera.make_current()
	for layer in root.find_children("*","CanvasLayer",true,false):
		if layer != null and layer.visible: layer.hide()
	var basis: Basis = props.global_basis.orthonormalized()
	var center: Vector3 = props.global_position
	print("MARKET_ON_SPHERE ",record.stock," normal=", basis.y.dot(GameplaySpace.up(tribe, center)))
	var output: String = OS.get_cmdline_user_args()[0]
	var ways := {"ufer": Vector3(3.1,2.4,7.2), "dorf": Vector3(-5.3,4.0,9.3), "vonoben": Vector3(1.0,9.2,5.6)}
	for key: String in ways:
		camera.global_position = center + basis * ways[key]
		camera.look_at(center + basis * Vector3(0,1.18,0.68),basis.y)
		for frame in range(3):
			await process_frame
			RenderingServer.force_draw(false, 0.016)
		var capture := root.get_texture().get_image()
		print("SHOT ",key," ",capture.get_size()," ",capture.save_png(output + "-" + key + ".png"))
	paused = false
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
