extends RefCounted
## Only the first successful duet with each individual enters the book.
## Voices and bonuses belong to the live scene, never to the save.
const Rules = preload("res://core/progression/behavior_catalog.gd")
const VERSION := 1
const SONGS := ["WIND", "CALL", "GUARD"]

static func valid(value: Variant) -> bool:
	if not value is Dictionary or not Rules.is_integer(value.get("version"), VERSION, VERSION): return false
	var entries: Variant = value.get("songs")
	if not entries is Array or entries.size() > SONGS.size(): return false
	var seen := {}
	for entry in entries:
		if not entry is Dictionary or not entry.get("mastered") is bool: return false
		var identity: Variant = entry.get("friend")
		if not identity is String or identity.is_empty() or identity.length() > 128 or seen.has(identity): return false
		seen[identity] = true
		var tune: Variant = entry.get("tune")
		if not tune is String or tune.length() < 3 or tune.length() > 6: return false
		if not tune.contains("0") or not tune.contains("1") or not tune.replace("0","").replace("1","").is_empty(): return false
	return true

static func newer(value: Variant) -> bool:
	return value is Dictionary and Rules.is_newer_version(value.get("version"), VERSION)

static func index_of(entries: Array, identity: String) -> int:
	for i in entries.size():
		if entries[i].friend == identity: return i
	return -1
