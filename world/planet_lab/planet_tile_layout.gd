extends RefCounted
class_name PlanetTileLayout

const Cube = preload("res://world/space/cube_sphere.gd")
const ROOT_LEVEL: int = 0
const MAX_LEVEL: int = 24
const MAX_LEAVES: int = 768
const TARGET_WIDTH: float = 32.0
const NEAR_RADIUS_METERS: float = 64.0
const SCENERY_RADIUS_METERS: float = 256.0
const SCENERY_PATCH_METERS: float = 128.0
var radius: float
var max_level: int
var root_level: int


func _init(body_radius: float) -> void:
	radius = body_radius
	root_level = 2 if radius < 50000.0 else ROOT_LEVEL
	max_level = clampi(ceili(log(radius * 2.0 / TARGET_WIDTH) / log(2.0)), root_level, MAX_LEVEL)


static func key(face: int, level: int, x: int, y: int) -> String:
	return "%d/%d/%d/%d" % [face, level, x, y]


static func patch(face: int, level: int, x: int, y: int) -> Dictionary:
	var width: float = 2.0 / (1 << level)
	return {"id": key(face, level, x, y), "face": face, "level": level, "x": x, "y": y,
		"uv": Vector2(-1.0 + x * width, -1.0 + y * width), "width": width,
		"direction": Cube.vector(Cube.direction(face, -1.0 + (x + 0.5) * width, -1.0 + (y + 0.5) * width))}


func choose(direction: Vector3, previous_masks: Dictionary = {}, view_direction: Vector3 = Vector3.ZERO) -> Dictionary:
	var retained: Dictionary = {}
	for id: String in previous_masks:
		var parts: PackedStringArray = id.split("/")
		var level: int = int(parts[1])
		var face := int(parts[0])
		var x := int(parts[2])
		var y := int(parts[3])
		# Siblings share the full path above their first known ancestor.
		for ancestor in range(level - 1, root_level - 1, -1):
			var parent := key(face, ancestor, x >> (level - ancestor), y >> (level - ancestor))
			if retained.has(parent): break
			retained[parent] = true
	# Bound memory independently of planet size. If necessary reduce the finest
	# depth, never truncate a covering set or return an unbalanced hierarchy.
	for depth in range(max_level, root_level - 1, -1):
		for history: Dictionary in ([{}] if retained.is_empty() else [retained, {}]):
			var leaves: Dictionary = {}
			for face in range(6):
				var focus: Array = [_project_focus(face, direction)]
				if view_direction != Vector3.ZERO: focus.append(_project_focus(face, view_direction))
				for y in range(1 << root_level):
					for x in range(1 << root_level):
						_select(patch(face, root_level, x, y), focus, depth, leaves, history)
			_balance(leaves)
			if leaves.size() <= MAX_LEAVES:
				return leaves
	return {}


func _project_focus(face: int, d: Vector3) -> Array:
	# Face-space distance keeps distant hierarchy decisions stable when the
	# observer moves metres on a world thousands of kilometres across.
	match face:
		0: return [-float(d.z) / d.x, float(d.y) / d.x] if d.x > 0.0 else [INF, INF]
		1: return [float(d.z) / -d.x, float(d.y) / -d.x] if d.x < 0.0 else [INF, INF]
		2: return [float(d.x) / d.y, -float(d.z) / d.y] if d.y > 0.0 else [INF, INF]
		3: return [float(d.x) / -d.y, float(d.z) / -d.y] if d.y < 0.0 else [INF, INF]
		4: return [float(d.x) / d.z, float(d.y) / d.z] if d.z > 0.0 else [INF, INF]
		_: return [-float(d.x) / -d.z, float(d.y) / -d.z] if d.z < 0.0 else [INF, INF]


func _select(tile: Dictionary, focus: Array, depth: int, leaves: Dictionary, retained: Dictionary) -> void:
	var distance: float = INF
	for point: Array in focus:
		distance = minf(distance, maxf(absf(float(tile.uv.x) + tile.width * 0.5 - point[0]),
			absf(float(tile.uv.y) + tile.width * 0.5 - point[1])))
	var reach: float = maxf(float(tile.width) * 0.8, float(tile.width) * 0.5 + NEAR_RADIUS_METERS / radius)
	# Retain terrain silhouettes beneath the visible tree/rock layer. Collision
	# detail still refines only near the observer; the existing leaf cap applies.
	var scenery: bool = false
	if float(tile.width) * radius > SCENERY_PATCH_METERS:
		# UV metres shrink near cube edges/corners. Measure this band in physical
		# space so the same 200 m view is covered on every face.
		var band: float = SCENERY_RADIUS_METERS * (1.15 if retained.has(tile.id) else 1.0)
		for point: Array in focus:
			if not is_finite(point[0]): continue
			var nearest: Array = Cube.direction(tile.face,
				clampf(point[0], tile.uv.x, float(tile.uv.x) + tile.width),
				clampf(point[1], tile.uv.y, float(tile.uv.y) + tile.width))
			var focus_direction: Array = Cube.direction(tile.face, point[0], point[1])
			if Cube.local_position(nearest, focus_direction).length() * radius < band:
				scenery = true
				break
	# Keep existing subdivisions longer than the threshold that creates them.
	# Otherwise crossing a face can discard and rebuild hundreds of far tiles.
	if retained.has(tile.id):
		reach *= 1.35
	if tile.level < depth and (distance < reach or scenery):
		for child: Dictionary in children(tile):
			_select(child, focus, depth, leaves, retained)
	else:
		leaves[tile.id] = tile


static func children(tile: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for y in range(2):
		for x in range(2):
			result.append(patch(tile.face, tile.level + 1, tile.x * 2 + x, tile.y * 2 + y))
	return result


func find_at(face: int, u: float, v: float, leaves: Dictionary) -> Dictionary:
	var address: Dictionary = Cube.from_direction("layout", Cube.direction(face, u, v))
	return find_leaf(address, leaves, root_level)


## The caller supplies canonical face coordinates. Published leaves cover a
## point at exactly one level. A floor query can skip all coarser levels.
func find_leaf(address: Dictionary, leaves: Dictionary, minimum_level: int) -> Dictionary:
	for level in range(minimum_level, max_level + 1):
		var side: int = 1 << level
		var x: int = clampi(floori((float(address.u) + 1.0) * 0.5 * side), 0, side - 1)
		var y: int = clampi(floori((float(address.v) + 1.0) * 0.5 * side), 0, side - 1)
		var id: String = key(address.face, level, x, y)
		if leaves.has(id):
			return leaves[id]
	return {}


func neighbor(tile: Dictionary, edge: int, t: float, leaves: Dictionary) -> Dictionary:
	var epsilon: float = float(tile.width) * 0.0001
	# The outside-edge offset is smaller than a Vector2 float's precision at
	# Earth scale. Keep both coordinates scalar doubles until face lookup.
	var u: float = tile.uv.x
	var v: float = tile.uv.y
	var width: float = tile.width
	match edge:
		0:
			u += t * width
			v -= epsilon
		1:
			u += width + epsilon
			v += t * width
		2:
			u += t * width
			v += width + epsilon
		3:
			u -= epsilon
			v += t * width
	return find_at(tile.face, u, v, leaves)


# 24 bits per coordinate cover MAX_LEVEL. This index exists only during
# selection. Public patch IDs, save addresses and cache keys stay unchanged.
static func _slot(face: int, level: int, x: int, y: int) -> int:
	return (((face << 5) | level) << 48) | (x << 24) | y


func _coarser(tile: Dictionary, edge: int, leaves: Dictionary, index: Dictionary) -> Dictionary:
	var level: int = tile.level
	if level == root_level: return {}
	var x: int = tile.x
	var y: int = tile.y
	# A sibling (possibly subdivided) can never be coarser.
	match edge:
		0:
			if y & 1: return {}
			y -= 1
		1:
			if not (x & 1): return {}
			x += 1
		2:
			if not (y & 1): return {}
			y += 1
		3:
			if x & 1: return {}
			x -= 1
	var side := 1 << level
	# Only a cube seam needs the projection and axis rotation.
	if x < 0 or y < 0 or x >= side or y >= side:
		return neighbor(tile, edge, 0.5, leaves)
	var face: int = tile.face
	if index.has(_slot(face, level, x, y)): return {}
	while level > root_level:
		x >>= 1
		y >>= 1
		level -= 1
		var candidate: int = _slot(face, level, x, y)
		if index.has(candidate): return index[candidate]
	return {}


func _balance(leaves: Dictionary) -> void:
	var index: Dictionary = {}
	for tile: Dictionary in leaves.values():
		index[_slot(tile.face, tile.level, tile.x, tile.y)] = tile
	for iteration in range(max_level + 1):
		var split: Dictionary = {}
		for tile: Dictionary in leaves.values():
			var mask := 0
			for edge in range(4):
				var adjacent: Dictionary = _coarser(tile, edge, leaves, index)
				if adjacent.is_empty() or adjacent.level >= tile.level: continue
				mask |= 1 << edge
				if tile.level > adjacent.level + 1: split[adjacent.id] = adjacent
			# The final pass already visits every seam. No second sweep.
			tile["mask"] = mask
		if split.is_empty(): return
		for tile: Dictionary in split.values():
			leaves.erase(tile.id)
			index.erase(_slot(tile.face, tile.level, tile.x, tile.y))
			for child: Dictionary in children(tile):
				leaves[child.id] = child
				index[_slot(child.face, child.level, child.x, child.y)] = child


func edge_mask(tile: Dictionary, leaves: Dictionary) -> int:
	var mask: int = 0
	for edge in range(4):
		var adjacent: Dictionary = neighbor(tile, edge, 0.5, leaves)
		if not adjacent.is_empty() and adjacent.level < tile.level:
			mask |= 1 << edge
	return mask
