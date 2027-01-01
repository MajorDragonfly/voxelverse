extends Control
## A small, non-interactive compass relative to the actual camera. The home
## controller resolves the current body's anchor again after terrain rebases.
const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Icons = preload("res://ui/design/game_symbols.gd")
const CREAM := Color("f6fff4")
var player: CharacterBody3D
var bearing := Vector2.ZERO
var distance_m := -1
var _pointing := false
var _home: Node
var _hint := 9.0
var _width := 0.0
var _font_size := 13
var _left := ""
var _right := ""
var _back := Layout.surface(0)
var _key := Layout.pill(Color("335659"))
var _timeout := 0.0
var _last_mode := -1
var _aspect := Vector2.ZERO

func _ready() -> void:
	name = "HomeBearing"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()

static func heading(delta: Vector3, up: Vector3, view: Basis) -> Vector2:
	var forward := -view.z.slide(up).normalized()
	var right := forward.cross(up)
	return Vector2(delta.dot(right), -delta.dot(forward)).normalized()

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(player) or not player.is_physics_processing() or player.is_dead or camera == null or not player.is_ancestor_of(camera) or not Layout.gameplay_entries_visible(self, player):
		hide()
		return
	var mode := int(Input.mouse_mode)
	if _last_mode != mode:
		_last_mode = mode
		_hint = 9.0
		_timeout = 0.0
	_hint = maxf(0.0, _hint - delta)
	_timeout -= delta
	var size_now := Layout.screen_size(self)
	if _timeout > 0.0 and _aspect == size_now: return
	_aspect = size_now
	_timeout = 0.04
	if not is_instance_valid(_home): _home = get_tree().get_first_node_in_group(&"home_group_controller")
	var away := false
	distance_m = -1
	if is_instance_valid(_home) and _home.can_use_panel() and not _home.group_state().is_empty():
		var toward: Vector3 = _home.home_position() - player.global_position
		distance_m = roundi(toward.length())
		away = distance_m >= (7 if _pointing else 10)
		bearing = heading(toward, player.up_direction, camera.global_basis)
		away = away and not bearing.is_zero_approx()
	_pointing = away
	var free := mode == Input.MOUSE_MODE_VISIBLE
	_left = Text.format_text("FLOW_HOME_DISTANCE", {"distance": ("%d m" % distance_m) if distance_m < 1000 else ("%.1f km" % (distance_m / 1000.0))}) if away else ""
	_right = Text.text("FLOW_LOOK_AROUND" if free else "FLOW_RELEASE_CURSOR") if free or _hint > 0.0 else ""
	if _right.is_empty() and _left.is_empty():
		hide()
		return
	_font_size = roundi(13 * Layout.text_scale(self))
	_width = _measure(_left) + 60.0 if away else 0.0
	var total := _width + (_measure(_right) + 64.0 if not _right.is_empty() else 0.0)
	# The home status grows when the player can pick food, carries berries
	# or follows a water route. Keep its actual translated width clear.
	var edge := Layout.dock_width(self) + 28.0
	var left := edge
	if is_instance_valid(_home) and is_instance_valid(_home.panel):
		left = maxf(left, _home.panel.status_rect().end.x + Layout.GAP)
	var usable := size_now.x - edge - left
	if total > usable and away:
		_right = ""
		total = _width
	if total > usable or size_now.y < 440:
		hide()
		return
	var height := maxf(34.0, _font_size + 15.0)
	var x := maxf(left, roundf((size_now.x - total) * 0.5))
	Layout.place(self, Rect2(Vector2(x, size_now.y - height - 18.0), Vector2(total, height)))
	show()
	queue_redraw()

func _measure(caption: String) -> float:
	return ceilf(get_theme_default_font().get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x)

func _draw() -> void:
	var font := get_theme_default_font()
	var mid := size.y * 0.5
	var base := roundf(mid + (font.get_ascent(_font_size) - font.get_descent(_font_size)) * 0.5)
	draw_style_box(_back, Rect2(Vector2.ZERO, size))
	if _pointing:
		var center := Vector2(18, mid)
		var side := bearing.orthogonal()
		draw_colored_polygon(PackedVector2Array([center + bearing * 8, center - bearing * 6 + side * 6, center - bearing * 3, center - bearing * 6 - side * 6]), Layout.MINT)
		draw_texture_rect(Icons.texture("nest", Layout.MINT, 40), Rect2(29, mid - 10, 20, 20), false)
		draw_string(font, Vector2(52, base), _left, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, CREAM)
	if not _right.is_empty():
		if _pointing: draw_line(Vector2(_width, 8), Vector2(_width, size.y - 8), Layout.EDGE)
		draw_style_box(_key, Rect2(_width + 9, 6, 34, size.y - 12))
		draw_string(font, Vector2(_width + 14, mid + 4), "Tab", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Layout.MINT)
		draw_string(font, Vector2(_width + 51, base), _right, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, CREAM)
