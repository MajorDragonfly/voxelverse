extends Node
## Host-bound presentation only. D2 owns actions, eligibility, trust and persistence.
## Success comes only from animal_changed; the host forwards failed return values.
signal feedback_changed(text: String, severity: String)
const Reader = preload("res://ui/discovery/owned_animal_reader.gd")
const MAX_RECEIPTS := 256
const Text = preload("res://core/localization/ui_text.gd")
const MESSAGES := {
	"wrong_food": "TAMING_WRONG_FOOD",
	"out_of_range": "TAMING_OUT_OF_RANGE",
	"no_line_of_sight": "TAMING_NO_LINE_OF_SIGHT",
	"fleeing": "TAMING_FLEEING",
	"insufficient_food": "TAMING_INSUFFICIENT_FOOD",
	"save_failed": "TAMING_SAVE_FAILED",
	"paused": "TAMING_PAUSED",
	"tribal_age_required": "TAMING_TRIBAL_AGE_REQUIRED",
	"own_species": "TAMING_OWN_SPECIES",
	"not_owner": "TAMING_NOT_OWNER",
	"claimed_by_other": "TAMING_CLAIMED_BY_OTHER",
	"not_claimant": "TAMING_NOT_CLAIMANT",
	"already_tamed": "TAMING_ALREADY_TAMED",
	"already_offering": "TAMING_ALREADY_OFFERING",
	"no_offer": "TAMING_NO_OFFER",
	"capacity_full": "TAMING_CAPACITY_FULL",
	"dead": "TAMING_DEAD",
	"unknown_animal": "TAMING_UNKNOWN_ANIMAL",
	"wrong_world": "TAMING_WRONG_WORLD",
	"handler_changed": "TAMING_HANDLER_CHANGED",
	"invalid_handler": "TAMING_INVALID_HANDLER",
	"choose_one_handler": "TAMING_CHOOSE_ONE_HANDLER",
	"handler_busy": "TAMING_HANDLER_BUSY",
	"unreachable": "TAMING_UNREACHABLE",
	"unsuitable": "TAMING_UNSUITABLE",
	"offer_started": "TAMING_OFFER_STARTED",
	"trust_gained": "TAMING_TRUST_GAINED",
	"tamed": "TAMING_TAMED",
	"order_follow": "TAMING_ORDER_FOLLOW",
	"order_wait": "TAMING_ORDER_WAIT",
	"order_home": "TAMING_ORDER_HOME",
	"claim_abandoned": "TAMING_CLAIM_ABANDONED",
	"hurt": "TAMING_HURT",
	"lost": "TAMING_LOST",
	"died": "TAMING_DIED",
	"cancelled": "TAMING_CANCELLED",
	"d1_unavailable": "TAMING_UNSUITABLE",
}
var message := ""
var severity := "info"
var _source: WeakRef
var _context: Callable
var _names: Callable
var _validator: Script
var _scope: Array = []
var _participants: Dictionary = {}
var _receipts: Dictionary = {}
var _sequence := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func bind_source(source: Object, context: Callable, names: Callable = Callable()) -> bool:
	unbind()
	if not is_instance_valid(source) or not context.is_valid() or not source.has_method("record") or not source.has_signal("animal_changed") or not ResourceLoader.exists(Reader.STATE_PATH):
		return false
	_source = weakref(source)
	_context = context
	_names = names
	_validator = load(Reader.STATE_PATH) as Script
	source.connect("animal_changed", _on_changed)
	_sync_scope()
	return true

func unbind() -> void:
	var source := _controller()
	if source != null and source.is_connected("animal_changed", _on_changed):
		source.disconnect("animal_changed", _on_changed)
	_source = null
	_context = Callable()
	_names = Callable()
	_validator = null
	_scope = []
	_participants.clear()
	_receipts.clear()
	clear_after_load()

func clear_after_load() -> void:
	# configure/load is deliberately silent. Do not inspect/replay last_result here.
	message = ""
	severity = "info"
	_participants.clear()
	if _valid_scope():
		for animal: Dictionary in _registry().get("animals", {}).values():
			if _belongs(animal): _participants[animal["object_id"]] = true
	feedback_changed.emit(message, severity)

func report_result(object_id: String, result: Dictionary, request_id: String) -> bool:
	# Called once by the host for the actual action return. Successful return values
	# are ignored: the same action already emitted its confirmed D2 event.
	_sync_scope()
	if not result.get("ok") is bool or result["ok"] or not result.get("code") is String or request_id.is_empty() or request_id.length() > 64 or object_id.is_empty() or not _valid_scope():
		return false
	if _receipts.has(request_id): return false
	if _receipts.size() >= MAX_RECEIPTS: _receipts.erase(_receipts.keys()[0])
	_receipts[request_id] = true
	var code: String = result["code"]
	_publish(Text.format_text("TAMING_REJECTED", {"reason": describe(object_id, code)}), "error", &"feed", false)
	return true

func _on_changed(object_id: String, code: String) -> void:
	_sync_scope()
	if not _valid_scope(): return
	var animal: Dictionary = _controller().call("record", object_id)
	if animal.is_empty(): return
	var released: bool = code in ["claim_abandoned", "hurt", "died"] or code.begins_with("interrupted:")
	var previous_claim: bool = released and _participants.has(object_id) and animal["owner_faction_id"].is_empty() and animal["claim_faction_id"].is_empty()
	if not _belongs(animal) and not previous_claim:
		return
	if _belongs(animal): _participants[object_id] = true
	else: _participants.erase(object_id)
	var text := describe(object_id, code)
	match code:
		"trust_gained": _publish(text, "success", &"feed")
		"tamed": _publish(text, "success", &"tame")
		"order_follow": _publish(text, "success", &"follow")
		"order_wait": _publish(text, "success", &"wait")
		"order_home": _publish(text, "success", &"home")
		"offer_started", "claim_abandoned", "hurt", "died": _publish(text)
		_:
			if code.begins_with("interrupted:"):
				var cancelled := code == "interrupted:cancelled"
				_publish(text, "info" if cancelled else "error", &"" if cancelled else &"feed", false)

## Rendering the last action again after a locale switch must never replay it.
func describe(object_id: String, code: String) -> String:
	if code == "interrupted:cancelled": return Text.text("TAMING_CANCELLED")
	if code.begins_with("interrupted:"):
		var reason: String = MESSAGES.get(code.trim_prefix("interrupted:"), "TAMING_DEFAULT")
		return Text.format_text("TAMING_INTERRUPTED", {"reason": Text.text(reason)})
	var key: String = MESSAGES.get(code, "TAMING_DEFAULT")
	match code:
		"tamed":
			return Text.format_text(key, {"name": _name("animal", object_id, Text.text("TAMING_ANIMAL"))})
		"trust_gained", "order_follow", "died":
			var source := _controller()
			var animal: Dictionary = source.call("record", object_id) if source != null else {}
			if animal.is_empty(): return Text.text("TAMING_UNKNOWN_ANIMAL")
			if code == "trust_gained":
				return Text.format_text(key, {"trust": Reader.number(animal.trust)})
			if code == "order_follow":
				return Text.format_text(key, {"name": _name("handler", animal.handler_id, Text.text("TAMING_RESIDENT"))})
			if not animal.owner_faction_id.is_empty(): return Text.text("TAMING_LOST")
	return Text.text(key)

func _publish(text: String, kind: String = "info", action: StringName = &"", accepted: bool = true) -> void:
	message = text
	severity = kind
	feedback_changed.emit(message, severity)
	if action.is_empty() or get_tree().paused: return
	_sequence += 1
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		# Existing voice pool, UI volume, receipt cache and success/error throttling.
		audio.play_group_order(action, "animal:%d:%d" % [get_instance_id(), _sequence], accepted)

func _process(_delta: float) -> void:
	_sync_scope()

func _sync_scope() -> void:
	var c := _read_context()
	var registry := _registry()
	var next := [_controller() != null, c.get("campaign_id"), c.get("body_id"), c.get("faction_id"), registry.get("schema"), registry.get("campaign_id"), registry.get("body_id")]
	if next != _scope:
		_scope = next
		clear_after_load()

func _valid_scope() -> bool:
	return _controller() != null and Reader.scope_error(_registry(), _read_context(), _validator).is_empty()

func _belongs(animal: Dictionary) -> bool:
	var faction: String = _read_context().get("faction_id", "")
	return not faction.is_empty() and (animal.get("owner_faction_id") == faction or animal.get("claim_faction_id") == faction)

func _controller() -> Object:
	return _source.get_ref() if _source != null else null

func _registry() -> Dictionary:
	var source := _controller()
	var value: Variant = source.get("registry") if source != null else null
	return value if value is Dictionary else {}

func _read_context() -> Dictionary:
	var value: Variant = _context.call() if _context.is_valid() else null
	return value if value is Dictionary else {}

func _name(kind: String, id: String, fallback: String) -> String:
	var value: Variant = _names.call(kind, id) if _names.is_valid() else null
	return value.strip_edges() if value is String and not value.strip_edges().is_empty() else fallback

func _exit_tree() -> void:
	unbind()
