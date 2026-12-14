extends Node3D
## Presentation of the two installed workplaces. All shapes use the local
## village frame. One static batch, one moving wheel and one bed of embers.
const Works = preload("res://world/tribe/industrial_architecture.gd")
const Architecture = preload("res://world/tribe/settlement_architecture.gd")
const Forms = preload("res://world/tribe/village_dressing.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Energy = preload("res://world/tribe/modern_energy.gd")
const OAK := Color("75432d")
const PINE := Color("b76b34")
const BRASS := Color("e6a438")
const TEAL := Color("137875")
const IRON := Color("39414b")
const DARK := Color("241f26")
const ASH := Color("646471")
const LINEN := Color("ffe6ac")
var rotor: MultiMeshInstance3D
var coals: MultiMeshInstance3D
var _smoke: MultiMeshInstance3D
var _smoke_time := 0.0
var _speed := 0.0
var _phase := 0.0
var _heat := 0.0
var _layout: Array = []

func sync(stations: Dictionary, phase: int = 0) -> void:
	if phase == 0: phase = Architecture.era(self)
	var city := phase >= 3
	var mill: Dictionary = stations.get(Energy.SOURCE, {})
	var kiln: Dictionary = stations.get(Energy.WORKPLACE, {})
	var layout := [mill.get("id"), mill.get("position"), kiln.get("id"), kiln.get("position"), city]
	if layout == _layout: return
	# A different settlement must not inherit heat or momentum.
	if _layout.is_empty() or _layout[0] != layout[0]:
		_phase = 0.0
		_speed = 0.0
	if _layout.is_empty() or _layout[2] != layout[2]: _heat = 0.0
	_layout = layout.duplicate(true)
	rotor = null
	coals = null
	_smoke = null
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var frame := Forms.new()
	if not mill.is_empty(): _tower(frame, Home.vector(mill.position), city)
	if not kiln.is_empty():
		_furnace(frame, Home.vector(kiln.position))
		if city:
			var at := Home.vector(kiln.position)
			Works.foundry(frame, at)
			_smoke = Forms.new().chimney(self, at + Works.STACK_OFFSET + Vector3.UP * Works.STACK_HEIGHT)
	frame.finish(self, "MasonryAndTimber")

func advance(delta: float, working: bool) -> void:
	if delta <= 0.0: return
	if rotor != null:
		# The wheel coasts between batches. Its rotation never awards power.
		_speed = move_toward(_speed, 1.82 if working else 0.37, 1.4 * delta)
		_phase = fposmod(_phase - _speed * delta, TAU)
		rotor.rotation.z = _phase
	if coals == null or (not working and _heat == 0.0): return
	_heat = move_toward(_heat, 1.0 if working else 0.0, delta * (4.0 if working else 1.5))
	if _smoke != null:
		_smoke_time += delta
		Forms.drift(_smoke, _smoke_time, _heat)
	coals.visible = _heat > 0.0
	coals.scale.y = maxf(0.01, _heat)
	var material: StandardMaterial3D = coals.material_override
	material.emission_energy_multiplier = 0.3 + 1.4 * _heat

func _tower(frame: RefCounted, at: Vector3, city: bool) -> void:
	frame.box(at + Vector3.UP * 0.1, Vector3(1.71, 0.2, 1.35), ASH)
	frame.box(at + Vector3.UP * 0.25, Vector3(1.46, 0.13, 1.17), IRON)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.36, 0.36]:
			frame.box(at + Vector3(side * 0.55, 0.36, z), Vector3(0.3, 0.26, 0.3), OAK)
			frame.box(at + Vector3(side * 0.38, 1.39, z), Vector3(0.17, 2.12, 0.15), PINE, 0.0, 0.16 * side)
			frame.box(at + Vector3(0, 1.04, z), Vector3(0.11, 1.48, 0.11), OAK, 0.0, side * 0.64)
	for y in [0.57, 1.57, 2.36]:
		frame.box(at + Vector3.UP * y, Vector3(1.45 - y * 0.26, 0.13, 1.01), TEAL)
	# Two terminals on a copper-wound drum, set back from the swept plane.
	frame.box(at + Vector3(0, 0.66, 0.51), Vector3(0.75, 0.51, 0.37), IRON)
	for i in 5:
		frame.box(at + Vector3(-0.25 + 0.125 * i, 0.66, 0.56), Vector3(0.072, 0.42, 0.35), BRASS if i % 2 else Color("b65826"))
	for x in [-0.23, 0.23]:
		frame.box(at + Vector3(x, 0.97, 0.56), Vector3(0.09, 0.14, 0.11), TEAL)
	if city:
		Works.pylon(frame, at)
		at += Vector3.UP * Works.MILL_EXTENSION
	frame.box(at + Vector3(0, 2.58, 0), Vector3(0.58, 0.44, 1.03), IRON)
	frame.box(at + Vector3(0, 2.83, 0), Vector3(0.67, 0.1, 1.15), TEAL)
	frame.box(at + Vector3(0, 2.58, -0.75), Vector3(0.14, 0.12, 0.76), OAK)
	frame.box(at + Vector3(0, 2.63, -1.08), Vector3(0.11, 0.43, 0.41), TEAL)
	frame.box(at + Vector3(0, 2.58, 0.57), Vector3(0.24, 0.24, 0.56), BRASS)
	var wheel := Forms.new()
	for i in 4:
		var azimuth := 0.32 + i * TAU / 4.0
		var axis := Basis(Vector3.BACK, azimuth)
		wheel.box(axis * Vector3(0, 0.78, 0), Vector3(0.092, 1.55, 0.12), OAK, 0.0, azimuth)
		for j in 6:
			var width := 0.20 + 0.033 * j
			var center := axis * Vector3(0.034 + width * 0.5, 0.48 + 0.18 * j, 0)
			wheel.box(center, Vector3(width, 0.18, 0.08), TEAL if j == 4 else (BRASS if j == 5 else LINEN), 0.0, azimuth)
		wheel.box(axis * Vector3(0.19, 0.94, 0.055), Vector3(0.36, 0.05, 0.05), PINE, 0.0, azimuth)
	wheel.box(Vector3.ZERO, Vector3(0.43, 0.43, 0.21), TEAL, 0.0, PI / 4.0)
	wheel.box(Vector3(0, 0, 0.13), Vector3(0.26, 0.26, 0.17), BRASS)
	wheel.box(Vector3(0, 0, 0.24), Vector3(0.12, 0.12, 0.08), IRON)
	rotor = wheel.finish(self, "WindWheel")
	if city: rotor.scale = Vector3.ONE * Works.WHEEL_SCALE
	rotor.position = at + Vector3(0, 2.58, 0.93 if city else 0.84)
	rotor.rotation.z = _phase

func _furnace(frame: RefCounted, at: Vector3) -> void:
	var brick := [Color("914332"), Color("a95634"), Color("b7623f"), Color("773834")]
	frame.box(at + Vector3.UP * 0.1, Vector3(2.24, 0.22, 2.03), ASH)
	frame.box(at + Vector3(0, 0.82, -0.07), Vector3(1.81, 1.33, 1.48), Color("663934"))
	# Recess the open hearth and stagger the joints between courses.
	frame.box(at + Vector3(0, 0.73, 0.675), Vector3(1.13, 0.98, 0.035), DARK)
	for row in 6:
		var y := 0.305 + row * 0.206
		for side: float in [-1.0, 1.0]:
			var width := 0.41 if row < 3 else 0.6
			frame.box(at + Vector3(side * (0.945 - width * 0.5), y, 0.74), Vector3(width, 0.19, 0.29), brick[(row + 1 + int(side)) % 4])
			for j in 4:
				frame.box(at + Vector3(side * 0.89, y, -0.65 + j * 0.38 + row % 2 * 0.06), Vector3(0.18, 0.19, 0.36), brick[(row * 3 + j) % 4])
	frame.box(at + Vector3(0, 1.31, 0.77), Vector3(1.39, 0.29, 0.28), IRON)
	frame.box(at + Vector3(0, 1.3, 0.93), Vector3(0.21, 0.21, 0.11), BRASS, 0.0, PI / 4.0)
	frame.box(at + Vector3(0, 0.28, 0.9), Vector3(1.23, 0.15, 0.53), IRON)
	for i in 7:
		frame.box(at + Vector3(0.14 * (i - 3), 0.4, 0.94), Vector3(0.05, 0.19, 0.08), DARK)
	for i in 3:
		frame.box(at + Vector3(0, 1.51 + i * 0.13, -0.01), Vector3(2.08 - i * 0.27, 0.14, 1.93 - i * 0.27), IRON if i != 1 else ASH)
	for i in 5:
		frame.box(at + Vector3(0.36, 1.94 + i * 0.19, -0.33), Vector3(0.65, 0.19, 0.68), brick[i % 4])
	for y in [2.05, 2.61]:
		frame.box(at + Vector3(0.36, y, -0.33), Vector3(0.74, 0.09, 0.76), IRON)
	frame.box(at + Vector3(0.36, 2.83, -0.33), Vector3(0.86, 0.17, 0.86), ASH)
	frame.box(at + Vector3(0.36, 2.925, -0.33), Vector3(0.57, 0.03, 0.57), DARK)
	# Copper pipe and a teal handwheel on the cool side.
	frame.box(at + Vector3(-0.74, 1.49, -0.23), Vector3(0.16, 1.3, 0.19), BRASS)
	frame.box(at + Vector3(-0.31, 2.05, -0.23), Vector3(0.91, 0.18, 0.19), BRASS)
	frame.box(at + Vector3(-0.74, 0.79, 0.94), Vector3(0.24, 0.24, 0.13), TEAL, 0.0, PI / 4.0)
	var fire := Forms.new()
	for i in 7:
		var height: float = [0.26, 0.43, 0.56, 0.40, 0.65, 0.43, 0.22][i]
		var x := 0.134 * (i - 3)
		fire.box(Vector3(x, height / 2.0, 0), Vector3(0.14, height, 0.14), Color("ff5f10"))
		fire.box(Vector3(x, height * 0.26, 0.082), Vector3(0.13, height * 0.52, 0.06), Color("ffd051"))
	coals = fire.finish(self, "FurnaceGlow", false)
	coals.position = at + Vector3(0, 0.35, 0.76)
	coals.visible = _heat > 0.0
	var material: StandardMaterial3D = coals.material_override
	material.emission_enabled = true
	material.emission = Color("e0430d")
