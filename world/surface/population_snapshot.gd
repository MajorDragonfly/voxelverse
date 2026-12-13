extends RefCounted
## Worker payload for one checkpoint. A resident's design is much larger than
## its moving position and needs. Compare the complete design before reusing
## its packed bytes, including for different individuals of the same species.
# Only the completed writer supplies these detached templates.
var previous_designs: Dictionary = {}

func pack(values: Dictionary) -> Dictionary:
	if previous_designs.is_empty():
		return {"records": var_to_bytes(values), "bodies": {}}
	var regions := values.duplicate()
	var bodies := {}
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
			var previous: Dictionary = previous_designs.get(identity.species_id, {})
			if previous.is_empty() or previous.design != record.blueprint: continue
			encoded[id] = previous.bytes
			var remaining: Dictionary = record.duplicate()
			remaining.erase("blueprint")
			records[id] = remaining
		if not encoded.is_empty():
			var region: Dictionary = values[key].duplicate()
			region.objects = records
			regions[key] = region
			bodies[key] = encoded
	return {"records": var_to_bytes(regions), "bodies": bodies}


# Learn one template per species from the actual detached checkpoint. This
# also warms the first save without decoding any blueprints on the game thread.
static func remember_region(region: Dictionary, encoded: Dictionary, next: Dictionary) -> void:
	var objects: Variant = region.get("objects")
	if not objects is Dictionary: return
	for id in objects:
		var record: Variant = objects[id]
		if not record is Dictionary or not record.get("blueprint") is Dictionary: continue
		var identity: Variant = record.get("identity")
		if not identity is Dictionary or not identity.get("species_id") is String: continue
		if next.has(identity.species_id): continue
		var bytes: PackedByteArray = encoded[id] if encoded.has(id) else var_to_bytes(record.blueprint)
		next[identity.species_id] = {"design": record.blueprint, "bytes": bytes}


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
