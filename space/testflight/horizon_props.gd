extends Node3D
## Cheap silhouettes beyond the detailed forest. A body-fixed tile cache
## adds a few columns per tick, keeping the previous view while flying.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Layout = preload("res://space/testflight/landing_clearance.gd")
const Horizon = preload("res://space/testflight/horizon.gdshader")
const SIDE := 9
const REACH := 6
var field: RefCounted
var climate: int
var shader := ShaderMaterial.new()
var _rng:=RandomNumberGenerator.new()
var _tiles: Dictionary={}
var _todo: Array[Vector2i]=[]
var _origin:=Vector2i.ZERO
var _face:=-1
var _proxies: Array[Mesh]=[]

func setup(body: Dictionary, colors: Array) -> void:
	field=body.field
	climate=body.climate
	shader.shader=Horizon
	shader.set_shader_parameter("mist",Color(colors[6]))
	for kind in range(1,4):
		var b:=Batch.new()
		if kind==1:
			var tone:=Color(colors[4])
			b.block(Vector3(0,-1.3,0),Vector3(1.0,9.,1.0),Color("674936"))
			b.block(Vector3(0,3.55,0),Vector3(4.4,4.,4.4),tone)
			b.block(Vector3(0,6.1,0),Vector3(2.4,1.48,2.4),tone.lerp(Color(colors[3]),.38))
		elif kind==2:
			b.block(Vector3(0,-.8,0),Vector3(2.25,5.1,2.5),Color(colors[4]).lerp(Color("64545c"),.48))
		else:
			b.block(Vector3(0,.35,0),Vector3(1.04,5.8,1.04),Color(colors[6]))
		var item:=b.bake(self)
		_proxies.append(item.mesh)
		item.free()

func update(focus: Vector3, high: bool) -> void:
	var r: float=field.radius
	var loc:=Cube.from_direction("",[focus.x,focus.y,focus.z])
	var origin:=Vector2i(floori(loc.u*r/Layout.STEP/SIDE),floori(loc.v*r/Layout.STEP/SIDE))
	shader.set_shader_parameter("focus",global_position+focus*r)
	shader.set_shader_parameter("near_limit",0.0 if high else 132.0)
	if _face!=loc.face or origin!=_origin:
		for key: Vector2i in _tiles.keys():
			if _face!=loc.face or key.distance_squared_to(origin)>REACH*REACH+9:
				_tiles[key].queue_free()
				_tiles.erase(key)
		_origin=origin
		_face=loc.face
		_todo.clear()
		for y in range(-REACH,REACH+1):
			for x in range(-REACH,REACH+1):
				var tile:=Vector2i(x,y)+origin
				if x*x+y*y<=REACH*REACH+1 and not _tiles.has(tile):
					_todo.append(tile)
		_todo.sort_custom(func(a:Vector2i,b:Vector2i):return a.distance_squared_to(_origin)>b.distance_squared_to(_origin))
	for j in mini(3,_todo.size()):
		_fill(_todo.pop_back(),r)

func _fill(tile: Vector2i, r: float) -> void:
	var group:=Node3D.new()
	add_child(group)
	_tiles[tile]=group
	var spots: Array=[[],[],[]]
	for j in SIDE:
		for i in SIDE:
			var x:=tile.x*SIDE+i
			var y:=tile.y*SIDE+j
			_rng.seed=hash(Vector4i(x,y,_face,field.seed))
			var chance:=_rng.randf()
			if chance>0.53: continue
			var d:=Cube.vector(Cube.direction(_face,(x+_rng.randf_range(-.4,.4))*Layout.STEP/r,
				(y+_rng.randf_range(-.4,.4))*Layout.STEP/r))
			if field.reserved(d): continue
			var v: float=field.value(d)
			var kind:=Layout.large_kind(field.dry,climate,v,chance,30.0)
			if kind<0 or kind>3: continue
			var s:=_rng.randf_range(.64,1.43)
			if kind==2 and chance>.32: s*=.58
			var frame:=Cube.frame(d).rotated(d,_rng.randf()*TAU).scaled(Vector3.ONE*s)
			spots[maxi(0,kind-1)].append(Transform3D(frame,d*(r+field.height(d,v)-.23*s)))
	for i in spots.size():
		if spots[i].is_empty(): continue
		var draw:=MultiMeshInstance3D.new()
		var stream:=MultiMesh.new()
		stream.transform_format=MultiMesh.TRANSFORM_3D
		stream.mesh=_proxies[i]
		stream.instance_count=spots[i].size()
		for n in spots[i].size(): stream.set_instance_transform(n,spots[i][n])
		draw.multimesh=stream
		draw.material_override=shader
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(draw)
