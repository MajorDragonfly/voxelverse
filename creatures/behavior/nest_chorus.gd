extends RefCounted
## A tune belongs to the player. Its original singer stays in its own territory.
## At the home nest the two residents share the low and high voices.
const Book = preload("res://core/progression/nest_songbook.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Voice = preload("res://audio/runtime/creature_voice_profile.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const DURATION := 120.0
const REPLY := 10.0
const STEP := 0.72
signal note_played(source: Node3D, high: bool)
var player: Node3D
var service: Node
var slot := 0
var active_song := ""
var seconds := 0.0
var tune := ""
var listening := false
var heard := 0
var answered := 0
var timer := 0.0
var _home: Node
var _actors: Array[Node3D] = []
var _mistake := false

func setup(actor: Node3D) -> void:
	player = actor
	service = player.get_node("/root/ProgressionService")

func playing() -> bool:
	return not tune.is_empty()

func finish() -> void:
	tune = ""
	_actors.clear()
	_home = null
	heard = 0
	answered = 0
	timer = 0.0
	listening = false
	_mistake = false

func clear() -> void:
	finish()
	slot = 0
	seconds = 0.0
	active_song = ""

func _title(index: int) -> String:
	return Text.text("CHORUS_" + Book.SONGS[index])

func remember(friend: Node3D, melody: Array) -> void:
	var result: String = service.learn_nest_song(friend, melody)
	if result == "FAILED":
		player.show_gameplay_message(Text.text("CHORUS_FAILED"))
	elif not result.is_empty():
		slot = Book.SONGS.find(result)
		player.show_gameplay_message(Text.format_text("CHORUS_LEARNED", {"song":_title(slot)}), 4.0)

func friend_hint(animal: Node3D) -> String:
	if not animal.has_method("get_campaign_identity"): return ""
	var index := Book.index_of(service.nest_songs, animal.get_campaign_identity().get("object_id",""))
	if index >= 0:
		return Text.format_text("CHORUS_KNOWN", {"song":_title(index)})
	return Text.text("CHORUS_DUET") if service.nest_songs.size() < Book.SONGS.size() else ""

func _first_unplayed_slot() -> int:
	for index in service.nest_songs.size():
		if not service.nest_songs[index].mastered:
			return index
	return -1

func needs_first_performance() -> bool:
	return _first_unplayed_slot() >= 0


func _group() -> Node:
	var group: Node = player.get_tree().get_first_node_in_group(&"home_group_controller")
	if group == null or group.player != player or not group.is_active(): return null
	return group

func at_home() -> bool:
	var home := _group()
	return home != null and not home.group_state().is_empty() and player.global_position.distance_to(home.home_position()) <= Home.NEST_RADIUS

func _available() -> bool:
	if not is_instance_valid(_home) or _home.is_queued_for_deletion() or _home != _group(): return false
	if _actors.size() != 2 or slot >= service.nest_songs.size() or service.nest_songs[slot].tune != tune: return false
	for member in _actors:
		if not is_instance_valid(member) or not member.can_sing(): return false
		if _home.actors.get(member.member_id) != member or not _home.near_nest(member.member_id): return false
	return true

func begin() -> bool:
	if playing() or player.is_dead or player.inspection_mode_enabled: return false
	if service.nest_songs.is_empty():
		player.show_gameplay_message(Text.text("CHORUS_NEED_DUET"))
		return false
	if not at_home():
		player.show_gameplay_message(Text.text("CHORUS_GO_HOME"))
		return false
	_home = _group()
	slot = clampi(slot, 0, service.nest_songs.size()-1)
	# Keep a newly learned duet selected. After a performance or reload, prefer
	# an unfinished song over a replay. C still cycles through the whole book.
	if service.nest_songs[slot].mastered:
		var pending := _first_unplayed_slot()
		if pending >= 0: slot = pending
	tune = service.nest_songs[slot].tune
	for member: Dictionary in _home.group_state().members:
		var actor: Node3D = _home.actors.get(member.id)
		if is_instance_valid(actor): _actors.append(actor)
	if not _available():
		finish()
		player.show_gameplay_message(Text.text("CHORUS_GATHER"))
		return false
	_listen(0.55)
	return true

func _listen(delay: float) -> void:
	listening = true
	answered = 0
	heard = 0
	timer = delay

func next_song() -> void:
	if not playing() or not _available(): return
	slot = (slot+1) % service.nest_songs.size()
	tune = service.nest_songs[slot].tune
	_mistake = false
	_listen(0.45)

func _voice(singer: Node3D, high: bool) -> void:
	var voice := Voice.from_creature(singer)
	var event := StringName("creature_" + str(voice.family) + "_friend")
	var pitch := clampf(float(voice.pitch), 0.9, 1.15) * (1.36 if high else 0.82)
	player.get_node("/root/AudioManager").play_world(event, singer.global_position, -1.0, pitch, singer.get_instance_id(), 2)
	note_played.emit(singer, high)
	if singer == player:
		player.return_greeting(_actors[int(high)])
	else:
		singer.sing_note(high)

func advance(dt: float) -> void:
	if dt <= 0.0: return
	seconds = maxf(seconds - dt, 0.0)
	if seconds == 0.0: active_song = ""
	if not playing(): return
	if player.inspection_mode_enabled or player.is_dead or not _available():
		finish()
		player.show_gameplay_message(Text.text("CHORUS_BREAK"))
		return
	timer -= dt
	if timer > 0.0: return
	if not listening:
		finish()
		player.show_gameplay_message(Text.text("CHORUS_RETRY"))
	elif heard == tune.length():
		listening = false
		timer = REPLY * player.get_behavior_multiplier("song_time")
	elif heard < tune.length():
		var high := tune[heard] == "1"
		_voice(_actors[int(high)], high)
		heard += 1
		_mistake = false
		timer = STEP

func reply(high: bool) -> void:
	if not playing() or listening or not _available(): return
	_voice(player, high)
	if (tune[answered] == "1") != high:
		_mistake = true
		_listen(1.0)
		return
	answered += 1
	if answered < tune.length(): return
	if not service.master_nest_song(slot):
		finish()
		player.show_gameplay_message(Text.text("CHORUS_FAILED"))
		return
	active_song = Book.SONGS[slot]
	seconds = DURATION
	for member in _actors: member.sing_note(member == _actors[1])
	player.show_gameplay_message(Text.format_text("CHORUS_PLAYED", {"song":_title(slot)}), 3.2)
	finish()

func hint() -> String:
	if service.nest_songs.is_empty(): return ""
	var pending := needs_first_performance()
	var home := _group()
	if home == null: return ""
	if home.group_state().is_empty():
		return Text.text("CHORUS_FOUND") if pending else ""
	var distance := player.global_position.distance_to(home.home_position())
	if distance <= Home.NEST_RADIUS:
		return Text.text("CHORUS_START") if pending or seconds <= 0.0 else ""
	if pending:
		return Text.format_text("CHORUS_DISTANCE", {"m":ceili(distance)})
	return ""

func prompt() -> Dictionary:
	if not playing(): return {}
	var singer := ""
	if listening and heard > 0 and is_instance_valid(_home):
		var member := _actors[int(tune[heard-1])]
		if is_instance_valid(member): singer = _home.member_record(member.member_id).get("name","")
	return {"song":_title(slot), "slot":slot+1, "count":service.nest_songs.size(),
		"effect":Text.text("CHORUS_USE_" + Book.SONGS[slot]), "mastered":service.nest_songs[slot].mastered,
		"listening":listening, "heard":heard, "answered":answered, "singer":singer, "mistake":_mistake,
		"seconds":ceili(timer), "tune":tune.substr(0,heard), "length":tune.length()}
