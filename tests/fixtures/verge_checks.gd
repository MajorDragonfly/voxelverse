extends RefCounted
## Pure geometry and lifetime checks. The public world run also checks
## collision ownership, worker replacement and a real actor crossing a rebase.
const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
const Forms = preload("res://world/surface/visuals/verge_forms.gd")
const Verge = preload("res://world/surface/visuals/wild_verge.gd")
const Trail = preload("res://world/surface/visuals/footfall_trail.gd")
const System = preload("res://world/space/celestial_system.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
var failures: Array[String] = []

# Force the same biome at an arbitrary latitude so the terrain plane can be
# tested at different orientations and water lines with identical geometry.
class Plateau extends RefCounted:
	var body := {"radius": 6371000.0, "seed": 15838}
	var level := 0.0
	func fields(_direction: Array, _height: float) -> Dictionary:
		return {"biome": "grassland"}
	func water_level_precise(_direction: Array) -> float: return level

func run() -> Array[String]:
	var body: Dictionary = System.new(false, true).bodies["m1b:terra"].duplicate(true)
	body.surface_generation = "living_planet_v1"
	var job := Scatter.new(body)
	var field := Plateau.new()
	job.surface = field
	for up: Vector3 in [Vector3.RIGHT, Vector3.DOWN, Vector3(1,1,1).normalized()]:
		var apex := Cube.normalized([up.x, up.y, up.z])
		var anchor := [apex[0] * 6371006.0, apex[1] * 6371006.0, apex[2] * 6371006.0]
		var frame := Cube.frame(up)
		var land := PackedVector3Array()
		for x in range(-10, 10):
			for z in range(-10, 10):
				var root := frame * Vector3(x,0,z)
				land.append_array(PackedVector3Array([root, root+frame.x, root+frame.z, root+frame.x+frame.z, root+frame.z, root+frame.x]))
		job.prepare("meadow", anchor, land, true)
		job.run()
		var original: Dictionary = job.batches
		_check(job.count > 30 and job.count <= Scatter.LIMIT, "Empty or unbounded meadow on a solid tile")
		for kind: int in original:
			var values: PackedFloat32Array = original[kind]
			_check(values.size() % 20 == 0, "Malformed multimesh stride")
			if kind == Scatter.Form.FLIGHT: _check(values.size() <= 20 * Scatter.MAX_FLIGHT, "Too many pollinators")
			for i in range(0,values.size(),20):
				var local := Vector3(values[i+3],values[i+7],values[i+11])
				_check(absf(up.dot(local)) < 0.001, "Grass left its supporting triangle")
				_check(values.slice(i+12,i+16) == PackedFloat32Array([1,1,1,1]), "Missing vertex tint multiplier")
		job.prepare("meadow", anchor, land, true)
		job.run()
		_check(job.batches == original, "Regrowing the same tile changed the meadow")
		field.level = 7.0
		job.prepare("meadow", anchor, land, true)
		job.run()
		_check(job.batches.is_empty(), "Grass was placed in a lake")
		field.level = 0.0
		var wall := PackedVector3Array([Vector3.ZERO, frame.x, up])
		job.prepare("wall", anchor, wall, false)
		job.run()
		_check(job.batches.is_empty(), "A vertical riser sprouted grass")
	for kind: int in Scatter.Form.values():
		var mesh := Forms.new().build(kind)
		_check(mesh.get_surface_count() == 1 and mesh.get_aabb().size.length() > 0.2, "Empty verge silhouette")
		_check(mesh.surface_get_array_len(0) < 720, "Form exceeds the small detail budget")
	for biome: String in ["snow", "rocky_highlands", "ocean", "desert"]:
		_check(Scatter.form_for(biome, 0.7, 0.2) == -1, "Temperate meadow leaked onto " + biome)
	_check(Scatter.form_for("forest",0.15,0.07) == Scatter.Form.FUNGI, "Forest floor lost its fungi")
	_check(Scatter.form_for("savanna",0.44,0.99) == Scatter.Form.OATS, "Dry grass lost its seed heads")
	_check(Verge.flight_activity({"precipitation": 0.8}) == 0.0 and Verge.flight_activity({"wind_mps": 17.0}) == 0.0, "Visitors fly during storms")
	_check(Verge.flight_activity({"atmosphere_present": false}) == 0.0 and Verge.flight_activity({"wind_mps": 3.0}) == 1.0, "Invalid visitor climate")
	_window()
	_marks()
	return failures

func _window() -> void:
	var layer := Verge.new()
	var priorities := {}
	for i in range(Verge.MAX_PAGES):
		var id := str(i)
		layer._wanted[id] = true
		layer._pages[id] = true
		priorities[id] = float(i * i)
	layer._wanted["close"] = true
	layer._wanted["border"] = true
	priorities["close"] = 4.0
	priorities["border"] = 470.0
	layer._trim(priorities)
	_check(layer._wanted.size() == Verge.MAX_PAGES and layer._wanted.has("close"), "A distant tile blocked the player")
	_check(not layer._wanted.has("border") and layer._wanted.has("22"), "Boundary hysteresis failed")
	layer.free()

func _marks() -> void:
	var actor := CharacterBody3D.new()
	var nest := Node3D.new()
	var floor_root := Node3D.new()
	var trail := Trail.new()
	trail.configure(actor,nest,floor_root)
	for i in range(Trail.CAPACITY+6):
		trail._stamp(Transform3D(Basis.IDENTITY, Vector3(i,0,0)), i % 4)
	_check(trail.multimesh.visible_instance_count == Trail.CAPACITY, "Tracks are not bounded")
	trail.advance(0.0)
	_check(trail._marks[0].age == 0.0, "Pause aged a mark")
	var shift := Vector3(5,3,-80)
	trail.rebase(shift)
	_check(trail._marks[0].pose.origin == Vector3(6,0,0) + shift, "Rebase moved an old mark")
	trail.advance(1.3)
	_check(trail._marks.size() == 15, "Wet rings should vanish before dry marks")
	trail.advance(4.0)
	_check(trail.multimesh.visible_instance_count == 0, "An old trail remained visible")
	trail.free()
	actor.free()
	nest.free()
	floor_root.free()

func _check(ok: bool, message: String) -> void:
	if not ok and message not in failures: failures.append(message)
