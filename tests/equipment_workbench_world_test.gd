extends "res://tests/tribal_guidance_world_test.gd"
## Regular campaign, actual resident input/work, common save and cold process.
const Equipment = preload("res://world/tribe/resident_equipment_model.gd")
const BenchSources = preload("res://world/tribe/local_resource_source_model.gd")
const BenchText = preload("res://core/localization/ui_text.gd")
const BenchMigration = preload("res://core/campaign/spherical_migration.gd")
const CHECKPOINT: String = "user://equipment-workbench-world.json"
var detail: PanelContainer
var _native_bench_capture: bool = false
var _bench_previous_disable_3d: bool = false
var _bench_draws: int = 0
var _bench_capture_targets: Array[Control] = []

func _run() -> void:
	flow = root.get_node("SessionFlow")
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	saves.autosave_enabled = false
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280, 720)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--capture" in args:
		capture_dir = args[args.find("--capture") + 1]
		DirAccess.make_dir_recursive_absolute(capture_dir)
	_native_bench_capture = not capture_dir.is_empty() and DisplayServer.get_name() != "headless"
	if _native_bench_capture:
		_bench_previous_disable_3d = root.disable_3d
		RenderingServer.frame_post_draw.connect(func() -> void: _bench_draws += 1)
		# Only unrecorded raster work is suspended. Original physics, input,
		# navigation, scene loading and watchdogs remain live in both processes.
		root.disable_3d = true
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	if "--bench-cold" in args:
		await _cold_bench()
		await _finish()
		return
	_expect(Playtest.start(flow), "Regular sphere setup did not start")
	await _until(func() -> bool:
		var candidate: Node = current_scene.get_node_or_null("Nest/Tribe")
		return candidate != null and candidate.panel.confirmation_open, 90000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null or not tribe.panel.confirmation_open:
		_expect(false, "Regular sphere did not reach ordinary tribal confirmation")
		await _finish()
		return
	tribe.panel.confirm.pressed.emit()
	if not await _wait_for_tribe("bench initial activation"):
		await _finish()
		return
	# Real public gathering supplies both the existing shared unlock and recipe.
	await _gather_bench("wood", 9)
	await _gather_bench("stone", 6)
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Workers could not return before finite gathering")
	await _work_until("bench workers home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)
	await _work_until("bench finite admission", func() -> bool: return tribe.village().economy.has(BenchSources.FIELD), 45000)
	var finite: Array[String] = []
	for source: Dictionary in BenchSources.sources(tribe.village(), "flint"):
		if source.remaining == 1 and tribe.resource_areas.reachable(tribe.village().members[0], source): finite.append(source.id)
	if finite.size() < 2:
		_expect(false, "Real shared tool prerequisite lacks two reachable finite flints")
		await _finish()
		return
	for identity: String in finite.slice(0, 2): _expect(tribe.resource_areas.source_workers(identity, 1), "Actual finite source command failed")
	await _work_until("bench finite delivery", func() -> bool: return tribe.village().stock.flint == 2, 45000)
	_expect(tribe.village().stock.flint == 2, "Finite flint did not physically arrive")
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Workers could not return before shared tool")
	await _work_until("bench shared tool home", func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 25000)
	await _click(tribe.panel._buttons.tool)
	await _work_until("bench shared tool", func() -> bool: return tribe.village().tools == 1, 45000)
	if tribe.village().tools != 1:
		_expect(false, "Actual shared tool did not finish")
		await _finish()
		return
	var identity: String = tribe.village().members[1].id
	tribe.select_member(identity)
	_expect(tribe.issue_order("move", tribe.anchor()), "Bench resident could not return home")
	await _work_until("bench arrival", func() -> bool: return tribe.member_record(identity).order == "wait" and tribe.member_record(identity).cargo == "", 25000)
	tribe.set_physics_process(false)
	detail = tribe.panel._resident_detail
	tribe.panel.refresh()
	var stock: Dictionary = tribe.village().stock.duplicate(true)
	# An actual failed writer restores both escrow and the worker binding.
	var path: String = saves.save_path
	var blocker: FileAccess = FileAccess.open("user://bench-blocker", FileAccess.WRITE)
	blocker.store_string("not a directory")
	blocker.close()
	saves.save_path = "user://bench-blocker/save.json"
	var before: Dictionary = tribe.village().duplicate(true)
	_expect(not tribe.resident_equipment_command(_bench_request(identity, "craft", {"kind": "stone_tool"})).ok and tribe.village() == before, "Failed bench start changed escrow or worker")
	saves.save_path = path
	await _click(detail.craft_button)
	_expect(detail.last_result.get("ok", false) and Equipment.items(tribe.village()).is_empty() and Equipment.bound(tribe.village(), identity), "Bench input created an instant item or failed")
	_expect(tribe.village().stock.wood == stock.wood - 3 and tribe.village().stock.stone == stock.stone - 2, "Bench input did not reserve original recipe")
	var original_job: String = Equipment.job(tribe.village()).id
	_expect(not tribe.issue_order("wood") and not tribe.assign_profession("forester"), "Bound crafter accepted competing work")
	_expect(tribe.domestication.offer("missing-animal").code == "handler_busy", "Bound crafter accepted concurrent animal handling")
	await _click(detail.craft_control)
	tribe.set_physics_process(true)
	var held: Dictionary = Equipment.job(tribe.village()).duplicate(true)
	await _frames(12)
	_expect(Equipment.job(tribe.village()) == held, "Paused craft advanced")
	if not capture_dir.is_empty():
		tribe.panel.toggle_game_pause()
		_expect(paused and tribe.panel.owns_world_pause(), "Paused craft view did not freeze world")
		await _bench_views("bench-craft-paused")
		tribe.panel.toggle_game_pause()
	tribe.set_physics_process(false)
	await _click(detail.craft_cancel)
	_expect(Equipment.job(tribe.village()).is_empty() and tribe.village().stock == stock and Equipment.items(tribe.village()).is_empty(), "Cancelled work did not return exact reserved material")
	await _click(detail.craft_button)
	_expect(Equipment.job(tribe.village()).id != original_job, "New work reused cancelled identity")
	tribe.set_physics_process(true)
	await _work_until("actual personal bench work", func() -> bool: return float(Equipment.job(tribe.village()).get("progress", 0.0)) >= 1.0, 10000)
	tribe.panel.toggle_game_pause()
	_expect(paused and tribe.panel.owns_world_pause(), "Public tactical pause did not freeze bench work")
	held = tribe.village().duplicate(true)
	await _frames(12)
	_expect(tribe.village() == held and Equipment.items(tribe.village()).is_empty(), "World pause advanced craft or created a result")
	await _bench_views("bench-held")
	_expect(saves.save_now(), "Midwork shared campaign save failed: " + saves.last_error)
	var saved: Dictionary = saves._read_save(path)
	_expect(saves._validate_save(saved).is_empty(), "Midwork file is invalid")
	_expect(Atomic.write(CHECKPOINT, {"path": path, "worker": identity, "equipment": tribe.village()[Equipment.FIELD].duplicate(true), "stock": tribe.village().stock.duplicate(true)}, false) == OK, "Cannot save cold continuation expectation")
	flow.return_to_title()
	await scene_changed
	var arguments: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://"), "--script", get_script().resource_path]
	if DisplayServer.get_name() == "headless": arguments.append("--headless")
	else: arguments.append_array(["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--resolution", "1280x720"])
	arguments.append_array(["--", "--bench-cold"])
	if not capture_dir.is_empty(): arguments.append_array(["--capture", capture_dir])
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), arguments, output, true)
	print(output)
	_expect(code == 0 and str(output).contains("EQUIPMENT_BENCH_WORLD_COLD_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Actual cold bench continuation failed")
	if failures.is_empty(): print("EQUIPMENT_BENCH_WORLD_PASSED")
	await _finish()

func _bench_request(identity: String, action: String, extra: Dictionary = {}) -> Dictionary:
	return {"village_id": tribe.village().id, "resident_id": identity, "action": action}.merged(extra)

func _gather_bench(resource: String, target: int) -> void:
	tribe.select_all()
	_expect(tribe.issue_order(resource), "Actual bench material order rejected: " + resource)
	await _work_until("bench material " + resource, func() -> bool: return int(tribe.village().stock.get(resource, 0)) >= target, 45000)
	_expect(int(tribe.village().stock.get(resource, 0)) >= target, "Actual material delivery failed: " + resource)

func _cold_bench() -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(CHECKPOINT))
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if tribe == null:
		_expect(false, "Cold actual sphere did not load")
		return
	_expect(paused and JSON.stringify(tribe.village()[Equipment.FIELD], "", true, true) == JSON.stringify(expected.equipment, "", true, true) and tribe.village().stock == expected.stock, "Cold load produced closed work or changed escrow")
	flow.resume()
	if not await _wait_for_tribe("cold bench activation"): return
	tribe.select_member(expected.worker)
	detail = tribe.panel._resident_detail
	await _work_until("cold actual bench completion", func() -> bool: return Equipment.job(tribe.village()).is_empty(), 30000)
	_expect(Equipment.items(tribe.village()).size() == 1 and Equipment.job(tribe.village()).is_empty(), "Cold actual work did not complete exactly once")
	tribe.set_physics_process(false)
	tribe.panel.refresh()
	await _click(detail.equip_buttons.tool)
	_expect(not Equipment.owned(tribe.village(), expected.worker, "tool").is_empty(), "Completed actual item cannot be equipped")
	tribe.panel.toggle_game_pause()
	await _bench_views("bench-completed")
	_expect(saves.save_now(), "Completed bench item did not save")
	var finished: Dictionary = Equipment.inventory_snapshot(tribe.village())
	var stock: Dictionary = tribe.village().stock.duplicate(true)
	var accepted: Dictionary = saves._read_save(expected.path)
	var future: Dictionary = accepted.duplicate(true)
	future.game_state.campaign.bodies[state.active_body_id].tribe[Equipment.FIELD].schema = Equipment.SCHEMA + 1
	var future_path: String = "user://future-bench.json"
	_expect(Atomic.write(future_path, future, false) == OK and Atomic.write(future_path + ".bak", accepted, false) == OK, "Future primary and compatible backup not prepared")
	saves.save_path = future_path
	var future_bytes: String = FileAccess.get_file_as_string(future_path)
	_expect(not saves.load_now() and not saves.save_now() and FileAccess.get_file_as_string(future_path) == future_bytes, "Future bench file fell back to backup or was overwritten")
	saves.save_path = expected.path
	var compatible_loaded: bool = saves.load_now()
	_expect(compatible_loaded, "Compatible completed slot did not restore after the future-file guard: " + saves.last_error)
	if not compatible_loaded: return
	flow.return_to_title()
	await scene_changed
	flow.world_started.connect(flow.toggle_pause, CONNECT_ONE_SHOT)
	flow.load_game(expected.path)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE, 150000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	_expect(tribe != null and Equipment.inventory_snapshot(tribe.village()) == finished and tribe.village().stock == stock and Equipment.job(tribe.village()).is_empty(), "Completed reload repeated work or changed ownership/material")
	if failures.is_empty(): print("EQUIPMENT_BENCH_WORLD_COLD_PASSED")

func _bench_views(prefix: String) -> void:
	var before: Dictionary = tribe.village().duplicate(true)
	var body_before: String = BenchMigration.fingerprint(tribe.body())
	var previous: String = TranslationServer.get_locale()
	for locale: String in ["de", "en"]:
		root.get_node("LocaleManager")._apply(locale)
		tribe.panel.refresh()
		var control: Control = detail.craft_progress if not Equipment.job(tribe.village()).is_empty() else detail.equipment
		await tribe.panel._scroll_to_detail(control)
		await _frames(4)
		_expect(_physical(tribe.panel._scroll).grow(1).encloses(_physical(control)), "Actual bench text is not reachable in scroll")
		_expect(not control.text.contains("EQUIPMENT_"), "Actual bench view is untranslated")
		_bench_capture_targets = [control]
		if prefix != "bench-craft-paused": await _capture(prefix + "-" + locale)
		if not Equipment.job(tribe.village()).is_empty():
			for button: Control in [detail.craft_control, detail.craft_cancel]:
				await tribe.panel._scroll_to_detail(button)
				await _frames(3)
				_expect(_physical(tribe.panel._scroll).grow(1).encloses(_physical(button)), "Actual bench action is clipped: " + str(button.name))
			_bench_capture_targets = [detail.craft_control, detail.craft_cancel]
			await _capture(prefix + "-actions-" + locale)
	root.get_node("LocaleManager")._apply(previous)
	_expect(tribe.village() == before, "Read-only bench views changed actual work or item ownership")
	_expect(BenchMigration.fingerprint(tribe.body()) == body_before, "Paused bench views changed the authoritative body")

# Native evidence keeps every original layout/input frame and actual world
# assertion, but rasterizes the complete 3D world only at recorded boundaries.
# The regular/headless consumer retains the inherited behavior unchanged.
func _capture(label: String) -> void:
	if not _native_bench_capture:
		await super._capture(label)
		return
	print("EQUIPMENT_BENCH_NATIVE_STAGE: ", label)
	var body_before: String = BenchMigration.fingerprint(tribe.body())
	var working_size: Vector2i = root.size
	if root.size != Vector2i(1920, 1080):
		root.size = Vector2i(1920, 1080)
		await _frames(6)
	# Resizing changes both HUD height and text wrapping. Reach and verify
	# the intended subject at the actual PNG size, not the working viewport.
	_expect(not _bench_capture_targets.is_empty(), "Native bench capture has no intended subject: " + label)
	for target: Control in _bench_capture_targets:
		await tribe.panel._scroll_to_detail(target)
	await _frames(4)
	var viewport: Rect2 = Rect2(Vector2.ZERO, Vector2(root.size))
	var clip: Rect2 = _physical(tribe.panel._scroll)
	for target: Control in _bench_capture_targets:
		var subject: Rect2 = _physical(target)
		_expect(target.is_visible_in_tree() and clip.grow(1).encloses(subject) and viewport.grow(1).encloses(subject), "Actual PNG clips bench subject: " + str({"label": label, "target": target.name, "subject": subject, "clip": clip, "viewport": viewport}))
	if label.begins_with("bench-completed-"):
		_expect(detail.equipment.text.contains(BenchText.text("EQUIPMENT_KIND_STONE_TOOL")), "Completed PNG does not name the equipped stone tool: " + detail.equipment.text)
	root.disable_3d = false
	var before_draw: int = _bench_draws
	RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	_expect(_bench_draws > before_draw, "Native bench capture did not draw an actual world frame: " + label)
	_expect(not root.disable_3d, "Native bench capture must draw the complete world: " + label)
	var image: Image = root.get_texture().get_image()
	_expect(image.get_size() == Vector2i(1920, 1080), "Native bench capture has the wrong dimensions: " + label + " " + str(image.get_size()))
	_expect(image.save_png(capture_dir.path_join(label + ".png")) == OK, "Actual native bench PNG could not save: " + label)
	root.disable_3d = true
	if root.size != working_size:
		root.size = working_size
		await _frames(3)
	_expect(BenchMigration.fingerprint(tribe.body()) == body_before, "Native bench draw changed authoritative body: " + label)
	print("EQUIPMENT_BENCH_NATIVE_VIEW ", label, " renderer=", RenderingServer.get_current_rendering_method(), " body=", body_before, " draws=", _bench_draws - before_draw)

func _finish() -> void:
	if _native_bench_capture: root.disable_3d = _bench_previous_disable_3d
	await super._finish()
