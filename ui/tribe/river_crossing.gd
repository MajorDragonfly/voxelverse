extends SubViewportContainer
## A small illustrated model of the crossing. It borrows the real stall, stock
## and flags. No campaign nodes, clocks, picking, scripts or simulation actors.
const Market = preload("res://world/tribe/neighbors/river_market.gd")
const Houses = preload("res://world/tribe/village_visuals.gd")
const Design = preload("res://ui/design/design_system.gd")
var _view := SubViewport.new()
var _camera := Camera3D.new()

func build(stock: Dictionary, allied: bool) -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_view.gui_disable_input = true
	add_child(_view)
	var stage := Houses.new()
	_view.add_child(stage)
	var batch := Market.new()
	_land(batch)
	_bridge(batch)
	var shop := Vector3(3.13, 0.06, -1.05)
	var home := Vector3(-3.92, 0.06, -0.85)
	stage._dressing = batch
	for origin: Vector3 in [shop, home]:
		batch.box(origin, Vector3(2.28, 0.23, 2.28), Color("825434"))
		stage._hut(origin + Vector3.UP * 0.2)
		stage._box(origin + Vector3(1.4, 1.4, 0), Vector3(0.12, 2.8, 0.12), Market.BEAM)
		stage._box(origin + Vector3(1.8, 2.3, 0), Vector3(0.75, 0.55, 0.12), Market.BRASS if origin == shop else Market.TEAL)
	batch.dress(shop, shop, stock)
	if allied: batch.dress_alliance(shop)
	stage._dressing = null
	batch.finish(stage, "Banks")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	sun.light_color = Color("fff0d6")
	sun.light_energy = 0.79
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42.0
	_view.add_child(sun)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.environment = Environment.new()
	_camera.environment.background_mode = Environment.BG_COLOR
	_camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment.ambient_light_color = Color("cedfff")
	_camera.environment.ambient_light_energy = 0.47
	_view.add_child(_camera)
	_camera.look_at_from_position(Vector3(5, 11.6, 20), Vector3(0, 0.89, 0))
	resized.connect(_fit)
	_fit()

func _fit() -> void:
	if size.x <= 0 or size.y <= 0: return
	_camera.size = maxf(8.65, 16.25 * size.y / size.x)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _land(batch: RefCounted) -> void:
	var grass := [Color("81a54c"), Color("a6ba50"), Color("97b950"), Color("b0c761")]
	for side: int in [-1, 1]:
		for i in 7:
			var width := [3.8, 4.65, 5.3, 5.56, 5.4, 4.85, 3.64][i] as float
			var edge := 1.16 + sin(i * 1.45) * 0.32 * side
			var strip := Vector3(side * (edge + width / 2), 0, (i - 3) * 0.91)
			batch.box(strip - Vector3.UP * 0.68, Vector3(width - 0.2, 1.28, 0.9), Color("855339"))
			batch.box(strip - Vector3.UP * 0.22, Vector3(width, 0.36, 0.91), Color("cd8b4e"))
			batch.box(strip - Vector3.UP * 0.03, Vector3(width + 0.08, 0.18, 0.91), grass[i % 4])
			if i in [3, 4]:
				batch.box(Vector3(side * 2.58, 0.074, strip.z + 0.56), Vector3(2.92, 0.038, 0.9), Color("e3b56c"))
			elif i in [1, 2, 5, 6]:
				for j in 3:
					var height := 0.31 + sin(i + j * 2) * 0.14
					var reed := Vector3(side * (edge + 0.19 + j * 0.15), 0.05, strip.z + 0.09 * j)
					batch.box(reed + Vector3.UP * height / 2, Vector3(0.068, height, 0.064), Color("647039"), 0, 0.18 * side)
					batch.box(reed + Vector3.UP * height, Vector3(0.13, 0.19, 0.12), Color("df883e"))
		for i in 4:
			var tree := Vector3((4.7 - i * 0.9) * side, 0.06, -2.37)
			_tree(batch, tree, [2.83, 3.46, 2.53, 1.92][i], i)
		_tree(batch, Vector3(5.62 * side, 0.06, 0.9), 2.7, 0)
		_tree(batch, Vector3(5.05 * side, 0.06, 1.94), 1.84, 3)
		for j in 6:
			var rock := Vector3((2.3 + j * 0.47) * side, 0.18, 2.63 + 0.13 * cos(j * 3.1))
			batch.box(rock, Vector3(0.47, 0.39 + 0.2 * sin(j), 0.51), Color("457442") if j % 3 else Color("94a045"), 0.1 * j)
			batch.box(rock + Vector3(0.06, 0.19, 0.18), Vector3.ONE * 0.165, Market.CANVAS if j % 2 else Color("ff6437"))
	for i in 12:
		var x := (i - 5.5) * 0.29
		var point := Vector3(x, -0.32, 0.15 + 0.14 * sin(i * 1.7))
		batch.box(point - Vector3.UP * 0.49, Vector3(0.29, 0.96, 7.62), Color("196281"))
		batch.box(point, Vector3(0.29, 0.19, 7.65), Color("37b9bd") if i % 3 else Color("238fa9"))
		for z: int in [-2, 3]:
			batch.box(point + Vector3(0, 0.1, z + 0.6 * sin(i)), Vector3(0.13, 0.034, 0.46), Color("9cf3e1"))

func _tree(batch: RefCounted, point: Vector3, height: float, index: int) -> void:
	var tones := [Color("26735d"), Color("3c8b62"), Color("d67e29"), Color("79a842")]
	batch.box(point + Vector3.UP * height * 0.35, Vector3(0.25, height * 0.7, 0.25), Market.OAK)
	for tier in 3:
		var width := (0.53 - tier * 0.135) * height
		batch.box(point + Vector3.UP * height * (0.44 + tier * 0.22),
			Vector3(width, height * 0.28, width), tones[index].lightened(tier * 0.1), 0.08 * tier)

func _bridge(batch: RefCounted) -> void:
	for i in 13:
		var rise := 0.11 + 0.24 * sin(PI * i / 12)
		var plank := Vector3((i - 6) * 0.29, rise, 1.0)
		batch.box(plank, Vector3(0.28, 0.145, 1.44), Market.OAK if i % 3 == 0 else Market.PINE)
		if i % 3 != 0: continue
		for side: int in [-1, 1]:
			var post := plank + Vector3(0, 0, 0.66 * side)
			batch.box(post, Vector3(0.17, 1.45, 0.17), Market.BEAM)
			batch.box(post + Vector3.UP * 0.72, Vector3(0.24, 0.12, 0.24), Market.CANVAS)
			if i < 12:
				var tilt := (sin(PI * (i + 3) / 12) - sin(PI * i / 12)) * 0.24
				batch.box(post + Vector3(0.43, 0.53 + tilt / 2, 0), Vector3(0.88, 0.08, 0.08), Market.OAK, 0, tilt)
	# Porter with a red scarf and a bound pack on the high plank.
	var feet := Vector3(-0.2, 0.45, 1.04)
	for x: int in [-1, 1]:
		batch.box(feet + Vector3(x * 0.126, 0.135, 0), Vector3(0.18, 0.27, 0.26), Market.BEAM)
	batch.box(feet + Vector3.UP * 0.48, Vector3(0.44, 0.49, 0.49), Market.SKY)
	batch.box(feet + Vector3.UP * 0.75, Vector3(0.52, 0.15, 0.54), Color("de4e28"))
	batch.box(feet + Vector3.UP * 1.0, Vector3(0.53, 0.45, 0.51), Color("edac73"))
	batch.box(feet + Vector3.UP * 1.25, Vector3(0.75, 0.1, 0.75), Market.CANVAS)
	batch.box(feet + Vector3.UP * 1.38, Vector3(0.51, 0.18, 0.51), Market.BRASS)
	batch.box(feet + Vector3(0.13, 1, 0.26), Vector3(0.074, 0.112, 0.04), Market.BEAM)
	batch.box(feet + Vector3(-0.39, 0.61, 0), Vector3(0.3, 0.58, 0.51), Market.OAK)
	batch.box(feet + Vector3(-0.39, 0.65, 0), Vector3(0.33, 0.11, 0.56), Market.CANVAS)
