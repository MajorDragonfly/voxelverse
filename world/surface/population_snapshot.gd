extends RefCounted
## Worker payload for one checkpoint. A resident's design is much larger than
## its moving position and needs. Compare the complete design before reusing
## its packed bytes, including for different individuals of the same species.
var _previous_designs: Dictionary = {}

func pack(values: Dictionary) -> Dictionary:
	var regions := values.duplicate()
	var bodies := {}
	var current_designs := {}
	for key: String in values:
		if not key.begins_with("r:"): continue
		var objects: Variant = values[key].get("objects")
		if not objects is Dictionary or objects.is_empty(): continue
		var records: Dictionary = objects.duplicate()
		var encoded := {}
		for id in objects:
			var record: Variant = objects[id]
			if not record is Dictionary or not record.get("blueprint") is Dictionary: continue
			var identity: Variant = record.get("identity")
			if not identity is Dictionary or not identity.get("species_id") is String: continue
			encoded[id] = _pack_design(identity.species_id, record.blueprint, current_designs)
			var remaining: Dictionary = record.duplicate()
			remaining.erase("blueprint")
			records[id] = remaining
		if not encoded.is_empty():
			var region: Dictionary = values[key].duplicate()
			region.objects = records
			regions[key] = region
			bodies[key] = encoded
	# Drop residents that left the bounded region cache. The worker only owns
	# bytes and its new lookup tables, never the scene or its live records.
	_previous_designs = current_designs
	return {"records": var_to_bytes(regions), "bodies": bodies}


func _pack_design(species: String, design: Dictionary, current: Dictionary) -> PackedByteArray:
	var entry: Dictionary = current.get(species, _previous_designs.get(species, {}))
	if entry.is_empty() or entry.design != design:
		var bytes := var_to_bytes(design)
		entry = {"design": bytes_to_var(bytes), "bytes": bytes}
	current[species] = entry
	return entry.bytes


static func unpack(payload: Dictionary) -> Variant:
	var values: Variant = bytes_to_var(payload.records)
	if not values is Dictionary: return null
	for key: String in payload.bodies:
		var records: Dictionary = values[key].objects
		var encoded: Dictionary = payload.bodies[key]
		for id in encoded:
			var design: Variant = bytes_to_var(encoded[id])
			if not design is Dictionary: return null
			records[id].blueprint = design
	return values
