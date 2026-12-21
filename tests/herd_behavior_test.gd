extends "res://tests/wildlife_hunting_test.gd"
## Real physics and actors, controlling only initial placement, needs and
## competing idle play. The ordinary perception loop drives the decisions.
const Ids = preload("res://core/campaign/campaign_ids.gd")

func _run() -> void:
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	progression = root.get_node("ProgressionService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://herd_behavior.json"
	state.start_world_with_seed(15838)
	await process_frame
	wildlife = load("res://creatures/wildlife/procedural_wildlife_v7.tscn")
	_build_fixture()
	player.position = Vector3(30,100.05,30)
	await _frames(3)
	var before: Dictionary = progression.export_state().duplicate(true)
	await _crossing()
	await _encounter()
	await _danger()
	await _stalk()
	_expect(progression.export_state() == before,"Watching the herd paid rewards or modified progression")
	scene.queue_free()
	await _frames(3)
	print(JSON.stringify({"herd":observations,"checks":checks,"passed":failures.is_empty(),"failures":failures}))
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)

# Count simulation ticks independently of the rendering frequency.
func _ticks(count: int) -> void:
	for _index in count: await physics_frame

func _member(slot: int, point: Vector3, family := "meadow") -> CharacterBody3D:
	var pop = load("res://world/surface/campaign_population.gd")
	var record := {"id":Ids.scoped("object",family,str(slot)),"role":"grazer","colony_id":family}
	var a: CharacterBody3D = wildlife.instantiate()
	a.configure(771,121+slot,Vector2i.ZERO,"grazer")
	a.colony_id = family
	a.wild_rank = pop.wild_rank(record)
	a.position = point
	scene.add_child(a)
	a.current_health = a.maximum_health
	a.hydration = 90.0
	a._drinking.hydration = 90.0
	a._drinking.seeking = false
	_feed_state(a,90.0)
	a._ambient_heading = Vector3.ZERO
	a._decision_timer = 100.0
	a._play_cooldown = 90.0
	a._visual_root.rotation.y = 0.0
	return a

func _crossing() -> void:
	var start := Vector3(0,100.05,0)
	var lead := _member(1,start)
	var young := _member(2,start+Vector3(-3.2,0,0))
	var adult := _member(3,start+Vector3(0.0,0,3.8))
	var inspection = load("res://ui/creature_inspection_hud.gd")
	_expect(inspection._diet_weights(young.get_inspection_data()) == Vector2(1,0),"Young grazer did not show its foraging diet")
	_expect(inspection._diet_weights({"diet_plant":1.5,"diet_meat":1.25}) == Vector2(1.5,1.25),"Unknown feeding role lost blueprint diet")
	var old := young.position
	_expect(young.wild_rank=="young" and young._preview.scale.x<adult._preview.scale.x and lead.wild_rank=="alpha","Family slot, body scale or leader missing")
	var upper := 0.0
	var seen := {}
	var moved := 0.0
	for tick in 505:
		await physics_frame
		seen[lead._formation] = true
		seen[young._formation] = true
		moved = maxf(moved,young.position.distance_to(old))
		upper = maxf(upper,lead.position.distance_to(young.position))
		if tick==86:
			var spot := lead.position
			var left: float = lead.herd.leg_left
			state.set_simulation_speed(0.0)
			await _ticks(12)
			_expect(lead.position==spot and lead.herd.leg_left==left,"Time pause moved a family or its clock")
			state.set_simulation_speed(1.0)
	_expect(seen.has("lead") and seen.has("trot") and seen.has("graze"),"Missing journey stage "+str(seen))
	_expect(moved>4.0 and upper<9.0,"Follower left the herd "+str([moved,upper]))
	observations.trip = [seen.keys(),moved,upper]
	await _clear()

func _encounter() -> void:
	var young := _member(2,Vector3(0,100.05,0))
	var parent := _member(3,Vector3(3.2,100.05,0))
	player.position = Vector3(0,100.05,-8.2)
	var heard := []
	young.audio_event.connect(func(key): heard.append(str(key)))
	var closest := 9.0
	var peeked := false
	for i in 216:
		await physics_frame
		closest = minf(closest,young.position.distance_to(player.position))
		peeked = peeked or young.get_ai_debug_state().curious_young
	_expect(peeked and closest<5.4 and closest>4.25 and heard.has("contact"), "No cautious approach "+str([peeked,closest,heard]))
	_expect(young.herd.peek and young._watch_left>0.5 and heard.count("contact")==1,"No time to greet after the first nod")
	observations.nose = [closest,heard]
	player.position = young.position+Vector3.FORWARD*2.7
	await _ticks(22)
	_expect(young._intent=="flee","Close approach did not end curiosity")
	player.position = Vector3(30,100.05,30)
	parent.queue_free()
	await _clear()
	var alone := _member(2,Vector3(0,100.05,0))
	player.position = Vector3(0,100.05,-8.2)
	await _ticks(105)
	_expect(not alone.herd.peek and alone.position.z > -0.15,"An isolated youngster approached without a guardian")
	player.position = Vector3(30,100.05,30)
	await _clear()

func _danger() -> void:
	var scout := _member(1,Vector3(0,100.05,0))
	var young := _member(2,Vector3(5,100.05,0))
	# Another colony, inside the caller's 10 m but well outside the
	# predator's 9 m detection radius, even with a few steps of motion.
	var stranger := _member(2,Vector3(-7.3,100.05,1.2),"other")
	var predator := _creature("predator",Vector3(0,100.05,-7.8),411)
	_feed_state(predator,90.0)
	var wall := _box(Vector3(0.3,4,10),Vector3(2.4,101.5,0))
	young._visual_root.rotation.y=PI
	stranger._visual_root.rotation.y=PI
	var heard := []
	scout.audio_event.connect(func(key): heard.append(str(key)))
	await _ticks(17)
	_expect(scout._intent=="flee" and young._memory==0.0 and heard.is_empty(),"Alarm crossed a wall")
	wall.queue_free()
	await _frames(3)
	# Reset the scout's gaze and restore a direct view of the predator.
	scout.position=Vector3(0,100.05,0)
	scout._visual_root.rotation.y=0.0
	_expect(stranger._memory==0.0 and stranger.position.distance_to(predator.position)>9.0 and stranger.position.distance_to(scout.position)<10.0 and Steering.clear_sight(scout,stranger),"Outsider did not start in the warning-only area")
	scout._sense()
	_expect(young._intent=="flee" and young._target==null and young._last_seen==scout._last_seen,"First-hand alarm did not reach sibling")
	_expect(scout.herd.protecting() and young.herd.cover_left > 0.0 and scout.herd.brace(scout) > 0.0,
		"Visible youngster did not get a head start from the adult")
	_expect(stranger.herd.cover_left == 0.0, "Protection crossed the family boundary")
	_expect(heard==["warn"],"Expected one warning, got "+str(heard))
	_expect(stranger._memory==0.0,"Alarm crossed a colony boundary")
	var point: Vector3 = young._last_seen
	await _ticks(10)
	var stance: Dictionary = scout._preview._motion.expression_pose
	_expect(stance.get("display", 0.0) > 0.2 and stance.mouth_open > 0.2, "Family warning lacked a visible display")
	var away := (scout.global_position - point).slide(scout.up_direction).normalized()
	_expect(scout.herd.screen_heading(away).dot(away) > 0.65, "Adult turned toward the predator")
	predator.position=Vector3(18,100.05,-18)
	await _ticks(15)
	_expect(young._last_seen==point and young._target==null,"Second-hand warning tracked an invisible hunter")
	await _ticks(235)
	_expect(not scout.herd.protecting() and young.herd.cover_left == 0.0, "Cover outlived alarm")
	_expect(young._memory==0.0 and young._intent!="flee","Warning never expired")
	observations.alarm=heard
	await _clear()

func _stalk() -> void:
	var hunter := _creature("predator",Vector3(0,100.05,0),411)
	var prey := _creature("grazer",Vector3(10,100.05,0),771)
	var inspection = load("res://ui/creature_inspection_hud.gd")
	_expect(inspection._diet_weights(hunter.get_inspection_data()) == Vector2(0,1),"Hunter did not show its foraging diet")
	prey._ambient_heading=Vector3.FORWARD
	await _ticks(18)
	_expect(hunter.get_ai_debug_state().stalking and hunter._hunt_target==prey,"No low approach to distant prey")
	var aim := Vector3.ZERO
	for tick in 70:
		await physics_frame
		if hunter.herd.intercept.length()>aim.length(): aim=hunter.herd.intercept
	_expect(aim.length()>0.05 and aim.length()<=1.451 and aim.z<0.0,"No bounded interception of visible moving prey "+str(aim))
	var wall := _box(Vector3(0.4,5,20),Vector3(6,101.5,0))
	await _ticks(22)
	_expect(hunter._hunt_target==null and hunter.herd.intercept.is_zero_approx(),"Hunter retained lead through a screen")
	observations.lead = str(aim)
	wall.queue_free()
	await _clear()
