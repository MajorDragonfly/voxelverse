extends "res://core/diagnostics/spherical_creature_probe.gd"
func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	var path := "user://saves/slot_9c9153e7f001431283d575b6.json"
	await _open(path)
	if not _expect_world(): await _complete(); return
	var id := "object_853e566c0f5d45a46084d25810161efe"
	var api := tree.root.get_node("ProgressionService")
	var record: Dictionary = api.get_saved_creature_encounter(id)
	print("RESTORED ",id," trust=",record.get("trust",-1)," relation=",record.get("relation","missing"))
	_expect(float(record.get("trust",-1)) == 35.0,"Saved first greeting not restored through ProgressionService")
	var scene := tree.current_scene
	var found := false
	for i in range(120):
		for animal: CharacterBody3D in scene.population.animals.values():
			if animal.get_campaign_identity().object_id != id: continue
			found = true
			var data: Dictionary = animal.get_node("SocialBehavior").entry()
			print("ANIMAL_RESTORED ",id," trust=",data.get("trust",-1)," state=",animal.ai_state," fresh_window=",animal.get_ai_debug_state().approachable)
			_expect(float(data.get("trust",-1)) == 35.0,"Greeting lost on the actual animal")
			_expect(not animal.get_ai_debug_state().approachable, "Old temporary approach window leaked into new session")
			break
		if found: break
		await tree.physics_frame
	_expect(found,"Actor unavailable in the active population")
	print("SPHERE_RELOAD ",JSON.stringify({"done":found,"errors":failures}))
	flow.return_to_title()
	await tree.scene_changed
	await _complete()
func _complete() -> void:
	tree.paused = false
	for error in failures: push_error(error)
	await preload("res://core/runtime_shutdown.gd").finish(tree,0 if failures.is_empty() else 1)
