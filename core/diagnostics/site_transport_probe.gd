extends "res://core/diagnostics/settlement_runtime_probe.gd"
const Freight = preload("res://world/tribe/transport/site_transport_state.gd")
const Sources = preload("res://world/tribe/local_resource_source_model.gd")
const FLINT_FILE: String = "user://site-flint-restart.json"
var _native_flint_capture: bool = false
var _previous_disable_3d: bool = false
var _native_flint_frames: int = 0

func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	_native_flint_capture = DisplayServer.get_name() != "headless" and "--site-flint-capture-dir" in OS.get_cmdline_user_args()
	if _native_flint_capture:
		_previous_disable_3d = tree.root.disable_3d
		RenderingServer.frame_post_draw.connect(func() -> void: _native_flint_frames += 1)
		# Input, navigation and physics remain live between recorded native
		# frames. Unrecorded full-world raster work supplies no transport proof.
		tree.root.disable_3d = true
	if "--site-flint-restart" in OS.get_cmdline_user_args():
		await _restart_flint()
		await _done()
		return
	var path: String = saves.create_slot("Warentransport mit echten Wegen", 15838, Cube.MODE)
	await _open(path)
	if not _expect_world(): await _done(); return
	var home: Node = tree.current_scene.get_node("Nest/HomeGroup")
	_expect(home.establish_home().get("ok", false), "Home founding failed.")
	await _until(func() -> bool: return home.actors.size() == 2, 10000)
	var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
	_expect(tribe.panel.open_confirmation(), "Tribal confirmation failed.")
	tribe.panel.confirm.pressed.emit()
	await _until(func() -> bool: return tribe.is_active() and tribe.domestication.is_active() and not tribe.navigation.pending, 15000)
	if not tribe.is_active(): _expect(false, "Tribe inactive: " + tribe.status); await _done(); return
	var residents: Array = tribe.village().members.map(func(m: Dictionary) -> String: return m.id)
	var origin: String = tribe.village().id
	# Evaluate a bounded set of real loaded ground points, using the exact live
	# clearance/route checks. The resident walks the winning path under physics.
	tree.paused = true
	var candidate: Vector3 = await _candidate(tribe)
	tree.paused = false
	if not candidate.is_finite(): _expect(false, "No valid second site in loaded terrain."); await _done(); return
	print("SECOND_SITE candidate ", candidate, " distance ", candidate.distance_to(tribe.anchor()))
	tribe.select_member(residents[2])
	_expect(tribe.issue_order("move", candidate), "Founder movement was rejected.")
	var founder_started: int = Time.get_ticks_msec()
	var founder_frame: int = Engine.get_physics_frames()
	await _until(func() -> bool: return tribe.member_record(residents[2]).order == "wait", 20000)
	print("SITE_FLINT_FOUNDER ", JSON.stringify({"wall_ms": Time.get_ticks_msec() - founder_started, "physics_seconds": float(Engine.get_physics_frames() - founder_frame) / Engine.physics_ticks_per_second, "member": tribe.member_record(residents[2])}))
	if not tribe.settlements.founding_reason().is_empty(): _expect(false, "Founder failed to arrive: " + tribe.settlements.founding_reason()); await _done(); return
	var location: Dictionary = tribe.member_record(residents[2]).position.duplicate(true)
	var home_before: Dictionary = tribe.body().home_group.duplicate(true)
	var source_stock: Dictionary = tribe.village().stock.duplicate(true)
	_expect(await tribe.settlements.found(), "Physical founding failed: " + tribe.status + " / " + saves.last_error)
	if not tribe.body().has("settlements"): await _done(); return

	var second: String = Collection.ids(tribe.body())[1]
	tribe.select_member(residents[1])
	_expect(tribe.issue_order("wood"), "Gathering shipment source stock failed.")
	await _until(func() -> bool: return tribe.village().stock.wood >= 3, 40000)
	_expect(tribe.village().stock.wood >= 3, "Carrier did not gather source goods.")
	_expect(tribe.issue_order("move", tribe.anchor()), "Carrier could not return to loading point.")
	await _until(func() -> bool: return tribe.member_record(residents[1]).order == "wait" and tribe.member_record(residents[1]).cargo == "", 15000)
	if not tribe.site_transport.reason(second).is_empty():
		_expect(false, "Carrier unavailable: " + tribe.site_transport.reason(second))
		await _done(); return
	var before: Dictionary = tribe.body().duplicate(true)
	DirAccess.make_dir_absolute(saves.save_path + ".tmp")
	_expect(not tribe.site_transport.send(second, "wood", 1), "Shipment survived an actual save failure.")
	DirAccess.remove_absolute(saves.save_path + ".tmp")
	_expect(tribe.body().get(Freight.FIELD, {}) == before.get(Freight.FIELD, {}) and tribe.village().stock == Collection.village(before, origin).stock, "UI transaction failed to roll back goods and job.")
	var stock: int = tribe.village().stock.wood
	var panel: Node = tribe.panel._tabs.find_child("SiteFreight", true, false)
	_expect(panel != null, "Missing playable shipment controls.")
	# Select the new resource in the real UI and pass its identifier through
	# SiteTransportRuntime. No flint is invented for this negative stock case.
	var flint_index: int = Freight.Ledger.KINDS.find("flint")
	_expect(flint_index >= 0 and panel._resource.item_count == Freight.Ledger.KINDS.size(), "Playable freight choices omit flint.")
	_expect(not panel._resource.get_item_text(flint_index).contains("TRIBE_RESOURCE"), "Flint freight choice is not localized.")
	var empty_flint_stock: Dictionary = tribe.village().stock.duplicate(true)
	var empty_flint_job: Dictionary = tribe.body().get(Freight.FIELD, {}).duplicate(true)
	_expect(empty_flint_stock.flint == 0, "Negative UI flint fixture must have no gathered flint.")
	panel._resource.select(flint_index)
	panel._resource.item_selected.emit(flint_index)
	_expect(panel._send.disabled and panel._amount.max_value == 1, "Empty flint must block dispatch and larger quantities.")
	# Exercise the stock guard too, even if a stale press reaches the command.
	panel._amount.value = 1
	panel._send.pressed.emit()
	_expect(tribe.site_transport.message == "SITE_FREIGHT_STOCK", "Flint UI choice did not reach the real finite-stock command.")
	_expect(tribe.village().stock == empty_flint_stock and tribe.body().get(Freight.FIELD, {}) == empty_flint_job, "Rejected flint UI command changed goods or freight.")
	panel._resource.select(Freight.Ledger.KINDS.find("wood"))
	# OptionButton.select() only changes the index. A real user selection
	# also emits item_selected and recomputes the allowed load for wood.
	panel._resource.item_selected.emit(panel._resource.selected)
	_expect(not panel._send.disabled and panel._amount.max_value == mini(stock, Freight.CAPACITY), "Wood retained flint's stock limit.")
	panel._amount.value = 2
	panel._send.pressed.emit()
	_expect(Freight.active(tribe.body()), "Send control failed: " + tribe.site_transport.message + " / " + saves.last_error)
	if not Freight.active(tribe.body()): await _done(); return
	_expect(tribe.village().stock.wood == stock - 2 and Collection.village(tribe.body(), second).stock.wood == 0, "Shipment credited destination before walking.")
	panel.refresh()
	_expect(panel._balance.text.contains("Platz reserviert 2") or panel._balance.text.contains("reserved space 2"), "Active two-unit shipment omitted reserved capacity.")
	_expect(panel._balance.text.contains("dort 46 Plätze frei") or panel._balance.text.contains("46 spaces free there"), "Incoming held freight did not reduce the displayed capacity.")
	_expect(not tribe.issue_order("wood"), "Carrier accepted a competing village order.")
	_expect(not tribe.assign_profession("forester"), "Carrier accepted a competing profession.")
	_expect(not tribe.neighbors.start_aid_result().ok, "Carrier accepted competing neighbor aid.")
	_expect(tribe.domestication.issue_command("missing-animal", "follow").code == "handler_busy", "Carrier accepted competing animal handling.")
	await tree.physics_frame
	tree.paused = true
	var paused: String = Atomic.stringify(Freight.job(tribe.body()))
	for frame: int in 8: await tree.process_frame
	_expect(paused == Atomic.stringify(Freight.job(tribe.body())), "Pause advanced actual carrier.")
	tree.paused = false
	await _until(func() -> bool: return not Freight.active(tribe.body()), 30000)
	_expect(Freight.job(tribe.body()).status == "delivered", "Physical shipment failed: " + str(Freight.job(tribe.body())))
	_expect(Collection.village(tribe.body(), second).stock.wood == 2 and tribe.village().stock.wood == stock - 2, "Physical delivery did not conserve goods.")
	_expect(Freight.Home.distance(tribe.member_record(residents[1]).position, Collection.village(tribe.body(), second).anchor) < 1.0, "Stock arrived before the actual carrier.")
	# A second delivery switches to the unobserved source while already moving.
	_expect(tribe.issue_order("move", tribe.anchor()), "Return to loading point failed.")
	await _until(func() -> bool: return tribe.member_record(residents[1]).order == "wait", 20000)
	_expect(tribe.site_transport.send(second, "wood", 1), "Second shipment failed.")
	for frame: int in 6: await tree.physics_frame
	_expect(await tribe.settlements.select(second), "Near/far shipment switch failed: " + tribe.status)
	await _until(func() -> bool: return not Freight.active(tribe.body()), 20000)
	_expect(Freight.job(tribe.body()).status == "delivered" and tribe.village().stock.wood == 3, "Far delivery failed after actual settlement selection.")
	_expect(tribe.actors.size() == 1 and not tribe.actors.has(residents[1]), "Far carrier duplicated into destination actors.")
	_expect(saves.save_now(), "Playable shipment failed common save: " + saves.last_error)
	for locale: String in ["de", "en"]:
		TranslationServer.set_locale(locale)
		panel.refresh()
		_expect(not panel._title.text.contains("SITE_FREIGHT") and not panel._state.text.contains("SITE_FREIGHT") and not panel._send.text.contains("SITE_FREIGHT"), "Untranslated shipment controls: " + locale)
		var before_balance: String = Atomic.stringify(tribe.body())
		panel._resource.select(Freight.Ledger.KINDS.find("wood"))
		panel._resource.item_selected.emit(panel._resource.selected)
		_expect(panel._balance.visible and not panel._balance.text.contains("SITE_FREIGHT"), "Untranslated/hidden actual freight balances: " + locale)
		_expect(panel._balance.text.contains("hier 3 verfügbar" if locale == "de" else "3 available here"), "Selected village does not show its three actually delivered units.")
		_expect(panel._balance.text.contains("Hier: Platz reserviert 0 · Eingänge 3 · Ausgänge gebucht 0" if locale == "de" else "Here: reserved space 0 · imports 3 · booked exports 0"), "Actual receiver imports are not shown.")
		_expect(panel._balance.text.contains("Dort: Platz reserviert 0 · Eingänge 0 · Ausgänge gebucht 3" if locale == "de" else "There: reserved space 0 · imports 0 · booked exports 3"), "Actual source booked exports are not shown.")
		panel._resource.select(Freight.Ledger.KINDS.find("flint"))
		panel._resource.item_selected.emit(panel._resource.selected)
		_expect(panel._balance.text.contains("hier 0 verfügbar" if locale == "de" else "0 available here"), "Resource selection retained old wood quantity.")
		_expect(panel._balance.text.contains("dort 48 Plätze frei" if locale == "de" else "48 spaces free there"), "Empty resource capacity is not shown.")
		_expect(not panel._balance.tooltip_text.contains("SITE_FREIGHT"), "Accounting explanation is not localized.")
		_expect(Atomic.stringify(tribe.body()) == before_balance, "Reading/swapping balances mutated the campaign.")
	_expect(saves.save_now(), "Common save after balance reads failed: " + saves.last_error)
	await _capture_balances(tribe, panel)
	await _positive_flint(tribe, path, origin, second, residents[1])
	await _done()

func _capture_balances(tribe: Node, panel: Node) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or "--capture-dir" not in args: return
	var directory: String = args[args.find("--capture-dir") + 1]
	DirAccess.make_dir_recursive_absolute(directory)
	# Keep the actual HUD visible through its public pause ownership.
	var was_paused: bool = tree.paused
	if not was_paused: tribe.panel.toggle_game_pause()
	tribe.select_member(tribe.village().members[0].id)
	var page: Node
	for index: int in tribe.panel._tabs.get_tab_count():
		if tribe.panel._tabs.get_tab_control(index).name == "Siedlungen":
			tribe.panel._tabs.current_tab = index
			page = tribe.panel._tabs.get_tab_control(index)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_viewport().size = Vector2i(1280, 720)
	panel._resource.select(Freight.Ledger.KINDS.find("wood"))
	for locale: String in ["de", "en"]:
		TranslationServer.set_locale(locale)
		panel.refresh()
		for frame: int in 8: await tree.process_frame
		tribe.panel._layout()
		for frame: int in 4: await tree.process_frame
		page.ensure_control_visible(panel._balance)
		tribe.panel._scroll.ensure_control_visible(panel._balance)
		for frame: int in 4: await tree.process_frame
		_expect(page.get_global_rect().grow(2).encloses(panel._balance.get_global_rect()), "Freight balances are clipped by settlement scroll: " + locale)
		_expect(Rect2(Vector2.ZERO, Vector2(1280, 720)).encloses(panel._balance.get_global_rect()), "Freight balances escape the viewport: " + locale)
		await RenderingServer.frame_post_draw
		_expect(get_viewport().get_texture().get_image().save_png(directory.path_join("freight-balances-%s-1280x720.png" % locale)) == OK, "Freight balance capture failed: " + locale)
	if not was_paused: tribe.panel.toggle_game_pause()

func _positive_flint(tribe: Node, path: String, origin: String, second: String, carrier: String) -> void:
	# Keep the two original wood deliveries above. This third shipment begins
	# with one ordinary admitted object, not a stock/source fixture mutation.
	if not await tribe.settlements.select(origin):
		_expect(false, "Cannot revisit the finite flint source: " + tribe.status)
		return
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 15000)
	tribe.select_member(carrier)
	_expect(tribe.issue_order("move", tribe.anchor()), "Flint carrier could not return to loading point.")
	await _until(func() -> bool: return tribe.member_record(carrier).order == "wait" and tribe.member_record(carrier).cargo == "", 20000)
	await _until(func() -> bool: return tribe.village().economy.has(Sources.FIELD), 45000)
	if not tribe.village().economy.has(Sources.FIELD):
		_expect(false, "Actual bounded finite source admission did not finish.")
		return
	var identity: String = ""
	for source: Dictionary in Sources.sources(tribe.village(), "flint"):
		if source.remaining == 1 and tribe.resource_areas.reachable(tribe.village().members[0], source):
			identity = source.id
			break
	if identity.is_empty():
		_expect(false, "No reachable unconsumed public flint source.")
		return
	var initial_remaining: int = Sources.remaining(tribe.village(), "flint")
	_expect(tribe.village().stock.flint == 0 and Collection.village(tribe.body(), second).stock.flint == 0, "Positive flint case did not start with empty stores.")
	if not tribe.resource_areas.source_workers(identity, 1):
		_expect(false, "Public finite flint assignment failed.")
		return
	await _until(func() -> bool: return int(tribe.village().stock.flint) == 1, 45000)
	_expect(tribe.village().stock.flint == 1 and Sources.get_source(tribe.village(), identity).remaining == 0 and Sources.remaining(tribe.village(), "flint") == initial_remaining - 1, "Finite flint did not physically reach the source warehouse exactly once.")
	if tribe.village().stock.flint != 1: return
	# The public assignment may choose either idle resident. Return the actual
	# transport worker through the same movement command before reserving it.
	tribe.select_member(carrier)
	_expect(tribe.issue_order("move", tribe.anchor()), "Gathered flint carrier could not return home.")
	await _until(func() -> bool: return tribe.member_record(carrier).order == "wait" and tribe.member_record(carrier).cargo == "", 20000)
	var panel: Node = tribe.panel._tabs.find_child("SiteFreight", true, false)
	panel.refresh()
	panel._resource.select(Freight.Ledger.KINDS.find("flint"))
	panel._resource.item_selected.emit(panel._resource.selected)
	_expect(not panel._send.disabled, "Gathered flint must enable dispatch.")
	panel._amount.value = 1
	panel._send.pressed.emit()
	if not Freight.active(tribe.body()):
		_expect(false, "Positive flint UI shipment failed: " + tribe.site_transport.message + " / " + saves.last_error)
		return
	_expect(Freight.job(tribe.body()).resource_id == "flint" and Freight.job(tribe.body()).carrier_id == carrier, "Flint UI reserved another resource or carrier.")
	_expect_flint_balances(tribe.body(), origin, second, false)
	for frame: int in 6: await tree.physics_frame
	_expect(Freight.active(tribe.body()) and Freight.job(tribe.body()).status == "moving", "Flint restart checkpoint was not an in-flight shipment.")
	tribe.panel.toggle_game_pause()
	await _capture_flint(tribe, "inflight")
	var held: String = Atomic.stringify(Freight.job(tribe.body()))
	for frame: int in 8: await tree.process_frame
	_expect(held == Atomic.stringify(Freight.job(tribe.body())), "Paused finite flint shipment advanced.")
	if not saves.save_now():
		_expect(false, "In-flight finite flint save failed: " + saves.last_error)
		return
	var saved: Dictionary = saves._read_save(path)
	_expect(saves._validate_save(saved).is_empty(), "In-flight finite flint save failed common validation.")
	_expect(Atomic.write(FLINT_FILE, {"path": path, "saved": saved, "origin": origin, "second": second, "carrier": carrier, "source": identity, "remaining": initial_remaining - 1}, false) == OK, "Finite flint restart manifest failed.")
	flow.return_to_title()
	await tree.scene_changed
	var output: Array = []
	var args: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://").trim_suffix("/"), "--audio-driver", "Dummy"]
	if DisplayServer.get_name() == "headless": args.append("--headless")
	else: args.append_array(["--rendering-method", RenderingServer.get_current_rendering_method(), "--resolution", "1280x720"])
	args.append_array(["--script", "res://tests/site_transport_runtime_test.gd", "--", "--site-flint-restart"])
	var supplied: PackedStringArray = OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and "--site-flint-capture-dir" in supplied:
		args.append_array(["--site-flint-capture-dir", supplied[supplied.find("--site-flint-capture-dir") + 1]])
	var result: int = OS.execute(OS.get_executable_path(), args, output, true)
	print(str(output))
	_expect(result == 0 and str(output).contains("SITE_FLINT_FRESH_PROCESS_PASSED") and not str(output).contains("SCRIPT ERROR") and not str(output).contains("ERROR:"), "Fresh-process finite flint continuation failed: " + str(output))

func _expect_flint_balances(body: Dictionary, origin: String, second: String, delivered: bool) -> void:
	var a: Dictionary = Collection.village(body, origin)
	var b: Dictionary = Collection.village(body, second)
	_expect(a.stock.flint == 0 and b.stock.flint == (1 if delivered else 0), "Finite flint stock was duplicated, lost or credited before physical arrival.")
	_expect(Freight.Ledger.amount(a, "exports", "flint") == 1 and Freight.Ledger.amount(b, "imports", "flint") == (1 if delivered else 0), "Finite flint import/export counters diverged.")
	_expect(Freight.Ledger.amount(a, "held", "flint") == (0 if delivered else 1) and Freight.Ledger.amount(b, "held", "flint") == (0 if delivered else 1), "Finite flint reservation capacity diverged.")

func _restart_flint() -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string(FLINT_FILE))
	await _open(expected.path, true)
	if not _expect_world(): return
	_expect(Migration.fingerprint(state.export_state()) == Migration.fingerprint(expected.saved.game_state), "Cold restart changed in-flight flint state or advanced closed work.")
	var body: Dictionary = state.get_current_body_record()
	_expect(Freight.active(body) and Freight.job(body).resource_id == "flint" and Freight.job(body).carrier_id == expected.carrier, "Cold restart lost the finite flint carrier or job.")
	_expect_flint_balances(body, expected.origin, expected.second, false)
	_expect(Sources.get_source(Collection.village(body, expected.origin), expected.source).remaining == 0 and Sources.remaining(Collection.village(body, expected.origin), "flint") == int(expected.remaining), "Cold restart refilled an exhausted finite flint object.")
	flow.resume()
	var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 15000)
	await _until(func() -> bool: return not Freight.active(tribe.body()), 30000)
	_expect(Freight.job(tribe.body()).status == "delivered", "Restarted finite flint carrier did not physically arrive: " + str(Freight.job(tribe.body())))
	_expect_flint_balances(tribe.body(), expected.origin, expected.second, true)
	_expect(Freight.Home.distance(tribe.member_record(expected.carrier).position, Collection.village(tribe.body(), expected.second).anchor) < 1.0, "Finite flint was credited before its real carrier arrived.")
	await _capture_flint(tribe, "delivered")
	_expect(saves.save_now(), "Delivered finite flint save failed: " + saves.last_error)
	flow.return_to_title()
	await tree.scene_changed
	await _open(expected.path, true)
	if not _expect_world(): return
	body = state.get_current_body_record()
	_expect(not Freight.active(body) and Freight.job(body).status == "delivered", "Completed flint shipment restarted after reload.")
	_expect_flint_balances(body, expected.origin, expected.second, true)
	_expect(Sources.get_source(Collection.village(body, expected.origin), expected.source).remaining == 0, "Delivered flint reload refilled its original source.")
	if failures.is_empty(): print("SITE_FLINT_FRESH_PROCESS_PASSED: public finite gather, UI send, in-flight cold restart, walked arrival, exact counters and completed reload.")

func _capture_flint(tribe: Node, stage: String) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or "--site-flint-capture-dir" not in args: return
	var folder: String = args[args.find("--site-flint-capture-dir") + 1]
	DirAccess.make_dir_recursive_absolute(folder)
	var was_paused: bool = tree.paused
	if not was_paused: tribe.panel.toggle_game_pause()
	_expect(tree.paused and tribe.panel.owns_world_pause(), "Flint evidence lacks public tactical pause ownership.")
	var before: String = Migration.fingerprint(tribe.body())
	var panel: Node = tribe.panel._tabs.find_child("SiteFreight", true, false)
	var page: Node = panel
	while page.get_parent() != tribe.panel._tabs: page = page.get_parent()
	for index: int in tribe.panel._tabs.get_tab_count():
		if tribe.panel._tabs.get_tab_control(index) == page: tribe.panel._tabs.current_tab = index
	if tribe.panel._collapsed: tribe.panel._collapse.pressed.emit()
	for locale: String in ["de", "en"]:
		TranslationServer.set_locale(locale)
		tribe.panel.refresh()
		panel.refresh()
		panel._resource.select(Freight.Ledger.KINDS.find("flint"))
		for frame: int in 4: await tree.process_frame
		# The stock controls and the status are separately reachable scroll
		# views. Do not assert that the entire taller page fits simultaneously.
		var stock_targets: Array = [panel._resource, panel._send]
		if panel.get("_balance") != null: stock_targets.insert(1, panel.get("_balance"))
		for view: Dictionary in [{"suffix": "", "targets": stock_targets}, {"suffix": "-state", "targets": [panel._state]}]:
			var target: Control = view.targets.back()
			page.ensure_control_visible(target)
			for frame: int in 3: await tree.process_frame
			tribe.panel._scroll.ensure_control_visible(target)
			for frame: int in 3: await tree.process_frame
			for control: Control in view.targets:
				var bounds: Rect2 = control.get_global_rect()
				var visible: bool = control.is_visible_in_tree() and tree.root.get_visible_rect().encloses(bounds) and tribe.panel._scroll.get_global_rect().encloses(bounds) and page.get_global_rect().encloses(bounds)
				_expect(visible, "Flint evidence control clipped: " + stage + "/" + locale + view.suffix + "/" + control.name + " / " + str([bounds, tribe.panel._scroll.get_global_rect(), page.get_global_rect()]))
			var image: Image = _draw_flint_world()
			_expect(image.get_size() == Vector2i(1280, 720), "Flint evidence viewport is not 1280x720.")
			_expect(image.save_png(folder.path_join("flint-" + stage + "-" + locale + view.suffix + ".png")) == OK, "Flint evidence PNG failed.")
			_expect(Migration.fingerprint(tribe.body()) == before, "Paused flint evidence changed authoritative body state.")
			print("SITE_FLINT_NATIVE_VIEW ", stage, " ", locale, " view=", view.suffix, " renderer=", RenderingServer.get_current_rendering_method(), " body=", before)
	if not was_paused: tribe.panel.toggle_game_pause()

func _open(path: String, pause_when_ready: bool = false) -> void:
	await super._open(path, pause_when_ready)
	if _native_flint_capture and not flow.loading and tree.current_scene.scene_file_path == "res://main/spherical_campaign.tscn":
		_draw_flint_world()
		print("SITE_FLINT_NATIVE_READY renderer=", RenderingServer.get_current_rendering_method(), " frames=", _native_flint_frames)

func _draw_flint_world() -> Image:
	var previous: bool = tree.root.disable_3d
	tree.root.disable_3d = false
	var before: int = _native_flint_frames
	RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	_expect(_native_flint_frames > before, "Finite flint boundary did not produce an actual native world frame.")
	var image: Image = get_viewport().get_texture().get_image()
	tree.root.disable_3d = previous
	return image

func _done() -> void:
	if _native_flint_capture: tree.root.disable_3d = _previous_disable_3d
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("SITE_TRANSPORT_RUNTIME_PASSED: real sphere, walked founder/carrier, gathered goods, UI send, failed-save rollback, pause, selection handoff, two deliveries and DE/EN.")
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)
