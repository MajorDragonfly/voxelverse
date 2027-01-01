extends CharacterBody3D

signal audio_event(event: StringName)

const SpeciesFactory = preload(
	"res://creatures/wildlife/species_assembly_factory_v7.gd"
)
const RuntimePreview = preload(
	"res://creatures/runtime/creature_runtime_preview.gd"
)
const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
const PartLibrary = preload("res://creatures/editor/creature_part_library.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const RANKS := {
	"young": {"size_factor": 0.39, "health": 1.0, "power": 1.0},
	"alpha": {"size_factor": 1.14, "health": 2.0, "power": 1.35},
	"beast": {"size_factor": 3.35, "health": 6.0, "power": 2.2}
}
var wild_rank := ""
var wild_origin: Dictionary = {}
var supplied_identity: Dictionary = {}
var frozen_blueprint: Dictionary = {}

@export var species_seed: int = 1
@export var individual_seed: int = 1
@export var region_coordinates: Vector2i = Vector2i.ZERO
@export var requested_role: String = "auto"
var habitat_cell: String = ""
var catalog_species: Dictionary = {}
@export_range(0.5, 8.0, 0.1) var base_move_speed: float = 1.7
@export_range(0.5, 12.0, 0.5) var gravity_strength: float = 18.0
@export_range(0.1, 1.0, 0.05) var visual_scale_min: float = 0.42
@export_range(0.1, 1.2, 0.05) var visual_scale_max: float = 0.72
# A single terrain terrace rises 0.50 m. Leave a small sweep margin for
# the capsule edge on a curved floor. Steering and motion share this limit.
@export_range(0.1, 0.8, 0.01) var maximum_step_height: float = 0.52

@export_category("Behaviour")
@export_range(0.5, 4.0, 0.1) var predator_attack_distance: float = 1.55
@export_range(0.2, 5.0, 0.1) var predator_attack_cooldown: float = 1.35
@export_range(0.0, 50.0, 0.5) var predator_attack_damage: float = 7.0
@export_range(1.0, 12.0, 0.5) var threat_memory_seconds: float = 6.0

@export_category("Combat / Carcass")
@export_range(0.1, 2.0, 0.05) var health_stat_multiplier: float = 0.58
@export_range(5.0, 100.0, 1.0) var carcass_bite_nutrition: float = 18.0

var blueprint: Dictionary = {}
var _campaign_identity: Dictionary = {}
var ecological_role: String = "forager"
var maximum_health: float = 40.0
var current_health: float = 40.0
var is_dead: bool = false
var carcass_food_remaining: float = 0.0

var _visual_root: Node3D
var _preview: Node3D
var _player: Node3D
var _threat: Node3D
var _random := RandomNumberGenerator.new()
var _wander_direction := Vector3.ZERO
var _decision_timer: float = 0.0
var _move_speed: float = 1.7
var _attack_timer: float = 0.0
var _threat_timer: float = 0.0


func configure(
	new_species_seed: int,
	new_individual_seed: int,
	new_region_coordinates: Vector2i = Vector2i.ZERO,
	new_role: String = "auto",
	new_habitat_cell: String = "",
	new_catalog_species: Dictionary = {}
) -> void:
	species_seed = new_species_seed
	individual_seed = new_individual_seed
	region_coordinates = new_region_coordinates
	requested_role = new_role
	habitat_cell = new_habitat_cell
	catalog_species = new_catalog_species.duplicate(true)


func _ready() -> void:
	add_to_group(&"wildlife")
	add_to_group(&"streamed_fauna")
	floor_snap_length = maximum_step_height + 0.10
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	_random.seed = individual_seed * 97_409 + species_seed
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	Space.orient(self)
	if not catalog_species.is_empty() or not wild_rank.is_empty():
		var collider := get_node("CollisionShape3D") as CollisionShape3D
		var geometry: Dictionary = collision_geometry(catalog_species if wild_rank.is_empty() else {"visual_scale": RANKS[wild_rank].size_factor})
		var shape := CapsuleShape3D.new()
		shape.radius = geometry.radius
		shape.height = geometry.height
		collider.shape = shape
		collider.position.y = geometry.center
		if not wild_rank.is_empty():
			# Scale melee reach from the skin of the enlarged body, not its axis.
			predator_attack_distance += shape.radius - 0.34
	_build_species()
	_campaign_identity = _create_campaign_identity()
	var social := preload("res://creatures/behavior/creature_social_component.gd").new()
	social.name = "SocialBehavior"
	add_child(social)
	var expression := preload("res://creatures/behavior/creature_expression_driver.gd").new()
	expression.name = "ExpressionBehavior"
	add_child(expression)
	_choose_wander_state()


static func collision_geometry(species: Dictionary = {}) -> Dictionary:
	# The spawner and the live actor must test the same physical body.
	if species.is_empty(): return {"radius": 0.34, "height": 1.15, "center": 0.56}
	var size: float = species["visual_scale"]
	var height: float = maxf(1.15, size * 1.95)
	return {"radius": maxf(0.34, size * 0.72), "height": height, "center": height * 0.5}


static func individual_size(species: int, individual: int, catalog: Dictionary, rank: String, low := 0.42, high := 0.72) -> float:
	if not rank.is_empty(): return RANKS[rank].size_factor
	if not catalog.is_empty(): return float(catalog.visual_scale)
	var rng := RandomNumberGenerator.new()
	rng.seed = individual + species * 31
	return rng.randf_range(low, high)


# Neither the planet nor the rank may mutate the archived species. Both
# participate in the runtime cache key, including worker-prepared skins.
static func visual_design(design: Dictionary, rank: String, origin: Dictionary = {}) -> Dictionary:
	var ranked: bool = rank in ["alpha", "beast"] and design.get("_wild_rank") != rank
	if not ranked and origin.is_empty(): return design
	var copy := design.duplicate()
	if ranked: copy["_wild_rank"] = rank
	if not origin.is_empty(): copy["_wild_origin"] = origin
	return copy


# Both sides of the simulation boundary use one frozen design and the same
# full runtime mesh, coat, sockets, articulated limbs and sole clearance.
static func build_visual(parent: Node3D, design: Dictionary, rank: String, size: float, floor_offset: float, prepared: Node3D = null) -> Node3D:
	var visual := Node3D.new()
	visual.name = "SpeciesVisual"
	parent.add_child(visual)
	var model: Node3D = prepared if prepared != null else RuntimePreview.new()
	model.name = "ModularWildlifeCreature"
	model.scale = Vector3.ONE * size
	model.position = Vector3(0, 0.72 * size, 0)
	model.blueprint = visual_design(design, rank)
	model.juvenile = rank == "young"
	model.build_part_pickers = false
	visual.add_child(model)
	if model.has_meta("ground_y"):
		model.position.y = floor_offset - float(model.get_meta("ground_y")) * size + 0.015
	model.set_motion("idle")
	return visual


func _build_species() -> void:
	if not frozen_blueprint.is_empty():
		blueprint = frozen_blueprint.duplicate(true)
	elif catalog_species.is_empty():
		blueprint = SpeciesFactory.create_species(species_seed, region_coordinates, requested_role)
	else:
		blueprint = preload("res://world/fauna/domestication/domestication_contract.gd").decode(catalog_species["blueprint"])
	ecological_role = SpeciesFactory.get_role(blueprint)
	add_to_group(StringName("wildlife_%s" % ecological_role))
	if not wild_rank.is_empty():
		predator_attack_damage *= RANKS[wild_rank].power
	if _visual_root == null:
		var size := individual_size(species_seed, individual_seed, catalog_species, wild_rank, visual_scale_min, visual_scale_max)
		var collision_floor := 0.0
		var collider := get_node_or_null("CollisionShape3D") as CollisionShape3D
		if collider != null and collider.shape is CapsuleShape3D:
			collision_floor = collider.position.y - collider.shape.height * 0.5
		_visual_root = build_visual(self, visual_design(blueprint, wild_rank, wild_origin), wild_rank, size, collision_floor)
	else:
		# Keep the already visible limbs, stride clock and facing on admission.
		_visual_root.reparent(self, false)
	_preview = _visual_root.get_node("ModularWildlifeCreature")
	_preview.set_process(true)
	_disable_collisions(_preview)
	var stats: Dictionary = Blueprint.calculate_stats(blueprint)
	_move_speed = clampf(
		base_move_speed + float(stats.get("speed", 5.0)) * 0.17,
		0.9,
		4.4
	)
	maximum_health = clampf(
		float(stats.get("health", 75.0)) * health_stat_multiplier,
		20.0,
		180.0
	)
	if not wild_rank.is_empty():
		maximum_health *= RANKS[wild_rank].health
		if wild_rank == "beast": _move_speed *= 0.62
	current_health = maximum_health
	if not catalog_species.is_empty():
		_move_speed = float(catalog_species["domestication"]["movement_speed"])
		return
	match ecological_role:
		"predator": _move_speed *= 1.15
		"grazer": _move_speed *= 0.90
		"climber": maximum_step_height = 0.56
		"swimmer": _move_speed *= 1.05


func _movement_speed(_delta: float) -> float:
	return _move_speed


func _physics_process(delta: float) -> void:
	Space.orient(self)
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_threat_timer = maxf(_threat_timer - delta, 0.0)
	if is_dead:
		if _preview != null and str(_preview.get("motion_mode")) != "edit":
			_preview.call("set_motion", "edit")
		_process_carcass(delta)
		return
	_decision_timer -= delta
	if _decision_timer <= 0.0:
		_choose_wander_state()
	_update_role_direction()
	var travel_speed := _movement_speed(delta)
	var desired: Vector3 = _wander_direction.slide(up_direction) * travel_speed
	if travel_speed > _move_speed and _visual_root != null:
		# On a sudden reversal, turn first instead of sprinting backwards.
		var alignment := -_visual_root.global_basis.z.dot(_wander_direction)
		desired *= lerpf(0.18, 1.0, smoothstep(-0.65, 0.8, alignment))
	velocity = desired + up_direction * velocity.dot(up_direction)
	var grounded_before_move: bool = is_on_floor()
	if grounded_before_move:
		velocity = desired
	else:
		velocity -= up_direction * gravity_strength * delta
	if grounded_before_move:
		_attempt_step_up(delta)
	move_and_slide()
	# Drive the existing continuous gait from actual travel along the surface.
	# A blocked body must not keep running against a wall.
	var speed := get_real_velocity().slide(up_direction).length()
	var pose := "idle"
	if speed > 0.15:
		pose = "run" if travel_speed > _move_speed * 1.07 and speed > _move_speed else "walk"
	if _preview != null and str(_preview.get("motion_mode")) != pose:
		_preview.call("set_motion", pose)
	if _preview != null:
		_preview.call("set_locomotion_speed", speed, maxf(_move_speed, travel_speed))
	if is_on_floor():
		apply_floor_snap()
	if _visual_root != null and _wander_direction.length_squared() > 0.01:
		var local_direction: Vector3 = global_basis.inverse() * _wander_direction
		var target_yaw: float = atan2(-local_direction.x, -local_direction.z)
		_visual_root.rotation.y = lerp_angle(
			_visual_root.rotation.y,
			target_yaw,
			1.0 - exp(-(9.0 if travel_speed > _move_speed else 4.5) * delta)
		)
	if get_slide_collision_count() > 0 and is_on_floor():
		_wander_direction = _wander_direction.rotated(
			up_direction,
			_random.randf_range(0.7, 2.2)
		)


func interact(actor: Node) -> void:
	if actor == null:
		return
	if is_dead:
		_try_feed_actor_from_carcass(actor)
		return
	if actor.has_method("can_perform_action"):
		if not bool(actor.call("can_perform_action", &"socialize")):
			return
	var social: Node = get_node("SocialBehavior")
	if social.entry().get("relation", "wild") == "ally":
		var response: Dictionary = social.greet(actor)
		_show_actor_message(actor, response["message"])
		return
	var key_hints = preload("res://core/input_preferences.gd")
	_show_actor_message(actor, tr("SCAN_INTERACT_HINT") % key_hints.binding_label("inspection_mode"))


func react_expression(event: String) -> void:
	var expression: Node = get_node_or_null("ExpressionBehavior")
	if expression != null: expression.react(event)


func get_expression_context() -> Dictionary:
	var social: Node = get_node_or_null("SocialBehavior")
	var presentation: Dictionary = social.expression_context(_player) if social != null and social.has_method("expression_context") else {}
	var attention: bool = presentation.get("attention", false)
	var near: bool = presentation.get("friendly_near", false)
	var target: Node3D = presentation.get("target")
	if _threat_timer > 0.0 and is_instance_valid(_threat): target = _threat
	var yaw: float = 0.0
	if is_instance_valid(target):
		var offset: Vector3 = _visual_root.global_basis.inverse() * (target.global_position - global_position)
		yaw = atan2(-offset.x, -offset.z)
	return {"active": true, "dead": is_dead, "health": get_health_ratio(),
		"intent": "wander" if _wander_direction.length_squared() > 0.01 else "rest",
		"threat": _threat_timer > 0.0, "attention": attention,
		"friendly_near": near, "look_yaw": yaw}


func receive_creature_attack(damage: float, attacker: Node = null) -> void:
	if is_dead or damage <= 0.0:
		return
	if attacker != null and attacker.is_in_group(&"player") and get_node("/root/GameState").current_phase == 0:
		get_node("SocialBehavior").receive_player_attack(damage, attacker)
		return
	if attacker != null:
		_threat = attacker as Node3D
		_threat_timer = threat_memory_seconds
	current_health = maxf(current_health - damage, 0.0)
	react_expression("hurt")
	if attacker != null:
		_show_actor_message(
			attacker,
			tr("ENCOUNTER_HIT") % [
				roundi(damage),
				roundi(current_health),
				roundi(maximum_health),
			]
		)
	if current_health <= 0.0:
		_die(attacker)
	if has_node("SocialBehavior"):
		get_node("SocialBehavior").record_external_damage(attacker)


func get_health_ratio() -> float:
	return current_health / maxf(maximum_health, 0.001)


func _update_role_direction() -> void:
	if has_node("SocialBehavior") and get_node("SocialBehavior").controls_movement():
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
	if _threat_timer > 0.0 and _threat != null and is_instance_valid(_threat):
		var threat_delta: Vector3 = _threat.global_position - global_position
		threat_delta = threat_delta.slide(up_direction)
		if threat_delta.length_squared() > 0.01:
			if ecological_role == "predator":
				_wander_direction = threat_delta.normalized()
				if threat_delta.length() <= predator_attack_distance:
					_try_predator_attack(_threat)
			else:
				_wander_direction = -threat_delta.normalized()
		return
	if _player == null or not is_instance_valid(_player):
		return
	var to_player: Vector3 = _player.global_position - global_position
	to_player = to_player.slide(up_direction)
	var distance: float = to_player.length()
	if distance <= 0.01:
		return
	if ecological_role == "predator" and distance < 13.0:
		_wander_direction = to_player.normalized()
		if distance <= predator_attack_distance:
			_try_predator_attack(_player)
	elif ecological_role in ["grazer", "forager"] and distance < 6.0:
		_wander_direction = -to_player.normalized()


func _try_predator_attack(target: Node) -> void:
	if target != null and target.is_in_group(&"player") and get_node("/root/GameState").current_phase != 0:
		return
	if _attack_timer > 0.0 or target == null:
		return
	if not target.has_method("receive_damage"):
		return
	_attack_timer = predator_attack_cooldown
	target.call("receive_damage", predator_attack_damage)
	if is_instance_valid(_preview): _preview.play_part_action("bite")
	_show_actor_message(
		target,
		tr("ENCOUNTER_ATTACKED") % roundi(predator_attack_damage)
	)


func _die(killer: Node = null) -> void:
	if is_dead:
		return
	is_dead = true
	if is_instance_valid(_preview): _preview.reset_part_actions()
	current_health = 0.0
	velocity = Vector3.ZERO
	carcass_food_remaining = clampf(maximum_health * 0.55, 20.0, 90.0)
	_wander_direction = Vector3.ZERO
	_register_ecology_death()
	if killer != null:
		_show_actor_message(killer, tr("ENCOUNTER_VICTORY"))


func _process_carcass(delta: float) -> void:
	velocity = up_direction * (0.0 if is_on_floor() else velocity.dot(up_direction) - gravity_strength * delta)
	move_and_slide()
	if _visual_root != null:
		_visual_root.rotation.z = lerp_angle(
			_visual_root.rotation.z,
			deg_to_rad(72.0),
			clampf(delta * 3.5, 0.0, 1.0)
		)


func _try_feed_actor_from_carcass(actor: Node) -> void:
	if actor is Node3D and global_position.distance_to(actor.global_position) > 3.6:
		_show_actor_message(actor, "Zum Fressen näher herangehen.")
		return
	if carcass_food_remaining <= 0.01:
		queue_free()
		return
	if not actor.has_method("consume_food"):
		return
	var serving: float = minf(carcass_bite_nutrition, carcass_food_remaining)
	var before_actor: Dictionary = actor.export_runtime_state() if actor.has_method("export_runtime_state") else {}
	var consumed: bool = bool(actor.call("consume_food", "meat", serving))
	if not consumed:
		return
	carcass_food_remaining = maxf(carcass_food_remaining - serving, 0.0)
	if has_node("SocialBehavior") and get_node("/root/GameState").current_phase == 0 and not get_node("SocialBehavior").store_carcass():
		carcass_food_remaining += serving
		if not before_actor.is_empty():
			actor.import_runtime_state(before_actor)
		_show_actor_message(actor, "Speichern fehlgeschlagen. Nahrung wurde zurückgesetzt.")
		return
	if carcass_food_remaining <= 0.01:
		_show_actor_message(actor, tr("MEAL_FINISHED"))
		queue_free()
	else:
		_show_actor_message(
			actor,
			tr("MEAL_REMAINDER") % roundi(carcass_food_remaining)
		)


func _register_ecology_death() -> void:
	var radial_ecology: Node = get_tree().get_first_node_in_group(&"campaign_surface_ecology")
	if radial_ecology != null:
		radial_ecology.died(global_position, species_seed, carcass_food_remaining)
		return
	var simulation := get_tree().get_first_node_in_group(&"region_background_simulation")
	if simulation == null:
		return
	if simulation.has_method("register_wildlife_loss"):
		simulation.call(
			"register_wildlife_loss",
			region_coordinates,
			species_seed,
			1.0
		)
	if simulation.has_method("register_carcass_addition"):
		simulation.call(
			"register_carcass_addition",
			region_coordinates,
			clampf(carcass_food_remaining / 160.0, 0.02, 0.35)
		)


func _choose_wander_state() -> void:
	_decision_timer = _random.randf_range(2.0, 5.5)
	var idle_chance: float = 0.24
	if ecological_role == "predator":
		idle_chance = 0.10
	elif ecological_role == "grazer":
		idle_chance = 0.34
	if _random.randf() < idle_chance:
		_wander_direction = Vector3.ZERO
		return
	var angle: float = _random.randf_range(0.0, TAU)
	_wander_direction = global_basis * Vector3(cos(angle), 0.0, sin(angle))


func _attempt_step_up(delta: float) -> bool:
	return Space.step(self, velocity.slide(up_direction) * delta, maximum_step_height, 0.10)


func _show_actor_message(actor: Node, message: String) -> void:
	if actor != null and actor.has_method("show_gameplay_message"):
		actor.call("show_gameplay_message", message)


func _disable_collisions(root: Node) -> void:
	var collision_object := root as CollisionObject3D
	if collision_object != null:
		collision_object.collision_layer = 0
		collision_object.collision_mask = 0
		collision_object.input_ray_pickable = false
	for child in root.get_children():
		_disable_collisions(child)


func get_campaign_identity() -> Dictionary:
	return _campaign_identity.duplicate(true)


func _create_campaign_identity() -> Dictionary:
	if not supplied_identity.is_empty(): return supplied_identity.duplicate(true)
	var state := get_node_or_null("/root/GameState")
	if state == null:
		return {}
	var campaign = state.get("campaign")
	var body: Dictionary = state.call("get_current_body")
	var region: String = campaign.region_id(body["id"], region_coordinates)
	return {"object_id": campaign.object_id(region, "wildlife:%d:%d" % [species_seed, individual_seed] if habitat_cell.is_empty() else "habitat:" + habitat_cell),
		"species_id": campaign.species_id(body["id"], species_seed), "body_id": body["id"], "region_id": region,
		"habitat_cell": habitat_cell, "species_seed": species_seed,
		"design_ref": {"design_id": blueprint.get("design_id", ""), "revision": 0}}
