extends RefCounted
## Body-fixed addresses survive travel and new landing sites. Only this
## flight model owns observations. No link to the campaign scanner or saves.
const Cube = preload("res://world/space/cube_sphere.gd")
const RANGE := 15.0
const DURATION := 1.65
const KINDS := ["BLOOM","VENT","HARP","FROST","SAIL","TIDE"]
const CORE := 3.8
const WINGS := 11.6
const HEIGHT := 20.0
var total := 0
var records := {}
var target := ""
var muted := ""
var progress := 0.0
var echo := 0.0
var last := ""
var _reading := ""

static func populate(field: RefCounted, body: Dictionary) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(body.id + "/expedition")
	var r: float = body.radius
	var kind := int(body.climate)
	var bearing := rng.randf_range(-1.28,1.28)
	var nearby := Vector3(-17.2,r,-46.0).normalized()
	var inland := Vector3.UP.rotated(Vector3.LEFT,rng.randf_range(650,1160)/r).rotated(Vector3.UP,bearing)
	var far := Vector3.ZERO
	# The third stop crosses the equator. Seek a reef on wet planets.
	for i in 48:
		far = Vector3.UP.rotated(Vector3.LEFT,rng.randf_range(1.69,2.77)).rotated(Vector3.UP,rng.randf_range(-PI,PI))
		if field.dry or field.value(far)<0.461: break
	var other := posmod(kind+1+rng.randi_range(0,2),5)
	if other==kind: other=(other+1)%5
	var types := [kind,other,5 if field.water(far) else (other+1)%5]
	if types[2] in [kind,other]:
		for i in 5:
			if i not in [kind,other]:
				types[2]=i
				break
	for d: Vector3 in [nearby,inland,far]:
		var index := list.size()
		var landing := (d*r+Cube.frame(d).z*18.0).normalized()
		list.append({"id":body.id+"/%d" % index,"kind":KINDS[types[index]],"up":d,
			"base":field.point(d),"landing":landing,"variant":rng.randf_range(0.0,1.0)})
	return list

static func location(m: RefCounted) -> Vector3:
	if m.mode=="walk": return m.walk.up
	return (m.pos-m.worlds[m.local].center).normalized()

static func distance(w: Dictionary, up: Vector3, site: Dictionary) -> float:
	return w.radius*up.angle_to(site.up)

func tracked(w: Dictionary) -> Dictionary:
	if target!="":
		for item: Dictionary in w.field.sites:
			if item.id==target: return item
	return {}

func nearest(w: Dictionary, up: Vector3, unknown := false) -> Dictionary:
	var shortest := INF
	var result := {}
	for item: Dictionary in w.field.sites:
		if unknown and records.has(item.id): continue
		var gap := up.distance_squared_to(item.up)
		if gap<shortest:
			shortest=gap
			result=item
	return result

func in_reach(m: RefCounted) -> Dictionary:
	if m.mode!="walk": return {}
	var w: Dictionary = m.worlds[m.local]
	var item := nearest(w,m.walk.up,true)
	if item.is_empty() or distance(w,m.walk.up,item)>RANGE: return {}
	return item

func ping(m: RefCounted) -> void:
	if m.mode not in ["pad","walk","pilot"] or not m.near_port() or not in_reach(m).is_empty(): return
	var w: Dictionary = m.worlds[m.local]
	if not tracked(w).is_empty():
		target=""
		muted=w.id
		return
	var item := nearest(w,location(m),true)
	if item.is_empty(): item=nearest(w,location(m))
	muted=""
	target=item.id

func reset_reading() -> void:
	progress=0.0
	_reading=""

func step(m: RefCounted, dt: float, down: bool) -> bool:
	echo=maxf(0,echo-dt)
	if m.mode!="walk": echo=0
	var item := in_reach(m) if down else {}
	if item.is_empty():
		reset_reading()
		return false
	if _reading!=item.id:
		reset_reading()
		_reading=item.id
	progress=minf(1.0,progress+dt/DURATION)
	if progress<0.99999: return false
	records[item.id]=true
	last=item.id
	if target==last: target=""
	echo=4.2
	reset_reading()
	return true

func count(w: Dictionary) -> int:
	var found := 0
	for item: Dictionary in w.field.sites:
		if records.has(item.id): found+=1
	return found
