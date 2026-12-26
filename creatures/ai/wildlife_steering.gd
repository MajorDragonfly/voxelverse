extends RefCounted
## Bounded local steering against the actual streamed collision geometry.
## No terrain generation, global navigation mesh, or teleport is performed here.
const Space = preload("res://world/surface/gameplay_space.gd")

static func ground(actor: CharacterBody3D, point: Vector3) -> Dictionary:
	return Space.floor_hit(actor, point, 0.85, 2.0)

static func clear_sight(actor: CharacterBody3D, target: Node3D, extra_exclude: CollisionObject3D = null) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return false
	return clear_point(actor, target.global_position, target, extra_exclude)

static func clear_point(actor: CharacterBody3D, point: Vector3, target: Node3D = null, extra_exclude: CollisionObject3D = null) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(actor.global_position + Space.up(actor, actor.global_position) * 0.65, point + Space.up(actor, point) * 0.65, 1 | 2)
	var excluded: Array[RID] = [actor.get_rid()]
	if target is CollisionObject3D:
		excluded.append(target.get_rid())
	if is_instance_valid(extra_exclude) and extra_exclude != actor and extra_exclude != target:
		excluded.append(extra_exclude.get_rid())
	ray.exclude = excluded
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

static func safe_direction(actor: CharacterBody3D, direction: Vector3, step_height: float, distance: float = 1.1) -> bool:
	var point: Vector3 = actor.global_position + direction * distance
	var floor_hit: Dictionary = ground(actor, point)
	var up: Vector3 = Space.up(actor, point)
	if floor_hit.is_empty() or floor_hit["normal"].dot(up) < 0.70:
		return false
	var difference: float = (Vector3(floor_hit["position"]) - actor.global_position).dot(actor.up_direction)
	if difference > step_height + 0.04 or difference < -0.78:
		return false
	if not Space.dry(actor, floor_hit["position"]):
		return false
	var motion: Vector3 = direction * distance
	if not actor.test_move(actor.global_transform, motion):
		return true
	# A step is allowed only when the whole body can rise, move forward and
	# land again. A low ceiling must not be bypassed by the raised sweep.
	var rise: Vector3 = actor.up_direction * step_height
	var raised: Transform3D = actor.global_transform.translated(rise)
	return not actor.test_move(actor.global_transform, rise) and not actor.test_move(raised, motion) and actor.test_move(raised.translated(motion), -actor.up_direction * (step_height + 0.12))

static func choose(actor: CharacterBody3D, desired: Vector3, step_height: float, side: float, distance: float = 1.1) -> Vector3:
	if desired.length_squared() < 0.001:
		return Vector3.ZERO
	var forward: Vector3 = desired.slide(actor.up_direction).normalized()
	# The seeded side stays stable across frames, avoiding left/right jitter
	# while following the edge of a tree or short wall.
	for angle in [0.0, side * 0.40, side * 0.80, side * 1.20, side * 1.60, -side * 0.80, -side * 1.20, -side * 1.60]:
		var direction: Vector3 = forward.rotated(actor.up_direction, angle)
		if safe_direction(actor, direction, step_height, distance):
			return direction
	return Vector3.ZERO

# Keep the collision-tested heading. Blending two safe vectors can cut a corner
# through a rock, so ease stride length and turn on the spot for sharp reversals.
static func stride(previous: float, goal: float, facing: Vector3, heading: Vector3, delta: float, urgent: bool = false) -> float:
	if heading.is_zero_approx() or goal <= 0.0: return 0.0
	var alignment := clampf(facing.dot(heading), -1.0, 1.0)
	var limit := lerpf(0.13 if urgent else 0.035, 1.0, smoothstep(-0.88, 0.68, alignment))
	var acceleration := 16.0 if urgent else 8.5
	return minf(goal * limit, move_toward(previous, goal, acceleration * delta))
