extends RefCounted
## The flight computer and the renderer sample the same body-fixed props.
## Never move the craft sideways to find a different site.
const Cube = preload("res://world/space/cube_sphere.gd")
const STEP := 10.6
var _rng := RandomNumberGenerator.new()
var _origin := Vector3.ZERO
var _station := Vector3.ZERO
var _field: RefCounted
var _items: Array[Vector4] = []
var _tops: Array[float] = []

# x/y/z are body-centred, w is the clearance radius for the wings.
func _add(center: Vector3, width: float, top: float) -> void:
	_items.append(Vector4(center.x,center.y,center.z,width))
	_tops.append(top)

static func large_kind(dry: bool, climate: int, v: float, chance: float, from_ship: float) -> int:
	if not dry and v<0.486: return 6 if chance<=0.042 else -1
	if chance<0.009 and from_ship>16: return 5
	if v>0.724 or v<0.518 or climate in [1,2,4] or chance>0.405:
		return 3 if chance<0.132 else 2
	return 0 if chance>0.174 else 1

func _sample(w: Dictionary, up: Vector3) -> void:
	_field=w.field
	_origin=up
	_station=w.site
	_items.clear()
	_tops.clear()
	var r: float=w.radius
	var loc:=Cube.from_direction("",[up.x,up.y,up.z])
	var u:=roundi(loc.u*r/STEP)
	var v:=roundi(loc.v*r/STEP)
	for y in range(v-7,v+8):
		for x in range(u-7,u+8):
			_rng.seed=hash(Vector4i(x,y,int(loc.face),_field.seed))
			var chance:=_rng.randf()
			if chance>0.53: continue
			var d:=Cube.vector(Cube.direction(loc.face,(x+_rng.randf_range(-0.4,0.4))*STEP/r,
				(y+_rng.randf_range(-0.4,0.4))*STEP/r))
			var gap:=d.distance_to(up)*r
			var prev:=d.distance_to(_station)*r
			if gap>30 or d.distance_to(Vector3.UP)*r<10.7 or prev<7.2: continue
			if _field.reserved(d): continue
			var value: float=_field.value(d)
			var kind:=large_kind(_field.dry,w.climate,value,chance,prev)
			if kind<0: continue
			var scale:=_rng.randf_range(0.64,1.43)
			if kind==6: scale*=0.66
			elif kind==2 and chance>0.32: scale*=0.58
			var span: float=[2.5,2.7,1.48,1.0,0.0,4.7,1.3][kind]
			var tall: float=[7.3,6.8,2.7,3.8,0.0,12.6,1.4][kind]
			_add(d*r,2.92+span*scale,_field.height(d,value)+tall*scale)
	for item: Dictionary in _field.sites:
		_add(item.up*r,_field.Expedition.WINGS,item.base.length()-r+_field.Expedition.HEIGHT)
	# Outpost lights flank the north apron.
	for sign_x in [-1,1]:
		_add(Vector3(6.6*sign_x,r,-3.6),3.1,_field.station+2.65)

func clearance(w: Dictionary, up: Vector3) -> float:
	var r: float=w.radius
	if _field!=w.field or _station!=w.site or _origin.distance_to(up)*r>15.0:
		_sample(w,up)
	var pos:=up*r
	var limit:=0.0
	for i in _items.size():
		var item:=_items[i]
		var distance:=pos.distance_to(Vector3(item.x,item.y,item.z))
		if distance>=item.w: continue
		limit=maxf(limit,_tops[i]-w.field.height(up)+0.4)
	return limit
