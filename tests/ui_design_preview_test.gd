extends SceneTree
## Shared theme isolation and a real read-only building preview lifecycle.
const Design = preload("res://ui/design/design_system.gd")
const Icons = preload("res://ui/design/field_icons.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Ledger = preload("res://world/tribe/transport/freight_ledger.gd")
const Symbols = preload("res://ui/design/game_symbols.gd")
const Preview = preload("res://ui/blueprints/building_design_preview.gd")
const Blueprint = preload("res://civilization/buildings/building_blueprint.gd")
var failures: Array[String] = []
var checks: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message)

func _run() -> void:
	root.get_node("SaveGameService").autosave_enabled = false
	await process_frame
	var first: Theme = Design.theme()
	var second: Theme = Design.theme()
	first.default_font_size = 41
	(first.get_stylebox("normal", "Button") as StyleBoxTexture).modulate_color = Color.MAGENTA
	_expect(second.default_font_size == 18, "One UI changed another UI's font size")
	_expect(second.get_stylebox("normal", "Button").modulate_color == Color.WHITE, "One UI changed another UI's button style")
	_check_expedition(second)
	var icon: Texture2D = Symbols.texture("search")
	_expect(icon.get_width() <= 32 and icon.get_height() <= 32, "Raw search icon expands input fields")
	_expect(Symbols.texture("search") == icon, "Repeated icon allocates another texture")
	var known := {}
	for id: String in ["wood", "stone", "flint", "ore", "metal", "food", "water", "book", "map", "creature", "tribe", "settings", "tools"]:
		var value: Texture2D = Symbols.texture(id)
		_expect(value != null and value != Symbols.texture("warning"), "Action shows a warning instead of " + id)
		_expect(not known.has(value), "Unrelated gameplay meanings share an unknown fallback: " + id)
		known[value] = true
	var order_icons: Dictionary = preload("res://ui/tribe/tribe_panel.gd").ORDER_SYMBOLS
	var action := Button.new()
	for order: String in order_icons:
		Symbols.apply(action, order_icons[order], 18)
		_expect(action.icon != null and action.icon != Symbols.texture("warning", Design.ACCENT, 36),
			"Village action has no symbol: " + order)
	action.free()
	var source: Dictionary = Blueprint.create_default()
	var before: String = JSON.stringify(source)
	var preview := Preview.new()
	preview.size = Vector2(420, 240)
	root.add_child(preview)
	_expect(preview.show_design(source), "Valid design cannot be previewed")
	await process_frame
	_expect(JSON.stringify(source) == before, "Preview changed the source design")
	_expect(preview._visual != null and preview._visual.get_combined_aabb().size.length() > 0.1, "Preview contains no actual building geometry")
	_expect(not preview._visual.build_collision and preview._visual.get_node_or_null("AssemblyCollision") == null, "Preview created gameplay collisions")
	var old: Node = preview._visual
	var next: Dictionary = Blueprint.create_default()
	next.name = "Second preview"
	_expect(preview.show_design(next), "Second valid selection failed")
	await process_frame
	_expect(not is_instance_valid(old), "Previous selection survives as a second model")
	preview.hide()
	await process_frame
	_expect(preview._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Hidden preview keeps rendering")
	preview.show()
	_expect(preview._viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED, "Reopened preview never requests rendering")
	await process_frame
	var future: Dictionary = source.duplicate(true)
	future.building.schema = Blueprint.SAVE_VERSION + 1
	var future_before: String = JSON.stringify(future)
	_expect(not preview.show_design(future), "Preview accepted a future building schema")
	_expect(JSON.stringify(future) == future_before, "Preview rewrote a future design")
	_expect(preview._visual == null, "Rejected preview retains misleading old geometry")
	preview.queue_free()
	await process_frame
	await process_frame
	print("UI_DESIGN_PREVIEW: ", JSON.stringify({"checks": checks, "failures": failures}))
	if failures.is_empty(): print("UI_DESIGN_PREVIEW_PASSED")
	else:
		for message: String in failures: push_error(message)
	await load("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)

func _check_expedition(shared: Theme) -> void:
	for type: String in ["PanelContainer", "PopupMenu", "TooltipPanel", "TabContainer"]:
		_expect(shared.get_stylebox("panel", type) is StyleBoxTexture, "Plain frame on " + type)
	for type: String in ["Button", "OptionButton", "CheckButton"]:
		for state: String in ["normal", "hover", "pressed", "disabled"]:
			_expect(shared.get_stylebox(state, type) is StyleBoxTexture, "Missing Expedition state " + type + "/" + state)
		_expect(shared.has_stylebox("focus", type), "Invisible keyboard focus on " + type)
	var dock := PanelContainer.new()
	Layout.dock(dock, 10)
	_expect(dock.get_theme_stylebox("panel") == Layout.surface(10), "Field panels do not share the map finish")
	Layout.dock(dock, 10, true)
	_expect(dock.get_theme_stylebox("panel") == Layout.Trim.frame("alarm", 10), "Critical panel lost its warning frame")
	dock.free()
	var glyphs := {}
	for kind: String in Ledger.MODERN_KINDS:
		_expect(Icons.GLYPHS.has(kind), "Freight has no pixel motif for " + kind)
		var texture := Icons.icon(kind, 24)
		_expect(texture == Icons.icon(kind, 24), "Stock icon is regenerated on refresh")
		_expect(not glyphs.has(Icons.GLYPHS.get(kind, [])), "Shared silhouette for different goods: " + kind)
		glyphs[Icons.GLYPHS.get(kind, [])] = true
