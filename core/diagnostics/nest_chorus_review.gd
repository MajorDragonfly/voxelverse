extends RefCounted
## A controlled encounter in the real campaign. Only the visitor and test inputs
## are staged. Trust, the songbook, the resident voices and the effect use the
## same gameplay code as free exploration.
const Cube = preload("res://world/space/cube_sphere.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const FRAMES := 70
var tree: SceneTree
var controls: Node
var player: CharacterBody3D
var target: CharacterBody3D
var directory := ""
var review: Node

func run(probe: Node, home: Node, capture: bool) -> void:
	review = probe
	tree = probe.get_tree()
	player = home.player
	controls = player.get_node("BehaviorController")
	var service: Node = tree.root.get_node("ProgressionService")
	var display := tree.root.get_node("DisplaySettings")
	var locale := tree.root.get_node("LocaleManager")
	var previous := [tree.root.size, display.ui_scale, locale.locale, player.global_basis,
		player.camera_pivot.rotation, Input.mouse_mode, controls.is_processing()]
	if capture:
		var args := OS.get_cmdline_user_args()
		directory = args[args.find("--capture")+1].path_join("chorus")
		DirAccess.make_dir_recursive_absolute(directory)
		locale._apply("de")
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	controls.set_process(false)
	if capture: await _trust_views()
	var ok := await _duet()
	if is_instance_valid(target): target.queue_free()
	await tree.process_frame
	review._expect(ok and service.nest_songs.size() == 1, "Radial friendship did not yield a melody")
	if ok and service.nest_songs.size() == 1 and home.actors.size() == 2:
		# The learned toast is intentionally transient. Clear it before switching
		# locales so the persistent objective is the only captured instruction.
		player._update_message(5.0)
		await _homecoming(home, capture)
		var people: Array = home.actors.values()
		var middle: Vector3 = (people[0].global_position + people[1].global_position) * 0.5
		player.global_basis = Cube.frame(player.up_direction, middle-player.global_position)
		player.camera_pivot.rotation = Vector3(-0.21,0,0)
		await tree.physics_frame
		await tree.physics_frame
		_framing(home)
		if capture: await _views(home, false)
		controls._signs.reset()
		if capture:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_key(KEY_V, false, true)
		else:
			controls.start_chorus()
		var choir: RefCounted = controls.chorus
		review._expect(choir.playing(), "Cannot start home chorus with two residents")
		if choir.playing():
			await _song(home)
			review._expect(service.nest_songs[0].mastered and choir.active_song == "WIND", "Home voices did not give wind song")
			if capture:
				await _wind_sprint(home)
				await _album(home)
			print("NEST_REVIEW ", JSON.stringify({"render":capture, "tune":service.nest_songs[0].tune, "song":choir.active_song, "phase":review.state.current_phase}))
	controls.set_process(previous[6])
	player.global_basis = previous[3]
	player.camera_pivot.rotation = previous[4]
	if capture:
		await _window(previous[0],previous[1],previous[2])
		Input.mouse_mode = previous[5]


func _wind_sprint(home: Node) -> void:
	# Use the actual player physics and Input singleton. This only runs with a
	# display: the headless driver cannot put the mouse in captured mode.
	const TICKS := 18
	const FORWARD := &"move_forward"
	var old_pose := player.global_transform
	var old_camera: Vector3 = player.camera_pivot.rotation
	var old_velocity := player.velocity
	var old_stamina: float = controls.stamina
	var old_delay: float = controls.recovery_delay
	var old_winded: bool = controls._winded
	var old_sprint: bool = controls.trail._sprint
	var start := old_pose.origin
	var outward: Vector3 = start - home.home_position()
	player.global_basis = Cube.frame(player.up_direction, outward)
	player.camera_pivot.rotation = Vector3.ZERO
	var facing := player.global_basis
	var forward := -facing.z

	var wall := StaticBody3D.new()
	wall.collision_layer = player.collision_mask & -player.collision_mask
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 3.0, 0.25)
	var collision := CollisionShape3D.new()
	collision.shape = box
	wall.add_child(collision)
	tree.current_scene.add_child(wall)
	wall.global_transform = Transform3D(facing, start + forward * 1.25 + player.up_direction * 1.0)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Input.action_press(FORWARD)
	var touched := false
	for tick in 45:
		await tree.physics_frame
		for i in player.get_slide_collision_count():
			if player.get_slide_collision(i).get_collider() == wall:
				touched = true
				break
		if touched: break
	for tick in 4: await tree.physics_frame
	controls.stamina = controls.MAX_STAMINA
	controls.recovery_delay = 0.0
	var blocked_start := player.global_position
	_wind_shift(true)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_key_pressed(KEY_SHIFT)
	for tick in TICKS: await tree.physics_frame
	var blocked_travel := (player.global_position - blocked_start).slide(player.up_direction).length()
	var blocked_cost: float = controls.MAX_STAMINA - controls.stamina
	Input.action_release(FORWARD)
	_wind_shift(false)
	wall.queue_free()
	await tree.process_frame

	player.global_transform = Transform3D(facing, start)
	player.velocity = Vector3.ZERO
	await tree.physics_frame
	controls.stamina = controls.MAX_STAMINA
	controls.recovery_delay = 0.0
	var clear_start := player.global_position
	_wind_shift(true)
	Input.action_press(FORWARD)
	for tick in TICKS: await tree.physics_frame
	var clear_travel := (player.global_position - clear_start).slide(player.up_direction).length()
	var clear_cost: float = controls.MAX_STAMINA - controls.stamina
	Input.action_release(FORWARD)
	_wind_shift(false)
	player.global_transform = old_pose
	player.camera_pivot.rotation = old_camera
	player.velocity = old_velocity
	controls.stamina = old_stamina
	controls.recovery_delay = old_delay
	controls._winded = old_winded
	controls.trail._sprint = old_sprint

	var cost_per_tick: float = 21.0 * 0.6 * (1.0 - controls._path_bonus(3)) \
		* (2.0 - player.get_behavior_multiplier("sprint_saving")) / Engine.physics_ticks_per_second
	var clear_ticks := clear_cost / maxf(cost_per_tick, 0.001)
	print("NEST_WIND_SPRINT ", JSON.stringify({"captured": captured, "contact": touched,
		"blocked_m": blocked_travel, "blocked_cost": blocked_cost, "clear_m": clear_travel,
		"clear_cost": clear_cost, "wind_ticks": clear_ticks}))
	review._expect(captured and touched and blocked_travel < 0.05 and absf(blocked_cost) < 0.01,
		"Wind sprint charged without travel at a physical obstacle")
	review._expect(clear_travel > 0.5 and absf(clear_ticks - TICKS) <= 1.1,
		"Clear route did not use the Wind stamina rate")


func _wind_shift(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.physical_keycode = KEY_SHIFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _homecoming(home: Node, capture: bool) -> void:
	var origin: Vector3 = player.global_position
	# Stay just outside the nest radius on the open side of the authored
	# clearing. The opposite edge is occupied by a streamed tree whose close
	# geometry can cover the right side of the GL frame.
	player.global_position = Space.offset(player, origin, Vector3(0,0,-7.5))
	Space.orient(player)
	player.global_basis = Cube.frame(player.up_direction, home.home_position()-player.global_position)
	player.camera_pivot.rotation = Vector3(-0.21,0,0)
	await tree.physics_frame
	await tree.process_frame
	controls._refresh_hud()
	var prompt: Control = controls._hud
	review._expect(not prompt._view.effect.is_empty(), "Unmastered song did not keep its homecoming objective")
	if capture:
		for size in [Vector2i(1920,1080),Vector2i(1280,720)]:
			for language: String in ["en","de"]:
				await _window(size,1.5 if size.x == 1920 else 1.0,language)
				controls._refresh_hud()
				home.panel._layout()
				# Locale text and the scaled top docks can each schedule one
				# deferred minimum-size layout. Capture the settled play view.
				await tree.process_frame
				await tree.process_frame
				var rect := Layout.physical_rect(prompt)
				var screen := Rect2(Vector2.ZERO, Vector2(size))
				review._expect(prompt.visible and screen.grow(1.0).encloses(rect), "Homecoming objective missing or outside viewport")
				await _photo("homecoming-%s-%d" % [language,size.x],size)
	player.global_position = origin
	Space.orient(player)
	await tree.physics_frame
	await tree.process_frame

func _trust_views() -> void:
	# Use an independent animal per setting so the language is already active
	# when the real key generates the message. Do not earn an extra song.
	var start_basis := player.global_basis
	var start_rotation: Vector3 = player.camera_pivot.rotation
	var call_left: float = controls._call_left
	for size in [Vector2i(1280,720), Vector2i(1920,1080)]:
		for language: String in ["de", "en"]:
			await _window(size, 1.5 if size.x == 1920 else 1.0, language)
			var sample := (0 if size.x == 1280 else 2) + (0 if language == "de" else 1)
			var animal: CharacterBody3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
			animal.configure(2771500 + sample, 67 + sample * 15, Vector2i.ZERO, "forager")
			animal.position = Space.offset(player, player.global_position, Vector3(0,0,-2.5))
			tree.current_scene.add_child(animal)
			Space.orient(animal)
			animal.set_physics_process(false)
			var social := animal.get_node("SocialBehavior")
			social.set_process(false)
			player.global_basis = Cube.frame(player.up_direction, animal.global_position - player.global_position)
			player.camera_pivot.rotation = Vector3(-0.21,0,0)
			await tree.physics_frame
			await tree.process_frame
			review._expect(float(social.entry().get("health_ratio", 0.0)) == 1.0, "Trust review requires a healthy visitor")
			var aimed: bool = controls.find_target() == animal
			review._expect(aimed, "Trust review could not target the staged animal")
			if aimed:
				controls._call_left = 0.0
				_key(KEY_C)
				review._expect(social.attention_actor == player and social.entry().trust == 0.0,
					"Call did not reach the animal or changed trust")
				await _trust_photo("call", language, size, Text.text("AW_LISTEN"))
				_key(KEY_F)
				review._expect(social.entry().trust == 35.0, "Watch action did not build 35 percent trust")
				await _trust_photo("trust-35", language, size, Text.format_text("ENCOUNTER_PROMPT_TRUST", {"amount": 35}))
				_key(KEY_F)
				review._expect(social.entry().trust == 35.0, "Repeated input skipped the response")
				await _trust_photo("trust-wait", language, size, Text.text("ENCOUNTER_TRUST_WAIT"))
				social._process(social.response_remaining + 0.01)
				_key(KEY_F, true)
				review._expect(social.entry().trust == 35.0 and social.response_remaining > 0.0, "Rushed play did not cause a refusal")
				await _trust_photo("trust-refused", language, size, Text.text("ENCOUNTER_TRUST_REFUSED"))
				social._process(social.response_remaining + 0.01)
				# The paused fixture does not tick wildlife physics during captures.
				animal._threat_timer = 0.0
				animal._threat = null
				_key(KEY_F)
				review._expect(social.entry().trust == 70.0, "Calm retry did not build 70 percent trust")
				await _trust_photo("trust-70", language, size, Text.format_text("ENCOUNTER_PROMPT_TRUST", {"amount": 70}))
			animal.queue_free()
			await tree.process_frame
	controls._call_left = call_left
	controls._called = null
	controls._answer_left = 0.0
	controls._signs.reset()
	player.global_basis = start_basis
	player.camera_pivot.rotation = start_rotation


func _trust_photo(view: String, language: String, size: Vector2i, expected: String) -> void:
	controls._refresh_hud()
	# HUDPresentation owns the toast geometry and responds to the card's
	# pending minimum-size and visibility changes. Measure the rendered frame
	# that we actually save, rather than a pre-layout Control rectangle.
	await _photo("%s-%s-%d" % [view, language, size.x], size)
	var toast: Label = player._message_label
	var card: Control = controls._hud
	var area := Layout.physical_rect(toast)
	var card_area := Layout.physical_rect(card)
	var screen := Rect2(Vector2.ZERO, Vector2(size)).grow(1.0)
	if view.begins_with("trust-"):
		var amount := 70 if view == "trust-70" else 35
		review._expect(card._view.get("trust") == amount
			and str(card._view.get("action", "")).begins_with(Text.text("ENCOUNTER_PROMPT_WAIT")),
			"Incorrect trust value or wait state: " + view + " " + language)
	review._expect(toast.is_visible_in_tree() and card.is_visible_in_tree()
		and not expected.is_empty() and expected in toast.text,
		"Missing encounter feedback: " + view + " " + language + " " + toast.text)
	review._expect(screen.encloses(area) and screen.encloses(card_area)
		and not area.intersects(card_area),
		"Encounter feedback is clipped or covers the encounter actions: %s %s %s toast=%s card=%s"
		% [view, language, size, area, card_area])


func _duet() -> bool:
	target = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	target.configure(2771403,66,Vector2i.ZERO,"forager")
	target.position = Space.offset(player,player.global_position,Vector3(0,0,-2.5))
	tree.current_scene.add_child(target)
	Space.orient(target)
	target.set_physics_process(false)
	var social := target.get_node("SocialBehavior")
	social.set_process(false)
	await tree.physics_frame
	await tree.process_frame
	var game: RefCounted = controls.echo_game
	if not social.hear_call(player,controls.call_distance(),4.0): return false
	for i in 4:
		controls.sing_to(target)
		if not game.playing(): return false
		var notes: Array = game.notes.duplicate()
		for tick in notes.size()+1: game.advance(player,0.92)
		for note in notes: controls.friend_action(note == 1)
		social._process(3.0)
	return social.entry().relation == "ally"

func _key(code: Key, high := false, control := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.ctrl_pressed = control
	event.shift_pressed = high
	controls._unhandled_input(event)

func _song(home: Node) -> void:
	# The controller uses 100 ms of game time per image on either renderer.
	# Rendering speed never decides which notes are shown or which keys win.
	var choir: RefCounted = controls.chorus
	var tune: String = choir.tune
	for frame in FRAMES:
		controls._process(0.1)
		if frame == 33 and not directory.is_empty(): await _views(home, true)
		if frame in [38,46,54]:
			var high := tune[(frame-38) >> 3] == "1"
			if directory.is_empty(): controls.friend_action(high)
			else: _key(KEY_F,high)
		controls._refresh_hud()
		if directory.is_empty(): continue
		await tree.process_frame
		await RenderingServer.frame_post_draw
		var image := tree.root.get_texture().get_image()
		review._expect(image.save_jpg(directory.path_join("frame-%03d.jpg" % frame),0.94) == OK, "Chorus clip write failed")

func _window(size: Vector2i, scale: float, language: String) -> void:
	tree.root.size = size
	tree.root.get_node("DisplaySettings").ui_scale = scale
	tree.root.get_node("LocaleManager")._apply(language)
	for i in 3: await tree.process_frame

func _framing(home: Node) -> void:
	var lens: Camera3D = player.camera
	var visible := Rect2(0.25,0.19,0.50,0.49)
	var centers := []
	for actor: CharacterBody3D in home.actors.values():
		var world := actor.global_position + actor.up_direction*0.85
		var point := lens.unproject_position(world) / tree.root.get_visible_rect().size
		centers.append(point)
		review._expect(not lens.is_position_behind(world) and visible.has_point(point),
			"Resident outside the space between tutorial, notation and map " + str(point))
	print("NEST_FRAMING ", centers, " distance=",lens.position.z)


func _views(home: Node, singing: bool) -> void:
	for size in [Vector2i(1920,1080),Vector2i(1280,720)]:
		for language: String in ["en","de"]:
			await _window(size,1.5 if size.x == 1920 else 1.0,language)
			controls._refresh_hud()
			home.panel._layout()
			_framing(home)
			var prompt: Control = controls._hud
			var rect := Layout.physical_rect(prompt)
			var screen := Rect2(Vector2.ZERO, Vector2(size))
			review._expect(prompt.visible and screen.grow(1.0).encloses(rect), "Radial prompt missing or outside viewport")
			await _photo(("reply" if singing else "nest") + "-%s-%d" % [language,size.x],size)

func _album(home: Node) -> void:
	if not home.panel.open_panel():
		review._expect(false,"Cannot inspect earned songs at home")
		return
	for size in [Vector2i(1920,1080),Vector2i(1280,720)]:
		for language: String in ["en","de"]:
			await _window(size,1.5 if size.x == 1920 else 1.0,language)
			home.panel._layout()
			home.panel._surface.get_node("Centre/Panel/Stack/Scroll").scroll_vertical = 0
			await tree.process_frame
			review._expect(home.panel._close.has_focus() and "1/3" in home.panel._songs.text, "Home lost keyboard focus or did not show mastery")
			await _photo("album-%s-%d" % [language,size.x],size)
	await home.panel.close_panel()

func _photo(label: String, size: Vector2i) -> void:
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var image := tree.root.get_texture().get_image()
	review._expect(image.get_size() == size and image.save_png(directory.path_join(label+".png")) == OK, "Wrong image dimensions " + label + " " + str(image.get_size()))
