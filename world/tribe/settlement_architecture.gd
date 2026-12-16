extends RefCounted
## Local metres. Keep the saved doorway and lane free beneath the projecting
## floors. Each finished house costs one static batch and one for the glazing.
const HousingTech = preload("res://world/tribe/medieval_technology.gd")
const Forms = preload("res://world/tribe/village_dressing.gd")
const OAK := Color("59342a")
const WOOD := Color("994c29")
const OCHRE := Color("d98b3c")
const DARK := Color("352535")
const SLATE := Color("344459")
const STONE := Color("79717a")
const ASHLAR := Color("c29f78")
const TRIM := Color("ffda9d")
const IRON := Color("253443")
const COPPER := Color("166b69")
const LIGHT := Color("ffc362")
const BRICK := Color("9d4537")
const UPPER_BASE := 2.26

static func era(node: Node) -> int:
	if not node.is_inside_tree(): return 1
	var state := node.get_node_or_null("/root/GameState")
	return clampi(int(state.current_phase), 1, 3) if state else 1

static func cornice(phase: int) -> float:
	return 6.78 if phase >= 3 else 4.12

static func width(phase: int) -> float:
	return 3.02 if phase >= 3 else 2.62

static func antiquity(data: Dictionary, phase: int) -> bool:
	return phase == 2 and not HousingTech.unlocked(data)

static func caption(phase: int, tent: bool, antique: bool) -> String:
	if phase == 1: return "VILLAGE_WORLD_TENT" if tent else "VILLAGE_WORLD_HUT"
	if tent: return "CAMP_SMALL_HOME"
	if antique: return "VILLAGE_WORLD_ANTIQUE"
	return "VILLAGE_WORLD_TIMBER" if phase == 2 else "VILLAGE_WORLD_TOWNHOUSE"

static func roof_height(phase: int, tent: bool, antique := true) -> float:
	if phase <= 1: return 3.28
	if tent: return 3.62
	if phase == 2 and antique: return 5.42
	return 8.44 if phase >= 3 else 5.84

static func dress(parent: Node3D, phase: int, tent: bool, variant: int, antique := true) -> void:
	var model := Forms.new()
	var glass := Forms.new()
	if phase <= 1:
		if tent: _canvas(model, variant)
		else: _thatch(model)
	elif phase == 2 and antique:
		_courtyard(model, glass, tent)
	else:
		var city := phase >= 3
		var accent: Color = [COPPER, Color("992e31"), Color("344869")][variant % 3]
		_arcade(model, glass, city, accent)
		if tent:
			_tile_roof(model, 2.35, SLATE if city else BRICK)
		elif city:
			_storey(model, glass, 3.39, accent, variant, false)
			_storey(model, glass, 5.65, accent, variant, true)
			_mansard(model, glass, accent, variant)
		else:
			_timber(model, glass, accent)
	# Recessed floorboards and opened shutters. Neither occupies the saved
	# passage or changes the walking collision of existing inhabitants.
	for i in 7:
		model.box(Vector3((i - 3) * 0.255, 0.019, 0.06), Vector3(0.249, 0.035, 1.94), WOOD if i % 2 else OAK)
	if phase >= 2:
		for side in [-1, 1]:
			model.box(Vector3(side * 0.837, 0.89, 0.63), Vector3(0.065, 1.74, 0.75), WOOD)
			for y in [0.24, 1.51]:
				model.box(Vector3(side * 0.809, y, 0.63), Vector3(0.025, 0.095, 0.68), IRON)
		glass.box(Vector3(0, 1.24, -0.91), Vector3(0.67, 0.73, 0.08), LIGHT)
		model.box(Vector3(0, 1.24, -0.85), Vector3(0.06, 0.77, 0.05), DARK)
		model.box(Vector3(0, 1.24, -0.85), Vector3(0.7, 0.06, 0.05), DARK)
	if not tent or phase >= 2: _garden(model, phase, variant)
	model.finish(parent, "Architecture")
	var panes := glass.finish(parent, "AmberWindows", false)
	if panes:
		var material: StandardMaterial3D = panes.material_override
		material.emission_enabled = true
		material.emission = Color("fb8f2f")
		material.emission_energy_multiplier = 0.62

# Keep the entire walking opening clear. The short rails sit beside the
# landing under the eaves and share its existing static draw call.
static func _garden(m: RefCounted, phase: int, variant: int) -> void:
	for s in [-1, 1]:
		var at := Vector3(s * 1.06, 0, 1.58)
		var pot := WOOD if phase == 1 else OAK if phase == 2 else BRICK
		m.box(at + Vector3.UP * 0.075, Vector3(0.44, 0.27, 0.73), pot)
		m.box(at + Vector3.UP * 0.235, Vector3(0.49, 0.08, 0.78), ASHLAR if phase < 3 else TRIM)
		m.box(at + Vector3.UP * 0.28, Vector3(0.41, 0.04, 0.69), DARK)
		var petals: Color = [LIGHT, Color("f86949"), Color("ffe6af")][posmod(variant + s, 3)]
		for i in 3:
			var leaf := at + Vector3(0.055 if i == 1 else -0.035, 0.35, (i - 1) * 0.215)
			m.box(leaf, Vector3(0.28, 0.18 + i * 0.027, 0.24), Color("39704a") if i == 1 else Color("66933b"))
			m.box(leaf + Vector3(0.05, 0.12, 0), Vector3(0.14, 0.12, 0.14), petals)
		if phase <= 1: continue
		var stain := OAK if phase == 2 else IRON
		for i in 3:
			var post := at + Vector3(s * 0.30, 0.30, i * 0.32 - 0.32)
			m.box(post, Vector3(0.085, 0.64, 0.09), stain)
			m.box(post + Vector3.UP * 0.32, Vector3(0.115, 0.08, 0.115), OCHRE)
		for y in [0.19, 0.47]:
			m.box(at + Vector3(s * 0.30, y, 0), Vector3(0.083, 0.069, 0.77), stain)

static func flue(variant: int) -> Vector3:
	return Vector3(0.91 if variant % 2 else -0.91, 7.71, -0.7)

# Side panels lean away from the unchanged door and footpath. The woven
# edge, guy posts, rolled flap and sleeping mat share one instanced batch.
static func _canvas(m: RefCounted, variant: int) -> void:
	var cloth := Color("f0cca0")
	var stripe := COPPER if variant % 2 == 0 else Color("ad4932")
	for side: int in [-1, 1]:
		for i in 14:
			var x := 1.44 - i * 0.068 if i < 10 else 0.72 - (i - 10) * 0.185
			var y := 0.12 + i * 0.216
			var color := TRIM if i % 3 == 2 else cloth
			if i in [1, 8, 12]: color = stripe
			m.box(Vector3(side * x, y, 0), Vector3(0.255, 0.246, 2.45), color)
			# Narrow folds beside the doorway. Close the gable above head height.
			var inner := 0.81 if i < 9 else 0.0
			for end: int in [-1, 1]:
				var opening := inner if end == 1 else 0.0
				var w := x + 0.10 - opening
				m.box(Vector3(side * (opening + w * 0.5), y, end * 1.12), Vector3(w, 0.23, 0.14), color.darkened(0.09))
		for z in [-1.25, 1.25]:
			m.box(Vector3(side * 1.07, 1.05, z), Vector3(0.115, 2.18, 0.115), OAK, 0, side * 0.235)
			m.box(Vector3(side * 0.40, 2.60, z), Vector3(0.115, 1.77, 0.115), WOOD, 0, side * 0.68)
			m.box(Vector3(side * 1.36, 0.21, z), Vector3(0.25, 0.4, 0.28), OAK)
			m.box(Vector3(side * 1.36, 0.32, z), Vector3(0.28, 0.095, 0.31), OCHRE)
		for y in [0.72, 1.76]:
			m.box(Vector3(side * (1.32 - 0.24 * y), y, 1.25), Vector3(0.29, 0.13, 0.18), stripe)
	m.box(Vector3(0, 3.024, 0), Vector3(0.31, 0.175, 2.96), OAK)
	m.box(Vector3(0, 3.10, 0), Vector3(0.22, 0.08, 2.57), stripe)
	m.box(Vector3(0, 2.065, 1.255), Vector3(1.73, 0.24, 0.20), ASHLAR)
	for x in [-0.50, 0.50]:
		m.box(Vector3(x, 2.065, 1.255), Vector3(0.13, 0.26, 0.22), stripe)
	m.box(Vector3(0, 2.45, 1.21), Vector3(0.34, 0.34, 0.08), stripe, 0, PI / 4)
	m.box(Vector3(0, 2.45, 1.26), Vector3(0.16, 0.16, 0.04), LIGHT, 0, PI / 4)
	m.box(Vector3(-0.49, 0.09, -0.07), Vector3(0.69, 0.13, 1.48), stripe)
	m.box(Vector3(-0.49, 0.19, -0.66), Vector3(0.67, 0.16, 0.31), TRIM)
	for row in 6:
		m.box(Vector3(0, 0.03, 1.10 + row * 0.16), Vector3(1.22, 0.052, 0.16), stripe if row in [1, 4] else ASHLAR)

static func _thatch(m: RefCounted) -> void:
	var straw := [Color("aa652a"), Color("c78339"), Color("de9f41"), Color("e6ad58")]
	for side: int in [-1, 1]:
		for z in [-1.0, 1.0]:
			m.box(Vector3(side * 1.01, 1.08, z), Vector3(0.18, 2.16, 0.21), OAK)
			for y in [0.26, 1.71]:
				m.box(Vector3(side * 1.01, y, z), Vector3(0.206, 0.115, 0.23), OCHRE)
		for y in [0.18, 1.73, 1.97]:
			m.box(Vector3(side, y, 0), Vector3(0.2, 0.18, 2.16), WOOD)
		for i in 7:
			m.box(Vector3(side * 1.07, 0.93, (i - 3) * 0.264), Vector3(0.09, 1.58, 0.237), ASHLAR if i % 2 else OCHRE)
		m.box(Vector3(side * 1.13, 1.16, 0), Vector3(0.12, 0.56, 0.82), DARK)
		for z in [-0.26, 0.0, 0.26]:
			m.box(Vector3(side * 1.19, 1.16, z), Vector3(0.08, 0.49, 0.06), WOOD)
		# Distinct bands of reeds and a slightly uneven edge to each course.
		for rise in 5:
			for strip in 8:
				var tint: Color = straw[(strip + 3 * rise) % 4]
				m.box(Vector3(side * (1.14 - rise * 0.235), 2.21 + rise * 0.215, (strip - 3.5) * 0.343),
					Vector3(0.45, 0.32 + (strip % 2) * 0.05, 0.346), tint)
	for z in [-1.11, 0.0, 1.11]:
		m.box(Vector3(0, 3.17, z), Vector3(0.37, 0.19, 0.12), OAK)
	m.box(Vector3(0, 3.16, 0), Vector3(0.28, 0.16, 2.85), WOOD)
	m.box(Vector3(0, 1.99, 1.11), Vector3(1.95, 0.25, 0.12), OAK)
	m.box(Vector3(0, 2.04, 1.22), Vector3(0.29, 0.29, 0.12), COPPER, 0, PI / 4)
	m.box(Vector3(0, 2.04, 1.29), Vector3(0.15, 0.15, 0.04), LIGHT, 0, PI / 4)
	for i in 6:
		m.box(Vector3(0, 0.025, 1.23 + i * 0.205), Vector3(1.28, 0.05, 0.19), OCHRE if i % 2 else ASHLAR)

static func _tile_roof(m: RefCounted, base: float, tile: Color) -> void:
	m.box(Vector3(0, base, 0), Vector3(2.94, 0.18, 2.98), OAK)
	for i in 6:
		var x := 1.41 - i * 0.248
		var y := base + 0.17 + i * 0.183
		m.box(Vector3(0, y, 0), Vector3(2 * x, 0.20, 2.63), TRIM)
		for side in [-1, 1]:
			m.box(Vector3(side * x, y, 0), Vector3(0.45, 0.21, 3.13), tile)
			for j in 9:
				m.box(Vector3(side * x, y + 0.108, (j - 4) * 0.37), Vector3(0.405, 0.08, 0.105), tile.lightened(0.17))
	m.box(Vector3(0, base + 1.22, 0), Vector3(0.315, 0.165, 3.23), tile.darkened(0.12))

static func _courtyard(m: RefCounted, glass: RefCounted, small: bool) -> void:
	var lime := Color("f2d6a5")
	for side in [-1, 1]:
		m.box(Vector3(side * 1.03, 1.08, 1.29), Vector3(0.25, 2.16, 0.25), lime)
		for y in [0.18, 1.97]:
			m.box(Vector3(side * 1.03, y, 1.29), Vector3(0.40, 0.27, 0.38), ASHLAR)
			m.box(Vector3(side * 1.03, y + 0.09, 1.29), Vector3(0.43, 0.075, 0.42), TRIM)
		m.box(Vector3(side * 1.065, 0.29, 0), Vector3(0.2, 0.58, 2.21), BRICK)
		m.box(Vector3(side * 1.09, 1.19, 0), Vector3(0.14, 0.83, 0.92), OAK)
		for z in [-0.19, 0.19]:
			glass.box(Vector3(side * 1.18, 1.19, z), Vector3(0.055, 0.64, 0.28), LIGHT)
		m.box(Vector3(side * 1.13, 0.78, 0), Vector3(0.27, 0.11, 1.06), TRIM)
	m.box(Vector3(0, 2.13, 0), Vector3(2.68, 0.37, 2.86), lime)
	m.box(Vector3(0, 2.18, 0), Vector3(2.74, 0.095, 2.93), COPPER)
	for i in 4:
		m.box(Vector3(0, 0.025, 1.18 + i * 0.29), Vector3(1.52, 0.05, 0.28), ASHLAR if i % 2 else TRIM)
	if not small:
		m.box(Vector3(0, 3.15, 0), Vector3(2.55, 1.74, 2.55), lime)
		for side: int in [-1, 1]:
			for x in [-0.66, 0.66]:
				m.box(Vector3(x, 3.13, side * 1.30), Vector3(0.75, 0.97, 0.12), OAK)
				glass.box(Vector3(x, 3.13, side * 1.37), Vector3(0.51, 0.76, 0.055), LIGHT)
				m.box(Vector3(x, 2.65, side * 1.36), Vector3(0.87, 0.15, 0.26), BRICK)
				m.box(Vector3(side * 1.31, 3.22, x), Vector3(0.12, 0.84, 0.51), COPPER)
			m.box(Vector3(0, 3.87, side * 1.29), Vector3(2.66, 0.12, 0.14), BRICK)
	_tile_roof(m, 2.32 if small else 4.10, Color("bc4d28"))

static func _arcade(m: RefCounted, glass: RefCounted, city: bool, accent: Color) -> void:
	for s: int in [-1, 1]:
		for z in [-1.0, 1.0]:
			m.box(Vector3(s, 1.05, z), Vector3(0.32, 2.1, 0.35), STONE if city else OAK)
			for y in [0.19, 1.94]:
				m.box(Vector3(s, y, z), Vector3(0.4, 0.34, 0.44), ASHLAR if city else WOOD)
			m.box(Vector3(s * 1.15, 2.09, z * 1.13), Vector3(0.38, 0.31, 0.46), OAK)
		m.box(Vector3(s * 1.08, 0.18, 0), Vector3(0.15, 0.36, 1.9), STONE)
		m.box(Vector3(s * 1.08, 1.26, 0), Vector3(0.15, 1.08, 1.22), DARK)
		glass.box(Vector3(s * 1.16, 1.29, 0), Vector3(0.04, 0.8, 0.91), LIGHT)
		m.box(Vector3(s * 1.19, 1.29, 0), Vector3(0.055, 0.86, 0.09), accent)
		m.box(Vector3(s * 1.17, 0.78, 0), Vector3(0.22, 0.13, 1.3), TRIM)
		m.box(Vector3(s * 0.94, 1.53, 1.24), Vector3(0.21, 0.47, 0.19), IRON)
		glass.box(Vector3(s * 0.94, 1.53, 1.26), Vector3(0.225, 0.28, 0.19), LIGHT)
	m.box(Vector3(0, 2.05, 1.16), Vector3(1.69, 0.27, 0.18), accent)
	m.box(Vector3(0, 2.04, 1.29), Vector3(0.24, 0.24, 0.11), LIGHT, 0, PI / 4)
	m.box(Vector3(0, 2.22, 0), Vector3(2.6, 0.2, 2.6), OAK)
	for i in 4:
		m.box(Vector3(0, 0.03, 1.18 + i * 0.31), Vector3(1.55, 0.06, 0.3), STONE if i % 2 else ASHLAR)

static func _timber(m: RefCounted, glass: RefCounted, accent: Color) -> void:
	m.box(Vector3(0, 3.18, 0), Vector3(2.59, 1.9, 2.59), Color("e4b979"))
	for s: int in [-1, 1]:
		for x in [-1.24, 0.0, 1.24]:
			m.box(Vector3(x, 3.2, s * 1.28), Vector3(0.16, 1.9, 0.15), OAK)
			m.box(Vector3(s * 1.28, 3.2, x), Vector3(0.15, 1.9, 0.16), OAK)
		for side in [-1, 1]:
			m.box(Vector3(s * 0.61, 3.22, side * 1.31), Vector3(0.79, 1.12, 0.13), OAK)
			glass.box(Vector3(s * 0.61, 3.25, side * 1.38), Vector3(0.56, 0.82, 0.06), LIGHT)
			m.box(Vector3(s * 0.61, 3.25, side * 1.43), Vector3(0.08, 0.91, 0.08), WOOD)
			m.box(Vector3(s * 0.61, 2.68, side * 1.39), Vector3(0.93, 0.17, 0.27), accent)
			for dir in [-1, 1]:
				m.box(Vector3(1.32 * side, 3.2, s * 0.61), Vector3(0.14, 1.94, 0.11), OAK, PI * 0.5, dir * 0.54)
	for y in [2.41, 4.02]:
		m.box(Vector3(0, y, 0), Vector3(2.87, 0.22, 2.89), OAK)
	for layer in 7:
		var span := 1.38 - layer * 0.215
		m.box(Vector3(0, 4.19 + layer * 0.245, 0), Vector3(span * 2, 0.26, 2.69), WOOD)
		for side in [-1, 1]:
			m.box(Vector3(side * span, 4.22 + layer * 0.245, 0), Vector3(0.45, 0.31, 3.08), BRICK if layer % 2 else Color("c7592c"))
			m.box(Vector3(side * span, 4.12 + layer * 0.245, 0), Vector3(0.47, 0.08, 3.11), Color("792f2c"))
	m.box(Vector3(0, 4.67, 1.37), Vector3(0.56, 0.56, 0.07), OAK, 0, PI * 0.25)
	glass.box(Vector3(0, 4.67, 1.43), Vector3(0.35, 0.35, 0.05), LIGHT, 0, PI * 0.25)
	m.box(Vector3(0, 5.72, 0), Vector3(0.34, 0.22, 3.2), OAK)

static func _storey(m: RefCounted, glass: RefCounted, y: float, accent: Color, variant: int, top: bool) -> void:
	var facade: Color = [BRICK, Color("c08c55"), Color("b35635")][variant % 3]
	m.box(Vector3(0, y, 0), Vector3(3.0, 2.26, 3.0), facade)
	m.box(Vector3(0, y - 1.02, 0), Vector3(3.19, 0.22, 3.19), ASHLAR)
	m.box(Vector3(0, y - 0.87, 0), Vector3(3.14, 0.10, 3.14), DARK)
	for side in [-1, 1]:
		for i in 6:
			var size := 0.24 if i % 2 else 0.35
			m.box(Vector3(side * 1.4, y - 0.65 + i * 0.29, 1.4), Vector3(size, 0.26, size), ASHLAR)
		for face in 4:
			var yaw := PI * 0.5 * face
			var axis := Basis(Vector3.UP, yaw)
			var pos := axis * Vector3(side * 0.67, y + 0.08, 1.52)
			m.box(pos, Vector3(0.92, 1.48, 0.13), DARK, yaw)
			m.box(pos + axis.z * 0.07, Vector3(0.77, 1.34, 0.07), accent, yaw)
			glass.box(pos + axis.z * 0.115, Vector3(0.57, 1.11, 0.05), LIGHT, yaw)
			m.box(pos + axis.z * 0.15, Vector3(0.055, 1.15, 0.06), IRON, yaw)
			m.box(pos + axis.z * 0.15 + Vector3.UP * 0.18, Vector3(0.66, 0.07, 0.06), IRON, yaw)
			m.box(pos + axis.z * 0.05 + Vector3.UP * 0.78, Vector3(1.03, 0.13, 0.19), TRIM, yaw)
			m.box(pos + axis.z * 0.09 - Vector3.UP * 0.70, Vector3(1.05, 0.16, 0.24), STONE, yaw)
	if top: return
	m.box(Vector3(0, y - 0.75, 1.69), Vector3(2.64, 0.13, 0.54), SLATE)
	m.box(Vector3(0, y - 0.11, 1.88), Vector3(2.64, 0.09, 0.1), accent)
	for picket in 11:
		m.box(Vector3((picket - 5) * 0.25, y - 0.42, 1.88), Vector3(0.06, 0.64, 0.06), IRON)
	for s in [-1, 1]:
		m.box(Vector3(s * 0.87, y - 0.54, 1.84), Vector3(0.76, 0.26, 0.29), WOOD)
		m.box(Vector3(s * 0.86, y - 0.37, 1.85), Vector3(0.72, 0.16, 0.27), Color("427644"))
		for i in 3:
			m.box(Vector3(s * 0.87 + (i - 1) * 0.225, y - 0.25, 1.85), Vector3(0.13, 0.16, 0.16), LIGHT if i == 1 else Color("f34636"))

static func _mansard(m: RefCounted, glass: RefCounted, accent: Color, variant: int) -> void:
	var roof := COPPER if variant % 2 else SLATE
	m.box(Vector3(0, 6.73, 0), Vector3(3.33, 0.21, 3.33), TRIM)
	for row in 5:
		var span := 3.42 - row * 0.36
		m.box(Vector3(0, 6.94 + row * 0.21, 0), Vector3(span, 0.24, span), roof if row % 2 else roof.darkened(0.15))
	m.box(Vector3(0, 7.94, 0), Vector3(2.02, 0.17, 2.02), IRON)
	for s in [-1, 1]:
		m.box(Vector3(0, 7.35, s * 1.42), Vector3(1.0, 0.76, 0.58), accent)
		m.box(Vector3(0, 7.73, s * 1.42), Vector3(1.2, 0.15, 0.73), SLATE)
		glass.box(Vector3(0, 7.38, s * 1.72), Vector3(0.62, 0.4, 0.04), LIGHT)
		m.box(Vector3(0, 7.38, s * 1.76), Vector3(0.08, 0.44, 0.08), IRON)
	var vent := flue(variant)
	m.box(vent, Vector3(0.51, 1.27, 0.48), BRICK)
	m.box(vent + Vector3.UP * 0.60, Vector3(0.67, 0.2, 0.62), STONE)
	m.box(vent + Vector3.UP * 0.71, Vector3(0.36, 0.04, 0.38), DARK)
