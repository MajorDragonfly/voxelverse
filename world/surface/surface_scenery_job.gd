extends RefCounted
## Bounded, render-only scenery using the exact canonical nearby placements.
const Buffer = preload("res://core/multimesh_buffer.gd")
const Placement = preload("res://world/surface/surface_population_job.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Factory = preload("res://world/surface/planet_surface_factory.gd")
# The existing shader fades to zero at 256 m. A delayed accepted job may be
# 64 m behind the observer: keep that full margin in the generated set, without
# extending the visible range or the ownership-texture/cell budget.
const VISIBLE_RADIUS: float = 256.0
const MAX_ANCHOR_DRIFT: float = 64.0
const RADIUS: float = VISIBLE_RADIUS + MAX_ANCHOR_DRIFT
const MAX_CELLS: int = 2048
# A single species can span the whole 640 m cover. Split only large, dense
# sets and bound the extra one-per-frame publications during a recenter.
const MAX_DRAW_BATCHES := 48
const EXTRA_DRAW_BATCHES := 16
const MIN_SPLIT_COUNT := 48
const MIN_SPLIT_SPAN := 160.0
var body: Dictionary
var focus: Dictionary
var exclusions: Array[Dictionary] = []
var surface: RefCounted
var result: Dictionary = {}
var elapsed_usec: int = 0
# Ownership moves between the main thread and its single scenery worker.
# Retain only the current ring of unfiltered, cell-local placements. View
# offsets, home exclusions and ownership indices belong to each new frame.
var placements: Dictionary = {}
var reused_cells: int = 0


func prepare() -> void:
	surface = Factory.create(body)


static func cells_within(descriptor: Dictionary, address: Dictionary) -> Dictionary:
	var level: int = Placement.level_for(descriptor.radius)
	var side: int = 1 << level
	var step: float = 2.0 / side
	var origin: Array = Cube.direction(address.face, address.u, address.v)
	var cx: int = floori((address.u + 1.0) / step)
	var cy: int = floori((address.v + 1.0) / step)
	# Cube projection contracts most at corners (factor 1/3). Normalizing
	# candidates reaches adjacent faces too, without world-size float positions.
	var ring: int = ceili(RADIUS * 3.0 / (step * descriptor.radius)) + 2
	var cells: Dictionary = {}
	for y in range(cy - ring, cy + ring + 1):
		for x in range(cx - ring, cx + ring + 1):
			var normalized: Dictionary = Cube.address(descriptor.id, address.face, -1.0 + (x + 0.5) * step, -1.0 + (y + 0.5) * step)
			var nx: int = clampi(floori((normalized.u + 1.0) / step), 0, side - 1)
			var ny: int = clampi(floori((normalized.v + 1.0) / step), 0, side - 1)
			var id: String = "%s:land1:%d:%d:%d:%d" % [descriptor.id, level, normalized.face, nx, ny]
			if cells.has(id): continue
			var d: Array = Cube.direction(normalized.face, -1.0 + (nx + 0.5) * step, -1.0 + (ny + 0.5) * step)
			var distance: float = Cube.local_position(d, origin).length() * descriptor.radius
			if distance > RADIUS + step * descriptor.radius: continue
			cells[id] = {"id": id, "level": level, "face": normalized.face, "x": nx, "y": ny, "step": step, "distance": distance}
	return cells


func run() -> void:
	var started: int = Time.get_ticks_usec()
	var cells: Dictionary = cells_within(body, focus)
	# Supported body sizes fit this bound; never silently publish a partial cap.
	if cells.size() > MAX_CELLS:
		result = {"error": "Scenery cell budget exceeded", "cells": cells.size()}
		return
	reused_cells = 0
	for id: String in placements.keys():
		if not cells.has(id): placements.erase(id)
	var anchor: Array = Cube.cartesian(focus, body.radius)
	var clearings: Array[Dictionary] = []
	for exclusion: Dictionary in exclusions:
		var local := exclusion.duplicate()
		local.point = Cube.local_position(exclusion.point, anchor)
		clearings.append(local)
	var batches: Dictionary = {}
	var ids: Array = cells.keys()
	ids.sort()
	var slots: Dictionary = {}
	var instances: int = 0
	for index in range(ids.size()):
		var id: String = ids[index]
		slots[id] = index
		if not placements.has(id):
			var job := Placement.new()
			job.body = body
			job.cell = cells[id]
			job.surface = surface
			job.scenery_only = true
			job.run()
			placements[id] = {"anchor": job.result.anchor, "batches": job.result.batches}
		else:
			reused_cells += 1
		var placement: Dictionary = placements[id]
		var offset: Vector3 = Cube.local_position(placement.anchor, anchor)
		for batch: Dictionary in placement.batches:
			var key: String = batch.species.species_id
			for i in range(batch.transforms.size()):
				var transform: Transform3D = batch.transforms[i]
				transform.origin += offset
				if transform.origin.length() > RADIUS: continue
				if Placement.reserved(transform.origin, batch.get("secondary", false), clearings): continue
				if not batches.has(key):
					batches[key] = {"asset_id": batch.asset_id, "species": batch.species, "transforms": [], "custom": []}
				var shade: Color = batch.custom[i]
				# Blue selects a canonical cell in the published ownership texture.
				batches[key].transforms.append(transform)
				# Integer / 2048 survives half-float custom-data storage exactly.
				# Add the texel-centre offset in the shader, after decoding.
				batches[key].custom.append(Color(shade.r, shade.g, float(index) / MAX_CELLS, 1.0))
				instances += 1
	var draws := spatial_batches(batches.values())
	for batch: Dictionary in draws:
		batch["buffer"] = Buffer.pack(batch.transforms, batch.custom)
	result = {"focus": focus, "anchor": anchor, "cell_ids": ids, "slots": slots, "batches": draws, "instances": instances}
	elapsed_usec = Time.get_ticks_usec() - started


static func spatial_batches(draws: Array) -> Array:
	# Work entirely in the anchor's 3D space, including at the poles and
	# across cube seams. Camera turns never rebuild or upload a buffer.
	var limit := mini(MAX_DRAW_BATCHES, draws.size() + EXTRA_DRAW_BATCHES)
	var boxes: Array[AABB] = []
	for draw: Dictionary in draws:
		boxes.append(_root_bounds(draw.transforms))
	while draws.size() < limit:
		var best := -1
		var best_cost := 0.0
		for i in draws.size():
			var span := boxes[i].get_longest_axis_size()
			var count: int = draws[i].transforms.size()
			if span < MIN_SPLIT_SPAN or count < MIN_SPLIT_COUNT: continue
			if count * span > best_cost:
				best_cost = count * span
				best = i
		if best < 0: break
		# Thirds isolate the central strip. Four broad quadrants would often
		# all overlap a camera near the origin even when facing straight ahead.
		var source: Dictionary = draws[best]
		var axis := boxes[best].get_longest_axis_index()
		var low := boxes[best].position[axis]
		var divisions := mini(3, limit - draws.size() + 1)
		var factor := divisions / boxes[best].size[axis]
		var strips: Array[Dictionary] = []
		for i in divisions:
			strips.append({"asset_id": source.asset_id, "species": source.species, "transforms": [], "custom": []})
		for i in source.transforms.size():
			var pose: Transform3D = source.transforms[i]
			var slot := clampi(floori((pose.origin[axis] - low) * factor), 0, divisions - 1)
			strips[slot].transforms.append(pose)
			strips[slot].custom.append(source.custom[i])
		draws.remove_at(best)
		boxes.remove_at(best)
		for strip in strips:
			if strip.transforms.is_empty(): continue
			draws.append(strip)
			boxes.append(_root_bounds(strip.transforms))
	return draws


static func _root_bounds(poses: Array) -> AABB:
	if poses.size() < MIN_SPLIT_COUNT: return AABB()
	var bounds := AABB(poses[0].origin, Vector3.ZERO)
	for pose: Transform3D in poses: bounds = bounds.expand(pose.origin)
	return bounds
