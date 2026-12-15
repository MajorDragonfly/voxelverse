extends Node3D
## Non-colliding scene-only view of saved paid sections/current material project.
const Model = preload("res://world/tribe/local_path_model.gd")
const Home = preload("res://world/home_group/home_group_state.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
var _signature: int = 0
var _pieces: Array[Dictionary] = []
var _paid: StandardMaterial3D
var _pending: StandardMaterial3D

func _ready() -> void:
	_paid = StandardMaterial3D.new()
	_paid.albedo_color = Color("985935")
	_paid.roughness = 1.0
	_pending = StandardMaterial3D.new()
	_pending.albedo_color = Color(0.55, 0.48, 0.30, 0.35)
	_pending.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

func clear_runtime() -> void:
	for piece: Dictionary in _pieces:
		if is_instance_valid(piece.mesh): piece.mesh.queue_free()
	_pieces.clear()
	_signature = 0
	hide()

func refresh(data: Dictionary, force: bool = false) -> void:
	var path: Dictionary = data.get(Model.FIELD, {})
	if path.is_empty():
		clear_runtime()
		return
	var project: Dictionary = data.get("project", {})
	var stamp: int = hash(JSON.stringify([path, Model.active(data), project.get("progress", 0.0) if Model.active(data) else 0.0]))
	if stamp != _signature:
		clear_runtime()
		_signature = stamp
		var sections: Array = Model.sections(data)
		var completed: int = Model.completed(data)
		for index in range(completed): _polyline(sections[index].points, 1.0, _paid, 0.50, 0.018)
		if Model.active(data) and completed < sections.size():
			_polyline(sections[completed].points, 1.0, _pending, 0.50, 0.010)
			_polyline(sections[completed].points, clampf(float(project.progress) / Model.WORK_SECONDS, 0, 1), _paid, 0.50, 0.020)
		force = true
	visible = not _pieces.is_empty()
	if not force: return
	for piece: Dictionary in _pieces:
		var start: Vector3 = Space.resolve(self, piece.from)
		var finish: Vector3 = Space.resolve(self, piece.to)
		var offset: Vector3 = finish - start
		var middle: Vector3 = (start + finish) * 0.5
		var up: Vector3 = Space.up(self, middle)
		# Preserve the visible certified strip over purely decorative paving.
		piece.mesh.global_position = middle + up * 0.05
		piece.mesh.global_basis = Basis.looking_at(offset.normalized(), up)
		piece.mesh.mesh.size = Vector3(piece.width, piece.height, offset.length())

func _polyline(points: Array, fraction: float, material: StandardMaterial3D, width: float, height: float) -> void:
	if fraction <= 0.0: return
	var length: float = 0.0
	for index in range(points.size() - 1): length += Home.distance(points[index], points[index + 1])
	var remaining: float = length * fraction
	for index in range(points.size() - 1):
		var distance: float = Home.distance(points[index], points[index + 1])
		if distance <= 0.00001: continue
		var part: float = minf(remaining, distance)
		if part <= 0.00001: break
		var finish: Variant = Home.offset_place(points[index], Home.local_offset(points[index], points[index + 1]) * (part / distance))
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.material_override = material
		add_child(mesh)
		_pieces.append({"mesh": mesh, "from": points[index].duplicate(true), "to": finish, "width": width, "height": height})
		remaining -= part
