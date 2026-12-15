extends Node3D
## Cosmetic local flora. The nest owns the radial frame and floating origin.
## No gameplay flora records, colliders, timers or save participants.
const Assets = preload("res://world/visuals/scenery/authored_environment_assets.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Forms = preload("res://world/surface/visuals/verge_forms.gd")
const Scatter = preload("res://world/surface/visuals/verge_scatter.gd")
const PATCHES := 520
const PER_TICK := 24
const RADIUS := 19.0
const FLOWERS := [Color("ffba35"), Color("fff7da"), Color("b190ff"), Color("ff7754")]
const SHRUB := 3 # After the three turf outlines.
const FIRST_FLOWER := SHRUB + 1
var walker: CharacterBody3D
var _material := ShaderMaterial.new()
var _groups: Array[MultiMesh] = []
var _radii := PackedFloat32Array()
var _seed: int
var _center: Dictionary
var _cursor: int = 0
var _cooldown: float = 0.0
var _probe := PhysicsRayQueryParameters3D.new()
var _street: Node3D
var _roots: Array[Transform3D] = []
var _slots: Array[Vector2i] = []
var _covered: Dictionary = {}
var _trim := 0

## Use the same plants after a road moves or disappears. Only the decorative
## instance changes, without another set of terrain probes or a second meadow.
func street_cover(street: Node3D, installed: bool) -> void:
	if not installed and street != _street: return
	_street = street if installed else null
	_trim = 0

func _trim_edges() -> void:
	if _trim == _roots.size(): return
	if not is_instance_valid(_street) and _covered.is_empty():
		_trim = _roots.size()
		return
	var end := mini(_trim + PER_TICK, _roots.size())
	for i in range(_trim, end):
		var pose := _roots[i]
		var slot := _slots[i]
		var radius := _radii[slot.x] * pose.basis.x.length()
		var hide_clump: bool = is_instance_valid(_street) and _street.covers_plant(to_global(pose.origin), radius)
		if _covered.has(i) == hide_clump: continue
		if hide_clump:
			_covered[i] = true
			pose.origin.y -= 2.0
		else:
			_covered.erase(i)
		_groups[slot.x].set_instance_transform(slot.y, pose)
	_trim = end

func _ready() -> void:
	name = "HomeMeadow"
	add_to_group(&"home_meadow")
	process_priority = 112 # After campaign weather.
	_probe.collision_mask = 1
	_material.shader = preload("res://world/surface/visuals/home_meadow.gdshader")
	set_process(false)

func _process(_delta: float) -> void:
	Assets.apply_meadow_motion(_material)
	if is_instance_valid(walker):
		_material.set_shader_parameter("walker", walker.global_position)

func _physics_process(delta: float) -> void:
	var surface: RefCounted = Space.adapter(self)
	if surface == null: return
	_trim_edges()
	if _cursor == 0 or _cursor == PATCHES:
		_cooldown -= delta
		if _cooldown > 0.0: return
		_cooldown = 0.5
		if not _center.is_empty() and surface.to_local(_center).distance_to(global_position) < 0.3: return
		visible = false
		set_process(false)
		var place: Dictionary = surface.location(self)
		if not surface.collision_ready(place): return
		_center = place
		var field: Dictionary = surface.sample(place)
		if field.water or field.height < field.water_level + 0.6 or field.biome not in ["grassland", "savanna", "forest", "dense_forest"]: return
		_seed = int(surface.terrain.surface.body.seed)
		if _groups.is_empty(): _setup()
		_roots.clear()
		_slots.clear()
		_covered.clear()
		_trim = 0
		for group in _groups: group.visible_instance_count = 0
		_cursor = 0
		visible = true
		set_process(true)
	var world := get_world_3d().direct_space_state
	for index in range(_cursor, mini(_cursor + PER_TICK, PATCHES)):
		_place(world, index)
		_cursor += 1

func _setup() -> void:
	for variety in range(FIRST_FLOWER + FLOWERS.size()):
		var group := MultiMesh.new()
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_custom_data = true
		group.use_colors = true
		group.mesh = _clump(variety)
		# Cache the horizontal envelope once. A yaw change or a new leaf
		# shape must not push the tips through a bend in the road.
		var bounds := group.mesh.get_aabb()
		var extent := bounds.position.abs().max(bounds.end.abs())
		_radii.append(Vector2(extent.x, extent.z).length())
		group.instance_count = PATCHES / 2 if variety < SHRUB else PATCHES / 4
		group.visible_instance_count = 0
		var visual := MultiMeshInstance3D.new()
		visual.multimesh = group
		if variety != SHRUB:
			visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.visibility_range_end = 82.0
		visual.material_override = _material
		add_child(visual)
		_groups.append(group)

func _place(world: PhysicsDirectSpaceState3D, index: int) -> void:
	# A private seed per clump makes the layout independent of publication
	# order. Slightly denser growth near home, with a clear path at the nest.
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + index * 1299721
	var angle: float = index * 2.39996323 + rng.randf_range(-0.2, 0.2)
	var radius: float = lerpf(2.05, RADIUS, pow((index + 0.5) / PATCHES, 0.72))
	var point := Vector3(cos(angle), 0.0, sin(angle)) * radius
	if absf(point.x) < 0.8 and absf(point.z) < 5.0: return
	if absf(point.x) < 2.75 and absf(point.z) < 2.2: return
	var up := global_basis.y
	var center := to_global(point)
	_probe.from = center + up * 3.0
	_probe.to = center - up * 3.0
	var hit: Dictionary = world.intersect_ray(_probe)
	if hit.is_empty() or up.dot(hit.normal) < 0.9: return
	var pos: Vector3 = to_local(hit.position)
	if float(_center.height) + pos.y < 0.15: return
	# Use the wild drift shape in the nest's own tangent frame. Group the
	# flowers in colonies and keep taller cover outside the village core.
	var growth := Scatter.drift([pos.x, pos.y, pos.z])
	var roll := rng.randf()
	var variety := index % SHRUB
	if radius > 11.0 and growth > 0.51 and roll < 0.32:
		variety = SHRUB
	elif roll < 0.032 + 0.24 * smoothstep(0.42, 0.92, growth):
		variety = FIRST_FLOWER + posmod(floori(0.24 * pos.x + 0.19 * pos.z + growth), FLOWERS.size())
	var group: MultiMesh = _groups[variety]
	var slot: int = group.visible_instance_count
	if slot >= group.instance_count: return
	var scale_value := rng.randf_range(0.79, 1.18)
	if variety < SHRUB: scale_value *= lerpf(0.86, 1.72, growth)
	var pose := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value)
	if variety <= SHRUB:
		pose = pose.scaled_local(Vector3(1.0, rng.randf_range(0.58, 1.06), rng.randf_range(0.73, 1.0)))
	_roots.append(Transform3D(pose, pos))
	_slots.append(Vector2i(variety, slot))
	group.set_instance_transform(slot, _roots[-1])
	group.set_instance_color(slot, Color.WHITE * rng.randf_range(0.80, 1.0))
	group.set_instance_custom_data(slot, Color(1.0, rng.randf(), 0.0, 1.0))
	group.visible_instance_count = slot + 1

static func _clump(variety: int) -> ArrayMesh:
	if variety == SHRUB: return Forms.new().build(Scatter.Form.COPSE)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	if variety < SHRUB:
		Forms.sward(mesh, 0.126, Forms.TURFS[variety])
		mesh.index()
		return mesh.commit()
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var unit := box.get_mesh_arrays()
	Forms.sward(mesh, 0.078)
	for i in range(3):
		var root_pos := Vector3(cos(i * 2.1), 0.0, sin(i * 2.1)) * 0.135
		var h: float = 0.29 + 0.082 * i
		var crown := root_pos + Vector3.UP * h
		_box(mesh, unit, root_pos + Vector3.UP * h * 0.48, Vector3(0.024, h * 1.12, 0.024), Color("559435"))
		_box(mesh, unit, crown, Vector3(0.165, 0.044, 0.077), FLOWERS[variety - FIRST_FLOWER])
		_box(mesh, unit, crown, Vector3(0.077, 0.05, 0.165), FLOWERS[variety - FIRST_FLOWER])
		_box(mesh, unit, crown + Vector3.UP * 0.03, Vector3(0.069, 0.046, 0.069), Color("ffb22e") if variety != FIRST_FLOWER else Color("944e28"))
	mesh.index()
	return mesh.commit()

static func _box(mesh: SurfaceTool, unit: Array, center: Vector3, extent: Vector3, tint: Color) -> void:
	mesh.set_color(tint)
	for index: int in unit[Mesh.ARRAY_INDEX]:
		mesh.set_normal(unit[Mesh.ARRAY_NORMAL][index])
		mesh.add_vertex(unit[Mesh.ARRAY_VERTEX][index] * extent + center)
