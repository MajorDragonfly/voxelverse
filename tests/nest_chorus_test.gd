extends "res://tests/home_group_test.gd"
## Play through an invitation, three individual friendships, home performances
## and an independent process reading the same campaign. No display is needed.
const PATH = "user://nest_chorus_test.json"
const Songbook = preload("res://core/progression/nest_songbook.gd")
const Text = preload("res://core/localization/ui_text.gd")
var service: Node
var behavior: Node
var choir: RefCounted
var messages: Array[String] = []

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	service = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = PATH
	if "--next-song-restart" in OS.get_cmdline_user_args():
		await _resume_partial_book()
		_finish()
		return
	if "--homecoming-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Restart rejected the unmastered chorus")
		var loaded := preload("res://creatures/behavior/nest_chorus.gd").new()
		loaded.service = service
		_expect(loaded.needs_first_performance(), "Restart lost the first-performance objective")
		_finish()
		return
	if "--chorus-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Restart rejected the saved chorus")
		_expect(service.nest_songs.size() == 3, "Restart lost melodies")
		for record in service.nest_songs:
			_expect(record.mastered and not record.has("seconds"), "Restart lost a performance or kept a buff")
		_expect(state.current_phase == 0, "Singing forced a phase transition")
		_finish()
		return
	state.start_world_with_seed(15838)
	await process_frame
	_build_fixture()
	await _frames(26)
	_expect(home.establish_home().ok and home.actors.size() == 2, "Could not settle at the nest")
	player.set_process(true)
	player.set_physics_process(true)
	player.position = Vector3(0,100.05,-4)
	player.gameplay_message.connect(func(value: String): messages.append(value))
	behavior = player.get_node("BehaviorController")
	choir = behavior.chorus
	await _frames(4)
	_expect(not behavior.start_chorus() and not service.export_state().has("nest_songbook"), "Empty world invented a song")
	for i in 3:
		await _meet(i)
		if service.nest_songs.size() != i+1: break
	_expect(service.nest_songs.size() == 3, "Did not finish the three encounters")
	if service.nest_songs.size() == 3:
		_check_records()
		await _homecoming()
		await _perform()
		_expect(choir.hint().is_empty(), "Mastered songs kept the homecoming guidance active")
		await _restart()
	await _cleanup()
	_finish()

func _meet(index: int) -> void:
	root.get_node("LocaleManager")._apply("en" if index == 1 else "de")
	var animal: CharacterBody3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	var seed: int = [64,11,45][index]
	animal.configure(2771337 + seed,seed,Vector2i.ZERO,"forager")
	animal.position = player.position + Vector3.FORWARD*(12.0 if index == 0 else 2.8)
	scene.add_child(animal)
	var social := animal.get_node("SocialBehavior")
	if index > 0: animal.set_physics_process(false)
	player._gameplay_camera.look_at(animal.global_position + Vector3.UP*0.56)
	await _frames(3)
	behavior._call_left = 0.0
	if index == 0:
		behavior._invitation_left = 0.0
		_expect(behavior._can_invite(), "First call remained undiscoverable")
	var before := player.global_position.distance_to(animal.global_position)
	messages.clear()
	_expect(behavior.call_animal(), "Ordinary forager did not answer the call")
	_expect(messages.has(Text.text("AW_LISTEN")), "Call feedback in the wrong language")
	if index == 0:
		messages.clear()
		behavior.sing_to(behavior.find_target())
		_expect(not messages.is_empty() and messages.back().contains("3 m") and not behavior.echo_game.playing(), "Out-of-reach V did not explain how to sing")
		for tick in 60: await physics_frame
		var after := player.global_position.distance_to(animal.global_position)
		print("NEST_APPROACH ", before, " -> ",after, " ",animal.ai_state)
		_expect(before - after > 0.4 and before - after < 6.0 and social.entry().trust == 0.0, "Call teleported, gave trust or failed to move")
		animal._threat_timer = 0.2
		_expect(not social.controls_movement() and social.approach_heading() == Vector3.ZERO, "Threat ignored")
		animal._threat_timer = 0.0
		animal.set_physics_process(false)
		player.global_position = animal.global_position + Vector3.BACK*2.9
		player._gameplay_camera.look_at(animal.global_position + Vector3.UP*0.56)
		await _frames(2)
	social.set_process(false)
	for step in 3:
		_expect(behavior.find_target() == animal, "Could not target animal after approaching")
		messages.clear()
		behavior.sing_to(behavior.find_target())
		if _echo().is_empty(): break
		_expect(social.social_status().step == step+1, "Trust did not advance")
		var line := Text.text("CHORUS_FRIEND") if step == 2 else Text.format_text("ENCOUNTER_PROMPT_TRUST", {"amount": roundi(social.entry().trust)})
		_expect(not messages.is_empty() and messages.back().contains(line), "Wrong trust or friendship feedback: " + str(messages))
		social._process(3.0)
	_expect(social.entry().relation == "ally" and service.nest_songs.size() == index, "Wild challenge unlocked a duet")
	if index == 0:
		saves.save_path = "user://absent_nest_chorus_directory/no.json"
		behavior.sing_to(animal)
		_echo()
		saves.save_path = PATH
		_expect(service.nest_songs.is_empty(), "Failed save fabricated a song")
	messages.clear()
	behavior.sing_to(animal)
	var learned := _echo()
	var title := Text.text("CHORUS_" + Songbook.SONGS[index])
	_expect(messages.has(Text.format_text("CHORUS_LEARNED", {"song":title})), "Missing localized homecoming instruction")
	_expect(service.nest_songs.size() == index+1 and service.nest_songs.back().tune == learned, "Duet did not keep this friend's notes")
	behavior.sing_to(animal)
	_echo()
	_expect(service.nest_songs.size() == index+1 and service.nest_songs.back().tune == learned, "Repeated friend changed the book")
	animal.queue_free()
	await _frames(2)

func _echo() -> String:
	var game: RefCounted = behavior.echo_game
	_expect(game.playing(), "V did not start an in-range song")
	if not game.playing(): return ""
	var original: Array = game.notes.duplicate()
	for tick in original.size()+1: game.advance(player,0.9)
	var result := ""
	for note in original:
		result += str(note)
		behavior.friend_action(note == 1)
	return result

func _check_records() -> void:
	var data: Dictionary = service.export_state()
	var old := data.duplicate(true)
	old.erase("nest_songbook")
	_expect(service.validate_state(old).is_empty(), "Pre-chorus save was rejected")
	var book: Dictionary = data.nest_songbook
	book.version = 2
	_expect(service.has_unsupported_contract(data) and not service.validate_state(data).is_empty(), "Future songbook not protected")
	book.version = 1
	book.songs[0].tune = "120"
	_expect(not service.import_state(data) and service.nest_songs[0].tune != "120", "Malformed melody reached gameplay")
	book.songs[0] = book.songs[1].duplicate()
	_expect(not Songbook.valid(book), "Duplicate friend accepted")

func _homecoming() -> void:
	player.global_position = home.home_position() + Vector3(0,0,-24)
	choir.advance(20.1)
	var before: String = choir.hint()
	_expect(not before.is_empty(), "Homecoming guidance expired before the first performance")
	_expect(saves.save_now(), "Could not save an unmastered nest song")
	_check_restart("--homecoming-restart")

func _check_restart(mode: String) -> void:
	var args := OS.get_cmdline_user_args()
	var launch := PackedStringArray(["--headless"])
	if "--restart-pack" in args:
		launch.append_array(["--main-pack", args[args.find("--restart-pack") + 1]])
	else:
		launch.append_array(["--path", ProjectSettings.globalize_path("res://")])
	launch.append_array(["--script", get_script().resource_path, "--", mode])
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), launch, output, true)
	_expect(code == 0 and not str(output).contains("ERROR"), "Fresh process failed " + mode + " " + str(output).right(900))

func _listen() -> void:
	for tick in choir.tune.length()+1: choir.advance(1.05)
	_expect(not choir.listening and choir.heard >= 3, "Home group failed to play the duet back")

func _reply() -> void:
	for note in choir.tune: choir.reply(note == "1")

func _resume_partial_book() -> void:
	_expect(saves.load_now(), "Restart rejected a partially performed songbook")
	root.get_node("LocaleManager")._apply("en")
	await process_frame
	_build_fixture()
	await _frames(26)
	player.set_process(true)
	player.set_physics_process(true)
	behavior = player.get_node("BehaviorController")
	choir = behavior.chorus
	var prior: Array = service.nest_songs.duplicate(true)
	_expect(choir.active_song.is_empty() and choir.seconds == 0.0, "Restart restored a temporary effect")
	_expect(behavior.start_chorus(), "Restart could not start a chorus at the home nest")
	if choir.playing():
		_expect(choir.slot == 1 and not choir.prompt().mastered and choir.prompt().song == Text.text("CHORUS_CALL"),
			"Restart offered a mastered song instead of the next first performance: " + str(choir.prompt()))
		choir.next_song()
		choir.next_song()
		_expect(choir.slot == 0 and choir.prompt().mastered, "Manual selection could not return to a mastered song")
		choir.finish()
	_expect(service.nest_songs == prior, "Choosing a song changed the saved book")
	await _cleanup()

func _check_song_hints(title: String, pending: bool) -> void:
	behavior._refresh_hud()
	var card: Control = behavior._hud
	_expect(card.visible and title in card._view.effect, "Missing active song")
	_expect(card._view.guidance == (Text.text("CHORUS_START") if pending else ""),
		"Missing or redundant home performance prompt")
	var origin := player.position
	player.position.z -= 8.0
	behavior._refresh_hud()
	var distance := ceili(player.global_position.distance_to(home.home_position()))
	var hint := Text.format_text("CHORUS_DISTANCE", {"m":distance}) if pending else ""
	_expect(title in card._view.effect and card._view.guidance == hint, "Song hid the return distance")
	player.position = origin

func _check_far_call(reach: float) -> void:
	# Aim at the same animal before and after the bonus expires. A successful
	# trail call alone is not evidence that the animal heard anything.
	var origin := player.position
	var camera: Basis = player._gameplay_camera.basis
	behavior._process(6.1)
	player.position.z -= 8.0
	var animal: CharacterBody3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	animal.configure(2771420,83,Vector2i.ZERO,"forager")
	animal.position = player.position + Vector3.FORWARD * reach * 1.22
	scene.add_child(animal)
	animal.set_physics_process(false)
	var social := animal.get_node("SocialBehavior")
	social.set_process(false)
	var neighbor: CharacterBody3D = load("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	neighbor.configure(2771421,84,Vector2i.ZERO,"forager")
	neighbor.position = player.position + Vector3(1.7,0,-10)
	scene.add_child(neighbor)
	neighbor.set_physics_process(false)
	var other := neighbor.get_node("SocialBehavior")
	other.set_process(false)
	await _frames(2)
	player._gameplay_camera.look_at(animal.get_node("CollisionShape3D").global_position)
	var interaction_length: Vector3 = player.interaction_ray.target_position
	_expect(player._find_wildlife_target(behavior.call_distance(),105.0,true) == neighbor,
		"Fixture did not distinguish aim from proximity")
	_expect(player._get_camera_wildlife_target(behavior.call_distance()) == animal,
		"Camera focus ended before the distant animal")
	_expect(player.interaction_ray.target_position == interaction_length, "A long call changed food reach")
	behavior._refresh_hud()
	var card: Control = behavior._hud
	_expect(("%d m" % floori(behavior.call_distance())) in card._view.effect, "Missing actual call range")
	_expect(behavior.call_animal() and social.attention_actor == player and social.attention_remaining > 0.0
		and social.entry().trust == 0.0 and social.approach_heading().z > 0.9, "Far call did not attract the animal")
	_expect(other.attention_remaining == 0.0, "A nearer animal stole the aimed call")
	behavior._refresh_hud()
	_expect(card._view.effect == behavior._answer_hint(animal) and not card._view.effect.is_empty()
		and card._view.guidance.is_empty(), "Return prompt displaced the animal's answer")
	var signs: Control = behavior._signs
	var cover := _box(Vector3(2,2,0.2),player.global_position + Vector3(0,0.9,-6))
	await _frames(2)
	behavior._refresh_hud()
	_expect(behavior._answer_target() == null and signs._answer == null and not card._view.guidance.is_empty()
		and not signs._notes.any(func(note: Dictionary) -> bool: return note.get("reply",false)),
		"Answer marker or distance revealed an animal behind a wall")
	cover.queue_free()
	await _frames(2)
	behavior._process(1.0)
	_expect(signs.visible and signs._notes.is_empty() and signs._answer != null and signs._answer.get_ref() == animal,
		"Lost the responding animal after the note faded or sight returned")
	animal.hide()
	behavior._refresh_hud()
	_expect(not signs.visible and behavior._answer_target() == null, "A hidden animal kept its marker")
	animal.show()
	behavior._refresh_hud()
	_expect(signs.visible, "Answer did not return with visibility")
	social._process(8.0)
	behavior._process(8.0)
	_expect(not signs.visible and behavior._answer_target() == null, "Expired answer still tracked wildlife")
	neighbor.queue_free()
	await _frames(2)
	choir.advance(120.0)
	_expect(player._get_camera_wildlife_target(behavior.call_distance()) == null, "Focus exceeded the player's reach")
	behavior.call_animal()
	_expect(is_equal_approx(behavior.call_distance(),reach) and social.attention_remaining == 0.0
		and social.entry().trust == 0.0, "Expired far call still reached a distant animal")
	animal.queue_free()
	player.position = origin
	player._gameplay_camera.basis = camera
	await _frames(2)

func _perform() -> void:
	_expect(not behavior.start_chorus(), "Song worked away from home")
	player.position = Vector3(0,100.05,0)
	await _frames(5)
	_expect(behavior.start_chorus(), "No chorus with both residents home")
	if not choir.playing(): return
	behavior._refresh_hud()
	_expect(behavior._hud.visible and behavior._hud._view.chorus.tune.is_empty(), "Opening prompt hidden or notes leaked")
	choir.reply(false)
	_expect(choir.answered == 0, "Input before call was counted")
	paused = true
	behavior._process(2.0)
	paused = false
	_expect(choir.heard == 0 and choir.playing(), "Paused song advanced")
	choir.next_song()
	_expect(choir.slot == 0, "Last song failed to wrap")
	_listen()
	choir.reply(choir.tune[0] != "1")
	_expect(choir.listening and choir.answered == 0 and choir.prompt().mistake and choir.seconds == 0.0, "Incorrect answer was rewarded")
	_listen()
	saves.save_path = "user://absent_nest_chorus_directory/no.json"
	_reply()
	saves.save_path = PATH
	_expect(not service.nest_songs[0].mastered and choir.active_song.is_empty(), "Failed save awarded mastery")
	_expect(behavior.start_chorus(), "Missing timeout case")
	_listen()
	choir.advance(15.0)
	_expect(not choir.playing() and choir.active_song.is_empty(), "Timeout manufactured a reward")
	var voices := {}
	choir.note_played.connect(func(source: Node3D, high: bool):
		if source != player: voices[source.member_id] = high)
	var reach: float = behavior.call_distance()
	for i in 3:
		root.get_node("LocaleManager")._apply("en" if i == 1 else "de")
		_expect(behavior.start_chorus(), "Song could not be replayed")
		if not choir.playing(): return
		_expect(choir.slot == i, "Did not offer the next unperformed song")
		if choir.slot != i: return
		_listen()
		messages.clear()
		_reply()
		var title := Text.text("CHORUS_" + Songbook.SONGS[i])
		_expect(messages.has(Text.format_text("CHORUS_PLAYED", {"song":title})), "Missing localized performance feedback")
		_expect(service.nest_songs[i].mastered and choir.active_song == Songbook.SONGS[i] and choir.seconds == 120.0, "Wrong effect or duration")
		_check_song_hints(title, i < 2)
		if i == 0: _check_restart("--next-song-restart")
		behavior.stamina = behavior.MAX_STAMINA
		behavior.recovery_delay = 0.0
		behavior.trail._sprint = false
		behavior.sprint_factor(1.0, true)
		behavior.finish_sprint(1.0, 0.0)
		_expect(is_equal_approx(behavior.stamina, behavior.MAX_STAMINA) and is_zero_approx(behavior.recovery_delay) and not behavior.trail._sprint, "A blocked sprint spent stamina, delayed recovery or advanced the trial")
		behavior.sprint_factor(1.0, true)
		behavior.finish_sprint(1.0, 3.0)
		_expect(is_equal_approx(behavior.stamina,87.4 if i == 0 else 79.0), "Wind effect stacked or missing")
		_expect(behavior.trail._sprint and is_equal_approx(behavior.recovery_delay, behavior.RECOVERY_DELAY), "Moving sprint did not count or delay recovery")
		# The trail has not consumed the previous tick's flag.
		behavior.sprint_factor(1.0, true)
		behavior.finish_sprint(1.0, 0.0)
		_expect(not behavior.trail._sprint and is_equal_approx(behavior.stamina,87.4 if i == 0 else 79.0), "Blocked sprint kept the previous tick's trail credit")
		behavior.sprint_factor(0.1, true)
		behavior.finish_sprint(0.1, 0.3)
		_expect(behavior.trail._sprint, "A later moving sprint no longer counted")
		behavior.sprint_factor(0.1, false)
		behavior.finish_sprint(0.1, 0.0)
		_expect(not behavior.trail._sprint, "An ordinary tick kept the previous sprint credit")
		if i == 0:
			behavior.stamina = behavior.MAX_STAMINA
			_expect(behavior.sprint_factor(1.0, true) > 1.0 and behavior.spend_bite(), "Sprint reservation prevented a bite with enough stamina")
			behavior.finish_sprint(1.0, 0.0)
			_expect(is_equal_approx(behavior.stamina, behavior.MAX_STAMINA - behavior.BITE_COST), "Blocked sprint refunded the bite cost")
		_expect(is_equal_approx(behavior.call_distance(),reach*(1.5 if i == 1 else 1.0)), "Range effect stacked or missing")
		if i == 1: await _check_far_call(reach)
	_expect(behavior.brace() and is_equal_approx(behavior._guard_left,1.15*1.75), "Guard effect missing")
	_expect(voices.size() == 2 and true in voices.values() and false in voices.values(), "Only one voice reached the player")
	choir.advance(120.1)
	_expect(choir.active_song.is_empty(), "Expired effect stayed active")
	behavior.start_chorus()
	player.position.z -= 10.0
	choir.advance(0.1)
	_expect(not choir.playing(), "Kept singing after leaving home")

func _restart() -> void:
	player.position.z = 0.0
	var prior: Array = service.nest_songs.duplicate(true)
	_expect(behavior.start_chorus(), "Mastered song could not be replayed")
	_listen()
	_reply()
	_expect(not choir.active_song.is_empty() and prior == service.nest_songs, "Replay changed durable progress")
	_check_restart("--chorus-restart")
	_expect(saves.load_now() and service.nest_songs == prior and not choir.playing() and choir.active_song.is_empty(), "Reload changed a song or kept a buff")
	var old: Dictionary = service.export_state()
	old.erase("nest_songbook")
	_expect(service.import_state(old) and service.nest_songs.is_empty(), "Missing optional field did not clear the book")
	state.start_world_with_seed(2213)
	_expect(service.nest_songs.is_empty(), "New world inherited prior melodies")
