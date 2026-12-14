extends "res://world/surface/living_planet_surface.gd"
## Versioned freshwater basins. Old v1 terrain remains byte-for-byte procedural.
## Candidate cells and centers are canonical across cube seams; bounded cache.
const VERSION: String = "living_planet_v2"
const MAX_WATER_BASINS: int = 32
const LakeWater = preload("res://world/surface/living_lake_water.gd")
var _lakes: Dictionary = {}
var _neighborhoods: Dictionary = {}
var _water_basins: Dictionary = {}
var _cell_count: int
var _cell_step: float
var _last_cell := Vector3i(-1, -1, -1)
var _nearby_lakes: Array = []


func _init(descriptor: Dictionary) -> void:
	super(descriptor)
	_cell_count = 1 << ceili(log(body.radius * 2.0 / 256.0) / log(2.0))
	_cell_step = 2.0 / _cell_count


func _feature(d: Array, reach: float = 22.0) -> Dictionary:
	# Same face and double coordinates as from_cartesian. The cell only
	# selects candidates. The metric distance is evaluated at every point.
	var radius: float = body.radius
	var center: Dictionary = Cube.from_direction(body.id, [d[0] * radius, d[1] * radius, d[2] * radius])
	var cx: int = clampi(floori((center.u + 1.0) / _cell_step), 0, _cell_count - 1)
	var cy: int = clampi(floori((center.v + 1.0) / _cell_step), 0, _cell_count - 1)
	var cell := Vector3i(center.face, cx, cy)
	if cell != _last_cell:
		if not _neighborhoods.has(cell):
			if _neighborhoods.size() >= 32: _neighborhoods.erase(_neighborhoods.keys()[0])
			_neighborhoods[cell] = _candidates(center.face, cx, cy, _cell_count, _cell_step)
		_last_cell = cell
		_nearby_lakes = _neighborhoods[cell]
	var closest: Dictionary = {}
	var nearest: float = reach
	for lake: Dictionary in _nearby_lakes:
		var delta := Vector3((d[0] - lake.direction[0]) * body.radius, (d[1] - lake.direction[1]) * body.radius, (d[2] - lake.direction[2]) * body.radius)
		var distance: float = delta.length()
		if distance < nearest:
			nearest = distance
			closest = lake.duplicate()
			closest["distance"] = distance
	return closest

func _candidates(face: int, cx: int, cy: int, count: int, step: float) -> Array:
	var result: Array = []
	for y in range(cy - 1, cy + 2):
		for x in range(cx - 1, cx + 2):
			var normalized: Dictionary = Cube.address(body.id, face, -1.0 + (x + 0.5) * step, -1.0 + (y + 0.5) * step)
			var nx: int = clampi(floori((normalized.u + 1.0) / step), 0, count - 1)
			var ny: int = clampi(floori((normalized.v + 1.0) / step), 0, count - 1)
			var key: String = "%d:%d:%d" % [normalized.face, nx, ny]
			if not _lakes.has(key):
				if _lakes.size() >= 64: _lakes.erase(_lakes.keys()[0])
				var item: Dictionary = {}
				var seed_value: int = int((str(int(body.seed)) + ":lake2:" + key).sha256_text().left(7).hex_to_int())
				if seed_value % 3 == 0:
					var direction: Array = Cube.direction(normalized.face, -1.0 + (nx + 0.5) * step, -1.0 + (ny + 0.5) * step)
					var height: float = super.height_precise(direction)
					if height > 7.0 and height < 65.0: item = {"direction": direction, "level": height - 1.5, "key": key}
				_lakes[key] = item
			if not _lakes[key].is_empty(): result.append(_lakes[key])
	return result

func height_precise(d: Array) -> float:
	var original: float = super.height_precise(d)
	var lake: Dictionary = _feature(d)
	if lake.is_empty(): return original
	return lerpf(lake.level - 2.0, original, smoothstep(8.0, 22.0, lake.distance))

func water_level_precise(d: Array) -> float:
	var lake: Dictionary = _feature(d, LakeWater.REACH)
	if lake.is_empty(): return 0.0
	if not _water_basins.has(lake.key):
		# The broad circular search also finds points outside the square lake
		# grid. Their exact level is zero without solving its 841 heights.
		var axes: Basis = Cube.frame(Cube.vector(lake.direction))
		if not LakeWater.inside_grid(LakeWater.grid_coordinates(d, lake.direction, body.radius, axes)):
			return 0.0
		_remember_basin(lake.key, LakeWater.new(self, lake))
	return _water_basins[lake.key].level_at(d)

func _remember_basin(key: String, basin: RefCounted) -> void:
	if _water_basins.size() >= MAX_WATER_BASINS: _water_basins.erase(_water_basins.keys()[0])
	_water_basins[key] = basin


## Called after the worker has joined. Completed basins contain only numeric
## samples and geometry. Noise generators and mutable caches stay per surface.
func reuse_nearby_basins(source: RefCounted, focus: Vector3) -> void:
	if source.body != body: return
	var range_squared := pow(256.0 / float(body.radius), 2)
	for key: String in source._water_basins:
		if _water_basins.has(key): continue
		var basin: RefCounted = source._water_basins[key]
		if focus.distance_squared_to(Cube.vector(basin.direction)) <= range_squared:
			_remember_basin(key, basin)


func _environment(d: Array) -> Dictionary:
	var result: Dictionary = super._environment(d)
	var level: float = water_level_precise(d)
	result.water_level = level
	result.water = result.height < level - 0.08
	result["water_kind"] = "lake" if level > 0 else "ocean"
	if result.water and level > 0: result.biome = "lake"
	return result
