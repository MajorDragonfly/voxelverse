extends "res://core/diagnostics/spherical_campaign_probe.gd"
## The public spherical campaign, real streamed water and normal player drink
## interaction drive Koru and Lumi. No substitute provider or planar fallback.

const Group = preload("res://world/home_group/home_group_state.gd")
const Shore = preload("res://creatures/ai/shore_water_search.gd")
const Space = preload("res://world/surface/gameplay_space.gd")

func _run() -> void:
	saves = tree.root.get_node("SaveGameService")
	state = tree.root.get_node("GameState")
	flow = tree.root.get_node("SessionFlow")
	saves.session_managed = true
	saves.autosave_enabled = false
	var path: String = saves.create_slot("Gemeinsame Wasserstelle", 15838, Cube.MODE)
	await _open(path)
	if not _expect_world(): await _finish(); return
	var scene: Node3D = tree.current_scene
	var player: CharacterBody3D = scene.player
	var surface: RefCounted = scene.terrain.surface
	var start: Dictionary = player.location()
	var lake: Dictionary = {}
	for distance in [64.0, 128.0, 256.0, 512.0, 1024.0]:
		for index in range(16):
			var angle := index * TAU / 16.0
			var place: Dictionary = scene.adapter.offset(start, scene.adapter.frame_at(start) * Vector3(cos(angle) * distance, 0, sin(angle) * distance))
			surface._feature(Cube.direction(place.face, place.u, place.v))
			for candidate: Dictionary in surface._lakes.values():
				if candidate.is_empty(): continue
				var center: Dictionary = Cube.from_cartesian(surface.body.id, [candidate.direction[0] * surface.body.radius, candidate.direction[1] * surface.body.radius, candidate.direction[2] * surface.body.radius], surface.body.radius)
				var environment: Dictionary = surface.sample_environment(center)
				if environment.water and environment.get("water_kind", "") == "lake": lake = candidate; break
			if not lake.is_empty(): break
		if not lake.is_empty(): break
	_expect(not lake.is_empty(), "No spherical freshwater basin was found.")
	if lake.is_empty(): await _finish(); return
	var address: Dictionary = Cube.from_cartesian(surface.body.id, [lake.direction[0] * surface.body.radius, lake.direction[1] * surface.body.radius, lake.direction[2] * surface.body.radius], surface.body.radius)
	var source: Dictionary = {}
	var water: Node = scene.get_node("Water")
	var address_frame: Basis = scene.adapter.frame_at(address)
	var bank_address: Dictionary = {}
	var water_address: Dictionary = {}
	for index in range(32):
		var angle := float(index) * TAU / 32.0
		var previous: Dictionary = {}
		var drinkable: Dictionary = {}
		for radius in range(0, 45):
			var sample_address: Dictionary = scene.adapter.offset(address, address_frame * Vector3(cos(angle), 0.0, sin(angle)) * float(radius))
			var sample: Dictionary = surface.sample_environment(sample_address)
			if sample.water and sample.get("water_kind", "") == "lake" and sample.water_level - sample.height >= 0.20:
				drinkable = {"address": sample_address, "sample": sample}
			if not previous.is_empty() and previous.sample.water and previous.sample.get("water_kind", "") == "lake" and not sample.water and not drinkable.is_empty():
				water_address = drinkable.address
				bank_address = sample_address
				water_address.height = drinkable.sample.water_level
				bank_address.height = sample.height + 1.1
				break
			previous = {"address": sample_address, "sample": sample}
		if not bank_address.is_empty(): break
	if not bank_address.is_empty():
		player.place(bank_address)
		await tree.physics_frame
		await tree.physics_frame
		await _until_local(func() -> bool: return Space.ground_ready(self, player.global_position) and player.is_on_floor(), 25000)
		var floor: Dictionary = Shore.dry_floor(player, water, player.global_position)
		var water_point: Vector3 = scene.adapter.to_local(water_address)
		var fresh: Dictionary = water.freshwater_at(water_point)
		if not floor.is_empty() and not fresh.is_empty():
			var candidate: Dictionary = {"bank": floor.position, "water": fresh.point, "kind": fresh.kind}
			if candidate.bank.distance_to(candidate.water) <= 4.0 and Shore.valid_source(player, water, candidate): source = candidate
		for start_index in range(0, Shore.SAMPLES, Shore.BATCH):
			if not source.is_empty(): break
			source = Shore.find_batch(player, water, player.global_position, start_index, {})
			if not source.is_empty(): break
			await tree.physics_frame
		if source.is_empty(): print("WATERING_BANK ", JSON.stringify({"on_floor": player.is_on_floor(), "floor": floor, "fresh": fresh, "bank": player.global_position, "water": water_point, "distance": player.global_position.distance_to(water_point)}))
	_expect(not source.is_empty(), "No safe, loaded freshwater shore was reachable at the spherical lake.")
	if source.is_empty(): print("WATERING_LAKE ", JSON.stringify(lake))
	if source.is_empty(): await _finish(); return
	var saved_source: Dictionary = {"bank": Space.encode(self, source.bank), "water": Space.encode(self, source.water), "kind": source.kind}
	var home: Node = scene.get_node("Nest/HomeGroup")
	var result: Dictionary = {}
	var bank_place: Dictionary = saved_source.bank.duplicate(true)
	var bank_frame: Basis = scene.adapter.frame_at(bank_place)
	for radius in [8.0, 12.0, 16.0, 20.0]:
		for index in range(16):
			var angle := float(index) * TAU / 16.0
			var home_place: Dictionary = scene.adapter.offset(bank_place, bank_frame * Vector3(cos(angle), 0.0, sin(angle)) * radius, 1.1)
			var home_environment: Dictionary = surface.sample_environment(home_place)
			if home_environment.water: continue
			player.place(home_place)
			await tree.physics_frame
			await tree.physics_frame
			await _until_local(func() -> bool: return Space.ground_ready(self, player.global_position) and player.is_on_floor(), 12000)
			result = home.establish_home()
			if result.get("ok", false): break
		if result.get("ok", false): break
	_expect(result.ok, "Spherical watering-hole group failed: " + str(result))
	if not result.get("ok", false): await _finish(); return
	await _until_local(func() -> bool: return home.actors.size() == 2, 12000)
	if home.actors.size() != 2: await _finish(); return
	_expect(home.issue_order("follow").ok, "Koru and Lumi could not start the outing.")
	bank_place.height += 1.1
	player.place(bank_place)
	await tree.physics_frame
	await tree.physics_frame
	await _until_local(func() -> bool: return Space.ground_ready(self, player.global_position) and player.is_on_floor(), 12000)
	source = {"bank": Space.resolve(self, saved_source.bank), "water": Space.resolve(self, saved_source.water), "kind": saved_source.kind}
	await _until_local(func() -> bool: return home.actors.values().all(func(actor: Node) -> bool: return actor.global_position.distance_to(player.global_position) < 10.0), 12000)
	for member: Dictionary in home.group_state().members: member.hydration = 45.0
	player.current_thirst = 20.0
	var before_thirst: float = player.current_thirst
	player._try_drink_water(source.water)
	await tree.process_frame
	_expect(player.current_thirst > before_thirst, "The actual spherical player interaction did not drink freshwater.")
	_expect(home.group_state().members.any(func(member: Dictionary) -> bool: return not member.get("water_trip", {}).is_empty()), "A real player drink did not invite thirsty followers to the shore.")
	var saw_seek := false
	var saw_drink := false
	var captured := false
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		for actor: Node in home.actors.values():
			saw_seek = saw_seek or actor.status_code == "seeking_water"
			saw_drink = saw_drink or actor.status_code == "drink"
			if actor.status_code == "drink" and not captured:
				captured = true
				await _capture_water_view(player, actor)
		if home.group_state().members.all(func(member: Dictionary) -> bool: return member.get("water_trip", {}).is_empty() and float(member.hydration) > 95.0): break
	_expect(saw_seek and saw_drink, "Companions did not visibly approach and drink at the shore.")
	_expect(home.group_state().members.all(func(member: Dictionary) -> bool: return member.get("water_trip", {}).is_empty() and float(member.hydration) > 95.0), "Companions did not finish their voluntary drinks.")
	for actor: CharacterBody3D in home.actors.values():
		_expect(not Shore.dry_floor(actor, home.water_provider(), actor.global_position).is_empty(), "A companion entered the water instead of remaining on the dry bank.")
	var identities: Array = home.actors.keys()
	_expect(saves.save_now() and saves.load_now(), "Water outing did not survive save and reload.")
	await _until_local(func() -> bool: return home.actors.size() == 2, 12000)
	_expect(home.actors.keys() == identities and home.group_state().members.all(func(member: Dictionary) -> bool: return float(member.hydration) > 95.0), "Reload lost companion identity or hydration.")
	await _fetch(home, player, identities)
	_expect(home.issue_order("home").ok, "The group could not return to the nest after drinking.")
	await _until_local(func() -> bool: return home.actors.values().all(func(actor: Node) -> bool: return actor.global_position.distance_to(home.home_position()) < 5.0), 45000)
	_expect(home.actors.values().all(func(actor: Node) -> bool: return actor.global_position.distance_to(home.home_position()) < 5.0), "Koru and Lumi did not return to the nest after the outing.")
	await _deliver(home, player, identities)
	if failures.is_empty(): print(JSON.stringify({"test": "home_group_water_world", "passed": true, "saw_seek": saw_seek, "saw_drink": saw_drink}))
	flow.return_to_title()
	await tree.scene_changed
	await _finish()

func _fetch(home: Node, player: CharacterBody3D, identities: Array) -> void:
	var group: Dictionary = home.group_state()
	_expect(group.has("spring") and Group.reserved(group) == 0, "Drinking did not learn the shore or manufactured cargo.")
	if not group.has("spring"): return
	_expect(home.issue_order("wait", identities[1]).ok, "Could not wait at the shore.")
	player.current_thirst = player.maximum_thirst
	for member: Dictionary in home.group_state().members: member.hydration = 82.0
	var old_path: String = saves.save_path
	saves.save_path = "user://absent-leaf-directory/save.json"
	_expect(home.fetch_water().code == "home.save_failed" and Group.reserved(home.group_state()) == 0, "Failed write granted water or a request.")
	saves.save_path = old_path
	var packed: Dictionary = home.fetch_water()
	group = home.group_state()
	print("WATER_FILL ", packed.code, " bank=", player.global_position, " nest=", home.home_position(), " carried=", Group.carried(group), " booked=", Group.reserved(group))
	_expect(packed.ok and Group.carried(group) == 1 and Group.reserved(group) == 2 and not group.members[1].has("water_trip"), "Waiting companion fetched remotely or a full player could not fill a leaf.")
	_expect(home.issue_order("wait").ok and Group.reserved(home.group_state()) == 1, "Cancelling gave cargo or removed the player's portion.")
	_expect(home.issue_order("follow").ok, "Could not resume gathering.")
	_key(KEY_G, true)
	group = home.group_state()
	_expect(Group.carried(group) == 1 and Group.reserved(group) == 3 and not home.fetch_water().ok, "Shift + G did not reserve exactly one leaf per actor.")
	if Group.reserved(group) != 3: return
	_expect(saves.save_now() and saves.load_now(), "Could not reload while filling leaves.")
	await _until_local(func() -> bool: return home.actors.size() == 2, 12000)
	_expect(home.actors.keys() == identities and Group.reserved(home.group_state()) == 3, "Reload lost carriers or duplicated reservations.")
	var filled := false
	var deadline := Time.get_ticks_msec() + 26000
	while Time.get_ticks_msec() < deadline:
		await tree.process_frame
		filled = filled or home.actors.values().any(func(a: Node) -> bool: return a.status_code == "fill")
		if Group.carried(home.group_state()) == 3: break
	group = home.group_state()
	print("WATER_LEAVES ", filled, " carried=", Group.carried(group), " booked=", Group.reserved(group), " stored=", group.get("water_store",0))
	_expect(filled and Group.carried(group) == 3 and group.get("water_store",0) == 0, "A loaded follower did not fill a real leaf at the shore.")
	_expect(group.members.all(func(m: Dictionary) -> bool: return m.hydration <= 82.0), "Satisfied followers drank while gathering.")
	_expect(saves.save_now() and saves.load_now(), "Could not reload on the return journey.")
	await _until_local(func() -> bool: return home.actors.size() == 2, 12000)
	_expect(Group.carried(home.group_state()) == 3, "Return journey did not keep all three leaves.")

func _deliver(home: Node, player: CharacterBody3D, identities: Array) -> void:
	await _until_local(func() -> bool: return home.group_state().get("water_store", 0) >= 2, 5500)
	_expect(int(home.group_state().get("water_store", 0)) == 2 and Group.carried(home.group_state()) == 1, "Arrival credited the remote player's leaf or lost companion water.")
	var nest: Dictionary = home.group_state().anchor.duplicate(true)
	nest.height += 1.0
	player.place(nest)
	await _until_local(func() -> bool: return home.group_state().get("water_store",0) == 3, 8000)
	print("WATER_ARRIVAL ", home.group_state().get("water_store",0), " cargo=", Group.carried(home.group_state()))
	_expect(home.group_state().get("water_store",0) == 3 and Group.carried(home.group_state()) == 0 and home._leaves.size() == 3, "Arrival did not deposit the last real portion.")
	_expect(not home.fetch_water().ok and not home.offer_water().ok, "Full nest or satisfied members accepted extra water.")
	var thirsty: Dictionary = home.member_record(identities[0])
	thirsty.hydration = 35.0
	await _until_local(func() -> bool: return home.actors[identities[0]].can_accept_offer(), 4000)
	tree.root.size = Vector2i(1280,720)
	home.panel._layout()
	_expect(home.panel.open_panel(), "Could not open water controls.")
	if home.panel.is_open:
		await tree.process_frame
		var share: Button = home.panel._share
		_expect(share.is_visible_in_tree() and not share.disabled, "Share action not visible at the nest.")
		var scroll: ScrollContainer = home.panel._surface.get_node("Centre/Panel/Stack/Scroll")
		for i in 4: await tree.process_frame
		share.grab_focus()
		scroll.ensure_control_visible(share)
		for i in 3: await tree.process_frame
		var click := InputEventMouseButton.new()
		click.position = share.get_global_transform_with_canvas() * (share.size * 0.5)
		print("WATER_ACTION ", click.position, " viewport=",tree.root.get_visible_rect()," focus=", share.has_focus(), " scroll=",scroll.scroll_vertical)
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		tree.root.push_input(click, true)
		click = click.duplicate()
		click.pressed = false
		tree.root.push_input(click, true)
		for i in 5: await tree.process_frame
		print("WATER_GIVE ",home.panel.is_open," stock=",home.group_state().get("water_store",0)," thirst=",home.member_record(identities[0]).hydration)
		if home.panel.is_open: await home.panel.close_panel()
	_expect(home.member_record(identities[0]).hydration > 63.0 and home.member_record(identities[0]).hydration <= 65.0 and home.group_state().get("water_store",0) == 2, "A real water handoff did not consume one portion for the thirsty member.")
	_expect(not home.offer_water().ok and home.group_state().get("water_store",0) == 2, "Sharing duplicated the drink.")
	_expect(saves.save_now() and saves.load_now(), "Nest reserve could not be saved.")
	await _until_local(func() -> bool: return home.actors.size() == 2, 12000)
	_expect(home.group_state().get("water_store",0) == 2 and Group.carried(home.group_state()) == 0, "Reload duplicated or erased the reserve.")
	print("WATER_NEST ", home.group_state().get("water_store",0), " after sharing")

func _key(code: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.shift_pressed = shift
	tree.root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	tree.root.push_input(event, true)

func _until_local(predicate: Callable, milliseconds: int) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < milliseconds: await tree.process_frame

func _capture_water_view(player: Node3D, actor: Node3D) -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or "--capture" not in args: return
	var directory: String = args[args.find("--capture") + 1]
	DirAccess.make_dir_recursive_absolute(directory)
	player.camera.look_at(actor.global_position + actor.up_direction * 0.55, player.up_direction)
	for locale in ["de", "en"]:
		TranslationServer.set_locale(locale)
		for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
			DisplayServer.window_set_size(size)
			tree.root.size = size
			tree.root.content_scale_size = size
			await tree.process_frame
			await RenderingServer.frame_post_draw
			_expect(get_viewport().get_texture().get_image().save_png(directory.path_join("watering-hole-%s-%dx%d.png" % [locale, size.x, size.y])) == OK, "Watering-hole capture failed.")
