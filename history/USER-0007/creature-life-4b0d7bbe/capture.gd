extends "res://tests/wildlife_ai_test.gd"

func _run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	root.get_node("SaveGameService")._loaded_once = true
	root.get_node("GameState").start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	var dest := OS.get_environment("CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(dest)
	root.size = Vector2i(960, 540)
	var camera := root.get_camera_3d()
	camera.fov = 31.0
	for child in scene.get_children():
		if child is DirectionalLight3D:
			child.shadow_enabled = true
			child.rotation_degrees = Vector3(-46, 42, 0)
			child.light_color = Color("fff3dc")
			child.light_energy = 0.85
		if child is WorldEnvironment:
			child.environment.ambient_light_color = Color("d6edff")
			child.environment.ambient_light_energy = 0.42
		if child is StaticBody3D:
			child.get_child(1).material_override.albedo_color = Color("455d51")
	player.hide()
	player.position = Vector3(30,100.05,30)
	await _frames(4)
	for index in range(2):
		var animal := _animal("grazer" if index == 0 else "predator", Vector3(0,100.05,0), 771 if index == 0 else 411)
		animal._visual_root.rotation.y = 0.0
		animal._ambient_heading = Vector3.ZERO
		animal._decision_timer = 100.0
		animal.satiety = 90.0
		animal._needs.seeking = false
		animal.hydration = 90.0
		animal._drinking.seeking = false
		var clock: int = 0
		for i in range(160):
			if i == 15: player.position = Vector3(6.6,100.05,-4.2) if index == 0 else Vector3(3.2,100.05,-2.1)
			if i == 47 and index == 0: player.position = Vector3(3.7,100.05,-2.3)
			if i == 83: player.position = Vector3(30,100.05,30)
			var center: Vector3 = animal.global_position + Vector3.UP*0.68
			camera.global_position = center + Vector3(-2.2,1.48,-3.5) if index == 0 else center + Vector3(-0.9,1.48,-3.85)
			camera.look_at(center)
			await RenderingServer.frame_post_draw
			if i % 10 == 0:
				print("FRAME ", index, " ", i, " ", animal._intent, " ", animal._preview.motion_mode, " ", animal._visual_root.rotation.y, " ", animal.position)
			if i in [9,35,60,70,83,98,122] or OS.get_environment("FULL")=="1":
				root.get_texture().get_image().save_png(dest.path_join("%d-%03d.png" % [index, i]))
			await process_frame
		animal.queue_free()
		await _frames(5)
	scene.queue_free()
	await _frames(4)
	await preload("res://core/runtime_shutdown.gd").finish(self,0)
