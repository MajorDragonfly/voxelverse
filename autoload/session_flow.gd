extends Node

const Text = preload("res://core/localization/ui_text.gd")
const SpaceCatalog = preload("res://core/campaign/space_catalog_contract.gd")
signal menu_error(message: String)
signal world_started
signal startup_phase_changed(snapshot: Dictionary)

const Style = preload("res://ui/frontend/menu_style.gd")
const TITLE_SCENE: String = "res://ui/frontend/main_menu.tscn"
const SPHERE_SCENE: String = "res://main/spherical_campaign.tscn"
const CAMPAIGN_FLIGHT_SCENE: String = "res://space/testflight/test_flight.tscn"
const WORLD_SCENE: String = SPHERE_SCENE
# Retained only for historical regression scenes; public entry never selects it.
const LEGACY_TEST_SCENE: String = "res://core/diagnostics/legacy_world.tscn"
var _scene_load := preload("res://core/owned_scene_load.gd").new()
var _world_scene: String = WORLD_SCENE
var _shutting_down: bool = false
var managed: bool = false
var loading: bool = false
var pause_open: bool = false
var _layer: CanvasLayer
var _overlay: Control
var _content: VBoxContainer
var _message: Label
var _loading_label: Label
var _loading_bar: ProgressBar
var _previous_mouse: int = Input.MOUSE_MODE_CAPTURED
var _previous_pause: bool = false
var _load_started: int = 0
var _loading_scene: bool = false
var _preparing_world: bool = false
var _player: Node
var _player_mode: int = Node.PROCESS_MODE_INHERIT
var _resume_focus: Control
var _pause_page: String = "pause"
var _overlay_scroll: ScrollContainer
var _help_label: Label
var _travel_recovery: String = ""
var _startup_trace := preload("res://core/diagnostics/startup_trace.gd").new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().scene_changed.connect(_scene_changed)
	get_node("/root/LocaleManager").language_changed.connect(_language_changed)
	var args := OS.get_cmdline_user_args()
	if "--runtime-exit-frames" in args:
		var index: int = args.find("--runtime-exit-frames")
		if index + 1 < args.size():
			_smoke_exit(int(args[index + 1]))
	add_child.call_deferred(preload("res://ui/frontend/save_feedback.gd").new())
	add_child.call_deferred(preload("res://ui/frontend/first_steps.gd").new())

func enter_frontend() -> void:
	_first_hatch = false
	managed = true
	var saves := get_node("/root/SaveGameService")
	saves.session_managed = true
	saves.session_active = false
	saves.autosave_enabled = false
	get_tree().auto_accept_quit = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause_open = false
	loading = false
	if is_instance_valid(_layer):
		_layer.hide()

func latest_slot() -> Dictionary:
	for slot: Dictionary in get_node("/root/SaveGameService").list_slots():
		if slot.valid:
			return slot
	return {}

var nest_studio: Node
var _studio_layer: CanvasLayer
var _first_hatch := false
var _original_form := ""


func open_nest_studio(player: CharacterBody3D) -> void:
	if loading or get_tree().paused or is_instance_valid(nest_studio): return
	if get_tree().current_scene != player.get_parent() or player.is_dead: return
	# Keep the world, actors, cameras and region store attached. A private
	# viewport prevents the studio's lights and picking bodies leaking out.
	var packed := load("res://creatures/editor/creature_editor.tscn") as PackedScene
	if packed == null: return
	var layer := CanvasLayer.new()
	layer.layer = 96
	layer.process_mode = PROCESS_MODE_ALWAYS
	_studio_layer = layer
	var host := SubViewportContainer.new()
	host.stretch = true
	layer.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(viewport)
	add_child(layer)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	nest_studio = packed.instantiate()
	viewport.add_child(nest_studio)
	_original_form = nest_studio._visual_design_fingerprint()


func _resume_nest() -> void:
	var player: CharacterBody3D = get_tree().current_scene.player
	var changed: bool = _original_form != nest_studio._visual_design_fingerprint()
	nest_studio = null
	_studio_layer.hide()
	_studio_layer.queue_free()
	_original_form = ""
	var visual := player.get_node("CreatureRuntimeVisual")
	visual.reload_from_save()
	player.creature_design = visual.blueprint
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if changed: play_chapter(0)


func play_chapter(phase: int) -> void:
	var world := get_tree().current_scene
	if world == null or world.scene_file_path != SPHERE_SCENE or loading or world.has_node("ChapterShot"): return
	# The book releases its pause on the following input frame. Capturing
	# that transient pause would freeze the village when the shot ends.
	if phase > 0 and get_tree().paused:
		await get_tree().process_frame
		if not is_instance_valid(world) or world != get_tree().current_scene or loading or _shutting_down: return
		if world.has_node("ChapterShot") or get_node("/root/GameState").current_phase != phase: return
	var shot := preload("res://ui/frontend/chapter_shot.gd").new()
	shot.name = "ChapterShot"
	world.add_child(shot)
	shot.begin(world.player, phase)


func new_game(title: String, seed_value: int = 0, surface_mode: String = "cube_sphere_m1_v1", creature_template: Dictionary = {}, expedition: bool = false, design_first: bool = false) -> void:
	if _shutting_down or loading or not _at_title():
		return
	if surface_mode != "cube_sphere_m1_v1":
		menu_error.emit("Neue Abenteuer beginnen auf einem Kugelplaneten.")
		return
	_show_loading("Dein Abenteuer wird vorbereitet …")
	await get_tree().process_frame
	if _shutting_down: return
	var saves := get_node("/root/SaveGameService")
	if str(saves.create_slot(title, seed_value, surface_mode, creature_template, expedition)).is_empty():
		_fail_loading("Neues Spiel konnte nicht gespeichert werden. " + str(saves.last_error))
		return
	if design_first:
		_first_hatch = true
		loading = false
		_preparing_world = false
		_layer.hide()
		_finish_startup_trace("design")
		if get_tree().change_scene_to_file("res://creatures/editor/creature_editor.tscn") != OK:
			_first_hatch = false
			_fail_loading(tr("EDITOR_STATUS_WORLD_FAILED"))
		return
	await _request_world()

func load_game(path: String) -> void:
	if _shutting_down or loading or not _at_title():
		return
	_show_loading("Spielstand wird geladen …")
	await get_tree().process_frame
	if _shutting_down: return
	var saves := get_node("/root/SaveGameService")
	var playable: String = saves.prepare_playable_slot(path)
	if playable.is_empty() or not bool(saves.select_slot(playable)):
		_fail_loading("Laden fehlgeschlagen. " + str(saves.last_error))
		return
	if get_node("/root/GameState").campaign.data.has(preload("res://space/fleet/fleet_state.gd").FIELD):
		loading = false
		_layer.hide()
		if get_tree().change_scene_to_file("res://space/fleet/fleet_trial.tscn") != OK:
			_fail_loading("Flottentest konnte nicht geöffnet werden.")
		else:
			_finish_startup_trace("redirected")
		return
	await _request_world()

func return_from_editor() -> Error:
	if is_instance_valid(nest_studio):
		_resume_nest.call_deferred()
		return OK
	var scene := get_tree().current_scene
	if _shutting_down or loading or scene == null or not (scene.scene_file_path.begins_with("res://creatures/editor/") or scene.scene_file_path.begins_with("res://civilization/buildings/")):
		return ERR_BUSY
	var saves := get_node("/root/SaveGameService")
	if not saves.session_active or get_node("/root/GameState").campaign_scene() != SPHERE_SCENE:
		return get_tree().change_scene_to_file(TITLE_SCENE)
	if not saves.save_now(): return ERR_CANT_CREATE
	if not _first_hatch: saves.queue_editor_return()
	_show_loading("Deine Kreatur kehrt in die Kampagne zurück …")
	_request_world()
	return OK

func return_from_planet_lab() -> void:
	if _shutting_down or loading: return
	var saves := get_node("/root/SaveGameService")
	# Diagnostic worlds never write their player pose into the campaign.
	if not saves.session_active or get_node("/root/GameState").campaign_scene() != SPHERE_SCENE:
		get_tree().change_scene_to_file(TITLE_SCENE)
		return
	_show_loading("Deine Kampagne wird fortgesetzt …")
	if not saves.load_now():
		_fail_loading("Laden fehlgeschlagen. " + str(saves.last_error))
		return
	await _request_world()

func travel_to_planet(system_seed: int, planet_index: int, world_seed: int, body_id: String = "") -> bool:
	var scene := get_tree().current_scene
	if _shutting_down or loading or scene == null or scene.scene_file_path != SPHERE_SCENE: return false
	var state: Node = get_node("/root/GameState")
	if body_id == state.active_body_id or (body_id.is_empty() and system_seed == state.system_seed and world_seed == state.world_seed): return false
	managed = true
	var saves: Node = get_node("/root/SaveGameService")
	var previous_mode: int = scene.process_mode
	var previous_autosave: bool = saves.autosave_enabled
	_show_loading("Abreise und Dorfwege werden gesichert …")
	# Pause gameplay while both route checks AND held-animal attendance still
	# need source collision. Disabling the scene removes CollisionObject3D
	# shapes and would incorrectly omit every held animal from far production.
	get_tree().paused = true
	saves.autosave_enabled = false
	var controller: Node = get_tree().get_first_node_in_group(&"tribe_controller")
	var navigation_ready: bool = controller == null or not controller._active or await controller.finish_navigation_for_departure()
	if not navigation_ready:
		saves.last_error = "Die Dorfwege konnten noch nicht vollständig gesichert werden."
	if not navigation_ready or not await saves.prepare_body_departure(controller):
		scene.process_mode = previous_mode
		saves.autosave_enabled = previous_autosave
		loading = false
		_finish_startup_trace("failed", saves.last_error)
		pause_open = true
		get_tree().paused = true
		_show_pause()
		_message.text = saves.last_error
		return false
	# Ownership/attendance and the complete source checkpoint are now durable.
	# Only then remove collision and release the old generation's host.
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().paused = false
	# Destroy old generation owners before the active body or origin changes.
	await _release_world()
	if not await saves.prepare_body_target(system_seed, planet_index, world_seed, body_id):
		await _fail_loading("Reiseziel nicht verfügbar. " + saves.last_error)
		return false
	pause_open = false
	await _request_world()
	return true


func begin_campaign_flight() -> bool:
	var scene := get_tree().current_scene
	if _shutting_down or loading or scene == null or scene.scene_file_path != SPHERE_SCENE: return false
	managed = true
	var saves: Node = get_node("/root/SaveGameService")
	if not campaign_flight_departure_problem().is_empty():
		pause_open = true
		get_tree().paused = true
		_show_pause("ExpeditionFlight")
		_message.text = Text.text("SPACE_CAMPAIGN_UNMAPPED")
		return false
	var previous_mode: int = scene.process_mode
	var previous_autosave: bool = saves.autosave_enabled
	_show_loading(Text.text("SPACE_CAMPAIGN_PREPARE"))
	get_tree().paused = true
	saves.autosave_enabled = false
	var controller: Node = get_tree().get_first_node_in_group(&"tribe_controller")
	var navigation_ready: bool = controller == null or not controller._active or await controller.finish_navigation_for_departure()
	if not navigation_ready:
		saves.last_error = Text.text("SPACE_CAMPAIGN_ROUTE_BUSY")
	if not navigation_ready or not await saves.prepare_body_departure(controller):
		scene.process_mode = previous_mode
		saves.autosave_enabled = previous_autosave
		loading = false
		_preparing_world = false
		pause_open = true
		get_tree().paused = true
		_show_pause("ExpeditionFlight")
		_message.text = saves.last_error
		return false
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	pause_open = false
	get_tree().paused = false
	await _release_world()
	loading = false
	_preparing_world = false
	_layer.hide()
	if get_tree().change_scene_to_file(CAMPAIGN_FLIGHT_SCENE) != OK:
		_show_loading(Text.text("SPACE_CAMPAIGN_RETURNING"))
		if saves.rollback_body_transfer(): await _request_world()
		else: await _fail_loading(Text.text("SPACE_CAMPAIGN_START_FAILED"))
		return false
	return true


func campaign_flight_departure_problem() -> String:
	var address: Variant = get_node("/root/GameState").get_current_body_record().get(SpaceCatalog.ADDRESS_FIELD, {})
	return SpaceCatalog.validate_address(address)


func land_campaign_flight(destination: Dictionary) -> bool:
	var scene := get_tree().current_scene
	var saves: Node = get_node("/root/SaveGameService")
	if _shutting_down or loading or scene == null or scene.scene_file_path != CAMPAIGN_FLIGHT_SCENE or not saves.session_active:
		return false
	for field in ["system_seed", "planet_index", "world_seed", "body_id", "catalog_system_id", "catalog_body_id"]:
		if not destination.has(field): return false
	_show_loading(Text.text("SPACE_CAMPAIGN_LANDING"))
	get_tree().paused = true
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	if not await saves.prepare_body_target(int(destination.system_seed), int(destination.planet_index),
		int(destination.world_seed), str(destination.body_id)):
		scene.process_mode = Node.PROCESS_MODE_INHERIT
		get_tree().paused = false
		loading = false
		_preparing_world = false
		_layer.hide()
		return false
	var body: Dictionary = get_node("/root/GameState").get_current_body_record()
	body["space_catalog_address"] = {"schema": 1,
		"catalog_system_id": str(destination.catalog_system_id),
		"catalog_body_id": str(destination.catalog_body_id)}
	get_tree().paused = false
	await _release_world()
	await _request_world()
	return true


func request_campaign_flight_landing(destination: Dictionary, flight_scene: Node) -> void:
	var source: WeakRef = weakref(flight_scene)
	if await land_campaign_flight(destination): return
	var active: Variant = source.get_ref()
	if is_instance_valid(active) and active.is_inside_tree():
		active.campaign_landing_failed()


func cancel_campaign_flight_to_title() -> bool:
	var saves: Node = get_node("/root/SaveGameService")
	if not saves.session_active or saves._body_transfer.is_empty(): return false
	if not _save(): return false
	var checkpoint: Dictionary = saves._body_transfer.duplicate(true)
	if not saves.rollback_body_transfer(): return false
	if _open_title_after_save(): return true
	saves._body_transfer = checkpoint
	return false

func _release_world() -> void:
	var previous := get_tree().current_scene
	if previous != null:
		get_tree().current_scene = null
		get_tree().root.remove_child(previous)
		previous.queue_free()
	_player = null
	await get_tree().process_frame

func _request_world() -> void:
	if _shutting_down or _scene_load.is_active(): return
	# GameState defers its generator rebuild. Finish it before scene _ready.
	_startup_phase("state_settle")
	await get_tree().process_frame
	if _shutting_down or _scene_load.is_active(): return
	_loading_label.text = "Welt wird geladen …"
	_world_scene = get_node("/root/GameState").campaign_scene()
	if _world_scene != SPHERE_SCENE:
		_fail_loading("Dieser ältere Spielstand muss zuerst auf einen Kugelplaneten übertragen werden. Das Original bleibt erhalten.")
		return
	var state: Node = get_node("/root/GameState")
	_startup_trace.set_context({"scene": _world_scene, "seed": state.world_seed,
		"body_id": state.active_body_id, "resource_cached": ResourceLoader.has_cached(_world_scene)})
	_startup_phase("threaded_load")
	var error: Error = _scene_load.begin(_world_scene)
	if error != OK:
		_fail_loading("Die Spielwelt konnte nicht geladen werden: " + error_string(error))
		return
	_loading_bar.indeterminate = true
	_loading_scene = true
	_preparing_world = false

func _process(_delta: float) -> void:
	if _shutting_down or not loading:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _preparing_world: return
	if _loading_scene:
		if not _scene_load.is_active():
			_loading_scene = false
			_fail_loading("Die Spielwelt konnte nicht gelesen werden. Dein Spielstand bleibt erhalten.")
		elif _scene_load.is_ready():
			_loading_scene = false
			var scene: PackedScene = _scene_load.take()
			_loading_bar.indeterminate = false
			if scene == null:
				_fail_loading("Die Spielwelt ist nicht verfügbar.")
				return
			_loading_label.text = "Gelände am Startpunkt wird aufgebaut …"
			_loading_bar.hide()
			_startup_phase("scene_instantiation")
			var error: Error = get_tree().change_scene_to_packed(scene)
			if error != OK:
				_fail_loading("Die Spielwelt konnte nicht geöffnet werden: " + error_string(error))
			else:
				_startup_phase("scene_ready")
		return
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path == _world_scene:
		var manager := scene if _world_scene == SPHERE_SCENE else scene.get_node_or_null("WorldManager")
		if manager != null and bool(manager.get("world_initialized")):
			_finish_loading()
		elif Time.get_ticks_msec() - _load_started > 180000:
			_fail_loading("Der Startpunkt konnte nicht aufgebaut werden. Dein Spielstand bleibt erhalten.")

func _scene_changed() -> void:
	if not managed:
		return
	var settings := get_node("/root/DisplaySettings")
	settings.close_menu()
	var scene := get_tree().current_scene
	if loading and scene != null and scene.scene_file_path == _world_scene:
		_startup_phase("start_terrain")
		_player = get_tree().get_first_node_in_group(&"player")
		if _player != null:
			_player_mode = _player.process_mode
			_player.process_mode = Node.PROCESS_MODE_DISABLED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Editors and the lab own their scene-specific controls. They inherit the
	# selected campaign without turning the title screen into an active save.

func _finish_loading() -> void:
	_startup_phase("arrival")
	var saves := get_node("/root/SaveGameService")
	if not saves.complete_body_arrival():
		_fail_loading("Die Ankunft konnte nicht gespeichert werden. " + saves.last_error)
		return
	loading = false
	_loading_bar.indeterminate = false
	_layer.hide()
	if is_instance_valid(_player):
		_player.process_mode = _player_mode
	_player = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	saves.autosave_enabled = true
	saves.schedule_autosave(2.0)
	if not _travel_recovery.is_empty():
		get_node("SaveFeedback")._show_status("Reise abgebrochen · dein Ausgangsort wurde wiederhergestellt.", Color("f2b09b"), 10.0)
		_travel_recovery = ""
	_finish_startup_trace("ready")
	if _first_hatch:
		_first_hatch = false
		play_chapter(0)
	world_started.emit()

func _fail_loading(message: String) -> void:
	_loading_scene = false
	await _scene_load.discard(get_tree())
	if _shutting_down: return
	if is_instance_valid(_loading_bar): _loading_bar.indeterminate = false
	_finish_startup_trace("failed", message)
	var saves: Node = get_node("/root/SaveGameService")
	if not saves._body_transfer.is_empty():
		_loading_scene = false
		_preparing_world = true
		await _release_world()
		if saves.rollback_body_transfer():
			_travel_recovery = message
			_loading_label.text = "Die Reise wurde abgebrochen. Dein Ausgangsort wird wiederhergestellt …"
			_load_started = Time.get_ticks_msec()
			_startup_trace.begin()
			startup_phase_changed.emit(startup_diagnostics())
			await _request_world()
			return
	loading = false
	_loading_scene = false
	_preparing_world = false
	get_node("/root/SaveGameService").session_active = false
	_layer.hide()
	if not _at_title():
		get_tree().paused = false
		get_tree().change_scene_to_file(TITLE_SCENE)
		await get_tree().scene_changed
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu_error.emit(message)

func can_pause() -> bool:
	if not is_inside_tree() or not managed or loading or is_instance_valid(nest_studio):
		return false
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path in [SPHERE_SCENE, LEGACY_TEST_SCENE]

func can_open_pause() -> bool:
	if not can_pause():
		return false
	if not get_tree().paused:
		return true
	# Tactical pause has no modal dialog. Keep it when the menu returns.
	var tribe := get_tree().get_first_node_in_group(&"tribe_controller")
	return tribe != null and is_instance_valid(tribe.panel) and tribe.panel.owns_world_pause()

func toggle_pause() -> void:
	if pause_open:
		back()
	elif can_open_pause():
		var feedback := get_node_or_null("SaveFeedback")
		if feedback != null: feedback.capture_before_pause()
		_previous_pause = get_tree().paused
		_previous_mouse = Input.mouse_mode
		pause_open = true
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_show_pause()

func back() -> void:
	if _pause_page != "pause":
		var origin := {"travel": "TravelDestinations", "help": "PauseControls", "first_steps": "PauseFirstSteps"}
		var focus_name: String = origin.get(_pause_page, "ResumeGame")
		_show_pause(focus_name)
	else:
		resume()

func _show_pause(focus_name: String = "ResumeGame") -> void:
	_pause_page = "pause"
	_prepare_overlay()
	_wordmark(3)
	var title := Style.label(_content, "Eine kurze Pause.", 25)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var slot_label := Style.paragraph(_content, get_node("/root/SaveGameService").slot_name, 19)
	slot_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_resume_focus = Style.button(_content, "Weiterspielen", resume, "ResumeGame", true)
	Style.button(_content, "Einstellungen", _show_settings, "PauseSettings")
	var help := HBoxContainer.new()
	help.add_theme_constant_override("separation", 12)
	_content.add_child(help)
	for item: Array in [["Steuerung", _show_help, "PauseControls"], ["Erste Schritte", _show_first_steps, "PauseFirstSteps"]]:
		Style.button(help, item[0], item[1], item[2]).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(HSeparator.new())
	var actions := GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 12)
	actions.add_theme_constant_override("v_separation", 12)
	_content.add_child(actions)
	Style.button(actions, "Spiel speichern", _save_from_menu, "SaveGame").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if get_tree().current_scene.scene_file_path == SPHERE_SCENE:
		Style.button(actions, "AW_CHART", _show_travel, "TravelDestinations").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		Style.button(actions, "SPACE_CAMPAIGN_ENTRY", begin_campaign_flight, "ExpeditionFlight").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Style.button(actions, "PT17_PAUSE_TITLE", return_to_title, "ReturnToTitle").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Style.button(actions, "PT17_PAUSE_QUIT", request_quit, "QuitGame").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for container: Container in [_content, help, actions]:
		for child in container.get_children():
			if child is Button:
				child.custom_minimum_size.y = 48
				child.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				child.add_theme_font_size_override("font_size", 19)
	Style.paragraph(_content, "PT17_PAUSE_SAVE_HINT", 16)
	_message = Style.paragraph(_content, "", 17)
	_message.add_theme_color_override("font_color", Style.ACCENT)
	_overlay.find_child(focus_name, true, false).grab_focus()

func _show_settings() -> void:
	get_node("/root/DisplaySettings").open_menu(3)

func settings_visibility_changed(visible: bool) -> void:
	# Keep one visible menu while retaining this owner's pause and focus.
	if pause_open and is_instance_valid(_layer):
		_layer.visible = not visible

func _show_travel() -> void:
	_pause_page = "travel"
	_prepare_overlay()
	Style.label(_content, "AW_CHART", 30, Style.ACCENT)
	var state: Node = get_node("/root/GameState")
	var chart := preload("res://ui/frontend/system_chart.gd").new()
	chart.custom_minimum_size.y = 336
	_content.add_child(chart)
	chart.show_system(state.system_seed, state.current_planet_index)
	Style.paragraph(_content, "AW_CHART_HELP", 16)
	var visit := Style.button(_content, "AW_VISIT", func():
		var planet: Dictionary = chart.system.planets[chart.selected]
		travel_to_planet(state.system_seed, chart.selected, planet.planet_seed), "VisitWorld")
	visit.disabled = true
	chart.selected_planet.connect(func(index: int):
		visit.disabled = chart.system.planets[index].planet_seed == state.world_seed)
	Style.button(_content, "Zurück zur Pause", back, "BackToPause").grab_focus()

func _show_help() -> void:
	_pause_page = "help"
	_prepare_overlay()
	Style.label(_content, "STEUERUNG", 32, Style.ACCENT)
	_help_label = Style.paragraph(_content, controls_text(), 22)
	Style.button(_content, "Zurück zur Pause", back, "BackToPause").grab_focus()

func _show_first_steps() -> void:
	_pause_page = "first_steps"
	_prepare_overlay()
	get_node("FirstSteps").build_help(_content)
	Style.button(_content, "Zurück zur Pause", back, "BackToPause").grab_focus()

func resume() -> void:
	if not pause_open:
		return
	get_node("/root/DisplaySettings").close_menu()
	pause_open = false
	_layer.hide()
	get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse

func _save_from_menu() -> void:
	var saves := get_node("/root/SaveGameService")
	var message := _message
	var button := _content.find_child("SaveGame", true, false) as Button
	if is_instance_valid(button): button.disabled = true
	if is_instance_valid(message): message.text = "Wird gespeichert …"
	# Another save may be finishing when the user opens Pause. Never race
	# two writers. A transition that closes this overlay saves its own state.
	if saves.background_save_pending():
		await saves.background_save_finished
		await get_tree().process_frame
		if not pause_open or not is_instance_valid(message) or message != _message: return
	var saved: bool = saves.request_background_save()
	if saved and saves.background_save_pending():
		saved = await saves.background_save_finished
	if is_instance_valid(button): button.disabled = false
	if is_instance_valid(message) and message == _message:
		message.text = "Spielstand gespeichert." if saved else "Speichern fehlgeschlagen. Dein Spiel bleibt geöffnet."


func _save() -> bool:
	var saved: bool = bool(get_node("/root/SaveGameService").save_now())
	if is_instance_valid(_message):
		_message.text = "Spielstand gespeichert." if saved else "Speichern fehlgeschlagen. Dein Spiel bleibt geöffnet."
	return saved

func return_to_title() -> bool:
	if loading or not _save():
		return false
	return _open_title_after_save()


func _open_title_after_save() -> bool:
	get_node("/root/DisplaySettings").close_menu()
	get_node("/root/SaveGameService").session_active = false
	pause_open = false
	_layer.hide()
	get_tree().paused = false
	var error: Error = get_tree().change_scene_to_file(TITLE_SCENE)
	if error != OK:
		get_node("/root/SaveGameService").session_active = true
		toggle_pause()
		_message.text = "Das Hauptmenü konnte nicht geöffnet werden."
		return false
	return true

func request_quit() -> void:
	if loading:
		return
	if _at_title():
		await preload("res://core/runtime_shutdown.gd").finish(get_tree())
		return
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path in [
		"res://space/fleet/fleet_trial.tscn", CAMPAIGN_FLIGHT_SCENE
	]:
		var saves := get_node("/root/SaveGameService")
		if scene.scene_file_path == CAMPAIGN_FLIGHT_SCENE and saves.session_active:
			if not saves.save_now(): return
			if not saves._body_transfer.is_empty() and not saves.rollback_body_transfer(): return
		await preload("res://core/runtime_shutdown.gd").finish(get_tree())
		return
	if scene != null and scene.has_method("save_lab"):
		if bool(scene.call("save_lab")):
			await preload("res://core/runtime_shutdown.gd").finish(get_tree())
		return
	if can_pause():
		if not pause_open:
			toggle_pause()
		if _save():
			await preload("res://core/runtime_shutdown.gd").finish(get_tree())
		return
	# An editor can hold an unsaved working blueprint. Let its own Back/Save
	# action finish the edit before a window-close discards the scene.
	get_node("/root/DisplaySettings").open_menu()
	get_node("/root/DisplaySettings")._message.text = "Bitte den Entwurf im Editor speichern und zum Spiel zurückkehren."

func _notification(what: int) -> void:
	if managed and what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_quit()

func _input(event: InputEvent) -> void:
	# During loading, no hotkey may open an editor, save, or move the player.
	if loading:
		get_viewport().set_input_as_handled()

func _at_title() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == TITLE_SCENE

func _show_loading(text: String) -> void:
	loading = true
	_preparing_world = true
	_load_started = Time.get_ticks_msec()
	_startup_trace.begin()
	startup_phase_changed.emit(startup_diagnostics())
	_prepare_overlay()
	_wordmark(5)
	_loading_label = Style.paragraph(_content, text, 25)
	_loading_label.add_theme_color_override("font_color", Style.TEXT)
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_bar = ProgressBar.new()
	_loading_bar.show_percentage = false
	_loading_bar.custom_minimum_size.y = 6
	_loading_bar.indeterminate = true
	_content.add_child(_loading_bar)
	var hint := Style.paragraph(_content, "Deine Welt entsteht Schritt für Schritt.\nMit Esc erreichst du im Spiel jederzeit das Pausemenü.", 17)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _wordmark(pitch: int) -> void:
	var mark := preload("res://ui/frontend/title_mark.gd").new()
	mark.custom_minimum_size = Vector2(pitch * 80, pitch * 12)
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_content.add_child(mark)

func startup_diagnostics() -> Dictionary:
	return _startup_trace.snapshot()

func _startup_phase(id: String) -> void:
	_startup_trace.phase(id)
	startup_phase_changed.emit(startup_diagnostics())

func _finish_startup_trace(status: String, error: String = "") -> void:
	_startup_trace.finish(status, error)
	startup_phase_changed.emit(startup_diagnostics())

func _prepare_overlay() -> void:
	if not is_instance_valid(_layer):
		_layer = CanvasLayer.new()
		_layer.name = "SessionMenu"
		_layer.layer = 80
		_layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_layer)
		_overlay = Control.new()
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_overlay.theme = Style.theme()
		_layer.add_child(_overlay)
		get_viewport().size_changed.connect(_layout_overlay)
	for child in _overlay.get_children():
		_overlay.remove_child(child)
		child.queue_free()
	var dimmer := ColorRect.new()
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(Style.INK, 1.0 if loading else 0.68)
	dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(dimmer)
	if loading:
		var journey := preload("res://ui/frontend/travel_sky.gd").new()
		dimmer.add_child(journey)
		journey.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override("panel", Style.Trim.frame("leather", 25, "normal", 21))
	center.add_child(panel)
	_overlay_scroll = ScrollContainer.new()
	_overlay_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_overlay_scroll.follow_focus = true
	panel.add_child(_overlay_scroll)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 14 if loading else 10)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_scroll.add_child(_content)
	_content.minimum_size_changed.connect(_layout_overlay)
	_layout_overlay.call_deferred()
	_layer.show()

func _layout_overlay() -> void:
	if not is_instance_valid(_overlay_scroll) or not is_instance_valid(_content):
		return
	var available := get_viewport().get_visible_rect().size - Vector2(96, 96)
	_overlay_scroll.custom_minimum_size = Vector2(minf(680, available.x), minf(_content.get_combined_minimum_size().y, available.y))

func controls_text() -> String:
	var preferences = preload("res://core/input_preferences.gd")
	return preferences.hint("BIND_CONTROLS_HELP") % [
		preferences.binding_label("move_forward"), preferences.binding_label("move_back"),
		preferences.binding_label("move_left"), preferences.binding_label("move_right"),
		preferences.binding_label("jump"), preferences.binding_label("inspection_mode"),
		preferences.binding_label("primary_action"), preferences.binding_label("bite_action")]

func _language_changed(_locale: String) -> void:
	if is_instance_valid(_help_label):
		_help_label.text = controls_text()


func _smoke_exit(frames: int) -> void:
	# Native release probes use normal startup and normal audio teardown.
	for index in clampi(frames, 1, 3600):
		await get_tree().process_frame
	await preload("res://core/runtime_shutdown.gd").finish(get_tree())


func prepare_shutdown() -> void:
	# Stop scene publication and retire the loader while its main-thread
	# callbacks can still run. Normal window-close already rejects loading.
	_shutting_down = true
	_loading_scene = false
	_preparing_world = true
	if not _scene_load.is_active(): return
	await _scene_load.discard(get_tree())

func _exit_tree() -> void:
	# A scene reset can remove this owner while the tree keeps running. The
	# helper retains itself until its worker finishes; no active blocking join.
	_scene_load.discard(get_tree())
