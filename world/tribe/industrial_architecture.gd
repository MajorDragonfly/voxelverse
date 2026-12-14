extends RefCounted
## Steelwork on the existing workplace sites. The furnace mouth, generator
## terminals and member work positions stay at ground level.
const IRON := Color("2c3949")
const STEEL := Color("435870")
const SAND := Color("dcb57f")
const GLASS := Color("f49f42")
const ROOF := Color("177272")
const BLACK := Color("292135")
const BRASS := Color("d3913f")
const BRICK := Color("a24832")
const MILL_EXTENSION := 4.65
const HUB_HEIGHT := 2.58 + MILL_EXTENSION
const WHEEL_SCALE := 1.68
const STACK_HEIGHT := 8.32
const STACK_OFFSET := Vector3(0.42, 0, -0.39)

static func pylon(m: RefCounted, at: Vector3) -> void:
	for s in [-1, 1]:
		for z in [-1, 1]:
			var foot := at + Vector3(s * 0.79, 0, z * 0.66)
			m.box(foot + Vector3.UP * 0.24, Vector3(0.55, 0.48, 0.56), STEEL)
			m.box(foot + Vector3.UP * 0.48, Vector3(0.59, 0.11, 0.61), BRASS)
			m.box(at + Vector3(s * 0.64, 1.41, z * 0.6), Vector3(0.19, 2.07, 0.18), IRON, 0, s * 0.15)
			m.box(at + Vector3(s * 0.42, 4.62, z * 0.43), Vector3(0.15, 4.68, 0.16), STEEL, 0, s * 0.04)
		# Lattice bracing, visible even as the village camera turns.
		for bay in 4:
			var h := 2.96 + bay * 1.1
			var angle := (0.72 if bay % 2 == 0 else -0.72)
			m.box(at + Vector3(0, h, s * 0.44), Vector3(0.106, 1.40, 0.10), IRON, 0, angle)
			m.box(at + Vector3(s * (0.5 - bay * 0.04), h, 0), Vector3(0.10, 1.39, 0.10), IRON, PI / 2, angle)
	for bay in 5:
		m.box(at + Vector3.UP * (2.43 + bay * 1.095), Vector3(1.38 - bay * 0.1, 0.14, 1.2), ROOF if bay % 2 else BRASS)
	m.box(at + Vector3.UP * 2.36, Vector3(2.06, 0.17, 1.88), STEEL)
	m.box(at + Vector3.UP * 6.78, Vector3(1.59, 0.16, 1.45), IRON)
	for s in [-1, 1]:
		m.box(at + Vector3(0.87, 1.22, s * 0.22), Vector3(0.07, 2.44, 0.08), IRON)
	for i in 8:
		m.box(at + Vector3(0.87, 0.25 + 0.28 * i, 0), Vector3(0.08, 0.08, 0.49), BRASS)

static func foundry(m: RefCounted, at: Vector3) -> void:
	for side in [-1, 1]:
		m.box(at + Vector3(1.17 * side, 1.19, 0), Vector3(0.43, 2.32, 2.42), BRICK)
		m.box(at + Vector3(1.17 * side, 0.26, 0), Vector3(0.56, 0.52, 2.59), STEEL)
		for y in [0.61, 1.52, 2.1]:
			m.box(at + Vector3(1.17 * side, y, 0), Vector3(0.5, 0.11, 2.52), IRON)
	m.box(at + Vector3(0, 2.39, 0), Vector3(2.96, 0.25, 2.72), IRON)
	m.box(at + Vector3(0, 3.28, 0), Vector3(2.76, 1.71, 2.44), BRICK)
	for face in 4:
		var yaw := PI * 0.5 * face
		var axis := Basis(Vector3.UP, yaw)
		var pos := at + axis.z * (1.24 if face % 2 == 0 else 1.40) + Vector3.UP * 3.26
		m.box(pos, Vector3(2.21, 1.13, 0.13), BLACK, yaw)
		for pane in 5:
			m.box(pos + axis.x * (pane - 2) * 0.41 + axis.z * 0.07, Vector3(0.32, 0.94, 0.06), GLASS if pane % 3 != 1 else SAND, yaw)
		m.box(pos + axis.z * 0.11 + Vector3.UP * 0.14, Vector3(2.23, 0.09, 0.07), IRON, yaw)
		m.box(pos - Vector3.UP * 0.59, Vector3(2.29, 0.13, 0.24), SAND, yaw)
	# North lights and a rain gutter along the sawtooth roof.
	m.box(at + Vector3.UP * 4.12, Vector3(3.12, 0.25, 2.87), STEEL)
	for tooth in 3:
		for step in 4:
			var z := 1.12 - 0.91 * tooth - step * 0.21
			m.box(at + Vector3(0, 4.35 + step * 0.13, z), Vector3(3.01, 0.2, 0.27), ROOF)
		m.box(at + Vector3(0, 4.42, 0.43 - tooth * 0.91), Vector3(2.8, 0.53, 0.12), SAND)
	var base := at + STACK_OFFSET
	for i in 14:
		var span := 1.06 - 0.022 * i
		m.box(base + Vector3.UP * (4.72 + i * 0.25), Vector3(span, 0.255, span), SAND if i in [8, 9, 12] else BRICK if i % 2 else Color("8c3d32"))
	for y in [4.94, 5.94, 7.24, 8.20]:
		m.box(base + Vector3.UP * y, Vector3(1.14, 0.14, 1.14), IRON)
	m.box(base + Vector3.UP * (STACK_HEIGHT - 0.04), Vector3(0.67, 0.08, 0.67), BLACK)
	# Bent copper steam return, deliberately clear of the moving coals.
	m.box(at + Vector3(-1.47, 2.42, 0.93), Vector3(0.24, 4.02, 0.25), BRASS)
	for y in [0.71, 2.39, 4.14]:
		m.box(at + Vector3(-1.47, y, 0.93), Vector3(0.32, 0.18, 0.32), IRON)
	m.box(at + Vector3(-1.00, 4.43, 0.93), Vector3(1.18, 0.2, 0.25), BRASS)

static func headframe(m: RefCounted, at: Vector3) -> void:
	for side in [-1, 1]:
		for z in [-0.61, 0.61]:
			m.box(at + Vector3(side * 0.71, 2.12, z), Vector3(0.22, 4.23, 0.22), STEEL, 0, side * 0.09)
			m.box(at + Vector3(0, 2.45, z), Vector3(0.12, 2.2, 0.12), IRON, 0, side * 0.63)
	for y in [1.51, 3.43, 4.18]:
		m.box(at + Vector3.UP * y, Vector3(2.03, 0.18, 1.78), ROOF)
	for i in 8:
		var angle := TAU * i / 8.0
		var pos := Basis(Vector3.BACK, angle) * Vector3(0, 0.58, 0)
		m.box(at + Vector3(0, 4.27, 0.95) + pos, Vector3(0.51, 0.14, 0.15), BRASS, 0, angle)
		m.box(at + Vector3(0, 4.27, 0.95) + pos * 0.5, Vector3(0.055, 0.6, 0.09), IRON, 0, angle)
	m.box(at + Vector3(0, 4.27, 0.68), Vector3(0.26, 0.26, 0.85), SAND)
	m.box(at + Vector3(0.61, 2.7, 0.95), Vector3(0.06, 3.12, 0.06), BLACK)
	m.box(at + Vector3(0.61, 0.95, 0.95), Vector3(0.52, 0.42, 0.52), BRICK)
