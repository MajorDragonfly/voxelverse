extends "res://tests/wildlife_posture_test.gd"
## Capture velocity changes over complete strides including acceleration,
## turning, the gait transition and braking. A stance-only test misses these.
const Play = preload("res://creatures/ai/wildlife_play_session.gd")


func _run() -> void:
	var saves := root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://wildlife_stride.json"
	state = root.get_node("GameState")
	state.start_world_with_seed(15838)
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	await process_frame
	for i in 3:
		for hz in [30, 60, 120]: _stride(i, hz)
		for hz in [30,60,120]: _standing_turn(i,hz)
	_young_pair()
	print(JSON.stringify({"test":"wildlife_stride","checks":checks,"passed":failures.is_empty(),"metrics":metrics,"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)


func _stride(index: int, hz: int) -> void:
	var a := _create(index)
	a.transform = Transform3D.IDENTITY
	var p: Node3D = a._preview
	var rig = p._motion
	var dt := 1.0 / hz
	var old: Array[Vector3] = []
	var velocities: Array[Vector3] = []
	var peak := Vector2.ZERO
	var lift := 0.0
	var roll := 0.0
	var reference: Vector3 = rig._legs[0].foot.global_position
	for j in 6 * hz:
		var t := j * dt
		var speed := 0.0 if t < 0.3 or t >= 4.9 else 1.48 if t < 2.6 else 2.45 if t < 4.2 else 1.12
		a.ai_state = "rest" if speed == 0.0 else "wander"
		a._intent = a.ai_state
		p.set_motion("idle" if speed == 0.0 else "run" if speed > 2.0 else "walk")
		p.set_process(false)
		p.set_locomotion_speed(speed * p.scale.z, 1.9 * p.scale.z)
		if t > 1.8 and t < 2.5: a._visual_root.rotation.y += dt * 1.35
		a.global_position -= a._visual_root.global_basis.z * speed * dt * p.scale.z
		_frame(a, dt)
		var k := 0
		for leg: Dictionary in rig._legs:
			for node: Node3D in [leg.foot, leg.knee]:
				var relative := (node.global_position - a.global_position) / p.scale.z
				if j == 0:
					old.append(relative)
					velocities.append(Vector3.ZERO)
				var velocity := (relative - old[k]) * hz
				if j > 3:
					var channel := k % 2
					peak[channel] = maxf(peak[channel], velocity.distance_to(velocities[k]))
				old[k] = relative
				velocities[k] = velocity
				k += 1
			lift = maxf(lift, (leg.foot.global_position.y - reference.y) / p.scale.y)
			roll = maxf(roll, absf(leg.socket.global_basis.orthonormalized().z.y))
	var tag := str([index, hz])
	_expect(peak.x * hz < 165.0, "Sole velocity changed abruptly " + tag)
	_expect(peak.y * hz < 230.0, "Knee locked or reversed abruptly " + tag)
	_expect(roll > 0.035 and lift > 0.045, "Step did not roll or clear ground " + tag)
	_expect(velocities[0].length() < 0.015 and rig._live_blend < 0.001, "Foot kept moving after stop " + tag)
	metrics.append({"fps":hz,"legs":rig._legs.size(),"peak_dv":str(peak),"lift":lift,"roll":roll})
	a.free()


func _young_pair() -> void:
	var a := _create(0)
	var b := _create(0)
	var pair := Play.new()
	for animal: CharacterBody3D in [a, b]:
		animal.transform = Transform3D.IDENTITY
		animal.wild_rank = "young"
		animal._intent = "play_play"
		animal.ai_state = "play_play"
		animal._play_session = pair
	b.position.z = -3.0
	pair.configure(a, b, 2.4, "circle")
	pair.stage = "play"
	var start: float = a._preview._motion._legs[0].foot.global_position.y
	var jumps := Vector2.ZERO
	var simultaneous := 0
	for tick in 104:
		pair.stage_elapsed = tick / 60.0
		_frame(a, 1.0/60)
		_frame(b, 1.0/60)
		var lift_a: float = a._preview._motion._legs[0].foot.global_position.y - start
		var lift_b: float = b._preview._motion._legs[0].foot.global_position.y - start
		if minf(lift_a, lift_b) > 0.025: simultaneous += 1
		jumps = jumps.max(Vector2(lift_a, lift_b))
	_expect(jumps.x > 0.08 and jumps.y > 0.08 and simultaneous == 0, "Youngsters did not take turns")
	_expect(a.global_position == Vector3.ZERO and b.global_position == Vector3(0,0,-3), "Animation moved physics")
	pair.stage_elapsed = 0.54
	_frame(a, 1.0/60)
	var airborne_y: float = a._preview._motion._legs[0].foot.global_position.y
	pair.cancel("alarm")
	a.ai_state = "flee"
	a._intent = "flee"
	_frame(a, 1.0/60)
	_expect(not a._preview._motion.expression_pose.has("bound") and b._play_session == null, "Play survived alarm")
	var landing: float = a._preview._motion._legs[0].foot.global_position.y
	_expect(landing > start and landing < airborne_y, "Interrupted leap teleported to the floor")
	for tick in 8: _frame(a, 1.0/60)
	_expect(absf(a._preview._motion._legs[0].foot.global_position.y - start) < 0.001, "Cancelled play kept the animal airborne")
	a.free()
	b.free()

func _standing_turn(index: int, hz: int) -> void:
	var a := _create(index)
	var preview: Node3D = a._preview
	var rig = preview._motion
	var dt := 1.0 / hz
	preview.set_locomotion_speed(0.0,1.3)
	_frame(a,dt)
	var up := a.global_basis.y
	var level: float = rig._legs[0].foot.global_position.dot(up)
	var seen := {}
	var slipping := 0.0
	var last := {}
	var all_up := 0.0
	var max_height := 0.0
	for tick in hz * 3:
		var t := tick * dt
		a._visual_root.rotation.y = 1.57 * smoothstep(0.1,1.48,t)
		_frame(a,dt)
		var low := INF
		for leg: Dictionary in rig._legs:
			var foot: Vector3 = leg.foot.global_position
			var height := (foot.dot(up) - level) / preview.scale.y
			low = minf(low,height)
			max_height = maxf(max_height,height)
			if height > 0.033:
				seen[leg.turn_group] = true
			elif height < 0.0001 and last.has(leg.foot) and t > 0.3 and t < 1.3:
				# During a controlled turn the supporting foot should not orbit
				# with the body while its opposite is in the air.
				if rig._pivot.lift[1 - leg.turn_group] > 0.62 and absf(rig._pivot.angles[leg.turn_group]) < 0.42:
					slipping = maxf(slipping,foot.distance_to(last[leg.foot]) / preview.scale.y)
			last[leg.foot] = foot
		all_up = maxf(all_up,low)
	var tag := str([index,hz])
	_expect(seen.size() == 2 and max_height < 0.125 and all_up < 0.002,"Pivot lacked alternating support " + tag)
	_expect(slipping < 0.012,"Planted foot slid during a turn " + str([tag,slipping]))
	_expect(rig._pivot.lift.is_zero_approx() and rig._pivot.angles.is_zero_approx(),"Turn never settled " + tag)
	a.free()
