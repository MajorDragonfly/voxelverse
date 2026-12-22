extends SceneTree
## Reproducible low passes in the real trial world. No scene replacements or
## post-processing. The western beach has water and forest in the same frame.
const Model = preload("res://space/testflight/flight_model.gd")
const View = preload("res://space/testflight/flight_view.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var out := OS.get_cmdline_user_args()[-1]
	var m := Model.new()
	var view := View.new()
	root.add_child(view)
	m.mode = "pilot"
	m.helm.drift = 78.0
	var w: Dictionary = m.worlds[0]
	var axis := Vector3.RIGHT.rotated(Vector3.UP, 26.0*TAU/84.0)
	var coast := Vector3.UP.rotated(axis,0.40)
	var ok := true
	for label: String in ["coast", "upland"]:
		var up := coast if label=="coast" else Vector3.UP.rotated(Vector3.RIGHT,-0.047)
		m.pos = w.center + w.field.point(up,98.0 if label=="coast" else 71.0)
		m.axis = Cube.frame(up,Vector3.FORWARD)
		m.velocity = m.forward()*78.0
		for i in 42:
			view.frame(m,1.0/30.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot == null or shot.is_empty() or shot.save_png(out.path_join(label+".png")) != OK:
			ok = false
	view.queue_free()
	await process_frame
	if ok: print("FLIGHT_RENDER_PASSED")
	await Shutdown.finish(self, 0 if ok else 1)
