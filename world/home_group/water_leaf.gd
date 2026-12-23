extends RefCounted
## One small multimesh per real portion. Leaves follow the animated mouth
## socket and disappear with their visual if the creature is redesigned.
const PROP := "FoldedLeaf"

static func create(parent: Node3D) -> MultiMeshInstance3D:
	var leaf := MultiMeshInstance3D.new()
	leaf.name = PROP
	leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	var cube := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.62
	cube.material = material
	mesh.mesh = cube
	# Stem, folded sides, a low water surface and a line of reflected sky.
	var blocks := [
		[Vector3(0,0,0.18),Vector3(0.055,0.055,0.22),"bad65b"],
		[Vector3(0,-0.045,0),Vector3(0.32,0.07,0.32),"327956"],
		[Vector3(0,0,-0.18),Vector3(0.28,0.10,0.07),"80bb44"],
		[Vector3(0,0.045,-0.24),Vector3(0.14,0.09,0.07),"b9d951"],
		[Vector3(0,0,0.15),Vector3(0.30,0.09,0.055),"699f38"],
		[Vector3(-0.175,0.02,0),Vector3(0.065,0.11,0.31),"80bf43"],
		[Vector3(0.175,0.02,0),Vector3(0.065,0.11,0.31),"acd951"],
		[Vector3(0,0.012,-0.01),Vector3(0.29,0.061,0.27),"29a5de"],
		[Vector3(0.04,0.046,-0.07),Vector3(0.16,0.018,0.055),"7be8ff"],
		[Vector3(-0.09,0.05,0.035),Vector3(0.05,0.024,0.05),"dcffff"]]
	mesh.instance_count = blocks.size()
	for i in blocks.size():
		mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(blocks[i][1]), blocks[i][0]))
		mesh.set_instance_color(i, Color(blocks[i][2]))
	leaf.multimesh = mesh
	parent.add_child(leaf)
	return leaf

static func carry(actor: Node3D, filled: bool) -> void:
	var preview := actor.get_node_or_null("CreatureRuntimeVisual/BlueprintCreatureVisual") as Node3D
	if preview == null: return
	var holder := preview
	for child in preview.get_children():
		if child.get_meta(&"creature_part_category", "") == "mouth":
			holder = child
			break
	var leaf := holder.get_node_or_null(PROP) as Node3D
	if not filled:
		if leaf != null: leaf.hide()
		return
	if leaf == null:
		leaf = create(holder)
		var unit := maxf(0.05, absf(holder.global_basis.get_scale().y))
		leaf.scale = Vector3.ONE / unit
		leaf.position = Vector3(0,-0.06,-0.40) / unit if holder != preview else Vector3(0,0.18,-float(preview.get_meta("face_extent",1.0))-0.32)
	leaf.show()
