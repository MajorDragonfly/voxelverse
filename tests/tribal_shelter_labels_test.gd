extends SceneTree
## Distant completed shelters must not fill the village view with captions.
const Shelters = preload("res://world/tribe/village_shelters.gd")
var failures: Array[String] = []

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.make_current()
	var shelters := Shelters.new()
	stage.add_child(shelters)
	var data: Dictionary = {"id": "label-test", "anchor": [0.0, 0.0, 0.0],
		"housing": {"homes": [{"id": "shelter-test", "kind": "hut", "position": [0.0, 0.0, 0.0]}]}}
	shelters.sync(data, {})
	var building: Node3D = shelters.get_child(0)
	var label: Label3D = building.get_child(building.get_child_count() - 1)
	camera.global_position = Vector3(0, 20, 20)
	await create_timer(0.35).timeout
	_check(label.visible, "Nearby shelter caption disappeared.")
	camera.global_position = Vector3(0, 90, 90)
	await create_timer(0.35).timeout
	_check(not label.visible, "Distant shelter caption still clutters the world view.")
	_check(shelters.get_child_count() == 1 and shelters.get_child(0) == building,
		"Changing caption distance rebuilt the shelter or its collision.")
	camera.global_position = Vector3(0, 20, 20)
	await create_timer(0.35).timeout
	_check(label.visible, "Shelter caption did not return on approach.")
	_check_presets(shelters, data.duplicate(true))
	_check_ages(shelters, data)
	for message in failures: push_error(message)
	print(JSON.stringify({"test": "tribal_shelter_labels", "passed": failures.is_empty(), "failures": failures}))
	stage.queue_free()
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _check_presets(shelters: Node3D, data: Dictionary) -> void:
	var state := root.get_node("GameState")
	var original: int = state.current_phase
	var tech := preload("res://world/tribe/medieval_technology.gd")
	data.stock = {"wood": 6, "stone": 3}
	data.economy = {}
	tech.install(data.economy)
	data.housing.homes.append({"id": "tent-test", "kind": "tent", "position": [5.0, 0.0, 0.0]})
	var sites: Array = data.housing.homes.duplicate(true)
	state.current_phase = 1
	shelters.sync(data, {})
	var tent := shelters.get_child(1)
	_check(tent.has_node("Architecture") and not tent.has_node("AmberWindows"), "Tent did not use the cloth preset")
	_check(tent.find_children("*", "CollisionShape3D", true, false).size() == 7, "Tent lost its footprint")
	state.current_phase = 2
	shelters.sync(data, {})
	var tiles := shelters.get_child(0)
	_check(tiles.get_child(-1).get_meta("home_caption") == "VILLAGE_WORLD_ANTIQUE", "Antiquity skipped the tile roof")
	_check(shelters.get_child(1).get_child(-1).get_meta("home_caption") == "CAMP_SMALL_HOME", "Tent did not become a small house")
	_check(tech.acquire(data, 2).ok, "Could not develop local housing")
	shelters.sync(data, {})
	var timber := shelters.get_child(0)
	_check(timber != tiles and timber.get_child(-1).get_meta("home_caption") == "VILLAGE_WORLD_TIMBER", "Paid research did not change the local house")
	_check(data.housing.homes == sites and Shelters.Housing.beds(data) == 3, "Design change rewrote homes or capacity")
	state.current_phase = original

func _check_ages(shelters: Node3D, data: Dictionary) -> void:
	var state := root.get_node("GameState")
	var original: int = state.current_phase
	var saved := data.duplicate(true)
	var previous_height := 0.0
	var previous: Node3D
	for phase in [1, 2, 3]:
		state.current_phase = phase
		shelters.sync(data, {})
		var house: Node3D = shelters.get_child(0)
		var caption: Label3D = house.get_child(-1)
		var architecture := house.get_node("Architecture") as MultiMeshInstance3D
		_check(architecture != null and architecture.multimesh.instance_count >= 40, "House lost its static detail batch.")
		_check(caption.position.y > previous_height + 2.0, "Age change retained a hut-sized roof.")
		if phase > 1:
			_check(previous != house and house.has_node("AmberWindows"), "Age failed to rebuild an existing home.")
		_check(house.has_node("ChimneySmoke") == (phase == 3), "Smoke requires a finished townhouse chimney.")
		if phase == 3:
			var smoke: MultiMeshInstance3D = house.get_node("ChimneySmoke")
			shelters.hearth_step(0.1)
			var before := smoke.multimesh.buffer
			shelters.hearth_step(0.0)
			_check(smoke.visible and before == smoke.multimesh.buffer, "Hearth advanced during pause.")
		var ghost := Node3D.new()
		shelters.add_model(ghost, "hut", false, phase)
		_check(ghost.find_children("*", "CollisionShape3D", true, false).is_empty(), "House preview gained collision.")
		_check(ghost.get_node("Architecture").multimesh.instance_count == architecture.multimesh.instance_count, "House and preview disagree.")
		ghost.free()
		for collider: CollisionShape3D in house.find_children("*", "CollisionShape3D", true, false):
			var half: Vector3 = collider.shape.size * 0.5
			if collider.position.y - half.y < 1.8 and collider.position.z + half.z > 0.0:
				_check(absf(collider.position.x) - half.x >= 0.79, "A facade blocks the old entrance.")
		shelters.sync(data, {})
		_check(shelters.get_child(0) == house, "Unchanged age recreated a home.")
		previous = house
		previous_height = caption.position.y
	_check(previous_height > 8.5 and data == saved, "Townhouse scale or saved site changed.")
	state.current_phase = original


func _check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
