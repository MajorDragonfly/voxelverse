extends RefCounted
## Workshop and wildlife pose sampler. Authoring data is never changed.
const Animator = preload("res://creatures/runtime/adaptive_locomotion_animator.gd")
const LimbRig = preload("res://creatures/runtime/creature_limb_rig.gd")
const Gait = preload("res://creatures/runtime/creature_gait_profile.gd")
const ExpressionPose = preload("res://creatures/runtime/creature_expression_pose.gd")
const EyeExpression = preload("res://creatures/runtime/creature_eye_expression.gd")
const WildlifeSpine = preload("res://creatures/runtime/wildlife_spine.gd")
var _spine: WildlifeSpine
var _pivot := preload("res://creatures/runtime/wildlife_pivot.gd").new()
var _eyes := EyeExpression.new()
var expression_pose: Dictionary = {}
var _preview: Node3D
var _base_position := Vector3.ZERO
var _base_rotation := Vector3.ZERO
var _parts: Array[Dictionary] = []
var _legs: Array[Dictionary] = []
var _profile: Dictionary = {}
var _course: Node3D
var course_finished: bool = false
var land_speed := -1.0
var _stride_span := 0.0
var _pace := 0.0
var _flight := 0.0
var _previous_origin := Vector3.INF
var _live_phase: float = 0.0
var _live_blend: float = 0.0
var _live_run: float = 0.0


func bind(preview: Node3D) -> void:
	_preview = preview
	_base_position = preview.position
	_base_rotation = preview.rotation
	_parts.clear()
	_legs.clear()
	_previous_origin = Vector3.INF
	_pivot.reset()
	_live_phase = 0.0
	_live_blend = 0.0
	_live_run = 0.0
	for child in preview.get_children():
		if child is Node3D and child.has_meta("creature_part_category"):
			_parts.append({"node": child, "position": child.position, "rotation": child.rotation, "scale": child.scale})
	_eyes.bind(preview)
	var legs: Array[Node3D] = []
	for part in _parts:
		if str(part["node"].get_meta("creature_part_category")) == "legs":
			legs.append(part["node"])
	legs.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.z < b.position.z)
	var animator := Animator.new()
	var ranks: Dictionary = {1: 0, -1: 0}
	for leg in legs:
		var side: int = 1 if float(leg.get_meta("creature_part_side", 1.0)) > 0.0 else -1
		var record: Dictionary = animator._create_runtime_leg_rig(leg)
		record["turn_group"] = (int(ranks[side]) + (1 if side < 0 else 0)) % 2
		if int(ranks[side]) == 0: record["fore_side"] = side
		record["phase"] = Gait.phase_offset(legs.size(), int(ranks[side]), side)
		ranks[side] += 1
		_legs.append(record)
	animator.free()
	_profile = Gait.build(_legs)
	_stride_span = _profile.stride
	_pace = 0.0
	_flight = 0.0
	if preview.sculpted_surface and preview.get_parent() != null and preview.get_parent().name == &"SpeciesVisual" and preview.get_parent().get_parent() is CharacterBody3D:
		_spine = WildlifeSpine.new()
		_spine.bind(preview, _parts)


func set_course(course: Node3D) -> void:
	_course = course
	course_finished = false


func unbind() -> void:
	reset()
	if _spine != null:
		_spine.unbind()
		_spine = null
	_eyes.unbind()
	_preview = null
	_course = null
	_parts.clear()
	_legs.clear()
	course_finished = false


func reset() -> void:
	_eyes.reset()
	_pivot.reset()
	if _spine != null: _spine.reset()
	if is_instance_valid(_preview):
		_preview.position = _base_position
		_preview.rotation = _base_rotation
	for part in _parts:
		if is_instance_valid(part["node"]):
			part["node"].position = part["position"]
			part["node"].rotation = part["rotation"]
			part["node"].scale = part["scale"]
			if part.node.get_meta("creature_part_category", "") == "arms" and part.node.has_meta("sculpt_limb_rig"):
				part.node.get_meta("sculpt_limb_rig").knee.quaternion = Quaternion.IDENTITY
	for leg in _legs:
		leg.erase("live_contact_offset")
		leg.erase("supporting")
		leg.erase("paw")
		leg.erase("release_error")
		leg.erase("contact_velocity")
		if is_instance_valid(leg.get("knee")):
			leg["knee"].rotation = leg.get("knee_base_rotation", Vector3.ZERO)
		if bool(leg.get("sculpt_rig", false)) and is_instance_valid(leg.get("root")) and leg["root"].is_inside_tree() and is_instance_valid(_preview) and _preview.is_inside_tree():
			LimbRig.pose(leg, _preview.to_global(leg["rest_ankle_preview"]))


func sample(mode: String, time: float) -> void:
	# Deterministic random-access sampling for fitting evidence and courses.
	var settings: Dictionary = Gait.parameters(_profile, mode == "run")
	_pose(time, 1.0 if mode in ["walk", "run"] else 0.0, settings, time * float(settings["cadence"]))


func advance(mode: String, time: float, delta: float, speed_ratio: float = -1.0) -> void:
	# Live actors keep one clock and one rig across all locomotion modes.
	# Courses retain their explicit, restartable measurement timeline.
	if is_instance_valid(_course) and str(_course.get("kind")) != "flat":
		sample(mode, time)
		return
	var target: float = 1.0 if mode in ["walk", "run"] else 0.0
	if speed_ratio >= 0.0:
		target = clampf(speed_ratio, 0.0, 1.0)
	_live_blend = lerpf(_live_blend, target, 1.0 - exp(-8.0 * delta))
	_live_run = lerpf(_live_run, 1.0 if mode == "run" else 0.0, 1.0 - exp(-6.0 * delta))
	var settings: Dictionary = Gait.blended_parameters(_profile, _live_run)
	settings.duty = Gait.live_duty(_profile, _live_run)
	var cadence: float = settings.cadence
	if speed_ratio >= 0.0:
		# Live wildlife crosses ground faster than the stationary workshop
		# walk. Keep the clock continuous when crossing the run threshold.
		cadence = minf(13.5, cadence * 1.48)
	if _spine != null and land_speed >= 0.0:
		# A planted foot travels twice the half-stride during stance. Derive
		# cadence from metres covered, accounting for the visible body scale.
		var speed := land_speed / maxf(_preview.scale.z, 0.05)
		_pace = lerpf(_pace, speed, 1.0 - exp(-14.0 * delta))
		var quick := maxf(_live_run, smoothstep(0.9, 3.45, _pace))
		settings.duty = Gait.live_duty(_profile, quick)
		# A slow walk already scales its stride down with the blend. Avoid
		# dividing by that same small blend a second time on the first step.
		var arc: float = PI * settings.duty * _pace / maxf(_live_blend, 0.38)
		var goal := clampf(arc / cadence, settings.stride * 0.78, maxf(settings.stride, _profile.reach * 0.53))
		_stride_span = lerpf(_stride_span, goal, 1.0 - exp(-10.0 * delta))
		settings.stride = _stride_span
		cadence = minf(14.8, arc / maxf(_stride_span, 0.04))
		_live_phase += delta * cadence
	else:
		_live_phase += delta * cadence * _live_blend
	_pose(time, _live_blend, settings, _live_phase, delta)


func _pose(time: float, moving: float, settings: Dictionary, phase: float, contact_delta: float = 0.0) -> void:
	if not is_instance_valid(_preview):
		return
	var training: bool = is_instance_valid(_course) and str(_course.get("kind")) != "flat"
	var route := Vector3.ZERO
	var floor_rise: float = 0.0
	var terrain_pitch: float = 0.0
	course_finished = false
	if training:
		route = _course.call("route", time if moving > 0 else 0.0, settings["speed"])
		course_finished = moving > 0 and time >= float(_course.call("duration", settings["speed"]))
		if course_finished:
			moving = 0.0
		var ground: Dictionary = _course.call("surface", route)
		floor_rise = float(ground["height"]) - float(_preview.get_meta("ground_y", 0.0))
		# Smooth body pitch samples a wider footprint; feet still use each
		# exact tread and ramp normal.
		var front: Dictionary = _course.call("surface", route + Vector3.FORWARD * 0.45)
		var back: Dictionary = _course.call("surface", route + Vector3.BACK * 0.45)
		terrain_pitch = clampf(atan2(float(front["height"]) - float(back["height"]), 0.9), -0.32, 0.32)
	var rest_basis := Basis.from_euler(_base_rotation).scaled(_preview.scale)
	var reference := Transform3D(rest_basis, _base_position + route + Vector3.UP * floor_rise)
	var parent: Node3D = _preview.get_parent() as Node3D
	var parent_frame: Transform3D = _contact_parent_frame(parent)
	var world_reference: Transform3D = parent_frame * reference
	_preview.position = reference.origin + Vector3(sin(phase) * float(_profile.get("sway", 0.02)) * moving, sin(time * 2.0) * 0.012 + (0.5 - 0.5 * cos(phase * 2.0)) * float(_profile.get("bob", 0.02)) * moving, 0)
	_preview.rotation = _base_rotation + Vector3(terrain_pitch, 0, sin(phase) * 0.018 * moving)
	for part in _parts:
		var node: Node3D = part["node"]
		if not is_instance_valid(node):
			continue
		node.position = part["position"]
		node.rotation = part["rotation"]
		node.scale = part["scale"]
		var category: String = str(node.get_meta("creature_part_category", ""))
		if category == "tail":
			node.rotation.y += sin(time * 2.5) * 0.20
		elif category == "arms":
			if node.has_meta("sculpt_limb_rig"):
				node.rotation.x += LimbRig.swing_arm(node, phase, moving, settings.run_blend, time)
			else:
				# Keep the original one-piece swing on rigid attachments.
				var side: float = node.get_meta("creature_part_side", 1.0)
				node.rotation.x += sin(phase + side * PI * 0.5) * 0.32 * moving
		elif category in ["mouth", "head", "eyes"]:
			node.rotation.x += sin(time * 1.8) * 0.025
	ExpressionPose.apply(_preview, _parts, expression_pose)
	if _spine != null:
		# An interrupted play session releases the behaviour immediately.
		# Let the last few centimetres of an airborne foot land continuously.
		_flight = maxf(expression_pose.get("bound", 0.0), _flight - 10.9 * contact_delta)
		_spine.apply(_preview, _parts, expression_pose, phase, moving, settings.run_blend, _flight)
	_eyes.apply(expression_pose)
	var travel := Vector3.ZERO
	if _previous_origin.is_finite(): travel = world_reference.origin - _previous_origin
	_previous_origin = world_reference.origin
	var continuous := travel.length() < maxf(0.3, land_speed * contact_delta * 2.0)
	var pivoting := _spine != null and not training and contact_delta > 0.0 and _legs.size() >= 2
	if pivoting:
		_pivot.advance(parent.rotation.y,contact_delta,continuous and land_speed <= 0.12 and moving < 0.12 \
			and _flight < 0.001 and not expression_pose.has("paw"))
	var grounded := _flight <= 0.001 and _spine != null and land_speed > 0.12 and moving > 0.32 and continuous
	for leg in _legs:
		if not is_instance_valid(leg["root"]):
			continue
		var stride: float = phase + float(leg["phase"])
		if bool(leg.get("sculpt_rig", false)):
			var step: Dictionary = Gait.sample(settings, stride, moving)
			var target: Vector3 = leg["rest_contact_preview"] + step["offset"]
			target.y += _flight * 0.31
			if _spine != null and not training:
				# The frontmost foot on the chosen side traces a small arc,
				# drags backwards at soil height, then lifts to recover.
				var paw := Vector3.ZERO
				if leg.has("fore_side") and leg.fore_side == expression_pose.get("paw_side",0):
					var reach := minf(1.25,_profile.reach) * (1.0 - smoothstep(0.06,0.42,moving))
					paw = expression_pose.paw * reach
					step.roll += expression_pose.paw_roll
				if not paw.is_zero_approx() or leg.has("paw"):
					var last: Vector3 = leg.get("paw",Vector3.ZERO)
					paw = last.move_toward(paw, 3.2 * contact_delta)
					target += paw
					if paw.is_zero_approx(): leg.erase("paw")
					else: leg["paw"] = paw
			var feet_frame := world_reference.basis
			if pivoting:
				var group: int = leg.turn_group
				var angle := _pivot.angles[group]
				if not is_zero_approx(angle):
					target = target.rotated(Vector3.UP,angle)
					feet_frame = feet_frame.rotated(feet_frame.y.normalized(),angle)
				target.y += _pivot.lift[group] * minf(0.12,_profile.reach * 0.11)
			var contact_world: Vector3 = world_reference * target
			var normal_world: Vector3 = world_reference.basis.y.normalized()
			if training:
				var foot: Dictionary = _course_foot(leg, step, settings, time, moving, route, rest_basis)
				contact_world = parent_frame * foot["point"]
				normal_world = (parent_frame.basis * foot["normal"]).normalized()
			if not training and contact_delta > 0.0:
				if _spine != null:
					contact_world = _support(leg, step, settings.duty, grounded, continuous, contact_world, normal_world, world_reference.origin, travel, contact_delta)
				contact_world = _continuous_contact(leg, contact_world, normal_world, world_reference, contact_delta)
			else:
				leg.erase("live_contact_offset")
			var live := not training and contact_delta > 0.0
			LimbRig.plant(leg, contact_world, normal_world, feet_frame, step.roll if live else 0.0, Vector3.FORWARD, live)
			continue
		leg["root"].rotation.x += cos(stride) * lerpf(0.32, 0.50, float(settings["run_blend"])) * moving
		if is_instance_valid(leg.get("knee")):
			leg["knee"].rotation = leg.get("knee_base_rotation", Vector3.ZERO)
			leg["knee"].rotation.x += maxf(0.0, sin(stride)) * 0.55 * moving


func _course_foot(leg: Dictionary, step: Dictionary, settings: Dictionary, time: float, moving: float, route: Vector3, rest_basis: Basis) -> Dictionary:
	var rest: Vector3 = rest_basis * leg["rest_contact_preview"] + _base_position
	var target: Vector3 = rest + route
	var swing_height: float = -INF
	if moving > 0:
		var period: float = TAU / float(settings["cadence"])
		var landing_time: float = time - float(step["u"]) * period
		var from: Vector3 = rest + _course.call("route", landing_time, settings["speed"]) + Vector3.FORWARD * float(settings["stride"])
		target = from
		if bool(step["swing"]):
			var to: Vector3 = rest + _course.call("route", landing_time + period, settings["speed"]) + Vector3.FORWARD * float(settings["stride"])
			var swing_time: float = (float(step["u"]) - float(settings["duty"])) / (1.0 - float(settings["duty"]))
			target = from.lerp(to, smoothstep(0, 1, swing_time))
			var origin_surface: Dictionary = _course.call("surface", from)
			var landing_surface: Dictionary = _course.call("surface", to)
			# Clear a riser before crossing it, including one between the
			# endpoints; the collider is checked independently in acceptance.
			var highest: float = maxf(float(origin_surface["height"]), float(landing_surface["height"]))
			for sample_index in range(1, 5):
				var surface: Dictionary = _course.call("surface", from.lerp(to, float(sample_index) / 5.0))
				highest = maxf(highest, surface["height"])
			var baseline: float = lerpf(float(origin_surface["height"]), float(landing_surface["height"]), smoothstep(0, 1, swing_time))
			swing_height = baseline + sin(PI * swing_time) * (float(settings["lift"]) + highest - minf(float(origin_surface["height"]), float(landing_surface["height"])))
	var floor: Dictionary = _course.call("surface", target)
	target.y = maxf(float(floor["height"]), swing_height)
	return {"point": target, "normal": floor["normal"]}


func _contact_parent_frame(parent: Node3D) -> Transform3D:
	if parent == null: return Transform3D.IDENTITY
	var actor: Node3D = parent.get_parent_node_3d()
	if parent.name == &"SpeciesVisual" and actor is CharacterBody3D:
		# Damage tilts the visual container after the physical body has moved.
		# Contact targets use the physical body's radial up and visual yaw;
		# the visible body may recoil while the existing limb rig holds soles.
		var facing := Transform3D(Basis(Vector3.UP, parent.rotation.y).scaled(parent.scale), parent.position)
		return actor.global_transform * facing
	return parent.global_transform


# Retain a stance correction in the local patch, then carry it into the
# next swing. Releasing it in one frame makes the knee kick on every turn.
func _support(leg: Dictionary, step: Dictionary, duty: float, grounded: bool, continuous: bool, target: Vector3, normal: Vector3, origin: Vector3, travel: Vector3, dt: float) -> Vector3:
	var held: bool = leg.get("supporting", false)
	leg["supporting"] = grounded and not step.swing
	if not continuous or not leg.has("live_contact_offset"):
		leg.erase("release_error")
		return target
	if held:
		var planted: Vector3 = origin + leg.live_contact_offset - travel
		var error := (planted - target).slide(normal)
		if leg.supporting:
			var limit: float = _profile.reach * 0.19 * _preview.scale.z
			return target + error.limit_length(limit)
		leg["release_error"] = error
	if leg.has("release_error"):
		if grounded and step.swing:
			var t := clampf((float(step.u) - duty) / (1.0 - duty), 0.0, 1.0)
			return target + leg.release_error.slide(normal) * (1.0 - smoothstep(0.0, 1.0, t))
		if not grounded:
			leg.release_error *= exp(-16.0 * dt)
			if leg.release_error.length_squared() > 0.000001: return target + leg.release_error
		leg.erase("release_error")
	return target


func _continuous_contact(leg: Dictionary, target: Vector3, normal: Vector3, reference: Transform3D, delta: float) -> Vector3:
	# Parent yaw can change at rest (e.g. a social partner swaps sides).
	# Keep cosmetic turn/stride relocation within the existing 16 cm/30 Hz
	# normalized foot budget. Actor travel/rebases remain instantaneous in
	# reference.origin; vertical gait/ground contact retains its exact target.
	var offset: Vector3 = target - reference.origin
	if leg.has("live_contact_offset"):
		var previous: Vector3 = leg.live_contact_offset
		var scale_value: Vector3 = reference.basis.get_scale().abs()
		var scale_max: float = maxf(scale_value.x, maxf(scale_value.y, scale_value.z))
		var horizontal := previous.slide(normal)
		var velocity := ((offset.slide(normal) - horizontal) / delta).limit_length(4.8 * scale_max)
		if _spine != null:
			# Cap sudden velocity changes on a turn or a walk/run switch,
			# leaving constant-velocity support and vertical clearance exact.
			var last: Vector3 = leg.get("contact_velocity", Vector3.ZERO)
			velocity = last.slide(normal).move_toward(velocity, 105.0 * scale_max * delta)
			leg["contact_velocity"] = velocity
		offset = horizontal + velocity * delta + offset.project(normal)
	leg.live_contact_offset = offset
	return reference.origin + offset
