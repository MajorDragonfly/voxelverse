extends Node
## Public title entry, actual sphere and ordinary creature -> tribe confirmation.
const Playtest = preload("res://ui/frontend/tribal_playtest.gd")
var failures: Array[String] = []
var checks: int = 0
var flow: Node
var settings: Node
var audio: Node
var captures: String = ""
var _native_draws: int = 0

# Only this standalone native pause consumer uses the optimization. Derived
# R32/INT30 probes retain their own rendering policy; headless stays identical.
func _native_pause_consumer() -> bool:
	return not captures.is_empty() and get_script().resource_path == "res://core/diagnostics/pause_menu_probe.gd" and DisplayServer.get_name() != "headless"

func _ui_wait_rendering(previous_3d: bool) -> void:
	if _native_pause_consumer():
		# Disable rasterization only, never processing, input, layout or physics.
		# An input which releases pause restores the world before its next draw.
		get_viewport().disable_3d = previous_3d or get_tree().paused

func _restore_ui_rendering(previous_3d: bool) -> void:
	if _native_pause_consumer(): get_viewport().disable_3d = previous_3d

func _timing(stage: String) -> void:
	print("PAUSE_MENU_TIMING ", stage, " at_ms=", Time.get_ticks_msec(), " paused=", get_tree().paused, " full_3d=", not get_viewport().disable_3d, " native_draws=", _native_draws)

func _world_draw(stage: String) -> void:
	if not _native_pause_consumer(): return
	_expect(not get_viewport().disable_3d, "UI wait failed to restore the 3D viewport: " + stage)
	var before: int = _native_draws
	# A joined real world draw brackets every 3D-sensitive pause/graphics check.
	# This adds no process-frame waits or simulation ticks.
	RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	_expect(_native_draws > before, "Full world checkpoint did not draw: " + stage)
	_timing(stage)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.frame_post_draw.connect(func() -> void: _native_draws += 1)
	call_deferred("_run")

func _run() -> void:
	flow = get_node("/root/SessionFlow")
	settings = get_node("/root/DisplaySettings")
	audio = get_node("/root/AudioManager")
	captures = OS.get_environment("VOXELVERSE_PAUSE_CAPTURE_DIR")
	if not captures.is_empty(): DirAccess.make_dir_recursive_absolute(captures)
	var tree := get_tree()
	_expect(Playtest.start(flow), "Public campaign entry could not start")
	await _until(func() -> bool:
		var t: Node = tree.current_scene.get_node_or_null("Nest/Tribe")
		return t != null and t.panel.confirmation_open, 90000)
	var tribe: Node = tree.current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null or not tribe.panel.confirmation_open:
		_expect(false, "Tribal playtest did not reach the ordinary phase confirmation")
		await _finish()
		return
	get_node("/root/SaveGameService").autosave_enabled = false
	await _frames(3)
	await _key(KEY_ESCAPE)
	_expect(not tree.paused and not tribe.panel.confirmation_open, "Confirmation cancel did not release pause")
	await _phase_route("creature")
	_expect(tribe.panel.open_confirmation(), "Could not reopen phase confirmation")
	await _click(tribe.panel.confirm)
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 60000)
	_expect(tribe.is_active(), "Tribal camera did not acquire control")
	if tribe.is_active():
		await _phase_route("tribe")
		await _tactical_pause(tribe)
	await _finish()

func _tactical_pause(tribe: Node) -> void:
	_timing("tactical/start")
	_world_draw("tactical/before")
	var tree := get_tree()
	tree.root.gui_release_focus()
	await _key(KEY_SPACE)
	_world_draw("tactical/paused")
	_expect(tree.paused and tribe.panel.owns_world_pause(), "Space did not enter tactical pause")
	await _key(KEY_ESCAPE)
	_expect(flow.pause_open and tree.paused, "Tactical pause blocked Esc")
	await _click(flow._overlay.find_child("PauseSettings", true, false))
	_expect(settings.is_menu_open(), "Tactical pause blocked settings")
	settings._graphics_settings.controls.exposure.grab_focus()
	await _key(KEY_SPACE)
	_world_draw("tactical/settings-space")
	_expect(tree.paused and settings.is_menu_open(), "Space unpaused the world behind settings")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	_expect(tree.paused and not flow.pause_open and tribe.panel.owns_world_pause(), "Menu exit stole tactical pause")
	tree.root.gui_release_focus()
	await _key(KEY_SPACE)
	_world_draw("tactical/resumed")
	_expect(not tree.paused and tribe.is_active(), "Space did not resume after closing the menu")
	# The direct settings shortcut must preserve that same existing owner.
	await _key(KEY_SPACE)
	await _key(KEY_F8)
	settings._vsync_option.grab_focus()
	await _key(KEY_SPACE)
	_world_draw("tactical/direct-settings-space")
	_expect(tree.paused and settings.is_menu_open(), "F8 settings leaked Space into tactical pause")
	await _key(KEY_ESCAPE)
	_expect(tree.paused and not settings.is_menu_open() and tribe.panel.owns_world_pause(), "F8 settings discarded tactical pause")
	tree.root.gui_release_focus()
	await _key(KEY_SPACE)
	_world_draw("tactical/after")
	_expect(not tree.paused and tribe.is_active(), "F8 return did not restore tactical controls")
	_timing("tactical/end")

func _phase_route(phase: String) -> void:
	print("PAUSE_MENU_STAGE ", phase)
	var tree := get_tree()
	var player: Node3D = tree.current_scene.player
	for locale: String in ["de", "en"]:
		get_node("/root/LocaleManager")._apply(locale)
		for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
			for scaling: float in [0.8, 1.3]:
				# Keep the full 16-case input matrix headless. Software-rendered
				# review covers eight representative cases: both phases/languages,
				# 720p at 130% and 1080p at 80%, with all twelve requested images.
				if not captures.is_empty() and ((dimensions.y == 720 and scaling < 1.0) or (dimensions.y == 1080 and scaling > 1.0)):
					continue
				var case_started: int = Time.get_ticks_msec()
				print("PAUSE_MENU_CASE ", [phase, locale, dimensions, scaling], " at_ms=", Time.get_ticks_msec())
				settings.display_mode = 0
				settings.resolution = dimensions
				settings.ui_scale = scaling
				settings._apply_settings(false)
				tree.root.size = dimensions
				await _frames(4)
				var original_mouse := Input.mouse_mode
				await _key(KEY_ESCAPE)
				_expect(flow.pause_open and tree.paused, "Esc failed in " + phase)
				if not flow.pause_open: return
				_expect(_focus_name() == "ResumeGame", "Pause lacks keyboard focus")
				_world_draw(phase + "/paused-before")
				var position_before := player.global_position
				var time_before: float = get_node("/root/GameState").campaign.data.elapsed_seconds
				await _key(KEY_W)
				await _key(KEY_J)
				await _key(KEY_M)
				_world_draw(phase + "/paused-after-input")
				_expect(player.global_position == position_before and get_node("/root/GameState").campaign.data.elapsed_seconds == time_before, "World input/simulation leaked through pause")
				_expect(tree.root.get_visible_rect().encloses(flow._content.get_global_rect()), "Pause actions clipped: " + str([phase, locale, dimensions, scaling]))
				if dimensions.y == 720 and scaling == 1.3: await _capture(phase + "-" + locale + "-pause")
				# Reach Settings with keyboard alone, then change categories by mouse.
				await _key(KEY_TAB)
				_expect(_focus_name() == "PauseSettings", "Settings is not second in the keyboard order")
				await _key(KEY_ENTER)
				_expect(settings.is_menu_open() and tree.paused and not flow._layer.visible, "Settings overlaps pause or loses ownership")
				_expect(settings._tabs.current_tab == 3, "Pause settings did not open Graphics")
				for tab: int in [3, 4, 1, 2, 0]:
					var bar: TabBar = settings._tabs.get_tab_bar()
					await _click_at(bar.get_global_transform_with_canvas() * bar.get_tab_rect(tab).get_center())
					_expect(settings._tabs.current_tab == tab, "Category click failed: " + str(tab))
					_expect(tree.root.get_visible_rect().encloses(settings._menu_panel.get_global_rect()), "Settings clipped: " + str([phase, locale, dimensions, scaling, tab, settings._menu_panel.get_global_rect()]))
					if tab == 4:
						_expect(is_instance_valid(audio._panel) and not settings._menu_panel.visible, "Audio did not acquire the settings route")
						var slider: HSlider = audio._panel._sliders[&"music"]
						slider.grab_focus()
						await _frames(2)
						await _key(KEY_LEFT)
						_expect(is_equal_approx(audio.get_volume(&"music"), slider.value / 100.0), "Keyboard audio value did not reach the existing mixer")
					if dimensions.y == 720 and scaling == 1.3 and tab in [3, 4]:
						await _capture(phase + "-" + locale + ("-graphics" if tab == 3 else "-audio"))
					if tab == 4:
						await _key(KEY_ESCAPE)
						_expect(not is_instance_valid(audio._panel) and settings._menu_panel.visible and tree.paused, "Audio Esc did not return to paused settings")
						_expect(settings._tabs.get_tab_bar().has_focus(), "Audio lost category keyboard focus")
				await _key(KEY_ESCAPE)
				_expect(not settings.is_menu_open() and flow.pause_open and tree.paused and flow._layer.visible, "Settings Esc failed to return to pause")
				_expect(_focus_name() == "PauseSettings", "Settings lost its return focus")
				# Every pause subpage must return one level, including long help.
				for id: String in ["PauseControls", "PauseFirstSteps", "TravelDestinations"]:
					await _click(flow._overlay.find_child(id, true, false))
					await _key(KEY_ESCAPE)
					_expect(flow.pause_open and tree.paused and flow._pause_page == "pause", "Esc resumed from subpage: " + id)
					_expect(_focus_name() == id, "Back lost originating focus: " + id)
				await _key(KEY_ESCAPE)
				_world_draw(phase + "/case-resumed")
				_expect(not tree.paused and not flow.pause_open and Input.mouse_mode == original_mouse, "Final Esc failed to restore gameplay")
				print("PAUSE_MENU_CASE_END ", [phase, locale, dimensions, scaling], " at_ms=", Time.get_ticks_msec(), " elapsed_ms=", Time.get_ticks_msec() - case_started)
	_timing(phase + "/apply-discard/start")
	_world_draw(phase + "/apply-discard/before")
	# Applied graphics persist; an abandoned draft is discarded on reopen.
	await _key(KEY_ESCAPE)
	await _click(flow._overlay.find_child("PauseSettings", true, false))
	settings._graphics_settings.controls.exposure.value = 0.93
	await _click(settings._menu_panel.find_child("Apply", true, false))
	_world_draw(phase + "/apply-discard/applied")
	_expect(is_equal_approx(settings.graphics_values.exposure, 0.93), "Apply ignored graphics")
	await _key(KEY_ESCAPE)
	await _click(flow._overlay.find_child("PauseSettings", true, false))
	_expect(is_equal_approx(settings._graphics_settings.draft.exposure, 0.93), "Reopen lost applied graphics")
	settings._graphics_settings.controls.exposure.value = 1.04
	await _key(KEY_ESCAPE)
	await _click(flow._overlay.find_child("PauseSettings", true, false))
	_world_draw(phase + "/apply-discard/discarded")
	_expect(is_equal_approx(settings._graphics_settings.draft.exposure, 0.93), "Dismissed draft overwrote saved graphics")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)

	_world_draw(phase + "/apply-discard/after")
	_timing(phase + "/apply-discard/end")

func _key(code: Key) -> void:
	var previous_3d: bool = get_viewport().disable_3d
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event, true)
		_ui_wait_rendering(previous_3d)
		await get_tree().process_frame
	await _frames(2)
	_restore_ui_rendering(previous_3d)

func _click(control: Control) -> void:
	if not is_instance_valid(control):
		_expect(false, "Missing clickable menu control")
		return
	await _frames(3)
	await _click_at(control.get_global_transform_with_canvas() * (control.size * 0.5))

func _focus_name() -> String:
	var focus := get_viewport().gui_get_focus_owner()
	return str(focus.name) if is_instance_valid(focus) else "<none>"

func _click_at(point: Vector2) -> void:
	var previous_3d: bool = get_viewport().disable_3d
	var motion := InputEventMouseMotion.new()
	motion.position = point
	get_viewport().push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event, true)
		_ui_wait_rendering(previous_3d)
		await get_tree().process_frame
	await _frames(3)
	_restore_ui_rendering(previous_3d)

func _frames(count: int) -> void:
	var previous_3d: bool = get_viewport().disable_3d
	_ui_wait_rendering(previous_3d)
	for i in range(count):
		await get_tree().process_frame
		_ui_wait_rendering(previous_3d)
	_restore_ui_rendering(previous_3d)

func _until(predicate: Callable, milliseconds: int) -> void:
	var end := Time.get_ticks_msec() + milliseconds
	while not predicate.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame

func _capture(name: String) -> void:
	if captures.is_empty(): return
	if _native_pause_consumer(): _expect(not get_viewport().disable_3d, "Capture lost the full 3D world: " + name)
	var before: int = _native_draws
	await RenderingServer.frame_post_draw
	if _native_pause_consumer(): _expect(_native_draws > before, "Capture lacks a native draw: " + name)
	var picture := get_viewport().get_texture().get_image()
	_expect(picture.get_size() == Vector2i(1280, 720), "Capture did not use the requested 720p window")
	_expect(picture.save_png(captures.path_join(name + ".png")) == OK, "Screenshot failed")

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		print("PAUSE_MENU_ASSERTION_FAILED ", message)

func _finish() -> void:
	for message: String in failures: push_error(message)
	print("PAUSE_MENU_PASSED" if failures.is_empty() else "PAUSE_MENU_FAILED", " checks=", checks)
	await preload("res://core/runtime_shutdown.gd").finish(get_tree(), 0 if failures.is_empty() else 1)
