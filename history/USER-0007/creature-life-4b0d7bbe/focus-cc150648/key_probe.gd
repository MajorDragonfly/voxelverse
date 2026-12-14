extends "res://core/diagnostics/spherical_creature_probe.gd"
# Only the player is staged. No edits to wildlife, needs, terrain or camera masks.
func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	var path: String = "user://saves/slot_9c9153e7f001431283d575b6.json"
	await _open(path)
	if not _expect_world(): await _complete(); return
	var scene := tree.current_scene
	var player: CharacterBody3D = scene.player
	var done := false
	var visited: Dictionary = {}
	for attempt in range(22):
		var animal: CharacterBody3D
		for candidate: CharacterBody3D in scene.population.animals.values():
			if attempt < 4 and candidate.get_campaign_identity().object_id != "object_4d267373d73c174fc34ac9e95ecb7d72": continue
			if attempt < 9 and candidate.get_campaign_identity().object_id not in ["object_853e566c0f5d45a46084d25810161efe", "object_4d267373d73c174fc34ac9e95ecb7d72", "object_b45d324d2b922d28f505bd8a1aa34ae6", "object_7bbb1e8cb42259ac1fa11834ba94b632"]: continue
			if candidate.is_dead or not candidate.catalog_species.is_empty() or candidate.ecological_role != "grazer": continue
			if visited.has(candidate.get_instance_id()) or candidate.ai_state not in ["rest","wander","herd"]: continue
			if not candidate.is_on_floor(): continue
			animal = candidate
			break
		if animal == null:
			await tree.create_timer(0.55).timeout
			continue
		visited[animal.get_instance_id()] = true
		var point := Space.address(self,animal.global_position)
		var heading: Vector3 = -animal._visual_root.global_basis.z.slide(animal.up_direction).normalized()
		var place: Dictionary = scene.adapter.offset(point, heading * 8.15)
		var ground: Dictionary = scene.adapter.sample(place)
		if ground.water: continue
		place.height = ground.height + 0.1
		player.place(place,-heading)
		print("CANDIDATE ",animal.get_campaign_identity().object_id," ",animal.ai_state)
		var seen := false
		for tick in range(120):
			await tree.physics_frame
			if not is_instance_valid(animal): break
			if animal.ai_state == "watch" and not seen:
				seen = true
				print("NOTICE ",animal.get_inspection_data().ai_description," d=",player.global_position.distance_to(animal.global_position)," ",animal._memory)
			if not animal.get_ai_debug_state().approachable: continue
			var contact: Node = animal.get_node("SocialBehavior")
			var old_trust: float = contact.entry().trust
			var time_left: float = animal.get_ai_debug_state().watch_remaining
			print("CALM ",animal.get_inspection_data().ai_description, " d=",player.global_position.distance_to(animal.global_position)," old_trust=",old_trust)
			flow.toggle_pause()
			for i in range(7): await tree.process_frame
			_expect(tree.paused and animal.get_ai_debug_state().watch_remaining == time_left,"Pause did not freeze the window")
			flow.resume()
			Input.action_press("move_forward")
			for i in range(92):
				await tree.physics_frame
				if not is_instance_valid(animal) or animal.ai_state != "watch" or player.global_position.distance_to(animal.global_position)<5.55: break
			Input.action_release("move_forward")
			if not is_instance_valid(animal): break
			var behavior: Node = player.get_node("BehaviorController")
			var picked: Node = behavior.find_target()
			var aimed: bool = picked == animal
			var from: Vector3 = player.global_position + player.up_direction * 0.7
			var to: Vector3 = animal.global_position + animal.up_direction * 0.7
			var ray := PhysicsRayQueryParameters3D.create(from, to, 5, [player.get_rid()])
			ray.collide_with_areas = true
			var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
			var forward: Vector3 = -player.camera.global_transform.basis.z
			var adjusted: Vector3 = forward.slide(player.up_direction) + player.up_direction * forward.dot(player.up_direction) * 0.35
			print("TRACE ", str(player), " cone=", adjusted.normalized().dot((to-from).normalized()), " hit=",hit.collider.get_path() if not hit.is_empty() else "none"," picks=",picked.get_path() if picked!=null else "none"," target=",animal.get_path()," sight=",player._has_clear_line_of_sight(animal, from, to)," reachable=",contact.can_reach(player)," origin=",from," point=",to)
			if animal.is_inside_tree():
				player.camera_pivot.look_at(animal.get_node("CollisionShape3D").global_position,player.up_direction)
				for i in range(10): await tree.physics_frame
				aimed = behavior.find_target() == animal
				var direct: Node = player._get_camera_wildlife_target(6.0)
				var cone: Node = player._find_wildlife_target(6.0,65.0,true)
				print("AIM_ADJUSTED ",aimed," direct=",direct == animal," legacy_cone=",cone == animal," can_reach=",contact.can_reach(player)," selected=",behavior.find_target())
				if direct == animal and not contact.can_reach(player): _expect(behavior.find_target() == null,"Directed greeting jumped to another animal behind cover")
			print("REACHED d=",player.global_position.distance_to(animal.global_position)," aimed=",aimed," state=",animal.ai_state," trust=",contact.entry().trust)
			if not aimed or not contact.can_reach(player) or animal.ai_state != "watch": break
			_expect(contact.entry().trust == old_trust, "Passive trust change")
			_capture_frame("focus")
			var key := InputEventKey.new()
			key.keycode = KEY_F
			key.physical_keycode = KEY_F
			key.pressed = true
			print("KEY_F mode=",Input.mouse_mode," active=",behavior._active()," direct=",player._get_camera_wildlife_target(6.0) == animal)
			Input.parse_input_event(key)
			await tree.process_frame
			key = key.duplicate()
			key.pressed = false
			Input.parse_input_event(key)
			for i in range(10): await tree.physics_frame
			print("FRIEND_AFTER_KEY trust=",contact.entry().trust," state=", animal.ai_state)
			done = contact.entry().trust == 35.0
			_expect(done,"Real F input missed the focused animal")
			_capture_frame("friend")
			if done:
				_expect(saves.save_now(),"Shared save failed")
				await tree.physics_frame
				_expect(animal.ai_state == "social","Social movement not claimed")
			break
		if done: break
	_expect(done,"No wild grazer completed a real observation in this route")
	print("SPHERE_WATCH ",JSON.stringify({"done":done,"tested":visited.size(),"live":scene.population.animals.size(),"errors":failures}))
	flow.return_to_title()
	await tree.scene_changed
	await _complete()
func _complete() -> void:
	tree.paused = false
	for error in failures: push_error(error)
	await preload("res://core/runtime_shutdown.gd").finish(tree,0 if failures.is_empty() else 1)


func _capture_frame(tag: String) -> void:
	RenderingServer.force_draw(false)
	var picture := tree.root.get_texture().get_image()
	if picture != null: picture.save_png(OS.get_environment("PROBE_DIR") + "/" + tag + ".png")
