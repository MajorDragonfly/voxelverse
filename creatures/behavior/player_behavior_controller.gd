extends Node

const MAX_STAMINA: float = 100.0
const BITE_COST: float = 12.0
const COUNTER_SECONDS := 3.0
const CHAIN_SECONDS := 2.0
const RECOVERY_PER_SECOND: float = 15.0
const RECOVERY_DELAY: float = 0.8

const Text = preload("res://core/localization/ui_text.gd")
const FriendCallSigns = preload("res://ui/friend_call_signs.gd")
var chorus := preload("res://creatures/behavior/nest_chorus.gd").new()
var _called: WeakRef
var _answer_left := 0.0
var _invitation_left := 0.0
var _invitation := false
var echo_game := preload("res://creatures/behavior/friend_echo.gd").new()
var outing := preload("res://creatures/behavior/friend_walk.gd").new()
var expedition := preload("res://creatures/behavior/herd_expedition.gd").new()
var trail: Node
var _call_left := 0.0
var _guard_left := 0.0
var _guard_cooldown := 0.0
var _heavy_left := 0.0
var _winded := false
var _sprint_charge := 0.0
var _attacker := 0
var _counter_left := 0.0
var _previous_bite := 0
var _chain_left := 0.0
var player: Node3D
var stamina: float = MAX_STAMINA
var recovery_delay: float = 0.0
var _signs: FriendCallSigns
var _target: Node
var _hud: Control
var _hud_timer: float = 0.0


func _ready() -> void:
	name = "BehaviorController"
	# Clear held interactions when any menu owns the pause. Recovery still uses
	# _active(), so no gameplay time advances while the tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = get_parent()
	trail = preload("res://creatures/behavior/wild_path_controller.gd").new()
	add_child(trail)
	if player is CharacterBody3D: expedition.setup(self)
	player.respawned.connect(reset_stamina)
	player.died.connect(clear_outing)
	get_node("/root/SaveGameService").game_loaded.connect(func(_path: String) -> void: clear_outing())
	_hud = preload("res://ui/encounter_prompt.gd").new()
	_signs = FriendCallSigns.new()
	player.get_node("HUD").add_child(_signs)
	echo_game.note_played.connect(_signs.call_at)
	chorus.setup(player)
	chorus.note_played.connect(_signs.call_at)
	echo_game.friend_song.connect(chorus.remember)
	outing.tag_won.connect(func() -> void: stamina = MAX_STAMINA)
	player.get_node("HUD").add_child(_hud)
	_refresh_hud()


func _exit_tree() -> void:
	expedition.reset(true)
	outing.finish()

func _physics_process(delta: float) -> void:
	if not _active() or not is_instance_valid(expedition.tracks): return
	expedition.tick(get_node("/root/GameState").simulation_delta(delta))


func _active() -> bool:
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and flow.loading: return false
	return not get_tree().paused and is_instance_valid(player) and not player.is_dead and player.is_physics_processing() and player.is_processing() and get_node("/root/GameState").current_phase == 0


func _unhandled_input(event: InputEvent) -> void:
	if not _active() or not event is InputEventKey or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if player.inspection_mode_enabled or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if not event.alt_pressed and not event.meta_pressed and event.pressed and not event.echo:
		if chorus.playing() and key in [KEY_F, KEY_C, KEY_V, KEY_H, KEY_X, KEY_B]:
			match key:
				KEY_F: friend_action(event.shift_pressed)
				KEY_C: chorus.next_song()
				KEY_V: chorus.finish()
			_hud_timer = 0.0
			get_viewport().set_input_as_handled()
			return
		if key == KEY_V and event.ctrl_pressed and not event.shift_pressed and not echo_game.playing():
			start_chorus()
			get_viewport().set_input_as_handled()
			return
		if key == KEY_H and event.ctrl_pressed and not event.shift_pressed and outing.active():
			search_action()
			get_viewport().set_input_as_handled()
			return
	if key==KEY_C and event.pressed and not event.echo and event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed and expedition.joined and not echo_game.playing():
		expedition.guide.request(expedition)
		get_viewport().set_input_as_handled()
		return
	var field_key: bool = expedition.enabled and event.shift_pressed and key in [KEY_B,KEY_V]
	if key in [KEY_C, KEY_B, KEY_V, KEY_X] and event.pressed and not event.echo and (not event.ctrl_pressed or field_key) and not event.alt_pressed and not event.meta_pressed:
		if not echo_game.playing():
			if event.shift_pressed and key == KEY_V and is_instance_valid(expedition.tracks):
				expedition.toggle()
				_hud_timer = 0.0
				get_viewport().set_input_as_handled()
				return
			if event.shift_pressed and key == KEY_B and expedition.enabled:
				expedition.request()
				get_viewport().set_input_as_handled()
				return
			match key:
				KEY_C: call_animal(event.shift_pressed)
				KEY_B: brace()
				KEY_X: heavy_bite()
				KEY_V: sing_to(find_target())
		get_viewport().set_input_as_handled()
		return
	if key == KEY_F and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if event.pressed:
			friend_action(event.shift_pressed)
		get_viewport().set_input_as_handled()
	elif key == KEY_H and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if event.shift_pressed:
			walk_action()
			get_viewport().set_input_as_handled()
			return
		var target: Node = find_target()
		if target != null:
			var result: Dictionary = target.get_node("SocialBehavior").help(player)
			if not result.get("ok", false):
				player.show_gameplay_message(result.get("message", "Helfen momentan nicht möglich."))
		else:
			player.show_gameplay_message("Keine Kreatur in Sichtweite.")
		get_viewport().set_input_as_handled()


func _path_bonus(index: int) -> float:
	var album: RefCounted = get_node("/root/ProgressionService").paths
	if album.data.body.is_empty() or album.data.body != get_node("/root/GameState").active_body_id: return 0.0
	return 0.04 * album.bonuses[index]

func call_animal(guide_only := false) -> bool:
	if not _active() or player.inspection_mode_enabled or _call_left > 0.0: return false
	if guide_only:
		if not trail.call_guides():
			player.show_gameplay_message(trail.call_hint(),1.8)
			return false
		_call_left = 6.0
		_call_voice()
		return true
	if trail.call_site():
		_call_left = 0.8
		return true
	var reach := call_distance()
	var target: Node3D = player._find_wildlife_target(reach, 105.0, true, player._get_camera_wildlife_target(reach))
	_call_left = 6.0
	_call_voice()
	var social: Node = target.get_node_or_null("SocialBehavior") if is_instance_valid(target) else null
	if social != null and social.hear_call(player, reach, 4.0 * player.get_behavior_multiplier("call_hold")):
		_called = weakref(target)
		var recalled := outing.recall_guide(target)
		_answer_left = social.attention_remaining if recalled else 7.0
		_signs.reply_at(target)
		_hud_timer = 0.0
		player.return_greeting(target)
		if not recalled: player.show_gameplay_message(Text.text("AW_LISTEN"), 2.2)
		trail.animal("C")
		return true
	for site in get_tree().get_nodes_in_group(&"resonant_site"):
		if site.answer(player, self): return true
	if trail.call_guides(): return true
	player.show_gameplay_message(trail.call_hint(), 1.8)
	return false


func _call_voice() -> void:
	var voice := preload("res://audio/runtime/creature_voice_profile.gd").from_creature(player)
	get_node("/root/AudioManager").play_world(StringName("creature_" + str(voice.family) + "_friend"), player.global_position, -0.5, voice.pitch, player.get_instance_id(), 2)
	_signs.call_at(player, true)


func call_distance() -> float:
	var bonus := 1.5 if chorus.active_song == "CALL" else 1.0
	return 18.0 * (1.0+_path_bonus(0)) * player.get_behavior_multiplier("call_reach") * bonus

func start_chorus() -> bool:
	if not _active() or player.inspection_mode_enabled or echo_game.playing(): return false
	if not outing.tag_phase.is_empty():
		player.show_gameplay_message(Text.text("TAG_STOP"))
		return false
	if not chorus.begin(): return false
	_hud_timer = 0.0
	_clear_answer()
	return true

func _clear_answer() -> void:
	_called = null
	_answer_left = 0.0
	if is_instance_valid(_signs): _signs.track_answer(null)

func _answer_target() -> Node3D:
	if _called == null or _answer_left <= 0.0: return null
	var animal: Node3D = _called.get_ref()
	if not is_instance_valid(animal) or animal.is_queued_for_deletion() or not animal.is_visible_in_tree(): return null
	if animal.is_dead or animal._threat_timer > 0.0: return null
	# One short sight check per HUD refresh, only while an answer is live.
	# Losing sight hides both the moving marker and the distance readout.
	var social := animal.get_node_or_null("SocialBehavior")
	return animal if social != null and social.can_reach(player,call_distance()+1.0) else null

func _answer_hint(animal: Node3D) -> String:
	if animal == null: return ""
	var distance := player.global_position.distance_to(animal.global_position)
	if distance > echo_game.RANGE:
		if outing.returning and animal == outing.companion:
			return Text.format_text("WALK_RETURN_DISTANCE", {"m":ceili(distance)})
		return Text.format_text("CHORUS_CLOSER", {"m":ceili(distance)})
	return Text.text("CHORUS_FACE")

func sing_to(target: Node3D) -> void:
	if not _active() or player.inspection_mode_enabled or echo_game.playing() or chorus.playing(): return
	if not is_instance_valid(target):
		var guidance := _answer_hint(_answer_target())
		if guidance.is_empty() and not chorus.service.nest_songs.is_empty() and chorus.at_home():
			start_chorus()
		else:
			player.show_gameplay_message(Text.text("CHORUS_NO_TARGET") if guidance.is_empty() else guidance, 2.2)
		return
	if player.global_position.distance_to(target.global_position) > echo_game.RANGE:
		player.show_gameplay_message(Text.format_text("CHORUS_CLOSER", {"m":ceili(player.global_position.distance_to(target.global_position))}))
		return
	if target.get("wild_rank") == "beast":
		player.show_gameplay_message(Text.text("AW_UNTAMED"))
		return
	var social := target.get_node("SocialBehavior")
	_clear_answer()
	if social.entry().get("relation") == "ally":
		if not echo_game.begin(player, target): player.show_gameplay_message(Text.text("EXPRESSION_GREET_UNAVAILABLE"))
	elif not echo_game.court(player, target):
		player.show_gameplay_message(Text.text("AW_LISTEN_CLOSE"))
	_hud_timer = 0.0


func sprint_factor(delta: float, requested: bool) -> float:
	if stamina >= 24.0: _winded = false
	if not requested or _winded or chorus.playing() or not _active() or player.inspection_mode_enabled or echo_game.playing() or _guard_left > 0.0 or delta <= 0.0: return 1.0
	var drain: float = 21.0 * delta * (1.0-_path_bonus(3)) * (2.0 - player.get_behavior_multiplier("sprint_saving"))
	if chorus.active_song == "WIND": drain *= 0.6
	if stamina < drain:
		_winded = true
		return 1.0
	# Reserve the cost now so attacks in this tick still see the same budget.
	stamina -= drain
	_sprint_charge = drain
	return 1.60 * player.get_behavior_multiplier("sprint_speed")


func finish_sprint(delta: float, horizontal_travel: float) -> void:
	var charge := _sprint_charge
	_sprint_charge = 0.0
	# A trail tick can return before consuming the flag (e.g. off route).
	# Each movement tick publishes only its own sprint result.
	trail._sprint = false
	if charge <= 0.0: return
	# Ignore small collision corrections. Neither a jump in place nor pushing
	# against a wall spends sprint stamina or advances the sprint trial.
	if horizontal_travel <= 0.1 * delta:
		stamina = minf(MAX_STAMINA, stamina + charge)
		return
	trail._sprint = true
	recovery_delay = RECOVERY_DELAY


func brace() -> bool:
	if not _active() or _guard_cooldown > 0.0 or stamina < 18.0: return false
	stamina -= 18.0
	_guard_left = 1.15 * (1.0+_path_bonus(2)) * player.get_behavior_multiplier("guard_time")
	if chorus.active_song == "GUARD": _guard_left *= 1.75
	_guard_cooldown = 4.5
	recovery_delay = RECOVERY_DELAY
	player.show_gameplay_message(Text.text("AW_BRACE"), _guard_left)
	return true


func guarded_damage(damage: float) -> float:
	if _guard_left <= 0.0 or not _active(): return damage
	_guard_left = 0.0
	player.show_gameplay_message(Text.text("AW_STOPPED"), 1.0)
	return damage * 0.20


func heavy_bite() -> bool:
	if not _active() or _heavy_left > 0.0 or _guard_left > 0.0: return false
	var target := find_target()
	if target == null or not player.perform_bite_on_target(target, true):
		player.show_gameplay_message(Text.text("AW_HEAVY_NEED"), 1.4)
		return false
	_heavy_left = 3.2 * (2.0 - player.get_behavior_multiplier("heavy_recovery"))
	return true


func walk_action() -> void:
	if not _active() or player.inspection_mode_enabled or echo_game.playing() or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	_hud_timer = 0.0
	if outing.active():
		outing.finish("WALK_BYE", true)
	else:
		player.show_gameplay_message(Text.text(outing.invite(player, find_target())), 2.4)


func search_action() -> void:
	if not _active() or player.inspection_mode_enabled or echo_game.playing() or chorus.playing(): return
	if get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	outing.cycle_search()
	_hud_timer = 0.0


func friend_action(playful: bool) -> void:
	if not _active() or player.inspection_mode_enabled or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	_hud_timer = 0.0
	if chorus.playing():
		chorus.reply(playful)
		return
	if trail.note(playful): return
	if echo_game.playing():
		echo_game.reply(player, playful)
		return
	if outing.active() and not outing.tag_phase.is_empty():
		if playful: outing.toggle_tag()
		return
	_target = find_target()
	if playful and outing.active() and (_target == null or _target == outing.companion):
		outing.toggle_tag()
		return
	if _target == null: return
	var social := _target.get_node("SocialBehavior")
	if social.entry().get("relation") == "ally":
		if not echo_game.begin(player, _target):
			player.show_gameplay_message(Text.text("EXPRESSION_GREET_UNAVAILABLE"))
		return
	if _target.get("wild_rank") == "alpha":
		sing_to(_target)
		return
	var result: Dictionary = social.befriend(player, 0.1, playful)
	if not result.ok: player.show_gameplay_message(result.message)


func _process(delta: float) -> void:
	var active := _active()
	if active:
		var dt: float = get_node("/root/GameState").simulation_delta(delta)
		_answer_left = maxf(0.0, _answer_left - dt)
		if _called != null and _answer_left <= 0.0: _clear_answer()
		_invitation_left = maxf(0.0, _invitation_left - dt)
		chorus.advance(dt)
		_guard_left = maxf(0.0, _guard_left - dt)
		_guard_cooldown = maxf(0.0, _guard_cooldown - dt)
		_heavy_left = maxf(0.0, _heavy_left - dt)
		_call_left = maxf(0.0, _call_left - dt)
		if player.inspection_mode_enabled: outing.stop_tag()
		if player.inspection_mode_enabled and echo_game.playing():
			echo_game.finish()
			_signs.reset()
		_signs.advance(dt)
		echo_game.advance(player, dt)
		outing.advance(dt, echo_game.playing() or chorus.playing())
		_signs.track_outing(outing)
		_counter_left = maxf(0.0, _counter_left - dt)
		_chain_left = maxf(0.0, _chain_left - dt)
		if not player.inspection_mode_enabled and _hud.visible:
			_hud.advance_windows(_counter_left / COUNTER_SECONDS, _chain_left / CHAIN_SECONDS)
		advance_recovery(dt)
	elif not get_tree().paused:
		clear_outing()
	if not active or player.inspection_mode_enabled:
		_signs.track_answer(null)
		_hud.hide()
		_hud_timer = 0.0
		return
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		_hud_timer = 0.12
		_refresh_hud()


func find_target() -> Node:
	if not player.has_method("_find_wildlife_target"):
		return null
	# HUD, greeting and help must agree. A direct hit commits to that animal,
	# even when a closer herd member would win the forgiving cone search.
	var aimed: Node = player._get_camera_wildlife_target(6.0)
	var target: Node = player._find_wildlife_target(6.0, 65.0, true, aimed)
	if target == null or not target.has_node("SocialBehavior") or target.is_dead:
		return null
	return target


func clear_outing() -> void:
	chorus.clear()
	_invitation_left = 0.0
	_invitation = false
	_clear_answer()
	expedition.reset(true)
	_guard_left = 0.0
	_guard_cooldown = 0.0
	_call_left = 0.0
	_heavy_left = 0.0
	_winded = false
	_target = null
	outing.finish()
	echo_game.clear()
	if is_instance_valid(_signs): _signs.reset()
	_counter_left = 0.0
	_chain_left = 0.0
	_attacker = 0
	_previous_bite = 0


func struck_by(animal: Node3D) -> void:
	chorus.finish()
	outing.finish()
	echo_game.finish()
	if is_instance_valid(animal) and get_node("/root/ProgressionService").creature_talent("creature.aggression.counter"):
		_attacker = animal.get_instance_id()
		_counter_left = COUNTER_SECONDS
		_hud_timer = 0.0


func _matches(target: Node, instance: int, remaining: float) -> bool:
	return remaining > 0.0 and is_instance_valid(target) and instance == target.get_instance_id()


func damage_factor(target: Node) -> float:
	return player.get_behavior_multiplier("counter_damage") if _matches(target, _attacker, _counter_left) else 1.0


func bite_landed(target: Node) -> void:
	chorus.finish()
	if expedition.joined and target.get("route") == expedition.route: expedition.reset()
	echo_game.finish()
	if _matches(target, _attacker, _counter_left): _counter_left = 0.0
	if _matches(target, _previous_bite, _chain_left):
		_chain_left = 0.0
	elif is_instance_valid(target) and get_node("/root/ProgressionService").creature_talent("creature.aggression.combo"):
		_previous_bite = target.get_instance_id()
		_chain_left = CHAIN_SECONDS
	_hud_timer = 0.0


func spend_bite(target: Node = null, heavy := false) -> bool:
	if get_node("/root/GameState").current_phase != 0:
		return true
	var cost := 32.0 if heavy else BITE_COST
	if not heavy and _matches(target, _previous_bite, _chain_left):
		cost *= 2.0 - float(player.get_behavior_multiplier("chain_saving"))
	if stamina < cost:
		player.show_gameplay_message("Zu wenig Ausdauer · kurz erholen lassen.")
		return false
	stamina -= cost
	recovery_delay = RECOVERY_DELAY
	return true


func advance_recovery(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var recovered_time: float = maxf(delta - recovery_delay, 0.0)
	recovery_delay = maxf(recovery_delay - delta, 0.0)
	if stamina >= MAX_STAMINA or recovered_time <= 0.0: return
	var boost: float = player.get_behavior_multiplier("stamina_recovery") * (1.0+_path_bonus(1))
	if expedition.joined and expedition.book.field_rank()>=2: boost += 0.15
	if echo_game.tailwind > 0.0: boost += player.get_behavior_multiplier("echo_recovery") - 1.0
	stamina = minf(stamina + recovered_time * RECOVERY_PER_SECOND * boost, MAX_STAMINA)


func reset_stamina() -> void:
	_sprint_charge = 0.0
	clear_outing()
	stamina = MAX_STAMINA
	recovery_delay = 0.0
	_target = null


func export_state() -> Dictionary:
	return {"stamina": stamina, "recovery_delay": recovery_delay}


func import_state(data: Dictionary) -> void:
	_sprint_charge = 0.0
	stamina = clampf(float(data.get("stamina", MAX_STAMINA)), 0.0, MAX_STAMINA)
	recovery_delay = clampf(float(data.get("recovery_delay", 0.0)), 0.0, RECOVERY_DELAY)
	_target = null


func attack_windows(target: Node) -> Dictionary:
	var windows := {}
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.get("is_dead") == true: return windows
	if _matches(target, _attacker, _counter_left): windows["counter"] = _counter_left / COUNTER_SECONDS
	if _matches(target, _previous_bite, _chain_left): windows["combo"] = _chain_left / CHAIN_SECONDS
	return windows


func _field_hints(answer: Node3D) -> Dictionary:
	if answer != null: return {"effect":_answer_hint(answer)}
	var guidance := chorus.hint()
	if chorus.seconds > 0.0:
		var title := Text.text("CHORUS_" + chorus.active_song)
		if chorus.active_song == "CALL":
			title += "  ·  %d m" % floori(call_distance())
			if _call_left <= 0.0: title = "C  ·  " + title
		return {"effect":Text.format_text("CHORUS_TIME", {"song":title, "s":ceili(chorus.seconds)}),
			"guidance":guidance}
	if guidance.is_empty() and echo_game.tailwind > 0.0:
		guidance = Text.format_text("ECHO_TAILWIND", {"time":ceili(echo_game.tailwind)})
	return {"effect":guidance}


func _guide_prompt(target: Node, answer: Node3D) -> Dictionary:
	# Keep the guide visible. An encounter with another animal or a chance
	# to help an injured friend still takes priority over trail directions.
	if not outing.showing_find() or player.inspection_mode_enabled: return {}
	if target != null and target != outing.companion: return {}
	if answer != null and answer != outing.companion: return {}
	if target != null:
		var data: Dictionary = target.get_node("SocialBehavior").entry()
		if data.get("relation") != "ally" or data.get("need_origin") in ["environment", "third_party"]: return {}
	var hint := outing.guide_prompt()
	if answer != null:
		hint.effect = _answer_hint(answer)
	elif outing.waiting:
		hint.effect = Text.text("WALK_RECALL") if _call_left <= 0.0 else Text.format_text("WALK_COOLDOWN", {"s":ceili(_call_left)})
	elif not hint.has("effect"):
		hint.search = outing.search_hint()
	if chorus.seconds > 0.0:
		var song: String = _field_hints(null).effect
		if hint.has("effect"): hint.guidance = hint.effect
		hint.effect = song
	return hint


func _can_invite() -> bool:
	# A slow, narrow look ahead only while learning the first call. The actual
	# key press always reacquires a live target with the usual line of sight.
	if not chorus.service.nest_songs.is_empty() or _call_left > 0.0 or not player.has_method("_find_wildlife_target"): return false
	if _invitation_left <= 0.0:
		_invitation_left = 0.75
		var candidate: Node3D = player._find_wildlife_target(call_distance(), 42.0, true, null)
		_invitation = false
		if is_instance_valid(candidate) and not candidate.is_queued_for_deletion() and not candidate.is_dead and candidate.has_node("SocialBehavior") and candidate.get("wild_rank") != "beast":
			var record: Dictionary = candidate.get_node("SocialBehavior").entry()
			_invitation = not record.is_empty() and not record.player_harmed and record.relation != "hostile" and candidate._threat_timer <= 0.0
	return _invitation


func _refresh_hud() -> void:
	if _hud == null:
		return
	var busy: bool = chorus.playing() or echo_game.playing() or not outing.tag_phase.is_empty()
	var answer: Node3D = null if busy else _answer_target()
	_signs.track_answer(answer)
	if chorus.playing():
		_hud.present(stamina, {}, {}, {"chorus":chorus.prompt()})
		return
	if not echo_game.playing() and not outing.active() and expedition.enabled and not expedition.task.is_empty():
		var field := {"field":expedition.panel()}
		if _counter_left > 0.0 or _chain_left > 0.0: field["windows"] = attack_windows(find_target())
		field.merge(_field_hints(answer))
		_hud.present(stamina, {}, {}, field)
		return
	var target: Node = echo_game.partner if echo_game.playing() else find_target()
	if not echo_game.playing() and _counter_left <= 0.0 and _chain_left <= 0.0:
		var guide := _guide_prompt(target, answer)
		if not guide.is_empty():
			_hud.present(stamina, {}, {}, guide)
			return
	var walk_hint := ""
	var search_hint := ""
	if outing.active() and not echo_game.playing():
		walk_hint = Text.text("WALK_BACK")
		search_hint = outing.search_hint()
	var tag_hint := ""
	if walk_hint and (target == null or target == outing.companion):
		tag_hint = Text.text("TAG_START")
	var hints := {"effect":""} if echo_game.playing() else _field_hints(answer)
	if target == null and hints.effect.is_empty() and not outing.active() and not expedition.invite and _can_invite():
		hints.effect = Text.text("CHORUS_CALL_HELP")
	if outing.active() and not outing.tag_phase.is_empty():
		var task := Text.format_text("TAG_" + outing.tag_phase.to_upper(), {"time": ceili(outing.tag_left)})
		_hud.present(stamina, {}, {}, {"task": task, "walk": walk_hint, "tag": Text.text("TAG_STOP")})
		return
	if not is_instance_valid(target):
		if expedition.invite and not outing.active() and hints.effect.is_empty():
			_hud.present(stamina,{}, {}, {"field":expedition.panel()})
			return
		hints.merge({"walk": walk_hint, "tag": tag_hint, "search": search_hint})
		_hud.present(stamina, {}, {}, hints)
		return
	var social: Node = target.get_node("SocialBehavior")
	var data: Dictionary = social.entry()
	if data.is_empty():
		_hud.present(stamina)
		return
	var context := {
		"echo": echo_game.prompt(),
		"windows": attack_windows(target),
		"far": target.global_position.distance_squared_to(player.global_position) > 3.6 * 3.6,
		"hungry": player.current_hunger < social.sharing_cost(player, data.relation) + 10.0,
		"healing": social.help_cooldown > 0.0,
		"greeting": social.greet_cooldown > 0.0,
		"threat": target._threat_timer > 0.0,
	}
	if data.relation == "ally" and target.has_method("get_expression_context"):
		context.threat = context.threat or target.get_expression_context().get("intent","rest") in ["flee","alert","chase"]
		if not outing.active() and not context.far and not context.threat and not echo_game.playing() and target.has_method("can_join_walk") and target.can_join_walk():
			walk_hint = Text.text("WALK_INVITE" if get_node("/root/ProgressionService").creature_talent(outing.WELCOME) else "WALK_NEED")
	if not context.far and not context.threat and not context.greeting and not echo_game.playing():
			context["duet"] = chorus.friend_hint(target)
	context.merge(hints)
	context.rank = target.get("wild_rank")
	context.tag = tag_hint
	context.walk = walk_hint
	context.search = search_hint
	_hud.present(stamina, data, social.social_status(data), context)
