extends RefCounted
## A visual spanning tree on the resident graph. No extra physics grid and
## no edits to weights, connections, transport routes or paid infrastructure.
## Coordinates below are half metres in the settlement's tangent frame.
const HALF := 0.5
const MAX_CELLS := 128
const BUDGET_USEC := 1250
const STEP_HEIGHT := 0.52
# Stored sites can share a construction plane above the feet of residents.
# Use the same vertical search window as GameplaySpace.floor_hit().
const MAX_DROP := 2.4
const MAX_RISE := 1.2
var heights: Dictionary = {}
var blocked: Dictionary = {}
var connected: Array[Vector2i] = []
var goals: Dictionary = {}
var _options: Dictionary = {}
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
	for site: Dictionary in sites:
		var at: Vector2i = cell(site.at)
		if at == Vector2i.ZERO: continue
		if site.has("door"):
			portals.append(site.door)
		elif site.kind != "construction":
			# Approach suppliers from the near side. A workshop front is
			# south, like the doorway of a dwelling.
			var side := Vector2i.DOWN
			if site.kind not in ["smelter", "wind_generator"]:
				side = Vector2i(-signi(at.x), 0) if absi(at.x) > absi(at.y) else Vector2i(0, -signi(at.y))
			# Compact plots can put the preferred stop in the neighbour's
			# footprint. Suppliers can be served from another open side.
			var turn := Vector2i(-side.y, side.x)
			var stops: Array[Vector3] = []
			for approach: Vector2i in [side, turn, -turn, -side]:
				var stop := at + approach * 3
				if not blocked.has(stop): stops.append(point(stop, site.at.y))
			if not stops.is_empty():
				portals.append(stops[0])
				_options[cell(stops[0])] = stops.slice(1)
	_root = graph.get_closest_point(frame.origin)
	var start: Vector3 = inverse * graph.get_point_position(_root)
	if not _near_ground(start, 1.25) or blocked.has(cell(start)):
		# The nest or the well can occupy the centre. Begin at a free
		# landing in front, then try the two sides. Never invent edges
		# through the centre or use a distant graph component.
		var found := false
		for side: Vector2i in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var landing := point(side * 3)
			_root = graph.get_closest_point(frame * landing)
			start = inverse * graph.get_point_position(_root)
			if not _near_ground(start - landing, 0.8) or blocked.has(cell(start)): continue
			found = true
			break
		if not found: return
	_cells[_root] = start
	_parent[_root] = _root
	_queue.append(_root)
	heights[cell(start)] = start.y
	for portal in portals:
		# Query in the plane of the graph. The selected point still has to
		# lie below this entrance, and be reachable over real walkable edges.
		var query := Vector3(portal.x, start.y, portal.z)
		var id := graph.get_closest_point(frame * query)
		var nearest := inverse * graph.get_point_position(id)
		# On a coarser one-metre graph a supplier's nearest cell can
		# round into its own footprint. Try the next cell on that approach.
		if blocked.has(cell(nearest)):
			var towards := (query - nearest).slide(Vector3.UP).normalized()
			id = graph.get_closest_point(frame * (query + towards * 0.5))
			nearest = inverse * graph.get_point_position(id)
		var at := cell(portal)
		if _near_ground(nearest - portal, 0.88) and not blocked.has(cell(nearest)):
			goals[id] = at
		elif _options.has(at):
			# The preferred stop might be absent from the graph altogether.
			goals[-1 - goals.size()] = at

static func _near_ground(offset: Vector3, radius: float) -> bool:
	return offset.y >= -MAX_DROP and offset.y <= MAX_RISE and Vector2(offset.x, offset.z).length() <= radius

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
	# A stop in a gap between buildings may exist but be isolated. Try
	# other faces against the already explored tree. Never cross a wall,
	# start a second search, or move a dwelling's entrance to another side.
	for missing in goals.keys():
		var at: Vector2i = goals[missing]
		goals.erase(missing)
		for stop: Vector3 in _options.get(at, []):
			var flat := Vector3(stop.x, _cells[_root].y, stop.z)
			var id := graph.get_closest_point(inverse.affine_inverse() * flat)
			if not _cells.has(id) or not _near_ground(_cells[id] - stop, 0.88): continue
			_link(id, cell(stop))
			break
		if Time.get_ticks_usec() >= until: return false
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
	elif _cells.has(_root):
		# Keep the inlaid approach in front of the occupied centre.
		var landing := cell(_cells[_root])
		for z in range(-2, 3):
			for x in range(-2, 3):
				var tile := landing + Vector2i(x, z)
				if absi(x) + absi(z) > 3 or tile.length_squared() < 4 or blocked.has(tile): continue
				if not result.has(tile): result[tile] = heights[landing]
	return result
