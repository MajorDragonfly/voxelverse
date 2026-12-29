extends Node3D
## A short, read-only view between phase invalidation and village activation.
## Use the real saved sites and house models. No navigation, actors or colliders.
const Space = preload("res://world/surface/gameplay_space.gd")
const Shelters = preload("res://world/tribe/village_shelters.gd")
const Forms = preload("res://world/tribe/village_dressing.gd")
const Workshop = preload("res://world/tribe/village_workshop.gd")
const Architecture = Shelters.Architecture

var sites: Array[Vector3] = []
var _center := Vector3.ZERO
var _corners: Array[Vector3] = []
var _tilt := 0.0

func compose(tribe: Node, phase: int, actor: CharacterBody3D) -> bool:
	var village: Dictionary = tribe.village()
	var homes: Array = village.get("housing", {}).get("homes", [])
	if homes.is_empty() or Space.adapter(self) == null: return false
	var plaza := Space.resolve(self, village.anchor)
	global_transform = Transform3D(Space.frame(self, plaza), plaza)
	var antique := Architecture.antiquity(village, phase)
	var live: bool = tribe.has_loaded_village()
	var models := Shelters.new()
	models.name = "ChapterHomes"
	add_child(models)
	# Include the workbench, even when every house is on the same side.
	var bounds := AABB(Vector3(-1.6, 0, -2.6), Vector3(3.2, 3.2, 3.2))
	for house: Dictionary in homes:
		var site := Forms.ground_site(self, Space.resolve(self, house.position))
		var at := to_local(site)
		var height := Architecture.roof_height(phase, house.kind == "tent", antique)
		bounds = bounds.expand(at + Vector3(-1.65, 0, -1.65)).expand(at + Vector3(1.65, height, 1.65))
		if not live:
			var building := Node3D.new()
			building.name = str(house.id).validate_node_name()
			models.add_child(building)
			building.global_transform = Transform3D(Space.frame(self, site), site)
			models.add_model(building, house.kind, false, phase, sites.size(), antique)
		sites.append(site)
	if not live:
		var workshop := Workshop.new()
		add_child(workshop)
		workshop.global_position = Forms.ground_site(self, to_global(Vector3(0, 0, -1.55)))
		var paths := Forms.new()
		paths.footpaths(self, Vector3.ZERO, Space.visual_data(self, village.deposits))
		paths.finish(self, "ChapterPaths", false)
	_center = bounds.get_center()
	for i in 8: _corners.append(bounds.get_endpoint(i))
	# A warm pool around the village square keeps the shot legible after dusk.
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 4.2, 1.2)
	glow.light_color = Color("ffce91")
	glow.light_energy = 2.4
	glow.omni_range = 11.0
	add_child(glow)
	_tilt = _clear_tilt(actor, bounds.size.length())
	return true

func _clear_tilt(actor: CharacterBody3D, span: float) -> float:
	# Pick one clear arc before playback. Repeatedly shortening the radius on
	# contact can push the lens through a roof as the view passes a tree.
	var center := to_global(_center)
	for degrees: float in [27.0, 39.0, 53.0, 66.0]:
		var pitch := deg_to_rad(degrees)
		var clear := true
		for heading: float in [-0.48, -0.24, 0.0, 0.24, 0.48]:
			var eye := to_global(_center + _direction(heading, pitch) * span * 2.0)
			var ray := PhysicsRayQueryParameters3D.create(center, eye, 1, [actor.get_rid()])
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				clear = false
				break
		if clear: return pitch
	return deg_to_rad(70.0)

func _direction(angle: float, pitch: float) -> Vector3:
	return Vector3(sin(angle) * cos(pitch), sin(pitch), cos(angle) * cos(pitch))

func pose(camera: Camera3D, progress: float) -> void:
	var direction := _direction(lerpf(-0.48, 0.48, progress), _tilt + 0.19 * progress)
	var basis := Basis.looking_at(-direction, Vector3.UP)
	var size := get_viewport().get_visible_rect().size
	var vertical := tan(deg_to_rad(camera.fov) * 0.5)
	var horizontal := vertical * maxf(size.x, 1.0) / maxf(size.y, 1.0)
	var distance := 6.0
	# Leave room for both letterbox bars and the title on narrow screens.
	for corner in _corners:
		var p := basis.transposed() * (corner - _center)
		distance = maxf(distance, p.z + maxf(absf(p.x) / (horizontal * 0.93), absf(p.y) / (vertical * 0.79)))
	var eye := _center + direction * distance * lerpf(0.84, 1.02, progress)
	camera.look_at_from_position(to_global(eye), to_global(_center), global_basis.y)
