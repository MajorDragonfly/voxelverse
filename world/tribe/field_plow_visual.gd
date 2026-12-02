extends Node3D
## Transient equipment geometry follows verified live sockets; never saved.
var _parts: Array[MeshInstance3D] = []

func _ready() -> void:
	for index in range(6):
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.34, 0.19, 0.08) if index < 5 else Color(0.19, 0.14, 0.09)
		part.material_override = material
		add_child(part)
		_parts.append(part)

func update_pose(left: Vector3, right: Vector3, blade: Vector3, up: Vector3) -> void:
	if _parts.is_empty(): return
	visible = true
	var center: Vector3 = (left + right) * 0.5
	_beam(0, left, right, 0.06, up)
	_beam(1, left, blade + up * 0.25, 0.035, up)
	_beam(2, right, blade + up * 0.25, 0.035, up)
	_beam(3, center, blade + up * 0.18, 0.09, up)
	_beam(4, blade, blade + up * 0.65, 0.07, up)
	_parts[5].global_position = blade + up * 0.03
	_parts[5].global_basis = Basis.looking_at((blade - center).slide(up).normalized(), up)
	_parts[5].scale = Vector3(0.23, 0.07, 0.32)

func _beam(index: int, start: Vector3, finish: Vector3, width: float, up: Vector3) -> void:
	var offset: Vector3 = finish - start
	_parts[index].global_position = (start + finish) * 0.5
	_parts[index].global_basis = Basis.looking_at(offset.normalized(), up if absf(offset.normalized().dot(up)) < 0.95 else Vector3.RIGHT)
	_parts[index].scale = Vector3(width, width, maxf(offset.length(), 0.01))
