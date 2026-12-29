extends SceneTree
const Neighbor = preload("res://world/tribe/neighbors/neighbor_state.gd")
const Simulation = preload("res://world/tribe/village_simulation.gd")
const Tribe = preload("res://world/tribe/tribe_state.gd")
var failures: Array[String] = []
var checks: int = 0

class StepProbe extends Node:
	var shut := false
	var probes := 0
	func safe_step(_actor: CharacterBody3D, direction: Vector3, distance: float) -> bool:
		probes += 1
		return not shut and direction.dot(Vector3.RIGHT) > 0.9 and distance <= 1.2

func _courier_detour() -> void:
	var nav := preload("res://world/tribe/village_navigation.gd").new()
	var probe := StepProbe.new()
	var actor := CharacterBody3D.new()
	root.add_child(actor)
	nav.home = probe
	# The shortest path leads into a bush. A second branch has a safe
	# first step. The disconnected point nearer the goal cannot be used.
	var points := [Vector3.ZERO, Vector3.FORWARD, Vector3.FORWARD * 2.0,
		Vector3.RIGHT, Vector3(0.5,0,-1), Vector3(0.25,0,-1.5), Vector3(0.7,0,-0.8)]
	for i in points.size(): nav.graph.add_point(i, points[i])
	for pair in [[0,1],[1,2],[0,3],[3,4],[4,5],[5,2]]: nav.graph.connect_points(pair[0],pair[1])
	var old_path := PackedVector3Array([points[1], points[2]])
	var detour := nav.courier_detour(actor, points[2], old_path)
	_expect(detour == PackedVector3Array([points[3],points[4],points[5],points[2]]), "Courier did not take the safe side branch")
	_expect(actor.global_position == Vector3.ZERO and nav.graph.get_id_path(0,2) == PackedInt64Array([0,1,2]) and old_path.size() == 2, "Detour moved actor or altered shared path")
	probe.shut = true
	_expect(nav.courier_detour(actor, points[2], old_path).is_empty() and probe.probes == 2, "Closed route bypassed collision check")
	probe.shut = false
	# On the saved spherical route the nearest sample can only reach the
	# obstructed step. A reachable side sample still leads to the destination.
	nav.graph.disconnect_points(0,3)
	nav.graph.connect_points(1,3)
	_expect(nav.courier_detour(actor, points[2], old_path) == detour, "Lost safe side step beside a blocked exit")
	nav.graph.disconnect_points(4,5)
	_expect(nav.courier_detour(actor, points[2], old_path).is_empty(), "Dead end led courier back into obstruction")
	actor.free()
	probe.free()

func _initialize() -> void:
	call_deferred("_verify" if "--verify" in OS.get_cmdline_user_args() else "_run")

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message)

func _trade_preview(fixture: Dictionary) -> void:
	var village: Dictionary = fixture.village.duplicate(true)
	var data: Dictionary = fixture.data.duplicate(true)
	var a: Dictionary = village.members[0]
	var b: Dictionary = village.members[1]
	var c: Dictionary = village.members[2]
	for resident: Dictionary in village.members:
		resident.order = "wait"
		resident.paused_order = ""
		resident.position = village.anchor.duplicate()
	var before := {"village": village.duplicate(true), "neighbor": data.duplicate(true)}
	_expect(Neighbor.Barter.courier_id(data, village, [c.id, a.id]) == c.id, "Lost player's preferred trader")
	_expect(Neighbor.Barter.courier_id(data, village, []) == a.id, "No stable default trader")
	_expect(data == before.neighbor and village == before.village, "Picking a candidate modified the simulation")
	a.paused_order = "wood"
	b.position = Tribe.Home.vector_array(fixture.center)
	_expect(Neighbor.Barter.courier_id(data, village, [a.id, b.id]) == c.id, "Stole a job or offered remote pickup")
	for key: String in ["cargo", "construction_id", "care_pen_id", "workplace_id"]:
		c[key] = "reserved"
		_expect(Neighbor.Barter.courier_id(data, village, []).is_empty(), "Offered a bound resident: " + key)
		c[key] = ""
	c.blocked = true
	_expect(Neighbor.Barter.courier_id(data, village, []).is_empty(), "Offered an obstructed trader")
	c.blocked = false
	var available: Dictionary = village.stock.duplicate()
	for kind: String in ["wood", "food"]:
		village.stock[kind] = 0 if kind == "wood" else 48
		var problem := Neighbor.Barter.stock_problem(data, village, false)
		var rejected := Neighbor.Barter.begin(data, village, [c.id])
		_expect(not rejected.ok and rejected.code == problem and not problem.is_empty(), "Stock advice diverged from trade: " + kind)
		_expect(not data.has("barter") and c.cargo == "", "Rejected trade created cargo")
		village.stock = available.duplicate()
	_expect(Neighbor.Barter.stock_problem(data, village, false).is_empty() and Neighbor.Barter.begin(data, village, [c.id]).ok, "Stock advice blocked a real departure")
	a.paused_order = ""
	c.order = "wait"
	_expect(Neighbor.Barter.courier_id(data, village, [a.id]) == c.id and c.cargo == "wood", "Lost the actual stopped trader")
	village.id = "different"
	_expect(Neighbor.Barter.courier_id(data, village, []).is_empty(), "Used another village's carrier")

func _run() -> void:
	_courier_detour()
	var fixture := _friendly()
	_trade_preview(fixture)
	var campaign: Dictionary = fixture.campaign
	var body: Dictionary = campaign.bodies["15838"]
	var village: Dictionary = fixture.village
	var data: Dictionary = fixture.data
	var anchor: Array = village.anchor
	var center: Vector3 = fixture.center
	var member: Dictionary = village.members[2]
	member.position = anchor.duplicate()
	member.order = "wait"
	var before := {"data":data.duplicate(true),"village":village.duplicate(true)}
	_expect(not Neighbor.begin_trade_result(data,village,[]).ok and data == before.data and village == before.village,"Empty selection mutated stock")
	member.position = Tribe.Home.vector_array(center)
	_expect(not Neighbor.begin_trade_result(data,village,[member.id]).ok,"Remote pickup teleported wood")
	member.position = anchor.duplicate()
	member.paused_order = "wood"
	before = {"data":data.duplicate(true),"village":village.duplicate(true)}
	_expect(not Neighbor.begin_trade_result(data,village,[member.id]).ok and data == before.data and village == before.village,"Paused resource job was stolen")
	member.paused_order = "move"
	# A legitimate command upgrades the legacy neighbor only at the transaction.
	data.schema = 2
	_expect(Neighbor.validate(data,village,campaign).is_empty(),"Legacy neighbor stopped loading")
	_expect(Neighbor.begin_trade_result(data,village,[member.id]).ok and data.schema == 4 and member.paused_order == "","Legacy/paused move did not migrate on trade command")
	_expect(member.cargo == "wood" and village.stock.wood == 13 and data.stock.food == 6,"Pickup created food or lost wood")
	var planar_target: Variant = Neighbor.target(data,village,member)
	_expect(planar_target is Vector3 and planar_target.is_finite() and planar_target.distance_to(center) < 0.001,"Legacy target is not consumable by shared far simulation")
	var waiting := data.duplicate(true)
	Neighbor.work(data,village,member)
	_expect(data == waiting and member.cargo == "wood","Remote exchange succeeded")
	member.order = "wait"
	Neighbor.work(data,village,member)
	_expect(data == waiting,"Pause advanced barter")
	member.order = "stone"
	Neighbor.target(data,village,member)
	Neighbor.work(data,village,member)
	_expect(village.stock.wood == 14 and member.cargo == "" and member.order == "stone" and data.stock.food == 6,"Cancel lost cargo or replacement order")
	_expect(Neighbor.validate(data,village,campaign).is_empty(),"Cancelled ledger invalid")
	member.order = "wait"
	var cancel_data: Dictionary = data.duplicate(true)
	var cancel_village: Dictionary = village.duplicate(true)
	var cancel_member := Neighbor.resident(cancel_village, str(member.id))
	_expect(Neighbor.begin_trade_result(cancel_data,cancel_village,[member.id]).ok,"Return-control setup failed")
	_expect(Neighbor.cancel_trade_result(cancel_data,cancel_village).ok and cancel_data.barter.leg == "return_wood","Explicit return did not cancel outbound trade")
	Neighbor.work(cancel_data,cancel_village,cancel_member)
	_expect(cancel_member.cargo == "" and cancel_village.stock == village.stock and cancel_data.stock == data.stock and Neighbor.validate(cancel_data,cancel_village,campaign).is_empty(),"Explicit cancellation did not conserve stocks")
	_expect(Neighbor.begin_trade_result(cancel_data,cancel_village,[member.id]).ok,"Inbound return setup failed")
	cancel_member.position = Tribe.Home.vector_array(center)
	Neighbor.work(cancel_data,cancel_village,cancel_member)
	_expect(Neighbor.cancel_trade_result(cancel_data,cancel_village).ok and cancel_data.barter.leg == "inbound" and cancel_member.cargo == "food","Return discarded purchased cargo")
	cancel_member.position = anchor.duplicate()
	Neighbor.work(cancel_data,cancel_village,cancel_member)
	_expect(cancel_village.stock.food == village.stock.food + 1 and cancel_data.stock.food == data.stock.food - 1 and Neighbor.validate(cancel_data,cancel_village,campaign).is_empty(),"Inbound return duplicated or lost food")
	var far_data: Dictionary = data.duplicate(true)
	var far_village: Dictionary = village.duplicate(true)
	for other: Dictionary in far_village.members:
		other.order = "wait"
		other.position = anchor.duplicate()
	var far_member := Neighbor.resident(far_village, str(member.id))
	_expect(Neighbor.begin_trade_result(far_data,far_village,[member.id]).ok,"Far barter setup failed")
	var roads: Dictionary = {}
	for place: Variant in [far_village.anchor, far_data.anchor]:
		roads[Simulation.key(place)] = [far_village.anchor.duplicate(),place.duplicate()]
	var far_body := {"id":village.body_id,"tribe":far_village,"tribal_neighbor":far_data,"village_simulation":Simulation.create(village.body_id,0,roads,[],str(village.members[0].id))}
	for tick in range(80): Simulation.advance(far_body,20.0)
	_expect(far_data.barter.food_home == 1 and far_member.cargo == "" and far_data.stock.food == 5 and Neighbor.validate(far_data,far_village,campaign).is_empty(),"Actual planar far simulation failed physical exchange/return")
	_radial_roundtrip(campaign,body.home_group)
	for unit in range(6):
		_expect(Neighbor.begin_trade_result(data,village,[member.id]).ok,"Finite exchange rejected")
		_expect(Neighbor.validate(data,village,campaign).is_empty(),"Outbound save state invalid")
		member.position = Tribe.Home.vector_array(center)
		Neighbor.work(data,village,member)
		_expect(member.cargo == "food" and data.stock.food == 5-unit and data.stock.wood == unit+1,"Arrival did not exchange actual inventory")
		_expect(Neighbor.validate(data,village,campaign).is_empty(),"Inbound save state invalid")
		# Same serialization boundary as a saved module, followed by a fresh process.
		if unit == 0:
			var f := FileAccess.open("user://neighbor-barter.json",FileAccess.WRITE)
			f.store_string(JSON.stringify({"data":data,"village":village,"campaign":campaign}))
			f.close()
			var output: Array = []
			var code := OS.execute(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/neighbor_barter_contract_test.gd","--","--verify"],output,true)
			_expect(code == 0 and not str(output).contains("SCRIPT ERROR"),"Fresh-process barter continuation failed: "+str(output))
		member.position = anchor.duplicate()
		Neighbor.work(data,village,member)
		_expect(Neighbor.validate(data,village,campaign).is_empty(),"Home receipt invalid")
		var once := {"data":data.duplicate(true),"village":village.duplicate(true)}
		Neighbor.work(data,village,member)
		_expect(data == once.data and village == once.village,"Receipt was paid twice")
	before = {"data":data.duplicate(true),"village":village.duplicate(true)}
	_expect(not Neighbor.begin_trade_result(data,village,[member.id]).ok and data == before.data and village == before.village,"Exhausted stock created food")
	_expect(village.stock.food == 18 and data.stock.food == 0 and village.stock.wood == 8 and data.stock.wood == 6,"Finite barter did not conserve combined stock")
	var future := data.duplicate(true)
	future.schema = 5
	_expect(Neighbor.has_unsupported_contract(future) and not Neighbor.begin_trade_result(future,village,[member.id]).ok,"Future neighbor was overwritten")
	future = data.duplicate(true)
	future.barter.schema = 2
	_expect(Neighbor.has_unsupported_contract(future),"Future barter was not protected")
	_market_contract(campaign, data, village, member.id)
	print(JSON.stringify({"test":"neighbor_barter_contract","checks":checks,"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _verify() -> void:
	var snapshot: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://neighbor-barter.json"))
	var data: Dictionary = snapshot.data
	var village: Dictionary = snapshot.village
	var member := Neighbor.resident(village, data.barter.carrier)
	var valid := Neighbor.validate(data,village,snapshot.campaign).is_empty()
	member.position = village.anchor.duplicate()
	Neighbor.work(data,village,member)
	valid = valid and data.barter.food_home == 1 and data.stock.food == 5 and village.stock.food == 13 and Neighbor.validate(data,village,snapshot.campaign).is_empty()
	print("BARTER_RESTART_PASSED" if valid else "BARTER_RESTART_FAILED")
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if valid else 1)

func _radial_roundtrip(campaign: Dictionary, original_home: Dictionary) -> void:
	var home: Dictionary = original_home.duplicate(true)
	var center: Dictionary = Tribe.Home.Cube.from_cartesian(str(home.body_id), [0.0,50000.0,0.0],50000.0)
	center.radius = 50000.0
	home.anchor = center
	for resident: Dictionary in home.members: resident.position = center.duplicate(true)
	var village := Tribe.create(home,campaign,{"surface_address":center},{"wood":center,"stone":center,"food":center,"huts":[center,center]})
	var site: Dictionary = Tribe.Home.offset_place(center,Vector3(10,0,0))
	var data := Neighbor.create(campaign,village,site,[Tribe.Home.offset_place(site,Vector3(1,0,1)),Tribe.Home.offset_place(site,Vector3(-1,0,1))])
	for kind: String in ["wood","food"]:
		village.stock[kind] = 18
		village.deposits[kind].remaining -= 18
	var ids: Array = village.members.map(func(m: Dictionary) -> String: return m.id)
	_expect(Neighbor.begin_result(data,village,ids.slice(0,2)).ok,"Radial aid setup failed")
	for id: String in ids.slice(0,2):
		var courier := Neighbor.resident(village,id)
		for unit in range(5):
			courier.position = center.duplicate(true)
			Neighbor.work(data,village,courier)
			courier.position = site.duplicate(true)
			Neighbor.work(data,village,courier)
		courier.position = center.duplicate(true)
		Neighbor.work(data,village,courier)
	Neighbor.build(data,data.members[0].id,24.0)
	Neighbor.build(data,data.members[1].id,0.1)
	data.schema = 3
	var original: Dictionary = data.duplicate(true)
	_expect(Neighbor.validate(data,village,campaign).is_empty() and data == original,"Legacy radial3 mutated on validation")
	var courier: Dictionary = village.members[2]
	_expect(Neighbor.begin_trade_result(data,village,[courier.id]).ok and data.schema == 4 and Neighbor.target(data,village,courier) is Dictionary,"Radial barter did not preserve surface address")
	courier.position = site.duplicate(true)
	Neighbor.work(data,village,courier)
	var saved: Dictionary = JSON.parse_string(JSON.stringify({"data":data,"village":village}))
	courier = Neighbor.resident(saved.village,str(courier.id))
	courier.position = saved.village.anchor.duplicate(true)
	Neighbor.work(saved.data,saved.village,courier)
	var radial_problem: String = Neighbor.validate(saved.data,saved.village,campaign)
	if saved.data.barter.food_home != 1 or saved.data.stock.food != 5 or courier.cargo != "" or not radial_problem.is_empty():
		print("RADIAL_BARTER_DIAGNOSTIC ",JSON.stringify({"barter":saved.data.barter,"stock":saved.data.stock,"courier":courier,"problem":radial_problem}))
	_expect(saved.data.barter.food_home == 1 and saved.data.stock.food == 5 and courier.cargo == "" and radial_problem.is_empty(),"Saved radial barter lost inventory on inbound return")

## A long-running legacy save may already have exchanged all six food.
## Signing spends two of those delivered logs, never retroactively opens a pact.
func _market_contract(campaign: Dictionary, original: Dictionary, home: Dictionary, id: String) -> void:
	var data := original.duplicate(true)
	var village := home.duplicate(true)
	var carrier := Neighbor.resident(village, id)
	var before := data.duplicate(true)
	_expect(not Neighbor.Barter.signed(data) and Neighbor.market_progress(data).trips == 6 and data == before, "Reading old trades wrote an agreement")
	_expect(not Neighbor.sign_market_result(data,village,campaign,1).ok and data == before, "Early signature accepted")
	_expect(not Neighbor.begin_trade_result(data,village,[id],true).ok and data == before, "Reverse trip before signature")
	var wrong := campaign.duplicate(true)
	wrong.player_faction_id = "outsider"
	_expect(not Neighbor.sign_market_result(data,village,wrong,2).ok and data == before, "Wrong owner signed")
	_expect(Neighbor.sign_market_result(data,village,campaign,2).ok and Neighbor.Barter.signed(data), "Exhausted village could not sign")
	if not Neighbor.Barter.signed(data): return
	_expect(data.stock == {"food":0,"wood":4} and village == home and Neighbor.validate(data,village,campaign).is_empty(), "Stall used the wrong inventory")
	before = data.duplicate(true)
	_expect(not Neighbor.sign_market_result(data,village,campaign,2).ok and before == data, "Second stall payment")
	for key in ["schema","id","owner_id","signed_after","timber","food_sent","wood_home","reverse"]:
		var corrupt := data.duplicate(true)
		corrupt.barter.market[key] = {"schema":99,"id":"copy","owner_id":"stranger","signed_after":2,"timber":0,"food_sent":1,"wood_home":1,"reverse":1}[key]
		var frozen := corrupt.duplicate(true)
		_expect(not Neighbor.validate(corrupt,village,campaign).is_empty() and not Neighbor.begin_trade_result(corrupt,village,[id],true).ok and corrupt == frozen, "Invalid market accepted: " + key)
		if key == "schema": _expect(Neighbor.has_unsupported_contract(corrupt), "Future pact not protected")
	var fake := data.duplicate(true)
	fake.stock.wood += 1
	_expect(not Neighbor.validate(fake,village,campaign).is_empty(), "Timber still spendable after construction")
	var full := village.duplicate(true)
	full.stock.wood = 48
	_expect(not Neighbor.begin_trade_result(data,full,[id],true).ok and data == before, "Full warehouse accepted wood")
	_expect(Neighbor.begin_trade_result(data,village,[id],true).ok and carrier.cargo == "food", "Reverse shipment did not reserve food")
	carrier.order = "wait"
	before = data.duplicate(true)
	Neighbor.work(data,village,carrier)
	_expect(before == data and carrier.cargo == "food", "Paused carrier made a delivery")
	_expect(Neighbor.cancel_trade_result(data,village).ok and data.barter.leg == "return_food" and Neighbor.validate(data,village,campaign).is_empty(), "Food could not be recalled")
	Neighbor.work(data,village,carrier)
	_expect(village.stock == home.stock and carrier.cargo == "" and data.barter.market.food_returned == 1, "Recall duplicated food")
	for i in 4:
		_expect(Neighbor.begin_trade_result(data,village,[id],true).ok, "Finite reverse pickup was rejected")
		carrier.position = data.anchor.duplicate()
		Neighbor.work(data,village,carrier)
		_expect(Neighbor.validate(data,village,campaign).is_empty() and carrier.cargo == "wood" and data.stock.wood == 3-i, "Reverse transfer did not conserve real stock")
		_expect(Neighbor.cancel_trade_result(data,village).ok and data.barter.leg == "inbound", "Post-exchange recall lost wood")
		carrier.position = village.anchor.duplicate()
		Neighbor.work(data,village,carrier)
		before = data.duplicate(true)
		Neighbor.work(data,village,carrier)
		_expect(before == data and Neighbor.validate(data,village,campaign).is_empty() and village.stock.wood == home.stock.wood+i+1, "Wood paid twice")
	_expect(not Neighbor.begin_trade_result(data,village,[id],true).ok and data.stock == {"wood":0,"food":4}, "Empty rack produced wood")
	_expect(Neighbor.begin_trade_result(data,village,[id]).ok, "Cannot switch back to regular trade")
	carrier.position = data.anchor.duplicate()
	Neighbor.work(data,village,carrier)
	carrier.position = village.anchor.duplicate()
	Neighbor.work(data,village,carrier)
	_expect(Neighbor.validate(data,village,campaign).is_empty() and data.barter.food_home == 7 and data.stock == {"wood":1,"food":3}, "Replenished stock blocked a seventh food sale")
	# The existing far owner must deliver this same wood back, exactly once.
	for member: Dictionary in village.members:
		member.order = "wait"
		member.position = village.anchor.duplicate()
	_expect(Neighbor.begin_trade_result(data,village,[id],true).ok, "Cannot start far market trip")
	var roads: Dictionary = {}
	for place: Variant in [village.anchor, data.anchor]:
		roads[Simulation.key(place)] = [village.anchor.duplicate(), place.duplicate()]
	var body := {"id":village.body_id, "tribe":village, "tribal_neighbor":data, "village_simulation":Simulation.create(village.body_id,0,roads,[],str(village.members[0].id))}
	for tick in range(80): Simulation.advance(body,20.0)
	_expect(data.barter.market.wood_home == 5 and carrier.cargo == "" and data.stock.wood == 0 and Neighbor.validate(data,village,campaign).is_empty(), "Offscreen route did not conserve market cargo")

func _friendly() -> Dictionary:
	var campaign: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/home_group_pr20.json")).campaign
	var body: Dictionary = campaign.bodies["15838"]
	var anchor: Array = body.home_group.anchor
	var village := Tribe.create(body.home_group, campaign, {"position": anchor}, {"wood": anchor, "stone": anchor, "food": anchor, "huts": [anchor, anchor]})
	var center := Tribe.Home.vector(anchor) + Vector3(10, 0, 0)
	var data := Neighbor.create(campaign, village, center, [center + Vector3(1,0,1), center + Vector3(-1,0,1)])
	var ids: Array = village.members.map(func(m: Dictionary) -> String: return m.id)
	var untouched := data.duplicate(true)
	_expect(not Neighbor.begin_trade_result(data, village, [ids[0]]).ok and data == untouched, "Unknown neighbor traded")
	for kind: String in ["wood", "food"]:
		village.stock[kind] = 18
		village.deposits[kind].remaining -= 18
	_expect(Neighbor.begin_result(data, village, ids.slice(0,2)).ok, "Cannot prepare real aid")
	for id: String in ids.slice(0,2):
		var courier := Neighbor.resident(village, id)
		for unit in range(5):
			courier.position = anchor.duplicate()
			Neighbor.work(data, village, courier)
			courier.position = Tribe.Home.vector_array(center)
			Neighbor.work(data, village, courier)
		courier.position = anchor.duplicate()
		Neighbor.work(data, village, courier)
	Neighbor.build(data, data.members[0].id, 24.0)
	Neighbor.build(data, data.members[1].id, 0.1)
	_expect(Neighbor.validate(data,village,campaign).is_empty() and data.stock.food == 6 and data.stock.wood == 0, "Aid did not conserve actual stock")
	return {"campaign":campaign, "village":village, "data":data, "center":center}
