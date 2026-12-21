extends RefCounted
## Only for newly authored starter designs. The editor stores these knots and
## attachments directly, so a later edit or reload never reruns a preset.
const Anatomy = preload("res://creatures/editor/creature_anatomy.gd")
const Connections = preload("res://creatures/editor/creature_attachment_normalizer.gd")
const KNOTS := [0.0, 0.125, 0.26, 0.416, 0.63, 0.812, 1.0]
const PROFILES := {
	"standard": [
		Vector3(0.39, 0.49, 0.31), Vector3(0.68, 0.77, 0.42), Vector3(0.45, 0.54, 0.20),
		Vector3(0.68, 0.89, 0.02), Vector3(0.61, 0.73, 0.045), Vector3(0.77, 0.90, 0.07), Vector3(0.27, 0.37, 0.10)],
	"fenn": [
		Vector3(0.42, 0.53, 0.47), Vector3(0.72, 0.81, 0.55), Vector3(0.44, 0.55, 0.34),
		Vector3(0.66, 0.93, 0.08), Vector3(0.78, 1.04, 0.0), Vector3(0.79, 0.91, 0.05), Vector3(0.33, 0.39, 0.09)],
	"meadow": [
		Vector3(0.45, 0.46, 0.40), Vector3(0.68, 0.69, 0.50), Vector3(0.43, 0.56, 0.31),
		Vector3(0.64, 0.85, 0.04), Vector3(0.76, 0.92, 0.02), Vector3(0.71, 0.74, 0.04), Vector3(0.25, 0.33, 0.07)],
	"dune": [
		Vector3(0.49, 0.42, 0.71), Vector3(0.74, 0.59, 0.81), Vector3(0.40, 0.49, 0.48),
		Vector3(0.72, 0.76, 0.11), Vector3(0.92, 0.84, 0.0), Vector3(0.76, 0.66, 0.03), Vector3(0.31, 0.26, 0.09)],
	"moss": [
		Vector3(0.42, 0.50, 0.09), Vector3(0.62, 0.85, 0.17), Vector3(0.45, 0.67, 0.08),
		Vector3(0.82, 1.07, 0.0), Vector3(0.91, 1.31, 0.08), Vector3(0.87, 1.12, 0.06), Vector3(0.30, 0.43, 0.05)],
}


static func apply(design: Dictionary, id: String) -> void:
	var four := id in ["standard", "moss"]
	for i in KNOTS.size():
		var v: Vector3 = PROFILES[id][i]
		design.body.spine[i] = {"t": KNOTS[i], "width_scale": v.x, "height_scale": v.y, "y_offset": v.z}
	design.body.spine_length_scale = 1.13 if id in ["standard", "fenn"] else 1.0
	Anatomy.reset_all_anchors(design)
	Connections.normalize(design)
	var front := four
	for part: Dictionary in design.parts:
		match part.category:
			"eyes":
				part.scale = 0.94
				part.shape_scale = Vector3(1.0, 0.92, 0.81)
				part.rotation = Vector3(0, -50, 6)
				part.anchor_surface_offset = Vector3.ZERO
				part.anchor_t = 0.048
				part.anchor_side = 0.77
				part.anchor_vertical = 0.21
			"ears":
				part.scale = 0.80
				part.anchor_t = 0.155
				part.anchor_vertical = 0.61
				part.rotation = Vector3(25, 0, -12)
			"mouth":
				part.anchor_surface_offset = Vector3.ZERO
				part.anchor_t = 0.014
				part.anchor_vertical = -0.21
				part.rotation = Vector3(-8, 0, 0)
				part.shape_scale = Vector3(0.69, 0.81, 1.05 if id == "dune" else 0.86)
			"legs":
				part.anchor_side = 0.65
				part.anchor_vertical = -0.42
				part.anchor_t = (0.413 if front else 0.807) if four else 0.62
				part.shape_scale = Vector3(1.28 if four else 1.45,
					{"standard": 1.02, "fenn": 1.18, "meadow": 1.60, "dune": 1.82, "moss": 1.01}[id], 1.0)
				part.joint = {"offset": Vector3(0, 0, -0.10 if front else -0.40)}
				front = false
			"tail":
				part.rotation = Vector3(-22 if id in ["standard", "fenn"] else 10, 8, 0)
				part.shape_scale = Vector3(1.28 if id == "dune" else 1.93, 1.54, 1.17)
	Anatomy.rebind_all_parts(design)
	design.assembly.sculpt_surface_bindings = 1
