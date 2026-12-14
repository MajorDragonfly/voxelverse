extends RefCounted
## Pure placement on a copy of an already published collision surface.
## One worker owns this sampler. No scene objects or queries on the physics server.
const Cube = preload("res://world/space/cube_sphere.gd")
const Buffer = preload("res://core/multimesh_buffer.gd")
const Factory = preload("res://world/surface/planet_surface_factory.gd")
enum Form { GRASS, OATS, BLOOM, FERN, FUNGI, FLIGHT, COPSE, WINDFALL, SCREE }
const LIMIT := 384
const MAX_FLIGHT := 3
var surface: RefCounted
var faces: PackedVector3Array
var anchor: Array
var key: String
var page := 0
var wet_tile: bool
var batches: Dictionary = {}
var elapsed_us := 0
var count := 0

func _init(body: Dictionary) -> void:
	surface = Factory.create(body.duplicate(true))

func prepare(id: String, origin: Array, points: PackedVector3Array, check_water: bool) -> void:
	key = id
	anchor = origin.duplicate()
	faces = points
	wet_tile = check_water
	batches = {}
	count = 0

# Region-scale drifts cross tile edges. Do the additions in doubles before
# taking the remainder, including on an Earth-sized planet at the poles.
static func drift(p: Array) -> float:
	return 0.5 + 0.24 * sin(p[0] * 0.61 + p[1] * 0.57 - p[2] * 0.36) \
		+ 0.17 * cos(p[0] * 0.27 - p[1] * 0.65 + p[2] * 0.93) \
		+ 0.09 * sin(p[0] * 1.56 - p[1] * 0.29 - p[2] * 0.76)

static func form_for(biome: String, drift_value: float, roll: float) -> int:
	match biome:
		"forest", "dense_forest":
			if drift_value > 0.49 and roll < 0.23: return Form.COPSE
			if drift_value < 0.4 and roll < 0.13: return Form.FUNGI
			if drift_value < 0.63 and roll > 0.88: return Form.WINDFALL
			if roll > 0.65: return Form.FERN
			if drift_value > 0.76 and roll < 0.3: return Form.BLOOM
		"grassland", "savanna":
			if biome == "grassland" and drift_value > 0.64 and roll < 0.105: return Form.COPSE
			if drift_value > 0.57 and roll < (drift_value - 0.45) * 0.94: return Form.BLOOM
			if roll > (0.75 if biome == "savanna" else 0.9) and drift_value > 0.24: return Form.OATS
		"coast":
			return Form.OATS if roll < 0.32 else Form.GRASS
		_: return -1
	return Form.GRASS

func run() -> void:
	var started := Time.get_ticks_usec()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([int(surface.body.seed), key])
	var groups := {}
	var regions := {}
	var up := Cube.vector(Cube.normalized(anchor))
	var frame := Cube.frame(up)
	var radius: float = surface.body.radius
	var visitors := 0
	# Walk all faces even at high density. A hashed permutation avoids
	# filling just one end of a large tile if the instance cap is reached.
	var triangles := faces.size() / 3
	if triangles < 1: return
	var offset := rng.randi_range(0, triangles - 1)
	# A coprime stride visits every triangle and spreads the capped sample.
	var stride := 97 if triangles % 97 != 0 else 1
	for index in range(triangles):
		if count >= LIMIT: break
		var i := ((index * stride + offset) % triangles) * 3
		var edge := faces[i + 1] - faces[i]
		var side := faces[i + 2] - faces[i]
		var cross := side.cross(edge)
		var twice_area := cross.length()
		if twice_area < 0.02 or absf(cross.dot(up)) < 0.935 * twice_area: continue
		# Fold a square into the triangle and leave an inset on all three
		# sides. Rows of terrain faces should never read as planted rows.
		var a := rng.randf()
		var b := rng.randf()
		if a + b > 1.0:
			a = 1.0 - a
			b = 1.0 - b
		var point := faces[i] + edge * (0.13 + 0.61 * a) + side * (0.13 + 0.61 * b)
		var p := Cube.global_position(point, anchor)
		var wave := drift(p)
		if rng.randf() > minf(0.94, twice_area * (0.15 + 0.72 * wave)): continue
		var direction := Cube.normalized(p)
		var height: float = sqrt(p[0]*p[0] + p[1]*p[1] + p[2]*p[2]) - radius
		if height < 0.18: continue
		if wet_tile and height < surface.water_level_precise(direction) + 0.18: continue
		var local := point * frame
		var region := Vector2i(floori(local.x / 5.0), floori(local.z / 5.0))
		if not regions.has(region):
			regions[region] = surface.fields(direction, height).biome
		var biome: String = regions[region]
		var roll := rng.randf()
		var kind := form_for(biome, wave, roll)
		# Loose chips follow the published terrace tops. The scree remains
		# separate from the meadow rules, including on bare alpine patches.
		if biome in ["rocky_highlands", "alpine"] and wave > 0.39 and roll < (wave - 0.32) * 0.74:
			kind = Form.SCREE
		if kind < 0: continue
		if biome == "coast" and rng.randf() > 0.22: continue
		var yaw := rng.randf_range(-PI, PI)
		var size := rng.randf_range(0.62, 1.26) * lerpf(0.76, 1.15, wave)
		if kind == Form.FERN: size *= 1.24
		if kind == Form.SCREE: size *= 1.12
		if kind == Form.GRASS: size *= lerpf(0.96, 1.32, wave)
		var pose := Transform3D(frame.rotated(up, yaw).scaled(Vector3.ONE * size), point)
		var warmth := clampf(0.5 + sin(p[0]*0.22 - p[1]*0.32 + p[2]*0.21)*0.43 + rng.randf_range(-0.09,0.09), 0.0, 1.0)
		var dry := 0.65 if biome in ["savanna", "coast"] else 0.0
		_add(groups, kind, pose, Color(rng.randf(), warmth, dry, page / 24.0))
		count += 1
		if visitors < MAX_FLIGHT and kind == Form.BLOOM and rng.randf() < 0.11:
			_add(groups, Form.FLIGHT, pose, Color(rng.randf(), warmth, rng.randf(), page / 24.0))
			visitors += 1
	for kind: int in groups:
		var pair: Array = groups[kind]
		batches[kind] = Buffer.pack(pair[0], pair[1], true)
	faces = PackedVector3Array()
	elapsed_us = Time.get_ticks_usec() - started

static func _add(groups: Dictionary, kind: int, pose: Transform3D, custom: Color) -> void:
	if not groups.has(kind): groups[kind] = [[], []]
	groups[kind][0].append(pose)
	groups[kind][1].append(custom)
