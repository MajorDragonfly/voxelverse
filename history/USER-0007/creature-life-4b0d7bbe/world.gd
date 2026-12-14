extends SceneTree
func _initialize() -> void:
	root.add_child(load(OS.get_environment("PROBE_DIR") + "/world_probe.gd").new())
