extends "res://tests/tribal_playtest_test.gd"
const Economy = preload("res://world/tribe/village_economy.gd")
const Technology = preload("res://world/tribe/medieval_technology.gd")
## The public sphere entry, with a real camera ray and radial building frame.
const Space = preload("res://world/surface/gameplay_space.gd")

func _run() -> void:
	flow = root.get_node("SessionFlow")
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	_expect(Playtest.start(flow), "Cannot start sphere preview test.")
	await _until(func() -> bool:
		var t: Node = current_scene.get_node_or_null("Nest/Tribe")
		return t != null and t.panel.confirmation_open, 90000)
	var tribe: Node = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null or not tribe.panel.confirmation_open:
		_expect(false, "Sphere tribal setup did not complete.")
		await _finish()
		return
	saves.autosave_enabled = false
	tribe.panel.confirm.pressed.emit()
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 20000)
	_expect(tribe.is_active(), "Sphere tribe did not activate.")
	if not tribe.is_active():
		await _finish()
		return
	tribe.set_process(false)
	tribe.set_physics_process(false)
	var data: Dictionary = tribe.village()
	# Only for observing the interface in an isolated sphere. No era award, no save.
	var snapshot := data.duplicate(true)
	var phase: int = state.current_phase
	state.current_phase = 2
	data.tools = 1
	data.stock.wood = 14
	data.stock.stone = 12
	data.stock.metal = 2
	_expect(Technology.acquire(data, 2).ok and Technology.acquire_storage(data, 2, true).ok, "Could not prepare housing and storage")
	var panel: Node = tribe.panel
	tribe.select_member(data.members[1].id)
	panel._collapsed = false
	panel._tabs.current_tab = panel._tabs.get_tab_idx_from_control(panel._work_page)
	var button: Button = panel._buttons.wind_generator
	for index in 4:
		var locale: String = ["de","en"][index % 2]
		root.size = Vector2i(1280,720) if index < 2 else Vector2i(1920,1080)
		for frame in range(3): await process_frame
		_expect(root.size == (Vector2i(1280,720) if index < 2 else Vector2i(1920,1080)), "Window dimensions changed")
		root.get_node("LocaleManager")._apply(locale)
		panel.refresh()
		for i in range(5): await process_frame
		print("WIND_UI ", locale, " ", button.text, " ", button.get_global_rect(), " ", button.disabled, " ", button.is_visible_in_tree())
		_expect(button.is_visible_in_tree() and not button.disabled and button.text != "TRIBE_ORDER_WIND_GENERATOR", "Panel in sphere did not expose a wind command")
		var pos: Vector3 = Vector3.INF
		for site in data.sites:
			var candidate := Space.resolve(tribe,site)
			var hit: Dictionary = tribe.ground_hit(tribe.camera.unproject_position(candidate))
			if not hit.is_empty() and tribe.placement_check("wind_generator",hit.position).ok:
				pos = hit.position
				break
		_expect(pos.is_finite(), "No usable target for a wind generator in the real sphere")
		if pos.is_finite(): print("WIND_SITE ",pos)
		var materials: Dictionary = data.stock.duplicate(true)
		var scroll: ScrollContainer = panel._scroll
		scroll.ensure_control_visible(button)
		for frame in range(3): await process_frame
		var viewport_rect := scroll.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, scroll.size)
		var btn_rect := button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,button.size)
		var scale := viewport_rect.size.y / maxf(scroll.size.y,1.0)
		if btn_rect.end.y > viewport_rect.end.y:
			scroll.scroll_vertical += ceili((btn_rect.end.y - viewport_rect.end.y + 4.0) / scale)
		if btn_rect.position.y < viewport_rect.position.y:
			scroll.scroll_vertical -= ceili((viewport_rect.position.y - btn_rect.position.y + 4.0) / scale)
		for frame in range(3): await process_frame
		btn_rect = button.get_global_transform_with_canvas() * Rect2(Vector2.ZERO,button.size)
		var motion := InputEventMouseMotion.new()
		motion.position = btn_rect.get_center()
		root.push_input(motion, true)
		await process_frame
		var hovered := root.gui_get_hovered_control()
		var exposed := hovered == button or (hovered != null and button.is_ancestor_of(hovered))
		var inside := root.get_visible_rect().encloses(btn_rect) and viewport_rect.grow(1.0).encloses(btn_rect)
		_expect(inside and exposed,"Generator button cut off or covered")
		print("WIND_MOUSE ",locale," window=",root.size," canvas=",root.get_visible_rect()," button=",btn_rect," inside=",inside," exposed=",exposed)
		if inside and exposed:
			for pressed: bool in [true,false]:
				var mouse := InputEventMouseButton.new()
				mouse.button_index = MOUSE_BUTTON_LEFT
				mouse.position = motion.position
				mouse.pressed = pressed
				root.push_input(mouse, true)
			await process_frame
		_expect(tribe.placement == "wind_generator" and data.stock == materials, "Opening placement changed material")
		tribe.placement = ""
		panel.refresh()
	# Restore test session before leaving.
	data.clear()
	data.merge(snapshot, true)
	state.current_phase = phase
	print("WIND_SPHERE_COMPLETE")
	await _finish()
