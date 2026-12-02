extends RefCounted
## Canonical corridor geometry and near contact only. Callers own live physics,
## paid receipts, movement, materials and saves; this module never moves actors.
const Home = preload("res://world/home_group/home_group_state.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const MAX_LENGTH: float = 12.0
const SECTION_LENGTH: float = 1.0
const HALF_WIDTH: float = 0.25
const HEIGHT: float = 0.15
const MAX_FACTOR: float = 1.20
const MAX_POINTS: int = 64
const EPSILON: float = 0.00001
const GROUND_SPACING: float = 0.1
const MAX_GROUND_POINTS: int = 184
const BOUNDARY_STEPS: int = 40

## All callbacks take canonical places. route returns the EXISTING navigation
## polyline; ground returns {position,loaded,dry,normal_dot}; safe_edge performs
## the existing live ground/capsule checks without repositioning an actor.
static func certify(data: Dictionary, route: Callable, ground: Callable, safe_edge: Callable) -> Dictionary:
	var anchor: Variant = data.get("anchor")
	var quarry: Dictionary = data.get("economy", {}).get("stations", {}).get("quarry", {})
	var source: Dictionary = data.get("deposits", {}).get("stone", {})
	if not anchor is Dictionary or not _place(anchor, anchor) or quarry.get("id", "") == "" or not _place(quarry.get("position"), anchor) or not _place(source.get("position"), anchor): return _failure("PATH_NEEDS_QUARRY")
	if Home.distance(quarry.position, source.position) > EPSILON: return _failure("PATH_NEEDS_QUARRY")
	if not route.is_valid() or not ground.is_valid() or not safe_edge.is_valid(): return _failure("PATH_UNCERTIFIED")
	var raw: Variant = route.call(anchor, quarry.position)
	if not raw is Array or raw.size() < 2 or raw.size() > MAX_POINTS: return _failure("PATH_NO_ROUTE")
	var points: Array = []
	for value: Variant in raw:
		var hit: Dictionary = _project(value, anchor, ground)
		if hit.is_empty(): return _failure("PATH_UNSAFE")
		if points.is_empty() or _arc_length(points.back(), hit.position) > EPSILON: points.append(hit.position.duplicate(true))
	if points.size() < 2: return _failure("PATH_NO_ROUTE")
	var warehouse_ground: Dictionary = _project(anchor, anchor, ground)
	var quarry_ground: Dictionary = _project(quarry.position, anchor, ground)
	if warehouse_ground.is_empty() or quarry_ground.is_empty(): return _failure("PATH_UNSAFE")
	# A nearest graph sample is not permission to invent an uncertified connector.
	if Home.distance(points.front(), warehouse_ground.position) > 0.05 or Home.distance(points.back(), quarry_ground.position) > 0.05: return _failure("PATH_ENDPOINTS")
	points[0] = warehouse_ground.position.duplicate(true)
	points[-1] = quarry_ground.position.duplicate(true)
	var total: float = 0.0
	for index in range(points.size() - 1):
		if safe_edge.call(points[index], points[index + 1]) != true: return _failure("PATH_UNSAFE")
		total += _arc_length(points[index], points[index + 1])
	if not is_finite(total) or total <= EPSILON or total > MAX_LENGTH + EPSILON: return _failure("PATH_LENGTH")
	# Measure the actual floor polyline BEFORE choosing metre boundaries.
	# Projecting an analytic boundary afterward can lengthen its paid section.
	points = _ground_polyline(points, anchor, ground, safe_edge)
	if points.is_empty(): return _failure("PATH_UNSAFE")
	var sections: Array = _split_ground(points, anchor, ground, safe_edge)
	if sections.is_empty(): return _failure("PATH_SECTION_LENGTH")
	if sections.size() > int(MAX_LENGTH): return _failure("PATH_LENGTH")
	var actual_points: Array = []
	var actual_total: float = 0.0
	for section_index in range(sections.size()):
		var section: Dictionary = sections[section_index]
		var projected: Array = section.points
		if projected.size() > MAX_POINTS: return _failure("PATH_UNSAFE")
		for point: Variant in projected:
			var hit: Dictionary = _project(point, anchor, ground)
			if hit.is_empty() or Home.distance(point, hit.position) > EPSILON: return _failure("PATH_UNSAFE")
		var length: float = 0.0
		for index in range(projected.size() - 1):
			if safe_edge.call(projected[index], projected[index + 1]) != true: return _failure("PATH_UNSAFE")
			length += _arc_length(projected[index], projected[index + 1])
		if length <= EPSILON or length > SECTION_LENGTH + EPSILON: return _failure("PATH_SECTION_LENGTH")
		if section_index < sections.size() - 1 and absf(length - SECTION_LENGTH) > EPSILON: return _failure("PATH_SECTION_LENGTH")
		if not actual_points.is_empty() and Home.distance(actual_points.back(), projected.front()) > EPSILON: return _failure("PATH_UNSAFE")
		section.points = projected
		section.from = projected.front().duplicate(true)
		section.to = projected.back().duplicate(true)
		section.length = length
		actual_total += length
		for index in range(projected.size()):
			if actual_points.is_empty() or index > 0: actual_points.append(projected[index].duplicate(true))
	if actual_total > MAX_LENGTH + EPSILON or sections.size() != ceili(actual_total - EPSILON): return _failure("PATH_LENGTH")
	return {"ok": true, "code": "", "quarry_id": str(quarry.id), "points": actual_points, "sections": sections}

## Navigation graphs can legitimately route residents around scenery that the
## selected resident's current capsule can cross directly.  Keep every normal
## graph route; only replace an over-cap detour when the canonical direct span
## itself is bounded and the existing live full-edge certificate accepts it.
## The returned direct pair still passes certify()'s ground projection, section
## splitting and every repeated safe-edge check before it can become paid work.
static func bounded_route(raw: Variant, from: Dictionary, to: Dictionary, safe_edge: Callable) -> Array:
	if not raw is Array or raw.size() < 2 or raw.size() > MAX_POINTS or not _place(from, from) or not _place(to, from) or not safe_edge.is_valid(): return raw.duplicate(true) if raw is Array else []
	var total: float = 0.0
	for index in range(raw.size()):
		if not _place(raw[index], from): return raw.duplicate(true)
		if index > 0: total += _arc_length(raw[index - 1], raw[index])
	if not is_finite(total) or total <= MAX_LENGTH + EPSILON: return raw.duplicate(true)
	var direct: float = _arc_length(from, to)
	if not is_finite(direct) or direct <= EPSILON or direct > MAX_LENGTH + EPSILON or safe_edge.call(from, to) != true: return raw.duplicate(true)
	return [from.duplicate(true), to.duplicate(true)]

## The entire intended movement interval must be covered by the UNION of paid
## footprints. One multiplier only; neither endpoint tests nor overlaps stack it.
static func factor(path: Dictionary, from: Variant, to: Variant, grounded: bool, context: Dictionary) -> float:
	if not grounded or context.get("near") != true or context.get("explicitly_paced", true) != false or context.get("direct_cut", false) != false: return 1.0
	if not _place(from, from) or not _place(to, from) or Home.distance(from, to) <= EPSILON: return 1.0
	var ground: Variant = context.get("fresh_ground")
	var safe_edge: Variant = context.get("fresh_edge")
	if not ground is Callable or not ground.is_valid() or not safe_edge is Callable or not safe_edge.is_valid(): return 1.0
	var sections: Variant = path.get("sections")
	var receipts: Variant = path.get("receipts")
	if path.get("schema") != 1 or not sections is Array or not receipts is Array or receipts.is_empty() or receipts.size() > sections.size() or sections.size() > int(MAX_LENGTH): return 1.0
	var seen: Dictionary = {}
	for receipt: Variant in receipts:
		if not receipt is String or receipt.is_empty() or seen.has(receipt): return 1.0
		seen[receipt] = true
	if _project(from, from, ground).is_empty() or _project(to, from, ground).is_empty() or safe_edge.call(from, to) != true: return 1.0
	var intervals: Array[Vector2] = []
	for index in range(receipts.size()):
		var section: Variant = sections[index]
		if not _section_valid(section, from): return 1.0
		for edge in range(section.points.size() - 1):
			var start: Variant = section.points[edge]
			var finish: Variant = section.points[edge + 1]
			var interval: Vector2 = _interval(start, finish, from, to)
			if interval.x > interval.y: continue
			# Recertify only edges that could cover this physical interval. A saved
			# corridor never bypasses new water, missing ground or collision.
			if _project(start, from, ground).is_empty() or _project(finish, from, ground).is_empty() or safe_edge.call(start, finish) != true: return 1.0
			intervals.append(interval)
	intervals.sort_custom(func(left: Vector2, right: Vector2) -> bool: return left.x < right.x)
	var covered: float = 0.0
	for interval: Vector2 in intervals:
		if interval.x > covered + EPSILON: return 1.0
		covered = maxf(covered, interval.y)
		if covered >= 1.0 - EPSILON: return MAX_FACTOR
	return 1.0

## Existing needs apply before the road, then every existing cap. The caller
## supplies the original base including its simulation scale; animals/work/Far
## never call this helper. Any explicit pace excludes the road multiplier.
static func walking_speed(base: float, needs: float, road_factor: float, speed_limit: float = -1.0, displacement_cap: float = INF, explicitly_paced: bool = false) -> float:
	if not is_finite(base) or not is_finite(needs) or base < 0.0 or needs < 0.0 or is_nan(speed_limit) or is_nan(displacement_cap) or displacement_cap < 0.0: return 0.0
	var multiplier: float = clampf(road_factor, 1.0, MAX_FACTOR) if is_finite(road_factor) else 1.0
	if explicitly_paced or speed_limit > 0.0: multiplier = 1.0
	var speed: float = base * needs * multiplier
	if speed_limit > 0.0: speed = minf(speed, speed_limit)
	return minf(speed, displacement_cap)

static func _section_valid(value: Variant, anchor: Dictionary) -> bool:
	if not value is Dictionary or not value.get("points") is Array or value.points.size() < 2 or value.points.size() > MAX_POINTS or not _number(value.get("length")) or value.length <= 0.0 or value.length > SECTION_LENGTH + EPSILON: return false
	if not _place(value.get("from"), anchor) or not _place(value.get("to"), anchor): return false
	var length: float = 0.0
	for index in range(value.points.size()):
		if not _place(value.points[index], anchor): return false
		if index > 0: length += _arc_length(value.points[index - 1], value.points[index])
	return absf(length - float(value.length)) <= EPSILON and Home.distance(value.from, value.points.front()) <= EPSILON and Home.distance(value.to, value.points.back()) <= EPSILON

static func _project(point: Variant, anchor: Dictionary, ground: Callable) -> Dictionary:
	if not _place(point, anchor): return {}
	var hit: Variant = ground.call(point)
	if not hit is Dictionary or hit.get("loaded") != true or hit.get("dry") != true or not _number(hit.get("normal_dot")) or hit.normal_dot < 0.9 or hit.normal_dot > 1.00001 or not _place(hit.get("position"), anchor): return {}
	var offset: Vector3 = Home.local_offset(point, hit.position)
	if Vector2(offset.x, offset.z).length() > 0.05 or absf(offset.y) > HEIGHT: return {}
	return hit

static func _place(point: Variant, anchor: Variant) -> bool:
	return point is Dictionary and anchor is Dictionary and Home.local_place(point, anchor)

static func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _failure(code: String) -> Dictionary:
	return {"ok": false, "code": code, "quarry_id": "", "points": [], "sections": []}

static func _ground_polyline(points: Array, anchor: Dictionary, ground: Callable, safe_edge: Callable) -> Array:
	var result: Array = [points.front().duplicate(true)]
	var total: float = 0.0
	for index in range(points.size() - 1):
		var length: float = _arc_length(points[index], points[index + 1])
		var count: int = maxi(1, ceili((length - EPSILON) / GROUND_SPACING))
		if count > 120: return []
		for sample in range(1, count + 1):
			var point: Dictionary = _interpolate(points[index], points[index + 1], float(sample) / count)
			var hit: Dictionary = _project(point, anchor, ground)
			if hit.is_empty(): return []
			var distance: float = _arc_length(result.back(), hit.position)
			if distance <= EPSILON: continue
			if safe_edge.call(result.back(), hit.position) != true: return []
			total += distance
			if total > MAX_LENGTH + EPSILON or result.size() >= MAX_GROUND_POINTS: return []
			result.append(hit.position.duplicate(true))
	return result

static func _split_ground(points: Array, anchor: Dictionary, ground: Callable, safe_edge: Callable) -> Array:
	var sections: Array = []
	var part: Array = [points.front().duplicate(true)]
	var used: float = 0.0
	for index in range(1, points.size()):
		var finish: Dictionary = points[index]
		var start: Dictionary = part.back()
		var length: float = _arc_length(start, finish)
		while length > EPSILON:
			if sections.size() >= int(MAX_LENGTH): return []
			var remaining: float = SECTION_LENGTH - used
			if length <= remaining + EPSILON:
				part.append(finish.duplicate(true))
				used += length
				if used >= SECTION_LENGTH - EPSILON:
					sections.append(_section(part, used))
					part = [finish.duplicate(true)]
					used = 0.0
				break
			var boundary: Dictionary = _ground_boundary(start, finish, remaining, anchor, ground, safe_edge)
			if boundary.is_empty(): return []
			part.append(boundary.point)
			used += float(boundary.length)
			if absf(used - SECTION_LENGTH) > EPSILON: return []
			sections.append(_section(part, used))
			part = [boundary.point.duplicate(true)]
			used = 0.0
			start = boundary.point
			length = _arc_length(start, finish)
	if used > EPSILON:
		sections.append(_section(part, used))
	return sections

static func _section(points: Array, length: float) -> Dictionary:
	return {"from": points.front().duplicate(true), "to": points.back().duplicate(true), "length": length, "points": points}

static func _ground_boundary(start: Dictionary, finish: Dictionary, distance: float, anchor: Dictionary, ground: Callable, safe_edge: Callable) -> Dictionary:
	var low: float = 0.0
	var high: float = 1.0
	var best: Dictionary = {}
	var best_length: float = 0.0
	# Every candidate is an actual ground hit. Retain the lower side so a
	# section cannot exceed its metre; a floor jump must converge or reject.
	for _iteration in range(BOUNDARY_STEPS):
		var fraction: float = (low + high) * 0.5
		var hit: Dictionary = _project(_interpolate(start, finish, fraction), anchor, ground)
		if hit.is_empty(): return {}
		var length: float = _arc_length(start, hit.position)
		if length > distance:
			high = fraction
		else:
			low = fraction
			best = hit.position.duplicate(true)
			best_length = length
			if distance - length <= EPSILON * 0.25: break
	if best.is_empty() or best_length <= EPSILON or distance - best_length > EPSILON * 0.5 or safe_edge.call(start, best) != true: return {}
	return {"point": best, "length": best_length}

## Double-precision canonical spherical arc with radial height change, including
## face seams; no large global Vector3 is used for a small local distance.
static func _arc_length(a: Dictionary, b: Dictionary) -> float:
	var first: Array = Cube.direction(a.face, a.u, a.v)
	var second: Array = Cube.direction(b.face, b.u, b.v)
	var cross_x: float = first[1] * second[2] - first[2] * second[1]
	var cross_y: float = first[2] * second[0] - first[0] * second[2]
	var cross_z: float = first[0] * second[1] - first[1] * second[0]
	var cross_length: float = sqrt(cross_x * cross_x + cross_y * cross_y + cross_z * cross_z)
	var dot: float = first[0] * second[0] + first[1] * second[1] + first[2] * second[2]
	var radial: float = float(b.height) - float(a.height)
	var arc: float = atan2(cross_length, dot) * (float(a.radius) + (float(a.height) + float(b.height)) / 2.0)
	return sqrt(arc * arc + radial * radial)

static func _interpolate(a: Dictionary, b: Dictionary, amount: float) -> Dictionary:
	var first: Array = Cube.direction(a.face, a.u, a.v)
	var second: Array = Cube.direction(b.face, b.u, b.v)
	var point: Array = []
	for index in range(3): point.append(lerpf(float(first[index]), float(second[index]), amount))
	point = Cube.normalized(point)
	var radius: float = float(a.radius) + lerpf(float(a.height), float(b.height), amount)
	var result: Dictionary = Cube.from_cartesian(a.body_id, [point[0] * radius, point[1] * radius, point[2] * radius], a.radius)
	result.radius = a.radius
	return result

## Intersect the motion's parameter interval with one finite ground strip.
static func _interval(start: Dictionary, finish: Dictionary, from: Dictionary, to: Dictionary) -> Vector2:
	var edge: Vector3 = Home.local_offset(start, finish)
	var first: Vector3 = Home.local_offset(start, from)
	var second: Vector3 = Home.local_offset(start, to)
	var horizontal := Vector2(edge.x, edge.z)
	var squared: float = horizontal.length_squared()
	if squared <= EPSILON * EPSILON: return Vector2(1.0, 0.0)
	var first_t: float = Vector2(first.x, first.z).dot(horizontal) / squared
	var second_t: float = Vector2(second.x, second.z).dot(horizontal) / squared
	var lateral := Vector2(-horizontal.y, horizontal.x).normalized()
	var interval := Vector2(0.0, 1.0)
	interval = _clip(interval, first_t, second_t, 0.0, 1.0)
	interval = _clip(interval, Vector2(first.x, first.z).dot(lateral), Vector2(second.x, second.z).dot(lateral), -HALF_WIDTH, HALF_WIDTH)
	return _clip(interval, first.y - edge.y * first_t, second.y - edge.y * second_t, -HEIGHT, HEIGHT)

static func _clip(interval: Vector2, first: float, second: float, low: float, high: float) -> Vector2:
	if interval.x > interval.y: return interval
	var slope: float = second - first
	if absf(slope) <= EPSILON:
		return interval if first >= low and first <= high else Vector2(1.0, 0.0)
	var start: float = (low - first) / slope
	var finish: float = (high - first) / slope
	return Vector2(maxf(interval.x, minf(start, finish)), minf(interval.y, maxf(start, finish)))
