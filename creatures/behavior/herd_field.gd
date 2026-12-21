extends RefCounted
## Only query the near field when the traveller asks to signal. Never place
## resources or set needs directly. The normal family and feeding AI decide.
const Space = preload("res://world/surface/gameplay_space.gd")
const Shore = preload("res://creatures/ai/shore_water_search.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")

static func visible(actor: CharacterBody3D, other: CharacterBody3D, reach: float) -> bool:
	if not is_instance_valid(other) or not other.is_inside_tree() or other.is_queued_for_deletion() \
		or other.is_dead or not other.is_physics_processing() or actor.get_world_3d() != other.get_world_3d(): return false
	if actor.global_position.distance_squared_to(other.global_position) > reach * reach: return false
	return Steering.clear_sight(actor,other)

static func acceptable(a: CharacterBody3D) -> bool:
	var social := a.get_node_or_null("SocialBehavior")
	if social == null: return false
	var entry: Dictionary = social.entry()
	return not entry.is_empty() and not entry.get("player_harmed",false) and entry.get("relation") != "hostile"

static func stop(actor: CharacterBody3D, lead: CharacterBody3D) -> Dictionary:
	var origin := actor.global_position
	var floor := Space.floor_hit(actor,origin,0.65,1.35)
	if floor.is_empty() or floor.normal.dot(actor.up_direction) < 0.90: return {}
	if absf((origin-floor.position).dot(actor.up_direction)) > 0.52: return {}
	var point: Vector3 = floor.position
	var provider: Node = lead.water_provider
	if is_instance_valid(provider):
		if Shore.dry_floor(lead,provider,point).is_empty(): return {}
	else:
		if not Space.dry(actor,point): return {}
	# At the bank itself. Require both a submerged bed and a clear line for
	# the muzzle, with the same freshwater rules used by the drink action.
	if is_instance_valid(provider):
		var basis := Space.frame(actor,point)
		for i in 12:
			var probe := point + basis * Vector3.RIGHT.rotated(Vector3.UP,i*TAU/12.0)*2.65
			var sample := Shore.freshwater(provider,probe)
			if sample.is_empty(): continue
			var water: Vector3 = sample.point
			var rise := (point-water).dot(actor.up_direction)
			if rise < 0.15 or rise > 1.15: continue
			if not Shore.valid_source(lead,provider,{"water":water,"bank":point}): continue
			if not Shore.visible(actor,point+actor.up_direction*0.65,water+actor.up_direction*0.12): continue
			return {"point":point,"kind":"water","water":water}
	for group: StringName in [&"wildlife_plant_food",&"wildlife_rest_site"]:
		var near: Node3D
		var distance := 4.0
		for site: Node3D in actor.get_tree().get_nodes_in_group(group):
			if site.is_queued_for_deletion() or site.get_world_3d()!=actor.get_world_3d(): continue
			if group == &"wildlife_plant_food" and not site.has_food_available(): continue
			var gap := site.global_position.distance_to(point)
			if gap >= distance or not Space.ground_ready(actor,site.global_position): continue
			if not Shore.visible(actor,point+actor.up_direction*0.8,site.global_position+actor.up_direction*0.62): continue
			near = site
			distance = gap
		if near != null:
			return {"point":near.global_position,"kind":"food" if group==&"wildlife_plant_food" else "rest"}
	# A temporary bivouac needs room on all sides. This is just a location
	# on the existing route, never another settlement or a persistent object.
	var axes := Space.frame(actor, point)
	for side: Vector3 in [axes.x,-axes.x,axes.z,-axes.z]:
		var edge := point + side * 1.45
		var hit := Shore.dry_floor(lead,provider,edge) if is_instance_valid(provider) else Space.floor_hit(actor,edge)
		if hit.is_empty() or hit.normal.dot(actor.up_direction)<0.89 or absf((point-hit.position).dot(actor.up_direction))>0.48: return {}
		if not is_instance_valid(provider) and not Space.dry(actor,hit.position): return {}
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = CylinderShape3D.new()
	query.shape.radius = 1.55
	query.shape.height = 1.25
	query.transform = Transform3D(axes,point + axes.y*0.90)
	query.collision_mask = 2
	query.exclude = [actor.get_rid()]
	if not actor.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty(): return {}
	return {"point":point,"kind":"rest"}

# A warning must have a witness and a real escape lane. An idle predator
# or a fight started by the player cannot be farmed for field notes.
static func danger(actors: Array[CharacterBody3D], actor: CharacterBody3D, party: Array[CharacterBody3D]) -> CharacterBody3D:
	for hunter in actors:
		if not is_instance_valid(hunter) or hunter.ecological_role != "predator": continue
		if hunter._threat_timer > 0.0 or hunter._repelled > 0.0 or hunter._intent not in ["hunt","alert","chase"]: continue
		if not visible(actor,hunter,12.0): continue
		for a in party:
			if not is_instance_valid(a) or a.is_dead: continue
			if hunter.global_position.distance_to(a.global_position) > 9.0: continue
			if hunter._hunt_target != a and (a._intent != "flee" or a._target != hunter): continue
			if Steering.clear_sight(a,hunter): return hunter
	return null
