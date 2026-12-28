extends RefCounted
## Visual gait derived from actual leg reach and footprint, not skill values.


static func build(legs: Array[Dictionary]) -> Dictionary:
	var lengths: Array[float] = []
	var minimum := Vector3(INF, INF, INF)
	var maximum := -minimum
	for leg in legs:
		if not bool(leg.get("sculpt_rig", false)):
			continue
		var root: Node3D = leg["root"]
		lengths.append((float(leg["upper_length"]) + float(leg["lower_length"])) * root.scale.x)
		var point: Vector3 = leg["rest_ankle_preview"]
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	lengths.sort()
	var reach: float = lengths[lengths.size() / 2] if not lengths.is_empty() else 0.75
	var footprint: Vector3 = maximum - minimum if not lengths.is_empty() else Vector3.ONE
	var stride: float = clampf(reach * 0.26 + footprint.z * 0.025, 0.09, 0.65)
	return {"count": legs.size(), "reach": reach, "stride": stride,
		"lift": clampf(reach * 0.15, 0.06, 0.25),
		"cadence": clampf(4.6 / sqrt(maxf(reach / 0.8, 0.1)), 2.6, 8.0),
		"sway": clampf(footprint.x * 0.028, 0.008, 0.045) / (1.0 if legs.size() <= 2 else 1.8),
		"bob": clampf(reach * 0.028, 0.01, 0.06),
		"name": "Zweibeinig" if legs.size() == 2 else ("Vierbeinig" if legs.size() == 4 else ("Dreipunktgang" if legs.size() == 6 else "Freier Körperbau"))}


# One schedule for the field, workshop, fitting course and wild animals.
# Entries give the phase at clock zero and the fraction spent planted at a
# walk. Paired sockets alternate right/left, ordered from nose to tail.
const FOOTFALLS := {
	1: [[0.0, 0.72]],
	2: [[0.0, 0.66], [0.5, 0.66]],
	3: [[0.0, 0.70], [0.666667, 0.70], [0.333333, 0.72]],
	4: [[0.0, 0.72], [0.5, 0.72], [0.75, 0.70], [0.25, 0.70]],
	5: [[0.0, 0.68], [0.6, 0.68], [0.2, 0.70], [0.8, 0.70], [0.4, 0.72]],
	6: [[0.0, 0.66], [0.5, 0.66], [0.54, 0.68], [0.04, 0.68], [0.08, 0.66], [0.58, 0.66]],
}


static func schedule(legs: Array[Dictionary]) -> void:
	var right: Array[Dictionary] = []
	var left: Array[Dictionary] = []
	for leg in legs:
		var side := -1 if float(leg.root.get_meta("creature_part_side", 1.0)) < 0.0 else 1
		var row := right if side > 0 else left
		leg.side = side
		leg.rank = row.size()
		leg.turn_group = (row.size() + (1 if side < 0 else 0)) % 2
		if row.is_empty(): leg.fore_side = side
		else: leg.erase("fore_side")
		row.append(leg)
	var count := legs.size()
	var slot := 0
	for rank in maxi(left.size(), right.size()):
		for row in [right, left]:
			if rank >= row.size(): continue
			var leg: Dictionary = row[rank]
			if FOOTFALLS.has(count):
				var beat: Array = FOOTFALLS[count][slot]
				leg.phase_offset = TAU * float(beat[0])
				leg.stance = float(beat[1])
			else:
				# A travelling wave. Opposite feet are half a cycle apart.
				# For odd counts, stepping by ceil(n/2) visits every slot once.
				var cycle := (floorf(slot * 0.5) / count) + (0.5 if slot % 2 else 0.0)
				if count % 2: cycle = float(slot * ceili(count * 0.5)) / count
				leg.phase_offset = TAU * fposmod(cycle, 1.0)
				leg.stance = 0.70 - 0.03 * sin(PI * (slot >> 1) / maxf(1.0, (count - 1) >> 1))
			slot += 1


static func parameters(profile: Dictionary, running: bool) -> Dictionary:
	return blended_parameters(profile, 1.0 if running else 0.0)


static func blended_parameters(profile: Dictionary, run_blend: float) -> Dictionary:
	var run: float = clampf(run_blend, 0.0, 1.0)
	var count: int = int(profile.get("count", 2))
	var walk_duty := 0.72 if count == 4 else 0.66
	var duty: float = lerpf(walk_duty, 0.56, run)
	var stride: float = float(profile.get("stride", 0.2)) * lerpf(1.0, 1.35, run)
	var cadence: float = float(profile.get("cadence", 4.6)) * lerpf(1.0, 1.65, run)
	return {"duty": duty, "walk_duty": walk_duty, "stride": stride, "cadence": cadence, "run_blend": run,
		"lift": float(profile.get("lift", 0.12)) * lerpf(1.0, 1.25, run),
		"speed": 2.0 * stride * cadence / (TAU * duty)}


# Live locomotion gets a longer swing than the step-fitting course. At
# speed the foot needs time to return before the next planted contact.
static func live_duty(profile: Dictionary, run: float) -> float:
	return lerpf(0.625 if profile.get("count", 2) == 4 else 0.60, 0.49, run)


# Integral of a smoothstep velocity ramp, mirrored on landing. World
# velocity AND acceleration meet the planted interval at zero. The broad
# constant-speed centre avoids a high peak velocity on short legs.
static func _swing_progress(t: float) -> float:
	const RAMP := 0.31
	var x := minf(t, 1.0 - t)
	var u := x / RAMP
	var distance := RAMP * u * u * u * (1.0 - 0.5 * u) if x < RAMP else x - 0.5 * RAMP
	distance /= 1.0 - RAMP
	return distance if t < 0.5 else 1.0 - distance


static func sample(parameters_value: Dictionary, phase: float, blend: float = 1.0, foot: Dictionary = {}) -> Dictionary:
	var u: float = fposmod(phase / TAU, 1.0)
	var duty: float = parameters_value["duty"]
	# Keep stance speed identical for all legs. The stride changes with
	# the planted interval, including during the walk/run transition.
	if foot.has("stance"):
		duty += (float(foot.stance) - float(parameters_value.walk_duty)) * (1.0 - float(parameters_value.run_blend))
	var stride := float(parameters_value.stride) * duty / float(parameters_value.duty)
	var swing: bool = u >= duty
	var travel: float
	var lift: float = 0.0
	var roll := 0.0
	if swing:
		var t: float = (u - duty) / (1.0 - duty)
		var tangent: float = 2.0 * (1.0 - duty) / duty
		travel = 1.0 + tangent * t - (2.0 + tangent) * _swing_progress(t)
		lift = pow(4.0 * t * (1.0 - t), 2.45)
		# Toe trails on takeoff, then the heel prepares for contact.
		roll = lift * (0.25 * sin((t - 0.54) * TAU) - 0.036)
	else:
		travel = lerpf(-1.0, 1.0, u / duty)
	return {"u": u, "duty": duty, "stride": stride, "swing": swing, "roll": roll * blend, "lift": lift * blend,
		"offset": Vector3(0, lift * float(parameters_value["lift"]), travel * stride) * blend}
