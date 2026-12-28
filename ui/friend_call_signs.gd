extends Control
## A short rising, spatial answer. The sound and the sign share the same
## event, even with muted audio. The note shape distinguishes the two calls.
const INK := Color("102035")
const DURATION := 0.79
const Plates = preload("res://ui/design/voxel_plates.gd")
var _outing: RefCounted
var _notes: Array[Dictionary] = []
var _answer: WeakRef

func _ready() -> void:
	name = "FriendCallSigns"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_NEAREST
	hide()

func call_at(source: Node3D, high: bool) -> void:
	if _notes.size() == 4: _notes.pop_front()
	_notes.append({"actor": weakref(source), "high": high, "elapsed": 0.0})
	show()
	queue_redraw()

func find_at(source: Node3D, icon: String) -> void:
	call_at(source, true)
	_notes.back()["icon"] = icon

func reply_at(source: Node3D) -> void:
	track_answer(source)
	call_at(source, false)
	_notes.back()["reply"] = true

func advance(seconds: float) -> void:
	if _notes.is_empty() and _answer == null: return
	if _answer != null and not is_instance_valid(_answer.get_ref()): _answer = null
	for i in range(_notes.size()-1, -1, -1):
		_notes[i].elapsed += seconds
		if _notes[i].elapsed >= (2.6 if _notes[i].has("icon") else DURATION) or not is_instance_valid(_notes[i].actor.get_ref()):
			_notes.remove_at(i)
	_refresh()

func _refresh() -> void:
	visible = not _notes.is_empty() or _outing != null or _answer != null
	queue_redraw()

func track_answer(animal: Node3D) -> void:
	if animal == null and _answer == null: return
	if _answer != null and animal != null and _answer.get_ref() == animal: return
	for i in range(_notes.size()-1, -1, -1):
		if _notes[i].has("reply"): _notes.remove_at(i)
	_answer = weakref(animal) if animal != null else null
	_refresh()

func track_outing(outing: RefCounted) -> void:
	var active: bool = outing.tag_visible() or (outing.showing_find() and not outing.leader.inspection_mode_enabled)
	if not active and _outing == null: return
	_outing = outing if active else null
	_refresh()

func reset() -> void:
	_outing = null
	_answer = null
	_notes.clear()
	hide()

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var local := get_global_transform_with_canvas().affine_inverse()
	if _outing != null:
		if _outing.tag_visible(): _draw_tag(camera, local)
		elif _outing.showing_find(): _draw_find(camera, local)
	elif _answer != null:
		_draw_answer(camera, local)
	for note: Dictionary in _notes:
		var animal: Node3D = note.actor.get_ref()
		if not is_instance_valid(animal) or not animal.is_inside_tree() or not animal.is_visible_in_tree(): continue
		var point: Vector3 = animal.global_position + animal.up_direction * 1.65
		if camera.is_position_behind(point): continue
		var pos := local * camera.unproject_position(point)
		if note.has("icon"):
			var age: float = note.elapsed / 2.6
			var opacity := 1.0 - smoothstep(0.74, 1.0, age)
			pos.y -= 24.0 + 25.0 * smoothstep(0.0, 0.17, age) + sin(age * TAU * 2.0) * 4.0
			_find_icon(pos, note.icon, opacity)
			continue
		var t: float = note.elapsed / DURATION
		var lift := (1.0 - pow(1.0 - t, 2)) * (49.0 if note.high else 27.0)
		var side := 1.0 if note.high else -1.0
		pos += Vector2(side * (14.0 + 13.0 * sin(t*PI)), -lift)
		var tint := Color("ffdd7d") if note.high else Color("83ffdf")
		var alpha := 1.0 - smoothstep(0.65, 1.0, t)
		var radius := 19.0 + 4.0*sin(t*PI)
		draw_circle(pos, radius, Color(INK, 0.91 * alpha))
		draw_arc(pos, radius, 0, TAU, 28, Color(tint, alpha), 2.0, true)
		# A high call has two linked notes. A low call has one.
		for i in range(2 if note.high else 1):
			var x := (-8.0 + i*11.0) if note.high else -3.0
			var foot := pos + Vector2(x, 6-i*2)
			draw_circle(foot, 4.5, Color(tint, alpha))
			var stem := foot + Vector2(3, -15)
			draw_line(foot + Vector2(3,0), stem, Color(tint, alpha), 3)
			if i == 0: draw_line(stem, stem + (Vector2(12,-2) if note.high else Vector2(6,4)), Color(tint, alpha), 4)
		for i in range(2):
			var r := radius + 6 + 9*i + t*8
			var angle := 0.0 if i == 0 else PI
			draw_arc(pos, r, angle-0.42, angle+0.42, 10, Color(tint, alpha*0.85), 2.5, true)

func _draw_answer(camera: Camera3D, local: Transform2D) -> void:
	if _answer == null: return
	var animal: CharacterBody3D = _answer.get_ref()
	if not is_instance_valid(animal) or animal.is_queued_for_deletion() or not animal.is_visible_in_tree(): return
	# Let the original reply note rise away before pinning the listening icon.
	for note in _notes:
		if note.actor.get_ref() == animal: return
	var point := animal.global_position + animal.up_direction * 1.65
	var pos := local * camera.unproject_position(point)
	var tint := Color("83ffdf")
	if _offscreen(camera,point,pos,tint): return
	pos.y -= 24.0
	draw_circle(pos,17,Color(INK,0.94))
	draw_arc(pos,16,0,TAU,32,tint,2.0,true)
	draw_texture_rect(Plates.icon("listen"),Rect2(pos-Vector2(11,11),Vector2(22,22)),false)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-6,16),pos + Vector2(6,16),pos + Vector2(0,23)]),tint)

func _find_icon(pos: Vector2, icon: String, opacity: float) -> void:
	var ring := Color("ffce79") if icon == "trail" else Color("ff8c76")
	draw_circle(pos, 24.0, Color(INK, 0.93 * opacity))
	draw_arc(pos, 23.0, 0, TAU, 28, Color(ring, opacity), 2.5, true)
	draw_texture_rect(Plates.icon(icon), Rect2(pos-Vector2(17,17),Vector2(34,34)), false, Color(1,1,1,opacity))

# The sign follows the animal, never a hidden or unscanned destination.
func _draw_find(camera: Camera3D, local: Transform2D) -> void:
	var animal: CharacterBody3D = _outing.companion
	if not animal.is_visible_in_tree(): return
	var point := animal.global_position + animal.up_direction * 1.65
	var pos := local * camera.unproject_position(point)
	if _outing.returning:
		# Show the reply in place of the fruit or nest until guidance resumes.
		_draw_answer(camera, local)
		return
	var nest: bool = _outing.signal_group == _outing.NESTS
	if _offscreen(camera, point, pos, Color("ffce79") if nest else Color("ff8c76")): return
	pos.y -= 32.0
	if _outing.waiting: pos.y += sin(_outing.guide_left * 5.0) * 5.0
	_find_icon(pos, "trail" if nest else "nectar", 1.0)

func _offscreen(camera: Camera3D, point: Vector3, pos: Vector2, tint: Color) -> bool:
	if camera.is_position_behind(point) or not Rect2(Vector2.ZERO, size).grow(-60).has_point(pos):
		var direction := camera.to_local(point)
		var side := 1.0 if direction.x >= 0.0 else -1.0
		pos = size * Vector2(0.5 + 0.36 * side, 0.46)
		draw_circle(pos, 18.0, Color(INK, 0.92))
		draw_polyline(PackedVector2Array([pos + Vector2(-4 * side, -8), pos + Vector2(5 * side, 0), pos + Vector2(-4 * side, 8)]), tint, 3.0, true)
		return true
	return false

func _draw_tag(camera: Camera3D, local: Transform2D) -> void:
	var animal: CharacterBody3D = _outing.companion
	var point := animal.global_position + animal.up_direction * 2.05
	var pos := local * camera.unproject_position(point)
	var tint := Color("ffce79") if _outing.tag_phase in ["lead", "follow"] else Color("83ffdf")
	if _offscreen(camera, point, pos, tint): return
	pos.y -= 24.0 + 3.0 * sin(_outing.tag_left * 4.0)
	draw_circle(pos, 22.0, Color(INK, 0.94))
	draw_arc(pos, 20.0, 0, TAU, 32, Color(tint, 0.30), 2.5, true)
	draw_arc(pos, 20.0, -PI * 0.5, -PI * 0.5 + TAU * _outing.tag_progress(), 32, tint, 3.0, true)
	draw_texture_rect(Plates.icon("chase"), Rect2(pos - Vector2(14,14), Vector2(28,28)), false)
