extends "res://tests/creature_mouth_refresh_test.gd"
# Isolated diagnostic for original, color-sensitive part signatures only.
# The separate validate_godot runs also exercise the editor and cold restarts.
const Appendages = preload("res://tests/creature_appendage_family_checks.gd")
func run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	var count := 0
	for family in ["fins", "ears", "mouth"]:
		var path := "creature_mouth_refresh_v2.json" if family == "mouth" else "creature_%s_families_v1.json" % family
		var signatures: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/" + path))
		check(signatures.size() == (100 if family == "mouth" else 60), "Invalid fixture size")
		var mismatches := 0
		for key: String in signatures:
			var parts := key.split(":")
			var shape: Vector3 = str_to_var("Vector3" + parts[1])
			var side := int(parts[2])
			var node: Node3D
			var actual: String
			if family == "mouth":
				node = _model(parts[0], 2, shape, side)
				actual = _signature(node)
			else:
				node = Node3D.new()
				node.set_meta("creature_part_side", float(side))
				Snapshot.Geometry.build(node, {"id":parts[0]}, {"category":family,"shape_scale":shape,"part_revision":1}, Assembly.BaseBlueprint.create_default())
				actual = Appendages.fingerprint(node)
			if actual != signatures[key]: mismatches += 1
			check(actual == signatures[key], "Original part signature mismatch " + key)
			count += 1
			node.free()
		print("FROZEN ", family, " ", signatures.size(), " differences ", mismatches)
	check(count == 220, "Missing signatures")
	for issue in failures: push_error(issue)
	if failures.is_empty(): print("CATALOG_SIGNATURES_PASSED ", count)
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

