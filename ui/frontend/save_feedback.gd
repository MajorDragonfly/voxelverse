extends CanvasLayer

const Text = preload("res://core/localization/ui_text.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
var _saves: Node
var _flow: Node
var _label: Label
var _timer: float = 0.0
const Layout = preload("res://ui/hud_layout.gd")
var _ready_frame := -1
var _panel: PanelContainer

func _ready() -> void:
	name = "SaveFeedback"
	layer = 75
	process_mode = Node.PROCESS_MODE_ALWAYS
	_saves = get_node("/root/SaveGameService")
	_flow = get_node("/root/SessionFlow")
	_panel = PanelContainer.new()
	_panel.add_to_group(&"hud_world_mask")
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var surface := Layout.surface(6)
	surface.set_content_margin(SIDE_LEFT, 12.0)
	surface.set_content_margin(SIDE_RIGHT, 12.0)
	_panel.add_theme_stylebox_override("panel", surface)
	add_child(_panel)
	_label = Label.new()
	_label.name = "SaveStatus"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Style.TEXT)
	_label.add_theme_color_override("font_shadow_color", Style.INK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	_flow.world_started.connect(func() -> void: _ready_frame = Engine.get_process_frames())
	get_viewport().size_changed.connect(_place_status)
	_saves.save_started.connect(_started)
	_saves.game_saved.connect(_saved)
	_saves.save_failed.connect(_failed)
	_saves.game_loaded.connect(func(_path: String): _timer = 0.0)
	hide()

func _process(delta: float) -> void:
	if _timer <= 0.0:
		hide()
		return
	_timer = maxf(0.0, _timer - delta)
	if _timer < 0.28: _panel.modulate.a = smoothstep(0.0, 0.28, _timer)
	visible = _timer > 0.0 and _flow.can_pause() and not _flow.loading and (not get_tree().paused or _flow.pause_open)

func _place_status() -> void:
	if not is_inside_tree() or not is_instance_valid(_label): return
	var scale_value: float = Layout.canvas_scale(self)
	transform = Transform2D(0.0, Vector2.ONE * scale_value, 0.0, Vector2.ZERO)
	var size := _panel.get_combined_minimum_size()
	var screen := Layout.screen_size(self)
	var rect := Rect2(Vector2(roundf((screen.x - size.x) * 0.5), 18), size)
	if not _flow.pause_open: rect.position.y = Layout.top_dock_y(self, rect)
	_panel.position = rect.position
	_panel.size = rect.size

# Only read back the last fully rendered world when entering the pause menu.
# Taking a screenshot on a timer or on save_started stalls the graphics queue.
func capture_before_pause() -> void:
	if DisplayServer.get_name() == "headless" or _ready_frame < 0 or Engine.get_process_frames() <= _ready_frame: return
	if not _saves.session_active or not _flow.can_pause() or _flow.loading or get_node("/root/DisplaySettings").is_menu_open(): return
	var picture: Image = get_viewport().get_texture().get_image()
	if picture == null or picture.is_empty():
		return
	# Keep aspect ratio; the browser may crop its display without stretching.
	var scale: float = minf(384.0 / picture.get_width(), 216.0 / picture.get_height())
	picture.resize(maxi(1, roundi(picture.get_width() * scale)), maxi(1, roundi(picture.get_height() * scale)), Image.INTERPOLATE_BILINEAR)
	_saves.cache_slot_preview(picture.save_png_to_buffer(), int(get_node("/root/GameState").world_seed))

func _started(_path: String) -> void:
	_show_status(Text.text("FLOW_SAVING"), Style.MUTED, 30.0)

func _saved(_path: String) -> void:
	_show_status("✓ " + Text.text("FLOW_SAVED"), Style.ACCENT, 3.0 if _flow.pause_open else 1.65)

func _failed(_message: String) -> void:
	_show_status(Text.text("FLOW_SAVE_FAILED"), Color("f2b09b"), 8.0)

func _show_status(message: String, color: Color, seconds: float) -> void:
	if not is_inside_tree() or not is_instance_valid(_flow) or not _flow.can_pause() or _flow.loading:
		_timer = 0.0
		hide()
		return
	_panel.modulate.a = 1.0
	_label.text = message
	_label.add_theme_color_override("font_color", color)
	_timer = seconds
	_place_status()
	call_deferred("_place_status")
	visible = _flow.can_pause() and not _flow.loading and (not get_tree().paused or _flow.pause_open)
