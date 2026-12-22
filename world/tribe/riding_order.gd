extends RefCounted
## A village journey, never a second domestic animal or an inventory item.
## Only radial positions and stable identities cross the save boundary.
const Home = preload("res://world/home_group/home_group_state.gd")
const D1 = preload("res://world/fauna/domestication/domestication_contract.gd")
const Plow = preload("res://world/tribe/field_plow_model.gd")
const SCHEMA := 1
const FIELD := "saddle_trip"
const KIND := "ride"
const RADIUS := 18.0
const UP_TIME := 1.18
const DOWN_TIME := 0.94

static func trip(data: Dictionary) -> Dictionary:
	return data.get(FIELD, {}) if data.get(FIELD) is Dictionary else {}

# A newer journey must block fallback to an older village, even when its
# remaining fields are unknown. Malformed current saves still use validation.
static func unsupported(data: Dictionary) -> bool:
	var version: Variant = trip(data).get("schema")
	return (version is int or version is float) and version > SCHEMA

static func owns(data: Dictionary, id: String) -> bool:
	var job := trip(data)
	return not job.is_empty() and id in [job.resident_id,job.animal_id]

static func available(data: Dictionary, resident: Dictionary, animal: Dictionary, traits: Dictionary) -> String:
	if resident.is_empty() or resident.get("order") != "wait" or not Plow._free(resident,data,true) or Plow.Binding.bound(data,resident.id):
		return "RIDE_RESIDENT"
	if minf(float(resident.get("hunger",0)), float(resident.get("hydration",0))) < 20.0: return "RIDE_NEEDS"
	if not eligible(data,animal,traits): return "RIDE_MOUNT"
	if animal.health < 50.0: return "RIDE_REST"
	if animal.order == "home" or (animal.order == "follow" and animal.handler_id != resident.id) or Plow.Binding.animal_bound(data,animal.object_id):
		return "RIDE_RESERVED"
	return ""

static func eligible(data: Dictionary, animal: Dictionary, traits: Dictionary) -> bool:
	return animal.get("status") == "tamed" and animal.get("body_id") == data.body_id \
		and animal.get("owner_faction_id") == data.faction_id and animal.get("species_id") != data.species_id \
		and animal.get("pending",{}).is_empty() and D1.validate(traits).is_empty() and "riding" in traits.roles

static func start(data: Dictionary, member: Dictionary, animal_id: String, target: Dictionary, flank: Dictionary) -> void:
	member.merge({"order":KIND, "destination":target.duplicate(), "stage":"outbound", "task":"", "blocked":false, "work":0.0},true)
	data[FIELD] = {"schema":SCHEMA,"resident_id":member.id,"animal_id":animal_id,
		"phase":"approach","elapsed":0.0,"flank":flank.duplicate(),"stop":false}

static func enter(job: Dictionary, phase: String) -> void:
	job.phase = phase
	job.elapsed = 0.0

static func finish(data: Dictionary) -> void:
	var job := trip(data)
	if job.is_empty(): return
	var member := Plow.member(data,job.resident_id)
	if not member.is_empty() and member.order == KIND:
		member.merge({"order":"wait","destination":member.position.duplicate(),"blocked":false},true)
	data.erase(FIELD)

static func validate(data: Dictionary, body: Dictionary) -> String:
	var riders: Array = data.members.filter(func(m: Dictionary) -> bool: return m.order == KIND)
	if not data.has(FIELD):
		return "" if riders.is_empty() else "Reitauftrag ohne Tier."
	var job := trip(data)
	if job.size()!=7 or not D1.integer(job.get("schema"),SCHEMA,SCHEMA) or not data.anchor is Dictionary or riders.size()!=1 \
			or job.get("resident_id")!=riders[0].id or not Plow.D2.identity(job.get("animal_id")) \
			or job.get("phase") not in ["approach","mount","travel","dismount"] or not job.get("stop") is bool:
		return "Ungültige Reitreise."
	var limit := UP_TIME if job.phase == "mount" else DOWN_TIME if job.phase == "dismount" else 0.0
	var member: Dictionary = riders[0]
	if not Plow.D2.number(job.get("elapsed"),0,limit) or member.stage!="outbound" or member.get("task","")!="" \
			or member.work!=0 or not Home.local_place(job.get("flank"),data.anchor) or not Home.local_place(member.destination,data.anchor,RADIUS+0.01):
		return "Ungültiger Reitweg."
	var idle := member.duplicate()
	idle.order = "wait"
	if not Plow._free(idle,data,true) or Plow.Binding.bound(data,member.id) or Plow.Binding.animal_bound(data,job.animal_id):
		return "Reiter oder Tier ist doppelt belegt."
	if body.is_empty(): return ""
	var animal := Plow._animal(data,body,job.animal_id)
	if not eligible(data,animal,Plow._traits(body,job.animal_id)) or animal.get("object_id")!=job.animal_id \
			or not (animal.order=="wait" or (animal.order=="follow" and animal.handler_id==member.id)) \
			or Plow._reserved(body,data,member.id,job.animal_id) or not Home.local_place(animal.get("position"),data.anchor):
		return "Reittier fehlt oder ist anderweitig gebunden."
	var separation := Home.distance(job.flank,animal.position)
	if separation>2.5 or separation<(0.5 if job.phase=="travel" else 0.92) or (job.phase=="mount" and Home.distance(member.position,job.flank)>0.25) \
			or (job.phase in ["travel","dismount"] and Home.distance(member.position,animal.position)>0.42):
		return "Reiter und Tier sind getrennt."
	for site: Dictionary in body.get("settlements",{}).get("entries",{}).values():
		var other: Dictionary = site.get("village",{})
		if other.get("id")!=data.id and not trip(other).is_empty(): return "Eine weitere Reitreise ist aktiv."
	return ""
