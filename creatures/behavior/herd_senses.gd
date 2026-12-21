extends RefCounted
## Hold the tracking modifier to walk at herd pace and read the terrain.
## The player still steers. No assistance moves them through water or cliffs.
const Space = preload("res://world/surface/gameplay_space.gd")
const Shore = preload("res://creatures/ai/shore_water_search.gd")
const RANGE := 26.0
const COLORS := {"D":Color("13343e"),"Y":Color("ffcc63"),"W":Color("fff1c8"),
	"G":Color("97ec86"),"F":Color("ff754c"),"B":Color("63dcfb"),"A":Color("239bf1")}
const SIGNS := {
	"water":["...D...","..DBD..","..DBD..",".DBBBD.","DBWBBBD","DBWBABD","DAAAABD",".DDDDD."],
	"food":["..DD.DD","..DGDGD","...DGD.","..DDDD.",".DFDFWD","DFWDFD.","DFFDD..",".DD...."],
	"rest":["....DD.", "..DDYD.",".DYYD..","DYYD..D","DYYD.DD","DYYYDDY",".DYYYYD","..DDDD."],
}
var spots := {}
var active := false
var speed := 0.0
var _review := 0.0
var _ring := 0
var _bob := 0.0
var _pixels: MultiMesh
var _bush: WeakRef
var _spring := {}
var _observer: Variant

func clear() -> void:
	active = false
	speed = 0.0
	_review = 0.0
	_ring = 0
	_observer = null
	_bush = null
	_spring.clear()
	spots.clear()
	if _pixels: _pixels.visible_instance_count = 0

func pace(actor: CharacterBody3D, leader: CharacterBody3D, speed_cap: float, dt: float, scouting: bool) -> float:
	var goal := 1.65
	if scouting: goal = 2.45
	elif is_instance_valid(leader) and not leader.is_dead:
		var gap := actor.global_position.distance_to(leader.global_position)
		var walk: float = leader.velocity.slide(actor.up_direction).length()
		goal = clampf(walk + clampf((gap-4.8)*0.20,0.0,1.3),1.2,3.8)
	if speed > speed_cap or speed <= 0.0: speed = speed_cap
	speed = lerpf(speed,minf(speed_cap,goal),1.0-exp(-10.0*dt))
	return minf(speed,speed_cap)

func update(actor: CharacterBody3D, guide: CharacterBody3D, tracks: Node3D, dt: float) -> void:
	if _pixels == null: _pixels = tracks._batch("Landmarks",3*8*7)
	active = true
	_bob += dt
	_review -= dt
	if _review <= 0.0:
		_review = 0.32
		_land(actor,&"wildlife_plant_food","food")
		_land(actor,&"wildlife_rest_site","rest")
		if is_instance_valid(guide) and is_instance_valid(guide.water_provider):
			_bank(actor,guide.water_provider)
		else: spots.erase("water")
	_paint(actor)

func _land(actor: CharacterBody3D, group: StringName, kind: String) -> void:
	var centre := actor.global_position
	var best := RANGE*RANGE
	var pick: Node3D
	for site: Node3D in actor.get_tree().get_nodes_in_group(group):
		if site.is_queued_for_deletion() or site.get_world_3d()!=actor.get_world_3d(): continue
		var distance := site.global_position.distance_squared_to(centre)
		if distance >= best: continue
		if kind=="food" and not site.has_food_available(): continue
		pick = site
		best = distance
	if not is_instance_valid(pick):
		spots.erase(kind)
		return
	if kind=="food": _bush = weakref(pick)
	spots[kind] = Space.encode(actor,pick.global_position)

func _bank(actor: CharacterBody3D, provider: Node) -> void:
	if not _spring.is_empty():
		var bank := Space.resolve(actor,_spring.bank)
		var water := Space.resolve(actor,_spring.water)
		if bank.distance_to(actor.global_position) < RANGE and Shore.valid_source(actor,provider,{"bank":bank,"water":water}):
			return
		_spring.clear()
		spots.erase("water")
	if _observer == null or Space.resolve(actor,_observer).distance_to(actor.global_position) > 4.0:
		_ring = 0
		_observer = Space.encode(actor,actor.global_position)
	var source := Shore.find_batch(actor,provider,Space.resolve(actor,_observer),_ring,{},true)
	_ring = (_ring + Shore.BATCH) % 48
	if source.is_empty() or source.bank.distance_to(actor.global_position)>RANGE: return
	_spring = {"bank":Space.encode(actor,source.bank),"water":Space.encode(actor,source.water)}
	spots.water = _spring.bank

func _paint(actor: CharacterBody3D) -> void:
	var count := 0
	var camera := actor.get_viewport().get_camera_3d()
	if camera == null or not camera.is_inside_tree():
		_pixels.visible_instance_count = 0
		return
	for kind: String in spots:
		var point := Space.resolve(actor,spots[kind])
		var distance := actor.global_position.distance_to(point)
		if distance > RANGE: continue
		var frame := camera.global_basis.orthonormalized()
		var px := clampf(distance*0.0065,0.067,0.145)
		var anchor := point + Space.up(actor,point) * ((1.85 if kind=="food" else 1.34)+0.085*sin(_bob*3.1+distance*0.1))
		var glyph: Array = SIGNS[kind]
		for y in glyph.size():
			var line: String = glyph[y]
			for x in line.length():
				var c := line[x]
				if c==".": continue
				var offset := frame*Vector3(x-3,3.5-y,0)*px
				_pixels.set_instance_transform(count,Transform3D(frame.scaled_local(Vector3(px,px,px*0.38)),anchor+offset))
				_pixels.set_instance_color(count,COLORS[c])
				count += 1
	_pixels.visible_instance_count = count

func best(actor: CharacterBody3D, family: Array[CharacterBody3D]) -> Dictionary:
	var thirst := 100.0
	var hunger := 100.0
	for a in family:
		thirst = minf(thirst,a.hydration)
		hunger = minf(hunger,a.satiety)
	var top := -INF
	var result := {}
	var camera := actor.get_viewport().get_camera_3d()
	var look := (-camera.global_basis.z if camera else -actor.global_basis.z).slide(actor.up_direction).normalized()
	for kind: String in spots:
		if kind=="food" and (_bush==null or not is_instance_valid(_bush.get_ref()) or not _bush.get_ref().has_food_available()): continue
		var offset := Space.resolve(actor,spots[kind])-actor.global_position
		var need := (85.0-thirst)/60.0 if kind=="water" else (85.0-hunger)/60.0 if kind=="food" else 0.1
		var score := 1.6*offset.normalized().dot(look) + need - offset.length()/RANGE
		if offset.length() < (2.1 if kind=="water" else 3.8): score += 4.0
		if score <= top: continue
		top = score
		result = {"kind":kind,"offset":offset,"gap":ceili(offset.length())}
	return result
