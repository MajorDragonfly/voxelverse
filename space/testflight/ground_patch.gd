extends Node3D
## Curved, camera-local surface. Keep the last complete patch on screen while
## one worker samples the next one. Only the main thread touches render RIDs.
const Cube = preload("res://world/space/cube_sphere.gd")
const LandShader = preload("res://space/testflight/foothills.gdshader")
const Habitat = preload("res://space/testflight/habitat.gd")
const N := 88
const SIDE := 2*N+1
var field: RefCounted
var material := ShaderMaterial.new()
var surface: MeshInstance3D
var up := Vector3.ZERO
var habitat := Habitat.new()
var _next: Patch
var _indices := PackedInt32Array()


class Patch extends RefCounted:
	var task := -1
	var center: Vector3
	var land: RefCounted
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func build() -> void:
		var r: float = land.radius
		var axis := Cube.frame(center)
		var offsets := PackedFloat32Array()
		for j in range(-N,N+1):
			# Preserve the footprint under the boots. The last interval is
			# under 51 m, even at the outer edge nearly two kilometres out.
			var wide := maxf(0.0,absf(j)-14.0)
			offsets.append(signf(j)*(absf(j)*1.65+0.33*wide*wide))
		points.resize(SIDE*SIDE)
		normals.resize(SIDE*SIDE)
		colors.resize(SIDE*SIDE)
		for y in SIDE:
			var line := center*r+axis.z*offsets[y]
			for x in SIDE:
				var i := y*SIDE+x
				var dir := (line+axis.x*offsets[x]).normalized()
				var value: float = land.value(dir)
				var altitude: float = land.height(dir,value)
				var dist := center.distance_to(dir)*r
				var north := Vector3.UP.distance_to(dir)*r
				altitude -= 0.39*(1.0-smoothstep(7.5,9.1,north))
				# Continue under the orbital mesh, after the latter has
				# finished rising. The two water planes never coincide.
				altitude -= smoothstep(1430.0,1760.0,dist)*245.0
				points[i] = dir*(r+altitude)
				var grain: float = land.detail.get_noise_3dv(dir*r)
				colors[i] = Color(value,clampf(grain*0.8+0.51,0,1),clampf(0.5+(value-land.SEA)*5.0,0,1))
				normals[i] = dir
		# Use centred derivatives on the original spherical surface. Ignore
		# the hidden skirt, so it cannot make a dark ring on the horizon.
		for y in range(1,SIDE-1):
			for x in range(1,SIDE-1):
				var i := y*SIDE+x
				var radial := normals[i]
				var dist := radial.distance_to(center)*r
				if dist > 1430.0: continue
				var n := (points[i+SIDE]-points[i-SIDE]).cross(points[i+1]-points[i-1]).normalized()
				if n.dot(radial)<0: n = -n
				normals[i] = n.lerp(radial, smoothstep(1250.0,1430.0,dist)).normalized()

	func join() -> void:
		if task >= 0: WorkerThreadPool.wait_for_task_completion(task)
		task = -1


func setup(body: Dictionary, colors: Array) -> void:
	field = body.field
	material.shader = LandShader
	var names := ["deep","shallows","coast","plains","hills","peak","haze"]
	for i in names.size(): material.set_shader_parameter(names[i],Color(colors[i]))
	material.set_shader_parameter("dry",1.0 if field.dry else 0.0)
	_indices.resize(6*(SIDE-1)*(SIDE-1))
	for y in SIDE-1:
		for x in SIDE-1:
			var i := y*SIDE+x
			var k := 6*(y*(SIDE-1)+x)
			_indices[k] = i
			_indices[k+1] = i+1
			_indices[k+2] = i+SIDE
			_indices[k+3] = i+1
			_indices[k+4] = i+1+SIDE
			_indices[k+5] = i+SIDE
	surface = MeshInstance3D.new()
	surface.material_override = material
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	add_child(habitat)
	habitat.setup(body,colors)


func _publish() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _next.points
	arrays[Mesh.ARRAY_NORMAL] = _next.normals
	arrays[Mesh.ARRAY_COLOR] = _next.colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	surface.mesh = mesh
	up = _next.center
	_next = null


func refresh(focus: Vector3, vessel: Vector3, walk: RefCounted, high: bool) -> void:
	var r: float = field.radius
	if _next != null and WorkerThreadPool.is_task_completed(_next.task):
		_next.join()
		if _next.center.distance_to(focus)*r < 450.0: _publish()
		else: _next = null
	var gap := up.distance_to(focus)*r
	if gap > 500.0 and _next != null:
		_next.join()
		_next = null
	if _next == null and gap > (105.0 if high else 20.0):
		_next = Patch.new()
		_next.center = focus
		_next.land = field
		if gap <= 500.0:
			_next.task = WorkerThreadPool.add_task(_next.build, false, "Flight terrain")
		if _next.task < 0:
			_next.build()
			_publish()
	habitat.refresh(focus,vessel,walk,high)


func _exit_tree() -> void:
	if _next != null: _next.join()
	_next = null
