extends CanvasLayer
## A short shot of the actual character and landscape, never a scene reload.
const Style = preload("res://ui/frontend/menu_style.gd")
const Settlement = preload("res://ui/frontend/chapter_settlement.gd")
const HEADINGS := ["AW_HATCH", "AW_TRIBE", "AW_TOWNS", "AW_MODERN", "AW_SPACE", "AW_BEYOND"]
var _actor: CharacterBody3D
var _visual: Node3D
var _previous: Camera3D
var _camera: Camera3D
var _shell: Node3D
var _town: Settlement
var _pieces: Array[Node3D] = []
var _hidden: Array[CanvasLayer] = []
var _elapsed := 0.0
var _started_ms := 0
var _hatch := false
var _was_paused := false
var _was_visible := true
var _done := false
var _hud: Control

func begin(actor: CharacterBody3D, phase: int) -> void:
	layer = 95
	process_mode = PROCESS_MODE_ALWAYS
	_actor = actor
	_hatch = phase == 0
	_visual = actor.get_node("CreatureRuntimeVisual")
	_was_visible = _visual.visible
	_previous = get_viewport().get_camera_3d()
	_was_paused = get_tree().paused
	get_tree().paused = true
	for item: Node in get_parent().find_children("*", "CanvasLayer", true, false):
		if item != self and item.visible:
			_hidden.append(item)
			item.hide()
	_camera = Camera3D.new()
	_camera.near = 0.07
	_camera.far = 30000.0
	_camera.fov = 49.0
	add_child(_camera)
	_camera.make_current()
	if _hatch:
		_visual.hide()
		_build_egg()
	elif phase in [2, 3]:
		var tribe := get_parent().get_node_or_null("Nest/Tribe")
		if tribe != null:
			_town = Settlement.new()
			_town.name = "ChapterSettlement"
			add_child(_town)
			if not _town.compose(tribe, phase, actor):
				_town.queue_free()
				_town = null
	_hud = Control.new()
	_hud.theme = Style.theme()
	add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for bottom: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Style.INK
		_hud.add_child(bar)
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE if bottom else Control.PRESET_TOP_WIDE)
		if bottom: bar.offset_top = -62
		else: bar.offset_bottom = 30
	var title := Style.label(_hud, HEADINGS[clampi(phase, 0, HEADINGS.size()-1)], 24, Style.ACCENT)
	title.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	title.offset_left = 32
	title.offset_top = -62
	title.offset_bottom = 0
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var skip := Style.label(_hud, "AW_SKIP", 16, Style.MUTED)
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	skip.offset_right = -32
	skip.offset_top = -62
	skip.offset_bottom = 0
	skip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_started_ms = Time.get_ticks_msec()
	_pose(0.0)

func _build_egg() -> void:
	_shell = Node3D.new()
	add_child(_shell)
	_shell.global_transform = _actor.global_transform
	# Irregular rings leave a jagged split. Individual blocks travel along
	# parabolas in the local tangent frame of the planet.
	var tiles: Array[BoxMesh] = []
	for tint: Color in [Color("ffeac0"), Color("efc888"), Color("fff7dc"), Color("a96d44")]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.emission_enabled = true
		mat.emission = tint * 0.11
		var tile := BoxMesh.new()
		tile.size = Vector3(0.32, 0.31, 0.31)
		tile.material = mat
		tiles.append(tile)
	for y in range(-4, 5):
		for x in range(-3, 4):
			for z in range(-3, 4):
				var r := Vector3(x / (3.3 - y * 0.10), y / 4.5, z / (3.3 - y * 0.10)).length()
				if r > 1.0 or r < 0.68: continue
				var piece := MeshInstance3D.new()
				var k := absi(x * 11 + y * 17 + z * 7 + x*z*3)
				piece.mesh = tiles[3 if k % 13 == 0 else (1 if y < -1 else (2 if y > 1 else 0))]
				_shell.add_child(piece)
				piece.position = Vector3(x * 0.29, (y + 4.5) * 0.28, z * 0.29)
				piece.set_meta("start", piece.position)
				_pieces.append(piece)

func _pose(t: float) -> void:
	var ease := smoothstep(0.0, 1.0, t)
	if _town != null:
		_town.pose(_camera, ease)
		return
	var angle := lerpf(-0.88, 0.66, ease)
	var radius := lerpf(5.8, 4.5, ease) if _hatch else lerpf(6.0, 19.0, ease)
	var center := _actor.global_position + _actor.up_direction * (1.0 if _hatch else 1.5)
	var local := Vector3(sin(angle) * radius, 1.35 + (1.5 if _hatch else 10.0) * ease, -cos(angle) * radius)
	var eye := center + _actor.global_basis * local
	var ray := PhysicsRayQueryParameters3D.create(center, eye, 1, [_actor.get_rid()])
	var hit := _actor.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty(): eye = center.lerp(hit.position, 0.90)
	if eye.distance_to(center) > 0.07: _camera.look_at_from_position(eye, center, _actor.up_direction)
	if not _hatch: return
	var flight := maxf(0.0, _elapsed - 1.05)
	if flight <= 0.0:
		_shell.rotation = _actor.rotation
		_shell.rotate_object_local(Vector3.FORWARD, sin(t * 85.0) * 0.09 * smoothstep(0.02, 0.26, t))
		return
	_visual.visible = _was_visible
	for piece in _pieces:
		var start: Vector3 = piece.get_meta("start")
		var v := Vector3(start.x * 3.25, start.y * 1.35, start.z * 3.25)
		piece.position = start + v * flight - Vector3.UP * 5.9 * flight * flight
		piece.rotation = Vector3(v.z, 0.45 + start.y, -v.x) * flight
		piece.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(0.18, 0.94, flight))
		piece.visible = piece.position.y > 0.0 and flight < 1.1

func _process(delta: float) -> void:
	if _done: return
	_elapsed += delta
	# Physics delta can be capped on very slow renderers. Only the chapter
	# camera uses real time here. The world stays paused throughout the shot.
	if not _hatch:
		_elapsed = maxf(_elapsed, (Time.get_ticks_msec() - _started_ms) / 1000.0)
	var t := minf(1.0, _elapsed / (3.4 if _hatch else 2.8))
	_pose(t)
	if t >= 1.0: finish()

func _input(event: InputEvent) -> void:
	if _done: return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
		finish()
	elif event is InputEventMouseButton and event.pressed:
		finish()

func finish() -> void:
	if _done: return
	_done = true
	for hud in _hidden:
		if is_instance_valid(hud): hud.show()
	if is_instance_valid(_visual): _visual.visible = _was_visible
	if is_instance_valid(_previous): _previous.make_current()
	get_tree().paused = _was_paused
	queue_free()
