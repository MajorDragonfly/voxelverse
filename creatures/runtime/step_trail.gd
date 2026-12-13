extends MultiMeshInstance3D
## Short, opaque voxel flecks from actual foot plants. Two bursts, one draw.
const LIFE := 0.33
const COUNT := 5
var _centers: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _axes: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _ages: Array[float] = [LIFE, LIFE]
var _slot := 0

func _ready() -> void:
	name = "Footfall"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	multimesh.mesh = unit
	multimesh.instance_count = COUNT * 2
	multimesh.visible_instance_count = 0
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material_override = material
	for i in range(COUNT * 2):
		multimesh.set_instance_color(i, Color("cda76b") if i % 2 else Color("f5d487"))
	set_process(false)

func touchdown(point: Vector3, frame: Basis) -> void:
	if _ages[_slot] < LIFE * 0.5: return
	_centers[_slot] = point
	_axes[_slot] = frame
	_ages[_slot] = 0.0
	_slot = 1 - _slot
	set_process(true)

func shift_origin(offset: Vector3) -> void:
	for i in range(2): _centers[i] += offset

func _process(delta: float) -> void:
	var count := 0
	var local := global_transform.affine_inverse()
	for i in range(2):
		_ages[i] += delta
		if _ages[i] >= LIFE: continue
		var t: float = _ages[i] / LIFE
		for j in range(COUNT):
			var x := (j - 2.0) * 0.105 * t
			var y := 0.034 + (0.50 + 0.20 * (j % 3)) * t * (1.0 - t)
			var z := (0.16 + 0.07 * (j % 3)) * t
			var radius: float = (0.068 - j * 0.006) * (1.0 - t * t)
			var frame: Basis = _axes[i] * Basis.from_euler(Vector3(t * 3.0, j, t * 1.8))
			var world := Transform3D(frame.scaled(Vector3.ONE * radius), _centers[i] + _axes[i] * Vector3(x, y, z))
			multimesh.set_instance_transform(count, local * world)
			count += 1
	multimesh.visible_instance_count = count
	if count == 0: set_process(false)
