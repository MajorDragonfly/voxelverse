extends Node3D
## Leaf adapter. The controller keeps movement/work/save ownership and installs
## the controls through panel.add_path_extension(). No command runs on refresh.
const Model = preload("res://world/tribe/local_path_model.gd")
const Geometry = preload("res://world/tribe/local_path_geometry.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Controls = preload("res://ui/tribe/local_path_controls.gd")
const Visual = preload("res://world/tribe/local_path_visual.gd")
var controller: Node
var controls: VBoxContainer
var _visual: Node3D
var _message_code: String = ""
var _refresh: float = 0.0

func _ready() -> void:
	_visual = Visual.new()
	add_child(_visual)
	controls = Controls.new()
	controls.runtime = self
	if controller.panel.has_method("add_path_extension"):
		controller.panel.add_path_extension(controls)

func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh > 0.0: return
	_refresh = 0.2
	if not controller.has_loaded_village():
		_visual.clear_runtime()
		return
	_visual.refresh(controller.village(), true)
	if is_instance_valid(controls) and controls.is_inside_tree(): controls.refresh()

func clear_runtime() -> void:
	_message_code = ""
	if is_instance_valid(_visual): _visual.clear_runtime()

func surface_origin_shifted(_shift: Vector3) -> void:
	# Canonical addresses are resolved against the NEW origin; no saved transforms.
	if is_instance_valid(_visual) and controller.has_loaded_village(): _visual.refresh(controller.village(), true)

func _near() -> bool:
	return controller.is_active() and controller._state.simulation_delta(1.0) > 0.0 and controller.village_body().get("village_simulation", {}).get("owner", "near") == "near"

func _body_view() -> Dictionary:
	var result: Dictionary = controller.body().duplicate(false)
	var host: Node = controller.domestication
	if is_instance_valid(host) and host.has_method("current_registry"):
		var envelope: Dictionary = result.get("domesticated_animals", {}).duplicate(false)
		envelope.registry = host.current_registry()
		result.domesticated_animals = envelope
	return result

func _selected_actor() -> CharacterBody3D:
	if controller.selected.size() != 1: return null
	return controller.actors.get(str(controller.selected[0])) as CharacterBody3D

func _problem() -> String:
	if not _near(): return "PATH_INACTIVE"
	if controller.selected.size() != 1: return "PATH_SELECT_ONE"
	var data: Dictionary = controller.village()
	if data.get("economy", {}).get("stations", {}).get("quarry", {}).is_empty(): return "PATH_NEEDS_QUARRY"
	var actor: CharacterBody3D = _selected_actor()
	if not is_instance_valid(actor) or bool(actor.get("is_dead")) or not actor.is_on_floor(): return "PATH_GROUND"
	var worker: Dictionary = controller.member_record(str(controller.selected[0]))
	if not data.project.is_empty() or worker.is_empty() or not Model._free(data, worker, _body_view()): return "PATH_BUSY"
	if data.has(Model.FIELD) and Model.completed(data) >= Model.sections(data).size(): return "PATH_COMPLETE"
	if data.get("tools") != 1 or int(data.stock.get("stone", 0)) < 1: return "PATH_MATERIAL"
	return ""

func presentation() -> Dictionary:
	var data: Dictionary = controller.village()
	var problem: String = _problem()
	return {"enabled": problem.is_empty(), "reason": problem, "message": _message_code,
		"completed": Model.completed(data), "total": Model.sections(data).size(),
		"active": Model.active(data), "progress": float(data.get("project", {}).get("progress", 0.0)) if Model.active(data) else 0.0,
		"stone": 1, "seconds": Model.WORK_SECONDS}

func command(action: String = "build") -> Dictionary:
	var problem: String = _problem()
	if action != "build": problem = "PATH_COMMAND"
	if not problem.is_empty(): return _report({"ok": false, "code": problem})
	var actor: CharacterBody3D = _selected_actor()
	# Certification happens only for this explicit player action. These callbacks
	# inspect the existing graph and live geometry; they never reposition actors.
	var certificate: Dictionary = Geometry.certify(controller.village(), _route, _ground, _safe_edge.bind(actor))
	if not certificate.ok: return _report(certificate)
	var before: Dictionary = controller.village().duplicate(true)
	var request: Dictionary = {"village_id": controller.village().id, "resident_id": str(controller.selected[0]), "action": action}
	var result: Dictionary = Model.command(controller.village(), request, {"body": _body_view(), "near": _near(), "geometry": certificate})
	if result.ok and not controller._save_economy(before): result = {"ok": false, "code": "PATH_SAVE_FAILED"}
	return _report(result)

func _report(result: Dictionary) -> Dictionary:
	_message_code = str(result.code)
	controller.status = translated(_message_code)
	controller.panel.refresh()
	if is_instance_valid(controls) and controls.is_inside_tree(): controls.refresh()
	if is_instance_valid(_visual) and controller.has_loaded_village(): _visual.refresh(controller.village(), true)
	return result

func translated(code: String) -> String:
	if code.is_empty(): return ""
	var result: String = Text.text(code)
	return Text.text("PATH_UNAVAILABLE") if result == code else result

## Root calls after its ORIGINAL base/needs calculation and BEFORE existing caps.
## displacement_speed_cap is in m/s (lookahead/delta only when the original walk
## has that cap; otherwise INF). We check the whole worst-case boosted interval,
## never just the shorter unboosted step. All caps remain in the owning _walk.
func walking_factor(actor: CharacterBody3D, direction: Vector3, delta: float, normal_speed: float, speed_limit: float = -1.0, displacement_speed_cap: float = INF, direct_cut: bool = false) -> float:
	if not _near() or not is_instance_valid(actor) or bool(actor.get("is_dead")) or not actor.is_on_floor() or speed_limit > 0.0 or direct_cut or not is_finite(delta) or delta <= 0.0 or not direction.is_finite() or direction.is_zero_approx(): return 1.0
	var path: Dictionary = controller.village().get(Model.FIELD, {})
	if path.is_empty(): return 1.0
	var speed: float = Geometry.walking_speed(normal_speed, 1.0, Geometry.MAX_FACTOR, -1.0, displacement_speed_cap)
	if speed <= 0.0: return 1.0
	var motion: Vector3 = direction.slide(actor.up_direction).normalized() * speed * delta
	return Geometry.factor(path, Space.encode(self, actor.global_position), Space.encode(self, actor.global_position + motion), true,
		{"near": true, "explicitly_paced": false, "direct_cut": false, "fresh_ground": _ground, "fresh_edge": _safe_edge.bind(actor)})

func _route(from: Dictionary, to: Dictionary) -> Array:
	if not controller.navigation.is_ready(): return []
	var points: PackedVector3Array = controller.navigation.route(Space.resolve(self, from), Space.resolve(self, to))
	var result: Array = []
	for point: Vector3 in points: result.append(Space.encode(self, point))
	if result.is_empty(): return result
	var actor: CharacterBody3D = _selected_actor()
	var first: Dictionary = _ground(result.front())
	var last: Dictionary = _ground(result.back())
	var warehouse: Dictionary = _ground(from)
	var quarry: Dictionary = _ground(to)
	if first.is_empty() or last.is_empty() or warehouse.is_empty() or quarry.is_empty(): return []
	# The existing graph permits a nearest endpoint within1.8m. Add only its
	# actual endpoint connector after a fresh real-shape collision/ground test.
	if Model.Home.distance(first.position, warehouse.position) > 0.05:
		if Model.Home.distance(first.position, warehouse.position) > 1.8 or not _safe_edge(from, result.front(), actor): return []
		result.push_front(from.duplicate(true))
	if Model.Home.distance(last.position, quarry.position) > 0.05:
		if Model.Home.distance(last.position, quarry.position) > 1.8 or not _safe_edge(result.back(), to, actor): return []
		result.append(to.duplicate(true))
	return Geometry.bounded_route(result, from, to, _safe_edge.bind(actor))

func _excluded_residents() -> Array[RID]:
	var result: Array[RID] = []
	for actor: Node in controller.actors.values():
		if is_instance_valid(actor) and actor is CollisionObject3D: result.append(actor.get_rid())
	return result

func _ground(point: Dictionary) -> Dictionary:
	var position: Vector3 = Space.resolve(self, point)
	if not Space.ground_ready(self, position): return {}
	var up: Vector3 = Space.up(self, position)
	var ray := PhysicsRayQueryParameters3D.create(position + up * 0.85, position - up * 2.0, 1)
	ray.exclude = _excluded_residents()
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty(): return {}
	return {"position": Space.encode(self, hit.position), "loaded": true, "dry": Space.dry(self, hit.position), "normal_dot": hit.normal.dot(up)}

func _safe_edge(from: Dictionary, to: Dictionary, actor: CharacterBody3D) -> bool:
	if not is_instance_valid(actor) or not actor.is_on_floor(): return false
	var start_hit: Dictionary = _ground(from)
	var end_hit: Dictionary = _ground(to)
	var actor_hit: Dictionary = _ground(Space.encode(self, actor.global_position))
	if start_hit.is_empty() or end_hit.is_empty() or actor_hit.is_empty() or not start_hit.dry or not end_hit.dry or start_hit.normal_dot < 0.9 or end_hit.normal_dot < 0.9: return false
	var start: Vector3 = Space.resolve(self, start_hit.position)
	var finish: Vector3 = Space.resolve(self, end_hit.position)
	if not start.is_finite() or not finish.is_finite() or not _ground_span(start, finish): return false
	var up: Vector3 = Space.up(self, start)
	var elevation: float = (finish - start).dot(up)
	if elevation > 0.58 or elevation < -0.85: return false
	var foot_offset: float = (actor.global_position - Space.resolve(self, actor_hit.position)).dot(actor.up_direction)
	if absf(foot_offset) > Geometry.HEIGHT: return false
	# Query the REAL resident's existing shapes at a hypothetical edge start.
	# test_move is read-only: no actor/global_transform/property is reassigned.
	var pose := Transform3D(Space.frame(self, start, -actor.global_basis.z), start + up * foot_offset)
	var motion: Vector3 = (finish - start).slide(up)
	if not actor.test_move(pose, motion): return true
	var rise: Vector3 = up * 0.55
	var raised: Transform3D = pose.translated(rise)
	return not actor.test_move(pose, rise) and not actor.test_move(raised, motion) and actor.test_move(raised.translated(motion), -up * 0.67)

func _ground_span(start: Vector3, finish: Vector3) -> bool:
	var distance: float = start.distance_to(finish)
	if not is_finite(distance) or distance > Geometry.MAX_LENGTH + Geometry.EPSILON: return false
	# Endpoint-only rays cannot detect water or absent ground inside a section
	# or a boosted step. Always include the midpoint, with at most0.1m spacing.
	var samples: int = maxi(2, ceili(distance / 0.1))
	if samples > 120: return false
	var previous: Vector3 = start
	for index in range(1, samples + 1):
		var point: Vector3 = start.lerp(finish, float(index) / samples)
		var hit: Dictionary = _ground(Space.encode(self, point))
		if hit.is_empty() or not hit.dry or hit.normal_dot < 0.9: return false
		var actual: Vector3 = Space.resolve(self, hit.position)
		if not actual.is_finite(): return false
		var rise: float = (actual - previous).dot(Space.up(self, previous))
		if rise > 0.58 or rise < -0.85: return false
		previous = actual
	return true
