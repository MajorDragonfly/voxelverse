extends RefCounted

## Secondary stands share the original roots' terrain cell and the near/far
## publication path. Never consume a draw from the original placement stream.
const Cube = preload("res://world/space/cube_sphere.gd")
const Flora = preload("res://world/visuals/scenery/flora_species_factory_v9.gd")
const OAK := "ancient_oak_v2"
const PINE := "tall_pine_v2"
const ROCK := "layered_rock_v2"
const BUSH := "dense_bush_v2"
# Per-cell limits shared with the collision capture. Four original solid
# families plus two stand variants still leave room for the soft ground layer.
const MAX_MESHES := 7
const MAX_SHAPES := 24
const MAX_STAND_MESHES := 2
const MAX_ADDITIONS := 12
const MAX_PROBES := 16
const CLEARANCE := 18.0
var _rng := RandomNumberGenerator.new()
var _groups := {}
var _occupied: Array[Vector3] = []
var _surface: RefCounted
var _anchor: Array
var _cell: Dictionary
var _biome: String
var _count := 0
var _probes := 0


# Both scenery layers only need dry ground, elevation and slope. The complete
# biome/temperature blend belongs to the cell, not to each potential root.
static func root_height(surface: RefCounted, d: Array, up: Vector3, alignment: float) -> float:
	var height: float = surface.height_precise(d)
	# This clearance also excludes all submerged samples. Skip their normals.
	if height < surface.water_level_precise(d) + 0.6: return NAN
	if surface.normal_precise(d, 2.0, height).dot(up) < alignment: return NAN
	return snappedf(height, 0.5) - 0.1


func populate(surface: RefCounted, cell: Dictionary, anchor: Array, composition: Dictionary,
		biome: String, seed_value: int, batches: Array[Dictionary]) -> int:
	_surface = surface
	_anchor = anchor
	_cell = cell
	_biome = biome
	_rng.seed = seed_value ^ 0x51d734b1
	var trees: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var solid_batches := 0
	for batch: Dictionary in batches:
		if batch.asset_id not in [OAK, PINE, BUSH, ROCK]: continue
		solid_batches += 1
		for pose: Transform3D in batch.transforms:
			_occupied.append(pose.origin)
			if batch.asset_id == ROCK: rocks.append(pose)
			if batch.asset_id in [OAK, PINE]: trees.append(pose)
	var weights: Dictionary = composition.biome_weights
	var highland := clampf(float(weights.get("rocky_highlands", 0.0)) + float(weights.get("alpine", 0.0)), 0.0, 1.0)
	var cover := smoothstep(0.13, 1.05, float(composition.tree_density))
	# Keep the biggest masses in their own biome. On the boundary a few
	# outliers step down into the meadow instead of forming a straight line.
	if highland > 0.32:
		_outcrops(rocks, highland)
	_groves(trees, cover, highland)
	if highland <= 0.32: _outcrops(rocks, highland)
	return _pack(batches, solid_batches)


func _pack(batches: Array[Dictionary], solid_batches: int) -> int:
	# Pick the most populated silhouettes independently of near-only cover.
	# Stable ties keep the generation order on both sides of the LOD boundary.
	var stands := _groups.values()
	stands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.transforms.size() > b.transforms.size())
	if stands.size() > MAX_STAND_MESHES: stands.resize(MAX_STAND_MESHES)
	# Base recipes put soft cover last, starting with grass. Under pressure
	# reuse its mesh for the smaller patches. Keep all roots and their tint.
	while batches.size() + stands.size() > MAX_MESHES:
		var cover: Dictionary = batches.pop_back()
		batches[solid_batches].transforms.append_array(cover.transforms)
		batches[solid_batches].custom.append_array(cover.custom)
	var added := 0
	for stand: Dictionary in stands:
		batches.append(stand)
		added += stand.transforms.size()
	return added


func _groves(trees: Array[Transform3D], cover: float, highland: float) -> void:
	var windward := highland > 0.36 or _biome == "coast"
	var forest := _biome in ["forest", "dense_forest"]
	if not forest and not windward and _biome != "grassland": return
	for tree in trees:
		if _full(): return
		if _rng.randf() > (0.54 if windward else 0.23 + cover): continue
		# Off-centre crescents, with a gap on the opposite side. The two
		# oak silhouettes are the spreading umbrella and a young fork.
		var angle := _rng.randf_range(-PI, PI)
		var total := 3 if forest and cover > 0.75 else (2 if forest else 1)
		for index in total:
			var narrow := index == 1 or _rng.randf() < 0.24
			var asset := PINE if windward else OAK
			var scale_value := _rng.randf_range(0.78, 1.17) if narrow else _rng.randf_range(0.88, 1.28)
			var radius := _rng.randf_range(4.5, 6.8)
			_place(tree, angle + index * 1.09, radius, asset, 2 if narrow else 1, scale_value, 3.65)
		if forest and _rng.randf() < 0.7:
			_place(tree, angle - 0.55, 2.45, BUSH, 2, _rng.randf_range(0.86, 1.20), 1.5)


func _outcrops(rocks: Array[Transform3D], highland: float) -> void:
	# A common fault direction joins separate stones. Each outcrop has a
	# broken face and a low shelf. Reserve the upright cut for isolated
	# crests rather than repeating the same two needles at every stone.
	var strike := _rng.randf_range(-PI, PI)
	for rock in rocks:
		if _full(): return
		if _rng.randf() > 0.38 + highland: continue
		var angle := strike + _rng.randf_range(-0.4, 0.4)
		var span := rock.basis.x.length()
		if highland > 0.32:
			var crest := 1 if _rng.randf() < 0.62 else 2
			_place(rock, angle, 1.35 * span, ROCK, crest, _rng.randf_range(1.05, 1.47), 0.86)
			_place(rock, angle + 0.58, 2.65 * span, ROCK, 2, _rng.randf_range(0.67, 1.03), 0.86)
		_place(rock, angle + PI, 1.78 * span, ROCK, 2, _rng.randf_range(0.54, 0.94), 0.9)
		if highland > 0.32:
			_place(rock, angle + PI - 0.5, 2.9 * span, ROCK, 2, _rng.randf_range(0.34, 0.55), 0.75)


func _full() -> bool:
	return _occupied.size() >= MAX_SHAPES or _count >= MAX_ADDITIONS or _probes >= MAX_PROBES


func _place(parent: Transform3D, angle: float, radius: float, asset: String, variant: int,
		scale_value: float, spacing: float) -> void:
	if _full(): return
	var axes := Cube.frame(parent.basis.y.normalized())
	var offset := (axes.x * cos(angle) + axes.z * sin(angle)) * radius
	var candidate := parent.origin + offset
	for point in _occupied:
		if candidate.distance_squared_to(point) < spacing * spacing: return
	var absolute := Cube.global_position(candidate, _anchor)
	var address := Cube.from_cartesian(_surface.body.id, absolute, _surface.body.radius)
	if address.face != _cell.face: return
	var u: float = (address.u + 1.0) / _cell.step - _cell.x
	var v: float = (address.v + 1.0) / _cell.step - _cell.y
	if minf(minf(u, v), minf(1.0 - u, 1.0 - v)) < 0.08: return
	# One exact terrain sample after all cheap rejections. Never copy a
	# parent's height onto the next terrace, or grow through a lake bank.
	_probes += 1
	var up := Cube.vector(Cube.normalized(absolute))
	var d := Cube.direction(address.face, address.u, address.v)
	var root_y := root_height(_surface, d, up, 0.9)
	if is_nan(root_y): return
	address.height = root_y
	var root := Cube.local_position(Cube.cartesian(address, _surface.body.radius), _anchor)
	if absf((root - parent.origin).dot(up)) > radius * 0.32 + 0.25: return
	var yaw := -angle + _rng.randf_range(-0.28, 0.28) if asset == ROCK else _rng.randf() * TAU
	var dimensions := Vector3.ONE * scale_value
	if asset == ROCK and variant == 1:
		# The catalogue hull is scaled in the same local axes as the mesh.
		# Broaden the foot along the strike, varying the height independently.
		var height := _rng.randf_range(0.52, 0.93)
		dimensions *= Vector3(1.93 - height * 0.43, height, 1.34)
	var basis := Cube.frame(up).rotated(up, yaw).scaled_local(dimensions)
	var key := asset + str(variant)
	if not _groups.has(key):
		var species := Flora.create_species_variant(_surface.terrain, _biome, asset, variant)
		_groups[key] = {"asset_id": asset, "species": species, "transforms": [], "custom": [], "secondary": true}
	_groups[key].transforms.append(Transform3D(basis, root))
	_groups[key].custom.append(Color(_rng.randf_range(0.84, 1.02), _rng.randf(), 0.5, 1.0))
	_occupied.append(root)
	_count += 1
