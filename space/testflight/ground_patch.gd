extends Node3D
## A curved patch with dense foreground samples and a long tapered skirt.
## Walking streams rows in small batches while the previous mesh stays visible.
const Batch = preload("res://space/testflight/voxel_batch.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const LandShader = preload("res://space/testflight/foothills.gdshader")
const Habitat = preload("res://space/testflight/habitat.gd")
const N := 44
const SIDE := 2*N+1
var field: RefCounted
var material := ShaderMaterial.new()
var surface: MeshInstance3D
var up := Vector3.ZERO
var habitat := Habitat.new()
var _axis := Basis.IDENTITY
var _center := Vector3.ZERO
var _next: RefCounted
var _row := 0
var _offsets := PackedFloat32Array()

func setup(body: Dictionary, colors: Array) -> void:
	field=body.field
	material.shader=LandShader
	var names := ["deep","shallows","coast","plains","hills","peak","haze"]
	for i in names.size(): material.set_shader_parameter(names[i],Color(colors[i]))
	material.set_shader_parameter("dry",1.0 if field.dry else 0.0)
	for j in range(-N,N+1):
		# 1.65 m near the player, with progressively wider samples out to 1.7 km.
		var wide := maxf(0.0,absf(j)-23.0)
		_offsets.append(signf(j)*(absf(j)*1.65+0.18*wide*wide*wide))
	add_child(habitat)
	habitat.setup(body,colors)

func refresh(focus: Vector3, vessel: Vector3, walk: RefCounted, high: bool) -> void:
	var r: float = field.radius
	var gap := up.distance_to(focus)*r
	var urgent := gap>(410.0 if high else 145.0)
	if _next==null and gap>(110.0 if high else 24.0) or (urgent and _center.distance_to(focus)*r>140):
		_next=Batch.new()
		_center=focus
		_axis=Cube.frame(focus)
		_row=0
	if _next!=null:
		var count := SIDE if urgent else (10 if high else 7)
		for i in count:
			_build_row(r)
			_row+=1
			if _row==SIDE:
				if surface!=null:
					surface.hide()
					surface.queue_free()
				surface=_next.bake(self)
				surface.material_override=material
				surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_next=null
				up=_center
				break
	habitat.refresh(focus,vessel,walk,high)

func _build_row(r: float) -> void:
	var line := _center*r+_axis.z*_offsets[_row]
	for x in SIDE:
		var dir := (line+_axis.x*_offsets[x]).normalized()
		var value: float = field.value(dir)
		var altitude: float = field.height(dir,value)
		var dist := _center.distance_to(dir)*r
		var north := Vector3.UP.distance_to(dir)*r
		# The home apron is a physical deck above the soil.
		altitude -= 0.39*(1.0-smoothstep(7.5,9.1,north))
		altitude -= smoothstep(1220,1590,dist)*195
		_next.points.append(dir*(r+altitude))
		_next.colors.append(Color(value,clampf(field.detail.get_noise_3dv(dir*r)*0.8+0.51,0,1),float(value<0.486)))
		_next.normals.append(dir)
		if _row>0 and x>0:
			var i := (_row-1)*SIDE+x-1
			_next.indices.append_array([i,i+1,i+SIDE,i+1,i+1+SIDE,i+SIDE])
