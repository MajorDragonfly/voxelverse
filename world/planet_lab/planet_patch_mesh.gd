extends RefCounted

const Cube = preload("res://world/space/cube_sphere.gd")
const Voxels = preload("res://world/planet_lab/voxel_patch_builder.gd")
const CELLS: int = 16
const STRIDE: int = CELLS + 1
const COLLISION_EDGE_GUARD: float = 0.0005


static func build(tile: Dictionary, surface: RefCounted) -> Dictionary:
	return upload(build_arrays(tile, surface))


# Retained only by the active cover. Never store a render or physics
# object in a grid, and never write edge collapses back to its samples.
static func sample_grid(tile: Dictionary, surface: RefCounted) -> Dictionary:
	var vertices := PackedVector3Array()
	var ocean := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var has_water: bool = false
	var has_lake_edge := false
	var freshwater: bool = surface.body.get("surface_generation", "") == "living_planet_v2"
	for y in range(STRIDE):
		for x in range(STRIDE):
			# Scalar doubles retain individual cells even near the upper radius
			# limit. A Vector2 UV rounds distinct vertices together at high LOD.
			var u: float = float(tile.uv.x) + x * (float(tile.width) / CELLS)
			var v: float = float(tile.uv.y) + y * (float(tile.width) / CELLS)
			var precise: Array = Cube.direction(tile.face, u, v)
			var d: Vector3 = Cube.vector(precise)
			var height: float = surface.height_precise(precise)
			var water_level: float = surface.water_level_precise(precise) if surface.has_method("water_level_precise") else 0.0
			# Reuse the double direction and subtract the anchor before float conversion.
			ocean.append(local_point(precise, surface.body.radius + water_level, tile.anchor))
			vertices.append(local_point(precise, surface.body.radius + height, tile.anchor))
			normals.append(d if surface.body.get("terrain_revision", 1) >= 3 else surface.normal_at(d))
			var pigment: Color = surface.color_at(d, height)
			# The opaque ground shader can carry a freshwater edge in the
			# existing colour alpha. A buried, inactive lake stays dry.
			if freshwater and water_level > 0.0 and height < water_level + 0.35:
				pigment.a = smoothstep(-0.28, 0.35, height - water_level)
				has_lake_edge = true
			colors.append(pigment)
			has_water = has_water or height < water_level + 1.0
	if surface.body.get("terrain_revision", 1) >= 3:
		# Derive render normals from already sampled local geometry. Repeating
		# three full double-noise queries for each vertex delayed nearby tiles.
		for y in range(STRIDE):
			for x in range(STRIDE):
				var dx: Vector3 = vertices[y * STRIDE + mini(x + 1, CELLS)] - vertices[y * STRIDE + maxi(x - 1, 0)]
				var dz: Vector3 = vertices[mini(y + 1, CELLS) * STRIDE + x] - vertices[maxi(y - 1, 0) * STRIDE + x]
				# UV axes point around the outside of every cube face. The reverse
				# cross product lit distant slopes from inside the planet.
				normals[y * STRIDE + x] = dx.cross(dz).normalized()
	var grid := {"vertices": vertices, "normals": normals, "colors": colors, "ocean": ocean,
		"has_water": has_water, "has_lake_edge": has_lake_edge}
	if surface.body.get("terrain_revision", 1) >= 2 and float(tile.width) * float(surface.body.radius) / CELLS <= Voxels.MAX_CELL_WIDTH:
		grid["columns"] = Voxels.sample_columns(tile, surface)
	return grid


static func build_arrays(tile: Dictionary, surface: RefCounted, grid: Dictionary = {}) -> Dictionary:
	if grid.is_empty(): grid = sample_grid(tile, surface)
	var vertices: PackedVector3Array = grid.vertices
	var normals: PackedVector3Array = grid.normals
	var colors: PackedColorArray = grid.colors
	var ocean: PackedVector3Array = grid.ocean
	if tile.mask != 0:
		vertices = vertices.duplicate()
		normals = normals.duplicate()
		colors = colors.duplicate()
		ocean = ocean.duplicate()
	var indices := PackedInt32Array()
	# Fine boundary vertices collapse onto the coarse neighbor's actual straight
	# segments. Even samples are shared exactly, including across cube faces.
	for edge in range(4):
		if int(tile.mask) & (1 << edge) == 0:
			continue
		for step in range(1, CELLS, 2):
			var i: int = edge_index(edge, step)
			var a: int = edge_index(edge, step - 1)
			var b: int = edge_index(edge, step + 1)
			vertices[i] = (vertices[a] + vertices[b]) * 0.5
			ocean[i] = (ocean[a] + ocean[b]) * 0.5
			normals[i] = (normals[a] + normals[b]).normalized()
			colors[i] = colors[a].lerp(colors[b], 0.5)
	for y in range(CELLS):
		for x in range(CELLS):
			var a: int = y * STRIDE + x
			indices.append_array([a, a + STRIDE, a + 1, a + 1, a + STRIDE, a + STRIDE + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var land: Array = arrays.duplicate()
	if grid.has("columns"):
		land = Voxels.new().build(tile, surface, land, grid.columns, grid.has_lake_edge)
	var water: Array = []
	if grid.has_water and surface.body.kind == "planet":
		arrays[Mesh.ARRAY_VERTEX] = ocean
		arrays[Mesh.ARRAY_COLOR] = null
		var water_normals := PackedVector3Array()
		for point in ocean:
			water_normals.append(Cube.vector(Cube.global_position(point, tile.anchor)).normalized())
		arrays[Mesh.ARRAY_NORMAL] = water_normals
		water = arrays
	return {"land_arrays": land, "water_arrays": water}


static func upload(data: Dictionary) -> Dictionary:
	var land: ArrayMesh = upload_surface(data.land_arrays)
	var water: ArrayMesh
	if not data.water_arrays.is_empty():
		water = upload_surface(data.water_arrays)
	return {"mesh": land, "water": water}


static func upload_surface(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func collision_faces(arrays: Array) -> PackedVector3Array:
	# CPU-only worker preparation. Preserve the existing half-millimetre seam
	# guard exactly, without reading render buffers back on the frame thread.
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	if vertices.size() <= STRIDE * STRIDE:
		for i in range(vertices.size()):
			var x: int = i % STRIDE
			var y: int = i / STRIDE
			if x == 0 or x == CELLS or y == 0 or y == CELLS:
				vertices[i] += vertices[i].normalized() * COLLISION_EDGE_GUARD
		for i in range(indices.size()): faces[i] = vertices[indices[i]]
	else:
		for i in range(0, indices.size(), 3):
			var center: Vector3 = (vertices[indices[i]] + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0
			for corner in range(3):
				var point: Vector3 = vertices[indices[i + corner]]
				faces[i + corner] = point + (point - center).normalized() * COLLISION_EDGE_GUARD
	return faces


static func edge_index(edge: int, step: int) -> int:
	return [step, step * STRIDE + CELLS, CELLS * STRIDE + step, step * STRIDE][edge]


static func local_point(direction: Array, radius: float, anchor: Array) -> Vector3:
	return Vector3(float(direction[0]) * radius - anchor[0],
		float(direction[1]) * radius - anchor[1], float(direction[2]) * radius - anchor[2])
