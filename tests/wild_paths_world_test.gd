extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.add_child(preload("res://core/diagnostics/wild_paths_probe.gd").new())
