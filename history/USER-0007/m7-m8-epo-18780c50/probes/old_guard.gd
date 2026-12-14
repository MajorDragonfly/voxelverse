extends SceneTree
const Atomic = preload("res://core/persistence/atomic_json.gd")
const PATH = "user://legacy.json"
const FUTURE = "user://later.json"
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var saves := root.get_node("SaveGameService")
	var state := root.get_node("GameState")
	saves.autosave_enabled = false
	state.set_process(false)
	saves.session_managed = true
	saves.session_active = true
	if saves.SAVE_SCHEMA == 10:
		var old = saves._read_save("user://before.json")
		old.schema = 10
		if Atomic.write(PATH,old,false)!=OK or not saves.load_now(PATH) or not saves.save_now(PATH): 
			print("LEGACY ERROR ",saves.last_error)
			quit(1)
			return
		var prev := FileAccess.get_file_as_string(PATH)
		var primary := FileAccess.get_file_as_string(FUTURE)
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(PATH),ProjectSettings.globalize_path(FUTURE+".bak"))!=OK:
			quit(2)
			return
		print("GENUINE PREDECESSOR WRITER ",saves.SAVE_SCHEMA, " PHASE ",state.current_phase)
		var safe: bool = not saves.load_now(FUTURE) and not saves.save_now(FUTURE) and primary==FileAccess.get_file_as_string(FUTURE) and prev==FileAccess.get_file_as_string(FUTURE+".bak")
		print("OLDER READER BLOCKED AND BOTH BYTE STREAMS RETAINED ",safe)
		await preload("res://core/runtime_shutdown.gd").finish(self,0 if safe else 3)
	else:
		var before := FileAccess.get_file_as_string(PATH)
		var old = saves._read_save(PATH)
		if not saves.load_now(PATH):
			print("LOAD FAILED ",saves.last_error)
			quit(4)
			return
		if not saves.save_now(PATH): 
			print("SAVE FAILED ",saves.last_error)
			quit(6)
			return
		var newdata = saves._read_save(PATH)
		var kept: bool = state.current_phase==2 and old.schema==10 and newdata.schema==11 and before==saves._read_save(PATH+".schema10.backup.json").get("legacy_save_text") and Atomic.stringify(old.game_state.campaign.bodies,"")==Atomic.stringify(newdata.game_state.campaign.bodies,"") and old.game_state.campaign.completed_transitions==newdata.game_state.campaign.completed_transitions
		print("READ VERSION ",old.schema, " WROTE ",newdata.schema, " PHASE ",state.current_phase," ORIGINAL BACKUP ",before==saves._read_save(PATH+".schema10.backup.json").get("legacy_save_text")," CAMPAIGN AND VILLAGES ",kept," ",saves.last_error)
		await preload("res://core/runtime_shutdown.gd").finish(self,0 if kept else 5)
