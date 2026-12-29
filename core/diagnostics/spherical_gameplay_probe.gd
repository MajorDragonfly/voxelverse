extends "res://core/diagnostics/spherical_campaign_probe.gd"
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
var production_kind: String = "milk"
var tool_flint_sources: Array[String] = []

func _run() -> void:
	if "--egg-production" in OS.get_cmdline_user_args(): production_kind = "eggs"
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	if "--animal-travel-restart" in OS.get_cmdline_user_args():
		await preload("res://core/diagnostics/animal_travel_scenario.gd").new(self).restart()
		await _finish()
		return
	if "--sphere-gameplay-restart" in OS.get_cmdline_user_args():
		await _restart_gameplay()
		await _finish()
		return
	var path: String = saves.create_slot("Radiale Gemeinschaft", 15838, Cube.MODE)
	_stage("open_campaign")
	await _open(path)
	if not _expect_world(): await _finish(); return
	var scene: Node3D = tree.current_scene
	var player: CharacterBody3D = scene.player
	var population: Node = scene.population
	await _until(func() -> bool: return population.animals.size() >= 2 and population.plants.size() >= 2, 30000)
	_expect(population.animals.size() >= 2, "No shared physical wildlife on sphere.")
	_expect(population.plants.size() >= 2, "No finite food on sphere.")
	print("SPHERE_POPULATION ", population.animals.size(), " ", population.plants.size())
	var home: Node = scene.get_node("Nest/HomeGroup")
	var result: Dictionary = home.establish_home()
	_expect(result.get("ok", false), "Home failed: " + str(result))
	await _until(func() -> bool: return home.actors.size() == 2, 10000)
	if home.actors.size() != 2: await _finish(); return
	var tribe: Node = scene.get_node("Nest/Tribe")
	_stage("village_handoff")
	# Shared interface constructs the same reversible handoff as the regular UI.
	var reason: String = tribe.prepare_confirmation()
	_expect(reason.is_empty(), "Radial village preparation failed: " + reason)
	if not reason.is_empty(): await _finish(); return
	print("SPHERE_VILLAGE_PREPARED ", tribe.navigation.graph.get_point_count())
	_expect(tribe.panel.open_confirmation(), "Shared confirmation did not open.")
	tribe.panel.confirm.pressed.emit()
	await _until(func() -> bool: return tribe.is_active(), 12000)
	_expect(tribe.is_active(), "Shared handoff failed: " + tribe.status + " / " + saves.last_error)
	if not tribe.is_active(): await _finish(); return
	var ids: Array = tribe.village().members.map(func(m: Dictionary) -> String: return m.id)
	_expect(tribe.actors.size() == 3 and home.actors.is_empty(), "Handoff duplicated home residents.")
	tribe.select_member(ids[0])
	_stage("wood_freight")
	_expect(tribe.issue_order("wood"), "Radial resident could not accept work.")
	await _until(func() -> bool: return tribe.member_record(ids[0]).cargo == "wood", 16000)
	_expect(tribe.member_record(ids[0]).cargo == "wood", "Resident did not collect real wood: " + tribe.status)
	_expect(tribe.issue_order("wait"), "Cannot pause loaded carrier.")
	var cargo: String = tribe.member_record(ids[0]).cargo
	if not await _prepare_tool_flint(tribe, ids[0]): await _finish(); return
	_expect(tribe.neighbors.contact(), "No reachable neighbor: " + tribe.status)
	_expect(not tribe.body().get("tribal_neighbor", {}).is_empty(), "Neighbor missing.")
	print("SPHERE_VILLAGE_ACTIVE ", tribe.actors.size(), " ", cargo, " ", tribe.neighbors.actors.size())
	var before: Dictionary = state.get_current_body().home_group.duplicate(true)
	_stage("village_save_reload")
	flow.toggle_pause()
	_expect(saves.save_now(), "Home/population save failed: " + saves.last_error)
	var raw: Dictionary = saves._read_save(path)
	_expect(saves._validate_save(raw).is_empty(), "Saved radial gameplay did not validate.")
	flow.resume()
	var locations: Dictionary = {}
	for id in scene.adapter.attached:
		locations[id] = Space.encode(self, scene.adapter.attached[id].global_position)
	var origin: Array = scene.terrain.origin.duplicate()
	scene.terrain.rebase([origin[0] + 123.0, origin[1] - 74.0, origin[2] + 51.0])
	for id in locations:
		_expect(Home.distance(locations[id], Space.encode(self, scene.adapter.attached[id].global_position)) < 0.005, "Rebase moved bound gameplay root: " + id)
	_expect(Home.validate(before, state.get_current_body().id, state.campaign.data.player_species_id).is_empty(), "Canonical home invalid.")
	_expect(saves.save_now(), "Post-rebase village save failed: " + saves.last_error)
	var checkpoint: Dictionary = saves._read_save(path)
	flow.return_to_title()
	await tree.scene_changed
	await _open(path, true)
	if not _expect_world(): await _finish(); return
	if not _expect_step(state.get_current_body().get("tribe") is Dictionary, "Reload lost the saved tribe: " + saves.last_error):
		await _finish()
		return
	_expect(Migration.fingerprint(state.get_current_body().tribe) == Migration.fingerprint(Registry.active(checkpoint.game_state).tribe), "Restart changed resident orders or cargo.")
	flow.resume()
	await _until(func() -> bool: return tree.current_scene.get_node("Nest/Tribe").is_active(), 45000)
	tribe = tree.current_scene.get_node("Nest/Tribe")
	_expect(tribe.is_active() and tribe.member_record(ids[0]).cargo == cargo, "Restart lost loaded carrier.")
	tribe.select_member(ids[0])
	tribe.issue_order("resume")
	await _until(func() -> bool: return tribe.village().stock.wood > 0, 16000)
	_expect(tribe.village().stock.wood > 0, "Carrier did not physically deliver after restart.")
	await _animal_chain(tribe)
	flow.return_to_title()
	await tree.scene_changed
	if failures.is_empty(): print("SPHERICAL_GAMEPLAY_PASSED: shared radial population, home, village, loaded cargo, neighbor, rebase and restart.")
	await _finish()

func _until(predicate: Callable, milliseconds: int) -> void:
	var started: int = Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < milliseconds: await tree.process_frame

func _until_work(predicate: Callable, tribe: Node, milliseconds: int) -> Dictionary:
	# A blocked path can request another sliced graph while a job is running.
	# Keep the original active-work limit and a separate bounded graph budget.
	var elapsed := {"work_ms": 0, "navigation_ms": 0}
	var last: int = Time.get_ticks_msec()
	while not predicate.call() and elapsed.work_ms < milliseconds and elapsed.navigation_ms < 45000:
		var key: String = "work_ms" if tribe.navigation.is_ready() else "navigation_ms"
		await tree.process_frame
		var now: int = Time.get_ticks_msec()
		elapsed[key] += now - last
		last = now
	return elapsed

func _prepare_tool_flint(tribe: Node, held_id: String) -> bool:
	# Real idle residents gather in parallel with the original neighbor/rebase/
	# checkpoint/reload sequence. The loaded wood carrier keeps its own cargo.
	var sources = preload("res://world/tribe/local_resource_source_model.gd")
	var admission: Dictionary = await _until_work(func() -> bool: return tribe.village().economy.has(sources.FIELD), tribe, 45000)
	print("SPHERE_TOOL_SOURCE_ADMISSION ", JSON.stringify({"elapsed": admission, "active": tribe.is_active(), "ready": tribe.navigation.is_ready(), "pending": tribe.navigation.pending,
		"cursor": tribe.resource_areas._source_cursor, "candidates": tribe.resource_areas._source_candidates.size(), "proposals": tribe.resource_areas._source_proposals.size(), "failed": tribe.resource_areas._source_failed,
		"bank": tribe.village().economy.get(sources.FIELD, {})}))
	if not _expect_step(tribe.village().economy.has(sources.FIELD), "Actual bounded finite-source admission did not finish before tool gathering."): return false
	tool_flint_sources.clear()
	for source: Dictionary in sources.sources(tribe.village(), "flint"):
		if source.remaining == 1 and tribe.resource_areas.reachable(tribe.village().members[1], source): tool_flint_sources.append(source.id)
	if not _expect_step(tool_flint_sources.size() >= 2, "Public spherical animal chain lacks two reachable finite tool flints."): return false
	tool_flint_sources = tool_flint_sources.slice(0, 2)
	var held: Dictionary = tribe.member_record(held_id).duplicate(true)
	for identity: String in tool_flint_sources:
		if not _expect_step(tribe.resource_areas.source_workers(identity, 1), "Cannot start independent finite tool flint gathering."): return false
	return _expect_step(tribe.member_record(held_id) == held and held.cargo == "wood" and held.order == "wait", "Parallel finite source commands changed held original wood carrier.")

func _animal_chain(tribe: Node) -> void:
	_stage("build_workshops")
	state.set_simulation_speed(4.0)
	# Let the two independent finite-source jobs finish before stop/move can
	# cancel them. They began while the original wood carrier was held.
	await _until_work(func() -> bool: return int(tribe.village().stock.flint) == 2, tribe, 45000)
	if not _expect_step(int(tribe.village().stock.flint) == 2, "Overlapped finite tool flint did not physically arrive."): return
	var sources = preload("res://world/tribe/local_resource_source_model.gd")
	if not _expect_step(tool_flint_sources.size() == 2, "Recorded finite source identities were lost across scene reload."): return
	for identity: String in tool_flint_sources:
		if not _expect_step(sources.get_source(tribe.village(), identity).get("remaining", -1) == 0, "Overlapped tool flint was not exhausted exactly once."): return
	var data: Dictionary = tribe.village()
	tribe.select_all()
	tribe.issue_order("wait")
	# A conserved starting reserve lets this scenario focus on animal transport.
	for kind in ["wood", "stone", "food"]:
		var amount: int = mini(20 - int(data.stock[kind]), int(data.deposits[kind].remaining))
		if amount > 0:
			data.stock[kind] += amount
			data.deposits[kind].remaining -= amount
	_expect(saves.save_now(), "Conserved reserve invalid: " + saves.last_error)
	# The ordinary radial recipe requires actual finite flint; the conserved
	# wood/stone reserve above must never mint or substitute this new material.
	_expect(tribe.issue_order("move", tribe.anchor()), "Cannot return carriers before tool construction.")
	await _until_work(func() -> bool: return tribe.village().members.all(func(m: Dictionary) -> bool: return m.order == "wait" and m.cargo == ""), tribe, 20000)
	tribe.select_all()
	_expect(tribe.issue_order("tool"), "Cannot start tool construction.")
	await _until(func() -> bool: return tribe.village().tools == 1, 12000)
	if not _expect_step(tribe.village().tools == 1, "Tool construction did not complete."): return
	for kind in ["well", "fiberbed"]:
		var workplace: Vector3 = _site(tribe, kind)
		if not _expect_step(workplace.is_finite(), "No physical site for " + kind): return
		if not _expect_step(tribe.issue_order(kind, workplace), "Cannot build " + kind + ": " + tribe.status): return
		var elapsed: Dictionary = await _until_work(func() -> bool: return tribe.village().economy.stations.has(kind), tribe, 20000)
		print("SPHERE_WORKSHOP ", kind, " ", elapsed)
		if not _expect_step(tribe.village().economy.stations.has(kind), "Construction did not finish: " + kind + " " + str({"elapsed": elapsed, "status": tribe.status, "navigation_pending": tribe.navigation.pending, "project": tribe.village().project, "members": tribe.village().members, "routes": tribe._routes, "goals": tribe._goals})): return
		tribe.issue_order("water" if kind == "well" else "fiber")
		await _until(func() -> bool: return tribe.village().stock["water" if kind == "well" else "fiber"] >= (12 if kind == "well" else 4), 45000)
	tribe.issue_order("wait")
	if not _expect_step(saves.save_now(), "Actual workshop reserve invalid: " + saves.last_error): return
	_stage("approach_wildlife")
	var runtime: Node = tribe.domestication
	await _until(func() -> bool: return runtime.is_active(), 8000)
	# Population publication and real patrols continue after the controller is
	# ready. Observe a live D1 individual, including its bounded return to view.
	await _until(func() -> bool: return _production_animal(runtime) != null, 30000)
	var animal: Node3D = _production_animal(runtime)
	_expect(animal != null, "No live D1 production animal for " + production_kind + ": " + str(_population_status(tribe)))
	if animal == null: return
	var id: String = animal.get_campaign_identity().object_id
	var species_id: String = animal.get_campaign_identity().species_id
	var handler: String = data.members[0].id
	tribe.select_member(handler)
	if not await _approach_live(tribe, runtime, id, handler): return
	for meal in range(10):
		if runtime.controller.record(id).get("status") == "tamed": break
		if not await _approach_live(tribe, runtime, id, handler): return
		var offer: Dictionary = runtime.offer(id)
		_expect(offer.ok, "Production animal offer failed: " + str(offer))
		if not offer.ok: return
		await _until(func() -> bool: return runtime.controller.record(id).pending.is_empty(), 6000)
	_expect(runtime.controller.record(id).get("status") == "tamed", "Production animal did not retain completed food/trust.")
	_expect(runtime.controller.record(id).species_id == species_id and data.members.size() == 3, "Taming changed species or recruited a citizen.")
	print("SPHERE_TAMED ", id)
	_stage("animal_book_and_home")
	var journal: Node = tree.get_first_node_in_group(&"discovery_journal")
	if not _expect_step(journal != null and journal.open_journal(), "Shared animal book did not open in the campaign."): return
	journal._tabs.current_tab = journal.ANIMALS_TAB
	journal.refresh_owned_animals()
	var owned: Array = journal._rows.filter(func(row: Dictionary) -> bool: return row.key == id)
	# Identity and the canonical address are invariant; a German word is not.
	# The same real journal must also pass on an English Windows installation.
	var listed: Dictionary = owned[0].get("_display_data", {}) if owned.size() == 1 else {}
	var listed_place: Variant = listed.get("position")
	var correct_place: bool = listed_place is Dictionary and listed_place.get("body_id") == state.get_current_body().id
	if correct_place:
		correct_place = Home.distance(listed_place, runtime.controller.record(id).position) < 0.005
	var location_text: String = preload("res://ui/discovery/owned_animal_presentation.gd").point(listed_place) if correct_place else ""
	_expect(owned.size() == 1 and listed.get("key") == id and listed.get("species_id") == species_id
		and correct_place and owned[0].location.ends_with(location_text), "Shared campaign book lost the original spherical production animal/address: " + str(owned))
	journal.close_journal()
	await tree.process_frame
	_expect(runtime.issue_command(id, "home").ok, "Radial home command failed.")
	await _until(func() -> bool: return runtime.actor_for(id).global_position.distance_to(tribe.anchor()) < 1.6, 18000)
	_expect(runtime.actor_for(id).global_position.distance_to(tribe.anchor()) < 1.6, "Owned animal did not walk home.")
	_expect(runtime.issue_command(id, "wait").ok, "Radial animal wait failed.")
	tribe.select_all()
	var site: Vector3 = _site(tribe, "laying_site" if production_kind == "eggs" else "pen")
	_expect(site.is_finite(), "No reachable physical pen site.")
	if not site.is_finite(): return
	_expect(tribe.issue_order("laying_site" if production_kind == "eggs" else "pen", site), "Cannot reserve pen construction: " + tribe.status)
	_stage("prepare_pen_navigation")
	await _until(func() -> bool: return not tribe.navigation.pending, 45000)
	if not _expect_step(not tribe.navigation.pending, "Pen navigation did not finish within its separate preparation budget."): return
	_stage("build_pen")
	await _until(func() -> bool: return not tribe.village().husbandry.pens.is_empty(), 45000)
	_expect(not tribe.village().husbandry.pens.is_empty(), "Pen material transport/construction failed: " + str({"status": tribe.status, "project": tribe.village().project, "members": tribe.village().members, "routes": tribe._routes, "goals": tribe._goals}))
	if tribe.village().husbandry.pens.is_empty(): return
	await _until(func() -> bool: return not tribe.navigation.pending, 45000)
	tribe.issue_order("wait")
	tribe.select_member(handler)
	_expect(runtime.issue_command(id, "follow").ok, "Animal did not accept follow.")
	_stage("follow_to_pen")
	# Walk through the pen: follow deliberately stops behind the handler, so
	# the resident's arrival radius must not be mistaken for animal admission.
	var through: Vector3 = site + (site - tribe.anchor()).slide(Space.up(self, site)).normalized() * 1.2
	through = tribe.navigation.snap(through)
	_expect(tribe.issue_order("move", through), "Handler cannot walk through pen.")
	# Follow stops 1.6 m behind the handler. Both species use the game's actual
	# 1.8 m admission rule; a stricter probe-only radius rejects valid arrivals.
	# The real assignment, production and cold return recheck attendance.
	var pen: Dictionary = tribe.village().husbandry.pens[0]
	var pen_point: Vector3 = Space.resolve(tribe, pen.position)
	await _until(func() -> bool: return runtime.actor_for(id).global_position.distance_to(pen_point) <= 1.8, 24000)
	if not _expect_step(runtime.actor_for(id).global_position.distance_to(pen_point) <= 1.8, "Animal did not follow handler inside pen: " + str({"animal": runtime.actor_for(id).global_position, "handler": tribe.actors[handler].global_position, "site": pen_point, "status": runtime.actor_for(id).status, "animal_route": runtime._routes.get(id), "handler_record": tribe.member_record(handler)})): return
	runtime.issue_command(id, "wait")
	_expect(tribe.husbandry.assign(pen.id, id), "D2->D3 admission failed: " + tribe.status)
	if pen.animal_id != id: return
	tribe.select_member(data.members[1].id)
	tribe.assign_profession("keeper")
	tribe.select_member(data.members[2].id)
	tribe.assign_profession("egg_carrier" if production_kind == "eggs" else "milk_carrier")
	_stage("supply_pen")
	# One keeper carries one unit per return trip. Water reaches its four-unit
	# target before food is chosen; allow those five real trips and needs stops.
	await _until(func() -> bool: return tribe.village().husbandry.delivered.food > 0 and tribe.village().husbandry.delivered.water > 0, 60000)
	_expect(tribe.village().husbandry.delivered.food > 0 and tribe.village().husbandry.delivered.water > 0, "Keeper did not physically supply pen: " + str({"delivered": tribe.village().husbandry.delivered, "members": tribe.village().members, "routes": tribe._routes, "status": tribe.status}))
	var carrier: String = data.members[2].id
	_stage("produce_and_collect_" + production_kind)
	var production_start: int = Time.get_ticks_msec()
	var production_first_frame: int = Engine.get_physics_frames()
	var production_physics_seconds: float = 0.0
	var production_diagnostic: int = production_start
	# One batch needs 300 simulation seconds. At 4x this normally fits in
	# 100 seconds, but a busy headless runner can exhaust its physics budget.
	# Preserve those 100 seconds of actual physics, with a separate finite
	# wall-time cap; attendance, supply, production and pickup remain real.
	while tribe.member_record(carrier).cargo != production_kind and production_physics_seconds < 100.0 and Time.get_ticks_msec() - production_start < 240000:
		if Time.get_ticks_msec() >= production_diagnostic:
			production_diagnostic += 20000
			print("SPHERE_PRODUCTION physics_seconds=", production_physics_seconds, " ", _production_status(tribe, id, carrier, pen))
		await tree.physics_frame
		production_physics_seconds = float(Engine.get_physics_frames() - production_first_frame) / Engine.physics_ticks_per_second
	print("SPHERE_PRODUCTION_TIMING ", JSON.stringify({"physics_seconds": production_physics_seconds,
		"wall_seconds": (Time.get_ticks_msec() - production_start) / 1000.0, "complete": tribe.member_record(carrier).cargo == production_kind}))
	if not _expect_step(tribe.member_record(carrier).cargo == production_kind, "No real carrier collected the resource batch: " + str(_production_status(tribe, id, carrier, pen))): return
	_stage("block_loaded_carrier")
	tribe.select_member(carrier)
	tribe.issue_order("wait")
	var stock: int = tribe.village().stock[production_kind]
	var blocker := StaticBody3D.new()
	blocker.collision_layer = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 3, 0.25)
	shape.shape = box
	blocker.add_child(shape)
	# Stage a route obstruction outside every live capsule. An intersecting
	# wall can push the nearby production animal outside its pen while it is
	# still within the legitimate 0.5 m tolerance of its wait target.
	var carrier_position: Vector3 = tribe.actors[carrier].global_position
	var up: Vector3 = Space.up(self, carrier_position)
	var direction: Vector3 = (tribe.anchor() - carrier_position).slide(up).normalized()
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = 4 | 8 # Existing animals, villagers and player; not ground.
	query.margin = 0.1
	var placed: bool = false
	# All witnessed overlaps were on one side of the actual route. Try a
	# bounded sideways offset only if the centered placements all collide.
	# The original 3 m wall still spans the center line by at least 0.6 m.
	var wall_basis: Basis = Space.frame(self, carrier_position, direction)
	for lateral: float in [0.0, 0.6, -0.6, 0.9, -0.9]:
		for distance in [0.9, 1.3, 1.7, 2.1, 2.5, 2.9]:
			query.transform = Transform3D(wall_basis,
				carrier_position + direction * distance + wall_basis.x * lateral + up)
			var occupants: Array[Dictionary] = tribe.actors[carrier].get_world_3d().direct_space_state.intersect_shape(query, 32)
			var occupied_by: Array[Dictionary] = []
			for hit: Dictionary in occupants:
				var collider: Node3D = hit.get("collider") as Node3D
				if not is_instance_valid(collider): continue
				occupied_by.append({"path": str(collider.get_path()),
					"position": collider.global_position, "layer": collider.get("collision_layer")})
			print("SPHERE_CARRIER_OBSTACLE_CANDIDATE ", {"distance": distance, "lateral": lateral,
				"carrier_position": carrier_position, "anchor": tribe.anchor(),
				"up": up, "direction": direction, "transform": query.transform,
				"occupants": occupied_by})
			if not occupants.is_empty(): continue
			tree.current_scene.add_child(blocker)
			blocker.global_transform = query.transform
			placed = true
			print("SPHERE_CARRIER_OBSTACLE ", {"distance": distance, "lateral": lateral, "overlapping_actors": occupants.size()})
			break
		if placed: break
	if not placed:
		blocker.free()
		_expect(false, "No collision-free obstruction for the actual loaded carrier.")
		return
	await tree.physics_frame
	tribe.issue_order("resume")
	await _until(func() -> bool: return tribe.member_record(carrier).blocked, 5000)
	_expect(tribe.member_record(carrier).blocked and tribe.member_record(carrier).cargo == production_kind and tribe.village().stock[production_kind] == stock, "Blocked path delivered or lost cargo.")
	if not _expect_step(tribe.home.has_ground(tribe.actors[carrier].global_position), "Carrier obstacle displaced the resident off the real floor."): return
	tribe.issue_order("wait")
	blocker.queue_free()
	await tree.physics_frame
	# Keep the actual pen attendance requirement after removing the wall;
	# neither the animal nor its wait target is moved by the probe.
	_stage("animal_returns_after_obstacle")
	await _until(func() -> bool: return tribe.husbandry.attendance(pen).error.is_empty(), 20000)
	if not _expect_step(tribe.husbandry.attendance(pen).error.is_empty(), "Animal did not return to its pen after removing the carrier obstacle."): return
	flow.toggle_pause()
	_expect(saves.save_now(), "Loaded product carrier could not save: " + saves.last_error)
	tribe = await preload("res://core/diagnostics/animal_travel_scenario.gd").new(self).run(tribe, id, carrier)
	if not is_instance_valid(tribe): return
	var path: String = saves.save_path
	var expected: Dictionary = {"target": path, "saved": saves._read_save(path)}
	_expect(Atomic.write("user://sphere_gameplay_restart.json", expected, false) == OK, "Cannot preserve production restart evidence.")
	flow.return_to_title()
	await tree.scene_changed
	var output: Array = []
	var arguments: PackedStringArray = ["--headless"]
	if OS.has_feature("editor"): arguments.append_array(["--path", ProjectSettings.globalize_path("res://")])
	arguments.append_array(["--", "--sphere-gameplay-smoke", "--sphere-gameplay-restart"])
	if production_kind == "eggs": arguments.append("--egg-production")
	var code: int = _run_fresh_process(arguments, output)
	_stage("fresh_process_returned")
	_expect(code == 0 and str(output).contains("SPHERE_GAMEPLAY_FRESH_PROCESS_PASSED"), "Fresh production process failed: " + str(output))
	await _open(path, true)
	if not _expect_world(): return
	tribe = tree.current_scene.get_node("Nest/Tribe")
	flow.resume()
	await _until(func() -> bool: return tribe.is_active(), 45000)
	tribe.select_member(carrier)
	_expect(tribe.member_record(carrier).cargo == production_kind, "Reload lost real resource cargo.")
	var stock_before_delivery: int = tribe.village().stock[production_kind]
	var meals_before_delivery: int = tribe.village().economy[production_kind + "_meals"]
	var received_before_delivery: int = tribe.village().economy[production_kind + "_received"]
	var stored_products: int = stock_before_delivery + meals_before_delivery
	_stage("freight_delivery")
	tribe.issue_order("resume")
	await _until(func() -> bool: return (tribe.member_record(carrier).cargo != production_kind
		and tribe.village().stock[production_kind] + tribe.village().economy[production_kind + "_meals"] > stored_products), 18000)
	_expect(tribe.member_record(carrier).cargo != production_kind and tribe.village().stock[production_kind] + tribe.village().economy[production_kind + "_meals"] > stored_products,
		"Production cycle did not reach storage through actual transport.")
	_expect(int(tribe.village().stock[production_kind]) + int(tribe.village().economy[production_kind + "_meals"]) == stored_products + 1,
		"Physical freight did not add exactly one unit to storage or ordinary meals.")
	_expect(saves.save_now(), "Complete D1/D2/D3 sphere save failed: " + saves.last_error)
	print("SPHERE_MILK_DELIVERED " if production_kind == "milk" else "SPHERE_EGGS_DELIVERED ", tribe.village().economy[production_kind + "_received"])
	_stage(production_kind + "_delivered")
	if production_kind == "eggs":
		# Need processing can eat the delivered unit on its arrival frame.
		# Measure from held cargo, before transport, so that real meal counts.
		_stage("egg_meal")
		print("SPHERE_EGG_MEAL_BASELINE ", JSON.stringify({"stock": stock_before_delivery,
			"meals": meals_before_delivery, "received": received_before_delivery}))
		print("SPHERE_EGG_MEAL_BEFORE ", JSON.stringify(_meal_status(tribe, carrier)))
		_expect(stock_before_delivery == 0, "Egg meal proof started with unrelated stored eggs.")
		if int(tribe.village().economy.eggs_meals) == meals_before_delivery:
			tribe.select_member(carrier)
			_expect(tribe.issue_order("feed"), "Egg carrier could not accept a meal order.")
			await _until(func() -> bool: return tribe.village().economy.eggs_meals > meals_before_delivery, 18000)
		print("SPHERE_EGG_MEAL_AFTER ", JSON.stringify(_meal_status(tribe, carrier)))
		_expect(int(tribe.village().economy.eggs_meals) == meals_before_delivery + 1
			and int(tribe.village().stock.eggs) == 0,
			"Delivered egg did not become exactly one ordinary meal.")
		_expect(saves.save_now(), "Egg meal failed to persist: " + saves.last_error)
		if failures.is_empty(): print("SPHERICAL_EGG_PRODUCTION_PASSED: real laying species, taming, construction, supplies, production, freight, meal and A-B-A restart.")

func _meal_status(tribe: Node, carrier: String) -> Dictionary:
	var weather: Node = tree.get_first_node_in_group(&"campaign_weather")
	var data: Dictionary = tribe.village()
	return {"member": tribe.member_record(carrier).duplicate(true), "stock": data.stock.duplicate(),
		"meals": data.meals, "eggs_meals": data.economy.eggs_meals, "milk_meals": data.economy.milk_meals,
		"clock": state.campaign.data.elapsed_seconds, "paused": tree.paused, "physics_frame": Engine.get_physics_frames(),
		"anchor_distance_m": tribe.actors[carrier].global_position.distance_to(tribe.anchor()),
		"route": tribe._routes.get(carrier, []), "goal": tribe._goals.get(carrier, Vector3.INF),
		"navigation_ready": tribe.navigation.is_ready(), "navigation_pending": tribe.navigation.pending,
		"status": tribe.status, "weather": weather.snapshot() if weather != null else {}}

func _stage(label: String) -> void:
	print("SPHERE_GAMEPLAY_STAGE ", label, " elapsed_seconds=", float(Time.get_ticks_msec()) / 1000.0)

func _restart_gameplay() -> void:
	var expected: Dictionary = Atomic.parse_dictionary(FileAccess.get_file_as_string("user://sphere_gameplay_restart.json"))
	await _open(expected.target, true)
	if not _expect_world(): return
	var body: Dictionary = state.get_current_body_record()
	var previous: Dictionary = Registry.active(expected.saved.game_state)
	for field in ["home_group", "tribe", "domesticated_animals", "tribal_neighbor", "surface_population"]:
		_expect(Migration.fingerprint(body[field]) == Migration.fingerprint(previous[field]), "Fresh process changed production checkpoint: " + field)
	_expect(state.campaign.data.elapsed_seconds == expected.saved.game_state.campaign.elapsed_seconds, "Closed application advanced campaign time.")
	if failures.is_empty(): print("SPHERE_GAMEPLAY_FRESH_PROCESS_PASSED")
	flow.return_to_title()
	await tree.scene_changed

func _site(tribe: Node, kind: String) -> Vector3:
	for point_id: int in tribe.navigation.graph.get_point_ids():
		var candidate: Vector3 = tribe.navigation.graph.get_point_position(point_id)
		if candidate.distance_to(tribe.anchor()) < 6 or candidate.distance_to(tribe.anchor()) > 9: continue
		var free: bool = tribe.navigation.free_shelter(candidate, tribe.village(), kind) if kind in ["pen", "laying_site"] else tribe.navigation.free_workplace(candidate, tribe.village(), kind)
		if free and not tribe.neighbors.occupies(candidate): return candidate
	return Vector3.INF

func _production_status(tribe: Node, id: String, carrier: String, pen: Dictionary) -> Dictionary:
	var animal: Node3D = tribe.domestication.actor_for(id)
	return {"attendance": tribe.husbandry.attendance(pen).error,
		"animal_distance": animal.global_position.distance_to(Space.resolve(tribe, pen.position)) if animal != null else -1.0,
		"animal": tribe.domestication.controller.record(id), "pen": pen,
		"production": tribe.village().husbandry.records.get(id),
		"carrier": tribe.member_record(carrier), "route": tribe._routes.get(carrier),
		"status": tribe.status, "navigation_pending": tribe.navigation.pending}

func _production_animal(runtime: Node) -> Node3D:
	# D1 exposes suitability; an ecology role alone is not proof of production yield.
	for candidate: Node3D in runtime.visible_animals():
		var traits: Dictionary = candidate.blueprint.get("species", {}).get("domestication", {})
		if not candidate.is_dead and float(traits.get("egg_yield" if production_kind == "eggs" else "milk_yield", 0.0)) > 0: return candidate
	return null

func _population_status(tribe: Node) -> Dictionary:
	var population: Node = tree.current_scene.population
	var catalog: Dictionary = tribe.body().fauna_catalog
	var live: Array = []
	for actor: Node3D in population.animals.values():
		live.append({"id": actor.get_campaign_identity().object_id, "dead": actor.is_dead,
			"distance": actor.global_position.distance_to(tribe.anchor()),
			"milk": actor.blueprint.get("species", {}).get("domestication", {}).get("milk_yield", 0.0),
			"eggs": actor.blueprint.get("species", {}).get("domestication", {}).get("egg_yield", 0.0)})
	var habitats: Array = []
	for habitat: Dictionary in catalog.habitats:
		var id: String = population.Habitat.object_id(habitat)
		var saved: Dictionary = population.storage.record(id)
		var spawn: Dictionary = {"next_offset": population._spawn_offsets.get(id, 0)}
		if not population.animals.has(id) and saved.has("location"):
			population._spawn_position(Space.resolve(self, saved.location), population.Catalog.species_for(catalog, habitat.species_id), spawn)
		habitats.append({"id": id, "species_id": habitat.species_id, "generation": habitat.generation,
			"replacement_at": habitat.replacement_at, "saved": not saved.is_empty(),
			"spawn": spawn,
			"encounter": population.saved_encounter(id), "reserved": population._reserved(id),
			"distance": Space.resolve(self, saved.location).distance_to(tribe.anchor()) if saved.has("location") else -1.0})
	return {"habitat_status": catalog.habitat_status, "clock": state.campaign.data.elapsed_seconds, "habitats": habitats,
		"evidence": catalog.species.map(func(entry: Dictionary) -> Dictionary: return {"id": entry.id, "group": entry.group, "status": entry.get("body_evidence", {}).get("status", "pending"), "errors": entry.get("body_evidence", {}).get("errors", [])}),
		"live": live, "storage_error": population.storage_error}

func _approach_live(tribe: Node, runtime: Node, id: String, handler: String) -> bool:
	var start: int = Time.get_ticks_msec()
	var diagnostic_at: int = start + 2000
	var retry_at: int = start
	while Time.get_ticks_msec() - start < 24000:
		var actor: Node3D = runtime.actor_for(id)
		if actor == null: break
		if tribe.member_record(handler).order == "wait" or tribe.member_record(handler).blocked:
			if actor.global_position.distance_to(tribe.actors[handler].global_position) <= runtime.Controller.REACH - 0.1 and runtime.context(id, handler).line_of_sight:
				return tribe.issue_order("wait")
			# A wild animal can temporarily leave the resident's work area.
			# Retry the ordinary approach action when its previous location is
			# blocked, just as a player can select the moving animal again.
			if Time.get_ticks_msec() >= retry_at:
				runtime.approach(id)
				retry_at = Time.get_ticks_msec() + 250
		if Time.get_ticks_msec() >= diagnostic_at:
			diagnostic_at += 2000
			var walker: CharacterBody3D = tribe.actors[handler]
			print("TAME_PATH ", walker.global_position, " velocity=", walker.velocity, " floor=", walker.is_on_floor(), " route=", tribe._routes.get(handler, PackedVector3Array()).slice(0, 2), " target=", actor.global_position)
		await tree.process_frame
	return _expect_step(false, "Handler did not reach moving animal: " + runtime.status + " / " + tribe.status + " / " + str(tribe.member_record(handler)) + " / animal=" + str(runtime.actor_for(id).global_position if runtime.actor_for(id) != null else Vector3.INF) + " / handler=" + str(tribe.actors[handler].global_position))

func _expect_step(condition: bool, message: String) -> bool:
	_expect(condition, message)
	return condition

func _finish() -> void:
	tree.paused = false
	for failure in failures: push_error(failure)
	await preload("res://core/runtime_shutdown.gd").finish(tree, 0 if failures.is_empty() else 1)
