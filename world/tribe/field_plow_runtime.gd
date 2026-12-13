extends Node3D
## One synchronous physical interval supplies both actors and ground blade proof.
const Model = preload("res://world/tribe/field_plow_model.gd")
const Field = preload("res://world/tribe/cultivated_field.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Text = preload("res://core/localization/ui_text.gd")
const BodyContract = preload("res://creatures/runtime/creature_body_contract.gd")
const ENTRY_MARGIN: float = 0.15
# A half-metre terrain step is within the draught animal's 0.55 m gait.
# The implement can clear it in transport, never during a productive cut.
const TRANSPORT_LIFT := 0.5
const Visual = preload("res://world/tribe/field_plow_visual.gd")
var controller: Node
var _feedback_code: String = ""
var feedback: String:
	get:
		if _feedback_code.is_empty(): return ""
		var translated: String = Text.text(_feedback_code)
		return Text.text("PLOW_UNAVAILABLE") if translated == _feedback_code else translated
var _visual: Node3D
var _identity: String = ""
var _cell: int = -1
var _phase: int = 0
var _rig_lead: float = 0.0
var _rig_side: float = 0.0
var _proof: Dictionary = {}
var _last_tick: int = -1

func _ready() -> void:
	_visual = Visual.new()
	add_child(_visual)
	_visual.hide()
	var controls := preload("res://ui/tribe/field_plow_controls.gd").new()
	controls.runtime = self
	controller.panel.add_plow_extension(controls)

func _process(_delta: float) -> void:
	if not controller.has_loaded_village() or binding().is_empty():
		_visual.hide()
		_reset_route()

func binding() -> Dictionary:
	return controller.village().get(Field.FIELD, {}).get("draught", {})

func owns_handler(id: String) -> bool:
	return binding().get("handler_id", "") == id

func owns_animal(id: String) -> bool:
	var joint: Dictionary = binding()
	if joint.get("animal_id", "") != id: return false
	var animal: Dictionary = controller.domestication.current_registry().get("animals", {}).get(id, {})
	# Existing D2 wait/home commands keep their ordinary physical semantics.
	return animal.get("order") == "follow" and animal.get("handler_id") == joint.get("handler_id")

func context(animal_id: String) -> Dictionary:
	var view: Dictionary = controller.body().duplicate(true)
	var host: Node = controller.domestication
	view[host.Saved.FIELD] = {"schema": host.Saved.SCHEMA, "registry": host.current_registry(), "sources": host.sources}
	return {"body": view, "near": controller.is_active(), "harness_ready": not sockets(host.actor_for(animal_id)).is_empty()}

func command(action: String, animal_id: String = "") -> Dictionary:
	var result: Dictionary = {"ok": false, "code": "PLOW_SELECT_ONE"}
	if controller.selected.size() == 1 and controller.is_active():
		var request: Dictionary = {"village_id": controller.village().id, "resident_id": controller.selected[0], "action": action, "animal_id": animal_id}
		var before: Dictionary = controller.village().duplicate(true)
		result = Model.command(controller.village(), request, context(animal_id if not animal_id.is_empty() else str(binding().get("animal_id", ""))))
		if result.ok and not controller._save_economy(before): result = {"ok": false, "code": "PLOW_SAVE_FAILED"}
	_feedback_code = str(result.code)
	controller.status = feedback
	_reset_route()
	controller.panel.refresh()
	return result

func sockets(actor: Node3D) -> Dictionary:
	if not is_instance_valid(actor) or not actor.has_method("plow_sockets"): return {}
	var result: Dictionary = actor.plow_sockets()
	for key: String in ["left", "right"]:
		var socket: Dictionary = result.get(key, {})
		if socket.get("id") != "harness." + key or socket.get("schema") != BodyContract.SCHEMA: return {}
		if not socket.get("world_transform") is Transform3D or not socket.get("body_transform") is Transform3D: return {}
		var pose: Transform3D = socket.world_transform
		var local_pose: Transform3D = socket.body_transform
		if not pose.is_finite() or not local_pose.is_finite() or absf(pose.basis.determinant()) < 0.000001: return {}
	return result

func _blade(animal: CharacterBody3D, approaching: bool = false) -> Dictionary:
	var mounts: Dictionary = sockets(animal)
	if mounts.is_empty(): return {}
	var left: Vector3 = mounts.left.world_transform.origin
	var right: Vector3 = mounts.right.world_transform.origin
	var rear: Vector3 = animal.plow_rear_direction()
	var point: Vector3 = (left + right) * 0.5 + rear * 1.0
	var hit: Dictionary = Space.floor_hit(animal, point, 0.85, 6.0)
	if hit.is_empty() or not Space.dry(animal, hit.position): return {}
	var excluded: Array[RID] = [animal.get_rid()]
	var handler := controller.actors.get(str(binding().get("handler_id", ""))) as CharacterBody3D
	if is_instance_valid(handler): excluded.append(handler.get_rid())
	var lift := _drawbar_lift(animal, left, right, hit, excluded, approaching)
	if lift < 0.0: return {}
	var pose: Vector3 = hit.position + animal.up_direction * lift
	_visual.update_pose(left, right, pose, animal.up_direction)
	return {"position": pose, "sockets": mounts, "raised": lift > 0.0}

func tick(member: Dictionary, actor: CharacterBody3D, delta: float, simulation_delta: float) -> void:
	var interval: int = Engine.get_physics_frames()
	if interval == _last_tick: return
	var previous_interval: int = _last_tick
	var previous_proof: Dictionary = _proof
	_last_tick = interval
	_proof = {}
	var draught: Dictionary = binding()
	var animal: CharacterBody3D = controller.domestication.actor_for(str(draught.get("animal_id", ""))) as CharacterBody3D
	# Held D2 actors skip their ordinary movement loop. On a cold load neither
	# actor has a floor contact yet, so settle physically before requiring it.
	# This applies to paused jobs only while the game itself is unpaused.
	if controller.is_active() and _settle_pair(member, actor, animal, delta):
		_visual.hide()
		_feedback_code = "PLOW_GROUND"
		_reset_route()
		return
	if draught.get("state") != "working" or not is_instance_valid(animal):
		_hold(actor, animal, "PLOW_PAUSED" if draught.get("state") == "paused" else "PLOW_ACTORS")
		return
	if member.get("stage") in ["meal", "drink"]:
		# Leave the attached animal and implement at their physical position.
		# The handler walks to the existing supplies; an empty joint proof lets
		# Work consume only the normal arrived meal/drink, never soil work.
		_hold(actor, animal, "PLOW_NEEDS")
		var arrived: bool = controller._walk(actor, str(member.id), controller.anchor(), delta, minf(float(member.hunger), float(member.hydration)), member)
		member.position = Space.encode(self, actor.global_position)
		if arrived:
			var before: Dictionary = controller.Work.snapshot(controller.village(), member)
			var needs_effects: Array = []
			controller.Work.step(controller.village(), member, simulation_delta, controller._work_rate(member), needs_effects)
			controller._apply_work_effects(member, needs_effects)
			controller.get_node("/root/ProgressionService").record_tribal_work(before, str(member.id), controller)
		return
	var index: int = Model.next_cell(controller.village())
	if index < 0:
		_hold(actor, animal, "FIELD_COMPLETE")
		return
	var identity: String = str(member.id) + ":" + str(draught.animal_id)
	var blade_before: Dictionary = _blade(animal, _phase < 3)
	if blade_before.is_empty() or not actor.is_on_floor() or not animal.is_on_floor():
		_hold(actor, animal, "PLOW_GROUND")
		return
	if _identity != identity or _cell != index:
		# Only the adjacent second half of this same straight furrow can keep
		# cutting. Cold loads, rebindings, gaps, blockage and moved actors take
		# the original wide return lane and obtain fresh physical proof.
		var straight: bool = _identity == identity and _phase == 3 and previous_interval == interval - 1 and Model.can_continue_stroke(_cell, index) and _same_physical_context(previous_proof, member, actor, animal, blade_before)
		if not straight:
			_reset_route()
			if not _calibrate_rig(animal, blade_before):
				_hold(actor, animal, "PLOW_HARNESS")
				return
		_identity = identity
		_cell = index
	var center: Vector3 = Space.resolve(self, Field.cell_position(controller.village(), index))
	var ground_from: Dictionary = Space.floor_hit(animal, Space.offset(self, center, Vector3(0, 0, -0.35)), 3.5, 7.0)
	var ground_to: Dictionary = Space.floor_hit(animal, Space.offset(self, center, Vector3(0, 0, 0.35)), 3.5, 7.0)
	if ground_from.is_empty() or ground_to.is_empty() or ground_from.normal.dot(animal.up_direction) < 0.70 or ground_to.normal.dot(animal.up_direction) < 0.70 or not Space.dry(animal, ground_from.position) or not Space.dry(animal, ground_to.position):
		_hold(actor, animal, "PLOW_GROUND")
		return
	var forward: Vector3 = (Space.offset(self, center, Vector3(0, 0, 1)) - center).slide(animal.up_direction).normalized()
	var side: Vector3 = forward.cross(animal.up_direction).normalized()
	# Wide lead-in and return lane keep the combined animal/drawbar footprint
	# outside the plot while changing direction. Only phase 3 cuts the soil.
	# Keep measured body-relative offsets fixed through the approach. A stale
	# heading must not move route goals or impose a fictional one-metre rig.
	var start: Vector3 = center - forward * (Model.STROKE_LENGTH / 2.0 + ENTRY_MARGIN / 2.0)
	var end: Vector3 = center + forward * (Model.STROKE_LENGTH / 2.0 + ENTRY_MARGIN)
	var blade_target: Vector3 = start - side * 3.0 - forward * 3.0 if _phase == 0 else start - forward * 3.0 if _phase == 1 else start if _phase == 2 else end
	var animal_target: Vector3 = blade_target + forward * _rig_lead + side * _rig_side
	var handler_target: Vector3 = animal_target + forward * 1.8
	var handler_before: Vector3 = actor.global_position
	var animal_before: Vector3 = animal.global_position
	var cutting: bool = _phase == 3
	var work_rate: float = controller._work_rate(member)
	var speed: float = Model.STROKE_LENGTH / Model.CELL_WORK * Model.WORK_MULTIPLIER * work_rate if cutting else 2.0
	if cutting and not _cut_clear(actor, animal, handler_target, animal_target):
		# Hold the whole pair before either actor moves, retaining the entered
		# furrow and paid partial work. No proof or soil work is issued here.
		actor.velocity = Vector3.ZERO
		animal.velocity = Vector3.ZERO
		member.blocked = true
		_feedback_code = "PLOW_BLOCKED"
		return
	var handler_arrived: bool = controller._walk(actor, str(member.id), handler_target, delta, minf(float(member.hunger), float(member.hydration)), member, speed, 0.06, cutting)
	var animal_arrived: bool = animal.plow_drive(animal_target, delta, speed, forward, cutting)
	member.position = Space.encode(self, actor.global_position)
	var blade_after: Dictionary = _blade(animal, not cutting)
	if blade_after.is_empty():
		_hold(actor, animal, "PLOW_GROUND")
		return
	var transported: bool = blade_before.raised or blade_after.raised
	var blocked: bool = bool(member.get("blocked", false)) or animal.status == "Weg blockiert"
	if handler_arrived and animal_arrived and _phase < 3:
		if _phase < 2:
			_phase += 1
		elif not transported and (-animal.plow_rear_direction()).dot(forward) >= 0.995:
			var contact: Vector3 = Home.local_offset(Field.cell_position(controller.village(), index), Space.encode(self, blade_after.position))
			# Both bodies arriving is insufficient: the real grounded blade must
			# still be in the lead-in, before the productive soil frontier.
			if absf(contact.x) <= Model.WIDTH and contact.z >= -Model.STROKE_LENGTH / 2.0 - ENTRY_MARGIN and contact.z <= -Model.STROKE_LENGTH / 2.0:
				_phase = 3
			elif _calibrate_rig(animal, blade_after):
				# Calibrate again only from this aligned physical pose, then make
				# another real approach; never credit a skipped entry or idle pose.
				_phase = 1
	var registry: Dictionary = controller.domestication.current_registry()
	_proof = {"schema": 1, "owner": "near", "animal_id": draught.animal_id, "handler_id": member.id, "cell": index,
		"animal": registry.get("animals", {}).get(draught.animal_id, {}).duplicate(true),
		"traits": controller.domestication.resolve_suitability(str(registry.get("animals", {}).get(draught.animal_id, {}).get("species_id", ""))),
		"animal_from": Space.encode(self, animal_before), "animal_to": Space.encode(self, animal.global_position),
		"handler_from": Space.encode(self, handler_before), "handler_to": member.position,
		"blade_from": Space.encode(self, blade_before.position), "blade_to": Space.encode(self, blade_after.position),
		"stroke_ground_from": Space.encode(self, ground_from.position), "stroke_ground_to": Space.encode(self, ground_to.position),
		"harness_ready": not sockets(animal).is_empty(), "grounded": actor.is_on_floor() and animal.is_on_floor(), "blocked": blocked or not cutting}
	# A raised interval must never provide soil work or continuity evidence,
	# even on the first frame in which the blade touches down again.
	if transported: _proof.clear()
	var effects: Array = []
	controller.Work.step(controller.village(), member, simulation_delta, work_rate, effects, _proof)
	controller._apply_work_effects(member, effects)
	_feedback_code = "PLOW_BLOCKED" if blocked else "PLOW_WORKING" if cutting else "PLOW_APPROACH"
	if cutting and handler_arrived and animal_arrived and Model.next_cell(controller.village()) == index:
		# A blocked or imperfect stroke earns only measured work. Return for a
		# further real stroke; do not fill missing time at its endpoint.
		_phase = 0

func _hold(handler: CharacterBody3D, animal: CharacterBody3D, reason: String) -> void:
	handler.velocity = Vector3.ZERO
	if is_instance_valid(animal) and owns_animal(str(binding().get("animal_id", ""))): animal.velocity = Vector3.ZERO
	if not is_instance_valid(animal) or not owns_animal(str(binding().get("animal_id", ""))) or _blade(animal).is_empty(): _visual.hide()
	_feedback_code = reason
	_reset_route()

func _reset_route() -> void:
	_phase = 0
	_rig_lead = 0.0
	_rig_side = 0.0
	_cell = -1
	_identity = ""
	_proof.clear()

# Negative means blocked. Only a low edge of the very same ground surface
# can trigger a lift. A building, tree or different body still stops the pair.
static func _drawbar_lift(animal: CharacterBody3D, left: Vector3, right: Vector3, ground: Dictionary, excluded: Array[RID], approaching: bool) -> float:
	var up := animal.up_direction
	var side := (right - left).normalized()
	var space := animal.get_world_3d().direct_space_state
	for lift: float in [0.0, TRANSPORT_LIFT]:
		var blade: Vector3 = ground.position + up * lift
		var clear := true
		for endpoints: Array in [[left, blade + up * 0.25], [right, blade + up * 0.25], [blade - side * 0.16 + up * 0.12, blade + side * 0.16 + up * 0.12]]:
			var ray := PhysicsRayQueryParameters3D.create(endpoints[0], endpoints[1], 1 | 2)
			ray.exclude = excluded
			var hit := space.intersect_ray(ray)
			if hit.is_empty(): continue
			if not approaching or lift > 0.0 or hit.rid != ground.rid: return -1.0
			if not hit.collider is StaticBody3D or hit.collider.collision_layer != 1: return -1.0
			if (Vector3(hit.position) - blade).dot(up) > TRANSPORT_LIFT + 0.001: return -1.0
			clear = false
		# Both traces and the full blade width must clear at the new pose.
		if clear: return lift
	return -1.0


func _same_physical_context(previous: Dictionary, member: Dictionary, handler: CharacterBody3D, animal: CharacterBody3D, blade: Dictionary) -> bool:
	if previous.get("owner") != "near" or previous.get("handler_id") != member.id or previous.get("animal_id") != binding().get("animal_id"): return false
	if previous.get("blocked", true) or not previous.get("grounded", false) or not previous.get("harness_ready", false): return false
	for key: String in ["handler_to", "animal_to", "blade_to"]:
		if not Home.local_place(previous.get(key), controller.village().anchor): return false
	# Re-read both live actors and ground contact. Saved paths or a previous
	# harness pose alone cannot preserve a cutting phase across a discontinuity.
	return Home.distance(previous.handler_to, Space.encode(self, handler.global_position)) <= 0.05 and Home.distance(previous.animal_to, Space.encode(self, animal.global_position)) <= 0.05 and Home.distance(previous.blade_to, Space.encode(self, blade.position)) <= 0.05

func _settle_pair(member: Dictionary, handler: CharacterBody3D, animal: CharacterBody3D, delta: float) -> bool:
	var settling: bool = false
	if not handler.is_on_floor() and not bool(handler.get("is_dead")):
		settling = true
		# _walk uses loaded-ground checks, real gravity and move_and_slide even
		# at its current horizontal target. It does not manufacture floor contact.
		controller._walk(handler, str(member.id), handler.global_position, delta, minf(float(member.hunger), float(member.hydration)), member)
		member.position = Space.encode(self, handler.global_position)
	if is_instance_valid(animal) and owns_animal(str(binding().get("animal_id", ""))) and not animal.is_dead and not animal.is_on_floor():
		settling = true
		# The animal's existing drive preserves vertical velocity, checks live
		# ground, moves physically, and records its actual canonical D2 position.
		animal.plow_drive(animal.global_position, delta, 0.0, -animal.plow_rear_direction())
	return settling

func _calibrate_rig(animal: CharacterBody3D, blade: Dictionary) -> bool:
	var forward: Vector3 = -animal.plow_rear_direction()
	var side: Vector3 = forward.cross(animal.up_direction).normalized()
	var offset: Vector3 = (animal.global_position - Vector3(blade.position)).slide(animal.up_direction)
	var lead: float = offset.dot(forward)
	var lateral: float = offset.dot(side)
	if not is_finite(lead) or not is_finite(lateral) or lead <= 0.0: return false
	_rig_lead = lead
	_rig_side = lateral
	return true

func _cut_clear(handler: CharacterBody3D, animal: CharacterBody3D, handler_target: Vector3, animal_target: Vector3) -> bool:
	var handler_offset: Vector3 = (handler_target - handler.global_position).slide(handler.up_direction)
	if handler_offset.length() >= 0.06 and not controller.home.safe_step(handler, handler_offset.normalized(), minf(1.2, handler_offset.length())): return false
	var animal_offset: Vector3 = (animal_target - animal.global_position).slide(animal.up_direction)
	return animal_offset.length() < 0.06 or Steering.safe_direction(animal, animal_offset.normalized(), animal.STEP, minf(0.5, animal_offset.length()))
