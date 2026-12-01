extends SceneTree
class ToolReplay extends "res://core/diagnostics/settlement_runtime_probe.gd":
	const Model = preload("res://world/tribe/tribe_state.gd")
	func _run() -> void:
		saves = tree.root.get_node("SaveGameService")
		state = tree.root.get_node("GameState")
		flow = tree.root.get_node("SessionFlow")
		saves.session_managed = true
		saves.autosave_enabled = false
		await _open("user://saves/slot_7e265a26ef46ee342cebb277.json", true)
		if not _expect_world(): await _finish_tool(); return
		var restored: Dictionary = state.get_current_body_record().tribe
		_expect(restored.tools == 0 and restored.project.get("tool_recipe") == 1 and restored.members.any(func(m: Dictionary) -> bool: return m.construction_id != ""), "Cold real scene did not restore actual held recipe/material cargo.")
		print("FLINT_TOOL_NATIVE_COLD_HELD ", Atomic.stringify(restored))
		flow.resume()
		var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
		await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, mini(120000, maxi(0, 420000-Time.get_ticks_msec()-90000)))
		_expect(tribe.is_active() and not tribe.navigation.pending, "Native real controller did not become ready.")
		if not failures.is_empty(): await _finish_tool(); return
		if not tribe.village().project.is_empty(): await _capture_tool(tribe, "active")
		await _until(func() -> bool: return tribe.village().tools == 1, 75000)
		_expect(tribe.village().tools == 1 and tribe.village().project.is_empty() and tribe.village().stock.flint == 0, "Cold real carried recipe did not complete exactly once.")
		if not failures.is_empty(): await _finish_tool(); return
		var stock_before: int = tribe.village().stock.wood
		tribe.select_member(tribe.village().members[1].id)
		_expect(tribe.issue_order("wood"), "Ordinary next gathering command after cold craft was rejected.")
		await _until(func() -> bool: return tribe.village().stock.wood > stock_before, 75000)
		_expect(tribe.village().stock.wood > stock_before and tribe.village().tools == 1, "Next real gathering order did not deliver after cold craft.")
		_expect(tribe.issue_order("wait") and saves.save_now(), "Continuing real order failed ordinary save.")
		await _capture_tool(tribe, "completed")
		print("FLINT_TOOL_NATIVE_RESULT ", JSON.stringify({"tools":tribe.village().tools,"stock":tribe.village().stock,"project":tribe.village().project,"failures":failures}))
		await _finish_tool()
	func _capture_tool(tribe: Node, stage: String) -> void:
		var args: PackedStringArray = OS.get_cmdline_user_args()
		var directory: String = args[args.find("--capture-dir")+1]
		tribe.select_all()
		tribe.panel._collapsed = false
		tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(tribe.panel._build_page)
		tribe.panel.toggle_game_pause()
		_expect(tree.paused and tribe.panel.owns_world_pause(), "Actual native UI-owned pause not established.")
		if not tree.paused or not tribe.panel.owns_world_pause(): return
		DisplayServer.window_set_size(Vector2i(1280,720))
		get_viewport().size = Vector2i(1280,720)
		var before: String = Atomic.stringify(tribe.body())
		for locale: String in ["de","en"]:
			TranslationServer.set_locale(locale)
			tribe.panel.refresh()
			for frame: int in 8: await tree.process_frame
			tribe.panel._layout()
			for frame: int in 4: await tree.process_frame
			var targets: Array[Control] = [tribe.panel._buttons["tool"]]
			if tribe.panel._construction.visible: targets.append(tribe.panel._construction._details)
			for index: int in targets.size():
				var target: Control = targets[index]
				tribe.panel._scroll.ensure_control_visible(target)
				for frame: int in 4: await tree.process_frame
				_expect(target.is_visible_in_tree() and tribe.panel._scroll.get_global_rect().grow(2).encloses(target.get_global_rect()), "Craft control outside actual scroll bounds: "+stage+locale+str(index))
				_expect(Rect2(Vector2.ZERO,Vector2(1280,720)).encloses(target.get_global_rect()), "Craft control escaped viewport: "+stage+locale+str(index))
				await RenderingServer.frame_post_draw
				_expect(get_viewport().get_texture().get_image().save_png(directory.path_join("flint-tool-%s-%s-%d-1280x720.png" % [stage,locale,index]))==OK,"Native tool frame save failed.")
		_expect(before == Atomic.stringify(tribe.body()), "Native tool locale/scroll/read/frame capture changed campaign data.")
		print("FLINT_TOOL_NATIVE_CAPTURE ", stage, " body_sha=", before.sha256_text(), " paused=",tree.paused," owns=",tribe.panel.owns_world_pause())
		tribe.panel.toggle_game_pause()
	func _finish_tool() -> void:
		for failure: String in failures: push_error(failure)
		if failures.is_empty(): print("FLINT_TOOL_NATIVE_PASSED: normal cold held save, real arrived-material completion, next physical gathering/save, DE/EN actual views/read-only/owned pause.")
		await preload("res://core/runtime_shutdown.gd").finish(tree,0 if failures.is_empty() else 1)
func _initialize() -> void: call_deferred("_run")
func _run() -> void: root.add_child(ToolReplay.new())
