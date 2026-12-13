extends "res://tests/river_council_world_test.gd"
## Extra cross-branch observation of the completed cold save. Only the camera
## and overlay visibility are changed for the close-ups.
func _restart_market() -> void:
	var expected := Atomic.parse_dictionary(FileAccess.get_file_as_string(EXPECTED))
	await flow.load_game(expected.path)
	if not await _wait_for_village(false): return
	Engine.time_scale = 1.0
	var data: Dictionary = tribe.neighbors.data()
	_expect(Council.allied(data.barter) and data.stock.wood == 4 and data.stock.food == 0, "Incorrect cold save for integrated market")
	if not failures.is_empty(): return
	var props: Node3D = tribe.neighbors.props
	_expect(props.has_node("RiverMarket") and props.get_child_count() == 1, "Flags not batched on actual world")
	var cam: Camera3D = tribe.camera
	tribe.neighbors.focus()
	await _frames(155)
	_check_stalls()
	for m: Dictionary in data.members:
		var frame: Transform3D = props.global_transform.affine_inverse()
		print("STALL_", m.name, " ", frame * tribe.neighbors.actors[m.id].global_position," blocked ",m.blocked, " stops ",tribe.neighbors._stalls.get(m.id, []).size())

	var at := props.global_transform
	var stored := cam.global_transform
	var old_size := cam.size
	paused = true
	tribe.panel.hide()
	var old_view := cam.projection
	root.disable_3d = false
	await _frames(5)
	var i := 0
	for eye: Vector3 in [Vector3(8, 8, 14), Vector3(-9, 6, 14)]:
		var aim := at * Vector3(0, 2.4, 0.48)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 8.3
		cam.look_at_from_position(aim + at.basis * eye, aim, at.basis.y)
		await _snapshot("uferbund-%d" % i)
		i += 1
		print("RAT_WORLD_SHOT ", i, " ", props.get_child(0).multimesh.instance_count)
	root.disable_3d = true
	cam.global_transform = stored
	cam.size = old_size
	cam.projection = old_view
	tribe.panel.show()
	paused = false
	await _frames(5)
	Engine.time_scale = 0.1
	_expect(tribe.neighbors.council_result("wood", 2, expected.courier).ok, "No new contract after reloading")
	await _frames(8)
	var chart: Node = get_first_node_in_group(&"world_map")
	chart.tracker.update_exploration()
	_expect(chart.open_map(), "Map unavailable")
	if not failures.is_empty(): return
	chart.toggle_region()
	var region: Control = chart._region
	await _frames(4)
	await _click(region.tabs[1])
	var row: Dictionary = region.rows[1]
	var clock: float = state.campaign.data.elapsed_seconds
	var before := data.duplicate(true)
	var end: int = Time.get_ticks_msec() + 12000
	while not region.chart.terrain.completed and Time.get_ticks_msec() < end: await process_frame
	await _frames(5)
	_expect(row.contact.council.allied and row.contact.council.amount == 2 and row.contact.council.done == 0, "Treaty not in map snapshot")
	_expect(row.contact.trade.active and row.contact.trade.reverse and row.contact.trade.exchanges == 10 and not row.courier.is_empty(), "Trade and map disagree")
	_expect(row.stock == data.stock and data == before and clock == state.campaign.data.elapsed_seconds, "Map mutated village or clock")
	print("RAT_ATLAS ", region._route.text, " ", row.contact.council)
	await _snapshot("lieferweg")
	chart.close_map()
	await _frames(6)
	Engine.time_scale = 3.0
	await _until(func() -> bool: return not Neighbor.Barter.active(data), 1800)
	_expect(data.stock.wood == 2 and data.stock.food == 2 and Neighbor.progress(data).trade.exchanges == 12, "Unpausing did not deliver the two shipments")
	if failures.is_empty(): print("RAT_ATLAS_PASSED")
