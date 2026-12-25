extends RefCounted
## Optional V7 limb authoring. Values describe the rest shape, never a pose.
const LIMIT := Vector3(0.6, 0.3, 0.6)


static func read(value: Variant) -> Dictionary:
	var data: Dictionary = value if value is Dictionary else {}
	var offset: Variant = data.get("offset", Vector3.ZERO)
	if offset is Array and offset.size() == 3:
		offset = Vector3(_number(offset[0], 0), _number(offset[1], 0), _number(offset[2], 0))
	if not (offset is Vector3) or not offset.is_finite():
		offset = Vector3.ZERO
	return {"upper": clampf(_number(data.get("upper", 1.0), 1.0), 0.4, 2.2),
		"lower": clampf(_number(data.get("lower", 1.0), 1.0), 0.4, 2.2),
		"offset": offset.clamp(-LIMIT, LIMIT)}


static func encode(value: Variant) -> Dictionary:
	var data: Dictionary = read(value)
	var offset: Vector3 = data["offset"]
	data["offset"] = [offset.x, offset.y, offset.z]
	return data


static func rest_vector(id: String, shape: Vector3, side := 1.0) -> Vector3:
	var length: float = {"legs_stubby": 0.43, "legs_walker": 0.64, "legs_sprinter": 0.85, "legs_spider": 0.68, "legs_hoof": 0.77, "arms_grasping": 0.52, "arms_climber": 0.77, "arms_claws": 0.60}.get(id, 0.62)
	return Vector3(0.36 * side if id == "legs_spider" else 0.0, -length, -0.055) * shape


static func _default_bend(id: String) -> Vector3:
	return Vector3.BACK * (-0.22 if id in ["legs_sprinter", "legs_hoof"] else 0.22)


# Resolve the same V7 offset as layout(), on the canonical side. Keep a
# dragged joint's plane and longitudinal position when editing its angle.
static func bend_frame(ankle: Vector3, id: String, data: Variant) -> Dictionary:
	var axis := ankle.normalized()
	var bias := _default_bend(id)
	var delta: Vector3 = bias + read(data).offset
	var projection := clampf(delta.dot(axis), -0.42, 0.42)
	# Even extreme offsets must leave a reachable straight pose. Keep the
	# pivot on the closest legal section of the centre line in that case.
	for i in 3:
		if absf(axis[i]) < 0.00001: continue
		var a := (bias[i] - LIMIT[i]) / axis[i]
		var b := (bias[i] + LIMIT[i]) / axis[i]
		projection = clampf(projection, minf(a, b), maxf(a, b))
	var along := 0.5 + projection
	var pole := delta.slide(axis)
	if pole.length_squared() < 0.000001:
		pole = Vector3.BACK.slide(axis)
	pole = pole.normalized()
	if pole.z < 0.0 or (is_zero_approx(pole.z) and pole.x < 0.0): pole = -pole
	var base := axis * (along - 0.5) - bias
	var minimum := -1.0
	var maximum := 1.0
	for i in 3:
		if absf(pole[i]) < 0.00001: continue
		var a := (-LIMIT[i] - base[i]) / pole[i]
		var b := (LIMIT[i] - base[i]) / pole[i]
		minimum = maxf(minimum, minf(a, b))
		maximum = minf(maximum, maxf(a, b))
	var angle := rad_to_deg((axis * 0.5 + delta).angle_to(axis * 0.5 - delta))
	return {"angle": angle * signf(delta.dot(pole)), "along": along, "base": base, "pole": pole,
		"min": minf(0.0, ceilf(_degrees(minimum, along))), "max": maxf(0.0, floorf(_degrees(maximum, along)))}


static func _degrees(height: float, along: float) -> float:
	return rad_to_deg(atan2(height, along) + atan2(height, 1.0 - along))


static func bend_offset(frame: Dictionary, degrees: float) -> Vector3:
	var angle := deg_to_rad(clampf(degrees, frame.min, frame.max))
	if is_zero_approx(angle): return frame.base
	# Invert the sum of the two right-triangle angles, even for an
	# off-centre pivot and unequal upper/lower segment multipliers.
	var cot := cos(angle) / absf(sin(angle))
	var height := 0.5 * (sqrt(cot * cot + 4.0 * frame.along * (1.0 - frame.along)) - cot)
	return frame.base + frame.pole * height * signf(angle)


static func layout(ankle: Vector3, id: String, data: Variant, side: float) -> Dictionary:
	var profile: Dictionary = read(data)
	var length: float = maxf(ankle.length(), 0.05)
	var bend := _default_bend(id) * length
	var offset: Vector3 = profile["offset"] * Vector3(side, 1, 1) * length
	var reference: Vector3 = ankle * 0.5 + bend + offset
	var knee: Vector3 = reference * float(profile["upper"])
	var end: Vector3 = knee + (ankle - reference) * float(profile["lower"])
	return {"knee": knee, "ankle": end, "reference_length": length,
		"custom_bend": not Vector3(profile.offset).is_zero_approx()}


static func _number(value: Variant, fallback: float) -> float:
	if (value is float or value is int) and is_finite(float(value)):
		return float(value)
	return fallback
