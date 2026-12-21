extends Node3D
## Footfalls in the streamed world, never waypoints made from a future plan.
## One terrain-relative batch for prints and one for brief moving particles.
signal observed(animal: CharacterBody3D, kind: String)
const Cube = preload("res://world/space/cube_sphere.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const LIMIT := 144
const LIFE := 39.0
const STEP := 0.145
const BUDGET := 4
const SIZES := [Vector3(0.119,0.021,0.246), Vector3(0.10,0.02,0.085), Vector3(0.21,0.023,0.16)]
var marks: Array[Dictionary] = []
var nearby: Array[CharacterBody3D] = []
var _feet := {}
var _puffs: Array[Dictionary] = []
var _gestures := {}
var _ink: MultiMesh
var _air: MultiMesh
var _origin: Array = []
var _actor: CharacterBody3D
var _rings: Array[Dictionary] = []
var _weather: Node
var rain := 0.0
var _fade_clock := 0.0
var _clock := 0.0
var _cursor := 0
var _serial := 0
var _left := 0.0
var _dirty := true
var _focus := ""
var _lit := false
var _site := Vector3.INF
var _tint := Color.WHITE
var _long := false
var _drawn := 0

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_ink = _batch("Impressions", LIMIT * 5)
	_air = _batch("Wake", 256)

func _batch(label: String, count: int) -> MultiMesh:
	var holder := MultiMeshInstance3D.new()
	holder.name = label
	holder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cube := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cube.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = cube
	batch.instance_count = count
	batch.visible_instance_count = 0
	holder.multimesh = batch
	add_child(holder)
	return batch

func reset() -> void:
	_feet.clear()
	nearby.clear()
	marks.clear()
	_puffs.clear()
	_gestures.clear()
	_rings.clear()
	_actor = null
	_fade_clock = 0.0
	rain = 0.0
	_origin.clear()
	_site = Vector3.INF
	_clock = 0.0
	_left = 0.0
	_cursor = 0
	if _ink: _ink.visible_instance_count = 0
	if _air: _air.visible_instance_count = 0
	_dirty = true

func _rebase(actor: CharacterBody3D) -> void:
	var surface := Space.adapter(actor)
	if surface == null: return
	var origin: Array = surface.terrain.origin
	if origin == _origin: return
	if not _origin.is_empty():
		var shift := Cube.local_position(_origin, origin)
		for p in marks: p.at += shift
		for p in _puffs: p.at += shift
		for p in _rings: p.at += shift
		for p: Dictionary in _feet.values(): p.at += shift
		if _site.is_finite(): _site += shift
		_dirty = true
	_origin = origin.duplicate()

func focus(enabled: bool, group: String, lasting: bool) -> void:
	if enabled != _lit or group != _focus or lasting != _long: _dirty = true
	_lit = enabled
	_focus = group
	_long = lasting

func flag(position_in_world: Vector3, color := Color("ffe497")) -> void:
	_site = position_in_world
	_tint = color

func advance(actor: CharacterBody3D, dt: float) -> void:
	_actor = actor
	_rebase(actor)
	_clock += dt
	_fade_clock += dt * (1.0+rain*2.35)
	_left -= dt
	if _left <= 0.0:
		_left = STEP
		_sample(actor)
		_dirty = true
	if _dirty:
		_paint(actor)
		_dirty = false
	_drift(actor)

static func live(animal: Variant, actor: CharacterBody3D) -> bool:
	return is_instance_valid(animal) and animal.is_inside_tree() and not animal.is_queued_for_deletion() \
		and animal.is_physics_processing() and animal.get_world_3d() == actor.get_world_3d() and not animal.is_dead

func _sample(actor: CharacterBody3D) -> void:
	nearby.clear()
	if not is_instance_valid(_weather): _weather = get_tree().get_first_node_in_group(&"campaign_weather")
	if is_instance_valid(_weather):
		var data: Dictionary = _weather.snapshot()
		rain = 0.0 if data.get("preview",false) else clampf(data.get("precipitation",0.0),0.0,1.0)
	var current := {}
	var gestures := {}
	var centre := actor.global_position
	while not marks.is_empty() and _fade_clock - marks[0].born > (LIFE * 1.5 if _long else LIFE): marks.pop_front()
	# Only actors in the local streaming budget. Older tracks can outlive
	# their maker. Neither the batch nor a footprint keeps a node alive.
	for node in get_tree().get_nodes_in_group(&"wildlife"):
		if not node is CharacterBody3D or not node.has_method("_keep_together") or not live(node,actor): continue
		if not node.mouthful.is_connected(_mouthful): node.mouthful.connect(_mouthful)
		if (node._play_session != null or node.company.action == "shake") and centre.distance_squared_to(node.global_position) < 27.0 * 27.0:
			_contact(node,gestures)
		if node.route == null and node.ecological_role != "predator": continue
		if centre.distance_squared_to(node.global_position) > 62.0 * 62.0: continue
		nearby.append(node)
		var id: int = node.get_instance_id()
		current[id] = _feet.get(id, {"at":node.global_position,"side":1.0})
	_gestures = gestures
	_feet = current
	if nearby.is_empty(): return
	var tested := 0
	for i in nearby.size():
		var a := nearby[_cursor % nearby.size()]
		_cursor += 1
		var state: Dictionary = _feet[a.get_instance_id()]
		var offset: Vector3 = a.global_position - state.at
		var distance := offset.slide(a.up_direction).length()
		if offset.length_squared() > 16.0 or a.walk != null:
			state.at = a.global_position
			continue
		if distance < (1.05 if a.wild_rank == "young" else 1.42): continue
		state.at = a.global_position
		if centre.distance_squared_to(a.global_position) > 43.0 * 43.0: continue
		var frame := Cube.frame(a.up_direction, offset)
		var point: Vector3 = state.at + frame.x * 0.22 * state.side
		var hit := Space.floor_hit(a, point, 0.56, 0.76)
		tested += 1
		if not hit.is_empty() and hit.normal.dot(a.up_direction) > 0.79 \
				and absf((point - hit.position).dot(a.up_direction)) < 0.43 and Space.dry(a,hit.position,0.02):
			state.side = -state.side
			_record(a, hit.position, Cube.frame(hit.normal,offset))
		if tested == BUDGET: break

func _record(a: CharacterBody3D, foot: Vector3, frame: Basis) -> void:
	_serial += 1
	var predator: bool = a.ecological_role == "predator"
	var young: bool = a.wild_rank == "young"
	var alarm: bool = a._intent in ["flee","hunt","chase"]
	marks.append({"at":foot,"frame":frame,"group":"" if predator else a.colony_id,"predator":predator,
		"young":young,"alarm":alarm,"born":_fade_clock,"id":_serial,"split":posmod(a.species_seed,2)==1})
	if marks.size() > LIMIT: marks.pop_front()
	if rain < 0.4 and (alarm or a._formation in ["lead","trot"]):
		burst(foot,frame,Color("d9b677") if alarm else Color("b8ad6e"),0.6 if alarm else 0.34)

func scent(actor: CharacterBody3D, group: String = "") -> Dictionary:
	var nearest := {}
	var limit := 3.8*3.8
	for i in range(marks.size()-1,-1,-1):
		var p := marks[i]
		if p.predator or p.group.is_empty() or (group and group != p.group): continue
		var distance := actor.global_position.distance_squared_to(p.at)
		if distance < limit:
			nearest = p
			limit = distance
	return nearest

func _paint(actor: CharacterBody3D) -> void:
	_drawn = 0
	var limit := 34.0 if _lit else 17.0
	for p in marks:
		var age: float = (_fade_clock - p.born)/(LIFE * 1.5 if _long else LIFE)
		if actor.global_position.distance_squared_to(p.at) > limit * limit: continue
		if not _lit and age > 0.58: continue
		var lit: bool = _lit and (_focus.is_empty() or p.predator or p.group == _focus)
		var color := Color("493c32").lerp(Color("877747"),age)
		if lit:
			color = (Color("ff7456") if p.predator else Color("ffe279") if p.alarm else Color("7de6bd") if p.young else Color("f9ce87"))
			color = color.lerp(Color("696342"), age * 0.9)
		var scale_factor := (0.72 if p.young else 1.0) * (1.18 if lit else 0.92) * (1.0 - 0.38*smoothstep(0.62,1.0,age))
		var frame: Basis = p.frame
		var xf := Transform3D(frame.scaled_local(Vector3.ONE*scale_factor),p.at+frame.y*(0.052 if lit else 0.016))
		if p.predator:
			_tile(xf,Vector3(0,0,0.067),SIZES[2],0.0,color)
			for k in 4:
				_tile(xf,Vector3((k-1.5)*0.084,0,-0.096+0.055*absf(k-1.5)),SIZES[1]*0.79,(1.5-k)*0.20,color)
		else:
			for side: int in [-1,1]:
				_tile(xf,Vector3(0.085*side,0,0),SIZES[0],side*(0.128 if p.split else -0.12),color)
				if p.split: _tile(xf,Vector3(0.089*side,0,0.201),SIZES[1],0,color.darkened(0.12))
	_ink.visible_instance_count = _drawn

func _tile(xf: Transform3D, offset: Vector3, size: Vector3, yaw: float, color: Color) -> void:
	_ink.set_instance_transform(_drawn, xf * Transform3D(Basis(Vector3.UP,yaw).scaled_local(size),offset))
	_ink.set_instance_color(_drawn,color)
	_drawn += 1

# One small burst on each stroke, using the existing local particle pool.
# This includes nest families without ever creating false herd footprints.
func _contact(animal: CharacterBody3D, current: Dictionary) -> void:
	if not is_instance_valid(animal._preview) or not animal.is_on_floor(): return
	var contact: Dictionary = animal._preview.wildlife_contact()
	if contact.is_empty(): return
	var id := animal.get_instance_id()
	current[id] = contact.side
	if _gestures.get(id,INF) == contact.side: return
	var size := clampf(animal._preview.scale.y,0.44,1.08)
	var frame := Cube.frame(animal.up_direction,-animal._visual_root.global_basis.z)
	burst(contact.at,frame,Color("d3b078") if contact.side == 0.0 else Color("bcefff"),size)
	_puffs.back()["gesture"] = contact.side


func burst(at: Vector3, frame: Basis, tint: Color, strength: float = 1.0) -> void:
	if _puffs.size() >= 18: _puffs.pop_front()
	_puffs.append({"at":at,"frame":frame,"tint":tint,"scale":strength,"born":_clock})

func _drift(actor: CharacterBody3D) -> void:
	if not _lit and _puffs.is_empty() and _rings.is_empty() and not _site.is_finite() and _air.visible_instance_count == 0: return
	var count := 0
	for i in range(_puffs.size()-1,-1,-1):
		var p := _puffs[i]
		var t: float = (_clock-p.born)/0.67
		if t >= 1.0:
			_puffs.remove_at(i)
			continue
		var gesture := p.has("gesture")
		if actor.global_position.distance_squared_to(p.at) > (27*27 if gesture else 20*20): continue
		for k in 6:
			var dir := Vector3.RIGHT.rotated(Vector3.UP,2.4*k+p.born)
			var offset := dir * (0.14 + t*(0.86 if k%2 else 0.53)) + Vector3.UP * (0.09+sin(t*PI)*(0.4+0.084*k))
			var width: float = (1.0-t)*0.11*p.scale
			if gesture:
				if p.gesture == 0.0:
					offset = Vector3(dir.x*0.26*t,0.038+(0.74+0.12*k)*t*(1.0-t),t*(0.34+0.12*k))
					width *= 0.67
				else:
					offset = Vector3(p.gesture*t*(0.62+0.15*k),(1.4+0.19*k)*t-3.1*t*t,dir.z*0.53*t)
					width *= 0.47
			var point: Vector3 = p.at + p.frame*offset*p.scale
			_air.set_instance_transform(count,Transform3D(p.frame.rotated(dir,k+t*4.0).scaled_local(Vector3.ONE*width),point))
			_air.set_instance_color(count,p.tint)
			count += 1
	if _site.is_finite():
		var f := Space.frame(actor,_site)
		for i in 16:
			var a := i*TAU/16.0
			var point := _site + f * Vector3(cos(a),0.19+0.06*sin(4.0*a+4.0*_clock),sin(a))*1.12
			var basis := f * Basis(Vector3.UP,-a)
			_air.set_instance_transform(count,Transform3D(basis.scaled_local(Vector3(0.06,0.063,0.22)),point))
			_air.set_instance_color(count,_tint)
			count += 1
	# Six drinks, two travelling ripples per sip. Even in deep shadow the
	# segments catch the sky. Each fades by contracting into the surface.
	for i in range(_rings.size()-1,-1,-1):
		var ring := _rings[i]
		var t: float = (_clock-ring.born)/1.44
		if t >= 1.0:
			_rings.remove_at(i)
			continue
		var frame: Basis = ring.frame
		for j in 16:
			var u := t if j<8 else t-0.18
			if u < 0.0: continue
			var a: float = j*TAU/8.0+ring.born
			var radius := 0.105 + u*0.79
			var point: Vector3 = ring.at + frame * Vector3(cos(a)*radius,0.038,sin(a)*radius)
			var axes := frame * Basis(Vector3.UP,-a)
			var strip := Vector3((1.0-t)*0.065,0.021,radius*(1.0-t)*0.72)
			_air.set_instance_transform(count,Transform3D(axes.scaled_local(strip),point))
			_air.set_instance_color(count, Color("bdf8ff") if j<8 else Color("75e3ef"))
			count += 1
	# A handful of moving pollen grains make the direction legible in
	# thick grass. The actual footprints remain flush with the ground.
	if _lit and not marks.is_empty():
		var shown := 0
		for i in range(marks.size()-1,-1,-1):
			var p := marks[i]
			if _focus and _focus != p.group and not p.predator: continue
			if actor.global_position.distance_squared_to(p.at) > 22*22: continue
			var u := fposmod(_clock*0.87-p.id*0.13,1.0)
			var grain: Vector3 = p.at+p.frame*Vector3(0,0.11+sin(PI*u)*0.32,-u*0.46)
			var side := 0.065*sin(PI*u)+0.001
			_air.set_instance_transform(count,Transform3D(p.frame.scaled_local(Vector3.ONE*side),grain))
			_air.set_instance_color(count,Color("ff8563") if p.predator else Color("c3ffe4") if p.young else Color("ffe49a"))
			shown += 1
			count += 1
			if shown >= 23: break
	_air.visible_instance_count = count

func _mouthful(a: CharacterBody3D, kind: String, point: Vector3) -> void:
	if not is_instance_valid(_actor) or not visible or not live(a,_actor): return
	if _actor.global_position.distance_squared_to(point)>24*24: return
	_rebase(_actor)
	if kind == "water":
		if _rings.size() == 6: _rings.pop_front()
		_rings.append({"at":point,"born":_clock,"frame":Space.frame(_actor,point)})
		burst(point,Space.frame(_actor,point),Color("c5f8ff"),0.45)
	else:
		var tip := point.lerp(a.global_position,0.35) + a.up_direction*(0.62 if a.wild_rank=="young" else 0.9)
		burst(tip,a.global_basis,Color("bfd76a"),0.56)
	observed.emit(a,kind)
