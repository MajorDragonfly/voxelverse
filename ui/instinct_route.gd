extends RefCounted
const Text = preload("res://core/localization/ui_text.gd")
## A preview only. The progression service remains the sole purchase authority.
## The creature tree currently has one parent per talent and one wallet per ray.
static func plan(nodes: Dictionary, wallet: Dictionary, goal: String) -> Dictionary:
	if not nodes.has(goal) or nodes[goal].purchased: return {}
	var track: String = nodes[goal].track
	var path: Array[String] = []
	var price := 0
	var cursor := goal
	while not cursor.is_empty():
		if not nodes.has(cursor) or cursor in path: return {}
		var d: Dictionary = nodes[cursor]
		if d.purchased: break
		if d.track != track or d.requires.size() > 1: return {}
		path.push_front(cursor)
		price += int(d.cost)
		cursor = "" if d.requires.is_empty() else d.requires[0]
	var points: int = wallet.available[track]
	var first: Dictionary = nodes[path[0]]
	return {"id": goal, "track": track, "path": path, "cost": price,
		"available": points, "missing": maxi(0, price - points),
		"next": path[0], "next_cost": first.cost, "ready": first.purchase_status.ok}


## One possible way to cover the outstanding balance. Prefer exact change,
## then fewer encounters. Already credited actions never count a second time.
static func example(track: String, missing: int) -> String:
	if missing <= 0: return Text.text("ROUTE_AFFORD")
	var threes := ceili(missing / 3.0)
	var twos := 0
	if track != "aggression":
		twos = mini(ceili(missing / 2.0), threes * 3 - missing)
		threes -= twos
	var pieces: PackedStringArray = []
	if twos > 0:
		pieces.append("%d × " % twos + Text.text("ROUTE_SPECIES" if track == "exploration" else "ROUTE_HELP"))
	if threes > 0:
		var key: String = {"exploration":"ROUTE_NEST", "social":"ROUTE_FRIEND", "aggression":"ROUTE_WIN"}[track]
		pieces.append("%d × " % threes + Text.text(key))
	return Text.format_text("ROUTE_EXAMPLE", {"actions": " + ".join(pieces)})
