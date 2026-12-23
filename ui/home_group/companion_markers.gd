extends Control
## Only the living nest group uses these plates. A label stays the same size
## on screen as the player walks past. Hover for personality and health.
const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Icons = preload("res://ui/design/game_symbols.gd")
const Fields = preload("res://ui/design/field_icons.gd")
const Design = preload("res://ui/design/design_system.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Presentation = preload("res://ui/home_group/home_group_presentation.gd")
var player: CharacterBody3D
var _card := Trim.frame("ink", 4)
var _signal := Trim.frame("jade", 4)
var _occluded := {}
var _used: Array[Rect2] = []
var _scale := 1.0
var _sample := 0.0
var _actors: Array[Node] = []

func _ready() -> void:
	name = "CompanionMarkers"
	add_to_group(&"companion_markers")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

func _can_draw(camera: Camera3D) -> bool:
	return is_instance_valid(player) and player.is_physics_processing() and not player.is_dead and is_instance_valid(camera) and player.is_ancestor_of(camera) and Layout.gameplay_entries_visible(self, player)

func _physics_process(delta: float) -> void:
	_sample -= delta
	if _sample > 0.0: return
	_sample = 0.125
	var camera := get_viewport().get_camera_3d()
	_actors.clear()
	_occluded.clear()
	if not _can_draw(camera): return
	for actor in get_tree().get_nodes_in_group(&"home_companion"):
		if not actor is CharacterBody3D or not actor.is_visible_in_tree() or actor.controller.player != player: continue
		if player.global_position.distance_squared_to(actor.global_position) > 22.0 * 22.0: continue
		_actors.append(actor)
		var target: Vector3 = actor.global_position + actor.up_direction * 0.88
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target, 1)
		ray.exclude = [actor.get_rid(), player.get_rid()]
		_occluded[actor.get_instance_id()] = not camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _process(_delta: float) -> void:
	visible = not _actors.is_empty() and _can_draw(get_viewport().get_camera_3d())
	if not visible: return
	_scale = Layout.canvas_scale(self)
	var bounds := Layout.screen_size(self)
	if size != bounds or not is_equal_approx(scale.x, _scale):
		Layout.place(self, Rect2(Vector2.ZERO, bounds))
	queue_redraw()

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not _can_draw(camera): return
	Layout.marker_obstacles(self, _used)
	var font := get_theme_default_font()
	var pixels := roundi(13 * Layout.text_scale(self))
	var pointer := get_local_mouse_position()
	for actor in _actors:
		if not is_instance_valid(actor) or not actor.is_visible_in_tree() or _occluded.get(actor.get_instance_id(), true): continue
		var top: Vector3 = actor.global_position + actor.up_direction * (actor.name_height + 0.14)
		if camera.is_position_behind(top): continue
		var center := camera.unproject_position(top) / _scale
		var foot := camera.unproject_position(actor.global_position) / _scale
		var member: Dictionary = actor.controller.member_record(actor.member_id)
		if member.is_empty(): continue
		var hover := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and get_viewport().gui_get_hovered_control() == null and pointer.distance_to(Geometry2D.get_closest_point_to_segment(pointer, center, foot)) < 45
		var percent := clampi(roundi(100.0 * actor.current_health / maxf(actor.maximum_health, 1.0)), 0, 100)
		var name_text: String = member.name
		var guard: bool = actor.personality == "guardian"
		var answering: bool = not actor.response.is_empty()
		var detail := Text.text("HOME_GUARD" if guard else "HOME_SCOUT") + " · %d %%" % percent if hover else ""
		if answering: detail = Text.text("HOME_REUNION" if actor.response == "reunion" else "HOME_RESPONSE")
		var loaded: bool = member.get("water_load", false)
		if loaded and actor.status_code in ["near_player", "following", "returning", "waiting", "at_home"]:
			detail = Text.text("LEAF_CARRY")
			answering = true
		if actor.status_code in ["fill", "nest_drink", "meal", "decline", "scouting", "seeking_water", "drink"]:
			detail = Text.text(actor.ACTIVITY_KEYS[actor.status_code])
			answering = true
		var width := minf(246.0, maxf(font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + pixels + 28, font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + 22))
		var height := (pixels + 14.0) + (0.0 if detail.is_empty() else pixels + 5.0)
		var rect := _placement(center, Vector2(ceilf(width), height))
		if not rect.has_area(): continue
		_used.append(rect)
		var tone := Design.DANGER if percent < 45 else Presentation.role_tone(actor.personality)
		draw_style_box(_signal if answering else _card, rect)
		var base := Vector2(rect.get_center().x, rect.end.y)
		draw_colored_polygon(PackedVector2Array([base + Vector2(-4, 0), base + Vector2(4, 0), base + Vector2(0, 5)]), tone)
		var water_activity: bool = loaded or actor.status_code in ["seeking_water", "drink", "fill", "nest_drink"]
		var icon: Texture2D = Fields.icon("water", pixels + 2) if water_activity else Icons.texture(Presentation.role_icon(actor.personality), tone, 40)
		draw_texture_rect(icon, Rect2(rect.position + Vector2(8, 6), Vector2.ONE * (pixels + 2)), false)
		var baseline := rect.position + Vector2(pixels + 15, roundf((pixels + 14 + font.get_ascent(pixels) - font.get_descent(pixels)) * 0.5))
		draw_string(font, baseline, name_text, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - pixels - 22, pixels, Design.TEXT)
		if not detail.is_empty():
			draw_string(font, Vector2(rect.position.x, baseline.y + pixels + 4), detail, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, pixels, tone)
		if percent < 100:
			var start := Vector2(rect.position.x + 7, rect.end.y - 2)
			draw_line(start, start + Vector2((rect.size.x - 14) * percent / 100.0, 0), tone, 2.0)

func _placement(anchor: Vector2, dimensions: Vector2) -> Rect2:
	var frame := Rect2(Vector2(5, 5), size - Vector2(10, 10))
	var plate := Rect2((anchor - Vector2(dimensions.x * 0.5, dimensions.y)).round(), dimensions)
	# Keep the marker aligned with its companion. Move it up only far
	# enough to clear overlapping controls. Never detach it across the HUD.
	for attempt in 3:
		if not frame.encloses(plate) or anchor.y - plate.end.y > 48.0: break
		var bottom := plate.end.y
		for other in _used:
			if other.grow(3).intersects(plate):
				bottom = minf(bottom, floorf(other.position.y) - 8.0)
		if bottom == plate.end.y: return plate
		plate.position.y = bottom - dimensions.y
	return Rect2()
