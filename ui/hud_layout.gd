extends RefCounted
## Shared physical-pixel measurements for the gameplay HUD and minimap.
## Menu canvases keep their own scaling and ownership.
const Trim = preload("res://ui/design/voxel_trim.gd")
const MARGIN := 16.0
const GAP := 10.0

static func physical_rect(control: Control) -> Rect2:
	var rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
	var factor: float = canvas_scale(control)
	return Rect2(rect.position / factor, rect.size / factor)

# Nameplates, receipt bubbles and clickable world labels are drawn by
# different CanvasLayers. Reserve their neighbours in physical pixels.
static func marker_obstacles(context: Node, result: Array[Rect2]) -> void:
	result.clear()
	var tree := context.get_tree()
	for control: Control in tree.get_nodes_in_group(&"hud_world_mask"):
		if control.is_visible_in_tree() and control.size.x > 0 and control.size.y > 0:
			result.append(physical_rect(control))
	for provider: Node in tree.get_nodes_in_group(&"hud_top_dock"):
		result.append_array(provider.hud_top_rects())
	for provider: Node in tree.get_nodes_in_group(&"hud_bottom_dock"):
		result.append_array(provider.hud_bottom_rects())
	for provider: Node in tree.get_nodes_in_group(&"weather_forecast_hud"):
		var panel: Rect2 = provider.hud_reserved_rect()
		if panel.has_area(): result.append(panel)

static func top_dock_y(context: Node, placement: Rect2) -> float:
	# Owners publish actual painted controls, rather than guessing child names
	# or reserving a constant height that ignores locale and text scale.
	var top: float = placement.position.y
	for provider: Node in context.get_tree().get_nodes_in_group(&"hud_top_dock"):
		for rect: Rect2 in provider.hud_top_rects():
			if rect.position.x < placement.end.x and rect.end.x > placement.position.x:
				top = maxf(top, rect.end.y + GAP)
	return top

static func bottom_dock_y(context: Node, placement: Rect2, bottom: float) -> float:
	# Bottom panels publish their painted bounds independently of the top bar.
	# A narrow forecast may share their horizontal lane but must finish above it.
	for provider: Node in context.get_tree().get_nodes_in_group(&"hud_bottom_dock"):
		for rect: Rect2 in provider.hud_bottom_rects():
			if rect.position.x < placement.end.x and rect.end.x > placement.position.x:
				bottom = minf(bottom, rect.position.y - GAP)
	return bottom

static func gameplay_entries_visible(context: Node, player: Node) -> bool:
	# Poll from always-processing UI nodes: gameplay controllers stop during a modal pause.
	return not context.get_tree().paused and is_instance_valid(player) and not bool(player.get("inspection_mode_enabled"))

static func canvas_scale(control: Node) -> float:
	return control.get_viewport().get_visible_rect().size.x / maxf(control.get_window().size.x, 1.0)

static func screen_size(control: Node) -> Vector2:
	return control.get_viewport().get_visible_rect().size / canvas_scale(control)

static func dock_width(control: Node) -> float:
	# At 150% the translated map action and the scale need the normal
	# column width even on a small screen. Vitals keep the shared edge.
	var width := 224.0 if screen_size(control).x >= 1000.0 or text_scale(control) > 1.25 else 202.0
	var player := control.get_tree().get_first_node_in_group(&"player")
	var presentation := player.get_node_or_null("HUDPresentation") if player != null else null
	if presentation != null and presentation.has_method("vitals_reserved_width"):
		width = maxf(width, presentation.vitals_reserved_width())
	return width

static func text_scale(control: Node) -> float:
	return clampf(float(control.get_node("/root/DisplaySettings").ui_scale), 1.0, 1.5)

static func scale_fonts(node: Node, factor: float) -> void:
	# Physical-pixel layout removes the Window canvas stretch. Apply the user's
	# text preference explicitly, without rebuilding controls or gameplay state.
	if node is Label or node is BaseButton:
		if not node.has_meta("hud_base_font_size"):
			node.set_meta("hud_base_font_size", node.get_theme_font_size("font_size"))
		var size := roundi(float(node.get_meta("hud_base_font_size")) * factor)
		if node.get_theme_font_size("font_size") != size:
			node.add_theme_font_size_override("font_size", size)
	for child: Node in node.get_children():
		scale_fonts(child, factor)

static func place(control: Control, rect: Rect2) -> void:
	var factor := canvas_scale(control)
	control.set_anchors_preset(Control.PRESET_TOP_LEFT)
	control.scale = Vector2.ONE * factor
	control.position = rect.position * factor
	control.size = rect.size

# Only gameplay surfaces share this palette. Input, translated captions and
# the menu theme remain owned by their respective controls.
const MINT := Color("93eacc")
const EDGE := Color("bb864dcf")
const RESOURCE_COLORS := {
	"wood": Color("ffc586"), "stone": Color("cee0ef"),
	"food": Color("b4e980"), "water": Color("70d3ff"),
}

static func surface(padding: int = 9) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("192735f2")
	style.border_color = EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.set_content_margin_all(padding)
	style.shadow_color = Color("04142466")
	style.shadow_offset = Vector2(0, 2)
	style.shadow_size = 2
	return style

static func pill(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	return style

static func action(button: Button, height: int = 32, font_size: int = 14) -> void:
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_constant_override("h_separation", 5)
	Trim.button(button, "pine", 6, 4)
	# Toggle controls (the selected residents in particular) also need a
	# persistent selected state while the pointer is elsewhere.
	button.add_theme_stylebox_override("pressed", Trim.frame("jade", 6, "normal", 4))
	button.add_theme_stylebox_override("hover_pressed", Trim.frame("jade", 6, "hover", 4))

static func dock(panel: PanelContainer, padding: int, critical := false) -> void:
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override("panel", Trim.frame("alarm" if critical else "map", padding))

static func divisions(bar: ProgressBar, count: int) -> void:
	# Draw only when the bar itself changes. The value remains continuous.
	bar.draw.connect(func() -> void:
		for i in range(1, count):
			var x := floorf(bar.size.x * i / count)
			bar.draw_rect(Rect2(x, 0, 1, bar.size.y), Color("171625b0")))

static func pennant(tint: Color, padding: int = 10) -> StyleBoxFlat:
	var style := surface(padding)
	style.border_color = tint
	style.set_border_width_all(0)
	style.border_width_left = 3
	style.corner_radius_bottom_left = 2
	style.corner_radius_top_left = 2
	style.content_margin_left += 4
	return style
