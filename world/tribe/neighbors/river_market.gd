extends "res://world/tribe/village_dressing.gd"
## Trading porch on the existing shelter. Only the two display racks reflect
## inventory. Everything shares the shelter's tangent frame and one draw batch.
const BEAM := Color("59311f")
const OAK := Color("a26035")
const PINE := Color("d38a46")
const TEAL := Color("12636a")
const SKY := Color("44aaa4")
const CANVAS := Color("f6dc9c")
const BRASS := Color("f4a739")
const SLATE := Color("344052")

const CAPACITY := 4
const FRUIT_PARTS := 2
const LOG_PARTS := 3
const SETTLE_SECONDS := 0.34
var _stand: MultiMesh
var _first := 0
var _goods: Array[Transform3D] = []
var _tints: Array[Color] = []
var _shown := Vector2i(-1, -1)
var _delivery := 0.0
var _piece := 0
var _slot := 0
var _parts := 0

func dress(origin: Vector3, banner: Vector3, stock: Dictionary = {}) -> void:
	# Sill, raised boardwalk and steps.
	for i in range(9):
		box(origin + Vector3((i - 4) * 0.3, 0.13, 1.53), Vector3(0.29, 0.12, 0.94), OAK if i % 2 == 0 else PINE)
	for side in [-1, 1]:
		box(origin + Vector3(side * 1.05, -0.035, 1.61), Vector3(0.26, 0.24, 0.68), SLATE)
		box(origin + Vector3(side * 1.06, 0.92, 1.62), Vector3(0.115, 1.56, 0.115), BEAM)
		for y in [0.26, 1.42]:
			box(origin + Vector3(side * 1.06, y, 1.62), Vector3(0.16, 0.11, 0.16), BRASS)
		box(origin + Vector3(side * 0.91, 1.43, 1.62), Vector3(0.085, 0.48, 0.085), OAK, 0, -side * 0.76)
	box(origin + Vector3(0, 0.03, 2.12), Vector3(1.75, 0.12, 0.25), BEAM)
	box(origin + Vector3(0, 0.10, 2.12), Vector3(1.8, 0.04, 0.28), PINE)
	box(origin + Vector3(0, 1.59, 1.63), Vector3(2.35, 0.11, 0.12), BEAM)
	# Nine stitched strips and staggered valances under the thatch.
	for i in range(9):
		var x := (i - 4) * 0.304
		var tint := TEAL if i % 2 == 0 else CANVAS
		if i == 4: tint = BRASS
		for row in range(4):
			box(origin + Vector3(x, 1.865 - row * 0.066, 1.15 + row * 0.21), Vector3(0.306, 0.081, 0.235), tint)
		box(origin + Vector3(x, 1.584, 1.865), Vector3(0.302, 0.16, 0.07), tint)
		box(origin + Vector3(x, 1.485, 1.865), Vector3(0.213, 0.068, 0.069), tint)
	# Teal ridge, plank gable and split-colour river emblem.
	box(origin + Vector3(0, 2.806, 0), Vector3(0.29, 0.12, 2.58), TEAL)
	for side in [-1, 1]:
		box(origin + Vector3(0, 2.861, side * 1.12), Vector3(0.35, 0.145, 0.13), BRASS)
		for tier in 3:
			box(origin + Vector3(side * (0.44 + tier * 0.25), 2.54 - 0.22 * tier, 0), Vector3(0.14, 0.06, 2.4), Color("b29951"))
	box(origin + Vector3(0, 2.005, 1.23), Vector3(2.59, 0.125, 0.135), BEAM)
	for side in [-1, 1]:
		box(origin + Vector3(0.58 * side, 2.287, 1.236), Vector3(1.34, 0.113, 0.135), OAK, 0.0, -0.47 * side)
		box(origin + Vector3(1.18 * side, 2.006, 1.313), Vector3(0.08, 0.08, 0.04), BRASS)
	for i in 3:
		box(origin + Vector3(0, 2.255, 1.29 + i * 0.058), Vector3.ONE * (0.445 - i * 0.134) * Vector3(1,1,0.28), [BEAM, BRASS, TEAL][i], 0, PI * 0.25)
	box(banner + Vector3(1.8, 2.3, 0.077), Vector3(0.27, 0.27, 0.045), TEAL, 0, PI * 0.25)
	box(banner + Vector3(1.8, 2.3, 0.11), Vector3(0.12, 0.12, 0.05), CANVAS, 0, PI * 0.25)
	box(banner + Vector3(1.4, 2.81, 0), Vector3(0.20, 0.15, 0.20), BRASS)
	for side in [-1,1]:
		var lantern := origin + Vector3(side * 1.17, 1.188, 1.77)
		box(lantern + Vector3(0, 0.217, 0), Vector3(0.036, 0.24, 0.036), BEAM)
		box(lantern, Vector3(0.16, 0.21, 0.16), Color("ffbf4a"))
		for y in [-0.125, 0.125]:
			box(lantern + Vector3(0, y, 0), Vector3(0.21, 0.045, 0.21), SLATE)
	# Two bays, two independent finite stocks. Empty shelves stay empty.
	for side in [-1,1]:
		var bay := origin + Vector3(0.45 * side, 0.46, 1.45)
		box(bay, Vector3(0.86, 0.53, 0.57), BEAM)
		for i in range(5):
			box(bay + Vector3((i-2) * 0.157, -0.01, 0.29), Vector3(0.144, 0.405, 0.045), OAK if i % 2 == 0 else PINE)
		for y in [-0.20,0.23]:
			box(bay + Vector3(0, y, 0), Vector3(0.88, 0.057, 0.69), PINE)
		box(bay + Vector3(0,0.08,0.357), Vector3(0.27, 0.3, 0.025), TEAL if side < 0 else BRASS)
		box(bay + Vector3(0,0.075,0.385), Vector3(0.105, 0.105, 0.025), CANVAS, 0, PI * 0.25)
	# The council's static diorama supplies its stock at build time.
	if not stock.is_empty(): _racks(origin, clampi(stock.food, 0, CAPACITY), clampi(stock.wood, 0, CAPACITY))

func _racks(origin: Vector3, fruit: int, logs: int) -> void:
	for i in fruit:
		var pos := origin + Vector3(-0.595 + (i % 2) * 0.293, 0.825, 1.29 + (i / 2) * 0.304)
		box(pos, Vector3(0.239, 0.214, 0.236), Color("d8512d") if i % 3 != 1 else Color("e89227"))
		box(pos + Vector3(0.037,0.129,0), Vector3(0.115,0.053,0.075), Color("619647"), 0.1, 0.48)
	for i in logs:
		var pos := origin + Vector3(0.32 + (i % 2) * 0.263, 0.82 + (i / 2) * 0.202, 1.47)
		box(pos, Vector3(0.203, 0.19, 0.572), OAK)
		box(pos + Vector3(0,0,0.29), Vector3(0.17, 0.158, 0.032), CANVAS)
		box(pos + Vector3(0,0,0.313), Vector3(0.079, 0.063, 0.02), PINE)

## Keep the stall and its light alive for the lifetime of the agreement.
## Only the tail of the shared batch changes when goods change hands.
func open_counter(parent: Node3D, origin: Vector3, stock: Dictionary) -> MultiMeshInstance3D:
	_first = _frames.size()
	_racks(origin, CAPACITY, CAPACITY)
	_goods = _frames.slice(_first)
	_tints = _colors.slice(_first)
	var stand := finish(parent, "RiverMarket")
	_stand = stand.multimesh
	restock(stock)
	return stand

func restock(stock: Dictionary) -> void:
	var next := Vector2i(clampi(stock.food, 0, CAPACITY), clampi(stock.wood, 0, CAPACITY))
	if next == _shown: return
	var fruit := next.x * FRUIT_PARTS
	var logs := next.y * LOG_PARTS
	var timber := CAPACITY * FRUIT_PARTS
	# Keep all visible instances contiguous, so an empty bay costs no draws.
	_delivery = 0.0
	for index in fruit + logs:
		var source := index if index < fruit else timber + index - fruit
		_stand.set_instance_transform(_first + index, _goods[source])
		_stand.set_instance_color(_first + index, _tints[source])
	_stand.visible_instance_count = _first + fruit + logs
	# A loaded game has no arrival. Only an actual increase on a live
	# counter sets one new piece down. Existing items never move.
	if _shown.x >= 0 and (next.x > _shown.x or next.y > _shown.y):
		var food := next.x > _shown.x
		_parts = FRUIT_PARTS if food else LOG_PARTS
		_piece = fruit - _parts if food else timber + logs - _parts
		_slot = _first + (fruit if food else fruit + logs) - _parts
		_delivery = SETTLE_SECONDS
		_lower_goods()
	_shown = next

func advance(dt: float) -> void:
	if _delivery <= 0.0 or dt <= 0.0: return
	_delivery = maxf(0.0, _delivery - dt)
	_lower_goods()

func _lower_goods() -> void:
	var left := _delivery / SETTLE_SECONDS
	var lift := Vector3(0, 0.21 * left * (2.0 - left), 0.18 * left)
	for i in _parts:
		_stand.set_instance_transform(_slot + i, _goods[_piece + i].translated(lift))

## Two streamers and a shared lozenge above the ridge. Same mesh and ground
## frame as the stall, without collisions or changes to pathfinding.
func dress_alliance(origin: Vector3) -> void:
	var ridge := origin + Vector3(0, 3.36, 0.32)
	box(ridge - Vector3(0, 0.38, 0), Vector3(0.13, 1.49, 0.13), BEAM)
	box(ridge, Vector3(2.36, 0.11, 0.14), OAK)
	box(ridge + Vector3(0, 0.36, 0.01), Vector3.ONE * 0.27, BRASS, 0, PI / 4)
	for side in [-1, 1]:
		var color := SKY if side < 0 else BRASS
		var point := ridge + Vector3(side * 0.72, 0, 0)
		box(point, Vector3(0.83, 0.11, 0.21), CANVAS)
		for i in 4:
			box(point + Vector3(0, -0.145 - 0.18 * i, 0.05 * i), Vector3(0.72 - maxf(0, i - 1) * 0.18, 0.184, 0.085), color)
		box(point + Vector3(0, -0.32, 0.145), Vector3(0.24, 0.24, 0.06), TEAL, 0, PI / 4)
		box(point + Vector3(0, -0.32, 0.19), Vector3(0.115, 0.115, 0.055), CANVAS, 0, PI / 4)
		var lamp := origin + Vector3(side * 1.21, 1.27, 1.84)
		box(lamp, Vector3(0.23, 0.3, 0.23), CANVAS)
		for dy in [-0.18, 0.18]:
			box(lamp + Vector3(0, dy, 0), Vector3(0.28, 0.07, 0.28), TEAL)
		box(lamp + Vector3(0, 0.32, 0), Vector3(0.048, 0.28, 0.048), BEAM)

## One small warm pool beneath the two lanterns. No shadow pass, particles,
## timer or per-lamp processing. Only the actual allied market has a light.
func lanterns(stand: MultiMeshInstance3D, origin: Vector3) -> void:
	var glow := OmniLight3D.new()
	glow.name = "Lanterns"
	glow.position = origin + Vector3(0, 1.53, 2.45)
	glow.light_color = Color("ffc477")
	glow.light_energy = 2.45
	glow.omni_range = 4.7
	glow.omni_attenuation = 1.1
	glow.shadow_enabled = false
	glow.distance_fade_enabled = true
	glow.distance_fade_begin = 33.0
	glow.distance_fade_length = 12.0
	stand.add_child(glow)
