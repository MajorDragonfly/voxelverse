extends "res://world/home_group/home_companion.gd"
## Same species, individual presentation and purposeful participation. The
## original movement owner still checks every physical step and records place.
signal audio_event(event: StringName)
const Text = preload("res://core/localization/ui_text.gd")
const Play = preload("res://creatures/ai/wildlife_play_session.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Shore = preload("res://creatures/ai/shore_water_search.gd")
const SHORE_SPACE := 1.15
const SHORE_CLEAR := 1.5
const ACTIVITY_KEYS := {"defending": "LIVING_DEFENDING", "assisting": "LIVING_ASSISTING",
	"meal": "HOME_EATING", "decline": "HOME_SATED", "nest_drink": "LEAF_SIP",
	"fill": "LEAF_FILL", "seeking_water": "LIVING_SEEKING_WATER", "drink": "LIVING_DRINKING",
	"retreating": "LIVING_RETREAT", "recovering": "LIVING_RECOVERING", "scouting": "LIVING_SCOUTING",
	"patrolling": "LIVING_PATROLLING", "play_approach": "WILDLIFE_PLAY_APPROACH",
	"play_greet": "WILDLIFE_PLAY_GREET", "play_play": "WILDLIFE_PLAY_ACTIVE", "play_rest": "WILDLIFE_PLAY_REST"}
var individual_seed: int = 0
var _preview: Node3D
var _animator: Animator
var _enemy: Node3D
var _assist: WeakRef
var _assist_seconds: float = 0.0
var _scan: float = 0.0
var _attack_cooldown: float = 0.0
var _windup: float = 0.0
var _winding: bool = false
var _recovering: bool = false
var _quiet: float = 1.0
var _clock: float = 0.0
var _food_notice: float = 0.0
var _food_source: Node3D
var _last_order: String = ""
var social_memory := preload("res://creatures/ai/wildlife_social_memory.gd").new()
var _play_session: RefCounted
var _play_cooldown: float = 5.0
var _play_last_reason: String = ""
# Shared play-session port; movement remains owned by the base class.
var _sense_remaining: float = 0.0
var _steer_remaining: float = 0.0
var ai_state: String = "rest"
const ANSWER_SECONDS := 1.35
var response := ""
var _answer_left := 0.0
var _call_delay := -1.0
var _away_time := 0.0
var _reunion_due := false
var _look_check := 0.0
var _can_see_player := false
var _water_source: Dictionary = {}
var _seek_seconds := 0.0
var _water_trip_key := ""
var _water_sip := 0.0
var _leave_bank := false
var _by_water := false
var _making_room := false

func play_key() -> String:
	return member_id

func _make_animator() -> Node:
	return preload("res://world/home_group/companion_animator.gd").new()

static func individual_coat(blueprint: Dictionary, guardian: bool) -> Dictionary:
	var appearance: Dictionary = blueprint.duplicate(true)
	# The skin renderer reads appearance, not body.color. Tint only this
	# actor's copy, preserving the player's own design and editor palette.
	var sculpt = preload("res://creatures/editor/creature_sculpt_surface.gd")
	var palette: Array[Color] = sculpt.colors(blueprint)
	var coat := palette[0].lerp(Color("643342"), 0.40) if guardian else palette[0].lerp(Color("ffc86e"), 0.48)
	var trim := palette[1].lerp(Color("281d39"), 0.58) if guardian else palette[1].lerp(Color("ac482e"), 0.55)
	if not appearance.has("appearance"): appearance["appearance"] = {}
	# Only the disposable companion copy needs to retain its species markings
	# after the individual tint is applied.
	if sculpt.river_coat(blueprint): appearance.appearance.river_companion = true
	appearance.appearance.base_color = coat.to_html(false)
	appearance.appearance.accent_color = trim.to_html(false)
	appearance.paint.intensity = float(appearance.paint.get("intensity", 1.0)) * (0.95 if guardian else 0.74)
	return appearance

func setup(owner_node: Node, member: Dictionary, blueprint: Dictionary, index: int) -> void:
	individual_seed = int(str(member.id).sha256_text().left(7).hex_to_int())
	personality = "guardian" if index == 0 else "scout"
	var appearance := individual_coat(blueprint, personality == "guardian")
	super.setup(owner_node, member, appearance, index)
	# A reload rebuilds the actors. Keep a group's existing bank positions
	# until the player sets out again, even if a companion is still filling.
	var spring: Dictionary = controller.group_state().get("spring", {})
	if member.order == "follow" and not spring.is_empty() and member.get("water_trip", {}).is_empty():
		var bank := Space.resolve(self, spring.bank)
		var finished_at_shore: bool = bool(member.get("water_load", false)) or State.hydration(member) > State.DRINK_THRESHOLD
		# Separate companion places can lie on opposite sides of the player's
		# remembered sample. Preserve those saved places while the player still
		# waits there; a loaded return journey has already left this radius.
		_by_water = finished_at_shore and global_position.distance_to(bank) <= Shore.REACH * 2.0 + 0.5 \
			and controller.player.global_position.distance_to(bank) <= Shore.REACH
	social_memory.restore(member, member_id)
	_animator = get_node("AdaptiveLocomotionAnimator")
	_preview = _visual.get_node("BlueprintCreatureVisual")
	current_health = float(member.get("health", maximum_health))
	_recovering = current_health <= 30.0
	_play_cooldown += float(posmod(individual_seed, 7))
	var expressions := preload("res://creatures/behavior/creature_expression_driver.gd").new()
	expressions.pose_target = get_node("AdaptiveLocomotionAnimator")
	expressions.name = "ExpressionBehavior"
	add_child(expressions)
	add_to_group(&"home_companion")
	get_node("/root/SaveGameService").game_loaded.connect(_reset_play)
	set_meta(&"species_seed", int(str(controller.group_state().species_id).sha256_text().left(7).hex_to_int()))
	set_meta(&"audio_body_size", build_scale())
	if is_instance_valid(controller.player) and controller.player.has_signal("creature_attacked"):
		controller.player.creature_attacked.connect(_player_attacked)

func surface_origin_shifted(shift: Vector3) -> void:
	super.surface_origin_shifted(shift)
	_water_source.clear()
	_water_trip_key = ""

func _physics_process(delta: float) -> void:
	# The mixer drains for a few frames after AudioManager leaves the tree.
	# Do not reattach voices or mutate the party after the final snapshot.
	if get_tree().has_meta(&"runtime_finishing"): return
	var dt: float = get_node("/root/GameState").simulation_delta(delta)
	if dt <= 0.0 or get_tree().paused: return
	if not is_instance_valid(controller) or not controller.is_active():
		_interrupt_meal()
		_stop_play("inactive")
		_cancel_answer()
		_away_time = 0.0
		_reunion_due = false
		_enemy = null
		_assist = null
		_winding = false
		return
	var distance := global_position.distance_to(controller.player.global_position)
	if distance > 10.0:
		_away_time += dt
		if _away_time >= 1.5: _reunion_due = true
	else:
		_away_time = 0.0
	var member: Dictionary = controller.member_record(member_id)
	if not member.is_empty(): member.hydration = maxf(0.0, State.hydration(member) - dt * 0.06)
	super._physics_process(dt)
	if not visible:
		_interrupt_meal()
		_stop_play("unloaded")
		_cancel_answer()
		return
	ai_state = status_code
	if _play_session != null and _play_session.facing_partner(self):
		_face(_play_session.partner(self), dt, _play_session.watch_angle(self))
	elif is_instance_valid(_enemy):
		_face(_enemy, dt)
	elif not _animator.meal_action().is_empty():
		if _water_source.has("water") and _water_sip > 0.0:
			var toward: Vector3 = global_basis.inverse() * (_water_source.water - global_position)
			_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-toward.x, -toward.z), minf(dt * 7.0, 1.0))
		else:
			_face(controller.player, dt)
	elif status_code == "scouting" and is_instance_valid(_food_source) and velocity.slide(up_direction).length_squared() < 0.25:
		_face(_food_source, dt)
	elif not response.is_empty() and velocity.slide(up_direction).length_squared() < 0.25:
		_face(controller.player, dt)
	# A live player HUD renders one compact plate. Keep a plain label for
	# isolated scenes without that HUD and never rebuild text every tick.
	if get_tree().has_group(&"companion_markers"):
		_label.visible = false
		return
	_label.text = "%s · %s\n%s · %d%%" % [controller.member_record(member_id).name,
		Text.text("LIVING_GUARDIAN" if personality == "guardian" else "LIVING_SCOUT"), status, roundi(current_health)]
	_label.visible = global_position.distance_to(controller.player.global_position) < 22.0

func can_sing() -> bool:
	return is_inside_tree() and not is_queued_for_deletion() and not is_dead and not _recovering \
		and not is_instance_valid(_enemy) and _animator.meal_action().is_empty() \
		and _water_trip_key.is_empty() and not _winding and current_health > 30.0


func sing_note(high: bool) -> void:
	_stop_play("song")
	_call_delay = -1.0
	response = "answer"
	_answer_left = ANSWER_SECONDS
	_preview.play_part_action("ear_perk", 0.6)
	get_node("ExpressionBehavior").react("friend" if high else "greet")


func can_accept_offer() -> bool:
	return current_health > 0.0 and _quiet >= 0.6 and not is_instance_valid(_enemy) and _animator.meal_action().is_empty()

func respond_to_offer(accepts: bool) -> void:
	_stop_play("offer")
	_cancel_answer()
	_reunion_due = false
	_food_source = null
	_animator.show_meal("meal" if accepts else "decline", personality, controller.player)
	if accepts:
		_preview.play_part_action("ear_perk", 0.55)
		audio_event.emit(&"friend")

func water_delivered() -> void:
	_preview.play_part_action("ear_perk", 0.7)
	get_node("ExpressionBehavior").react("friend")
	audio_event.emit(&"friend")

func take_water() -> void:
	_stop_play("offer")
	_cancel_answer()
	_animator.show_meal("drink", personality, controller.player, "water")
	water_delivered()

func _interrupt_meal() -> void:
	# Only a completed gesture may finish the pending drink or fill.
	# Keep the trip itself so the carrier can try again on a safe bank.
	_water_sip = 0.0
	_animator.stop_meal()

func on_nest_order(order: String) -> void:
	_leave_bank = false
	_by_water = false
	_making_room = false
	_water_trip_key = ""
	_seek_seconds = 0.0
	# May run in the paused panel. Motion and voice start on a live tick.
	_interrupt_meal()
	_cancel_answer()
	if order == "follow":
		_call_delay = 0.18 if personality == "guardian" else 0.66

func _cancel_answer() -> void:
	_call_delay = -1.0
	_answer_left = 0.0
	response = ""
	_look_check = 0.0

func response_progress() -> float:
	return clampf(1.0 - _answer_left / ANSWER_SECONDS, 0.0, 1.0)

func _social_response(delta: float, order: String) -> void:
	var distance := global_position.distance_to(controller.player.global_position)
	if _recovering or is_instance_valid(_enemy) or _quiet < 0.6 or distance > 22.0:
		_cancel_answer()
		return
	if _call_delay >= 0.0 and order != "follow": _cancel_answer()
	var returning := _reunion_due and distance <= 4.2
	if _call_delay < 0.0 and response.is_empty() and not returning: return
	_look_check -= delta
	if _look_check <= 0.0:
		_look_check = 0.12
		_can_see_player = Steering.clear_sight(self, controller.player)
	if not _can_see_player:
		_cancel_answer()
		_look_check = 0.12
		return
	_answer_left = maxf(0.0, _answer_left - delta)
	if _answer_left == 0.0: response = ""
	if _call_delay >= 0.0:
		_call_delay = maxf(0.0, _call_delay - delta)
		if _call_delay > 0.0: return
	elif not returning or not response.is_empty(): return
	_call_delay = -1.0
	response = "reunion" if returning else "answer"
	if returning: _reunion_due = false
	_answer_left = ANSWER_SECONDS
	_stop_play("greeting")
	_preview.play_part_action("ear_perk", 0.7)
	audio_event.emit(&"friend")

func _activity(delta: float, member: Dictionary, target: Vector3) -> Dictionary:
	var normal: Dictionary = super._activity(delta, member, target)
	if member.order == "follow":
		var pace: float = controller.player.velocity.slide(up_direction).length()
		if pace > 0.6: _stop_play("regroup")
		var gap := (target - global_position).slide(up_direction).length()
		normal.stop_distance = 0.15 if pace > 0.6 else 0.65
		normal.speed = minf(move_speed * 1.34, pace + maxf(0.0, gap - 0.10) * 2.9)
	_clock += delta
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_assist_seconds = maxf(0.0, _assist_seconds - delta)
	_play_cooldown = maxf(0.0, _play_cooldown - delta)
	_food_notice = maxf(0.0, _food_notice - delta)
	_scan -= delta
	if member.order != _last_order:
		_stop_play("order")
		_enemy = null
		_assist = null
		_winding = false
		_food_source = null
		_scan = 0.0
		_last_order = member.order
	if _scan <= 0.0:
		_scan = 0.3
		_sense_party(member.order)
	if is_instance_valid(_enemy) and (_enemy.is_dead or _enemy.is_queued_for_deletion()): _enemy = null
	_quiet = 0.0 if is_instance_valid(_enemy) else _quiet + delta
	if is_instance_valid(_enemy): _interrupt_meal()
	elif _water_sip > 0.0 and _crowded_at_water(): _interrupt_meal()
	var meal := _animator.meal_action()
	if not meal.is_empty():
		var at_nest: bool = meal == "drink" and member.get("water_trip", {}).is_empty()
		return _choice(global_position, false, "nest_drink" if at_nest else meal)
	_social_response(delta, member.order)
	if _recovering:
		_stop_play("hurt")
		if _quiet >= 3.0 and (global_position.distance_to(controller.home_position()) < 4.0 or current_health <= 0.0):
			current_health = minf(maximum_health, current_health + delta * 3.0)
			member.health = current_health
			if current_health >= 65.0: _recovering = false
		if current_health <= 0.0 or member.order == "wait": return _choice(global_position, false, "recovering")
		return _choice(Space.offset(self, controller.home_position(), Vector3(_turn_sign * 2.3, 0, 2.3)), true, "retreating")
	# Waiting and returning never turn into an unsolicited chase or food trip.
	if member.order == "wait":
		_stop_play("wait")
		return normal
	if is_instance_valid(_enemy) and member.order == "follow":
		_by_water = false
		_making_room = false
		_stop_play("danger")
		_food_source = null
		var distance: float = global_position.distance_to(_enemy.global_position)
		if distance <= 1.65 and Steering.clear_sight(self, _enemy):
			if _attack_cooldown <= 0.0:
				if not _winding:
					_winding = true
					_windup = 0.32
				_windup -= delta
				if _windup <= 0.0:
					_enemy.receive_creature_attack(6.0 if personality == "guardian" else 4.0, self)
					_preview.play_part_action("bite")
					audio_event.emit(&"attack")
					_attack_cooldown = 1.6
					_winding = false
			return _choice(global_position, false, "defending")
		_winding = false
		return _choice(_enemy.global_position, true, "assisting" if _assist_seconds > 0.0 else "defending", 1.3)
	_winding = false
	if member.order == "follow" and member.get("water_trip", {}).is_empty() and not response.is_empty() and not is_instance_valid(_food_source) and global_position.distance_to(controller.player.global_position) < 4.2 and controller.player.velocity.slide(up_direction).length_squared() < 0.36:
		return _choice(global_position, false, "near_player")
	var water: Dictionary = member.get("water_trip", {})
	if member.order == "follow" and not water.is_empty():
		_by_water = false
		_stop_play("water")
		_food_source = null
		var key := str(hash(water))
		if key != _water_trip_key:
			_water_trip_key = key
			_water_sip = 0.0
			_water_source = {"bank": Space.resolve(self, water.bank), "water": Space.resolve(self, water.water), "kind": water.kind}
		var provider: Node = controller.water_provider()
		_seek_seconds += delta
		if _seek_seconds > 24.0 or not Shore.valid_source(self, provider, _water_source):
			_water_sip = 0.0
			_water_trip_key = ""
			_water_source = {}
			_seek_seconds = 0.0
			controller.cancel_water_trip(member_id)
			return normal
		# A player can step into our place during a scoop. Keep the reservation,
		# but step clear on loaded dry ground before starting the gesture again.
		if _crowded_at_water(): return _make_room("seeking_water")
		# Walk to our own place on wide banks before starting the gesture.
		# If local avoidance obstructs the final approach, use only a position
		# that independently passes the dry-floor, reach and visibility tests.
		var at_bank := global_position.distance_to(_water_source.bank) < 0.95
		# The bounded fallback helps around a small local obstacle, but must not
		# let both companions finish at the player's feet or at the same point.
		var occupied: bool = controller.player.global_position.distance_to(_water_source.bank) < SHORE_SPACE
		var fallback_clear := (occupied or _seek_seconds > 3.0) and _fallback_shore_clear()
		if (at_bank or fallback_clear) and Shore.can_drink(self, provider, _water_source):
			var action := "fill" if water.get("fetch", false) and State.hydration(member) >= State.DRINK_THRESHOLD else "drink"
			if _animator.meal_action().is_empty():
				if _water_sip > 0.0:
					_water_sip = 0.0
					if controller.finish_water_trip(member_id):
						_by_water = true
						_preview.play_part_action("ear_perk", 0.55)
						audio_event.emit(&"friend")
				else:
					_animator.show_meal(action, personality, null, "water")
					_water_sip = 1.0
			return _choice(global_position, false, action)
		_water_sip = 0.0
		# A sidestep can leave the water just out of reach. Walking straight
		# back to an occupied bank would undo the clearance we just made.
		# Follow the shore around the player first, then allow the usual
		# approach on a narrow bank. Every step still needs safe ground.
		if occupied and _seek_seconds < 3.0 and global_position.distance_to(_water_source.water) > Shore.REACH:
			var offset: Vector3 = (global_position - controller.player.global_position).slide(up_direction)
			if offset.length() <= SHORE_CLEAR + 0.15:
				var tangent := up_direction.cross(offset).normalized()
				var toward_water: Vector3 = _water_source.water - global_position
				if tangent.dot(toward_water) < 0.0: tangent = -tangent
				return _choice(global_position + tangent * 1.3, true, "seeking_water", 0.2)
		return _choice(_water_source.bank, true, "seeking_water", 0.45)
	_water_sip = 0.0
	_water_trip_key = ""
	_water_source = {}
	_seek_seconds = 0.0
	if _by_water and member.order == "follow":
		var spring: Dictionary = controller.group_state().get("spring", {})
		var player: CharacterBody3D = controller.player
		var at_shore := not spring.is_empty() and player.global_position.distance_to(Space.resolve(self, spring.bank)) <= Shore.REACH
		if at_shore and global_position.distance_to(player.global_position) < 4.5:
			if _crowded_at_water(): return _make_room("near_player")
			return _choice(global_position, false, "near_player")
		_by_water = false
	_making_room = false
	if member.get("water_load", false):
		_stop_play("water")
		_food_source = null
		# Approach the nest itself before splitting into patrol positions.
		# A flank target can send the outer carrier straight into a bay.
		if member.order == "home": normal.target = controller.home_position()
		var spring: Dictionary = controller.group_state().get("spring", {})
		if not spring.is_empty() and (status_code == "blocked" or _leave_bank):
			var bank := Space.resolve(self, spring.bank)
			var gap := global_position.distance_to(bank)
			_leave_bank = gap > 0.65 and gap < 4.0
			if _leave_bank:
				normal.target = bank
				normal.stop_distance = 0.4
				normal.speed = move_speed
		return normal
	_leave_bank = false
	var regroup: Vector3 = target if _play_session == null else controller.player.global_position if member.order == "follow" else controller.home_position()
	if global_position.distance_to(regroup) > (5.0 if _play_session == null else 6.0):
		_stop_play("regroup")
		return normal
	if personality == "scout" and member.order == "follow" and is_instance_valid(_food_source):
		_stop_play("food")
		if _food_notice <= 0.0 and controller.player.has_method("show_gameplay_message"):
			controller.player.show_gameplay_message(Text.format_text("HOME_FOOD_FOUND", {"name": member.name}))
			_food_notice = 20.0
		return _choice(_food_source.global_position, true, "scouting", 2.0)
	if _play_session == null and _play_cooldown <= 0.0 and play_available():
		for other: Node in controller.actors.values():
			if other == self or not is_instance_valid(other) or not other.play_available() or other._play_session != null or other._play_cooldown > 0.0: continue
			if global_position.distance_to(other.global_position) > 6.0 or not Steering.clear_sight(self, other): continue
			var session := Play.new()
			session.configure(self, other, 2.4, social_memory.choose(self, other, false, false))
			_play_session = session
			other._play_session = session
			break
	if _play_session != null:
		_play_session.advance(self, delta, Engine.get_physics_frames())
		if _play_session != null:
			var heading: Vector3 = _play_session.heading(self)
			var choice := _choice(global_position + heading * 2.0, heading != Vector3.ZERO, "play_" + _play_session.stage, 0.15)
			choice.speed *= _play_session.pace(self)
			return choice
	if member.order == "home" and global_position.distance_to(controller.home_position()) < 6.0:
		var angle: float = float(posmod(individual_seed, 31)) + floorf(_clock / 7.0) * 1.2
		return _choice(Space.offset(self, controller.home_position(), Vector3(cos(angle), 0, sin(angle)) * 3.0), true, "patrolling")
	return normal

func _choice(target: Vector3, move: bool, activity: String, stop: float = 1.1) -> Dictionary:
	return {"target": target, "move": move, "idle": activity, "moving": activity, "stop_distance": stop,
		"speed": 1.5 if activity.begins_with("play_") else move_speed}

func _crowded_at_water() -> bool:
	# Finish a sidestep before lifting the leaf again. Stopping at the exact
	# trigger distance leaves no room for one more step as the player settles.
	# Use ground-plane separation so a height difference cannot hide overlap.
	var offset: Vector3 = (global_position - controller.player.global_position).slide(up_direction)
	var clearance := SHORE_CLEAR if _making_room else SHORE_SPACE
	_making_room = offset.length_squared() <= clearance * clearance
	return _making_room

func _make_room(activity: String) -> Dictionary:
	var away: Vector3 = (global_position - controller.player.global_position).slide(up_direction)
	if away.length_squared() < 0.001: away = global_basis.x * _turn_sign
	# The normal companion steering still checks the floor, slope and obstacles.
	return _choice(global_position + away.normalized() * 1.3, true, activity, 0.2)

func _fallback_shore_clear() -> bool:
	for other: Node in controller.actors.values():
		if other == self or not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		if global_position.distance_to(other.global_position) <= 2.15:
			return false
	return true

func _sense_party(order: String) -> void:
	# Reuse the bounded voice registry through its public attachment port.
	var audio := get_node_or_null("/root/AudioManager")
	var voices: Node = audio.creatures if audio != null and not audio.is_queued_for_deletion() else null
	if is_instance_valid(voices) and voices.audible(self): voices.attach(self, true)
	var previous: Node3D = _enemy
	_enemy = null
	_food_source = null
	if order != "follow": return
	var assist: Node3D = _assist.get_ref() if _assist != null and _assist_seconds > 0.0 else null
	var best: float = 10.0
	for other: Node in get_tree().get_nodes_in_group(&"wildlife"):
		if not is_instance_valid(other) or other.is_queued_for_deletion() or other.is_dead or not other.has_method("receive_creature_attack"): continue
		if other.get_node("SocialBehavior").entry().get("relation") == "ally": continue
		if other.global_position.distance_to(controller.player.global_position) > 12.0: continue
		var distance: float = global_position.distance_to(other.global_position)
		if distance > best or not Steering.clear_sight(self, other): continue
		if other != assist and (not other.has_method("threatens_party") or not other.threatens_party(controller.player, controller.actors.values())): continue
		_enemy = other
		best = distance
	if _enemy != previous: _winding = false
	if not is_instance_valid(_enemy) and personality == "scout": _food_source = controller.nearest_food(self)

func _player_attacked(target: Node, _damage: float) -> void:
	if not controller.is_active() or controller.member_record(member_id).order != "follow": return
	if not is_instance_valid(target) or not target.is_in_group(&"wildlife"): return
	_assist = weakref(target)
	_assist_seconds = 6.0
	_scan = 0.0

func receive_creature_attack(damage: float, _attacker: Node = null) -> void:
	receive_damage(damage)

func receive_damage(damage: float) -> void:
	if not is_finite(damage) or damage <= 0.0 or not controller.is_active() or get_node("/root/GameState").simulation_delta(1.0) <= 0.0: return
	current_health = maxf(0.0, current_health - damage)
	controller.member_record(member_id).health = current_health
	_recovering = current_health <= 30.0
	_quiet = 0.0
	_interrupt_meal()
	_stop_play("hurt")
	_cancel_answer()
	get_node("ExpressionBehavior").react("hurt")

func is_combat_target() -> bool:
	return current_health > 0.0 and controller.is_active()

func play_available() -> bool:
	if not _animator.meal_action().is_empty(): return false
	if not response.is_empty() or _call_delay >= 0.0: return false
	if not is_inside_tree() or is_queued_for_deletion() or not is_physics_processing() or not visible or _recovering or current_health < 70.0: return false
	if not controller.is_active() or is_instance_valid(_enemy) or is_instance_valid(_food_source): return false
	var member: Dictionary = controller.member_record(member_id)
	if member.is_empty() or member.order == "wait" or member.get("water_load", false) or not member.get("water_trip", {}).is_empty(): return false
	if member.order == "follow" and controller.player.velocity.slide(up_direction).length_squared() > 0.36: return false
	var anchor: Vector3 = controller.player.global_position if member.order == "follow" else controller.home_position()
	return global_position.distance_to(anchor) < 6.0

func _reset_play(_path: String) -> void:
	_stop_play("loaded")
	social_memory.restore(controller.member_record(member_id), member_id)

func _stop_play(reason: String) -> void:
	if _play_session != null: _play_session.cancel(reason)

func play_session_ended(session: RefCounted, reason: String) -> void:
	if session != _play_session: return
	if reason == "complete":
		var other: Node3D = session.partner(self)
		if is_instance_valid(other):
			social_memory.remember(other.play_key(), session.routine)
			# Orders replace the group's state, so resolve the member afresh.
			social_memory.persist(controller.member_record(member_id), member_id)
	get_node("ExpressionBehavior").emotion.end_exchange()
	get_node("ExpressionBehavior").request_sample()
	_play_session = null
	_play_last_reason = reason
	_play_cooldown = 12.0 + float(posmod(individual_seed, 9))

func _face(other: Node3D, delta: float, offset: float = 0.0) -> void:
	if not is_instance_valid(other): return
	var local: Vector3 = global_basis.inverse() * (other.global_position - global_position)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-local.x, -local.z) + offset, minf(delta * 7.0, 1.0))

func get_expression_context() -> Dictionary:
	var context := {"active": controller.is_active() and visible, "dead": false, "health": current_health / maximum_health,
		"intent": status_code if status_code.begins_with("play_") else "flee" if _recovering else "alert" if is_instance_valid(_enemy) else "rest",
		"friendly_near": not is_instance_valid(_enemy), "sated": true}
	if _play_session != null: _play_session.expression(self, context)
	return context

func _set_status(code: String) -> void:
	if ACTIVITY_KEYS.has(code):
		status_code = code
		var key: String = _play_session.description_key(self) if _play_session != null and code.begins_with("play_") else ""
		status = Text.text(ACTIVITY_KEYS[code] if key.is_empty() else key)
	else:
		super._set_status(code)

func _exit_tree() -> void:
	_stop_play("removed")
	if is_instance_valid(controller) and is_instance_valid(controller.player) and controller.player.has_signal("creature_attacked") and controller.player.creature_attacked.is_connected(_player_attacked):
		controller.player.creature_attacked.disconnect(_player_attacked)
