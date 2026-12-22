extends RefCounted
## Render only the frozen animal until a simulated slot and floor are ready.
## No collision, AI, encounter writes, scan groups or additional region reads.
const Appearance = preload("res://creatures/wildlife/species_appearance.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Encoding = preload("res://world/fauna/domestication/domestication_contract.gd")
const MAX_VIEWS := 36
const RANGE := 118.0
const PER_PASS := 2
var views := {}
var _cube := BoxMesh.new()
var _mat := StandardMaterial3D.new()

func _init() -> void:
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.9


func sync(host: Node, wanted: Dictionary, owned: Dictionary, arriving := false) -> void:
	var visible: Array[Dictionary] = []
	var eye: Vector3 = host.player.global_position
	for key: String in wanted:
		var region: Dictionary = host.storage.loaded_region(key)
		for record: Dictionary in region.get("objects", {}).values():
			if host.animals.has(record.id) or owned.has(record.id) or record.get("encounter", {}).get("dead", false): continue
			var point: Vector3 = host.adapter.to_local(record.location)
			var distance := point.distance_squared_to(eye)
			if distance > RANGE * RANGE: continue
			# Never introduce a new visual-only target under the reticle.
			if not views.has(record.id) and distance < (36.0 if arriving else 400.0): continue
			visible.append({"record":record, "point":point, "distance":distance})
	visible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	var keep := {}
	for i in mini(visible.size(), MAX_VIEWS): keep[visible[i].record.id] = true
	for id: String in views.keys():
		if not keep.has(id): remove(id)
	var count := 0
	for i in mini(visible.size(), MAX_VIEWS):
		var entry: Dictionary = visible[i]
		var record: Dictionary = entry.record
		if views.has(record.id): continue
		var draw := make_view(record, host)
		host.get_parent().add_child(draw)
		draw.global_position = entry.point
		Space.orient(draw)
		draw.rotate_object_local(Vector3.UP, float(int(record.individual_seed) % 628) / 100.0)
		Space.track(draw, "distant:" + record.id)
		views[record.id] = draw
		count += 1
		if count == PER_PASS: break


func remove(id: String) -> void:
	var draw: Node3D = views.get(id)
	views.erase(id)
	if not is_instance_valid(draw): return
	Space.untrack(draw)
	draw.hide()
	draw.queue_free()


func clear() -> void:
	for id: String in views.keys(): remove(id)


func make_view(record: Dictionary, host: Node) -> MultiMeshInstance3D:
	var design := Appearance.model(Encoding.decode(record.blueprint), false)
	var coat: Dictionary = design.get("appearance", {})
	var main := Color.from_string(str(coat.get("base_color", "")), Color("aa774c"))
	var trim := Color.from_string(str(coat.get("accent_color", "")), main.darkened(0.35))
	var chest := Color.from_string(str(coat.get("belly_color", "")), main.lightened(0.25))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(record.individual_seed) + int(record.species_seed) * 31
	var size := rng.randf_range(0.42, 0.72)
	var rank: String = host.wild_rank(record)
	if not rank.is_empty(): size = host.Wildlife.RANKS[rank].size_factor
	if record.has("catalog_species_id"):
		var species: Dictionary = host.Catalog.species_for(host.body().fauna_catalog, record.catalog_species_id)
		size = float(species.get("visual_scale", size))
	size *= float(design.body.get("scale", 1.0))
	var shape: Vector3 = design.body.shape
	var spine: Array = design.body.spine
	var stream := MultiMesh.new()
	stream.transform_format = MultiMesh.TRANSFORM_3D
	stream.use_colors = true
	stream.mesh = _cube
	stream.instance_count = spine.size() + 4
	for i in spine.size():
		var knot: Dictionary = spine[i]
		var a: float = spine[maxi(i-1, 0)].t
		var b: float = spine[mini(i+1, spine.size()-1)].t
		var dims := Vector3(shape.x*knot.width_scale, shape.y*knot.height_scale, shape.z*(b-a)*0.56)
		var pos := Vector3(0, 1.02+knot.y_offset, (0.25*(a+b+2.0*knot.t)-0.5)*shape.z)
		stream.set_instance_transform(i, Transform3D(Basis.from_scale(dims*size), pos*size))
		stream.set_instance_color(i, chest if i == 0 else main.lerp(trim, 0.22 if i == 3 else 0.0))
	for i in 4:
		var pos := Vector3(shape.x*(0.29 if i%2 else -0.29), 0.45, shape.z*(0.28 if i<2 else -0.11))
		stream.set_instance_transform(spine.size()+i, Transform3D(Basis.from_scale(Vector3(0.23,0.96,0.26)*size), pos*size))
		stream.set_instance_color(spine.size()+i, main.lerp(trim, 0.62))
	var draw := MultiMeshInstance3D.new()
	draw.multimesh = stream
	draw.material_override = _mat
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return draw
