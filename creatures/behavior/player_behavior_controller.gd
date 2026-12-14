extends Node

const MAX_STAMINA: float = 100.0
const BITE_COST: float = 12.0
const RECOVERY_PER_SECOND: float = 15.0
const RECOVERY_DELAY: float = 0.8

var player: Node3D
var stamina: float = MAX_STAMINA
var recovery_delay: float = 0.0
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
	player.died.connect(func() -> void: _target = null)
	_hud = preload("res://ui/encounter_prompt.gd").new()
	player.get_node("HUD").add_child(_hud)
	_refresh_hud()


func _active() -> bool:
	var flow := get_node_or_null("/root/SessionFlow")
	if flow != null and flow.loading: return false
	return not get_tree().paused and is_instance_valid(player) and not player.is_dead and player.is_physics_processing() and player.is_processing() and get_node("/root/GameState").current_phase == 0


func _unhandled_input(event: InputEvent) -> void:
	if not _active() or not event is InputEventKey or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key == KEY_F and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		if event.pressed:
			_target = find_target()
			if _target != null:
				var result: Dictionary = _target.get_node("SocialBehavior").befriend(player, 0.1, event.shift_pressed)
				if not result.get("ok", false):
					player.show_gameplay_message(result.get("message", "Befreunden nicht möglich."))
		get_viewport().set_input_as_handled()
	elif key == KEY_H and event.pressed and not event.echo and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		var target: Node = find_target()
		if target != null:
			var result: Dictionary = target.get_node("SocialBehavior").help(player)
			if not result.get("ok", false):
				player.show_gameplay_message(result.get("message", "Helfen momentan nicht möglich."))
		else:
			player.show_gameplay_message("Keine Kreatur in Sichtweite.")
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var active := _active()
	if active: advance_recovery(delta)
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


func spend_bite() -> bool:
	if get_node("/root/GameState").current_phase != 0:
		return true
	if stamina < BITE_COST:
		player.show_gameplay_message("Zu wenig Ausdauer · kurz erholen lassen.")
		return false
	stamina -= BITE_COST
	recovery_delay = RECOVERY_DELAY
	return true


func advance_recovery(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var recovered_time: float = maxf(delta - recovery_delay, 0.0)
	recovery_delay = maxf(recovery_delay - delta, 0.0)
	stamina = minf(stamina + recovered_time * RECOVERY_PER_SECOND * player.get_behavior_multiplier("stamina_recovery"), MAX_STAMINA)


func reset_stamina() -> void:
	stamina = MAX_STAMINA
	recovery_delay = 0.0
	_target = null


func export_state() -> Dictionary:
	return {"stamina": stamina, "recovery_delay": recovery_delay}


func import_state(data: Dictionary) -> void:
	stamina = clampf(float(data.get("stamina", MAX_STAMINA)), 0.0, MAX_STAMINA)
	recovery_delay = clampf(float(data.get("recovery_delay", 0.0)), 0.0, RECOVERY_DELAY)
	_target = null


func _refresh_hud() -> void:
	if _hud == null:
		return
	var target: Node = find_target()
	if target == null:
		_hud.present(stamina)
		return
	var social: Node = target.get_node("SocialBehavior")
	var data: Dictionary = social.entry()
	if data.is_empty():
		_hud.present(stamina)
		return
	var context := {
		"far": target.global_position.distance_squared_to(player.global_position) > 3.6 * 3.6,
		"hungry": player.current_hunger < social.HELP_COST + 10.0,
		"healing": social.help_cooldown > 0.0,
		"greeting": social.greet_cooldown > 0.0,
		"threat": target._threat_timer > 0.0,
	}
	if data.relation == "ally" and target.has_method("get_expression_context"):
		context.threat = context.threat or target.get_expression_context().get("intent","rest") in ["flee","alert","chase"]
	_hud.present(stamina, data, social.social_status(data), context)
