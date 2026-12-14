extends Control
## Sensory bearings in inspection mode. No map discovery, through-wall scan
## or extra world generation. Only loaded forage and scannable nests qualify.
const Plates = preload("res://ui/design/voxel_plates.gd")
const Text = preload("res://core/localization/ui_text.gd")
const RANGE := {"berry_bush": 32.0, "wildlife_nest": 64.0}
const COLORS := {"berry_bush": Color("ff8c76"), "wildlife_nest": Color("ffd66c")}
const INK := Color("102035")
var player: Node3D
var targets: Dictionary = {}
var _clock := 0.0
var _refresh := 0.0

func mount(hud: CanvasLayer, actor: Node3D) -> void:
	player = actor
	name = "ScentGuide"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hud.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func advance(enabled: bool, delta: float) -> void:
	if not enabled:
		if visible: hide()
		_refresh = 0.0
		targets.clear()
		return
	_clock = fmod(_clock + delta, 48.0)
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.40
		targets.clear()
		var progression := get_node("/root/ProgressionService")
		if progression.creature_talent("creature.exploration.scent"):
			_pick("berry_bush", progression)
		if progression.creature_talent("creature.exploration.trail"):
			_pick("wildlife_nest", progression)
	visible = not targets.is_empty()
	if visible: queue_redraw()

func _pick(group: String, progression: Node) -> void:
	var nearest: float = RANGE[group] * RANGE[group]
	var state := get_node("/root/GameState")
	var body_id := str(state.get_current_body_record().get("id", ""))
	for candidate: Node in get_tree().get_nodes_in_group(group):
		if not candidate is Node3D or candidate.is_queued_for_deletion() or not candidate.is_visible_in_tree(): continue
		var distance := player.global_position.distance_squared_to(candidate.global_position)
		if distance > nearest or candidate.get_world_3d() != player.get_world_3d(): continue
		if group == "wildlife_nest":
			var id := str(candidate.colony.get("id", ""))
			if id.is_empty() or progression.has_nest_scan(id, body_id, state.get_world_seed()): continue
		elif not candidate.has_method("has_food_available") or not candidate.has_food_available():
			continue
		nearest = distance
		targets[group] = candidate

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not is_instance_valid(player): return
	var up: Vector3 = player.up_direction
	var right := camera.global_basis.x.slide(up).normalized()
	var forward := up.cross(right)
	var last := Vector2.INF
	var center := size * 0.5
	var radius := clampf(size.y * 0.196, 94.0, 174.0)
	for group: String in targets:
		if not is_instance_valid(targets[group]): continue
		var target: Node3D = targets[group]
		if not target.is_inside_tree() or not target.is_in_group(group): continue
		var relative := target.global_position - player.global_position
		var distance := relative.length()
		if distance > RANGE[group]: continue
		var direction := Vector2(relative.dot(right), -relative.dot(forward)).normalized()
		if direction.is_zero_approx(): direction = Vector2.UP
		# Separate bearings with the same azimuth, keeping the arrow true.
		var anchor := center + direction * radius
		if absf(anchor.y - last.y) < 44.0 and absf(anchor.x - last.x) < 110.0:
			anchor += direction * 52.0 if absf(direction.y) > 0.82 else Vector2(0,-54)
		last = anchor
		var tint: Color = COLORS[group]
		var normal := direction.orthogonal()
		var pulse := _clock * TAU
		var length := minf(69.0, radius - 36.0)
		for j in 9:
			var u := fposmod(_clock*0.68 + float(j)/9.0, 1.0)
			var p := anchor + direction * (20.0 + u*length) + normal * (5.0 + u*7.0) * sin(pulse + u*7.0)
			var r := 1.4 + 1.7 * sin(u*PI)
			draw_circle(p, r + 1.8, Color(INK, 0.43))
			draw_circle(p, r, Color(tint, 1.0-u*0.65))
		var tip := anchor + direction * (28.0+2.0*sin(pulse))
		var points := PackedVector2Array([tip - direction*8 + normal*8, tip, tip - direction*8 - normal*8])
		draw_polyline(points, INK, 6, true)
		draw_polyline(points, tint, 3, true)
		draw_circle(anchor, 18, INK)
		draw_arc(anchor, 17, 0, TAU, 32, tint, 2, true)
		var icon := "nectar" if group == "berry_bush" else "trail"
		draw_texture_rect(Plates.icon(icon), Rect2(anchor.round()-Vector2(12,12), Vector2(24,24)), false)
		var title := Text.text("INSTINCT_BERRIES" if group == "berry_bush" else "INSTINCT_NEST")
		var caption := title + "  ·  %d m" % ceili(distance)
		var start := (anchor + Vector2(-85, -25 if direction.y > 0.0 else 34)).round()
		draw_string_outline(get_theme_default_font(), start, caption, HORIZONTAL_ALIGNMENT_CENTER, 170, 14, 5, INK)
		draw_string(get_theme_default_font(), start, caption, HORIZONTAL_ALIGNMENT_CENTER, 170, 14, Color("fff7dc"))
