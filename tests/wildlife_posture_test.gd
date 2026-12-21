extends SceneTree
## Exercise the same continuous skin, attachment transforms and limb IK used
## by streamed wildlife, with real action timers and deterministic presentation.
const Shapes = preload("res://creatures/behavior/review/int30_creature_shapes.gd")
var wildlife: PackedScene
var failures: Array[String] = []
var checks := 0
var state: Node
var metrics := []

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var saves := root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://wildlife_posture.json"
	state = root.get_node("GameState")
	state.start_world_with_seed(15838)
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	await process_frame
	for i in 3: _specimen(i)
	_timing()
	for hz in [18, 30, 60]: _waterline(hz)
	print(JSON.stringify({"test":"wildlife_posture","checks":checks,"passed":failures.is_empty(),"metrics":metrics,"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

func _create(index: int) -> CharacterBody3D:
	var a: CharacterBody3D = wildlife.instantiate()
	a.configure(15838 + index, 112 + index, Vector2i.ZERO, "grazer")
	a.frozen_blueprint = Shapes.design(index)
	a.visual_scale_min = Shapes.SIZES[index]
	a.visual_scale_max = Shapes.SIZES[index]
	root.add_child(a)
	a.set_physics_process(false)
	a.get_node("SocialBehavior").set_process(false)
	a.get_node("ExpressionBehavior").set_process(false)
	a._preview.set_process(false)
	a.transform = Transform3D(Basis.from_euler(Vector3(0.9,-0.6,0.4)),Vector3(10,30,-15))
	a.ai_state = "rest"
	a._intent = "rest"
	return a

func _frame(a: CharacterBody3D, dt: float) -> void:
	a.get_node("ExpressionBehavior")._process(dt)
	a._preview._process(dt)

func _specimen(index: int) -> void:
	var a := _create(index)
	var p: Node3D = a._preview
	var rig = p._motion
	var skin: MeshInstance3D = p.get_node("BodyV4/SculptedSkin")
	var mesh := skin.mesh
	var blueprint := var_to_str(a.blueprint)
	var count := a.find_children("*","",true,false).size()
	var mouth: Dictionary
	for part: Dictionary in rig._parts:
		if part.node.get_meta("creature_part_category") == "mouth": mouth = part
	_expect(skin.material_override is ShaderMaterial and rig._spine != null,"Skin rig not attached")
	_expect(rig._legs.size() == 2 * (index+1) and not mouth.is_empty(), "Missing fixture parts")
	if mouth.is_empty(): a.free(); return
	var feet: Array[Vector3] = []
	for limb: Dictionary in rig._legs: feet.append(limb.foot.global_position)
	var dt := 1.0 / 60.0
	for tick in 50: _frame(a,dt)
	var level: float = (p.transform * mouth.node.position).y
	var standing := p.position.y
	var min_y := INF
	var max_y := -INF
	var drift := 0.0
	var mismatch := 0.0
	var peak_step := 0.0
	var previous: Vector3 = p.transform * mouth.node.position
	a.ai_state = "drink"
	a._intent = "drink"
	for tick in 144:
		a._sip = (tick % 48) * dt
		_frame(a,dt)
		var point: Vector3 = p.transform * mouth.node.position
		peak_step = maxf(peak_step, previous.distance_to(point) / p.scale.x)
		previous = point
		if tick >= 48:
			min_y = minf(min_y, point.y)
			max_y = maxf(max_y, point.y)
		for j in feet.size(): drift = maxf(drift, feet[j].distance_to(rig._legs[j].foot.global_position))
		# Compare the CPU attachment with the shader's two transforms, using
		# the original vertex position. Includes the eyes, feet and tail roots.
		for part: Dictionary in rig._parts:
			var w := smoothstep(0.0,mesh.get_aabb().size.z*0.32,-part.position.z)
			var rib: Vector3 = rig._spine._chest * part.position
			var desired: Vector3 = rib.lerp(rig._spine._neck * rib, w)
			mismatch = maxf(mismatch, desired.distance_to(part.node.position))
	_expect(min_y < level - 0.12 * p.scale.y and max_y > min_y + 0.04 * p.scale.y, "Muzzle did not dip and rise on a sip")
	_expect(drift < 0.005 and mismatch < 0.001, "Skin separated from attachments or floating sole")
	_expect(peak_step < 0.16, "Snap when starting to drink")
	var before := p.transform
	var jaw: Transform3D = mouth.node.transform
	state.set_simulation_speed(0.0)
	for tick in 10: _frame(a,dt)
	_expect(before == p.transform and mouth.node.transform == jaw, "Pause moved the animal")
	state.set_simulation_speed(1.0)
	a.ai_state = "eat"
	a._intent = "eat"
	var high := 0.0
	var low := INF
	for tick in 96:
		a._bite_elapsed = (tick % 48) * dt
		_frame(a,dt)
		high = maxf(high, p._articulation._mouth)
		low = minf(low, p._articulation._mouth)
	_expect(high-low > 0.20 and rig.expression_pose.lower < 0.75, "The jaw did not chew independently")
	a.ai_state = "rest"
	a._intent = "rest"
	a._formation = "nap"
	for tick in 150: _frame(a,dt)
	_expect(p.position.y < standing - 0.02 and rig.expression_pose.eye_open < 0.02,"Sleeper remained upright or awake")
	var chest: Transform3D = rig._spine._chest
	for tick in 62: _frame(a,dt)
	_expect(not chest.is_equal_approx(rig._spine._chest), "No breath during sleep")
	a._formation = "sentry"
	var left := INF
	var right := -INF
	for tick in 450:
		_frame(a,dt)
		left = minf(left,rig.expression_pose.neck_turn)
		right = maxf(right,rig.expression_pose.neck_turn)
	_expect(left < -0.36 and right > 0.36, "Guard never changed sides")
	a.ai_state = "flee"
	a._intent = "flee"
	for tick in 22: _frame(a,dt)
	_expect(rig.expression_pose.state == "afraid" and absf(rig.expression_pose.neck_turn) < 0.01 and rig.expression_pose.lower < 0.01,"Escape retained a resting or drinking pose")
	_expect(a.find_children("*","",true,false).size() == count and skin.mesh == mesh and var_to_str(a.blueprint)==blueprint, "Animated by rebuilding or changing authored data")
	var slide := _stance(a)
	metrics.append({"legs":feet.size(),"size":p.scale.y,"drinking_drop":level-min_y,"sole_drift":drift,"stance_slide":slide,"socket_error":mismatch})
	p.set_motion("edit")
	_expect(skin.material_override is StandardMaterial3D and mouth.node.position.is_equal_approx(mouth.position),"Editing retained an animated pose")
	a.free()

func _stance(a: CharacterBody3D) -> float:
	var p: Node3D = a._preview
	a.ai_state = "wander"
	a._intent = "wander"
	a._formation = ""
	p.set_motion("walk")
	p.set_process(false)
	var speed := 1.05 * p.scale.z
	p.set_locomotion_speed(speed,speed)
	var worst := 0.0
	var samples := 0
	var leg: Dictionary = p._motion._legs[0]
	for tick in 180:
		var old: Vector3 = leg.foot.global_position
		var held: bool = leg.get("supporting", false)
		a.global_position -= a._visual_root.global_basis.z * speed / 60.0
		_frame(a,1.0/60)
		if tick < 60 or not held or not leg.get("supporting",false): continue
		worst = maxf(worst,old.distance_to(leg.foot.global_position))
		samples += 1
	_expect(samples > 40 and worst < 0.004,"Stance slip or insufficient loaded steps")
	var before: Vector3 = p.to_local(leg.foot.global_position)
	a.position += Vector3(1500,-470,310)
	_frame(a,1.0/60)
	_expect(p.to_local(leg.foot.global_position).distance_to(before)<0.20,"A world shift stretched a planted limb")
	return worst

func _timing() -> void:
	var a := _create(1)
	a.ai_state = "eat_carcass"
	a._intent = "eat_carcass"
	a._hunt_bite = 0.4
	_frame(a,0.2)
	_expect(is_equal_approx(a.intake_phase(),0.5) and a._preview._motion.expression_pose.state=="feeding","Carrion chewing lost its own intake clock")
	a.free()

func _waterline(hz: int) -> void:
	# A live, short-necked species at the height of a low lake shore.
	var a: CharacterBody3D = wildlife.instantiate()
	a.configure(88147949,122,Vector2i.ZERO,"grazer")
	a.wild_rank = "alpha"
	root.add_child(a)
	a.set_physics_process(false)
	a._intent = "drink"
	a.ai_state = "drink"
	a._visual_root.rotation.y = 0.0
	a._water_source = {"water": Vector3(0,-0.17,-1.12)}
	var spine = a._preview._motion._spine
	var actor_frame := a.transform
	var closest := INF
	var rise := -INF
	var dt := 1.0 / hz
	for i in 3 * hz:
		a._sip = fposmod(i * dt, a.SIP_SECONDS)
		_frame(a,dt)
		if i < hz: continue
		var point: Vector3 = spine._mouth.to_global(spine._lip)
		closest = minf(closest,point.y)
		rise = maxf(rise,point.y)
	_expect(absf(closest + 0.17) < 0.005 and rise - closest > 0.12, "Drinking did not reach a low bank before swallowing at %d Hz" % hz)
	_expect(actor_frame == a.transform, "Visual reaching moved the collider")
	a._intent = "flee"
	a.ai_state = "flee"
	a._water_source.clear()
	for i in hz / 2: _frame(a,dt)
	_expect(a._preview._motion.expression_pose.drink_reach < 0.002, "Interrupted sip remained active")
	metrics.append({"fps":hz,"lip_y":closest,"raised_y":rise})
	a.free()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition and not failures.has(message): failures.append(message)
