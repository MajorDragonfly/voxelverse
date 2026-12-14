extends Node3D
## Scene-only streets. A fixed child keeps the batches alive across stock,
## orders and language changes. No collision, production, save or speed bonus.
const Plan = preload("res://world/tribe/village_street_plan.gd")
const Forms = preload("res://world/tribe/village_dressing.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Model = preload("res://world/tribe/local_path_model.gd")
const SIDES := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const SETTS := [Color("988679"), Color("a08c79"), Color("b1977b"), Color("957e68")]
const SLABS := [Color("797686"), Color("85808a"), Color("777783"), Color("89828a")]
const IRON := Color("2c3949")
const GOLD := Color("efa93e")
const COPPER := Color("176963")
const OAK := Color("75412e")
var _era := 0
var _sites: Array = []
var _plan: RefCounted
var _graph: AStar3D
var _targets: Dictionary = {}
var _tiles: Array = []
var _floor: Dictionary = {}
var _cursor := 0
var _started := false
var _paving: RefCounted
var _street: RefCounted
var _glass: RefCounted
var _lamps: Array[Vector2i] = []
var connections := 0
var _laid: Dictionary = {}

func _exit_tree() -> void:
	if not _laid.is_empty():
		get_tree().call_group(&"home_meadow", &"street_cover", self, false)

func covers_plant(world: Vector3, radius: float = 0.15) -> bool:
	var p := to_local(world)
	var at := Plan.cell(p)
	if _laid.has(at): return true
	# Test actual distance to the nearest paving edge, including corners.
	# Only the small neighbourhood touched by this plant needs a lookup.
	var reach := ceili(radius / Plan.HALF)
	for z in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var other := at + Vector2i(x, z)
			if not _laid.has(other): continue
			var d := (p - Plan.point(other)).abs()
			var dx := maxf(d.x - Plan.HALF * 0.5, 0.0)
			var dz := maxf(d.z - Plan.HALF * 0.5, 0.0)
			if dx*dx + dz*dz < radius*radius: return true
	return false

func sync(data: Dictionary, phase: int) -> void:
	var center := Home.vector(data.anchor)
	var sites: Array = []
	for home: Dictionary in data.housing.homes + data.husbandry.pens:
		sites.append({"kind": home.kind, "at": Home.vector(home.position) - center,
			"door": Home.vector(home.entrance) - center})
	for key: String in data.economy.stations:
		sites.append({"kind": key, "at": Home.vector(data.economy.stations[key].position) - center})
	for key in ["wood", "food", "stone"]:
		if data.deposits.has(key):
			sites.append({"kind": key, "at": Home.vector(data.deposits[key].position) - center})
	if data.project.has("position") and data.project.get("kind") != Model.KIND:
		sites.append({"kind": "construction", "at": Home.vector(data.project.position) - center})
	if _sites == sites and _era == phase and position == center: return
	position = center
	_sites = sites
	_era = phase
	_restart()

func _restart() -> void:
	_plan = Plan.new()
	_graph = null
	_started = false
	_targets.clear()
	_tiles.clear()
	_floor.clear()
	_lamps.clear()
	_paving = Forms.new()
	_street = Forms.new()
	_glass = Forms.new()
	_cursor = 0

func advance(nav: RefCounted) -> void:
	if _plan == null or nav == null or not nav.is_ready(): return
	if _graph != null and _graph != nav.graph: _restart()
	if _graph == null:
		_graph = nav.graph
		_plan.begin(_graph, global_transform, _sites)
		return
	if not _started:
		if not _plan.advance(_graph, global_transform.affine_inverse()): return
		_targets = _plan.paving(_era)
		_tiles = _targets.keys()
		_started = true
		return
	var deadline := Time.get_ticks_usec() + Plan.BUDGET_USEC
	var limit := mini(_tiles.size() * 2, _cursor + 24)
	while _cursor < limit:
		if _cursor < _tiles.size():
			_sample(_tiles[_cursor])
		else:
			var at: Vector2i = _tiles[_cursor - _tiles.size()]
			if _floor.has(at): _tile(at, _floor[at])
		_cursor += 1
		if Time.get_ticks_usec() >= deadline: return
	if _cursor < _tiles.size() * 2: return
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_paving.finish(self, "Ground", false)
	_street.finish(self, "StreetFurniture")
	var lamps: MultiMeshInstance3D = _glass.finish(self, "Lanterns", false)
	if lamps != null:
		lamps.material_override.emission_enabled = true
		lamps.material_override.emission = Color("ffa949")
		lamps.material_override.emission_energy_multiplier = 1.15
	connections = _plan.connected.size()
	_plan = null
	_graph = null
	_laid = _floor
	_floor = {}
	get_tree().call_group(&"home_meadow", &"street_cover", self, true)
	_targets.clear()
	_tiles.clear()

func _sample(at: Vector2i) -> void:
	# A broad shoulder must not hang over a bank or cover an unwalkable drop.
	var p := Plan.point(at, _targets[at])
	var hit := Space.floor_hit(self, to_global(p), 0.56, 0.80)
	if hit.is_empty() or hit.normal.dot(global_basis.y) < 0.9: return
	var y := to_local(hit.position).y
	if absf(y - p.y) > 0.38 or not Space.dry(self, hit.position, 0.20): return
	_floor[at] = y

func _tile(at: Vector2i, y: float) -> void:
	var p := Plan.point(at, y)
	var die := absi(at.x * 47 + at.y * 59 + at.x * at.y * 7)
	var square := absi(at.x) + absi(at.y)
	if _era <= 1:
		var tint := Forms.SAND.lerp(Forms.MARL, (die % 5) * 0.15)
		_paving.box(p + Vector3.DOWN * 0.018, Vector3(0.55, 0.064, 0.55), tint, sin(die) * 0.075)
		for side: Vector2i in SIDES:
			if _floor.has(at + side): continue
			var edge := p + Plan.point(side) * 0.64
			_paving.box(edge, Vector3(0.16, 0.036, 0.16), tint)
			_paving.box(edge + Plan.point(side) * 0.26, Vector3(0.089, 0.028, 0.10), Forms.MARL)
		return
	var city := _era >= 3
	var shade: Color = (SLABS if city else SETTS)[die % 4]
	var edge := false
	for side: Vector2i in SIDES:
		if _floor.has(at + side) and absf(_floor[at + side] - y) < 0.18: continue
		edge = true
		var curb := Vector3(0.095, 0.113, 0.486) if side.x else Vector3(0.486, 0.113, 0.095)
		_paving.box(p + Plan.point(side) * 0.39 + Vector3.DOWN * 0.013, curb,
			Color("e4c795") if city else Color("c29b6d"))
	_paving.box(p + Vector3.DOWN * 0.045, Vector3(0.5, 0.098, 0.5), Color("514855"))
	if square == 3:
		shade = COPPER if at.x * at.y != 0 else GOLD
	elif square < 3: shade = Color("ccb28a")
	if city:
		_paving.box(p + Vector3.DOWN * 0.009, Vector3(0.481, 0.068, 0.481), shade)
	else:
		for i in 2:
			_paving.box(p + Vector3(0.125 - i * 0.25, -0.01, 0), Vector3(0.232, 0.073, 0.475),
				shade if i == 0 else shade.darkened(0.08))
	if edge and square > 6 and not _plan.heights.has(at) and _lamps.size() < 7:
		_lamp(at, p, city)

func _lamp(at: Vector2i, p: Vector3, city: bool) -> void:
	# Stay on the shoulder. Keep doors, work faces and every lane centre open.
	for near in _lamps:
		if near.distance_squared_to(at) < 100: return
	for site: Dictionary in _sites:
		if (site.at - p).slide(Vector3.UP).length_squared() < 5.3: return
		if site.has("door") and (site.door - p).slide(Vector3.UP).length_squared() < 1.8: return
	_lamps.append(at)
	var color := IRON if city else OAK
	var h := 1.94 if city else 1.52
	_street.box(p + Vector3.UP * 0.14, Vector3(0.31, 0.28, 0.31), color)
	_street.box(p + Vector3.UP * h * 0.5, Vector3(0.12, h, 0.12), color)
	for height in [0.27, h - 0.24]:
		_street.box(p + Vector3.UP * height, Vector3(0.18, 0.09, 0.18), GOLD)
	p += Vector3.UP * h
	_street.box(p, Vector3(0.40, 0.09, 0.40), color)
	_glass.box(p + Vector3.UP * 0.24, Vector3(0.31, 0.41, 0.31), Color("ffdb83"))
	for x in [-1, 1]:
		for z in [-1, 1]:
			_street.box(p + Vector3(x * 0.16, 0.24, z * 0.16), Vector3(0.045, 0.45, 0.045), color)
	_street.box(p + Vector3.UP * 0.48, Vector3(0.49, 0.10, 0.49), color)
	_street.box(p + Vector3.UP * 0.58, Vector3(0.31, 0.10, 0.31), COPPER if city else OAK)
	_street.box(p + Vector3.UP * 0.69, Vector3(0.13, 0.14, 0.13), GOLD)
