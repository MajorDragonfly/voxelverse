extends RefCounted
## An additive pose for one committed meal. The animator resets attachment
## frames every tick. Remove only our own body offset before the next gait.
const Reach = preload("res://creatures/runtime/creature_reach.gd")
var _hand: Dictionary = {}
var _recipient: Node3D
var _catch_point := Vector3.ZERO
var kind := ""
var elapsed := 0.0
var duration := 0.0
var _role := ""
var _delivery := false
var _origin := Vector3.ZERO
var _drop := 0.0
var _pitch := 0.0
var _prop: MultiMeshInstance3D
var _next := ""
var _next_food := ""

func start(actor: CharacterBody3D, action: String, role: String, giver: Node3D, food: String) -> void:
	# Drink and meal can both be booked on successive village ticks.
	if not kind.is_empty() and giver == null:
		_next = action
		_next_food = food
		return
	_release()
	kind = action
	_role = role
	elapsed = 0.0
	_delivery = is_instance_valid(giver)
	duration = 1.15 if kind == "decline" else 2.45 if _delivery else 1.65
	if _delivery:
		_origin = actor.to_local(giver.global_position + giver.global_basis.y * 1.0)
	if kind != "decline": _prepare_prop(actor, food)

func _release() -> void:
	if is_instance_valid(_recipient): _recipient.set_hand_hold(null, 0.0)
	_recipient = null
	_hand = {}

func cancel() -> void:
	_release()
	kind = ""
	_next = ""
	if is_instance_valid(_prop): _prop.hide()

func unpose(preview: Node3D) -> void:
	if is_instance_valid(preview):
		preview.position.y += _drop
		preview.rotation.x -= _pitch
	_drop = 0.0
	_pitch = 0.0

func apply(actor: CharacterBody3D, preview: Node3D, parts: Array[Node3D], dt: float, pace: float) -> void:
	if kind.is_empty(): return
	elapsed += dt
	if elapsed >= duration:
		var pending := _next
		cancel()
		if pending.is_empty(): return
		start(actor, pending, _role, null, _next_food)
	var t := elapsed / duration
	var shy := kind == "decline"
	var sip := kind in ["drink", "fill"]
	var scout := _role == "scout"
	var contact := 0.30 if _delivery else 0.20
	var weight := sin(PI * t)
	var bite := smoothstep(contact - 0.09, contact + 0.07, t) * (1.0 - smoothstep(0.65, 0.87, t))
	var beat := 0.0 if kind == "fill" else sin(TAU * (t - contact) * (3.0 if sip else 8.0 if scout else 6.0))
	var thanks := smoothstep(0.68, 0.76, t) * (1.0 - smoothstep(0.9, 1.0, t))
	var nod := sin((t - 0.70) * TAU * (6.0 if scout else 3.4)) * thanks
	var tilt := (0.25 if sip else 0.16) * bite
	_pitch = (0.07 * weight if shy else -tilt + 0.07 * beat * bite + 0.12 * nod) * (1.0 - pace * 0.6)
	_drop = -_pitch * 0.48 * preview.scale.y
	preview.rotation.x += _pitch
	preview.position.y -= _drop
	var muzzle := preview.to_global(Vector3(0, 0.22, -0.93))
	for part in parts:
		if not is_instance_valid(part): continue
		match str(part.get_meta("creature_part_category", "")):
			"head", "eyes", "mouth":
				part.rotation.x += _pitch * 0.55
				if shy: part.rotation.y += sin(TAU * t * 2.0) * weight * 0.32
				if part.get_meta("creature_part_category") == "mouth":
					part.rotation.x -= (beat + 1.0) * bite * (0.05 if sip else 0.12)
					muzzle = part.global_position - preview.global_basis.z * 0.30
			"ears":
				var side := float(part.get_meta("creature_part_side", 1.0))
				part.rotation.z += side * (0.32 * weight if shy else 0.43 * nod if scout else -0.17 * bite)
			"tail":
				part.rotation.y += weight * 0.45 * sin(t * TAU * (4.0 if scout else 1.5))
			"arms":
				part.rotation.x -= weight * (0.36 if scout else 0.20)
	if shy or not is_instance_valid(_prop): return
	var position := actor.to_local(muzzle)
	if _delivery:
		if not sip and _recipient == null:
			_choose_receiver(actor, preview, parts, muzzle)
		if not _hand.is_empty() and is_instance_valid(_hand.root):
			var lift := smoothstep(contact, 0.55, t)
			var reach_weight := smoothstep(0.03, contact, t) * (1.0 - smoothstep(0.55, 0.79, t))
			var goal := _catch_point.lerp(preview.to_local(muzzle), lift)
			Reach.aim(_hand, goal, reach_weight)
			var grip := smoothstep(contact - 0.04, contact + 0.03, t) * (1.0 - smoothstep(0.45, 0.56, t))
			preview.set_hand_hold(_hand.socket, grip)
			position = actor.to_local(Reach.position(_hand)).lerp(position, smoothstep(0.43, 0.55, t))
		var flight := minf(1.0, t / contact)
		position = _origin.lerp(position, flight) + Vector3.UP * 3.4 * flight * (1.0 - flight)
	else:
		position.y -= (1.0 - smoothstep(0.0, contact, t)) * 0.46
	_prop.position = position
	_prop.rotation = Vector3(beat * 0.18, t * TAU, 0.2)
	var size := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(contact + 0.08, 0.77, t))
	_prop.scale = Vector3.ONE * maxf(0.001, size)
	_prop.visible = size > 0.01

# Intercept a shared portion on the giver's side, then bring it to the
# mouth. No grasper (or a sip) keeps the original direct transfer.
func _choose_receiver(actor: Node3D, preview: Node3D, parts: Array[Node3D], muzzle: Vector3) -> void:
	_recipient = preview
	var source := preview.to_local(actor.to_global(_origin))
	var lip := preview.to_local(muzzle)
	var best := INF
	for part in parts:
		var arm := Reach.hand(part)
		if arm.is_empty(): continue
		var cost := part.position.distance_to(source) + Reach.miss(arm, lip)
		if cost < best:
			best = cost
			_hand = arm
			var towards := (source - part.position).normalized()
			var direction := (lip - part.position).normalized() + towards + Vector3.DOWN * 0.44
			_catch_point = part.position + direction.normalized() * Reach.radius(arm) * 0.88


func _prepare_prop(actor: Node3D, food: String) -> void:
	if not is_instance_valid(_prop):
		_prop = MultiMeshInstance3D.new()
		_prop.name = "MealVoxels"
		_prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_prop.multimesh = MultiMesh.new()
		_prop.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_prop.multimesh.use_colors = true
		var cube := BoxMesh.new()
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		cube.material = material
		_prop.multimesh.mesh = cube
		_prop.multimesh.instance_count = 5
		actor.add_child(_prop)
	_prop.hide()
	var colors := ["cd2640", "ec4851", "9f1d3d", "619f3e", "b3cf56"]
	if kind in ["drink", "fill"]: colors = ["348ed8", "5acfec", "59b4f4", "bbfaff", "eaffff"]
	elif food == "eggs" or food == "milk": colors = ["dda961", "eac085", "c88e54", "fff0cf", "fffcde"]
	var points := [Vector3(-0.09, 0, 0), Vector3(0.08, 0.02, 0), Vector3(0, -0.085, 0.09), Vector3(-0.06, 0.115, 0), Vector3(0.045, 0.15, 0)]
	for i in points.size():
		var shape := Vector3.ONE * 0.17 if i < 3 else Vector3(0.13, 0.067, 0.08)
		_prop.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(shape), points[i]))
		_prop.multimesh.set_instance_color(i, Color(colors[i]))
