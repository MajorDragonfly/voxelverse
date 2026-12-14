extends "res://tests/epoch_research_test.gd"
func _photo(label: String) -> void:
	if label == "03-Neuzeit":
		var path := "user://saves/slot_zeit.json"
		_expect(DirAccess.copy_absolute(ProjectSettings.globalize_path(SLOT),ProjectSettings.globalize_path(path)) == OK, "stage medieval")
	if label == "05-Modern":
		var path := "user://saves/slot_neu.json"
		_expect(DirAccess.copy_absolute(ProjectSettings.globalize_path(SLOT),ProjectSettings.globalize_path(path)) == OK, "stage modern")
