extends Node3D
## A short, repeatable field trip. Only one multimesh per landmark, owned by
## the existing terrain stream. The collection is local to this expedition.
const Space = preload("res://world/surface/gameplay_space.gd")
const Text = preload("res://core/localization/ui_text.gd")
const NAMES := ["AW_CRYSTALS", "AW_MORELS", "AW_RIBS", "AW_ARCH", "AW_BLOOM", "AW_SPIRAL"]
const SONGS := [[1.0, 1.25, 1.5], [1.4, 1.1, 1.4], [0.85, 0.72, 0.57], [0.75, 1.12, 0.75], [1.1, 1.33, 1.65], [1.52, 1.24, 1.0]]
var kind: int
var _player: CharacterBody3D
var _seen: Dictionary
var _pieces: Array[Transform3D] = []
var _colors: Array[Color] = []
var _tick := 0.0
var _close := false
var _beat := -1

static func place(bush: Node3D, key: String, observer: CharacterBody3D, collection: Dictionary) -> void:
	var number := key.sha256_text().left(7).hex_to_int()
	if number % 5 != 0: return
	var offset := Vector3.RIGHT.rotated(Vector3.UP, (number % 41) * TAU / 41.0) * 3.25
	var guess := Space.offset(bush, bush.global_position, offset)
	var hit := Space.floor_hit(bush, guess, 2.2, 3.2)
	if hit.is_empty() or hit.normal.dot(Space.up(bush, guess)) < 0.96: return
	if not Space.dry(bush, hit.position): return
	var site := new()
	site.kind = (floori(number / 5.0)) % NAMES.size()
	site._player = observer
	site._seen = collection
	site._tick = float(number % 10) * 0.035
	bush.add_child(site)
	site.global_transform = Transform3D(Space.frame(bush, hit.position, -offset), hit.position)
	site.build()

func _box(center: Vector3, dims: Vector3, tint: String, rot := 0.0) -> void:
	_pieces.append(Transform3D(Basis(Vector3.UP, rot).scaled_local(dims), center))
	_colors.append(Color(tint))

func build() -> void:
	add_to_group(&"resonant_site")
	match kind:
		0:
			for i in 7:
				var p := Vector3.ZERO if i == 0 else Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6) * 0.65
				var h := 2.9 if i == 0 else 0.65 + float(i % 4) * 0.38
				_box(p + Vector3.UP * (h * 0.5 - 0.15), Vector3(0.35,h + 0.3,0.35), "5778c9", i)
				_box(p + Vector3.UP * h, Vector3(0.28,0.32,0.28), "75efd8", i)
				_box(p + Vector3.UP * (h+0.21), Vector3(0.14,0.12,0.14), "ddffff", i)
		1:
			for i in 4:
				var p := Vector3.ZERO if i == 0 else Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 3) * 1.05
				var h := 1.82 if i == 0 else 0.32 + 0.19 * i
				_box(p + Vector3.UP * (h*0.5-0.18), Vector3(0.24,h+0.36,0.24), "c9ae8a")
				_box(p + Vector3.UP * h, Vector3(0.82,0.24,0.82)*h, "46c7bb", i)
				_box(p + Vector3.UP * h * 1.18, Vector3(0.58,0.20,0.58)*h, "256579", i)
				_box(p + Vector3.UP * h * 1.3, Vector3(0.22,0.08,0.22)*h, "ceffba", i)
		2:
			_box(Vector3.ZERO,Vector3(0.3,0.4,3.8),"b19c71")
			for i in 6:
				var h := 1.65 - absf(i-2.5)*0.41
				for sign_x in [-1,1]:
					var p := Vector3(sign_x*(0.62+h*0.22),0,(i-2.5)*0.6)
					_box(p + Vector3.UP*(h*0.5-0.18),Vector3(0.22,h+0.36,0.23),"dbc996")
					_box(p + Vector3(-sign_x*0.18,h,0),Vector3(0.55,0.2,0.23),"f8edbf")
		3:
			for side in [-1,1]:
				for i in 6:
					_box(Vector3(side * (1.3 - maxf(i-3,0)*0.25), i*0.5, 0),Vector3(0.55,0.54,0.75),"504971" if i%2 == 0 else "735c77")
			_box(Vector3(0,2.95,0),Vector3(1.43,0.48,0.72),"b17b62")
			_box(Vector3(0,3.28,0),Vector3(0.45,0.25,0.45),"ffd479")
		4:
			_box(Vector3(0,1.05,0), Vector3(0.32,2.8,0.32), "366a55")
			for i in 9:
				var angle := i * TAU / 9
				var stem := Vector3.RIGHT.rotated(Vector3.UP, angle)
				_box(stem*0.47+Vector3.UP*(0.5+0.14*i),Vector3(1.0,0.15,0.41),"78b454",angle)
				_box(stem*0.62+Vector3.UP*(2.5+i%2*0.18),Vector3(0.9,0.28,0.46),"ec6689",angle)
			_box(Vector3(0,2.86,0),Vector3(0.57,0.48,0.57),"ffcb57")
		5:
			for i in 23:
				var p := Vector3.RIGHT.rotated(Vector3.UP, i * 0.56) * (1.7-i*0.07)
				_box(p + Vector3.UP * (0.036*i-0.2),Vector3(0.33,0.072*i+0.43,0.33),"7c9a9f",i)
				_box(p + Vector3.UP * (0.072*i+0.08),Vector3(0.35,0.12,0.35),"f9c672",i)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var cube := BoxMesh.new()
	cube.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = cube
	batch.instance_count = _pieces.size()
	for i in _pieces.size():
		batch.set_instance_transform(i, _pieces[i])
		batch.set_instance_color(i, _colors[i])
	var display := MultiMeshInstance3D.new()
	display.multimesh = batch
	add_child(display)
	_pieces.clear()
	_colors.clear()

func _process(delta: float) -> void:
	if not is_instance_valid(_player) or _player.is_dead: return
	var state := get_node("/root/GameState")
	if state.current_phase != 0: return
	_tick -= state.simulation_delta(delta)
	if _tick > 0.0: return
	_tick = 0.34
	var distance := global_position.distance_squared_to(_player.global_position)
	if distance > 100.0:
		_close = false
		_beat = -1
	if distance > 25.0: return
	if not _close:
		_close = true
		_player.show_gameplay_message(Text.format_text("AW_SITE", {"name": Text.text(NAMES[kind])}), 3.4)
	if _beat < 0: return
	var sound := &"creature_throat_friend" if kind in [2,3] else &"creature_chirp_friend"
	get_node("/root/AudioManager").play_world(sound, global_position, -2.0, SONGS[kind][_beat], get_instance_id(), 2)
	_beat = _beat + 1 if _beat < 2 else -1

func answer(actor: CharacterBody3D, control: Node) -> bool:
	if actor != _player or actor.global_position.distance_squared_to(global_position) > 25.0: return false
	_close = true
	_beat = 0
	_tick = 0.18
	var first := not _seen.has(kind)
	_seen[kind] = true
	if first:
		control.stamina = minf(control.MAX_STAMINA, control.stamina + 30.0)
		if _seen.size() == NAMES.size(): control.echo_game.tailwind = maxf(control.echo_game.tailwind, 60.0)
	var key := "AW_SITE_AGAIN" if not first else ("AW_SITE_ALL" if _seen.size() == NAMES.size() else "AW_SITE_FOUND")
	actor.show_gameplay_message(Text.format_text(key, {"name": Text.text(NAMES[kind]), "n": _seen.size()}), 3.5)
	return true
