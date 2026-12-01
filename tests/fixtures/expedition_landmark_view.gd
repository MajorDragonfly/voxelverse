extends RefCounted
## Inspect the original campaign geometry from the player's current position.
const Space = preload("res://world/surface/gameplay_space.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const TREES := ["ancient_oak_v2", "tall_pine_v2"]
const LOCAL_RADIUS := 24.0
const VIEW_RADIUS := 45.0

static func trees(scene: Node3D) -> Dictionary:
	var found: Array[Dictionary] = []
	var nearest := -1.0
	var local_count := 0
	var rejected_ground := 0
	var rejected_buffer := 0
	# A separately traversed campaign published an oak 11.52 m east of the
	# waypoint in its distant mesh. Compare with the real near placements.
	var oracle: Dictionary = Cube.address(scene.player.location().body_id, 0, 0.00015478996062, -0.88000755188140)
	oracle.height = scene.terrain.surface.sample(oracle).height
	var measured_oak: Vector3 = scene.adapter.to_local(oracle)
	var oak_error := -1.0
	for patch: Dictionary in scene.flora.patches.values():
		# Active detailed patches own the game's near meshes and colliders.
		# Retirement and the complementary distant impostors do not count.
		if float(patch.get("coverage", 1.0)) < 1.0 or not patch.node.is_visible_in_tree(): continue
		for visual: MultiMeshInstance3D in patch.node.get_children():
			var asset: String = visual.get_meta("asset", "")
			var mesh := visual.multimesh
			if asset not in TREES or not visual.is_visible_in_tree() or mesh == null or mesh.mesh == null: continue
			var bounds := mesh.mesh.get_aabb()
			if bounds.size.y < 2.0: continue
			var buffer := mesh.buffer
			var count := mesh.instance_count if mesh.visible_instance_count < 0 else mesh.visible_instance_count
			# The dummy renderer does not read bulk uploads back via get_instance_transform().
			if buffer.size() != mesh.instance_count * 16:
				rejected_buffer += 1
				continue
			for index in range(count):
				var i := index * 16
				var origin := Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])
				var foot := visual.to_global(origin)
				var distance: float = scene.player.global_position.distance_to(foot)
				if nearest < 0.0 or distance < nearest: nearest = distance
				if distance > VIEW_RADIUS: continue
				if DisplayServer.get_name() != "headless" and not mesh.get_instance_transform(index).origin.is_equal_approx(origin):
					rejected_buffer += 1
					continue
				var address := Space.address(scene, foot)
				var ground: Dictionary = scene.terrain.surface.sample(address)
				if ground.water or absf(float(address.height) - float(ground.height)) > 0.7:
					rejected_ground += 1
					continue
				var axis := visual.global_basis * Vector3(buffer[i + 1], buffer[i + 5], buffer[i + 9])
				var canopy := foot + axis * (bounds.position.y + bounds.size.y * 0.55)
				found.append({"asset": asset, "foot": foot, "canopy": canopy, "distance": distance})
				if asset == "ancient_oak_v2":
					var error := foot.distance_to(measured_oak)
					if oak_error < 0.0 or error < oak_error: oak_error = error
				if distance <= LOCAL_RADIUS: local_count += 1
	return {"trees": found, "nearest_m": nearest, "within_24m": local_count,
		"within_45m": found.size(), "wrong_ground": rejected_ground, "wrong_buffer": rejected_buffer,
		"near_vs_measured_oak_m": oak_error}

static func look_into_woodland(player: CharacterBody3D, found: Array) -> void:
	var eye: Vector3 = player.camera_pivot.global_position
	var up := player.up_direction
	var best := Vector3.ZERO
	var best_count := 0
	var best_distance := INF
	# Turn the ordinary orbit towards a stand visible from this spot. A player
	# and all published trees retain their positions, scale, LOD and visibility.
	for anchor: Dictionary in found:
		var heading: Vector3 = (anchor.canopy - eye).slide(up).normalized()
		var count := 0
		var total := Vector3.ZERO
		for other: Dictionary in found:
			var towards: Vector3 = other.canopy - eye
			if heading.dot(towards.slide(up).normalized()) < 0.89: continue
			count += 1
			total += towards.normalized()
		if count > best_count or (count == best_count and anchor.distance < best_distance):
			best = total
			best_count = count
			best_distance = anchor.distance
	if not best.is_zero_approx(): turn_toward(player, eye + best)

static func turn_toward(player: CharacterBody3D, point: Vector3) -> void:
	var pivot: Node3D = player.camera_pivot
	var direction := pivot.global_position.direction_to(point)
	var up := player.up_direction
	var tangent := direction.slide(up).normalized()
	if tangent.is_zero_approx(): return
	var pitch := clampf(asin(clampf(direction.dot(up), -1.0, 1.0)),
		deg_to_rad(player.minimum_camera_angle), deg_to_rad(player.maximum_camera_angle))
	pivot.look_at(pivot.global_position + tangent * cos(pitch) + up * sin(pitch), up)

static func visible_trees(player: CharacterBody3D, found: Array) -> Array:
	var seen: Array = []
	var projected: Array[Vector2] = []
	var camera: Camera3D = player.camera
	if not camera.current or camera != camera.get_viewport().get_camera_3d(): return seen
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	for specimen: Dictionary in found:
		var canopy: Vector3 = specimen.canopy
		if not camera.is_position_in_frustum(canopy): continue
		var screen := camera.unproject_position(canopy) / size
		if not Rect2(0.06, 0.13, 0.68, 0.68).has_point(screen): continue
		if screen.x < 0.25 and screen.y > 0.61: continue # Creature objective card.
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, canopy, 1, [player.get_rid()])
		if not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): continue
		if projected.any(func(previous: Vector2) -> bool: return previous.distance_to(screen) < 0.04): continue
		projected.append(screen)
		seen.append({"asset": specimen.asset, "distance_m": snappedf(specimen.distance, 0.1),
			"screen": [snappedf(screen.x, 0.01), snappedf(screen.y, 0.01)]})
	return seen
