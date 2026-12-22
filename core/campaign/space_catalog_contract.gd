extends RefCounted

## The campaign owns one galaxy catalog identity for its whole lifetime.
## Existing body IDs stay authoritative; catalog addresses only describe where
## new flight destinations came from.
const Catalog = preload("res://world/space/galaxy_catalog.gd")
const SCHEMA := 1
const FIELD := "space_catalog"
const ADDRESS_FIELD := "space_catalog_address"


static func ensure(campaign: Dictionary, home_system_seed: int, home_body_id: String) -> Dictionary:
	var current: Variant = campaign.get(FIELD, {})
	if current is Dictionary and validate(current).is_empty():
		_bind_home_address(campaign, current)
		return current
	var origin := _origin(str(clampi(home_system_seed, 1, 2147483647)))
	var contract := {
		"schema": SCHEMA,
		"catalog_version": Catalog.VERSION,
		"universe_seed": str(clampi(home_system_seed, 1, 2147483647)),
		"galaxy_index": 0,
		"home_system_seed": clampi(home_system_seed, 1, 2147483647),
		"home_body_id": home_body_id,
		"home_catalog_system_id": str(origin.system_id),
		"home_catalog_body_id": str(origin.body_id),
	}
	campaign[FIELD] = contract
	_bind_home_address(campaign, contract)
	return contract


static func validate(value: Variant) -> String:
	if not value is Dictionary:
		return "Ungültiger Raumkatalog."
	if value.get("schema") != SCHEMA or value.get("catalog_version") != Catalog.VERSION:
		return "Unbekannte Raumkatalog-Version."
	var seed := str(value.get("universe_seed", ""))
	if seed.is_empty() or seed.length() > 64:
		return "Ungültiger Universums-Seed."
	var galaxy: Variant = value.get("galaxy_index")
	var system_seed: Variant = value.get("home_system_seed")
	if not _whole_number_in_range(galaxy, 0, 1023):
		return "Ungültiger Galaxieindex."
	if not _whole_number_in_range(system_seed, 1, 2147483647):
		return "Ungültiges Heimatsystem."
	if not value.get("home_body_id") is String or str(value.home_body_id).is_empty():
		return "Ungültige Heimatwelt."
	if not value.get("home_catalog_system_id") is String or str(value.home_catalog_system_id).is_empty():
		return "Ungültige Katalog-Heimat."
	if not value.get("home_catalog_body_id") is String or str(value.home_catalog_body_id).is_empty():
		return "Ungültiger Katalog-Heimatkörper."
	return ""


static func has_unsupported_contract(value: Variant) -> bool:
	if not value is Dictionary or value.is_empty():
		return false
	var schema: Variant = value.get("schema")
	if (schema is int or schema is float) and float(schema) > SCHEMA:
		return true
	var catalog_version: Variant = value.get("catalog_version")
	return catalog_version is String and catalog_version != Catalog.VERSION


static func has_unsupported_address(value: Variant) -> bool:
	if not value is Dictionary or value.is_empty():
		return false
	var schema: Variant = value.get("schema")
	return (schema is int or schema is float) and float(schema) > SCHEMA


static func _whole_number_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	# JSON represents every number as a float after a save/restart round-trip.
	if not value is int and not value is float:
		return false
	var number := float(value)
	return is_finite(number) and number == floor(number) and number >= minimum and number <= maximum


static func system_seed(value: Dictionary, catalog_system_id: String) -> int:
	# Stable numeric bridge for the campaign registry. The complete catalog ID
	# remains stored separately, so a future catalog version never has to guess.
	var domain := "%s|%s|%s" % [value.universe_seed, value.catalog_version, catalog_system_id]
	return 1 + int(domain.sha256_text().substr(0, 8).hex_to_int() % 2147483646)


static func validate_address(value: Variant) -> String:
	if not value is Dictionary or value.get("schema") != SCHEMA:
		return "Ungültige Raumkatalog-Adresse."
	if not value.get("catalog_system_id") is String or str(value.catalog_system_id).is_empty():
		return "Ungültige Raumkatalog-Systemadresse."
	if not value.get("catalog_body_id") is String or str(value.catalog_body_id).is_empty():
		return "Ungültige Raumkatalog-Körperadresse."
	return ""


static func _origin(universe_seed: String) -> Dictionary:
	var catalog := Catalog.new(universe_seed, 0)
	for entry: Dictionary in catalog.sector_at([0, 0, 0]).systems:
		var system: Dictionary = catalog.system(entry.id)
		var planets: Array[String] = []
		var moon := ""
		for id: String in system.bodies:
			var body: Dictionary = system.bodies[id]
			if not body.get("landable", false): continue
			if body.kind == "planet": planets.append(id)
			elif body.kind == "moon" and moon.is_empty(): moon = id
		if planets.size() >= 3 and not moon.is_empty():
			return {"system_id": entry.id, "body_id": planets[0]}
	return {"system_id": "", "body_id": ""}


static func _bind_home_address(campaign: Dictionary, contract: Dictionary) -> void:
	var home: Variant = campaign.get("bodies", {}).get(str(contract.home_body_id), {})
	if home is Dictionary and not home.is_empty():
		home[ADDRESS_FIELD] = {"schema": SCHEMA,
			"catalog_system_id": str(contract.home_catalog_system_id),
			"catalog_body_id": str(contract.home_catalog_body_id)}
