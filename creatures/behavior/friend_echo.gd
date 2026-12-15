extends RefCounted
## A short, repeatable exchange with one actual ally. All state is local to
## the current outing, just like a bite windup. This never grants trust or XP.
signal note_played(source: Node3D, high: bool)

const Voice = preload("res://audio/runtime/creature_voice_profile.gd")
const Text = preload("res://core/localization/ui_text.gd")
const BEAT := 0.80
const REPLY_TIME := 8.0
const RANGE := 3.6
const MELODIES := [[0,0,1], [1,0,1], [0,1,1], [0,1,0], [1,1,0], [1,0,0]]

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
	return social.presentation_relation == "ally"

func begin(player: Node3D, animal: Node3D) -> bool:
	if playing() or not _close(player, animal): return false
	var social := animal.get_node("SocialBehavior")
	if social.entry().get("relation") != "ally" or social.greet_cooldown > 0.0: return false
	partner = animal
	notes = MELODIES[posmod(int(animal.individual_seed) + rounds, MELODIES.size())]
	var voice := Voice.from_creature(partner)
	family = voice.family
	pitch = clampf(voice.pitch, 0.9, 1.15)
	player.return_greeting(partner)
	_listen(0.45)
	_attend(player)
	return true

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
		timer = REPLY_TIME
	else:
		var high: bool = notes[heard] == 1
		partner.react_expression("friend" if high else "greet")
		_sound(partner, high)
		heard += 1
		timer = BEAT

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
	tailwind = 25.0 * player.get_behavior_multiplier("echo_duration")
	rounds += 1
	partner.react_expression("friend")
	partner.audio_event.emit(&"friend")
	player.show_gameplay_message(Text.format_text("ECHO_WIN", {"time": roundi(tailwind)}), 2.4)
	finish()

func prompt() -> Dictionary:
	if not playing(): return {}
	var index := heard - 1 if listening else answered - 1
	return {"listening": listening, "index": index,
		"high": index >= 0 and notes[index] == 1,
		"length": notes.size(), "seconds": ceili(timer)}
