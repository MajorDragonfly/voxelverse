extends PanelContainer
## Both the preflight and pause map read the same campaign catalog.
signal selected_planet(index: int)
const Catalog = preload("res://world/generation/planet_catalog_v7.gd")
const Style = preload("res://ui/frontend/menu_style.gd")
const Trim = preload("res://ui/design/voxel_trim.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Types = preload("res://world/generation/planet_profile_v8.gd")
var system: Dictionary
var selected := 0
var _home := 0
var _heading: Label
var _details: Label
var _map: Control
var _buttons: HBoxContainer
var _worlds: Array[Texture2D] = []
var _star: Texture2D
var _clock := 0.0
var _points := PackedVector2Array()

func _ready() -> void:
	name = "SystemChart"
	theme = Style.theme()
	add_theme_stylebox_override("panel", Trim.frame("map", 16))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	_heading = Style.label(col, "", 19, Style.ACCENT)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_map = Control.new()
	_map.custom_minimum_size = Vector2(0, 164)
	_map.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(_map)
	_map.draw.connect(_draw_map)
	_map.gui_input.connect(_pick)
	_map.texture_filter = TEXTURE_FILTER_NEAREST
	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_buttons)
	_details = Style.paragraph(col, "", 16)
	_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_details.custom_minimum_size.y = 56
	_details.add_theme_color_override("font_color", Style.TEXT)
	_star = _disc(1, Color("ffdb68"), Color("ff9742"), true)

func show_system(value: int, home: int = 0) -> void:
	if value == system.get("system_seed", 0) and _home == home: return
	system = Catalog.create_system(value)
	_home = clampi(home, 0, system.planets.size() - 1)
	_worlds.clear()
	_points.clear()
	for child in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()
	for planet: Dictionary in system.planets:
		var i: int = planet.index
		var palette: Dictionary = planet.profile.palette
		var globe := _disc(planet.effective_seed, palette.grass, palette.water, false)
		_worlds.append(globe)
		var b := Style.button(_buttons, str(i+1), _select.bind(i), "ChartPlanet%d" % i)
		b.custom_minimum_size = Vector2(38, 38)
		b.add_theme_font_size_override("font_size", 15)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.toggle_mode = true
		b.tooltip_text = planet.name
		b.accessibility_name = planet.name
		b.focus_entered.connect(_select.bind(i))
	_select(_home)

func _select(i: int) -> void:
	selected = i
	selected_planet.emit(i)
	for b: Button in _buttons.get_children():
		b.set_pressed_no_signal(b.get_index() == i)
		Trim.button(b, "sun" if b.get_index() == i else "pine", 7, 5)
	var p: Dictionary = system.planets[i]
	var climate: Dictionary = p.profile.climate
	var temp := "AW_HOT" if climate.temperature_bias > 0.27 else ("AW_COLD" if climate.temperature_bias < -0.27 else "AW_MILD")
	var rain := "AW_WET" if climate.moisture_bias > 0.25 else ("AW_DRY" if climate.moisture_bias < -0.25 else "AW_BALANCED")
	_heading.text = "%s   ·   %d K   ·   %d %s" % [system.system_name, roundi(system.star_temperature), system.planets.size(), tr("AW_PLANETS")]
	_details.text = "%s%s\n%s  ·  %s  ·  %s" % [p.name, tr("AW_HOME") if selected == _home else "", tr("AW_TYPE_%d" % Types.ARCHETYPES.find(p.planet_class)), tr(temp), tr(rain)]
	_map.queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or system.is_empty(): return
	_clock += delta
	_map.queue_redraw()

func _pick(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT: return
	var best := 26.0
	for i in _points.size():
		var d: float = event.position.distance_to(_points[i])
		if d < best:
			best = d
			_select(i)

func _draw_map() -> void:
	if system.is_empty(): return
	var center := _map.size * 0.5
	var extent := center - Vector2(23, 18)
	var rng := RandomNumberGenerator.new()
	rng.seed = system.system_seed
	for i in 94:
		_map.draw_rect(Rect2(Vector2(rng.randf(), rng.randf()) * _map.size, Vector2.ONE * (2 if i%7 == 0 else 1)), Color(Style.TEXT, 0.54))
	_points.clear()
	for p: Dictionary in system.planets:
		var orbit := extent * lerpf(0.30, 0.98, float(p.index) / (system.planets.size() - 1))
		var path := PackedVector2Array()
		for j in 73: path.append(center + Vector2.from_angle(j * TAU / 72.0) * orbit)
		_map.draw_polyline(path, Color(Style.ACCENT, 0.62 if selected == p.index else 0.24), 1.0, true)
		var a: float = p.index * 2.4 + _clock * p.orbit_speed * 0.28 + 0.32
		_points.append((center + Vector2.from_angle(a) * orbit).round())
	for r in [38, 30, 24]: _map.draw_circle(center, r, Color(Style.ACCENT, 0.10))
	_map.draw_texture_rect(_star, Rect2(center - Vector2.ONE * 20, Vector2.ONE * 40), false)
	for i in _points.size():
		var at := _points[i]
		var r := 15.0 if i == selected else 10.0
		_map.draw_texture_rect(_worlds[i], Rect2(at - Vector2.ONE*r, Vector2.ONE * r*2.0), false)
		if i == selected or i == _home: _map.draw_arc(at, r+3, 0, TAU, 28, Style.ACCENT if i == selected else Style.TEXT, 2.0, true)

static func _disc(value: int, soil: Color, sea: Color, star: bool) -> Texture2D:
	var im := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = value
	noise.frequency = 0.14
	for x in 32:
		for y in 32:
			var point := (Vector2(x,y) - Vector2.ONE*15.5)/15.7
			if point.length_squared() > 1.0: continue
			var n := noise.get_noise_2d(x,y)
			var color := soil if n > -0.12 else sea
			if n > 0.32: color = soil.lightened(0.34)
			if not star:
				if absf(point.y) > 0.84 + n * 0.15: color = Style.TEXT
				var shade := Vector3(point.x,point.y,sqrt(1.0-point.length_squared())).dot(Vector3(-0.5,-0.5,0.70))
				color = color.lerp(Style.INK, clampf(snappedf(0.50-shade*0.68,0.16),0,0.88))
			im.set_pixel(x,y,color)
	return ImageTexture.create_from_image(im)
