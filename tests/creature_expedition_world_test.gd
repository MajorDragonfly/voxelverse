extends SceneTree

func _initialize() -> void:
	root.add_child.call_deferred(preload("res://tests/fixtures/creature_expedition_campaign.gd").new())
