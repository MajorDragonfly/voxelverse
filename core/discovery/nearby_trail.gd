extends RefCounted
## Pure queries over loaded objects. Finding a scent never scans or consumes it.
static func eligible(candidate: Node3D, group: String, progression: Node, state: Node) -> bool:
	if not is_instance_valid(candidate) or candidate.is_queued_for_deletion() or not candidate.is_inside_tree() or not candidate.is_visible_in_tree(): return false
	if group == "wildlife_nest":
		var id := str(candidate.colony.get("id", ""))
		if id.is_empty(): return false
		return not progression.has_nest_scan(id, str(state.get_current_body_record().get("id", "")), state.get_world_seed())
	return candidate.has_method("has_food_available") and candidate.has_food_available()

static func nearest(origin: Node3D, group: String, progression: Node, reach: float, skip: Dictionary = {}, accept := Callable()) -> Node3D:
	var best := reach * reach
	var choice: Node3D
	var filtered: Array[Dictionary] = []
	var needs_filter := accept.is_valid()
	var state := origin.get_node("/root/GameState")
	for candidate: Node in origin.get_tree().get_nodes_in_group(group):
		if not candidate is Node3D or skip.has(candidate.get_instance_id()): continue
		var distance := origin.global_position.distance_squared_to(candidate.global_position)
		if distance > best or candidate.get_world_3d() != origin.get_world_3d(): continue
		if not eligible(candidate, group, progression, state): continue
		if needs_filter:
			filtered.append({"point": candidate, "distance": distance, "order": filtered.size()})
		else:
			best = distance
			choice = candidate
	if not needs_filter: return choice
	# Try the closest candidate first, so an open route costs only one sight
	# check. Equal distances keep the original last-in-group preference.
	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.order > b.order if a.distance == b.distance else a.distance < b.distance)
	for item in filtered:
		if accept.call(item.point): return item.point
	return null
