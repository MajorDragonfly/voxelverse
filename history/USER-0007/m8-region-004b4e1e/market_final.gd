extends "res://tests/regional_market_world_test.gd"
## Additional UI probe for the combined branch, using the existing scenario.
## The host market test seeds inputs and its phase-2 receipt, walks all trips,
## asserts conservation, performs rollback and reopens the save on a cold engine.
func _run() -> void:
	if DisplayServer.get_name() != "headless": root.disable_3d = true
	await super._run()

func _click(button: Button, before_press: Callable = Callable()) -> void:
	var page: Node = tribe.panel._neighbors
	var check_stall: bool = button == page.market_button
	var check_route: bool = button == page.wood_button
	await super._click(button, before_press)
	if not check_stall and not check_route: return
	var chart: Node = get_first_node_in_group(&"world_map")
	chart.tracker.update_exploration()
	if not chart.open_map():
		_expect(false,"Atlas unavailable for signed market")
		return
	chart.toggle_region()
	var region: Control = chart._region
	if region.rows.size() != 2:
		_expect(false, "Missing market in regional UI")
		chart.close_map()
		await _frames(3)
		return
	await _frames(4)
	await super._click(region.tabs[1])
	_expect(region.current == 1 and not region.chart._show_band(), "Market view did not zoom")
	if check_route:
		_expect(region.rows[1].contact.trade.active, "No active trade at snapshot")
	var before: Dictionary = tribe.neighbors.data().duplicate(true)
	var clock: float = state.campaign.data.elapsed_seconds
	var end: int = Time.get_ticks_msec() + 12000
	while not region.chart.terrain.completed and Time.get_ticks_msec() < end: await process_frame
	await _frames(4)
	_expect(region.rows[1].contact.market.met and region.rows[1].contact.trade.exchanges == 3, "Missing signed pact, or incomplete trip counted")
	_expect(region.rows[1].stock == before.stock and region.rows[1].id == before.id,"Stale partner")
	var label: String = "marktpakt" if check_stall else "export"
	if check_route:
		_expect(region.rows[1].contact.trade.reverse and not region.rows[1].courier.is_empty(), "Missing reverse shipment/actual courier")
		_expect("Food" in region._route.text and "Uferbund" in region._route.text, "Wrong outbound resource: " + region._route.text)
	else:
		_expect(region._status.text == "Marktpakt", "Wrong German status")
	print("REGION_MARKET ",label," ",region._status.text," ",region._route.text)
	if DisplayServer.get_name() != "headless":
		var args := OS.get_cmdline_user_args()
		var folder: String = args[args.find("--capture-dir") + 1]
		DirAccess.make_dir_recursive_absolute(folder)
		for frame in range(3):
			await process_frame
			RenderingServer.force_draw(false,0.016)
		_expect(root.get_texture().get_image().save_png(folder.path_join(label + ".png")) == OK, "Could not capture market")
	_expect(before == tribe.neighbors.data() and clock == state.campaign.data.elapsed_seconds, "Map advanced trade")
	chart.close_map()
	await _frames(3)
