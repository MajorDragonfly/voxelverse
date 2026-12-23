extends RefCounted
## A completed wild song uses the same durable trust gates as a gesture.
## A duet gives temporary tailwind and passes its notes to the player.
signal duet_completed
signal friend_song(animal: Node3D, melody: Array)
signal note_played(source: Node3D, high: bool)

const Voice = preload("res://audio/runtime/creature_voice_profile.gd")
const Text = preload("res://core/localization/ui_text.gd")
const BEAT := 0.80
const REPLY_TIME := 8.0
const RANGE := 3.6
const MELODIES := [[0,0,1], [1,0,1], [0,1,1], [0,1,0], [1,1,0], [1,0,0]]

var challenge := false
var _challenge_step := 0
var _answer_seconds := REPLY_TIME
var partner: Node3D
var notes: Array = []
var heard := 0
var answered := 0
var timer := 0.0
var listening := false
var tailwind := 0.0
var rounds := 0
var family := ""
var pitch := 1.0
var _check := 0.0

func playing() -> bool:
	return not notes.is_empty()

func clear() -> void:
	finish()
	tailwind = 0.0
	rounds = 0

func finish() -> void:
	if is_instance_valid(partner) and partner.is_inside_tree():
		var social := partner.get_node_or_null("SocialBehavior")
		if social != null:
			social.attention_remaining = minf(0.55, social.attention_remaining)
	partner = null
	challenge = false
	_answer_seconds = REPLY_TIME
	notes = []
	heard = 0
	answered = 0
	timer = 0.0
	_check = 0.0
	listening = false

func _close(player: Node3D, animal: Node3D) -> bool:
	if not is_instance_valid(animal) or animal.is_queued_for_deletion() or not animal.is_inside_tree(): return false
	var social := animal.get_node_or_null("SocialBehavior")
	if social == null or not social.can_reach(player, RANGE) or animal._threat_timer > 0.0: return false
	if animal.get_expression_context().get("intent", "") in ["alert", "chase", "flee"]: return false
	if animal.get("wild_rank") == "beast": return false
	if challenge:
		return social.presentation_relation in ["wild", "neutral"] and social.response_remaining <= 0.0
	return social.presentation_relation == "ally"

func court(player: Node3D, animal: Node3D) -> bool:
	if playing(): return false
	challenge = true
	if not _close(player, animal):
		challenge = false
		return false
	var social := animal.get_node("SocialBehavior")
	var data: Dictionary = social.entry()
	if data.is_empty() or data.player_harmed or data.relation not in ["wild", "neutral"]:
		challenge = false
		return false
	_challenge_step = social.social_status(data).step
	var alpha: bool = animal.get("wild_rank") == "alpha"
	_start(player, animal, (4 if alpha else 2) + _challenge_step)
	_answer_seconds = (5.0 if alpha else REPLY_TIME) * player.get_behavior_multiplier("song_time")
	return true


func begin(player: Node3D, animal: Node3D) -> bool:
	if playing() or not _close(player, animal): return false
	var social := animal.get_node("SocialBehavior")
	if social.entry().get("relation") != "ally" or social.greet_cooldown > 0.0: return false
	_start(player, animal, mini(6, 3 + rounds))
	return true

func _start(player: Node3D, animal: Node3D, length: int) -> void:
	partner = animal
	var tune := posmod(int(animal.individual_seed) + rounds + (_challenge_step if challenge else 0), MELODIES.size())
	notes = MELODIES[tune].slice(0, mini(length, 3))
	for i in range(3, length):
		notes.append((int(animal.individual_seed) >> (i + tune)) & 1)
	var voice := Voice.from_creature(partner)
	family = voice.family
	pitch = clampf(voice.pitch, 0.9, 1.15)
	player.return_greeting(partner)
	_listen(0.45)
	_attend(player)

func _listen(delay: float) -> void:
	listening = true
	heard = 0
	answered = 0
	timer = delay

func _attend(player: Node3D) -> void:
	var social := partner.get_node("SocialBehavior")
	social.attention_actor = player
	social.attention_remaining = 0.8

func _sound(source: Node3D, high: bool) -> void:
	note_played.emit(source, high)
	var event := StringName("creature_" + family + "_friend")
	var tone := pitch * (1.36 if high else 0.82)
	source.get_node("/root/AudioManager").play_world(event, source.global_position, -1.0, tone, source.get_instance_id(), 2)

func advance(player: Node3D, seconds: float) -> void:
	if seconds <= 0.0: return
	tailwind = maxf(0.0, tailwind - seconds)
	if not playing(): return
	_check -= seconds
	if not is_instance_valid(partner) or partner.is_queued_for_deletion() or not partner.is_inside_tree():
		finish()
		return
	if _check <= 0.0:
		_check = 0.1
		if not _close(player, partner):
			finish()
			return
		_attend(player)
	timer -= seconds
	if timer > 0.0: return
	if not listening:
		finish()
		player.show_gameplay_message(Text.text("ECHO_END"), 2.0)
	elif heard == notes.size():
		listening = false
		timer = _answer_seconds
	else:
		var high: bool = notes[heard] == 1
		partner.react_expression("friend" if high else "greet")
		_sound(partner, high)
		heard += 1
		timer = BEAT * (0.78 if challenge and partner.get("wild_rank") == "alpha" else 1.0)

func reply(player: Node3D, high: bool) -> void:
	if not playing() or listening: return
	if not _close(player, partner):
		finish()
		return
	_sound(player, high)
	player.return_greeting(partner)
	if notes[answered] != int(high):
		player.show_gameplay_message(Text.text("ECHO_MISS"), 1.6)
		_listen(1.0)
		return
	answered += 1
	if answered < notes.size(): return
	if challenge:
		var social := partner.get_node("SocialBehavior")
		var status: Dictionary = social.social_status()
		finish()
		if status.step != _challenge_step: return
		var result: Dictionary = social.befriend(player, 0.1, status.playful, true)
		if not result.ok: player.show_gameplay_message(result.message)
		else: duet_completed.emit()
		return
	tailwind = 25.0 * player.get_behavior_multiplier("echo_duration")
	rounds += 1
	duet_completed.emit()
	partner.react_expression("friend")
	partner.audio_event.emit(&"friend")
	player.show_gameplay_message(Text.format_text("ECHO_WIN", {"time": roundi(tailwind)}), 2.4)
	friend_song.emit(partner, notes.duplicate())
	finish()

func prompt() -> Dictionary:
	if not playing(): return {}
	var index := heard - 1 if listening else answered - 1
	return {"listening": listening, "index": index,
		"high": index >= 0 and notes[index] == 1,
		"length": notes.size(), "seconds": ceili(timer)}
