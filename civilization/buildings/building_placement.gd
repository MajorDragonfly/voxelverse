extends RefCounted
## Model-space aids for editing a single merged voxel mesh. No physics bodies,
## world state, settlement slots or per-part scene nodes.
const Parts = preload("res://civilization/buildings/building_part_library.gd")


static func pick(blueprint: Dictionary, camera: Camera3D, pixel: Vector2) -> Dictionary:
	var origin: Vector3 = camera.project_ray_origin(pixel)
	var direction: Vector3 = camera.project_ray_normal(pixel)
	var nearest := INF
	var hit := {}
	var defs: Dictionary = Parts._catalogue()
	for i in blueprint.parts.size():
		var part: Dictionary = blueprint.parts[i]
		var basis := Basis.from_euler(part.rotation * PI / 180.0) * Basis.from_scale(part.scale)
		var transform := Transform3D(basis, part.position)
		var inverse := transform.affine_inverse()
		var start: Vector3 = inverse * origin
		var ray: Vector3 = inverse.basis * direction
		for box: Dictionary in defs.get(part.part_id, {}).get("geometry", []):
			var bounds := AABB(box.position - box.size * .5, box.size)
			var local: Variant = bounds.intersects_ray(start, ray)
			if local == null: continue
			var point: Vector3 = transform * Vector3(local)
			var distance := origin.distance_squared_to(point)
			if distance < nearest:
				nearest = distance
				var relative: Vector3 = Vector3(local) - bounds.get_center()
				var axis: int = (relative.abs() - bounds.size * .5).max_axis_index()
				var normal := Vector3.ZERO
				normal[axis] = signf(relative[axis])
				hit = {"index": i, "point": point, "normal": (inverse.basis.transposed() * normal).normalized()}
	return hit


static func suggest(blueprint: Dictionary, selected: int, id: String) -> Dictionary:
	var defs: Dictionary = Parts._catalogue()
	var category: String = defs[id].category
	var main: Dictionary = {}
	var blocks := AABB()
	# Choose the selected volume for an annex. Decorations never shift the
	# doorway forward or lift the next roof above an existing chimney.
	for index in blueprint.parts.size():
		var part: Dictionary = blueprint.parts[index]
		if defs.get(part.part_id, {}).get("category") == Parts.CATEGORY_BLOCK:
			var transform := Transform3D(Basis.from_euler(part.rotation * PI / 180.0), part.position)
			var box: AABB = transform * _bounds(defs[part.part_id], part.scale)
			blocks = blocks.merge(box) if blocks.has_volume() else box
		if defs.get(part.part_id, {}).get("category") not in [Parts.CATEGORY_MASS, Parts.CATEGORY_TOWER]:
			continue
		if main.is_empty() or index == selected: main = part
	var result := {"position": Vector3.ZERO, "rotation": Vector3.ZERO}
	var bounds: AABB
	if main.is_empty():
		if not blocks.has_volume(): return result
		var pivot := Vector3(blocks.get_center().x, blocks.position.y, blocks.get_center().z)
		main = {"position": pivot, "rotation": Vector3.ZERO}
		bounds = AABB(blocks.position - pivot, blocks.size)
	else:
		bounds = _bounds(defs[main.part_id], main.scale)
	var front: float = bounds.position.z
	var height: float = bounds.end.y
	var at := Vector3.ZERO
	match category:
		Parts.CATEGORY_MASS, Parts.CATEGORY_TOWER:
			at.x = bounds.end.x - _bounds(defs[id], Vector3.ONE).position.x
		Parts.CATEGORY_ROOF:
			at.y = height
		Parts.CATEGORY_OPENING:
			at.z = front
			if id.begins_with("opening_window"):
				at.y = height * .54
				at.x = bounds.size.x * .27
		Parts.CATEGORY_BALCONY:
			at = Vector3(0, height * .54, front + .05)
		_:
			at.z = front
			match id:
				"utility_chimney": at = Vector3(bounds.size.x * .26, maxf(0, height - 1.15), .42)
				"utility_water_tank", "utility_antenna": at = Vector3(0, height, 0)
				"utility_workbench": at.z -= .45
				"utility_hearth": at.z -= .64
				"decor_crate": at.z -= .36
				"decor_planter": at.y = height * .31
				"decor_lantern": at = Vector3(.84, height * .68, front)
				"decor_sign": at.y = maxf(0, height - 1.15)
				"decor_awning": at.y = height * .79
				"decor_banner": at.y = height * .3
				"support_column_stone", "support_buttress": at.x = bounds.size.x * .41
				"support_pier": at.z += .06
	result.position = main.position + Basis.from_euler(main.rotation * PI / 180.0) * at
	result.rotation = main.rotation
	return result


static func _bounds(definition: Dictionary, scale: Vector3) -> AABB:
	# The main wall surface, excluding the broader stone plinth.
	var box: Dictionary = definition.geometry[0]
	var size: Vector3 = box.size * scale
	var bounds := AABB(box.position * scale - size * .5, size)
	if definition.category == Parts.CATEGORY_TOWER:
		for item: Dictionary in definition.geometry:
			bounds = bounds.merge(AABB((item.position - item.size * .5) * scale, item.size * scale))
	return bounds
