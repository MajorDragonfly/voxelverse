extends SceneTree
## Pure geometry/callback contracts. This is not live navigation/play evidence.
const Geometry = preload("res://world/tribe/local_path_geometry.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var anchor: Dictionary = _anchor()
	var bend: Dictionary = Home.offset_place(anchor, Vector3(0.7, 0, 0))
	var finish: Dictionary = Home.offset_place(bend, Vector3(0, 0, 1.6))
	var data: Dictionary = _data(anchor, finish)
	var before: String = JSON.stringify(data)
	var certificate: Dictionary = Geometry.certify(data, _route([anchor, bend, finish]), _ground, _safe)
	_expect(certificate.ok, "Existing canonical bent corridor was rejected: " + certificate.code)
	if certificate.ok:
		_expect(certificate.quarry_id == data.economy.stations.quarry.id and certificate.sections.size() == 3, "Short final paid section was free or quarry identity changed")
		_expect(certificate.sections[0].points.any(func(point: Dictionary) -> bool: return Home.distance(point, _ground(bend).position) <= Geometry.EPSILON), "Ground subdivision cut the original navigation turn")
		_expect(absf(float(certificate.sections.back().length) - 0.3) < 0.001, "Final section did not retain its actual shorter arc")
		var sum: float = 0.0
		for section: Dictionary in certificate.sections:
			sum += float(section.length)
			_expect(section.length > 0.0 and section.length <= 1.00001, "A paid section exceeded one metre")
		_expect(absf(sum - 2.3) < 0.001, "Subdividing changed the corridor arc length")
	_expect(JSON.stringify(data) == before, "Certification mutated the village or source")
	_expect(not Geometry.certify(data, _route([anchor, finish]), _ground, func(_a: Dictionary, _b: Dictionary) -> bool: return false).ok, "Unsafe live capsule edge was certified")
	_expect(not Geometry.certify(data, _route([anchor, finish]), _wet_ground, _safe).ok, "Wet ground was certified")
	_expect(not Geometry.certify(data, _route([anchor, finish]), _unloaded_ground, _safe).ok, "Unloaded ground was certified")
	_expect(not Geometry.certify(data, _route([anchor, finish]), _steep_ground, _safe).ok, "Unsafe ground normal was certified")
	_expect(not Geometry.certify(data, Callable(), _ground, _safe).ok, "Missing live navigation callback was inferred")
	var missing_end: Dictionary = Home.offset_place(finish, Vector3(0, 0, -0.3))
	_expect(not Geometry.certify(data, _route([anchor, missing_end]), _ground, _safe).ok, "Nearest navigation sample invented an uncertified quarry connector")
	var mismatch: Dictionary = data.duplicate(true)
	mismatch.deposits.stone.position = Home.offset_place(finish, Vector3(0.5, 0, 0))
	_expect(not Geometry.certify(mismatch, _route([anchor, finish]), _ground, _safe).ok, "Station wrapper substituted another stone source")
	var distant: Dictionary = Home.offset_place(anchor, Vector3(0, 0, 12.1))
	_expect(not Geometry.certify(_data(anchor, distant), _route([anchor, distant]), _ground, _safe).ok, "Overlong corridor was clipped or accepted")
	var foreign: Dictionary = finish.duplicate(true)
	foreign.body_id = "body_foreign"
	_expect(not Geometry.certify(data, _route([anchor, foreign]), _ground, _safe).ok, "Foreign canonical body entered the corridor")
	var seam: Dictionary = Cube.address("body_path_geometry", 0, 0.9999999, 0.1, 25.0)
	seam.radius = 6371000.0
	var across: Dictionary = Home.offset_place(seam, Vector3(0, 0, -2.25))
	var seam_certificate: Dictionary = Geometry.certify(_data(seam, across), _route([seam, across]), _ground, _safe)
	_expect(seam.face != across.face and seam_certificate.ok and seam_certificate.sections.size() == 3, "Canonical face seam broke short spherical subdivision")
	_nonflat_ground()
	_detour_fallback(anchor)
	_contact(anchor)
	_speed()
	print(JSON.stringify({"checks": checks, "failures": failures, "scope": "Pure canonical/callback geometry; no live-world acceptance"}))
	print("LOCAL_PATH_GEOMETRY_PASSED" if failures.is_empty() else "LOCAL_PATH_GEOMETRY_FAILED")
	quit(0 if failures.is_empty() else 1)

func _contact(anchor: Dictionary) -> void:
	var end: Dictionary = Home.offset_place(anchor, Vector3(0, 0, 2.3))
	var result: Dictionary = Geometry.certify(_data(anchor, end), _route([anchor, end]), _ground, _safe)
	_expect(result.ok, "Contact fixture corridor was rejected")
	if not result.ok: return
	var path: Dictionary = {"schema": 1, "sections": result.sections, "receipts": ["section_paid_0"]}
	var context: Dictionary = {"near": true, "explicitly_paced": false, "fresh_ground": _ground, "fresh_edge": _safe}
	var first: Dictionary = Home.offset_place(anchor, Vector3(0, 0.02, 0.2))
	var last: Dictionary = Home.offset_place(anchor, Vector3(0, 0.02, 0.8))
	_expect(Geometry.factor(path, first, last, true, context) == 1.2, "Actual grounded interval inside one paid footprint lost its bounded factor")
	_expect(Geometry.factor(path, first, Home.offset_place(anchor, Vector3(0, 0.02, 1.2)), true, context) == 1.0, "An interval crossing an unbuilt section gained a whole fast frame")
	path.receipts.append("section_paid_1")
	_expect(Geometry.factor(path, first, Home.offset_place(anchor, Vector3(0, 0.02, 1.8)), true, context) == 1.2, "Union of adjacent paid footprints was treated as a gap")
	_expect(Geometry.factor(path, first, last, false, context) == 1.0, "Airborne actor gained a road factor")
	for side: float in [-0.251, 0.251]:
		_expect(Geometry.factor(path, Home.offset_place(first, Vector3(side, 0, 0)), Home.offset_place(last, Vector3(side, 0, 0)), true, context) == 1.0, "Beside-path actor gained a factor")
	for height: float in [-0.16, 0.16]:
		_expect(Geometry.factor(path, Home.offset_place(anchor, Vector3(0, height, 0.2)), Home.offset_place(anchor, Vector3(0, height, 0.8)), true, context) == 1.0, "Above/below certified ground gained a factor")
	_expect(Geometry.factor(path, first, first, true, context) == 1.0, "Standing without a movement interval gained a factor")
	var far: Dictionary = context.duplicate()
	far.near = false
	_expect(Geometry.factor(path, first, last, true, far) == 1.0, "Far travel gained a near contact bonus")
	var paced: Dictionary = context.duplicate()
	paced.explicitly_paced = true
	_expect(Geometry.factor(path, first, last, true, paced) == 1.0, "Explicit pace gained a bonus")
	paced.explicitly_paced = false
	paced.direct_cut = true
	_expect(Geometry.factor(path, first, last, true, paced) == 1.0, "Physical plow cut gained a walking bonus")
	var stale: Dictionary = context.duplicate()
	stale.fresh_ground = _wet_ground
	_expect(Geometry.factor(path, first, last, true, stale) == 1.0, "Saved ground proof survived new water")
	stale.fresh_ground = _ground
	stale.fresh_edge = func(_a: Dictionary, _b: Dictionary) -> bool: return false
	_expect(Geometry.factor(path, first, last, true, stale) == 1.0, "Built path bypassed a new actual obstruction")
	stale.erase("fresh_edge")
	_expect(Geometry.factor(path, first, last, true, stale) == 1.0, "Missing fresh collision proof was treated as permission")
	var foreign: Dictionary = last.duplicate(true)
	foreign.body_id = "body_foreign"
	_expect(Geometry.factor(path, first, foreign, true, context) == 1.0, "Movement on a different body gained a factor")
	var overlap: Dictionary = path.duplicate(true)
	overlap.sections = [result.sections[0], result.sections[0]]
	_expect(Geometry.factor(overlap, first, last, true, context) == 1.2, "Overlapping paid geometry stacked the factor")
	var unpaid: Dictionary = path.duplicate(true)
	unpaid.receipts = []
	_expect(Geometry.factor(unpaid, first, last, true, context) == 1.0, "Certified but unpaid corridor gained a factor")
	# Both endpoints are paid; the real interval between them crosses a hole.
	var gap: Dictionary = {"schema": 1, "sections": [_section(anchor, 0.0, 0.4), _section(anchor, 0.6, 1.0)], "receipts": ["paid_a", "paid_b"]}
	_expect(Geometry.factor(gap, first, last, true, context) == 1.0, "Endpoint-only contact jumped an unbuilt middle gap")

func _speed() -> void:
	_expect(absf(Geometry.walking_speed(3.8, 1.0, 1.2) - 4.56) < 0.00001, "Healthy near road speed exceeded/lost its20percent bound")
	_expect(absf(Geometry.walking_speed(3.8, 0.6, 1.2) - 2.736) < 0.00001, "Road erased the original needs slowdown")
	_expect(Geometry.walking_speed(3.8, 1.0, 1.2, 0.35) == 0.35, "Explicit slow pace was increased")
	_expect(Geometry.walking_speed(3.8, 1.0, 1.2, -1.0, 0.08) == 0.08, "Exact-arrival/displacement cap was increased")
	_expect(Geometry.walking_speed(3.8, 1.0, 10.0) <= 4.56001, "Malformed input stacked or exceeded1.20")
	_expect(absf(Geometry.walking_speed(3.8, 0.6, 1.2, -1.0, INF, true) - 2.28) < 0.00001, "Explicit paced move gained the road bonus without a speed_limit")

func _anchor() -> Dictionary:
	var value: Dictionary = Cube.address("body_path_geometry", 0, 0.0, -0.88, 25.0)
	value.radius = 6371000.0
	return value

func _data(anchor: Dictionary, target: Dictionary) -> Dictionary:
	return {"anchor": anchor.duplicate(true), "economy": {"stations": {"quarry": {"id": "workplace_actual_quarry", "position": target.duplicate(true)}}},
		"deposits": {"stone": {"id": "resource_actual_stone", "position": target.duplicate(true)}}}

func _route(points: Array) -> Callable:
	return func(_from: Dictionary, _to: Dictionary) -> Array: return points.duplicate(true)

func _ground(point: Dictionary) -> Dictionary:
	var position: Dictionary = point.duplicate(true)
	position.height = 25.0
	return {"position": position, "loaded": true, "dry": true, "normal_dot": 1.0}

func _wet_ground(point: Dictionary) -> Dictionary:
	var result: Dictionary = _ground(point)
	result.dry = false
	return result

func _unloaded_ground(point: Dictionary) -> Dictionary:
	var result: Dictionary = _ground(point)
	result.loaded = false
	return result

func _steep_ground(point: Dictionary) -> Dictionary:
	var result: Dictionary = _ground(point)
	result.normal_dot = 0.89
	return result

func _safe(_from: Dictionary, _to: Dictionary) -> bool:
	return true

func _detour_fallback(anchor: Dictionary) -> void:
	var finish: Dictionary = Home.offset_place(anchor, Vector3(0, 0, 3.9))
	var bend: Dictionary = Home.offset_place(anchor, Vector3(10.0, 0, 0))
	var detour: Array = [anchor, bend, finish]
	var direct: Array = Geometry.bounded_route(detour, anchor, finish, _safe)
	_expect(direct.size() == 2 and Home.distance(direct.front(), anchor) <= Geometry.EPSILON and Home.distance(direct.back(), finish) <= Geometry.EPSILON, "A live-safe bounded direct corridor retained an over-cap navigation detour")
	var accepted: Dictionary = Geometry.certify(_data(anchor, finish), _route(direct), _ground, _safe)
	_expect(accepted.ok and accepted.sections.size() == 4, "Direct detour fallback bypassed ordinary paid geometry certification: " + accepted.code)
	var blocked: Array = Geometry.bounded_route(detour, anchor, finish, func(_a: Dictionary, _b: Dictionary) -> bool: return false)
	_expect(blocked == detour and Geometry.certify(_data(anchor, finish), _route(blocked), _ground, _safe).code == "PATH_LENGTH", "Unsafe direct span replaced or shortened the navigation detour")
	var normal_bend: Dictionary = Home.offset_place(anchor, Vector3(0.7, 0, 0))
	var normal: Array = [anchor, normal_bend, finish]
	_expect(Geometry.bounded_route(normal, anchor, finish, _safe) == normal, "A normal within-cap graph route was replaced")
	var distant: Dictionary = Home.offset_place(anchor, Vector3(0, 0, 12.1))
	var distant_detour: Array = [anchor, bend, distant]
	_expect(Geometry.bounded_route(distant_detour, anchor, distant, _safe) == distant_detour, "A direct corridor above the 12m cap was shortened")

func _section(anchor: Dictionary, start: float, finish: float) -> Dictionary:
	var from: Dictionary = Home.offset_place(anchor, Vector3(0, 0, start))
	var to: Dictionary = Home.offset_place(anchor, Vector3(0, 0, finish))
	from.height = 25.0
	to.height = 25.0
	return {"from": from, "to": to, "length": finish - start, "points": [from, to]}

func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _nonflat_ground() -> void:
	# NativePath1's actual frozen route and measured ground control points.
	# Interpolating the observed floor between them is a pure regression fixture,
	# not a claim that this callback replaces a live terrain/capsule certificate.
	var warehouse: Dictionary = _native_point(0.0, 25.328592190519)
	var quarry: Dictionary = _native_point(-0.000000627245644653918, 25.5600002044812)
	var raw: Array = [_native_point(0.0, 25.368592643179),
		_native_point(-0.000000104540946715231, 25.4511864921078),
		_native_point(-0.000000313622834789228, 25.5599994938821),
		_native_point(-0.000000522704724648688, 25.5600001439452),
		_native_point(-0.000000627245669578426, 25.5600003600121)]
	var old_boundary: Dictionary = _native_point(-0.000000207060043762796, 25.4445407055318)
	var first: Dictionary = _native_ground(raw[0]).position
	var turn: Dictionary = _native_ground(raw[1]).position
	var projected_old: Dictionary = _native_ground(old_boundary).position
	_expect(Home.distance(first, turn) + Home.distance(turn, projected_old) > 1.0 + Geometry.EPSILON, "Native counterexample no longer reproduces projection enlarging an analytic metre")
	var result: Dictionary = Geometry.certify(_data(warehouse, quarry), _route(raw), _native_ground, _safe)
	_expect(result.ok, "Measured uneven floor could not find certified actual metre boundaries: " + result.code)
	if result.ok:
		_expect(result.sections.size() == 4, "Uneven actual corridor lost its paid nonempty final section")
		for index in range(result.sections.size()):
			var section: Dictionary = result.sections[index]
			_expect(section.length > 0.0 and section.length <= 1.0 + Geometry.EPSILON, "Ground projection enlarged a computed paid section")
			if index < result.sections.size() - 1:
				_expect(absf(float(section.length) - 1.0) <= Geometry.EPSILON, "A non-final paid section was left underfilled")
			for point: Dictionary in section.points:
				_expect(Home.distance(point, _native_ground(point).position) <= Geometry.EPSILON, "Boundary was computed in the air instead of on the actual fixture floor")
	# A real height discontinuity need not contain a one-metre boundary. Reject
	# after bounded bisection instead of loosening the section/tolerance rules.
	var anchor: Dictionary = _anchor()
	var end: Dictionary = Home.offset_place(anchor, Vector3(0, 0, 1.2))
	end.height = 25.1
	_expect(not Geometry.certify(_data(anchor, end), _route([anchor, end]), _jump_ground, _safe).ok, "An unfillable floor jump bypassed metre-boundary convergence")

func _native_point(u: float, height: float) -> Dictionary:
	var result: Dictionary = Cube.address("body_native_path_regression", 0, u, -0.88, height)
	result.radius = 6371000.0
	return result

func _native_ground(point: Dictionary) -> Dictionary:
	var controls: Array = [[0.0, 25.3085924210027], [0.000000104540947699759, 25.3911865223199],
		[0.000000207060041838470, 25.4743907935917], [0.000000313622837742822, 25.4999993564561],
		[0.000000522704729571357, 25.4999998379499], [0.000000627245650561101, 25.5000003064051]]
	var coordinate: float = -float(point.u)
	var height: float = float(controls.back()[1])
	for index in range(controls.size() - 1):
		if coordinate <= float(controls[index + 1][0]):
			var fraction: float = clampf((coordinate - float(controls[index][0])) / (float(controls[index + 1][0]) - float(controls[index][0])), 0, 1)
			height = lerpf(float(controls[index][1]), float(controls[index + 1][1]), fraction)
			break
	var position: Dictionary = point.duplicate(true)
	position.height = height
	return {"position": position, "loaded": true, "dry": true, "normal_dot": 0.98}

func _jump_ground(point: Dictionary) -> Dictionary:
	var position: Dictionary = point.duplicate(true)
	position.height = 25.1 if Home.local_offset(_anchor(), point).z >= 0.999 else 25.0
	return {"position": position, "loaded": true, "dry": true, "normal_dot": 1.0}
