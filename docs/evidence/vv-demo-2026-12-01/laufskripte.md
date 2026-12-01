# Originalskripte für den physischen Lauf

Der SHA-256 der drei Godot-Skripte steht bei den jeweiligen Läufen in `lauf-und-spielstand.json`. Der Python-Starter legt für jede Ausführung ein eigenes Datenverzeichnis an. Er übernimmt beim Fortsetzen eine Kopie des früheren Laufstands.

## starter

```python
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import shutil

parser = argparse.ArgumentParser()
parser.add_argument("project", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--godot", type=Path, default=Path(__file__).parent / "godot_engine/Godot_v4.6.3-stable_linux.x86_64")
parser.add_argument("--resume-userdata", type=Path)
parser.add_argument("--history-snapshot", type=str)
args = parser.parse_args()
project = args.project.resolve()
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=False)
sys.path.insert(0, str(project / "tools"))
from validation_support import isolated_env

probe = Path(__file__).with_suffix(".gd").resolve()
editor = args.godot.resolve()
if args.resume_userdata:
    shutil.copytree(args.resume_userdata.resolve(), output / 'userdata')
env = isolated_env(output / "userdata")
def git(*a):
    return subprocess.check_output(["git", "-C", str(project), *a], text=True).strip()

source = {"commit":git("rev-parse","HEAD"), "tree":git("rev-parse","HEAD^{tree}"), "status":git("status","--porcelain"), "godot":subprocess.check_output([str(editor),"--version"],text=True).strip(), "probe_sha256":hashlib.sha256(probe.read_bytes()).hexdigest()}
command = [str(editor), "--headless", "--path", str(project), "--script", str(probe), "--", str(output)]
if args.resume_userdata:
    source['resume_userdata'] = str(args.resume_userdata.resolve())
    command.append('resume')
if args.history_snapshot:
    if not args.resume_userdata or Path(args.history_snapshot).name != args.history_snapshot:
        parser.error('A history filename requires an existing progress checkpoint')
    source['history_snapshot'] = args.history_snapshot
    command.append(args.history_snapshot)
source["command"] = command
(output/"source.json").write_text(json.dumps(source,indent=2)+"\n")
shutil.copy2(probe, output / probe.name)
with (output/"engine.log").open("w") as log:
    process = subprocess.run(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=1000)
text = (output/"engine.log").read_text()
if process.returncode or "SCRIPT ERROR:" in text or "ERROR:" in text:
    print(text[-11000:])
    sys.exit(process.returncode or 1)
if not (output/"walk.jsonl").exists():
    sys.exit("No evidence")
summary=json.loads((output/"walk.jsonl").read_text().splitlines()[-1])
print(json.dumps(summary))
sys.exit(0 if summary.get("passed") else 1)
```

## expedition-walk-run

```gdscript
extends SceneTree

const SurfaceMap = preload("res://core/map/surface_map_projection.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const MAIN_MENU = "res://ui/frontend/main_menu.tscn"
const FOREST = Vector2(729, 25)
const SHORE = Vector2(671, 64)
const WATER = Vector2(669, 64)
const AVOID_LAKE = Vector2(671, 30)
var projection := SurfaceMap.new()
var errors: Array[String] = []
var reached: Array[String] = []
var player: CharacterBody3D
var flow: Node
var saves: Node
var state: Node
var out: String
var trace: FileAccess
var start_us: int
var last_log: int
var drink_events: int
var health_at_start: float
var elapsed_at_start: float
var phase_name := "menu"
var entry := ""

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	trace = FileAccess.open(out.path_join("walk.jsonl"), FileAccess.WRITE)
	Engine.max_fps = 60
	start_us = Time.get_ticks_usec()
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	flow = root.get_node("SessionFlow")
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	await process_frame
	var menu: Node = current_scene
	menu.find_child("NewGame", true, false).pressed.emit()
	var begin: Node = menu.find_child("BeginCreatureExpedition", true, false)
	if begin == null:
		menu.find_child("WorldSeed", true, false).text = "15838"
		begin = menu.find_child("Begin", true, false)
	entry = str(begin.name)
	begin.pressed.emit()
	if not await _ready_world():
		await _finish()
		return
	player = current_scene.player
	player.guidance_action.connect(_observe)
	var body: Dictionary = state.get_current_body_record()
	projection.configure(body.surface_context.spawn, current_scene.terrain.surface.body.radius)
	health_at_start = player.current_health
	elapsed_at_start = state.campaign.data.elapsed_seconds
	phase_name = "nest"
	_log({"targets": {"forest": _describe_at(FOREST), "shore": _describe_at(SHORE), "water": _describe_at(WATER)}, "entry": entry, "identity": body.id})
	if await _walk("forest", FOREST, 2.5):
		var forest: Dictionary = current_scene.adapter.sample(player.location())
		var foliage := _near_tree()
		_log({"forest_biome": forest.biome, "local_tree": foliage})
		if forest.biome not in ["forest", "dense_forest"] or forest.water:
			errors.append("No dry forest under the physical player at the forest target")
	if errors.is_empty() and await _walk("shore", SHORE, 0.85):
		await _drink()
	if errors.is_empty() and await _walk("leave_lakeshore", AVOID_LAKE, 2.5):
		await _walk("home", Vector2.ZERO, 4.0)
	if errors.is_empty():
		await _reload_position()
	await _finish()

func _ready_world() -> bool:
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://main/spherical_campaign.tscn" and current_scene.world_initialized and not flow.loading:
			return true
	errors.append("Regular campaign did not reach ready state: " + str(saves.last_error))
	return false

func _observe(action: String, _value: float) -> void:
	if action == "drink": drink_events += 1

func _describe_at(at: Vector2) -> Dictionary:
	var loc: Dictionary = projection.address_at(at)
	var value: Dictionary = current_scene.adapter.sample(loc)
	return {"offset_m": [at.x,at.y], "face":loc.face, "u":loc.u, "v":loc.v, "biome":value.biome, "height": value.height, "water":value.water, "water_depth":float(value.water_level)-float(value.height)}

func _walk(label: String, dest: Vector2, margin: float) -> bool:
	phase_name = label
	var next_steer: int = 0
	var best := INF
	var last_improved := Time.get_ticks_msec()
	var last_jump: int = 0
	var target: Dictionary = projection.address_at(dest)
	var delta_terrain: Dictionary = current_scene.adapter.sample(target)
	target.height = delta_terrain.height
	var turn_direction := Vector3.ZERO
	while true:
		await process_frame
		if player.is_dead:
			errors.append("Player died during " + label)
			break
		var loc: Dictionary = player.location()
		var offset: Vector2 = projection.project(loc)
		var remaining: float = offset.distance_to(dest)
		if remaining <= margin:
			reached.append(label)
			Input.action_release("move_forward")
			Input.action_release("jump")
			_log({"reached": label, "distance_to_target_m":remaining})
			return true
		var now := Time.get_ticks_msec()
		if remaining < best - 1.0:
			best = remaining
			last_improved = now
		var stalled: int = now - last_improved
		if stalled > 28000:
			errors.append("No forward progress for 28 wall seconds during " + label)
			_log({"blocked_m":remaining, "colliders":_colliders()})
			break
		if now >= next_steer:
			next_steer = now + 140
			var up: Vector3 = current_scene.adapter.up_at(loc)
			var direct: Vector3 = (current_scene.adapter.to_local(target)-player.global_position).slide(up).normalized()
			var side := 1.0 if stalled < 9000 or stalled >= 18000 else -1.0
			if stalled > 2800 and not player.waiting_for_terrain:
				direct = direct.rotated(up, side * (0.85 if stalled < 18000 else 1.1))
			turn_direction = Steering.choose(player, direct, player.maximum_step_height, side, minf(1.0, remaining))
			if turn_direction.is_zero_approx():
				# Keep giving normal directional input to allow the player to request streaming.
				turn_direction = direct
			player.global_basis = Cube.frame(up, turn_direction)
			Input.action_press("move_forward")
			Input.action_release("jump")
			if stalled > 1200 and not player.waiting_for_terrain and player.is_on_floor() and now-last_jump > 1200:
				Input.action_press("jump")
				last_jump = now
		if now - last_log > 8000:
			last_log = now
			_log({"remaining_m":remaining, "no_progress_seconds":stalled/1000.0})
	Input.action_release("move_forward")
	Input.action_release("jump")
	return false

func _drink() -> void:
	phase_name = "drink"
	var target: Dictionary = projection.address_at(WATER)
	var floor: Dictionary = current_scene.adapter.sample(target)
	target.height = floor.height
	var hit: Vector3 = current_scene.adapter.to_local(target)
	var viable: Dictionary = player.reachable_drink_source(hit)
	_log({"reachable_water":not viable.is_empty(), "thirst_before":player.current_thirst, "target": _describe_at(WATER)})
	if viable.is_empty():
		errors.append("Normal player considers the marked freshwater unreachable from the bank")
		return
	# Try the production primary action first, with the camera looking from the dry shore.
	var up: Vector3 = player.up_direction
	player.global_basis = Cube.frame(up, (hit-player.global_position).slide(up).normalized())
	var aim: Vector3 = hit - player.camera_pivot.global_position
	var aim_pitch := clampf(atan2(aim.dot(up), aim.slide(up).length()), -0.85, 0.5)
	for pitch: float in [aim_pitch, -0.40, -0.55, -0.70, -0.82]:
		player.camera_pivot.rotation.x = pitch
		for i in range(3): await physics_frame
		player._try_primary_action()
		if drink_events > 0: break
	_log({"ordinary_primary_drink_events":drink_events, "thirst_after":player.current_thirst})
	if drink_events == 0:
		errors.append("Usable freshwater was within reach but physical primary action did not drink")
	else:
		reached.append("drink")

func _near_tree() -> Dictionary:
	var result := {"published_instances":0,"nearest_m":-1.0}
	for node: Node in current_scene.flora.find_children("*", "MultiMeshInstance3D", true, false):
		var asset: String = str(node.get_meta("asset", ""))
		if asset not in ["ancient_oak_v2", "tall_pine_v2"]: continue
		var mm: MultiMesh = node.multimesh
		if mm == null: continue
		result.published_instances += mm.instance_count
		for i in range(mm.instance_count):
			var position: Vector3 = node.to_global(mm.get_instance_transform(i).origin)
			var d: float = player.global_position.distance_to(position)
			if result.nearest_m < 0.0 or result.nearest_m > d:
				result.nearest_m = d
				result["asset"] = asset
	return result

func _colliders() -> Array:
	var result: Array = []
	for i in range(player.get_slide_collision_count()):
		var collider: Object = player.get_slide_collision(i).get_collider()
		if collider is Node: result.append(str(collider.get_path()))
	return result

func _reload_position() -> void:
	phase_name = "save_reload"
	flow.toggle_pause()
	if not saves.save_now():
		errors.append("SaveGameService could not save the traversal: " + str(saves.last_error))
		return
	var slot: String = saves.save_path
	var at := projection.project(saves._read_save(slot).player.surface_address)
	flow.return_to_title()
	var deadline := Time.get_ticks_msec() + 120000
	while current_scene == null or current_scene.scene_file_path != MAIN_MENU:
		if Time.get_ticks_msec() >= deadline:
			errors.append("Return to title timed out")
			return
		await process_frame
	flow.load_game(slot)
	if not await _ready_world(): return
	player = current_scene.player
	var distance: float = projection.project(player.location()).distance_to(at)
	_log({"reloaded_m":distance, "same_slot": saves.save_path == slot})
	if distance > 0.35 or saves.save_path != slot:
		errors.append("Reload did not preserve the position or slot")
	else:
		reached.append("save_reload")

func _log(extra: Dictionary) -> void:
	var record := {"stage":phase_name,"wall_s":(Time.get_ticks_usec()-start_us)/1000000.0}
	if is_instance_valid(player) and player.is_inside_tree() and is_instance_valid(current_scene) and current_scene.has_meta("campaign_surface"):
		var loc: Dictionary = player.location()
		var at: Vector2 = projection.project(loc)
		record.merge({"at":[at.x,at.y], "body_address":loc, "health":player.current_health, "thirst":player.current_thirst,"hunger":player.current_hunger,"terrain_wait":player.waiting_for_terrain, "dead":player.is_dead, "traveled_m":player.traveled,"simulation_s":float(state.campaign.data.elapsed_seconds)-elapsed_at_start})
	record.merge(extra,true)
	trace.store_line(JSON.stringify(record))
	trace.flush()
	print("EXPEDITION_WALK ", JSON.stringify(record))

func _finish() -> void:
	Input.action_release("move_forward")
	Input.action_release("jump")
	_log({"passed":errors.is_empty(), "errors":errors,"reached":reached,"timescale":Engine.time_scale,"physics_ticks":Engine.physics_ticks_per_second})
	trace.close()
	await Shutdown.finish(self,0 if errors.is_empty() else 1)
```

## expedition-recover

```gdscript
extends SceneTree

const SurfaceMap = preload("res://core/map/surface_map_projection.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const MAIN_MENU = "res://ui/frontend/main_menu.tscn"
const FOREST = Vector2(729, 25)
const SHORE = Vector2(671, 64)
const WATER = Vector2(669, 64)
const AVOID_LAKE = Vector2(671, 30)
var projection := SurfaceMap.new()
var errors: Array[String] = []
var reached: Array[String] = []
var player: CharacterBody3D
var flow: Node
var saves: Node
var state: Node
var out: String
var trace: FileAccess
var start_us: int
var last_log: int
var drink_events: int
var health_at_start: float
var elapsed_at_start: float
var phase_name := "menu"
var entry := ""
var last_seam_report := -2000

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	trace = FileAccess.open(out.path_join("walk.jsonl"), FileAccess.WRITE)
	Engine.max_fps = 60
	start_us = Time.get_ticks_usec()
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	flow = root.get_node("SessionFlow")
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	await process_frame
	var menu: Node = current_scene
	var resume_checkpoint := OS.get_cmdline_user_args().has("resume")
	if resume_checkpoint:
		entry = "Continue physical save"
		var latest: Dictionary = flow.latest_slot()
		if latest.is_empty():
			errors.append("No real physical campaign checkpoint to resume")
			await _finish()
			return
		menu.find_child("Continue", true, false).pressed.emit()
	else:
		menu.find_child("NewGame", true, false).pressed.emit()
		var begin: Node = menu.find_child("BeginCreatureExpedition", true, false)
		if begin == null:
			menu.find_child("WorldSeed", true, false).text = "15838"
			begin = menu.find_child("Begin", true, false)
		entry = str(begin.name)
		begin.pressed.emit()
	if not await _ready_world():
		await _finish()
		return
	player = current_scene.player
	player.guidance_action.connect(_observe)
	var body: Dictionary = state.get_current_body_record()
	projection.configure(body.surface_context.spawn, current_scene.terrain.surface.body.radius)
	health_at_start = player.current_health
	elapsed_at_start = state.campaign.data.elapsed_seconds
	if resume_checkpoint:
		phase_name = "resume_at_stall"
		_log({"entry":entry, "campaign_elapsed":elapsed_at_start, "slot":saves.save_path})
		var south := projection.project(player.location()).y
		if not await _walk("resume_cross_west", Vector2(123, south), 2.5, true):
			if player.is_dead:
				await _finish()
				return
			_log({"failed_straight_attempt":errors.duplicate()})
			errors.clear()
			if await _walk("retrace_to_north", Vector2(150,0), 2.5):
				await _walk("cross_at_outbound_track", Vector2(126,0), 2.5)
		if errors.is_empty(): await _walk("home",Vector2.ZERO,4.0)
		if errors.is_empty(): await _reload_position()
		await _finish()
		return
	phase_name = "nest"
	_log({"targets": {"forest": _describe_at(FOREST), "shore": _describe_at(SHORE), "water": _describe_at(WATER)}, "entry": entry, "identity": body.id})
	if await _walk("forest", FOREST, 2.5):
		var forest: Dictionary = current_scene.adapter.sample(player.location())
		var foliage := _near_tree()
		_log({"forest_biome": forest.biome, "local_tree": foliage})
		if forest.biome not in ["forest", "dense_forest"] or forest.water:
			errors.append("No dry forest under the physical player at the forest target")
	if errors.is_empty() and await _walk("shore", SHORE, 0.85):
		await _drink()
	if errors.is_empty() and await _walk("leave_lakeshore", AVOID_LAKE, 2.5):
		await _walk("home", Vector2.ZERO, 4.0)
	if errors.is_empty():
		await _reload_position()
	await _finish()

func _ready_world() -> bool:
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://main/spherical_campaign.tscn" and current_scene.world_initialized and not flow.loading:
			return true
	errors.append("Regular campaign did not reach ready state: " + str(saves.last_error))
	return false

func _observe(action: String, _value: float) -> void:
	if action == "drink": drink_events += 1

func _describe_at(at: Vector2) -> Dictionary:
	var loc: Dictionary = projection.address_at(at)
	var value: Dictionary = current_scene.adapter.sample(loc)
	return {"offset_m": [at.x,at.y], "face":loc.face, "u":loc.u, "v":loc.v, "biome":value.biome, "height": value.height, "water":value.water, "water_depth":float(value.water_level)-float(value.height)}

func _walk(label: String, dest: Vector2, margin: float, straight_input: bool = false) -> bool:
	phase_name = label
	var next_steer: int = 0
	var best := INF
	var last_improved := Time.get_ticks_msec()
	var last_jump: int = 0
	var target: Dictionary = projection.address_at(dest)
	var delta_terrain: Dictionary = current_scene.adapter.sample(target)
	target.height = delta_terrain.height
	var turn_direction := Vector3.ZERO
	while true:
		await process_frame
		if player.is_dead:
			errors.append("Player died during " + label)
			break
		var loc: Dictionary = player.location()
		var offset: Vector2 = projection.project(loc)
		var remaining: float = offset.distance_to(dest)
		if offset.x >= 125.0 and offset.x <= 165.0 and Time.get_ticks_msec()-last_seam_report > 2600:
			last_seam_report = Time.get_ticks_msec()
			_report_seam(offset)
		if remaining <= margin:
			reached.append(label)
			Input.action_release("move_forward")
			Input.action_release("jump")
			_log({"reached": label, "distance_to_target_m":remaining})
			return true
		var now := Time.get_ticks_msec()
		if remaining < best - 1.0:
			best = remaining
			last_improved = now
		var stalled: int = now - last_improved
		if stalled > 28000:
			errors.append("No forward progress for 28 wall seconds during " + label)
			_log({"blocked_m":remaining, "colliders":_colliders()})
			break
		if now >= next_steer:
			next_steer = now + 140
			var up: Vector3 = current_scene.adapter.up_at(loc)
			var direct: Vector3 = (current_scene.adapter.to_local(target)-player.global_position).slide(up).normalized()
			var side := 1.0 if stalled < 9000 or stalled >= 18000 else -1.0
			if not straight_input and stalled > 2800 and not player.waiting_for_terrain:
				direct = direct.rotated(up, side * (0.85 if stalled < 18000 else 1.1))
			turn_direction = direct if straight_input else Steering.choose(player, direct, player.maximum_step_height, side, minf(1.0, remaining))
			if turn_direction.is_zero_approx():
				# Keep giving normal directional input to allow the player to request streaming.
				turn_direction = direct
			player.global_basis = Cube.frame(up, turn_direction)
			Input.action_press("move_forward")
			Input.action_release("jump")
			if not straight_input and stalled > 1200 and not player.waiting_for_terrain and player.is_on_floor() and now-last_jump > 1200:
				Input.action_press("jump")
				last_jump = now
		if now - last_log > 8000:
			last_log = now
			_log({"remaining_m":remaining, "no_progress_seconds":stalled/1000.0})
	Input.action_release("move_forward")
	Input.action_release("jump")
	return false

func _report_seam(at: Vector2) -> void:
	var terrain: Node = current_scene.terrain
	var adapter: RefCounted = current_scene.adapter
	var nearest: Array = terrain._nearest(terrain.leaves, player.up_direction)
	var points: Array = []
	for x: float in [138.0,145.5,145.9,146.05,146.4,148.0,154.0]:
		var address: Dictionary = projection.address_at(Vector2(x,at.y))
		var sample: Dictionary = adapter.sample(address)
		address.height = sample.height
		var local: Vector3 = adapter.to_local(address)
		var normal: Vector3 = adapter.up_at(address)
		var q := PhysicsRayQueryParameters3D.create(local+normal*6.0,local-normal*4.0, 1)
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
		var tile: Dictionary = terrain.layout.find_at(0,address.u,address.v,terrain.leaves)
		var active: Node = terrain.active.get(tile.get("id",""))
		var data := {"east":x, "field_height":float(sample.height), "wet":sample.water,
			"ready":adapter.collision_ready(address), "physical_ray_hit":not hit.is_empty(), "tile":tile.get("id",""),
			"cell_m":float(tile.get("width",0.0))*terrain.surface.body.radius/16.0,
			"active":active!=null, "wanted":tile.get("id","") in nearest, "owner_active_same":active!=null and active==tile.get("collider"),
			"scheduled_for_collision":tile.get("id","") in terrain._collision_pending}
		if not hit.is_empty():
			data["surface_height"] = Cube.from_cartesian(address.body_id, Cube.global_position(hit.position,terrain.origin),terrain.surface.body.radius).height
			data["surface_normal"] = normal.dot(hit.normal)
			data["collision_path"] = str(hit.collider.get_path())
		points.append(data)
	var west: Vector3 = (adapter.to_local(projection.address_at(at-Vector2(2,0))) - player.global_position).slide(player.up_direction).normalized()
	var obstacle_hits: Array = []
	for distance: float in [0.2,0.65,1.1]:
		var collision := KinematicCollision3D.new()
		var blocked := player.test_move(player.global_transform, west*distance, collision)
		var obstacle := {"distance_m":distance,"blocked":blocked}
		if blocked: obstacle["object"] = str(collision.get_collider().get_path()); obstacle["normal_up"] = collision.get_normal().dot(player.up_direction)
		obstacle_hits.append(obstacle)
	var window: Dictionary = terrain.streaming_diagnostics()
	window.erase("operations")
	window.erase("max_operation_usec")
	for member: String in ["_requested_direction","_focus_direction","_last_query_direction","_collision_direction"]:
		var d: Vector3 = terrain.get(member)
		var a := Cube.from_direction(adapter.terrain.surface.body.id,[d.x,d.y,d.z])
		var xy := projection.project(a)
		window[member] = [xy.x,xy.y]
	window["staging_gen"] = terrain._staging_generation
	window["waiting_for_publish"] = terrain.publish_deferrals
	_log({"seam_points":points,"west_sweep":obstacle_hits,"stream":window,"slide_colliders":_colliders(),"velocity":str(player.get_real_velocity()),"physical_floor":player.is_on_floor()})

func _drink() -> void:
	phase_name = "drink"
	var target: Dictionary = projection.address_at(WATER)
	var floor: Dictionary = current_scene.adapter.sample(target)
	target.height = floor.height
	var hit: Vector3 = current_scene.adapter.to_local(target)
	var viable: Dictionary = player.reachable_drink_source(hit)
	_log({"reachable_water":not viable.is_empty(), "thirst_before":player.current_thirst, "target": _describe_at(WATER)})
	if viable.is_empty():
		errors.append("Normal player considers the marked freshwater unreachable from the bank")
		return
	# Try the production primary action first, with the camera looking from the dry shore.
	var up: Vector3 = player.up_direction
	player.global_basis = Cube.frame(up, (hit-player.global_position).slide(up).normalized())
	var aim: Vector3 = hit - player.camera_pivot.global_position
	var aim_pitch := clampf(atan2(aim.dot(up), aim.slide(up).length()), -0.85, 0.5)
	for pitch: float in [aim_pitch, -0.40, -0.55, -0.70, -0.82]:
		player.camera_pivot.rotation.x = pitch
		for i in range(3): await physics_frame
		player._try_primary_action()
		if drink_events > 0: break
	_log({"ordinary_primary_drink_events":drink_events, "thirst_after":player.current_thirst})
	if drink_events == 0:
		errors.append("Usable freshwater was within reach but physical primary action did not drink")
	else:
		reached.append("drink")

func _near_tree() -> Dictionary:
	var result := {"published_instances":0,"nearest_m":-1.0}
	for node: Node in current_scene.find_children("*", "MultiMeshInstance3D", true, false):
		var asset: String = str(node.get_meta("asset", ""))
		if asset not in ["ancient_oak_v2", "tall_pine_v2"]: continue
		var mm: MultiMesh = node.multimesh
		if mm == null: continue
		result.published_instances += mm.instance_count
		for i in range(mm.instance_count):
			var position: Vector3 = node.to_global(mm.get_instance_transform(i).origin)
			var d: float = player.global_position.distance_to(position)
			if result.nearest_m < 0.0 or result.nearest_m > d:
				result.nearest_m = d
				result["asset"] = asset
	return result

func _colliders() -> Array:
	var result: Array = []
	for i in range(player.get_slide_collision_count()):
		var collider: Object = player.get_slide_collision(i).get_collider()
		if collider is Node: result.append(str(collider.get_path()))
	return result

func _reload_position() -> void:
	phase_name = "save_reload"
	flow.toggle_pause()
	if not saves.save_now():
		errors.append("SaveGameService could not save the traversal: " + str(saves.last_error))
		return
	var slot: String = saves.save_path
	var at := projection.project(saves._read_save(slot).player.surface_address)
	flow.return_to_title()
	var deadline := Time.get_ticks_msec() + 120000
	while current_scene == null or current_scene.scene_file_path != MAIN_MENU:
		if Time.get_ticks_msec() >= deadline:
			errors.append("Return to title timed out")
			return
		await process_frame
	flow.load_game(slot)
	if not await _ready_world(): return
	player = current_scene.player
	var distance: float = projection.project(player.location()).distance_to(at)
	_log({"reloaded_m":distance, "same_slot": saves.save_path == slot})
	if distance > 0.35 or saves.save_path != slot:
		errors.append("Reload did not preserve the position or slot")
	else:
		reached.append("save_reload")

func _log(extra: Dictionary) -> void:
	var record := {"stage":phase_name,"wall_s":(Time.get_ticks_usec()-start_us)/1000000.0}
	if is_instance_valid(player) and player.is_inside_tree() and is_instance_valid(current_scene) and current_scene.has_meta("campaign_surface"):
		var loc: Dictionary = player.location()
		var at: Vector2 = projection.project(loc)
		record.merge({"at":[at.x,at.y], "body_address":loc, "health":player.current_health, "thirst":player.current_thirst,"hunger":player.current_hunger,"terrain_wait":player.waiting_for_terrain, "dead":player.is_dead, "traveled_m":player.traveled,"simulation_s":float(state.campaign.data.elapsed_seconds)-elapsed_at_start})
	record.merge(extra,true)
	trace.store_line(JSON.stringify(record))
	trace.flush()
	print("EXPEDITION_WALK ", JSON.stringify(record))

func _finish() -> void:
	Input.action_release("move_forward")
	Input.action_release("jump")
	_log({"passed":errors.is_empty(), "errors":errors,"reached":reached,"timescale":Engine.time_scale,"physics_ticks":Engine.physics_ticks_per_second})
	trace.close()
	await Shutdown.finish(self,0 if errors.is_empty() else 1)
```

## expedition-history-west

```gdscript
extends SceneTree

const SurfaceMap = preload("res://core/map/surface_map_projection.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Steering = preload("res://creatures/ai/wildlife_steering.gd")
const Shutdown = preload("res://core/runtime_shutdown.gd")
const MAIN_MENU = "res://ui/frontend/main_menu.tscn"
const FOREST = Vector2(729, 25)
const SHORE = Vector2(671, 64)
const WATER = Vector2(669, 64)
const AVOID_LAKE = Vector2(671, 30)
var projection := SurfaceMap.new()
var errors: Array[String] = []
var reached: Array[String] = []
var player: CharacterBody3D
var flow: Node
var saves: Node
var state: Node
var out: String
var trace: FileAccess
var start_us: int
var last_log: int
var drink_events: int
var health_at_start: float
var elapsed_at_start: float
var phase_name := "menu"
var entry := ""
var last_seam_report := -2000
var from_history := false
var input_counts := {"forward_holds":0, "jump_presses":0, "explicit_save_requests":0, "title_returns":0, "reloads":0}
var guided_actions := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	out = OS.get_cmdline_user_args()[0]
	trace = FileAccess.open(out.path_join("walk.jsonl"), FileAccess.WRITE)
	Engine.max_fps = 60
	start_us = Time.get_ticks_usec()
	saves = root.get_node("SaveGameService")
	state = root.get_node("GameState")
	flow = root.get_node("SessionFlow")
	change_scene_to_file(MAIN_MENU)
	await scene_changed
	await process_frame
	var menu: Node = current_scene
	var resume_checkpoint := OS.get_cmdline_user_args().has("resume")
	if resume_checkpoint:
		entry = "Continue physical save"
		var latest: Dictionary = flow.latest_slot()
		if latest.is_empty():
			errors.append("No real physical campaign checkpoint to resume")
			await _finish()
			return
		from_history = OS.get_cmdline_user_args().size() == 3
		if from_history:
			var basename: String = OS.get_cmdline_user_args()[2]
			var history: String = str(latest.path) + ".history/" + basename
			var restored: String = saves.restore_slot_copy(latest.path,history,"Wiederaufnahme ab Rückweg")
			if restored.is_empty():
				errors.append("Could not restore the genuine history checkpoint: " + str(saves.last_error))
				await _finish()
				return
			entry = "Load restored history #7"
			flow.load_game(restored)
		else:
			menu.find_child("Continue", true, false).pressed.emit()
	else:
		menu.find_child("NewGame", true, false).pressed.emit()
		var begin: Node = menu.find_child("BeginCreatureExpedition", true, false)
		if begin == null:
			menu.find_child("WorldSeed", true, false).text = "15838"
			begin = menu.find_child("Begin", true, false)
		entry = str(begin.name)
		begin.pressed.emit()
	if not await _ready_world():
		await _finish()
		return
	player = current_scene.player
	player.guidance_action.connect(_observe)
	var body: Dictionary = state.get_current_body_record()
	projection.configure(body.surface_context.spawn, current_scene.terrain.surface.body.radius)
	health_at_start = player.current_health
	elapsed_at_start = state.campaign.data.elapsed_seconds
	if resume_checkpoint:
		phase_name = "resume_at_stall"
		if from_history: phase_name = "resume_from_history"
		_log({"entry":entry, "campaign_elapsed":elapsed_at_start, "slot":saves.save_path})
		if from_history:
			_log({"loaded_near_scenery":_near_tree(), "forest_target_in_distant_set":_distant_forest()})
			if await _walk("history_approach", Vector2(231,28), 2.5):
				if await _walk("history_west_crossing", Vector2(119,19), 2.5, true):
					await _walk("home",Vector2.ZERO,4.0)
			if errors.is_empty(): await _reload_position()
			await _finish()
			return
		var south := projection.project(player.location()).y
		if not await _walk("resume_cross_west", Vector2(123, south), 2.5, true):
			if player.is_dead:
				await _finish()
				return
			_log({"failed_straight_attempt":errors.duplicate()})
			errors.clear()
			if await _walk("retrace_to_north", Vector2(150,0), 2.5):
				await _walk("cross_at_outbound_track", Vector2(126,0), 2.5)
		if errors.is_empty(): await _walk("home",Vector2.ZERO,4.0)
		if errors.is_empty(): await _reload_position()
		await _finish()
		return
	phase_name = "nest"
	_log({"targets": {"forest": _describe_at(FOREST), "shore": _describe_at(SHORE), "water": _describe_at(WATER)}, "entry": entry, "identity": body.id})
	if await _walk("forest", FOREST, 2.5):
		var forest: Dictionary = current_scene.adapter.sample(player.location())
		var foliage := _near_tree()
		_log({"forest_biome": forest.biome, "local_tree": foliage})
		if forest.biome not in ["forest", "dense_forest"] or forest.water:
			errors.append("No dry forest under the physical player at the forest target")
	if errors.is_empty() and await _walk("shore", SHORE, 0.85):
		await _drink()
	if errors.is_empty() and await _walk("leave_lakeshore", AVOID_LAKE, 2.5):
		await _walk("home", Vector2.ZERO, 4.0)
	if errors.is_empty():
		await _reload_position()
	await _finish()

func _ready_world() -> bool:
	var deadline := Time.get_ticks_msec() + 150000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://main/spherical_campaign.tscn" and current_scene.world_initialized and not flow.loading:
			return true
	errors.append("Regular campaign did not reach ready state: " + str(saves.last_error))
	return false

func _observe(action: String, _value: float) -> void:
	guided_actions[action] = int(guided_actions.get(action,0))+1
	if action == "drink": drink_events += 1

func _describe_at(at: Vector2) -> Dictionary:
	var loc: Dictionary = projection.address_at(at)
	var value: Dictionary = current_scene.adapter.sample(loc)
	return {"offset_m": [at.x,at.y], "face":loc.face, "u":loc.u, "v":loc.v, "biome":value.biome, "height": value.height, "water":value.water, "water_depth":float(value.water_level)-float(value.height)}

func _walk(label: String, dest: Vector2, margin: float, straight_input: bool = false) -> bool:
	phase_name = label
	var next_steer: int = 0
	var best := INF
	var last_improved := Time.get_ticks_msec()
	var last_jump: int = 0
	var target: Dictionary = projection.address_at(dest)
	var delta_terrain: Dictionary = current_scene.adapter.sample(target)
	target.height = delta_terrain.height
	var turn_direction := Vector3.ZERO
	while true:
		await process_frame
		if player.is_dead:
			errors.append("Player died during " + label)
			break
		var loc: Dictionary = player.location()
		var offset: Vector2 = projection.project(loc)
		var remaining: float = offset.distance_to(dest)
		var near_edge := offset.x >= 125.0 and offset.x <= 165.0
		var on_approach := from_history and offset.x > 165.0 and offset.x <= 445.0
		if (near_edge or on_approach) and Time.get_ticks_msec()-last_seam_report > (2600 if near_edge else 5300):
			last_seam_report = Time.get_ticks_msec()
			_report_seam(offset)
		if remaining <= margin:
			reached.append(label)
			Input.action_release("move_forward")
			Input.action_release("jump")
			_log({"reached": label, "distance_to_target_m":remaining})
			return true
		var now := Time.get_ticks_msec()
		if remaining < best - 1.0:
			best = remaining
			last_improved = now
		var stalled: int = now - last_improved
		if stalled > 28000:
			errors.append("No forward progress for 28 wall seconds during " + label)
			_log({"blocked_m":remaining, "colliders":_colliders()})
			break
		if now >= next_steer:
			next_steer = now + 140
			var up: Vector3 = current_scene.adapter.up_at(loc)
			var direct: Vector3 = (current_scene.adapter.to_local(target)-player.global_position).slide(up).normalized()
			var side := 1.0 if stalled < 9000 or stalled >= 18000 else -1.0
			if not straight_input and stalled > 2800 and not player.waiting_for_terrain:
				direct = direct.rotated(up, side * (0.85 if stalled < 18000 else 1.1))
			turn_direction = direct if straight_input else Steering.choose(player, direct, player.maximum_step_height, side, minf(1.0, remaining))
			if turn_direction.is_zero_approx():
				# Keep giving normal directional input to allow the player to request streaming.
				turn_direction = direct
			player.global_basis = Cube.frame(up, turn_direction)
			if not Input.is_action_pressed("move_forward"): input_counts.forward_holds += 1
			Input.action_press("move_forward")
			Input.action_release("jump")
			if not straight_input and stalled > 1200 and not player.waiting_for_terrain and player.is_on_floor() and now-last_jump > 1200:
				Input.action_press("jump")
				input_counts.jump_presses += 1
				last_jump = now
		if now - last_log > 8000:
			last_log = now
			_log({"remaining_m":remaining, "no_progress_seconds":stalled/1000.0})
	Input.action_release("move_forward")
	Input.action_release("jump")
	return false

func _report_seam(at: Vector2) -> void:
	var terrain: Node = current_scene.terrain
	var adapter: RefCounted = current_scene.adapter
	var nearest: Array = terrain._nearest(terrain.leaves, player.up_direction)
	var points: Array = []
	for x: float in [138.0,145.5,145.9,146.05,146.4,148.0,154.0]:
		var address: Dictionary = projection.address_at(Vector2(x,at.y))
		var sample: Dictionary = adapter.sample(address)
		address.height = sample.height
		var local: Vector3 = adapter.to_local(address)
		var normal: Vector3 = adapter.up_at(address)
		var q := PhysicsRayQueryParameters3D.create(local+normal*6.0,local-normal*4.0, 1)
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
		var tile: Dictionary = terrain.layout.find_at(0,address.u,address.v,terrain.leaves)
		var active: Node = terrain.active.get(tile.get("id",""))
		var data := {"east":x, "field_height":float(sample.height), "wet":sample.water,
			"ready":adapter.collision_ready(address), "physical_ray_hit":not hit.is_empty(), "tile":tile.get("id",""),
			"cell_m":float(tile.get("width",0.0))*terrain.surface.body.radius/16.0,
			"active":active!=null, "wanted":tile.get("id","") in nearest, "owner_active_same":active!=null and active==tile.get("collider"),
			"scheduled_for_collision":tile.get("id","") in terrain._collision_pending}
		if not hit.is_empty():
			data["surface_height"] = Cube.from_cartesian(address.body_id, Cube.global_position(hit.position,terrain.origin),terrain.surface.body.radius).height
			data["surface_normal"] = normal.dot(hit.normal)
			data["collision_path"] = str(hit.collider.get_path())
		points.append(data)
	var west: Vector3 = (adapter.to_local(projection.address_at(at-Vector2(2,0))) - player.global_position).slide(player.up_direction).normalized()
	var obstacle_hits: Array = []
	for distance: float in [0.2,0.65,1.1]:
		var collision := KinematicCollision3D.new()
		var blocked := player.test_move(player.global_transform, west*distance, collision)
		var obstacle := {"distance_m":distance,"blocked":blocked}
		if blocked: obstacle["object"] = str(collision.get_collider().get_path()); obstacle["normal_up"] = collision.get_normal().dot(player.up_direction)
		obstacle_hits.append(obstacle)
	var window: Dictionary = terrain.streaming_diagnostics()
	window.erase("operations")
	window.erase("max_operation_usec")
	for member: String in ["_requested_direction","_focus_direction","_last_query_direction","_collision_direction"]:
		var d: Vector3 = terrain.get(member)
		var a := Cube.from_direction(adapter.terrain.surface.body.id,[d.x,d.y,d.z])
		var xy := projection.project(a)
		window[member] = [xy.x,xy.y]
	window["staging_gen"] = terrain._staging_generation
	window["waiting_for_publish"] = terrain.publish_deferrals
	_log({"seam_points":points,"west_sweep":obstacle_hits,"stream":window,"slide_colliders":_colliders(),"velocity":str(player.get_real_velocity()),"physical_floor":player.is_on_floor()})

func _drink() -> void:
	phase_name = "drink"
	var target: Dictionary = projection.address_at(WATER)
	var floor: Dictionary = current_scene.adapter.sample(target)
	target.height = floor.height
	var hit: Vector3 = current_scene.adapter.to_local(target)
	var viable: Dictionary = player.reachable_drink_source(hit)
	_log({"reachable_water":not viable.is_empty(), "thirst_before":player.current_thirst, "target": _describe_at(WATER)})
	if viable.is_empty():
		errors.append("Normal player considers the marked freshwater unreachable from the bank")
		return
	# Try the production primary action first, with the camera looking from the dry shore.
	var up: Vector3 = player.up_direction
	player.global_basis = Cube.frame(up, (hit-player.global_position).slide(up).normalized())
	var aim: Vector3 = hit - player.camera_pivot.global_position
	var aim_pitch := clampf(atan2(aim.dot(up), aim.slide(up).length()), -0.85, 0.5)
	for pitch: float in [aim_pitch, -0.40, -0.55, -0.70, -0.82]:
		player.camera_pivot.rotation.x = pitch
		for i in range(3): await physics_frame
		player._try_primary_action()
		if drink_events > 0: break
	_log({"ordinary_primary_drink_events":drink_events, "thirst_after":player.current_thirst})
	if drink_events == 0:
		errors.append("Usable freshwater was within reach but physical primary action did not drink")
	else:
		reached.append("drink")

func _near_tree() -> Dictionary:
	var result := {"published_patches":current_scene.flora.patches.size(), "published_instances":0,"nearest_m":-1.0}
	for node: Node in current_scene.find_children("*", "MultiMeshInstance3D", true, false):
		var asset: String = str(node.get_meta("asset", ""))
		if asset not in ["ancient_oak_v2", "tall_pine_v2"]: continue
		var mm: MultiMesh = node.multimesh
		if mm == null: continue
		result.published_instances += mm.instance_count
		for i in range(mm.instance_count):
			var position: Vector3 = node.to_global(mm.get_instance_transform(i).origin)
			var d: float = player.global_position.distance_to(position)
			if result.nearest_m < 0.0 or result.nearest_m > d:
				result.nearest_m = d
				result["asset"] = asset
	return result

func _distant_forest() -> Dictionary:
	var data: Dictionary = current_scene.scenery._active
	var result := {"generated_visible_set":current_scene.scenery.generation_complete, "within_12m":0, "within_25m":0, "nearest_m":-1.0, "active_tree_batch_instances":0}
	if data.is_empty(): return result
	var children: Array = data.node.get_children()
	for i in range(mini(children.size(),data.batches.size())):
		var batch: Dictionary = data.batches[i]
		if str(batch.asset_id) not in ["ancient_oak_v2", "tall_pine_v2"]: continue
		var mesh: MultiMesh = children[i].multimesh
		result.active_tree_batch_instances += mesh.instance_count
		for t: Transform3D in batch.transforms:
			var loc := Cube.from_cartesian(projection.body_id,Cube.global_position(t.origin,data.anchor),projection.radius_m)
			var point := projection.project(loc)
			var d := point.distance_to(FOREST)
			if d < 12.0: result.within_12m += 1
			if d < 25.0: result.within_25m += 1
			if result.nearest_m < 0.0 or result.nearest_m > d:
				result.nearest_m = d
				result["nearest_offset_m"] = [point.x,point.y]
				result["nearest_asset"] = batch.asset_id
	return result

func _colliders() -> Array:
	var result: Array = []
	for i in range(player.get_slide_collision_count()):
		var collider: Object = player.get_slide_collision(i).get_collider()
		if collider is Node: result.append(str(collider.get_path()))
	return result

func _reload_position() -> void:
	phase_name = "save_reload"
	flow.toggle_pause()
	input_counts.explicit_save_requests += 1
	if not saves.save_now():
		errors.append("SaveGameService could not save the traversal: " + str(saves.last_error))
		return
	var slot: String = saves.save_path
	var at := projection.project(saves._read_save(slot).player.surface_address)
	flow.return_to_title()
	input_counts.title_returns += 1
	var deadline := Time.get_ticks_msec() + 120000
	while current_scene == null or current_scene.scene_file_path != MAIN_MENU:
		if Time.get_ticks_msec() >= deadline:
			errors.append("Return to title timed out")
			return
		await process_frame
	flow.load_game(slot)
	input_counts.reloads += 1
	if not await _ready_world(): return
	player = current_scene.player
	var distance: float = projection.project(player.location()).distance_to(at)
	_log({"reloaded_m":distance, "same_slot": saves.save_path == slot})
	if distance > 0.35 or saves.save_path != slot:
		errors.append("Reload did not preserve the position or slot")
	else:
		reached.append("save_reload")

func _log(extra: Dictionary) -> void:
	var record := {"stage":phase_name,"wall_s":(Time.get_ticks_usec()-start_us)/1000000.0}
	if is_instance_valid(player) and player.is_inside_tree() and is_instance_valid(current_scene) and current_scene.has_meta("campaign_surface"):
		var loc: Dictionary = player.location()
		var at: Vector2 = projection.project(loc)
		record.merge({"at":[at.x,at.y], "body_address":loc, "health":player.current_health, "thirst":player.current_thirst,"hunger":player.current_hunger,"terrain_wait":player.waiting_for_terrain, "dead":player.is_dead, "traveled_m":player.traveled,"simulation_s":float(state.campaign.data.elapsed_seconds)-elapsed_at_start})
	record.merge(extra,true)
	trace.store_line(JSON.stringify(record))
	trace.flush()
	print("EXPEDITION_WALK ", JSON.stringify(record))

func _finish() -> void:
	Input.action_release("move_forward")
	Input.action_release("jump")
	_log({"passed":errors.is_empty(), "errors":errors,"reached":reached,"timescale":Engine.time_scale,"physics_ticks":Engine.physics_ticks_per_second, "input_counts":input_counts, "guided_actions":guided_actions})
	trace.close()
	await Shutdown.finish(self,0 if errors.is_empty() else 1)
```
