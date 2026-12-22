extends RefCounted
## Reuse the one live village camera. Local choices never change a save,
## the resident's position or the physical streaming observer.
var active := false
var _direction := Vector3.ZERO
var _previous_fov := 75.0

func restore(controller: Node) -> void:
	if not active: return
	active = false
	_direction = Vector3.ZERO
	if not is_instance_valid(controller.camera): return
	controller.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	controller.camera.fov = _previous_fov
	if controller.camera_rig != null:
		controller.camera_rig._last_pose.clear()
		controller.camera_rig.update_camera()

func track(controller: Node, mount: CharacterBody3D, delta: float) -> void:
	var camera: Camera3D = controller.camera
	var up := mount.up_direction
	var front: Vector3 = -mount.plow_rear_direction()
	if not active:
		_previous_fov = camera.fov
		_direction = front
		active = true
	var angle := _direction.signed_angle_to(front,up)
	_direction = _direction.rotated(up,angle*(1.0-exp(-4.3*delta))).slide(up).normalized()
	var center := mount.global_position+up*1.13
	var offset := -_direction.cross(up)*5.5+_direction*2.7+up*1.24
	# Retreat into a higher angle if a tree or a roof crosses the view.
	var space := camera.get_world_3d().direct_space_state
	for k in 4:
		var ray := PhysicsRayQueryParameters3D.create(center,center+offset,1|2,[mount.get_rid(),controller.player.get_rid()])
		var hit := space.intersect_ray(ray)
		if hit.is_empty(): break
		if k < 3: offset = offset.slide(up)*0.78+up*(2.45+k*1.6)
		else: offset = hit.position-center-offset.normalized()*0.22
	if offset.length()<1.25:
		restore(controller)
		return
	camera.set_perspective(42.0,0.1,1200.0)
	camera.v_offset = 0.0
	var screen_right := up.cross(offset).normalized()
	var shift := 0.18 if controller.panel._collapsed else 1.75
	camera.global_position = center+offset
	camera.look_at(center-screen_right*shift,up)
	camera.force_update_transform()
