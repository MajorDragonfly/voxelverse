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
			if not batches.has(key):
				batches[key] = {"asset_id": batch.asset_id, "species": batch.species, "transforms": [], "custom": []}
			for i in range(batch.transforms.size()):
				var transform: Transform3D = batch.transforms[i]
				transform.origin += offset
				if transform.origin.length() > RADIUS: continue
				if Placement.reserved(transform.origin, batch.get("secondary", false), clearings): continue
				var shade: Color = batch.custom[i]
				# Blue selects a canonical cell in the published ownership texture.
				batches[key].transforms.append(transform)
				# Integer / 2048 survives half-float custom-data storage exactly.
				# Add the texel-centre offset in the shader, after decoding.
				batches[key].custom.append(Color(shade.r, shade.g, float(index) / MAX_CELLS, 1.0))
				instances += 1
	for batch: Dictionary in batches.values():
		batch["buffer"] = Buffer.pack(batch.transforms, batch.custom)
	result = {"focus": focus, "anchor": anchor, "cell_ids": ids, "slots": slots, "batches": batches.values(), "instances": instances}
	elapsed_usec = Time.get_ticks_usec() - started
