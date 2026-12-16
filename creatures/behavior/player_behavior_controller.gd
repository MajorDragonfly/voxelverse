extends Node

const MAX_STAMINA: float = 100.0
const BITE_COST: float = 12.0
const COUNTER_SECONDS := 3.0
const CHAIN_SECONDS := 2.0
const RECOVERY_PER_SECOND: float = 15.0
const RECOVERY_DELAY: float = 0.8

const Text = preload("res://core/localization/ui_text.gd")
const FriendCallSigns = preload("res://ui/friend_call_signs.gd")
var echo_game := preload("res://creatures/behavior/friend_echo.gd").new()
var outing := preload("res://creatures/behavior/friend_walk.gd").new()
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
	player.respawned.connect(reset_stamina)
	player.died.connect(clear_outing)
	get_node("/root/SaveGameService").game_loaded.connect(func(_path: String) -> void: clear_outing())
	_hud = preload("res://ui/encounter_prompt.gd").new()
	_signs = FriendCallSigns.new()
	player.get_node("HUD").add_child(_signs)
	echo_game.note_played.connect(_signs.call_at)
	outing.tag_won.connect(func() -> void: stamina = MAX_STAMINA)
	outing.found.connect(_signs.find_at)
	player.get_node("HUD").add_child(_hud)
	_refresh_hud()


func _exit_tree() -> void:
	outing.finish()


func _active() -> bool:
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and flow.loading: return false
	return not get_tree().paused and is_instance_valid(player) and not player.is_dead and player.is_physics_processing() and player.is_processing() and get_node("/root/GameState").current_phase == 0


func _unhandled_input(event: InputEvent) -> void:
	if not _active() or not event is InputEventKey or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if player.inspection_mode_enabled or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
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


func walk_action() -> void:
	if not _active() or player.inspection_mode_enabled or echo_game.playing() or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	_hud_timer = 0.0
	if outing.active():
		outing.finish("WALK_BYE", true)
	else:
		player.show_gameplay_message(Text.text(outing.invite(player, find_target())), 2.4)


func friend_action(playful: bool) -> void:
	if not _active() or player.inspection_mode_enabled or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	_hud_timer = 0.0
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
	var result: Dictionary = social.befriend(player, 0.1, playful)
	if not result.ok: player.show_gameplay_message(result.message)


func _process(delta: float) -> void:
	var active := _active()
	if active:
		var dt: float = get_node("/root/GameState").simulation_delta(delta)
		if player.inspection_mode_enabled: outing.stop_tag()
		if player.inspection_mode_enabled and echo_game.playing():
			echo_game.finish()
			_signs.reset()
		_signs.advance(dt)
		echo_game.advance(player, dt)
		outing.advance(dt, echo_game.playing())
		_signs.track_tag(outing)
		_counter_left = maxf(0.0, _counter_left - dt)
		_chain_left = maxf(0.0, _chain_left - dt)
		if not player.inspection_mode_enabled and _hud.visible:
			_hud.advance_windows(_counter_left / COUNTER_SECONDS, _chain_left / CHAIN_SECONDS)
		advance_recovery(dt)
	elif not get_tree().paused:
		clear_outing()
	if not active or player.inspection_mode_enabled:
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
	_target = null
	outing.finish()
	echo_game.clear()
	if is_instance_valid(_signs): _signs.reset()
	_counter_left = 0.0
	_chain_left = 0.0
	_attacker = 0
	_previous_bite = 0


func struck_by(animal: Node3D) -> void:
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
	echo_game.finish()
	if _matches(target, _attacker, _counter_left): _counter_left = 0.0
	if _matches(target, _previous_bite, _chain_left):
		_chain_left = 0.0
	elif is_instance_valid(target) and get_node("/root/ProgressionService").creature_talent("creature.aggression.combo"):
		_previous_bite = target.get_instance_id()
		_chain_left = CHAIN_SECONDS
	_hud_timer = 0.0


func spend_bite(target: Node = null) -> bool:
	if get_node("/root/GameState").current_phase != 0:
		return true
	var cost := BITE_COST
	if _matches(target, _previous_bite, _chain_left):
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
	var boost: float = player.get_behavior_multiplier("stamina_recovery")
	if echo_game.tailwind > 0.0: boost += player.get_behavior_multiplier("echo_recovery") - 1.0
	stamina = minf(stamina + recovered_time * RECOVERY_PER_SECOND * boost, MAX_STAMINA)


func reset_stamina() -> void:
	clear_outing()
	stamina = MAX_STAMINA
	recovery_delay = 0.0
	_target = null


func export_state() -> Dictionary:
	return {"stamina": stamina, "recovery_delay": recovery_delay}


func import_state(data: Dictionary) -> void:
	stamina = clampf(float(data.get("stamina", MAX_STAMINA)), 0.0, MAX_STAMINA)
	recovery_delay = clampf(float(data.get("recovery_delay", 0.0)), 0.0, RECOVERY_DELAY)
	_target = null


func attack_windows(target: Node) -> Dictionary:
	var windows := {}
	if not is_instance_valid(target) or target.is_queued_for_deletion() or target.get("is_dead") == true: return windows
	if _matches(target, _attacker, _counter_left): windows["counter"] = _counter_left / COUNTER_SECONDS
	if _matches(target, _previous_bite, _chain_left): windows["combo"] = _chain_left / CHAIN_SECONDS
	return windows


func _refresh_hud() -> void:
	if _hud == null:
		return
	var target: Node = echo_game.partner if echo_game.playing() else find_target()
	var walk_hint := ""
	if outing.active() and not echo_game.playing():
		walk_hint = Text.text("WALK_BACK")
	var tag_hint := ""
	if walk_hint and (target == null or target == outing.companion):
		tag_hint = Text.text("TAG_START")
	var effect := ""
	if echo_game.tailwind > 0.0:
		effect = Text.format_text("ECHO_TAILWIND", {"time": ceili(echo_game.tailwind)})
	if outing.active() and not outing.tag_phase.is_empty():
		var task := Text.format_text("TAG_" + outing.tag_phase.to_upper(), {"time": ceili(outing.tag_left)})
		_hud.present(stamina, {}, {}, {"task": task, "walk": walk_hint, "tag": Text.text("TAG_STOP")})
		return
	if not is_instance_valid(target):
		_hud.present(stamina, {}, {}, {"effect": effect, "walk": walk_hint, "tag": tag_hint})
		return
	var social: Node = target.get_node("SocialBehavior")
	var data: Dictionary = social.entry()
	if data.is_empty():
		_hud.present(stamina)
		return
	var context := {
		"echo": echo_game.prompt(), "effect": effect,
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
	context.tag = tag_hint
	context.walk = walk_hint
	_hud.present(stamina, data, social.social_status(data), context)
