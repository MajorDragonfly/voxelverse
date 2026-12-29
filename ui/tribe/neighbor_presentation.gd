extends RefCounted
## Translation belongs here; faction names and command parameters remain literal.
const Text = preload("res://core/localization/ui_text.gd")
const RESULT_KEYS := {
	"neighbor.council_allied": "COUNCIL_ALLIED",
	"neighbor.council_required": "COUNCIL_REQUIRED",
	"neighbor.council_stock": "COUNCIL_STOCK",
	"neighbor.council_started": "COUNCIL_STARTED",
	"neighbor.council_completed": "COUNCIL_COMPLETED",
	"neighbor.council_stopped": "COUNCIL_STOPPED",
	"neighbor.market_exists": "NEIGHBOR_MARKET_EXISTS",
	"neighbor.market_required": "NEIGHBOR_MARKET_REQUIRED",
	"neighbor.market_signed": "NEIGHBOR_MARKET_SIGNED",
	"neighbor.market_save_failed": "NEIGHBOR_MARKET_SAVE_FAILED",
	"neighbor.wood_no_stock": "NEIGHBOR_WOOD_NO_STOCK",
	"neighbor.wood_no_capacity": "NEIGHBOR_WOOD_NO_CAPACITY",
	"neighbor.wood_started": "NEIGHBOR_WOOD_STARTED",
	"neighbor.wood_completed": "NEIGHBOR_WOOD_COMPLETED",
	"neighbor.wood_cancelled": "NEIGHBOR_WOOD_CANCELLED",
	"neighbor.unavailable": "NEIGHBOR_UNAVAILABLE",
	"neighbor.already_known": "NEIGHBOR_ALREADY_KNOWN",
	"neighbor.not_known": "NEIGHBOR_NOT_KNOWN",
	"neighbor.no_site": "NEIGHBOR_NO_SITE",
	"neighbor.contact_save_failed": "NEIGHBOR_CONTACT_SAVE_FAILED",
	"neighbor.contacted": "NEIGHBOR_CONTACTED",
	"neighbor.route_blocked": "NEIGHBOR_ROUTE_BLOCKED",
	"neighbor.aid_finished": "NEIGHBOR_AID_FINISHED",
	"neighbor.selection_required": "NEIGHBOR_SELECTION_REQUIRED",
	"neighbor.carriers_busy": "NEIGHBOR_CARRIERS_BUSY",
	"neighbor.aid_started": "NEIGHBOR_AID_STARTED",
	"neighbor.aid_save_failed": "NEIGHBOR_AID_SAVE_FAILED",
	"neighbor.shelter_completed": "NEIGHBOR_SHELTER_COMPLETED",
	"neighbor.trade_requires_friend": "NEIGHBOR_TRADE_REQUIRES_FRIEND",
	"neighbor.trade_busy": "NEIGHBOR_TRADE_BUSY",
	"neighbor.trade_select_one": "NEIGHBOR_TRADE_SELECT_ONE",
	"neighbor.trade_at_home": "NEIGHBOR_TRADE_AT_HOME",
	"neighbor.trade_no_stock": "NEIGHBOR_TRADE_NO_STOCK",
	"neighbor.trade_no_capacity": "NEIGHBOR_TRADE_NO_CAPACITY",
	"neighbor.trade_invalid": "NEIGHBOR_TRADE_INVALID",
	"neighbor.trade_started": "NEIGHBOR_TRADE_STARTED",
	"neighbor.trade_save_failed": "NEIGHBOR_TRADE_SAVE_FAILED",
	"neighbor.trade_completed": "NEIGHBOR_TRADE_DONE",
	"neighbor.trade_cancelled": "NEIGHBOR_TRADE_CANCELLED",
	"neighbor.trade_no_active": "NEIGHBOR_TRADE_NO_ACTIVE",
	"neighbor.trade_returning": "NEIGHBOR_TRADE_RETURNING",
}
const STATUS_KEYS := {"offered": "NEIGHBOR_OFFERED", "active": "NEIGHBOR_ACTIVE",
	"building": "NEIGHBOR_BUILDING", "completed": "NEIGHBOR_COMPLETED"}

static func result_text(outcome: Dictionary) -> String:
	return Text.format_text(RESULT_KEYS.get(outcome.get("code", ""), "NEIGHBOR_UNKNOWN_RESULT"), outcome.get("params", {}))

static func detail_text(facts: Dictionary) -> String:
	if not facts.get("known", false):
		return Text.text("NEIGHBOR_EMPTY")
	var delivering: bool = facts.status in ["offered", "active"]
	var detail: String = Text.format_text("NEIGHBOR_AID_PROGRESS" if delivering else "NEIGHBOR_DETAIL", {
		"name": facts.name, "residents": facts.residents,
		"status": Text.text(STATUS_KEYS.get(facts.status, "NEIGHBOR_UNKNOWN_RESULT")),
		"food": int(facts.received.food), "food_required": int(facts.required.food),
		"wood": int(facts.received.wood), "wood_required": int(facts.required.wood),
		"contributors": facts.contributors, "shelter": facts.shelter_percent})
	if facts.get("met", false) and facts.has("trade"):
		var trade: Dictionary = facts.trade
		var status_key: String = {"idle": "NEIGHBOR_TRADE_IDLE", "outbound": "NEIGHBOR_TRADE_OUTBOUND", "inbound": "NEIGHBOR_TRADE_INBOUND", "return_wood": "NEIGHBOR_TRADE_RETURN", "completed": "NEIGHBOR_TRADE_DONE", "cancelled": "NEIGHBOR_TRADE_CANCELLED"}.get(trade.leg, "NEIGHBOR_TRADE_INVALID")
		if trade.get("reverse", false):
			status_key = {"outbound": "NEIGHBOR_WOOD_OUTBOUND", "inbound": "NEIGHBOR_WOOD_INBOUND", "return_food": "NEIGHBOR_WOOD_RETURN", "completed": "NEIGHBOR_WOOD_COMPLETED", "cancelled": "NEIGHBOR_WOOD_CANCELLED"}.get(trade.leg, "NEIGHBOR_TRADE_INVALID")
		detail += "\n" + Text.format_text("NEIGHBOR_TRADE_DETAIL", {"food": trade.food, "wood": trade.wood, "exchanges": trade.exchanges, "status": Text.text(status_key)})
	return detail

static func carrier_group(delivery: Dictionary) -> String:
	if not delivery.stopped.is_empty(): return "stopped"
	if not delivery.blocked.is_empty(): return "blocked"
	return "carriers"

static func carrier_action(delivery: Dictionary) -> String:
	var group := carrier_group(delivery)
	var key: String = {"carriers": "NEIGHBOR_AID_SELECT", "stopped": "NEIGHBOR_AID_SELECT_STOP",
		"blocked": "NEIGHBOR_AID_SELECT_BLOCK"}[group]
	return Text.format_text(key, {"count": delivery[group].size()})

static func delivery_hint(delivery: Dictionary) -> String:
	if not delivery.stopped.is_empty(): return Text.text("NEIGHBOR_AID_STOP")
	if not delivery.blocked.is_empty(): return Text.text("NEIGHBOR_AID_BLOCK")
	if delivery.returning > 0:
		return Text.format_text("NEIGHBOR_AID_BACK", delivery)
	if delivery.missing.food > 0 or delivery.missing.wood > 0:
		return Text.format_text("NEIGHBOR_AID_STOCK", {"food": delivery.missing.food,
			"wood": delivery.missing.wood, "reserve": delivery.reserve})
	return Text.format_text("NEIGHBOR_AID_TEAM" if delivery.carriers.is_empty() else "NEIGHBOR_AID_ROUTE", delivery)
