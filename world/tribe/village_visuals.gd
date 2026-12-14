extends Node3D
## Repo-native voxel props. Deposits are village salvage/forage patches, separate
## from wildlife feeding and its bush stock. Housing has a separate stable owner.
const Architecture = preload("res://world/tribe/settlement_architecture.gd")
const Works = preload("res://world/tribe/industrial_architecture.gd")
const Economy = preload("res://world/tribe/village_economy.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Field = preload("res://world/tribe/cultivated_field.gd")
const Dressing = preload("res://world/tribe/village_dressing.gd")
const WorkMotion = preload("res://world/tribe/village_work_motion.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")
const SOURCE_TITLES := {"wood": "VILLAGE_WORLD_WOOD", "stone": "VILLAGE_WORLD_STONE", "food": "VILLAGE_WORLD_ROOTS", "water": "VILLAGE_WORLD_WELL", "fiber": "TRIBE_PROJECT_FIBERBED", "ore": "VILLAGE_WORLD_ORE"}
const STATION_TITLES := {"well": "VILLAGE_WORLD_WELL", "forester": "TRIBE_PROJECT_FORESTER", "quarry": "TRIBE_PROJECT_QUARRY", "fiberbed": "TRIBE_PROJECT_FIBERBED", "mine": "TRIBE_PROJECT_MINE"}
var _drawn_state: Dictionary = {}
var screen_labels := false
var _workshop: MultiMeshInstance3D
var _industry: Node3D
var _dressing: RefCounted
var street_navigation: RefCounted
var _paths: Node3D
var _layout_key: Array = []
var _ground_sites: Dictionary = {}
var rebuild_count: int = 0
var stockpiles: Node3D
const LABEL_HIDE_DISTANCE: float = 70.0
const LABEL_SHOW_DISTANCE: float = 60.0
var _captions: Array[Label3D] = []
var _caption_clock: float = 0.0

func _ready() -> void:
	set_process(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		# Captions are presentation only. Keep props, stock pools and distance
		# visibility intact when the device language changes, including pause.
		for label: Label3D in _captions:
			label.text = _caption_text(label.get_meta("village_caption"))

func _process(delta: float) -> void:
	_caption_clock -= delta
	if _caption_clock > 0.0: return
	_caption_clock = 0.25
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null: return
	for label: Label3D in _captions:
		var distance: float = camera.global_position.distance_to(label.global_position)
		if label.visible and distance > LABEL_HIDE_DISTANCE: label.hide()
		elif not label.visible and distance < LABEL_SHOW_DISTANCE: label.show()

func show_work(actor: Node3D, kind: String) -> void:
	if not is_instance_valid(actor): return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or actor.global_position.distance_squared_to(camera.global_position) > 55.0 * 55.0: return
	var tool: Node3D = actor.get_node_or_null("TribeWorkTool")
	if tool == null:
		tool = WorkMotion.new()
		actor.add_child(tool)
	tool.pulse(kind)

func industry_step(delta: float, working: bool) -> void:
	if _industry != null: _industry.advance(delta, working)
	if street_navigation != null and is_instance_valid(_paths): _paths.advance(street_navigation)

func update_stock(data: Dictionary) -> void:
	if Space.adapter(self) != null:
		global_position = Space.resolve(self, data.anchor)
		global_basis = Space.frame(self, global_position)
		Space.track(self, str(data.id) + ":props")
	if not is_instance_valid(stockpiles):
		stockpiles = preload("res://world/tribe/village_stockpiles.gd").new()
		add_child(stockpiles)
	stockpiles.sync(data)

func _site(point: Vector3) -> Vector3:
	if _ground_sites.has(point): return _ground_sites[point]
	var placed := Dressing.ground_site(self, to_global(point))
	var y := to_local(placed).y
	# Keep exact horizontal coordinates and stable batch keys on stock refresh.
	var result := Vector3(point.x, y, point.z) if point.y - y > 0.14 else point
	if Space.ground_ready(self, placed): _ground_sites[point] = result
	return result

func rebuild(data: Dictionary) -> void:
	# Stock has an independent persistent pool, including stock-only changes.
	update_stock(data)
	# Orders, resident movement and hunger do not change these props. Keep the
	# existing meshes/materials when the actual visual inputs are unchanged.
	var phase := Architecture.era(self)
	var city := phase >= 3
	var view := {"phase": phase, "id": data.id, "anchor": data.anchor, "deposits": data.deposits,
		"stations": data.economy.stations, "incoming": data.economy.incoming,
		"garden": data.garden, "project": data.project, "tools": data.tools,
		"soil": Field.work(data).map(func(seconds: float) -> int: return floori(seconds / Field.WORK_SECONDS * 4.0)),
		"homes": data.get("housing", {}).get("homes", []), "pens": data.husbandry.pens, "records": data.husbandry.records}
	if _drawn_state == view and get_child_count() > 0:
		return
	if _drawn_state.get("id") != data.id or _drawn_state.get("anchor") != data.anchor or _ground_sites.size() > 96:
		_ground_sites.clear()
	_drawn_state = view.duplicate(true)
	rebuild_count += 1
	if Space.adapter(self) != null:
		data = Space.visual_data(self, data)

	_captions.clear()
	_dressing = Dressing.new()
	for child: Node in get_children():
		if child == stockpiles or child == _workshop or child == _paths or child == _industry: continue
		remove_child(child)
		child.queue_free()
	var center: Vector3 = Home.vector(data["anchor"])
	var layout_key: Array = [data.id, data.anchor]
	for key in ["wood", "stone", "food"]:
		layout_key.append(data.deposits.get(key, {}).get("position"))
	if street_navigation != null:
		if not is_instance_valid(_paths):
			_paths = preload("res://world/tribe/village_streets.gd").new()
			_paths.name = "VillageTrails"
			add_child(_paths)
		_paths.sync(data, phase)
	elif layout_key != _layout_key:
		# Distant sites have no resident graph. Keep their short, sampled
		# resource trails until the active settlement changes.
		_layout_key = layout_key.duplicate(true)
		if is_instance_valid(_paths):
			remove_child(_paths)
			_paths.queue_free()
		var trails := Dressing.new()
		trails.footpaths(self, center, data.deposits)
		_paths = trails.finish(self, "VillageTrails", false)
	if not is_instance_valid(_workshop):
		_workshop = preload("res://world/tribe/village_workshop.gd").new()
		add_child(_workshop)
	_workshop.position = _site(center + Vector3(0, 0, -1.55))
	_label(_workshop.position + Vector3.UP * 3.28, {"key": "VILLAGE_WORLD_CENTER"}, Color("ffdb88"), "tribe")
	var sources: Dictionary = data.deposits.duplicate()
	for key: String in data.economy.stations:
		if key not in Economy.STATIONS and Economy.station_kind(key) not in Economy.PROCESSORS: sources[key] = data.economy.stations[key]
	for source_key: String in sources:
		var kind: String = source_key if data.deposits.has(source_key) else str(Economy.STATIONS[Economy.station_kind(source_key)])
		if kind in ["water", "fiber"] and not data["economy"]["stations"].has("well" if kind == "water" else "fiberbed"):
			continue
		var deposit: Dictionary = sources[source_key]
		var location: Vector3 = _site(Home.vector(deposit["position"]))
		var amount: int = int(deposit["remaining"])
		# Before a mine exists the campaign parks its empty ore record at
		# the village origin. There is no deposit to label or collect there.
		if kind == "ore" and amount == 0 and not data.economy.stations.has("mine"): continue
		if kind == "food" and int(data["garden"]) == 1:
			_box(location + Vector3(0, 0.08, 0), Vector3(1.8, 0.16, 1.8), Color("634933"))
			for side in [-1, 1]:
				_box(location + Vector3(side * 0.95, 0.16, 0), Vector3(0.12, 0.25, 2), Color("ab8151"))
			for i in range(Field.work(data).size()):
				var soil: Vector3 = location + Field.cell_offset(i) + Vector3(0, 0.17, 0)
				var strips: int = floori(float(Field.work(data)[i]) / Field.WORK_SECONDS * 4.0)
				for strip in range(strips):
					_box(soil + Vector3((strip - 1.5) * 0.085, 0, 0), Vector3(0.055, 0.035, 0.63), Color("ad7546"))
			if data.has(Field.FIELD):
				_label(location + Vector3(0, 3.0, 0), {"key": "FIELD_WORLD_STATUS", "values": {"cells": Field.completed(data), "bonus": roundi((Field.growth_rate(data) - 1.0) * 100.0)}}, Color("ead19a"))
			for i in range(8):
				var root_position: Vector3 = location + Vector3((i % 4 - 1.5) * 0.4, 0.23, (i / 4 - 0.5) * 0.75)
				_box(root_position, Vector3(0.12, 0.25 if i < amount else 0.08, 0.12), Color("7caa53") if i < amount else Color("46643c"))
		if amount > 0 and kind == "wood":
			_dressing.timber(location, amount)
		elif amount > 0 and kind == "food" and int(data.garden) == 0:
			_dressing.roots(location, amount)
		elif amount > 0 and kind == "stone":
			_dressing.rocks(location, amount)
		elif amount > 0:
			for i in range(5):
				var offset := Vector3((i % 3 - 1) * 0.35, 0.22 + (i / 3) * 0.22, (i % 2) * 0.4)
				var size := Vector3(0.47, 0.38 + 0.09 * (i % 3), 0.45)
				_box(location + offset, size, Color("a7bcca" if i % 2 else "8096a7") if kind == "stone" else Color("765d4a") if kind == "ore" else Color("60bde8") if kind == "water" else Color("b8bf67") if kind == "fiber" else Color("ab7857"))
		var label_height := 2.1
		var title: Dictionary = {"key": SOURCE_TITLES[kind]}
		if kind == "food" and int(data["garden"]) == 1:
			title = {"key": "VILLAGE_WORLD_GARDEN_READY"}
		for station: String in data["economy"]["stations"]:
			if (station in Economy.STATIONS and source_key == Economy.STATIONS[station]) or source_key == station:
				var station_type: String = Economy.station_kind(station)
				title = {"key": "VILLAGE_WORLD_STATION", "values": {"name": {"key": STATION_TITLES[station_type]}, "number": 1 if station in Economy.STATIONS else 2}}
				if station_type == "well":
					for side in [-1, 1]:
						_box(location + Vector3(side * 0.7, 0.4, 0), Vector3(0.2, 0.8, 1.5), Color("a7b1b4"))
					_box(location + Vector3(0, 0.2, 0), Vector3(1.2, 0.15, 1.2), Color("438fa9"))
				else:
					_box(location + Vector3(0, 0.08, 0), Vector3(2.1, 0.16, 2.1), Color("6b5b45"))
					if station_type == "mine" and city:
						Works.headframe(_dressing, location)
						label_height = 5.42
		_label(location + Vector3(0, label_height, 0), {"key": "VILLAGE_WORLD_COUNT", "values": {"name": title, "count": amount}}, Color("c6dec7"), kind)
	var stations: Dictionary = data.economy.stations
	if stations.has("smelter") or stations.has("wind_generator"):
		if _industry == null:
			_industry = preload("res://world/tribe/village_industry_visuals.gd").new()
			_industry.name = "VillageIndustry"
			add_child(_industry)
		stations = stations.duplicate(true)
		for key in ["smelter", "wind_generator"]:
			if not stations.has(key): continue
			var foot := _site(Home.vector(stations[key].position))
			stations[key].position = [foot.x, foot.y, foot.z]
		_industry.sync(stations, phase)
		if stations.has("smelter"):
			_label(Home.vector(stations.smelter.position) + Vector3.UP * (Works.STACK_HEIGHT + 0.5 if city else 3.36), {"key": "TRIBE_PROJECT_SMELTER"}, Color("ffe6ac"), "tools")
		if stations.has("wind_generator"):
			_label(Home.vector(stations.wind_generator.position) + Vector3.UP * (Works.HUB_HEIGHT + 3.24 if city else 4.65), {"key": "TRIBE_PROJECT_WIND_GENERATOR"}, Color("dff3f5"), "route")
	elif _industry != null:
		remove_child(_industry)
		_industry.queue_free()
		_industry = null
	if not data["project"].is_empty() and data["project"]["kind"] in Economy.BUILDINGS:
		var site: Vector3 = Home.vector(data["project"]["position"])
		_box(site + Vector3(0, 0.08, 0), Vector3(2.1, 0.16, 2.1), Color("b6a46a"))
		_label(site + Vector3(0, 2.3, 0), _construction_caption(data.project), Color("edd5a8"))
	for batch: Dictionary in data["economy"]["incoming"]:
		var site: Vector3 = Home.vector(batch["position"])
		var kind: String = Economy.Batch.resource_id(batch)
		if kind == "eggs":
			_box(site + Vector3(0, 0.15, 0), Vector3(0.7, 0.3, 0.5), Color("95643e"))
			for index in range(mini(3, int(batch.remaining))):
				_egg(site + Vector3((index - 1) * 0.18, 0.38, 0))
		else:
			_box(site + Vector3(0, 0.4, 0), Vector3(0.5, 0.8, 0.5), Color("f4f0dd"))
		_label(site + Vector3(0, 2.5, 0), {"key": "VILLAGE_WORLD_PICKUP", "values": {"resource": {"key": Presentation.RESOURCES[kind]}, "count": batch.remaining}}, Color(Economy.Resources.definition(kind).color))
	if data["project"].get("kind") in ["hut", "tent", "pen", "laying_site"]:
		var project: Dictionary = data["project"]
		var location: Vector3 = Home.vector(project["position"])
		for x in [-1, 1]:
			for z in [-1, 1]:
				_box(location + Vector3(x, 0.25, z), Vector3(0.18, 0.5, 0.18), Color("b19b64"))
		_box(Home.vector(project["entrance"]) + Vector3(0, 0.03, 0), Vector3(1.3, 0.06, 1), Color("c9b080"))
		var delivered: int = 0
		var required: int = 0
		for kind: String in project["delivered_materials"]:
			delivered += int(project["delivered_materials"][kind])
			required += int(preload("res://world/tribe/village_housing.gd").COSTS[project["kind"]][kind])
		_label(location + Vector3(0, 2.8, 0), {"key": "VILLAGE_WORLD_MATERIALS", "values": {"name": _construction_caption(project), "delivered": delivered, "required": required}}, Color("edd5a8"))
	for p: Dictionary in data.get("husbandry", {}).get("pens", []):
		var location: Vector3 = Home.vector(p["position"])
		if p.get("kind", "pen") == "laying_site":
			_box(location + Vector3(0, 0.08, -0.3), Vector3(1.3, 0.16, 1.3), Color("b8a36c"))
			for side in [-1, 1]:
				_box(location + Vector3(side * 0.65, 0.16, -0.3), Vector3(0.12, 0.25, 1.3), Color("95643e"))
			var record: Dictionary = data.husbandry.records.get(p.animal_id, {})
			if not record.is_empty():
				for index in range(mini(3, preload("res://world/tribe/village_husbandry.gd").pending(record))):
					_egg(location + Vector3((index - 1) * 0.2, 0.23, -0.3))
		# Open care place: posts mark capacity, no invisible enclosure or animal motion.
		for x in [-1, 1]:
			_box(location + Vector3(x, 0.5, -1), Vector3(0.16, 1, 0.16), Color("95643e"))
		for side in [-1, 1]:
			_box(location + Vector3(side * 0.85, 0.2, 0.5), Vector3(0.45, 0.4, 1.1), Color("765130"))
			var kind: String = "water" if side == 1 else "food"
			if float(p[kind]) > 0:
				_box(location + Vector3(side * 0.85, 0.4, 0.5), Vector3(0.32, 0.06, 0.9), Color("60bde8") if side == 1 else Color("b8bf67"))
		_box(Home.vector(p["entrance"]) + Vector3(0, 0.03, 0), Vector3(1.3, 0.06, 0.7), Color("c9b080"))
		_label(location + Vector3(0, 3, 0), {"key": "VILLAGE_WORLD_SITE", "values": {"name": {"key": "VILLAGE_WORLD_LAYING_SITE" if p.get("kind", "pen") == "laying_site" else "VILLAGE_WORLD_DAIRY_PEN"}, "status": {"key": "VILLAGE_WORLD_FREE" if p["animal_id"] == "" else "VILLAGE_WORLD_OCCUPIED"}}}, Color("ead19a"))
	if int(data["tools"]) == 1:
		_box(_workshop.position + Vector3(0.48, 0.98, 0.25), Vector3(0.18, 0.7, 0.18), Color("b08451"))
		_box(_workshop.position + Vector3(0.62, 1.28, 0.25), Vector3(0.5, 0.3, 0.22), Color("b2c0c2"))
	_dressing.finish(self, "VillageSupplies")
	_dressing = null
	_caption_clock = 0.0
	set_process(not _captions.is_empty())
	_process(0.0)

# Decorative neighbor shelter; own homes use village_shelters with collision.
func _hut(location: Vector3) -> void:
	for x in [-1, 1]:
		for z in [-1, 1]:
			_box(location + Vector3(x * 0.85, 0.85, z * 0.85), Vector3(0.22, 1.7, 0.22), Color("785031"))
	for row in range(5):
		_box(location + Vector3(0, 0.2 + row * 0.3, -0.85), Vector3(1.7, 0.25, 0.16), Color("957049"))
	for layer in range(4):
		var width: float = 2.5 - layer * 0.5
		_box(location + Vector3(0, 1.8 + layer * 0.22, 0), Vector3(width, 0.24, 2.4), Color("9a975a"))

func _egg(location: Vector3) -> void:
	# Small stepped voxel silhouette, matching the existing resource props.
	_box(location, Vector3(0.14, 0.12, 0.14), Color("e7d6aa"))
	_box(location + Vector3(0, 0.09, 0), Vector3(0.1, 0.08, 0.1), Color("f2e6ce"))

func _box(location: Vector3, size: Vector3, color: Color) -> void:
	if _dressing != null:
		_dressing.box(location, size, color)
		return
	# Neighbour settlements also use this primitive outside a rebuild.
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	visual.material_override = material
	add_child(visual)
	visual.position = location

func _label(location: Vector3, caption: Dictionary, color: Color, icon: String = "") -> void:
	var label := Label3D.new()
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.set_meta("village_caption", caption)
	label.set_meta("map_icon", icon)
	if screen_labels: label.layers = 0
	label.text = _caption_text(caption)
	label.font_size = 26
	label.pixel_size = 0.017
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(label)
	label.position = location
	_captions.append(label)

func _caption_text(caption: Dictionary) -> String:
	var values: Dictionary = caption.get("values", {}).duplicate()
	for key: String in values:
		if values[key] is Dictionary:
			values[key] = _caption_text(values[key])
	return Text.format_text(caption.key, values)

func _construction_caption(project: Dictionary) -> Dictionary:
	return {"key": "CONSTRUCTION_TITLE", "values": {
		"name": {"key": Presentation.PROJECTS.get(project.kind, "TRIBE_COMMAND")},
		"state": {"key": "CONSTRUCTION_STATE_" + str(project.get("control", {}).get("state", "active")).to_upper()}}}
