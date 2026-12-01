extends "res://tools/review_r32_21_area_world.gd"
## Actual spherical entry, bounded terrain admission, physical trips and clicks.
const Sources = Areas.LocalSources

func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	if "--capture-dir" in arguments: directory = arguments[arguments.find("--capture-dir") + 1]
	if not directory.is_empty(): DirAccess.make_dir_recursive_absolute(directory)
	var path: String = saves.create_slot("R33 örtliche Quellen", 15838, Cube.MODE)
	await _open(path)
	if not _expect_world(): await _done_local(); return
	# Startup preferences can replace the CLI window size. Resize the real window
	# through the same public Root API used by the existing layout review.
	tree.root.size = Vector2i(1280, 720)
	for i in range(4): await tree.process_frame
	var home: Node = tree.current_scene.get_node("Nest/HomeGroup")
	_expect(home.establish_home().get("ok", false), "Home founding failed.")
	await _until(func() -> bool: return home.actors.size() == 2, 10000)
	var tribe: Node = tree.current_scene.get_node("Nest/Tribe")
	_expect(tribe.panel.open_confirmation(), "Tribal confirmation failed.")
	tribe.panel.confirm.pressed.emit()
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 30000)
	# Software GL can clamp simulated frame delta while wall time advances.
	# Allow the unchanged 2-per-quarter-second admission budget to finish.
	await _until(func() -> bool: return tribe.village().get("economy", {}).has(Sources.FIELD), 120000)
	print("LOCAL_ADMISSION ", JSON.stringify({"active": tribe.is_active(), "ready": tribe.navigation.is_ready(),
		"pending": tribe.navigation.pending, "cursor": tribe.resource_areas._source_cursor,
		"proposals": tribe.resource_areas._source_proposals.size(), "failed": tribe.resource_areas._source_failed,
		"schema": tribe.village().get("economy", {}).get("schema"), "status": tribe.status,
		"bank": tribe.village().get("economy", {}).get(Sources.FIELD, {}), "save_error": saves.last_error}))
	_expect(tribe.is_active() and not Sources.entries(tribe.village()).is_empty(), "Bounded terrain-source admission failed.")
	if not tribe.is_active() or Sources.entries(tribe.village()).is_empty(): await _done_local(); return
	tribe.set_physics_process(false)
	var data: Dictionary = tribe.village()
	var found: Dictionary = {}
	for source: Dictionary in Sources.entries(data).values():
		if found.has(source.resource_id): continue
		# Keep the world click clear of the existing resident-selection hitbox.
		if Home.distance(source.position, data.anchor) < 8.0: continue
		if not tribe.resource_areas.reachable(data.members[1], source): continue
		found[source.resource_id] = source.id
	_expect(found.size() == 3, "Real terrain admission omitted wood/stone/flint.")
	if found.size() != 3: await _done_local(); return
	var ui: VBoxContainer = tribe.panel._resource_area
	var flint: Dictionary = Sources.get_source(data, found.flint)
	# Focus is a view-only action; source universe/bounds remain unchanged.
	var before: Dictionary = data.duplicate(true)
	tribe.camera_rig.move_focus(Space.resolve(tribe, flint.position) - tribe._focus)
	tribe.panel._collapsed = true
	tribe.panel.refresh()
	for i in range(5): await tree.process_frame
	var point: Vector3 = Space.resolve(tribe, flint.position)
	var screen: Vector2 = tribe.camera.unproject_position(point + Space.up(tribe, point) * 0.1)
	_expect(tribe.resource_at(screen).get("id") == flint.id, "World hit did not resolve actual flint source.")
	var hover := InputEventMouseMotion.new()
	hover.position = screen
	hover.global_position = screen
	tree.root.push_input(hover, true)
	await tree.process_frame
	_mouse(screen, true)
	await tree.process_frame
	_mouse(screen, false)
	await tree.process_frame
	print("LOCAL_CLICK ", JSON.stringify({"expected": flint.id, "selected": ui.source_id,
		"same_state": data == before, "screen": [screen.x, screen.y],
		"resident_selection": tribe.selected, "dragging": tribe.panel._dragging,
		"hovered_gui": str(get_viewport().gui_get_hovered_control())}))
	_expect(ui.source_id == flint.id and tribe.resource_details(flint.id).remaining == flint.remaining and data == before, "Real world click created quantity or read another source.")
	tribe.panel._collapsed = false
	tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(tribe.panel._work_page)
	tribe.panel.refresh()
	await _capture_source(tribe, "01-world-flint-click")
	await _click(ui._add, tribe)
	var flint_worker: String = ""
	for member: Dictionary in data.members:
		if member.get("resource_source_id", "") == flint.id: flint_worker = member.id
	_expect(not flint_worker.is_empty(), "Actual source worker control did not bind source.")
	if flint_worker.is_empty(): await _done_local(); return
	_expect(ui._add.disabled and flint.remaining == 1, "One-unit source allowed another UI worker before pickup.")
	var single_assignment: Dictionary = data.duplicate(true)
	var single_committed: String = FileAccess.get_file_as_string(saves.save_path)
	_expect(not tribe.resource_areas.source_workers(flint.id, 1), "Backend assigned a second worker to one finite unit.")
	_expect(data == single_assignment and FileAccess.get_file_as_string(saves.save_path) == single_committed, "Rejected overassignment changed work, cargo or durable save.")
	# Source worker follows the existing physical movement, pickup and return.
	Engine.time_scale = 2.0 # Existing review acceleration; no position writes.
	tribe.set_physics_process(true)
	await _until(func() -> bool: return tribe.member_record(flint_worker).cargo == "flint", 75000)
	tribe.set_physics_process(false)
	Engine.time_scale = 1.0
	_expect(tribe.member_record(flint_worker).cargo == "flint" and flint.remaining == 0 and data.stock.flint == 0, "Physical flint pickup failed or paid storage before arrival.")
	if tribe.member_record(flint_worker).cargo != "flint": await _done_local(); return
	_record_local(tribe, "flint-picked-stock-zero")
	await _capture_source(tribe, "02-flint-held")
	# Stop with held cargo via the existing public order, then save failure.
	tribe.select_member(flint_worker)
	_expect(tribe.issue_order("wait"), "Stop-held-cargo command failed.")
	var carried: Dictionary = tribe.member_record(flint_worker).duplicate(true)
	var committed: String = FileAccess.get_file_as_string(path)
	DirAccess.make_dir_absolute(path + ".tmp")
	_expect(not tribe.resource_areas.source_workers(flint.id, -1), "Failed source-worker save accepted.")
	_expect(tribe.member_record(flint_worker) == carried and FileAccess.get_file_as_string(path) == committed, "Source command save failure lost held cargo or changed durable bytes.")
	DirAccess.remove_absolute(path + ".tmp")
	_expect(tribe.resource_areas.source_workers(flint.id, -1), "Source-worker withdrawal failed.")
	Engine.time_scale = 2.0
	tribe.set_physics_process(true)
	await _until(func() -> bool: return tribe.village().stock.flint == 1, 75000)
	tribe.set_physics_process(false)
	Engine.time_scale = 1.0
	data = tribe.village()
	_expect(data.stock.flint == 1 and data.delivered == 1 and tribe.member_record(flint_worker).cargo == "", "Actual arrival did not deliver exactly one flint.")
	_record_local(tribe, "flint-arrived")
	await _capture_source(tribe, "03-flint-arrived")
	var wood: Dictionary = Sources.get_source(data, found.wood)
	var a: String = await _draw_local(tribe, wood)
	var b: String = await _draw_local(tribe, wood)
	_expect(a != "" and b != "" and a != b, "Two actual overlapping source areas failed.")
	if a == "" or b == "": await _done_local(); return
	for pair: Array in [[a, data.members[1].id], [b, data.members[2].id]]:
		tribe.select_member(str(pair[1]))
		_expect(tribe.resource_areas.command({"action": "assign", "id": pair[0]}), "Overlap area worker assignment failed.")
	Engine.time_scale = 2.0
	tribe.set_physics_process(true)
	await _until(func() -> bool: return Sources.get_source(tribe.village(), found.wood).remaining == 0, 75000)
	tribe.set_physics_process(false)
	Engine.time_scale = 1.0
	data = tribe.village()
	_expect(Sources.get_source(data, found.wood).remaining == 0 and Tribe.Economy.carried(data, "wood") == 1 and data.stock.wood == 0, "Physical overlap did not extract just the last single unit.")
	_record_local(tribe, "overlap-wood-held")
	await _capture(tribe, "04-overlap-last-unit")
	for identity: String in [a, b]: tribe.resource_areas.command({"action": "delete", "id": identity})
	_expect(await tribe.finish_navigation_for_departure(), "Navigation departure preflight failed.")
	var simulation: Dictionary = await tribe.prepare_far_simulation()
	_expect(not simulation.is_empty(), "Real graph could not certify local source endpoints within existing budget.")
	if simulation.is_empty(): await _done_local(); return
	tribe.village_body().village_simulation = simulation
	_expect(saves.save_now(), "Local physical cargo checkpoint failed: " + saves.last_error)
	var fingerprint: String = Migration.fingerprint(tribe.village())
	_expect(saves.load_now() and Migration.fingerprint(state.get_current_body_record().tribe) == fingerprint, "Physical checkpoint reload changed source/cargo quantities.")
	var body: Dictionary = state.get_current_body_record()
	var clock: float = state.campaign.data.elapsed_seconds
	for i in range(160):
		clock += Simulation.STEP
		Simulation.advance(body, clock, 1.0, Callable(), true)
	_expect(body.tribe.stock.wood == 1 and body.tribe.stock.flint == 1 and body.tribe.delivered == 2, "Certified far return failed exact local cargo ledger.")
	var digest: String = Migration.fingerprint(body)
	for i in range(8): Simulation.advance(body, clock, 1.0, Callable(), true)
	_expect(Migration.fingerprint(body) == digest, "Same cursor paid source twice.")
	body.village_simulation.owner = "near"
	_expect(not Simulation.advance(body, clock + 20.0), "Near/far shared ownership duplicated work.")
	state.campaign.data.elapsed_seconds = clock
	_expect(Tribe.validate(body.tribe, body, state.campaign.data).is_empty(), "Physical/far source ledger invalid.")
	if not directory.is_empty(): Atomic.write(directory.path_join("source-ledger.json"), {"events": ledger, "final": body.tribe,
		"renderer": RenderingServer.get_current_rendering_method(), "device": RenderingServer.get_video_adapter_name(),
		"physical_review_time_scale": 2.0, "target_pc_acceptance": false}, false)
	await _craft_first_flint_tool(tribe)
	await _done_local()

func _draw_local(tribe: Node, source: Dictionary) -> String:
	var ui: VBoxContainer = tribe.panel._resource_area
	tribe.panel._collapsed = false
	await _click(ui._new, tribe)
	tribe.panel._collapsed = true
	tribe.panel.refresh()
	tribe.camera_rig.move_focus(Space.resolve(tribe, source.position) - tribe._focus)
	for i in range(4): await tree.process_frame
	var center: Vector3 = Space.resolve(tribe, source.position)
	var edge: Vector3 = Space.offset(tribe, center, Vector3(1.4, 0, 0))
	var start: Vector2 = tribe.camera.unproject_position(center)
	var finish: Vector2 = tribe.camera.unproject_position(edge)
	_mouse(start, true)
	await tree.process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.relative = finish - start
	tree.root.push_input(motion, true)
	await tree.process_frame
	await _capture(tribe, "draw-local-%d" % Areas.entries(tribe.village()).size())
	_mouse(finish, false)
	for i in range(3): await tree.process_frame
	var identity: String = tribe.resource_areas.selected_id
	if tribe.resource_areas.drawing or identity == "": return ""
	tribe.panel._collapsed = false
	ui.select_area(identity)
	ui._target.value = 48
	ui._kind.select(Areas.KINDS.find(source.resource_id))
	await _click(ui._apply, tribe)
	return identity

func _record_local(tribe: Node, stage: String) -> void:
	ledger.append({"stage": stage, "stock": tribe.village().stock.duplicate(), "delivered": tribe.village().delivered,
		"sources": Sources.entries(tribe.village()).duplicate(true), "members": tribe.village().members.duplicate(true)})

func _capture_source(tribe: Node, name_hint: String) -> void:
	tribe.panel.refresh()
	for i in range(4): await tree.process_frame
	var amount: Label = tribe.panel._resource_area._amount
	tribe.panel._scroll.ensure_control_visible(amount)
	for i in range(4): await tree.process_frame
	_expect(amount.is_visible_in_tree() and tribe.panel._scroll.get_global_rect().has_point(amount.get_global_rect().get_center()), "Canonical source amount is hidden in capture.")
	await _capture(tribe, name_hint)

func _done_local() -> void:
	Engine.time_scale = 1.0
	for failure: String in failures: push_error(failure)
	if failures.is_empty(): print("R33_05_LOCAL_WORLD_PASSED: actual source clicks, finite terrain objects, physical pickup/arrival, two areas, rollback and certified far return.")
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)

func _craft_first_flint_tool(tribe: Node) -> void:
	# Continue the SAME actual source campaign after its existing near/far
	# assertions. No source, stock, position or construction result is invented.
	tribe.set_physics_process(true)
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 30000)
	_expect(tribe.is_active(), "Craft continuation controller was not ready.")
	if not tribe.is_active(): return
	Engine.time_scale = 2.0
	tribe.select_all()
	_expect(tribe.issue_order("move", tribe.anchor()), "Craft workers could not return from existing source scenario.")
	await _until(func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), 30000)
	tribe.select_member(tribe.village().members[1].id)
	_expect(tribe.issue_order("wood"), "Craft wood gathering failed.")
	await _until(func() -> bool: return tribe.village().stock.wood >= 3, 40000)
	_expect(tribe.village().stock.wood >= 3, "Craft wood never physically reached storage.")
	_expect(tribe.issue_order("wait"), "Could not stop gathered craft wood.")
	var extra: String = ""
	for source: Dictionary in Sources.entries(tribe.village()).values():
		if source.resource_id == "flint" and source.remaining == 1 and tribe.resource_areas.reachable(tribe.village().members[0], source):
			extra = source.id
			break
	_expect(extra != "", "No unconsumed reachable second finite flint exists.")
	if extra == "": return
	var ui: VBoxContainer = tribe.panel._resource_area
	tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(tribe.panel._work_page)
	ui.select_source(extra)
	await _click(ui._add, tribe)
	await _until(func() -> bool: return tribe.village().stock.flint == 2, 75000)
	_expect(tribe.village().stock.flint == 2 and Sources.get_source(tribe.village(), extra).remaining == 0, "Second finite flint did not arrive before craft.")
	if tribe.village().stock.flint != 2: return
	tribe.set_physics_process(false)
	tribe.select_all()
	tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(tribe.panel._build_page)
	var paid: Dictionary = tribe.village().stock.duplicate()
	var before: Dictionary = tribe.village().duplicate(true)
	var committed: String = FileAccess.get_file_as_string(saves.save_path)
	DirAccess.make_dir_absolute(saves.save_path + ".tmp")
	await _click(tribe.panel._buttons["tool"], tribe)
	_expect(tribe.village() == before and FileAccess.get_file_as_string(saves.save_path) == committed, "Failed craft save lost materials or altered checkpoint.")
	DirAccess.remove_absolute(saves.save_path + ".tmp")
	await _click(tribe.panel._buttons["tool"], tribe)
	_expect(tribe.village().project.get("tool_recipe") == 1 and tribe.village().project.control.schema == 2, "Real tool button did not create protected current material recipe.")
	_expect(tribe.village().stock.wood == paid.wood - 3 and tribe.village().stock.flint == paid.flint - 2 and tribe.village().stock.stone == paid.stone, "Craft reservation used stone, free goods or duplicate charges.")
	tribe.set_physics_process(true)
	await _until(func() -> bool: return tribe.village().members.any(func(m: Dictionary) -> bool: return m.construction_id != ""), 10000)
	tribe.set_physics_process(false)
	_expect(tribe.village().members.any(func(m: Dictionary) -> bool: return m.construction_id != "") and tribe.village().tools == 0, "Actual residents skipped reserved material cargo.")
	var held: String = Migration.fingerprint(tribe.village())
	_expect(saves.save_now() and saves.load_now(), "Physical held tool save/reload failed: " + saves.last_error)
	_expect(Migration.fingerprint(state.get_current_body_record().tribe) == held, "Reload changed held craft materials or work.")
	tribe.set_physics_process(true)
	await _until(func() -> bool: return tribe.is_active() and not tribe.navigation.pending, 30000)
	await _until(func() -> bool: return tribe.village().tools == 1, 30000)
	_expect(tribe.village().tools == 1 and tribe.village().project.is_empty() and tribe.village().stock.flint == 0, "Actual arrived-material craft did not finish exactly one tool.")
	_expect(saves.save_now() and saves.load_now() and state.get_current_body_record().tribe.tools == 1, "Completed real tool did not survive save/reload.")
	print("FLINT_TOOL_WORLD_PASSED: gathered wood + two distinct finite flints, actual source-worker/tool UI, failed-save rollback, resident material cargo, held reload and one completed tool.")
	Engine.time_scale = 1.0
