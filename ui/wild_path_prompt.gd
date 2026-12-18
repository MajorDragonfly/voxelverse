extends Button
const Book = preload("res://ui/wild_paths_book.gd")
const Plates = preload("res://ui/design/voxel_plates.gd")
const Paths = preload("res://core/progression/wild_paths.gd")
const Text = preload("res://core/localization/ui_text.gd")
const Keys = preload("res://core/input_preferences.gd")
const Layout = preload("res://ui/hud_layout.gd")
const Design = preload("res://ui/design/design_system.gd")
var actor: Node
var menu: CanvasLayer
var field: Node
var paths: RefCounted
var timer := 0.0
var _station := ""
var _locale := ""

func _ready() -> void:
	name = "TrailGuide"
	theme = Design.theme()
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	paths = get_node("/root/ProgressionService").paths
	field = actor.get_node_or_null("BehaviorController/WildPath")
	clip_text = true
	expand_icon = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_theme_constant_override("icon_max_width",28)
	Layout.action(self,52,13)
	pressed.connect(func() -> void:
		if menu.open_panel(): menu.show_trails())
	hide()

func _process(delta: float) -> void:
	timer -= delta
	if timer > 0.0: return
	timer = 0.1
	var d: Dictionary = paths.data
	var state := get_node("/root/GameState")
	visible = d.active and d.body == state.active_body_id and state.current_phase == 0 and is_instance_valid(field) and not actor.inspection_mode_enabled and not actor.is_dead
	if not visible: return
	var code: String = paths.station()
	if code.is_empty(): return
	if code != _station or TranslationServer.get_locale() != _locale:
		icon = Plates.icon(Book.BADGES[code])
		tooltip_text = Book.task(code)
		_station = code
		_locale = TranslationServer.get_locale()
	var heading: String = Text.text("WP_NAME_"+code)
	var compass: String = field.compass()
	var caption := _caption(code,field.trial)
	var length := Paths.route(paths.index(),d.side).length()
	text = "%d/%d   %s   %s\n%s"%[d.step+1,length,heading,compass,caption]
	var limit := size.x-52.0
	var font := get_theme_font("font")
	var px := get_theme_font_size("font_size")
	if font.get_string_size(text.get_slice("\n",0),HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > limit:
		text = "%d/%d   %s\n%s"%[d.step+1,length,compass,caption]

func _caption(code: String, trial: RefCounted) -> String:
	if trial == null: return Text.text("WP_WAIT_GROUND")
	if trial.warning > 0.0: return Text.text("WP_RETRY")
	if trial.stage == "startled": return Text.text("WP_ALERT")
	if trial.stage == "warm": return Text.text("WP_SHELL")
	if trial.stage == "listen":
		var notes := ""
		for i in trial.cursor: notes += "↑ " if trial.pattern[i] else "↓ "
		return Text.text("WP_COUNTER" if trial.second_voice else "WP_LISTEN")+"   "+notes
	if trial.stage == "answer":
		var hint := "F ↓   ⇧ F ↑   "
		if code == "R": hint = "←  "+hint
		if trial.second_voice: hint = "↑↓  "+hint
		for i in trial.pattern.size():
			var note: int = trial.answer(i)
			if i < trial.cursor: hint += "· "
			elif trial.rank >= 2 and trial.missed < 2: hint += "? "
			else: hint += "↑ " if note else "↓ "
		return hint
	if trial.stage == "pulse":
		var count := "%d/%d   "%[trial.cursor,trial.pattern.size()]
		if trial.timer < 0.6: return count+Text.text("WP_JUMP" if trial.jump_wave() else "WP_BLOCK")
		if code=="W":
			return count+Text.text("WP_LEAP" if trial.jump_wave() else "WP_BRACE")+"  "+Text.number(trial.timer,1)+" s"
		return count+Text.format_text("WP_INCOMING",{"t":Text.number(trial.timer,1)})
	if trial.stage == "circuit":
		if trial.seed_loss: return Text.text("WP_REFILL")
		if code=="N":
			if trial.safe and trial.goal()==0: return Text.text("WP_CENTER")
			return Text.text("WP_GO" if trial.safe else "WP_STOP")+"  %d/3"%mini(3,trial.cursor)
		if code=="K" and trial.goal()!=0: return Text.text("WP_GATHER")+"  %d/3"%trial.cursor
		if code=="F" and trial.goal()!=0: return Text.text("WP_SEED")+"  %d s"%ceili(trial.timer)
		var timer_hint := "%d s    "%ceili(trial.timer) if code=="T" else ""
		if trial.goal() == 0: return timer_hint + Text.text("WP_CENTER")
		if code=="H" and trial.baby_lag>3.5: return Text.text("WP_CATCH")
		if code=="G": return Text.text("WP_MOTH")+"  %d/%d"%[trial.cursor,trial.pattern.size()]
		if code=="P": return Text.text("WP_BLOOM")+"  %d/3"%trial.cursor
		if code=="L": return Text.text("WP_HUSH")
		var order := ""
		for i in range(trial.cursor,trial.pattern.size()-1): order += str(trial.pattern[i]) + "  "
		return timer_hint+Text.text("WP_BLOOM")+"  "+order
	if code=="S" and field._metres <= 16.0: return Text.text("WP_GO" if trial.safe else "WP_STOP")
	if code=="D" and field._metres < 23: return Text.text("WP_DIG" if trial.reveal <= 0 else "WP_REVEAL")
	if code=="H": return Text.text("WP_SHELL")
	if code=="R": return Text.text("WP_REVERSE")
	if code=="A": return Text.text("WP_PLAY")
	if code=="E": return Text.text("WP_SCAN_ANIMAL")
	if code=="C": return Text.text("WP_CALL_ANIMAL")
	if code=="V": return Text.text("WP_BOND_ANIMAL")
	return Keys.binding_label("open_development")+"   ·   "+Text.text("SKILLS_WILD_PATHS")
