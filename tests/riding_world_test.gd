extends "res://tests/field_plow_world_test.gd"
## Start with the unmodified garden save, earn food, tame an actual animal,
## ride with our existing resident, then load the trip in a second engine.
const Journey = preload("res://world/tribe/riding_order.gd")
const Ground = preload("res://world/surface/gameplay_space.gd")
const SLOT_RIDE = "user://saves/slot_ride_test.json"

func _run() -> void:
	flow = root.get_node("SessionFlow")
	state = root.get_node("GameState")
	saves = root.get_node("SaveGameService")
	saves.autosave_enabled = false
	root.content_scale_size = Vector2i.ZERO
	root.size = Vector2i(1280,720)
	change_scene_to_file(flow.TITLE_SCENE)
	await scene_changed
	var cold := "--ride-cold" in OS.get_cmdline_user_args()
	if cold:
		flow.world_started.connect(flow.toggle_pause,CONNECT_ONE_SHOT)
	else:
		var source := "user://d4-checkpoint/actual-schema6-garden-tool.json"
		if not _install_plow_prerequisite() or FileAccess.get_sha256(source) != SOURCE_SHA or not _copy_actual_slot(source,SLOT_RIDE):
			_expect(false,"Missing authentic schema 6 trip prerequisite")
			await _finish()
			return
	flow.load_game(SLOT_RIDE)
	await _until(func() -> bool: return not flow.loading and current_scene.scene_file_path == flow.SPHERE_SCENE,120000)
	tribe = current_scene.get_node_or_null("Nest/Tribe")
	if not is_instance_valid(tribe):
		_expect(false,"No live sphere tribe: " + saves.last_error)
	elif cold:
		await _arrive()
	elif await _wait_for_tribe("riding prerequisite"):
		await _depart()
	if failures.is_empty(): print("RIDING_COLD_PASSED" if cold else "RIDING_WORLD_PASSED")
	await _finish()

func _depart() -> void:
	var id: String = tribe.village().members[1].id
	var host: Node = tribe.domestication
	var ride: Node = tribe.riding
	_expect(ride.job().is_empty(),"Old village invented a ride")
	if not await _plow_material("food",5) or not await _plow_home(): return
	var pet := await _tame_actual_draught(id)
	if pet == "": return
	tribe.select_member(id)
	var controls: Control = host.controls
	tribe.panel._tabs.current_tab = tribe.panel._tabs.get_tab_idx_from_control(controls)
	tribe.panel._collapsed = false
	tribe.panel.refresh()
	await _frames(3)
	controls.refresh()
	controls.targets.select(controls._ids.find(pet))
	controls.refresh()
	_expect(not controls.buttons.ride.disabled,"Cannot ride owned animal: " + controls.detail.text)
	await _click(controls.buttons.ride)
	_expect(tribe.placement == "ride","Real ride button could not arm selection")
	var mount: CharacterBody3D = host.actor_for(pet)
	_expect(not ride.confirm(Vector3.INF) and not ride.confirm(mount.global_position) and ride.job().is_empty(),"Invalid aim took a resident")
	_press(KEY_ESCAPE,true)
	_press(KEY_ESCAPE,false)
	_expect(tribe.placement.is_empty() and not ride.owns(id),"Escape retained a claim")
	# Use the actual save writer. A failed claim may not reserve either actor.
	var blocker := FileAccess.open("user://ride-blocker",FileAccess.WRITE)
	blocker.store_string("not a directory")
	blocker.close()
	var path: String = saves.save_path
	var before: Dictionary = tribe.village().duplicate(true)
	saves.save_path = "user://ride-blocker/save.json"
	_expect(ride.aim(pet) and not ride.confirm(tribe.anchor()) and before == tribe.village(),"Failed save retained a claim")
	saves.save_path = path
	_expect(ride.aim(pet) and ride.confirm(tribe.anchor()),"Cannot start trip: " + tribe.status)
	if ride.job().is_empty(): return
	_expect(not tribe.issue_order("move",tribe.anchor()) and not host.issue_command(pet,"home").ok,"Concurrent job accepted")
	_expect(ride.stop() and ride.job().is_empty() and tribe.member_record(id).order == "wait","Approach cancel")
	_expect(ride.aim(pet) and ride.confirm(tribe.anchor()),"Second approach")
	await _work_until("mount",func() -> bool: return ride.job().get("phase") == "mount" and ride.job().elapsed>0.28,10000)
	_expect(ride.job().get("phase") == "mount" and saves.save_now(),"Mount never started or refused save")
	_expect(ride.stop(),"Mount cancelled")
	await _work_until("return to ground",func() -> bool: return ride.job().is_empty(),4000)
	_expect(ride.job().is_empty() and ride.seat == null and tribe.member_record(id).order == "wait","Cancelled pose stayed mounted")
	_expect(ride.aim(pet,true),"Cannot arm final trip")
	await _frames(3)
	var screen_point: Vector2 = tribe.camera.unproject_position(tribe.anchor())
	await _pointer(screen_point)
	await _frames(8)
	_expect(not ride.aim_preview.get("path",[]).is_empty(),"No navigable pointer preview")
	await _world_click(screen_point,MOUSE_BUTTON_LEFT)
	if ride.job().is_empty():
		_expect(false,"Pointer failed to commit ride: " + tribe.status)
		return
	await _work_until("mounted",func() -> bool: return ride.job().get("phase") == "travel",11000)
	if ride.job().get("phase") != "travel":
		_expect(false,"No actual mounted travel: " + tribe.status)
		return
	_expect(ride.lens.active and tribe.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"Missing ride camera")
	var close_pose: Transform3D = tribe.camera.global_transform
	tribe._update_camera()
	_expect(tribe.camera.global_transform==close_pose and tribe.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"Map update stole the close camera")
	ride.following = false
	await _frames(2)
	_expect(not ride.lens.active and tribe.camera.projection == Camera3D.PROJECTION_ORTHOGONAL,"Camera did not restore")
	var origin := mount.global_position
	await _work_until("ride two metres",func() -> bool: return origin.distance_to(mount.global_position)>2.0,4000)
	_expect(origin.distance_to(mount.global_position)>2.0 and ride.seat.saddle.available and ride.seat.animator.saddle_weight>0.95,"No physical progress or leg pose")
	_expect(ride.seat.resident == tribe.actors[id] and ride.seat.mount == mount,"Duplicated an actor")
	var separation: float = ride.seat.visual.global_position.distance_to(ride.seat.saddle.global_position)
	print("RIDING_PHYSICAL_SEPARATION ",separation)
	_expect(separation<0.48,"Visible rider detached from saddle: "+str(separation))
	var live_socket: Transform3D = mount._preview.body_socket("saddle.primary").world_transform
	_expect(ride.seat.saddle.global_position.distance_to(live_socket.origin)<0.015,"Saddle lagged behind its socket between renders")
	_expect(saves.save_now(),"Mounted save: "+saves.last_error)
	_check_bad_trips(pet)
	var live: Dictionary = ride.job().duplicate(true)
	saves.save_path = "user://ride-blocker/save.json"
	_expect(not ride.stop() and ride.job()==live and is_instance_valid(ride.seat),"Failed interruption split the pair")
	_expect(not host.damage_animal(pet,100.0) and ride.job()==live and not mount.is_dead,"Failed loss did not restore the pair")
	saves.save_path = path
	if not failures.is_empty(): return
	flow.toggle_pause()
	var frozen: Dictionary = tribe.member_record(id).duplicate(true)
	await _frames(5)
	_expect(paused and frozen == tribe.member_record(id) and not ride.stop(),"Paused trip moved or accepted orders")
	var result: Array = []
	var args := ["--headless","--path",ProjectSettings.globalize_path("res://"),"--script",get_script().resource_path,"--","--ride-cold"]
	var code := OS.execute(OS.get_executable_path(),args,result,true)
	print(result)
	_expect(code==0 and str(result).contains("RIDING_COLD_PASSED") and not str(result).contains("ERROR:"),"Failed cold ride")
	flow.resume()

func _check_bad_trips(pet: String) -> void:
	var body: Dictionary = tribe.body()
	var valid: Dictionary = tribe.village().duplicate(true)
	_expect(Journey.validate(valid,body)=="","Valid pair rejected")
	for change: Dictionary in [{"resident_id":"missing"},{"animal_id":"missing"},{"phase":"flying"},{"elapsed":-1},{"flank":[]},{"stop":1}]:
		var broken := valid.duplicate(true)
		broken.saddle_trip.merge(change,true)
		_expect(Journey.validate(broken,body)!="","Invalid trip accepted: "+str(change))
	var foreign := body.duplicate(true)
	foreign.domesticated_animals.registry.animals[pet].owner_faction_id = "other"
	_expect(Journey.validate(valid,foreign)!="","Foreign mount accepted")
	var tied := valid.duplicate(true)
	tied.husbandry = {"pens":[{"animal_id":pet}]}
	_expect(Journey.validate(tied,body)!="","Simultaneous pen accepted")
	var draft := valid.duplicate(true)
	draft.cultivated_field = {"schema":2,"draught":{"handler_id":valid.saddle_trip.resident_id,"animal_id":pet,"state":"working"}}
	_expect(Journey.validate(draft,body)!="","Simultaneous draught work accepted")
	var unrelated := body.duplicate(true)
	unrelated.domesticated_animals.registry.animals[pet].handler_id = "another"
	unrelated.domesticated_animals.registry.animals[pet].order = "follow"
	_expect(Journey.validate(valid,unrelated)!="","Someone else's follower accepted")
	var detached := valid.duplicate(true)
	detached.erase("saddle_trip")
	_expect(Journey.validate(detached,body)!="","Orphaned order accepted")

func _arrive() -> void:
	var saved := Journey.trip(tribe.village()).duplicate(true)
	_expect(paused and saved.get("phase")=="travel","Mount not restored while paused")
	if saved.is_empty(): return
	var member: Dictionary = tribe.member_record(saved.resident_id)
	var goal: Dictionary = member.destination.duplicate()
	await _frames(5)
	_expect(saved==Journey.trip(tribe.village()),"Offline or paused progress")
	flow.resume()
	if not await _wait_for_tribe("mounted reload"): return
	var ride: Node = tribe.riding
	var host: Node = tribe.domestication
	await _work_until("dismount",func() -> bool: return ride.job().get("phase")=="dismount",13000)
	_expect(ride.job().get("phase")=="dismount" and saves.save_now(),"No dismount after cold restart")
	await _work_until("arrival",func() -> bool: return ride.job().is_empty(),5000)
	var mount: CharacterBody3D = host.actor_for(saved.animal_id)
	var actor: CharacterBody3D = tribe.actors[saved.resident_id]
	var dest := Ground.resolve(tribe,goal)
	_expect(mount.global_position.distance_to(dest)<0.85 and actor.global_position.distance_to(dest)<2.5,"Stopped short of destination")
	_expect(ride.job().is_empty() and ride.seat==null and tribe.member_record(saved.resident_id).order=="wait","Rider or ownership not released")
	_expect(actor.global_position.distance_to(mount.global_position)>1.0 and Ground.dry(actor,actor.global_position),"Unsafe exit")
	_expect(host.controller.registry.animals.size()==1 and saves.save_now(),"Duplicate animal or invalid final save")
	tribe.select_member(saved.resident_id)
	var back: Vector3 = mount.global_position + mount.global_basis.z * 9.0
	_expect(ride.aim(saved.animal_id) and ride.confirm(back),"Cannot remount")
	await _work_until("return",func() -> bool: return ride.job().get("phase")=="travel",8000)
	_expect(ride.job().get("phase")=="travel" and ride.stop(),"Cannot interrupt a moving ride")
	await _work_until("safe exit",func() -> bool: return ride.job().is_empty(),5000)
	_expect(ride.job().is_empty() and actor.global_position.distance_to(mount.global_position)>1 and mount.global_position.distance_to(back)>5,"Cancel advanced to goal")
	_expect(saves.save_now(),"Cancelled trip cannot be saved")
	# The original player character can ride too. Death is a single transaction
	# with the existing animal registry, including a real last safe exit.
	var leader: String = tribe.village().members[0].id
	tribe.select_member(leader)
	_expect(ride.aim(saved.animal_id) and ride.confirm(back),"Cannot mount with the other resident")
	await _work_until("leader ride",func() -> bool: return ride.job().get("phase")=="travel",10000)
	_expect(ride.job().get("phase")=="travel" and host.damage_animal(saved.animal_id,100.0),"Failed live animal loss")
	var survivor: CharacterBody3D = tribe.actors[leader]
	_expect(ride.job().is_empty() and ride.seat==null and tribe.member_record(leader).order=="wait" and mount.is_dead,"Animal loss left an active rider")
	_expect(mount.get("carcass_food_remaining")==0.0,"Domestic death must not create a harvestable wildlife carcass")
	_expect(survivor.global_position.distance_to(mount.global_position)>1.0 and Ground.dry(survivor,survivor.global_position) and saves.save_now(),"No safe release on animal loss")
