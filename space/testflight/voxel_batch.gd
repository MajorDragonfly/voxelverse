extends RefCounted
## Assemble the hull and each landscape into a small number of draw calls.
var points := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var _box := BoxMesh.new().surface_get_arrays(0)

func block(pos: Vector3, size: Vector3, color: Color, frame := Basis.IDENTITY) -> void:
	var base := points.size()
	var vs: PackedVector3Array = _box[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = _box[Mesh.ARRAY_NORMAL]
	for i in vs.size():
		points.append(pos + frame * (vs[i] * size))
		normals.append(frame * ns[i])
		colors.append(color)
	for index in _box[Mesh.ARRAY_INDEX]: indices.append(base + index)

func bake(parent: Node3D, glow := false, two_sided := false) -> MeshInstance3D:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.81
	if glow: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if two_sided: mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = mat
	if glow or two_sided: item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item
