extends SceneTree
## Actual shared player widgets: responsive geometry, read-only vitals and modal return.
const Layout = preload("res://ui/hud_layout.gd")
var failures: Array[String] = []
var output := ""
var player: Node3D
var hud: Node
var map: CanvasLayer

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--capture" in args: output = args[args.find("--capture") + 1]
	var saves := root.get_node("SaveGameService")
	saves.session_managed = true
	saves.autosave_enabled = false
	saves.create_slot("HUD layout", 15838, "legacy_plane_v9")
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_factor = 1.0
	root.size = Vector2i(1280, 720)
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	player = load("res://creatures/player/player.tscn").instantiate()
	player.position = Vector3(0, 100, 0)
	scene.add_child(player)
	player.fall_acceleration = 0
	await _frames(8)
	player.set_process(false)
	var compass := player.find_child("HomeBearing", true, false)
	_expect(compass != null and compass.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Home bearing can steal clicks")
	var companions := player.find_child("CompanionMarkers", true, false)
	_expect(companions != null and companions.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Companion plate can steal clicks")
	var bearing = preload("res://ui/home_group/home_bearing.gd")
	_expect(bearing.heading(Vector3.FORWARD, Vector3.UP, Basis.IDENTITY) == Vector2.UP, "Nest ahead points away")
	_expect(bearing.heading(Vector3.RIGHT, Vector3.UP, Basis.IDENTITY) == Vector2.RIGHT, "Nest on the right points left")
	var radial := Basis(Vector3(1,2,3).normalized(), 1.21)
	_expect(bearing.heading(radial * Vector3.BACK, radial.y, radial).is_equal_approx(Vector2.DOWN), "Rebased compass used global up")
	root.content_scale_size = Vector2i.ZERO
	hud = player.get_node("HUDPresentation")
	map = get_first_node_in_group(&"minimap_hud")
	var vitals: Control = player.find_child("CompactVitals", true, false)
	var progression: Control = player.find_child("ProgressionDock", true, false)
	var progress_summary: Label = player.find_child("ProgressionSummary", true, false)
	var journal_entry: Button = player.find_child("OpenDiscoveryJournal", true, false)
	var inspection: Node = player.get_node("CreatureInspectionHUD")
	var target: Node = player.get_node("TargetHealthHUD")
	var journal := get_first_node_in_group(&"discovery_journal")
	var original_max: float = player.maximum_health
	player.maximum_health = 240
	player.current_health = 48
	player.current_hunger = 62
	player.current_thirst = 17
	player._update_hud()
	hud._process(1)
	_expect(hud._vitals.HealthBar.bar.max_value == 240 and hud._vitals.HealthBar.bar.value == 48, "Vitals did not follow changed maximum and damage.")
	_expect(hud._vitals.HealthBar.value.text == "! 48/240" and hud._critical, "Critical health lacks a non-colour warning.")
	_expect(player.thirst_bar == hud._vitals.ThirstBar.source, "Vitals replaced controller-owned source bars.")
	_expect(not progress_summary.visible and journal_entry.tooltip_text.contains("EP"), "Permanent discovery counts remain on screen or are not accessible at the book entry.")
	var before: Dictionary = player.export_runtime_state()
	for dimensions: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(800, 600)]:
		for scaling: float in [1.0, 1.25, 1.5]:
			root.size = dimensions
			root.content_scale_factor = scaling
			root.get_node("DisplaySettings").ui_scale = scaling
			await _frames(8)
			for language: String in ["de", "en"]:
				root.get_node("LocaleManager")._apply(language)
				await _frames(4)
				hud._process(1)
				_expect(journal_entry.get_theme_font_size("font_size") == roundi(13.0 * scaling), "Gameplay book font ignores configured UI scale: " + str(scaling))
				_expect(hud._vitals.HealthBar.value.get_theme_font_size("font_size") == roundi(12.0 * scaling), "Vital values ignore configured UI scale: " + str(scaling))
				_expect(not progress_summary.visible and journal_entry.tooltip_text == progress_summary.text, "Progression tooltip did not follow the language or progress.")
				map._update_snapshot()
				inspection._layout()
				await _frames(4)
				_expect(map.visible, "Minimap disappeared during gameplay.")
				var screen := Rect2(Vector2.ZERO, Vector2(dimensions))
				var map_rect := _physical(map._panel)
				var vital_rect := _physical(vitals)
				_expect(screen.encloses(map_rect) and screen.encloses(vital_rect), "Map or vital panel outside " + str(dimensions))
				_expect(map_rect.end.y + 8 <= vital_rect.position.y, "Map overlaps vitals.")
				_encounter_check(screen,map_rect,vital_rect,language)
				_expect(map._map.map_rect().size.x == map._map.map_rect().size.y, "Compact minimap distorts distances.")
				_expect(absf(map_rect.position.x - vital_rect.position.x) < 1, "Map and vitals lose their shared edge.")
				_expect(screen.encloses(_physical(progression)), "Progression dock outside viewport.")
				_expect(_physical(inspection._panel).end.y <= dimensions.y - 80, "Scan card enters home/action footer.")
				_expect(not _physical(inspection._panel).intersects(map_rect), "Scan card overlaps minimap.")
				target._panel.show()
				player.show_gameplay_message("Eine Spielmeldung mit genügend Text zum Prüfen des Zeilenumbruchs.")
				player.get_node("ProgressionHUD")._show_notification("Neue Art entdeckt · Entdeckungsbuch ansehen")
				hud._process(1)
				await _frames(4)
				var message: Control = player.find_child("GameplayMessage", true, false)
				var discovery: Control = player.find_child("DiscoveryNotification", true, false)
				_expect(_physical(message).get_center().y > screen.size.y * 0.5 and _physical(target._panel).end.y <= _physical(message).position.y, "Combat and feedback must stack in the lower HUD")
				_expect(not _physical(message).intersects(vital_rect), "Action feedback obscures vitals")
				_expect(not _physical(message).intersects(_physical(discovery)), "Gameplay and discovery messages overlap: " + str(dimensions) + " / " + str(scaling) + str(_physical(message)) + str(_physical(discovery)))
				_expect(not _physical(target._panel).intersects(_physical(progression)), "Combat header overlaps progression shortcuts.")
				player.get_node("ProgressionHUD")._on_behavior_rewarded({"outcome": "helped", "amount": 2, "track": "social"})
				_expect("Social points" in discovery.text if language == "en" else "Sozialpunkte" in discovery.text, "Reward HUD keeps the wrong language.")
				target._panel.hide()
				message.hide()
				discovery.hide()
				if scaling == 1.0 and language == "de": await _capture("hud-%dx%d.png" % [dimensions.x, dimensions.y])
				await _capture("hud-%dx%d-%s-%d.png" % [dimensions.x, dimensions.y, language, roundi(scaling*100)])
	_expect(player.export_runtime_state() == before, "HUD layout changed authoritative player state.")
	# Existing journal button really opens/closes the same shared book.
	root.size = Vector2i(1280, 720)
	root.content_scale_factor = 1.0
	player.set_physics_process(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.find_child("OpenDiscoveryJournal", true, false).pressed.emit()
	await _frames(4)
	_expect(journal.is_open and paused and not map.visible, "Journal action failed to pause/hide the map.")
	journal.close_journal()
	await create_timer(0.2).timeout
	_expect(not paused and map.visible, "Map did not return after closing the journal.")
	player.maximum_health = original_max
	# The editor detaches the campaign before deferred HUD work runs.
	# A queued reflow must leave that parked scene entirely alone.
	hud._request_layout()
	root.remove_child(scene)
	var parked := vitals.position - Vector2(0, 12)
	vitals.position = parked
	await _frames(2)
	_expect(vitals.position.is_equal_approx(parked), "Detached HUD applied an obsolete reflow.")
	scene.free()
	await _frames(4)
	_expect(get_nodes_in_group(&"minimap_hud").is_empty(), "Minimap leaked on scene exit.")
	await _sphere()
	for failure in failures: push_error(failure)
	print("HUD_LAYOUT_OK" if failures.is_empty() else "HUD_LAYOUT_FAILED")
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _sphere() -> void:
	var saves := root.get_node("SaveGameService")
	var flow := root.get_node("SessionFlow")
	var path: String = saves.create_slot("HUD Kugelkampagne", 15838, preload("res://world/space/cube_sphere.gd").MODE)
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	flow.load_game(path)
	var started := Time.get_ticks_msec()
	# Full distant terrain initialization can exceed 45 s on the native software
	# renderer. Match the campaign probes while retaining a bounded load wait.
	var load_limit: int = 90000 if DisplayServer.get_name() == "headless" else 150000
	while flow.loading and Time.get_ticks_msec() - started < load_limit: await process_frame
	if current_scene == null or current_scene.scene_file_path != "res://main/spherical_campaign.tscn" or not current_scene.world_initialized:
		print("HUD_STARTUP ", JSON.stringify(flow.startup_diagnostics()))
		_expect(false, "Real spherical campaign failed to load: " + saves.last_error)
		return
	_expect(get_nodes_in_group(&"minimap_hud").size() == 1, "Spherical campaign installed more than one minimap.")
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	root.get_node("LocaleManager")._apply("de")
	player = current_scene.player
	hud = player.get_node("HUDPresentation")
	map = get_first_node_in_group(&"minimap_hud")
	await create_timer(0.5).timeout
	_expect(map.visible, "Spherical minimap is hidden.")
	var first_steps: Control = flow.find_child("FirstStepsCard", true, false)
	_expect(_physical(first_steps).end.y <= 720 - 100, "Onboarding covers the home shortcut.")
	await _capture("hud-sphere-1280x720.png")
	await _campaign_modals()
	# Render the compact scanner with a real species; acquisition is covered by creature_scan_test.
	var creature: Node3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	creature.configure(2771337, 911227, Vector2i.ZERO, "forager")
	current_scene.add_child(creature)
	creature.set_physics_process(false)
	creature.position = player.position + Vector3(0, 0, -4)
	var inspection: Node = player.get_node("CreatureInspectionHUD")
	inspection.set_process(false)
	inspection._show_target(creature)
	_expect(inspection._detail.text.contains("Verhalten: "), "Known scan omitted the targeted behavior explanation.")
	root.get_node("LocaleManager")._apply("en")
	inspection._show_target(creature)
	_expect(inspection._detail.text.contains("Behavior: "), "Scan behavior did not translate to English.")
	root.get_node("LocaleManager")._apply("de")
	inspection._controls.text = tr("HUD_SCAN_CONTROLS") % "E"
	inspection._panel.show()
	player.inspection_mode_enabled = true
	for dimensions: Vector2i in [Vector2i(1280, 720), Vector2i(800, 600)]:
		root.size = dimensions
		await _frames(8)
		inspection._layout()
		await _frames(4)
		_expect(Rect2(Vector2.ZERO, Vector2(dimensions)).encloses(_physical(inspection._panel)), "Populated scan card is clipped.")
		_expect(not first_steps.is_visible_in_tree(), "Onboarding overlays the active scanner.")
		var tribe_entry: Control = current_scene.find_child("TribalAgeEntry", true, false)
		_expect(not tribe_entry.is_visible_in_tree(), "Tribe entry remains visible during scanning.")
		var home: Node = get_first_node_in_group(&"home_group_controller")
		_expect(not home.panel._hud.is_visible_in_tree(), "Home shortcut remains visible during scanning.")
		await _capture("hud-scan-%dx%d.png" % [dimensions.x, dimensions.y])
	# A book opened from scanning must return to scanning, with no shortcut flash.
	var journal: Node = get_first_node_in_group(&"discovery_journal")
	_expect(journal.open_journal(), "Scanner could not open the shared book.")
	await _frames(4)
	_expect_campaign_entries(false, "book opened from scanner")
	journal.close_journal()
	await create_timer(0.2).timeout
	_expect(not paused and player.inspection_mode_enabled, "Book changed scanner state or retained pause.")
	_expect_campaign_entries(false, "scanner after book close")
	player.inspection_mode_enabled = false
	inspection.set_process(true)
	await _frames(4)
	_expect_campaign_entries(true, "scanner closed")
	creature.queue_free()
	flow.return_to_title()
	await scene_changed
	await _frames(3)
	_expect(get_nodes_in_group(&"minimap_hud").is_empty(), "Spherical minimap leaked after returning to title.")

func _campaign_modals() -> void:
	var tribe: Node = get_first_node_in_group(&"tribe_controller")
	var home: Node = get_first_node_in_group(&"home_group_controller")
	var journal: Node = get_first_node_in_group(&"discovery_journal")
	var flow: Node = root.get_node("SessionFlow")
	for dimensions: Vector2i in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(800, 600)]:
		root.size = dimensions
		await _frames(4)
		_expect_campaign_entries(true, "gameplay " + str(dimensions))
		var entry: Button = tribe.panel.entry
		var placement := _physical(entry)
		_expect(not placement.intersects(_physical(map._panel)), "Tribe entry overlaps the minimap.")
		_expect(placement.end.x <= float(dimensions.x) - Layout.MARGIN + 1.0, "Age action lost its right margin.")
		_expect(entry.autowrap_mode == TextServer.AUTOWRAP_OFF and entry.size.x >= entry.get_minimum_size().x,
				"Phase action wraps or clips the current translation.")
		var mouse_before: int = Input.mouse_mode
		player.find_child("OpenDiscoveryJournal", true, false).pressed.emit()
		await _frames(4)
		_expect(journal.is_open and paused and not map.visible, "Campaign book did not own pause/hide map.")
		_expect_campaign_entries(false, "campaign book " + str(dimensions))
		_expect(not home.panel.open_panel() and not tribe.panel.open_confirmation() and paused, "Another HUD entry took over the book pause.")
		await _capture("hud-journal-%dx%d.png" % [dimensions.x, dimensions.y])
		journal.close_journal()
		await create_timer(0.2).timeout
		_expect(not paused and map.visible and Input.mouse_mode == mouse_before, "Campaign book did not restore pause/map/mouse.")
		_expect_campaign_entries(true, "book closed " + str(dimensions))
	# Own dialogs retain their pause and controls while the two HUD entries hide.
	_expect(home.panel.open_panel(), "Home dialog no longer opens.")
	await _frames(4)
	_expect(home.panel._surface.is_visible_in_tree() and paused, "Home dialog lost its own pause or surface.")
	_expect_campaign_entries(false, "home dialog")
	home.panel.close_panel()
	await create_timer(0.2).timeout
	_expect(not paused, "Home dialog retained pause after close.")
	_expect(tribe.panel.open_confirmation(), "Tribal confirmation no longer opens.")
	await _frames(4)
	_expect(tribe.panel.confirmation_open and tribe.panel._dialog.is_visible_in_tree() and paused, "Tribal confirmation lost its own pause or surface.")
	_expect_campaign_entries(false, "tribal confirmation")
	tribe.panel.cancel_confirmation()
	await create_timer(0.2).timeout
	_expect(not paused and int(root.get_node("GameState").current_phase) == 0, "Cancelling confirmation changed phase or retained pause.")
	flow.toggle_pause()
	await _frames(4)
	_expect(flow.pause_open and paused, "Pause menu did not open.")
	_expect_campaign_entries(false, "pause menu")
	flow.resume()
	await create_timer(0.2).timeout
	_expect(not paused and map.visible, "Pause menu did not restore gameplay.")
	_expect_campaign_entries(true, "pause menu closed")

func _expect_campaign_entries(expected: bool, context: String) -> void:
	var tribe: Node = get_first_node_in_group(&"tribe_controller")
	var home: Node = get_first_node_in_group(&"home_group_controller")
	_expect(tribe.panel.entry.is_visible_in_tree() == expected, "Tribe entry visibility during " + context)
	_expect(home.panel._hud.is_visible_in_tree() == expected, "Home shortcut visibility during " + context)

func _physical(control: Control) -> Rect2:
	var transform := control.get_global_transform_with_canvas()
	var factor := Layout.canvas_scale(control)
	return Rect2(transform.origin / factor, control.size * transform.get_scale() / factor)

func _frames(count: int) -> void:
	for i in range(count): await process_frame

func _capture(filename: String) -> void:
	if output.is_empty(): return
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(filename))

func _expect(condition: bool, message: String) -> void:
	if not condition: failures.append(message)


func _encounter_check(screen: Rect2, map_rect: Rect2, vital_rect: Rect2, language: String) -> void:
	var prompt := player.get_node("HUD/BehaviorActions")
	var data := {"relation":"wild","trust":35.0,"player_harmed":false,"need_origin":"none","health_ratio":1.0}
	var status := {"step":1,"ready":true,"playful":false,"temperament":"neugierig","response_remaining":0.0}
	var context := {"far":false,"healing":false,"hungry":false,"greeting":false,"threat":false}
	prompt.present(58.0,data,status,context)
	var box := _physical(prompt)
	_expect(screen.encloses(box) and not map_rect.intersects(box) and not vital_rect.intersects(box),
		"Encounter prompt clipped or covered a dock at " + str(screen))
	_expect(prompt.mouse_filter == Control.MOUSE_FILTER_IGNORE and prompt._view.key == "F"
		and not prompt._view.extra.is_empty(), "Optional social gesture or click-through lost")
	_expect(prompt._view.label == ("Wild · Neugierig" if language == "de" else "Wild · Curious"), "Wrong encounter locale")
	status.ready = false
	status.response_remaining = 0.7
	prompt.present(100.0,data,status,context)
	_expect(prompt._view.key.is_empty() and prompt._view.extra.is_empty() and prompt._view.action.ends_with("1 s"), "Gesture offered before the response")
	status.merge({"ready":true,"playful":true,"step":2},true)
	prompt.present(100.0,data,status,context)
	_expect(prompt._view.key == "Shift + F", "Playful reply offered the wrong key")
	data.need_origin = "environment"
	data.health_ratio = 0.45
	context.far = true
	prompt.present(100.0,data,status,context)
	_expect(prompt._view.key.is_empty(), "Help offered out of reach")
	context.far = false
	context.hungry = true
	prompt.present(100.0,data,status,context)
	_expect(prompt._view.key.is_empty(), "Help offered without food")
	context.hungry = false
	prompt.present(100.0,data,status,context)
	_expect(prompt._view.key == "H", "Missing help for injured animal")
	data.player_harmed = true
	prompt.present(100.0,data,status,context)
	_expect(prompt._view.key.is_empty(), "Help offered for self-caused injury")
	var field := {"tracking":true, "title":"Herde", "hint":"Gehen", "ratio":0.5,
		"bearing":Vector2.UP, "counter":"7 / 9 m", "color":0}
	prompt.present(53.0, {}, {}, {"field":field, "windows":{"counter":0.8,"combo":0.4},"effect":"7 s"})
	box = _physical(prompt)
	_expect(screen.encloses(box) and not map_rect.intersects(box) and not vital_rect.intersects(box),
			"Field actions cover map or vitals with both combat meters.")
	_expect(prompt.compact_tracking() == (screen.size.x < 1000.0), "Narrow guidance did not follow viewport.")
	prompt.present(99.5)
	_expect(not prompt.compact_tracking(), "Tutorial area not returned after tracking.")
	_expect(prompt.visible and prompt._view.trust < 0 and prompt._view.stamina == 99, "Lost recovering stamina")
	prompt.present(100.0)
	_expect(not prompt.visible, "Empty field prompt remains")
