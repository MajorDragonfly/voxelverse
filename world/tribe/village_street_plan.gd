extends RefCounted
## A visual spanning tree on the resident graph. No extra physics grid and
## no edits to weights, connections, transport routes or paid infrastructure.
## Coordinates below are half metres in the settlement's tangent frame.
const HALF := 0.5
const MAX_CELLS := 128
const BUDGET_USEC := 1250
const STEP_HEIGHT := 0.52
var heights: Dictionary = {}
var blocked: Dictionary = {}
var connected: Array[Vector2i] = []
var goals: Dictionary = {}
var _parent: Dictionary = {}
var _cells: Dictionary = {}
var _queue := PackedInt64Array()
var _head := 0
var _root := -1

static func cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / HALF), roundi(p.z / HALF))

static func point(at: Vector2i, y: float = 0.0) -> Vector3:
	return Vector3(at.x * HALF, y, at.y * HALF)

func reserve(at: Vector2i, radius: int) -> void:
	for z in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			blocked[at + Vector2i(x, z)] = true

func begin(graph: AStar3D, frame: Transform3D, sites: Array) -> void:
	if graph.get_point_count() == 0: return
	var inverse := frame.affine_inverse()
	var portals: Array[Vector3] = []
	# Keep the landing in front of the communal bench open.
	reserve(Vector2i(0, -4), 2)
	for site: Dictionary in sites:
		var at: Vector2i = cell(site.at)
		if at == Vector2i.ZERO: continue # well on the village square
		reserve(at, 2)
		if site.has("door"):
			portals.append(site.door)
		elif site.kind != "construction":
			# Approach suppliers from the near side. A workshop front is
			# south, like the doorway of a dwelling.
			var side := Vector2i.DOWN
			if site.kind not in ["smelter", "wind_generator"]:
				side = Vector2i(-signi(at.x), 0) if absi(at.x) > absi(at.y) else Vector2i(0, -signi(at.y))
			portals.append(point(at + side * 3, site.at.y))
	_root = graph.get_closest_point(frame.origin)
	var start: Vector3 = inverse * graph.get_point_position(_root)
	if start.length() > 1.25 or blocked.has(cell(start)): return
	_cells[_root] = start
	_parent[_root] = _root
	_queue.append(_root)
	heights[cell(start)] = start.y
	for portal in portals:
		var id := graph.get_closest_point(frame * portal)
		var nearest := inverse * graph.get_point_position(id)
		# On a coarser one-metre graph a supplier's nearest cell can
		# round into its own footprint. Try the next cell on that approach.
		if blocked.has(cell(nearest)):
			var towards := (portal - nearest).normalized()
			id = graph.get_closest_point(frame * (portal + towards * 0.5))
			nearest = inverse * graph.get_point_position(id)
		if nearest.distance_to(portal) <= 0.88 and not blocked.has(cell(nearest)):
			goals[id] = cell(portal)

## Called in short slices. Only the complete network is displayed. The
## published nav graph can span 20 metres and has both half and full steps.
func advance(graph: AStar3D, inverse: Transform3D) -> bool:
	var until := Time.get_ticks_usec() + BUDGET_USEC
	var limit := _head + MAX_CELLS
	while _head < _queue.size() and not goals.is_empty():
		var id := _queue[_head]
		_head += 1
		if goals.has(id):
			_link(id, goals[id])
			goals.erase(id)
		var a: Vector3 = _cells[id]
		for next in graph.get_point_connections(id):
			if _parent.has(next): continue
			var b: Vector3 = inverse * graph.get_point_position(next)
			if blocked.has(cell(b)) or blocked.has(cell(a.lerp(b, 0.5))): continue
			if absf(b.y - a.y) > STEP_HEIGHT + 0.001: continue
			_cells[next] = b
			_parent[next] = id
			_queue.append(next)
		if _head >= limit or Time.get_ticks_usec() >= until: return false
	return true

func _link(id: int, portal: Vector2i) -> void:
	connected.append(portal)
	while id != _root:
		var a: Vector3 = _cells[id]
		var b: Vector3 = _cells[_parent[id]]
		heights[cell(a)] = a.y
		var middle := cell(a.lerp(b, 0.5))
		if middle != cell(a) and middle != cell(b):
			heights[middle] = (a.y + b.y) * 0.5
		id = _parent[id]

func paving(era: int) -> Dictionary:
	var result := {}
	for at: Vector2i in heights:
		if era <= 1:
			result[at] = heights[at]
			continue
		for z in range(-1, 2):
			for x in range(-1, 2):
				var tile := at + Vector2i(x, z)
				if not blocked.has(tile): result[tile] = heights.get(tile, heights[at])
	# Small square around the well, inlaid on the same lattice as the lanes.
	if heights.has(Vector2i.ZERO):
		for z in range(-4, 5):
			for x in range(-4, 5):
				var tile := Vector2i(x, z)
				if absi(x) + absi(z) <= 6 and not blocked.has(tile): result[tile] = heights[Vector2i.ZERO]
	return result
