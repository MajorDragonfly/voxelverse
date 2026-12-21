extends SceneTree
## Drive both complete sets of endings with inputs, then reload from disk in a
## separate process. The real terrain / book round-trip is wild_paths_world_test.
const HERD := "group_0123456789abcdef0123456789abcdef"
const Paths = preload("res://core/progression/wild_paths.gd")
const Trial = preload("res://creatures/behavior/wild_trial.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Participants = preload("res://core/persistence/save_participants.gd")
const MID := [0.0,8.0,8.0,8.0]
var failures: Array[String] = []
var total := 0
var visited := {}
var body: String

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, message: String) -> void:
	if not condition and failures.size()<12: failures.append(message)

func _run() -> void:
	var state := root.get_node("GameState")
	var progression := root.get_node("ProgressionService")
	var saves := root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	saves.save_path = "user://wild_paths.json"
	var paths: RefCounted = progression.paths
	if "--path-restart" in OS.get_cmdline_user_args():
		_expect(saves.load_now(), "Restart failed "+saves.last_error)
		_expect(paths.shared(HERD)==2 and paths.data.get("herd_request")=="water","Restart lost memory or requested stop")
		_expect(paths.data.get("herds",{})=={"pace":1,"lead":2} and paths.field_rank()==1, "Field notebook lost or reset after restart")
		_expect(paths.data.finished == 48 and paths.data.choices.count(1)==12 and paths.data.replay == 3, "Missing chapters, choices or replay.")
		_expect(paths.data.active and paths.data.step==1 and paths.data.seconds == 56.75 and paths.data.animals==1 and Cube.valid(paths.data.target,state.active_body_id), "Missing active save fields.")
		_expect(state.current_phase==0 and state.campaign.data.pending_transition.is_empty(), "Restart forced an epoch transition.")
		if failures.is_empty(): print("WILD_PATHS_RESTART_OK")
		await _finish()
		return
	state.start_world_with_seed(15838, Cube.MODE)
	body = state.active_body_id
	var spawn: Dictionary = state.get_current_body().surface_context.spawn
	var forward := -Cube.frame(Cube.vector(Cube.direction(spawn.face,spawn.u,spawn.v))).z
	saves._last_player_state = {"surface_address":spawn,"surface_forward":[forward.x,forward.y,forward.z],
		"surface_velocity":[0.0,0.0,0.0],"surface_pitch":-0.18}
	var before: Array = state.get_phase_transition_blockers(1)
	var old: Dictionary = progression.export_state()
	old.erase("wild_paths")
	_expect(progression.import_state(old) and paths.data==Paths.defaults(), "Previous saves need an empty book.")
	_failures()
	for side in 2:
		paths.restore(Paths.defaults())
		_campaign(paths,side)
		if not failures.is_empty(): break
	_expect(visited.size()==Paths.STATIONS.length(), "Unreachable activity.")
	_expect(before == state.get_phase_transition_blockers(1) and state.current_phase==0 and state.campaign.data.pending_transition.is_empty(), "The path changed the phase contract.")
	if not failures.is_empty(): await _finish(); return
	_expect(not paths.begin(body,-1,0) and not paths.begin(body,1,Paths.TOTAL), "Non-finale replay accepted.")
	var original: Array = paths.data.choices.duplicate()
	var gifts: Array = paths.bonuses.duplicate()
	_expect(not paths.begin(body) and paths.begin(body,0,3), "Replay blocked.")
	_expect(not paths.begin(body,1,7) and not paths.begin("another-world"), "Replaced active route.")
	_route(paths)
	_expect(paths.data.choices==original and paths.bonuses==gifts and paths.index()==Paths.TOTAL and not paths.data.active, "Replay paid twice or erased the first choice.")
	_expect(paths.begin(body,0,3), "Second replay denied.")
	paths.data.seconds = 56.75
	paths.complete(paths.revision,true)
	paths.data.target = Cube.address(body,1,0.2,0.4,8.0)
	paths.record_herd("pace")
	paths.record_herd("lead")
	paths.record_herd("lead")
	paths.remember(HERD,"pace")
	paths.remember(HERD,"lead")
	paths.remember(HERD,"lead")
	paths.data.herd_request = "water"
	var snapshot: Dictionary = progression.export_state()
	paths.relocate()
	_expect(paths.data.target.is_empty() and paths.data.attempt==1 and not snapshot.wild_paths.target.is_empty(), "Relocation mutated snapshot.")
	_expect(progression.import_state(snapshot) and paths.data.step==1, "Cannot restore live trail.")
	for key in ["active","choices","target","step","seconds","finished","replay","side"]:
		var corrupt := snapshot.duplicate(true)
		corrupt.wild_paths[key] = null
		_expect(not progression.validate_state(corrupt).is_empty(), "Accepted corrupt "+key)
	var foreign := snapshot.duplicate(true)
	foreign.wild_paths.target.body_id = "other"
	_expect(not progression.validate_state(foreign).is_empty(), "Foreign target accepted.")
	foreign.wild_paths.body = "other"
	_expect(not Participants._validate_section("progression",{"progression":foreign,"game_state":state.export_state()}).is_empty(), "Orphan trail body accepted.")
	var future := snapshot.duplicate(true)
	future.wild_paths.version += 1
	_expect(progression.has_unsupported_contract(future) and Participants.unsupported_sections({"progression":future}), "Newer trail could be overwritten.")
	_expect(saves.save_now(), "Cannot write path "+saves.last_error)
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(),["--headless","--path",ProjectSettings.globalize_path("res://"),"--script","res://tests/wild_paths_test.gd","--","--path-restart"],output,true)
	_expect(code==0 and "WILD_PATHS_RESTART_OK" in "\n".join(output), "Restart failed "+"\n".join(output))
	if failures.is_empty(): print("WILD_PATHS_PASSED: ",total," site solutions, ",visited.size()," trials, both endings for 12 chapters, replay, restart, optional transition.")
	await _finish()

func _campaign(paths: RefCounted, side: int) -> void:
	for chapter in 12:
		_expect(paths.begin(body), "Cannot start chapter %d"%chapter)
		_expect(not paths.begin(body,side), "Accepted early decision.")
		for leg in 3:
			_expect(paths.index()==chapter*4+leg and paths.data.active, "Incorrect leg.")
			_route(paths)
		_expect(not paths.data.active and paths.fork() and not paths.begin(body), "Decision auto-selected.")
		_expect(paths.begin(body,side), "No choice.")
		paths.suspend()
		_expect(paths.complete(paths.revision)=="" and paths.begin(body) and paths.data.side==side, "Suspension lost choice.")
		_route(paths)
		_expect(paths.data.choices.size()==chapter+1 and not paths.data.active, "Missing chapter boundary.")
		var saved: Dictionary = JSON.parse_string(JSON.stringify(paths.data))
		_expect(Paths.validate(saved), "Ledger failed JSON validation.")
		paths.restore(saved)
		_expect(paths.bonuses.reduce(func(a,b):return a+b,0)==chapter+1, "Incorrect gift count.")

func _route(paths: RefCounted) -> void:
	var initial: int = paths.index()
	for step in Paths.route(initial,paths.data.side).length():
		if not failures.is_empty(): return
		var trial := Trial.new()
		trial.setup(paths.station(),paths.serial()+15838,paths.chapter())
		visited[trial.kind] = true
		for i in 200:
			var distances := MID.duplicate()
			if trial.stage == "circuit":
				distances.fill(8.0)
				distances[trial.goal()]=0.0
				if trial.kind=="K" and trial.goal()!=0: trial.call_chick(1.0)
			if trial.stage == "answer":
				trial.note(trial.answer(trial.cursor)==1)
			trial.tick(0.25,distances,0.0,true,true,false)
			if trial.done: break
		_expect(trial.done, "Stuck at %s %d"%[trial.kind,initial])
		var version: int = paths.revision
		_expect(paths.complete(version)!="" and paths.complete(version)=="" and Paths.validate(paths.data), "Stale result accepted or bad data.")
		total += 1

func _failures() -> void:
	var pollen := Trial.new()
	pollen.setup("P",321,1)
	_expect(not pollen.take_pollen(1,true), "Called before reaching the bloom.")
	_expect(not Trial.can_reach_bloom(Vector3.BACK,Vector3.FORWARD,1.5), "Called behind the player.")
	_expect(not Trial.can_reach_bloom(Vector3.FORWARD*8.0,Vector3.FORWARD,1.0), "Basic call exceeded reach.")
	_expect(Trial.can_reach_bloom(Vector3.FORWARD*8.0,Vector3.FORWARD,1.5), "Far call did not help.")
	pollen.tick(0.1,MID,0.0,false,false,false)
	_expect(pollen.take_pollen(3,true) and not pollen.take_pollen(3,true), "A call paid twice.")
	_expect(pollen.take_pollen(2,true) and pollen.take_pollen(1,true), "Free choice of flowers lost.")
	pollen.tick(0.1,MID,0.0,false,false,false)
	_expect(not pollen.done and pollen.visited==14, "Departure before the third pollinator arrived.")
	pollen.tick(1.2,MID,0.0,false,false,false)
	_expect(pollen.done, "Returning pollinators did not finish.")
	var duet := Trial.new()
	duet.setup("I",765,8)
	duet.tick(0.1,MID,0.0,false,false,false)
	for voice in 2:
		for i in duet.pattern.size()+1: duet.tick(1.5,MID,0.0,false,false,false)
		_expect(duet.second_voice==(voice==1) and not duet.done, "Duet skipped a voice.")
		for tone in duet.pattern: duet.note(int(tone)!=voice)
	_expect(duet.done, "High and low could not be swapped.")
	var seeds := Trial.new()
	seeds.setup("F",323,3)
	seeds.tick(0.1,MID,0.0,false,false,false)
	var flower := [8.0,8.0,8.0,8.0]
	flower[seeds.goal()] = 0.0
	seeds.tick(0.1,flower,0.0,false,false,false)
	seeds.tick(0.1,MID,0.0,false,false,false)
	seeds.tick(6.0,flower,0.0,false,false,false)
	_expect(seeds.seed_loss and seeds.cursor==2, "Seed loss erased planted flowers.")
	seeds.tick(0.1,MID,0.0,false,false,false)
	_expect(not seeds.seed_loss and seeds.timer>5.0, "No replacement seed.")
	var storm := Trial.new()
	storm.setup("W",803,11)
	storm.tick(0.1,MID,0.0,false,false,false)
	var jump := storm.jump_wave()
	storm.tick(3.3,MID,0.0,jump,not jump,false)
	_expect(storm.cursor==0 and storm.missed==1,"Wrong wave response counted.")
	storm.tick(5.4,MID,0.0,not jump,jump,false)
	_expect(storm.cursor==1 and storm.jump_wave()!=jump,"Storm did not switch reactions.")
	var watch := Trial.new()
	watch.setup("N",462,11)
	watch.tick(0.1,MID,0.0,false,false,false)
	flower.fill(8.0)
	flower[watch.goal()] = 0.0
	watch.tick(0.1,flower,4.0,false,false,false)
	_expect(watch.cursor==1, "Night watch did not move on green.")
	watch.tick(3.3,flower,4.0,false,false,false)
	_expect(watch.cursor==0 and watch.missed==1,"Movement on red went unnoticed.")
	for code in ["L","T","M","S","H","B","J","A","R","G"]:
		var trial := Trial.new()
		trial.setup(code,311,9)
		if code=="S":
			trial.tick(3.4,[4.0],5.0,false,false,false)
			_expect(trial.stage=="startled", "Moving under red light passed.")
			trial.tick(0.5,[11.0],0.0,false,false,false)
			_expect(trial.stage=="approach", "Cannot sneak again.")
			continue
		trial.tick(0.1,MID,0.0,false,false,false)
		match code:
			"L": trial.tick(0.2,MID,6.0,false,false,true)
			"T": trial.tick(35.0,MID,0.0,false,false,false)
			"M":
				var wrong := [8.0,8.0,8.0,8.0]
				wrong[trial.pattern[1]]=0.0
				trial.tick(0.2,wrong,2.0,false,false,false)
			"H":
				trial.tick(2.1,MID,0.0,false,false,false)
				trial.tick(1.0,MID,11.0,false,false,false)
				_expect(trial.baby_lag>3.5,"Lost a chick without consequence.")
				trial.tick(2.0,MID,0.0,false,false,false)
				_expect(trial.baby_lag==0.0,"Waiting did not reunite chick.")
				continue
			"B","J": trial.tick(3.3,MID,0.0,false,false,false)
			"G":
				var previous := trial.goal()
				trial.tick(5.3,MID,0.0,false,false,false)
				_expect(trial.goal()!=previous,"Firefly never switched flowers.")
				continue
			"A","R":
				for i in trial.pattern.size()+1: trial.tick(1.0,MID,0.0,false,false,false)
				trial.note(trial.pattern[-1 if code=="R" else 0]==0)
		_expect(trial.missed==1 and not trial.done and trial.cursor==0,"Invalid success "+code)

func _finish() -> void:
	for message in failures: push_error(message)
	await preload("res://core/runtime_shutdown.gd").finish(self,0 if failures.is_empty() else 1)
