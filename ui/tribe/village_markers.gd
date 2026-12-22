extends Control
## One screen-space pass. Uses the simulation's route and actual warehouse
## receipts. Never calculates paths, moves residents or accepts clicks.
const Barter = preload("res://world/tribe/neighbors/neighbor_barter.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Presentation = preload("res://ui/tribe/tribe_presentation.gd")
const Nest = preload("res://ui/home_group/home_group_presentation.gd")
const DURATION := 2.4
const RECEIPT_DURATION := 1.65
const INK := Color("192735ee")
const PAPER := Color("f6fff4")
var controller: Node
var route_ids: Array[String] = []
var feedback_time: float = 0.0
var receipts: Dictionary = {}
var _hotspots := {}
var _used: Array[Rect2] = []
var _card := Layout.pill(INK)
var _highlight := Layout.pill(Color.TRANSPARENT)
var _camera: Camera3D
var _scale: float
var _font_size: int

func _ready() -> void:
	name = "VillageMarkers"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 125
	_highlight.set_corner_radius_all(2)
	_highlight.set_border_width_all(2)
	_highlight.border_color = Layout.MINT
	_card.set_corner_radius_all(2)
	_card.set_border_width_all(1)
	_card.border_color = Color("bc8857bc")
	controller.order_resolved.connect(_on_order)
	controller.community_event.connect(_on_community)

func show_route(id: String) -> void:
	route_ids.assign([id])
	feedback_time = DURATION

func _on_order(order: StringName, _command: String, accepted: bool) -> void:
	if not accepted: return
	route_ids.assign(controller.flint_carriers if order == &"flint" else controller.selected)
	feedback_time = DURATION

func _on_community(kind: StringName, details: Dictionary) -> void:
	if kind != &"delivery" or controller.village().id != details.tribe_id: return
	var id: String = details.resource
	var amount: int = int(details.amount)
	if receipts.has(id): amount += int(receipts[id].amount)
	receipts[id] = {"amount": amount, "time": RECEIPT_DURATION}

func _process(delta: float) -> void:
	var panel: Node = get_parent()
	if not controller._active or not is_instance_valid(controller.camera) or _camera != controller.camera:
		feedback_time = 0.0
		route_ids.clear()
		_hotspots.clear()
		receipts.clear()
		_camera = controller.camera if controller._active else null
	visible = is_instance_valid(_camera) and _camera.is_current() and panel._hud.visible
	if not visible: return
	_scale = panel._scale_factor
	_font_size = roundi(13 * clampf(panel._font_scale, 1.0, 1.5))
	if not get_tree().paused:
		feedback_time = maxf(0.0, feedback_time - delta)
		if not receipts.is_empty():
			for id: String in receipts.keys():
				receipts[id].time -= delta
				if receipts[id].time <= 0.0: receipts.erase(id)
	queue_redraw()

func _at(point: Vector3) -> Vector2:
	return _camera.unproject_position(point) / _scale

# Retain only labels that survived clipping and overlap resolution. Input stays
# in the panel's unhandled path so a real GUI control always has precedence.
func order_at(point: Vector2) -> String:
	if not is_visible_in_tree() or not is_instance_valid(_camera) or _camera != controller.camera or not _camera.is_current(): return ""
	if not controller.is_active() or controller.selected.is_empty() or not controller.placement.is_empty(): return ""
	for kind: String in _hotspots:
		if _hotspots[kind].has_point(point): return kind
	return ""

func _ride_preview() -> void:
	var preview: Dictionary = controller.riding.aim_preview
	var bounds := get_viewport_rect().size / _scale
	_tag(Vector2(bounds.x*0.5,bounds.y-43.0),Text.text("RIDE_AIM"),"",Layout.MINT)
	if preview.is_empty(): return
	var path: PackedVector3Array = preview.path
	var at := _at(preview.goal)
	var tint: Color = Color("ff946c") if path.is_empty() else Layout.MINT
	var caption := Text.text("RIDE_INVALID")
	if path.size():
		var length := 0.0
		var point: Vector3 = preview.start
		for next: Vector3 in path:
			length += point.distance_to(next)
			draw_line(_at(point),_at(next),INK,6.0,true)
			draw_line(_at(point),_at(next),tint,2.0,true)
			draw_rect(Rect2(_at(point)-Vector2.ONE*3.0,Vector2.ONE*6.0),tint)
			point = next
		caption = Text.format_text("RIDE_TARGET",{"meters":ceili(length)})
	draw_arc(at,14,0,TAU,8,INK,7.0,true)
	draw_arc(at,14,0,TAU,8,tint,3.0,true)
	_tag(at-Vector2(0,39),caption,"",tint)

func _draw() -> void:
	_hotspots.clear()
	if not is_instance_valid(_camera) or not controller._active or not is_instance_valid(controller._visuals): return
	Layout.marker_obstacles(self, _used)
	if controller.riding.lens.active: return
	if controller.placement == "ride":
		_ride_preview()
		return
	if feedback_time > 0.0:
		for id in route_ids: _route(id)
	var receipt_y := 0.0
	for kind: String in receipts:
		var age: float = RECEIPT_DURATION - receipts[kind].time
		var point: Vector3 = controller.anchor()
		if _camera.is_position_behind(point): continue
		var pos := _at(point) + Vector2(57.0, 8.0 - age * 26.0 - receipt_y)
		_tag(pos, "+%d" % receipts[kind].amount, kind, Layout.RESOURCE_COLORS.get(kind, Layout.MINT))
		receipt_y += _font_size + 15.0
	for label: Label3D in controller._visuals._captions:
		var point := label.global_position
		if not label.visible or _camera.is_position_behind(point): continue
		var location := _at(point)
		var icon: String = label.get_meta("map_icon", "")
		var tone: Color = Layout.RESOURCE_COLORS.get(icon, label.modulate)
		var deposit := icon in ["wood", "stone", "food"]
		# The 3D label anchor already includes clearance. A second 19 px
		# offset detached the label at close zoom and hid the way back.
		var tag := location - Vector2(0, 20 if deposit else 30)
		_tag(tag, label.text, icon, tone, false, deposit)
		if deposit and _hotspots.has(icon):
			var actual: Rect2 = _hotspots[icon]
			var center := actual.get_center() / _scale
			var edge := actual.size * 0.5 / _scale
			var aim := location + Vector2(0, 18)
			var direction := (aim - center).normalized()
			var base := center + direction / maxf(absf(direction.x) / edge.x, absf(direction.y) / edge.y)
			var wing := direction.orthogonal() * 4
			draw_colored_polygon(PackedVector2Array([base - wing, base + wing, base + direction * 5]), tone)
	if not _hotspots.is_empty() and get_viewport().gui_get_hovered_control() == null:
		var action := order_at(get_viewport().get_mouse_position())
		if not action.is_empty():
			var rect: Rect2 = _hotspots[action]
			rect = Rect2(rect.position / _scale, rect.size / _scale)
			draw_style_box(_highlight, rect)
			var hint := Text.format_text("FLOW_CLICK_ORDER", {"action": Presentation.order_title(action)})
			_tag(rect.get_center() + Vector2(0, rect.size.y + 5), hint, "", Layout.MINT, true)
	# Keep the existing resident detail in the dock. A selected or hovered
	# resident may have a short name above it if no other tag is in the way.
	# A courier stays identifiable even after the player selects another
	# resident. Reuse label avoidance and the actual cargo and home receipts.
	var partner: Dictionary = controller.body().get("tribal_neighbor", {})
	var trade: Dictionary = partner.get("barter", {})
	var plan := Barter.Council.order(trade)
	var courier: String = trade.get("carrier", "") if not plan.is_empty() else ""
	for id: String in controller.actors:
		var actor: CharacterBody3D = controller.actors[id]
		if not is_instance_valid(actor) or _camera.is_position_behind(actor.global_position): continue
		var pos := _at(actor.global_position)
		var hover: bool = pos.distance_to(get_local_mouse_position()) < 36.0
		var animator := actor.get_node_or_null("AdaptiveLocomotionAnimator")
		var meal: String = animator.meal_action() if animator != null else ""
		if meal.is_empty() and id != courier and not hover and (id not in controller.selected or controller.selected.size() > 3 or actor == controller.player): continue
		var member: Dictionary = controller.member_record(id)
		if member.is_empty(): continue
		var clearance: float = actor.name_height if actor != controller.player else 2.1
		var point := _at(actor.global_position + actor.up_direction * clearance)
		# A crest or ears can project towards the top edge in the tactical
		# view. Account for the body's forward extent as well as its height.
		var reach := absf(_at(actor.global_position + actor.global_basis.z * 0.87).y - pos.y)
		if id == courier:
			var current := Barter.Council.receipt(trade, plan.reverse) - int(plan.baseline) + 1
			var caption := Text.format_text("COUNCIL_ROUTE", {"name":member.name, "current":current, "amount":plan.amount})
			_tag(point - Vector2(0, 12 + reach), caption, member.cargo, Layout.RESOURCE_COLORS.get(member.cargo, Layout.MINT), true)
		elif not meal.is_empty():
			var kind := "water" if meal == "drink" else "food"
			var name_text := Presentation.resident_title(member, actor == controller.player)
			var caption := Text.format_text("CAMP_DRINKING" if meal == "drink" else "CAMP_EATING", {"name": name_text})
			_tag(point - Vector2(0, 12 + reach), caption, kind, Layout.RESOURCE_COLORS.get(kind, Layout.MINT), true)
		else:
			var role: String = "" if actor == controller.player else actor.personality
			_tag(point - Vector2(0, 12 + reach), member.name, Nest.role_icon(role), Nest.role_tone(role), true)

	# Residents, commands and their feedback take precedence over architecture.
	var homes: Node3D = controller._shelters
	if is_instance_valid(homes) and homes.screen_labels:
		for label: Label3D in homes._captions.values():
			if not label.visible or _camera.is_position_behind(label.global_position): continue
			var anchor := _at(label.global_position)
			if _camera.size > 24.0 and anchor.distance_to(get_local_mouse_position()) > 60.0: continue
			_tag(anchor - Vector2(0, 9), label.text, "house", Color("ffe4a8"), true)
	if not is_instance_valid(controller.settlements): return
	for other: Dictionary in controller.settlements.far_visuals.values():
		var props: Node3D = other.props
		if not is_instance_valid(props) or not is_instance_valid(props._workshop): continue
		var point: Vector3 = props._workshop.global_position + props.global_basis.y * 3.5
		if _camera.is_position_behind(point) or _camera.global_position.distance_squared_to(point) > 4900.0: continue
		_tag(_at(point), Text.text(other.caption), "tribe", Color("efc77e"))

func _tag(center: Vector2, caption: String, icon: String, tint: Color, small: bool = false, hotspot: bool = false) -> void:
	var font: Font = get_theme_default_font()
	var pixels: int = _font_size - 1 if small else _font_size
	var extent: int = pixels + 3 if not icon.is_empty() else 0
	var left: int = extent + 5 if extent else 0
	var length: float = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var area := Vector2(ceilf(length) + left + 16, pixels + (8 if small else 12))
	var rect := _place_tag(Rect2((center - area * 0.5).round(), area), hotspot)
	if not rect.has_area(): return
	_used.append(rect)
	if hotspot: _hotspots[icon] = Rect2(rect.position * _scale, rect.size * _scale)
	draw_style_box(_card, rect)
	if extent:
		var sprite := Icons.icon(icon, extent * 2, tint)
		draw_texture_rect(sprite, Rect2(rect.position + Vector2(8, 4), Vector2.ONE * extent), false)
	var baseline: float = roundf(rect.get_center().y + (font.get_ascent(pixels) - font.get_descent(pixels)) * 0.5)
	draw_string(font, Vector2(rect.position.x + left + 8, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint if small or icon == "tribe" else PAPER)

func _place_tag(wanted: Rect2, interactive: bool) -> Rect2:
	var screen := Rect2(Vector2.ZERO, get_viewport_rect().size / _scale).grow(-4.0)
	if not screen.has_point(wanted.get_center() + Vector2(0, 36 if interactive else 0)): return Rect2()
	# Preserve the nearest label first. Flank a deposit if its normal
	# nameplate would be under a dock. Hidden labels never receive clicks.
	var side := wanted.size.x * 0.5 + 33.0
	for i in (7 if interactive else 1):
		var rect := wanted
		match i:
			1: rect.position.y += 14.0
			2: rect.position += Vector2(side, 40.0)
			3: rect.position += Vector2(-side, 40.0)
			4: rect.position += Vector2(side, 72.0)
			5: rect.position += Vector2(-side, 72.0)
			6: rect.position.y += 96.0
		if not screen.encloses(rect): continue
		var fits := true
		var reserve := rect.grow(5.0)
		for taken in _used:
			if taken.intersects(reserve):
				fits = false
				break
		if fits: return rect
	return Rect2()

func _route(id: String) -> void:
	var actor: CharacterBody3D = controller.actors.get(id)
	if not is_instance_valid(actor) or _camera.is_position_behind(actor.global_position): return
	var path: PackedVector3Array = controller._routes.get(id, PackedVector3Array())
	if path.is_empty(): return
	var member: Dictionary = controller.member_record(id)
	if member.is_empty() or member.blocked or member.order == "wait": return
	var tone: Color = Layout.RESOURCE_COLORS.get(member.order, Layout.MINT)
	var age: float = DURATION - feedback_time
	tone.a = smoothstep(0.0, 0.4, feedback_time)
	var start := _at(actor.global_position)
	var offset: float = fmod(age * 31.0, 17.0)
	var budget := 64
	for point: Vector3 in path:
		if _camera.is_position_behind(point): return
		var end := _at(point)
		var dist := start.distance_to(end)
		while offset < dist and budget > 0:
			var dot := start.lerp(end, offset / dist)
			draw_circle(dot, 2.8, Color(INK, tone.a * 0.57), true, -1.0, true)
			draw_circle(dot, 1.8, tone, true, -1.0, true)
			offset += 17.0
			budget -= 1
		if budget == 0: return
		offset -= dist
		start = end
	var radius: float = 7.0 + 7.0 * (1.0 - smoothstep(0.0, 0.42, age))
	draw_arc(start, radius, 0.0, TAU, 28, Color(INK, tone.a), 4.0, true)
	draw_arc(start, radius, 0.0, TAU, 28, tone, 2.0, true)
