extends SceneTree
## Real sphere, real founder and shipment. Only the optional captures suppress
## the 3D backdrop. Interactions go through the running game's GUI input.
func _initialize() -> void: call_deferred("_run")
func _run() -> void: root.add_child(RegionalProbe.new())

class RegionalProbe extends "res://core/diagnostics/settlement_runtime_probe.gd":
	const Places = preload("res://ui/world_map/regional_places.gd")
	const Freight = Places.Freight
	var atlas: CanvasLayer
	var tribe: Node
	var region: Control
	var directory: String

	func _run() -> void:
		saves = tree.root.get_node("SaveGameService")
		state = tree.root.get_node("GameState")
		flow = tree.root.get_node("SessionFlow")
		saves.session_managed = true
		saves.autosave_enabled = false
		tree.root.content_scale_size = Vector2i.ZERO
		tree.root.size = Vector2i(1280, 720)
		tree.root.get_node("LocaleManager")._apply("de")
		var args := OS.get_cmdline_user_args()
		if "--capture-dir" in args and DisplayServer.get_name() != "headless":
			directory = args[args.find("--capture-dir") + 1]
			DirAccess.make_dir_recursive_absolute(directory)
			tree.root.disable_3d = true
		await _open(saves.create_slot("Regionale Versorgung", 15838, Cube.MODE))
		if not _expect_world(): await _complete(); return
		atlas = tree.get_first_node_in_group(&"world_map")
		region = atlas._region
		tribe = tree.current_scene.get_node("Nest/Tribe")
		_expect(atlas._regional_rows().is_empty(), "Pre-tribal game exposes settlements")
		var home: Node = tree.current_scene.get_node("Nest/HomeGroup")
		_expect(home.establish_home().get("ok", false), "Founding home failed")
		await _until(func() -> bool: return home.actors.size() == 2, 10000)
		_expect(tribe.panel.open_confirmation(), "Tribal confirmation failed")
		tribe.panel.confirm.pressed.emit()
		await _until(_ready_for_orders, 18000)
		if not _ready_for_orders(): _expect(false, tribe.status); await _complete(); return
		atlas.tracker.update_exploration()
		if not await _open_region(1): await _complete(); return
		await _navigation_checks()
		if not failures.is_empty(): await _complete(); return
		await _found_and_gather()
		if not failures.is_empty(): await _complete(); return
		await _shipment()
		if not failures.is_empty(): await _complete(); return
		await _management()
		await _complete()

	func _ready_for_orders() -> bool:
		return tribe.is_active() and tribe.domestication.is_active() and not tribe.navigation.pending

	func _open_region(count: int) -> bool:
		await _key(KEY_M)
		if not atlas.is_open or not tree.paused or not atlas._region_toggle.is_visible_in_tree():
			_expect(false, "M did not offer the regional map")
			return false
		await _click(atlas._region_toggle)
		_expect(region.visible and region.rows.size() == count, "Unexpected region count %d vs %d" % [region.rows.size(), count])
		return failures.is_empty()

	func _navigation_checks() -> void:
		var body: Dictionary = tribe.body()
		var saved: Dictionary = body.duplicate(true)
		var known: Dictionary = atlas.tracker.atlas.data.duplicate(true)
		var clock: float = state.campaign.data.elapsed_seconds
		var center: Vector2 = atlas.projection.center
		var zoom: float = atlas.range_m
		await _frames(6)
		_expect(region.chart._can_found and region.rows[0].active, "Founding band missing")
		var unseen: Color = region.chart._sample(Vector2(40000, 40000))
		_expect(unseen == preload("res://ui/design/design_system.gd").INK, "Relief sampled unexplored ground")
		await _shot("heimat")
		_expect(body == saved and atlas.tracker.atlas.data == known and clock == state.campaign.data.elapsed_seconds, "Inspection changed progress, stocks or fog")
		var bad: Dictionary = body.duplicate(true)
		Collection.village(bad).faction_id = "foreign"
		_expect(Places.read(bad, state.campaign.data).is_empty(), "Foreign village became manageable")
		var hidden: Dictionary = region.rows[0].duplicate(true)
		hidden.address = region.chart.surface.address_at(Vector2(40000, 40000))
		_expect(not Places.track(body, hidden, atlas.tracker.atlas) and body == saved, "A waypoint bypassed fog")
		_expect(not region._waypoint.disabled, "Home is not a known target")
		DirAccess.make_dir_absolute(saves.save_path + ".tmp")
		await _click(region._waypoint)
		DirAccess.remove_absolute(saves.save_path + ".tmp")
		await _shot("hinweis")
		_expect(Places.Navigation.view(body).is_empty() and region._note == "NAV_SAVE_FAILED", "Failed save left a waypoint")
		await _click(region._waypoint)
		var pins: Dictionary = Places.Navigation.view(body).get("waypoints", {})
		_expect(pins.size() == 1 and region._waypoint.disabled, "Home was not saved and tracked")
		if pins.is_empty(): return
		var pin: String = pins.keys()[0]
		_expect(atlas._edit_navigation(func(value: Dictionary) -> bool: return Places.Navigation.rename(value, pin, "Mein Weg") and Places.Navigation.clear_target(value)), "Could not rename and deselect")
		region.refresh()
		await _click(region._waypoint)
		_expect(pins.size() == 1 and pins[pin].name == "Mein Weg" and Places.Navigation.view(body).target.id == pin, "Retarget duplicated or renamed a player waypoint")
		await _key(KEY_ESCAPE)
		_expect(atlas.is_open and not region.visible and tree.paused and center == atlas.projection.center and zoom == atlas.range_m, "Returning lost atlas state")
		await _key(KEY_M)
		_expect(not tree.paused, "Close leaked the pause")

	func _found_and_gather() -> void:
		var members: Array = tribe.village().members
		var founder: String = members[2].id
		var carrier: String = members[1].id
		tree.paused = true
		var point: Vector3 = await _candidate(tribe)
		tree.paused = false
		if not point.is_finite(): _expect(false, "No clear settlement point"); return
		tribe.select_member(founder)
		_expect(tribe.issue_order("move", point), "Founder order rejected")
		await _until_work(func() -> bool: return tribe.member_record(founder).order == "wait", 20.0, "walk")
		_expect(await tribe.settlements.found(), "Physical outpost rejected")
		if not failures.is_empty(): return
		tribe.select_member(carrier)
		_expect(tribe.issue_order("wood"), "Gather order rejected")
		await _until_work(func() -> bool: return tribe.village().stock.wood >= 2, 36.0, "wood")
		_expect(tribe.issue_order("move", tribe.anchor()), "Return to depot rejected")
		await _until_work(func() -> bool: return tribe.member_record(carrier).order == "wait" and tribe.member_record(carrier).cargo == "", 15.0, "return")
		_expect(tribe.neighbors.contact(), "No contact with the Uferbund")
		tribe.select_member(carrier)
		print("REGION founded, gathered, contacted")

	func _shipment() -> void:
		var body: Dictionary = tribe.body()
		var source: String = Collection.selected_id(body)
		var target: String = Collection.ids(body)[1]
		var stock: int = tribe.village().stock.wood
		if not await _open_region(3): return
		_expect(not region.chart._can_found, "Founding band outlived the second settlement")
		# Isolate the same contact before an outpost is displayed. The
		# founding extent would obscure most of this short trade route.
		var pair := preload("res://ui/world_map/regional_chart.gd").new()
		add_child(pair)
		pair.size = Vector2(640, 480)
		var contacts: Array[Dictionary] = [region.rows[0], region.rows[2]]
		pair.configure(contacts, atlas.tracker)
		var wide: float = pair.terrain.radius
		pair.focus_site(1)
		var gap: float = pair.point_at(contacts[0].address).distance_to(pair.point_at(contacts[1].address))
		_expect(not pair._show_band() and pair.terrain.radius < wide and gap > pair._scale() * 80, "Market route hidden behind pins")
		pair.focus_site(0)
		_expect(pair._show_band() and is_equal_approx(pair.terrain.radius, wide), "Home band not restored")
		pair.clear()
		pair.queue_free()
		await _site_click(1)
		_expect(region.current == 1 and region._suggested == "wood", "Regional supply shortcut is missing")
		await _shot("aussenlager")
		await _click(region._supply)
		var page: Node = tribe.panel._settlement_page
		var form: Node = page._freight
		_expect(not tree.paused and form.is_visible_in_tree() and form._destination == target and form._resource.selected == Freight.Ledger.KINDS.find("wood"), "Supply form has wrong endpoint or resource")
		_expect(tribe.village().id == source and tribe.village().stock.wood == stock and not Freight.active(body), "Planning transferred goods without confirmation")
		var icons = preload("res://ui/design/field_icons.gd")
		_expect(form._resource.get_item_icon(form._resource.selected) == icons.icon("wood", 20), "Shipment lacks the shared wood symbol")
		_expect(region._lines.wood.row.get_child(0).texture == icons.icon("wood", 22), "Regional stock uses another wood symbol")
		_expect(form._send.get_parent() == form._amount.get_parent() and form._send.get_parent() == form._resource.get_parent(), "Shipment controls split across different rows")
		if not failures.is_empty(): return
		tribe.panel._scroll.ensure_control_visible(form._send)
		await _frames(5)
		await _click(form._send)
		_expect(Freight.active(body) and tribe.village().stock.wood == stock - 1, "Confirmation did not reserve exactly one item")
		if not Freight.active(body): return
		await _until(func() -> bool: return Freight.job(body).status == "moving", 3000)
		var start: float = state.campaign.data.elapsed_seconds
		await _until(func() -> bool: return state.campaign.data.elapsed_seconds > start + 2.8, 6500)
		if not await _open_region(3): return
		var job: Dictionary = Freight.job(body).duplicate(true)
		var fog: Dictionary = atlas.tracker.atlas.data.duplicate(true)
		_expect(not region.rows[1].freight.is_empty(), "Missing freight")
		if region.rows[1].freight.is_empty(): return
		var route: Dictionary = region.rows[1].freight
		_expect(route.route.size() == job.route.nodes.size() and route.position == Freight.member(body).position, "Path or carrier is not the saved one")
		await _shot("lieferweg")
		await _site_click(2)
		_expect(region.current == 2 and region.rows[2].contact.status == "offered", "Contact did not open")
		var wrong: Dictionary = body.duplicate(true)
		wrong.tribal_neighbor.village_id = target
		_expect(Places.read(wrong, state.campaign.data).size() == 2, "Unrelated contact became manageable")
		var stale: Dictionary = region.rows[2].duplicate(true)
		stale.manager = target
		_expect(not atlas._current_region_place(stale), "Unverified action was accepted")
		await _shot("uferbund")
		await _compact()
		_expect(job == Freight.job(body) and fog == atlas.tracker.atlas.data, "Paused chart moved shipment or charted new terrain")
		await _key(KEY_M)
		await _until_work(func() -> bool: return not Freight.active(body), 22.0, "delivery")
		_expect(Collection.village(body, target).stock.wood == 1 and tribe.village().stock.wood == stock - 1, "Shipment missed its destination")

	func _management() -> void:
		var body: Dictionary = tribe.body()
		var origin: String = Collection.selected_id(body)
		var other: String = Collection.ids(body)[1]
		if not await _open_region(3): return
		await _click(region.tabs[1])
		await _click(region._action)
		await _until(_ready_for_orders, 35000)
		var page: Node = tribe.panel._settlement_page
		_expect(tribe.village().id == other and page.is_visible_in_tree() and page._ids[page._places.selected] == other, "Could not manage outpost")
		if not await _open_region(3): return
		_expect(region.current == 1, "Active site not preselected")
		await _click(region.tabs[2])
		await _click(region._action)
		await _until(_ready_for_orders, 35000)
		_expect(tribe.village().id == origin and tribe.panel._neighbors.is_visible_in_tree() and tribe.neighbors.data().name == "Uferbund", "Foreign affairs did not use the home settlement")

	func _compact() -> void:
		var locale: Node = tree.root.get_node("LocaleManager")
		var display: Node = tree.root.get_node("DisplaySettings")
		locale._apply("en")
		tree.root.size = Vector2i(800, 600)
		display.ui_scale = 1.5
		atlas._layout()
		await _frames(8)
		_expect(atlas._header.text == "REGION_OPEN", "Long heading could clip in the narrow layout")
		_expect(region.current == 2 and region.tabs[1].text == "Outpost", "Locale reset the selected place")
		var panel: Rect2 = atlas._panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, atlas._panel.size)
		_expect(Rect2(Vector2.ZERO, Vector2(tree.root.size)).grow(2).encloses(panel), "Compact controls leave the viewport " + str(panel))
		region._scroll.ensure_control_visible(region._action)
		await _frames(4)
		_expect(region._scroll.get_global_rect().grow(1).encloses(region._action.get_global_rect()), "Action not reachable when scaled")
		await _shot("compact")
		tree.root.size = Vector2i(1280, 720)
		display.ui_scale = 1.0
		locale._apply("de")
		atlas._layout()
		await _frames(6)

	func _shot(title: String) -> void:
		if directory.is_empty(): return
		await _until(func() -> bool: return region.chart.terrain.completed, 10000)
		for frame: int in 3:
			await tree.process_frame
			RenderingServer.force_draw(false, 0.016)
		_expect(tree.root.get_texture().get_image().save_png(directory.path_join(title + ".png")) == OK, "Screenshot failed")

	func _site_click(index: int) -> void:
		var point: Vector2 = region.chart.point_at(region.rows[index].address)
		await _mouse(region.chart.get_global_transform_with_canvas() * point)
		_expect(region.current == index, "Chart hit the wrong location")

	func _click(button: Button) -> void:
		if not button.is_visible_in_tree() or button.disabled:
			_expect(false, "Unavailable control " + str(button.name))
			return
		if region.visible and region._scroll.is_ancestor_of(button):
			await _frames(4)
			region._scroll.ensure_control_visible(button)
			await _frames(3)
		var receipt: Array[bool] = [false]
		var receive: Callable = func() -> void: receipt[0] = true
		button.pressed.connect(receive, CONNECT_ONE_SHOT)
		await _mouse(button.get_global_transform_with_canvas() * (button.size / 2))
		_expect(receipt[0], "Click did not reach " + str(button.name))
		if button.pressed.is_connected(receive): button.pressed.disconnect(receive)

	func _mouse(point: Vector2) -> void:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		Input.parse_input_event(motion)
		await tree.process_frame
		for down: bool in [true, false]:
			var event := InputEventMouseButton.new()
			event.position = point
			event.global_position = point
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			Input.parse_input_event(event)
			await _frames(3)

	func _key(key: int) -> void:
		for down: bool in [true, false]:
			var event := InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = down
			Input.parse_input_event(event)
			await _frames(3)

	func _frames(count: int) -> void:
		for frame: int in count: await tree.process_frame

	func _complete() -> void:
		tree.paused = false
		for failure: String in failures: push_error(failure)
		if failures.is_empty(): print("REGIONAL_ATLAS_PASSED: real sites, protected fog, target rollback, stock, transport, locale, handoffs")
		await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)
