extends Node
## One bounded physical owner around the observer. Unloaded individuals retain
## canonical records; social/needs/owned-animal services keep their authority.
const Model = preload("res://world/surface/campaign_population_state.gd")
const Space = preload("res://world/surface/gameplay_space.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const SurfaceAdapter = preload("res://world/surface/radial_surface_adapter.gd")
const Catalog = preload("res://world/fauna/domestication/planet_fauna_catalog.gd")
const Habitat = preload("res://world/fauna/domestication/domestic_surface_contract.gd")
const Planner = preload("res://world/fauna/domestication/domestic_surface_planner.gd")
const Evidence = preload("res://world/fauna/domestication/domestic_body_evidence.gd")
const Encoding = preload("res://world/fauna/domestication/domestication_contract.gd")
const Species = preload("res://creatures/wildlife/species_assembly_factory_v7.gd")
const Wildlife = preload("res://creatures/wildlife/procedural_wildlife_v7.gd")
const Ids = preload("res://core/campaign/campaign_ids.gd")
const Colony = preload("res://world/surface/wildlife_colony.gd")
const Route = preload("res://creatures/ai/herd_route.gd")
const WildNest = preload("res://world/resources/nests/wildlife_nest.gd")
const MAX_NESTS: int = 6
# One 5 x 5 region window, plus a small trailing margin when a cell changes.
const MAX_NEST_VIEWS: int = 32
const NEST_VIEW_DISTANCE: float = 120.0
const NEST_RETIRE_DISTANCE: float = 138.0
# A predator can see 13 m, roam 20 m and have siblings 3.8 m from the
# founder. Keep newly generated territories outside the arrival area.
const HOME_CLEARANCE := 38.0
const MAX_ANIMALS: int = 12
const MAX_PLANTS: int = 16
const ACTIVE_DISTANCE: float = 82.0
# Failed floor/shape checks are work too. Rotate blocked candidates instead
# of scanning every stored individual in the same quarter-second update.
const MAX_SPAWN_ATTEMPTS: int = 2
const GENERATION_FRAME_BUDGET_USEC: int = 1200
const MAX_TERRAIN_DEFERRALS: int = 2
# One point per existing spawn attempt: saved point, then two nearby rings.
const RESTORE_POINTS: int = 17
var _spawn_offsets: Dictionary = {}
var _spawn_origins: Dictionary = {}
var animals: Dictionary = {}
var plants: Dictionary = {}
# "nests" is the grounded, scan-ready subset of the same visible landmarks.
var nests: Dictionary = {}
var nest_views: Dictionary = {}
var distant := preload("res://world/surface/distant_wildlife.gd").new()
var _exchange := ""
# A settlement owns its own approach routes and handler orders. Avoid
# exchanging actors or preparing the roaming view while it controls play.
var _roaming := false
var _arrival_steps := 0
var _arrival_settled := 0
var records: Dictionary = {}
var adapter: RefCounted
var player: CharacterBody3D
var _site_songs := {}
var descriptor: Dictionary
var planner: RefCounted
var _timer: float = 0.0
var _generation_cursor: int = 0
var _spawn_after_generation: bool = false
var _nest_pass_due: bool = false
var _terrain_deferrals: int = 0
var _resident: ResidentPlan

# At most one deterministic design is in flight. Only the main thread touches
# the pinned store, contacts, terrain, or scene. An uncommitted cell remains
# ungenerated in a concurrent autosave and can be visited again after load.
class ResidentPlan extends RefCounted:
	var task := -1
	var cell: Dictionary
	var point: Dictionary
	var role: String
	var settled := false
	var seed_value: int
	var blueprint: Dictionary
	func build() -> void:
		blueprint = Encoding.encode(Species.create_species(seed_value, Vector2i.ZERO, role))
	func join() -> void:
		if task >= 0: WorkerThreadPool.wait_for_task_completion(task)
		task = -1

var peak_animals: int = 0
var max_frame_work_ms: float = 0.0
var storage := preload("res://world/surface/campaign_region_storage.gd").new()
var storage_error: String = ""
var _animal_cursor: int = 0
var _plant_cursor: int = 0
var _prefer_plant: bool = true
var last_spawn_attempts: int = 0
var peak_spawn_attempts: int = 0
var max_spawn_attempt_ms: float = 0.0
var max_spawn_stage_ms: Dictionary = {}
var max_tick_stage_ms: Dictionary = {}
# Opt-in route diagnostics. No retained traces or callback work in gameplay.
var work_probe: Callable
var _skin_job: RefCounted
var _nest_job: RefCounted
var max_nest_publish_ms: float = 0.0
var _awaiting_skin := false
var _checkpoint_frame: int = -1
var max_skin_publish_ms: float = 0.0

func _record_spawn_stage(label: String, started: int) -> void:
	var now: int = Time.get_ticks_usec()
	max_spawn_stage_ms[label] = maxf(float(max_spawn_stage_ms.get(label, 0.0)), (now - started) / 1000.0)
	if work_probe.is_valid(): work_probe.call("spawn", label, started, now)

func _record_tick_stage(label: String, started: int) -> int:
	var now: int = Time.get_ticks_usec()
	max_tick_stage_ms[label] = maxf(float(max_tick_stage_ms.get(label, 0.0)), (now - started) / 1000.0)
	if work_probe.is_valid(): work_probe.call("tick", label, started, now)
	return now

func body() -> Dictionary:
	var state := get_node("/root/GameState")
	return state.get_current_body_record()

func _ready() -> void:
	_skin_job = preload("res://world/surface/wildlife_skin_job.gd").new()
	_nest_job = WildNest.Preparation.new()
	var record: Dictionary = body()
	if not record.has("surface_population"): record.surface_population = Model.create(record.id)
	if not storage.open(self, descriptor):
		_storage_failed()
		return
	if not record.has("fauna_catalog"):
		var anchor: Dictionary = record.surface_context.spawn.duplicate(true)
		anchor.height = adapter.sample(anchor).height
		record.fauna_catalog = Catalog.create_surface(descriptor, anchor)
	elif not _upgrade_catalog(): return
	if record.get("fauna_catalog", {}).get("habitat_status") == "pending":
		planner = Planner.new()
		planner.begin(adapter.terrain.surface, record.fauna_catalog)
	get_node("/root/SaveGameService").save_started.connect(capture)
	get_node("/root/SaveGameService").game_loaded.connect(_loaded)
	add_to_group(&"campaign_surface_population")

func _process(delta: float) -> void:
	if not storage_error.is_empty(): return
	var creature_phase: bool = get_node("/root/GameState").current_phase == 0
	if _roaming and not creature_phase:
		distant.clear()
		_exchange = ""
	_roaming = creature_phase
	if get_node("/root/SessionFlow").loading:
		if _roaming and not get_parent().world_initialized:
			if _arrival_settled < 16 and _arrival_steps < 96: _prepare_arrival()
			elif adapter.terrain.heavy_stream_frame != Engine.get_process_frames(): distant.prepare(self, true)
		return
	if not get_parent().world_initialized: return
	var started: int = Time.get_ticks_usec()
	if _roaming: distant.advance(self, delta)
	# A detached save already captured the active population this frame.
	# Let the next frame handle any due model upload or population update.
	if Engine.get_process_frames() == _checkpoint_frame:
		_timer = maxf(0.0, _timer - delta)
		return
	# A terrain handoff has priority. Bound deferrals even on a slow system
	# so new regions, models and scans cannot starve while travelling.
	if _terrain_deferrals < MAX_TERRAIN_DEFERRALS and adapter.terrain.heavy_stream_frame == Engine.get_process_frames():
		_terrain_deferrals += 1
		_timer = maxf(0.0, _timer - delta)
		return
	_terrain_deferrals = 0
	if _nest_pass_due:
		# Only carry a flag across frames. Re-evaluate the current observer,
		# loaded pages and floor after a turn, teleport or origin change.
		_nest_pass_due = false
		_timer = maxf(0.0, _timer - delta)
		_sync_nests(Model.Cells.nearby(descriptor, player.location()))
		_record_tick_stage("nests", started)
		if not storage.store.last_error.is_empty(): _storage_failed()
		max_frame_work_ms = maxf(max_frame_work_ms, (Time.get_ticks_usec() - started) / 1000.0)
		return
	# Keep the upload apart from actor construction. Re-evaluate the ordinary
	# candidates next frame, including animal movement, ownership and floor.
	var skin_ready: bool = _skin_job != null and _skin_job.receive()
	var skin_upload: bool = skin_ready or (_skin_job != null and _skin_job.published_part)
	if skin_upload or (_nest_job != null and _nest_job.receive()):
		var elapsed := (Time.get_ticks_usec() - started) / 1000.0
		if skin_upload: max_skin_publish_ms = maxf(max_skin_publish_ms, elapsed)
		else: max_nest_publish_ms = maxf(max_nest_publish_ms, elapsed)
		max_frame_work_ms = maxf(max_frame_work_ms, elapsed)
		if not skin_upload or skin_ready: _timer = 0.0
		return
	if planner != null and body().fauna_catalog.habitat_status == "pending": planner.step(body().fauna_catalog)
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.10 if _roaming and player.velocity.length_squared() > 1.0 else 0.25
		_tick()
		if not storage.store.last_error.is_empty(): _storage_failed()
	elif _roaming:
		distant.prepare(self)
	max_frame_work_ms = maxf(max_frame_work_ms, (Time.get_ticks_usec() - started) / 1000.0)

func preparing_arrival() -> bool:
	if not _roaming or not storage_error.is_empty(): return false
	return (_arrival_settled == 0 and _arrival_steps < 96) or distant.pending()


# Use otherwise idle loading frames to prepare the region and its appearance.
# No actors, damage, scan hitboxes or habitat replacement before arrival.
func _prepare_arrival() -> void:
	if Engine.get_process_frames() == _checkpoint_frame: return
	if adapter.terrain.heavy_stream_frame == Engine.get_process_frames(): return
	distant.prepare(self, true)
	if _resident != null and not WorkerThreadPool.is_task_completed(_resident.task): return
	_arrival_steps += 1
	_timer = 0.0
	if _nest_job.receive(): return
	var observer: Dictionary = player.location()
	var wanted: Dictionary = Model.Cells.nearby(descriptor, observer)
	storage.pin(wanted.keys())
	var ready := 0
	for key: String in wanted:
		if storage.loaded_region(key).get("generated", false): ready += 1
	if ready < wanted.size() or _resident != null:
		_stream_regions(wanted, observer)
	else:
		_arrival_settled += 1
	if not storage.store.last_error.is_empty():
		_storage_failed()
		return
	_sync_landmarks(wanted, true)


func _tick() -> void:
	var started := Time.get_ticks_usec()
	var stage_started: int = started
	var observer: Dictionary = player.location()
	var wanted: Dictionary = Model.Cells.nearby(descriptor, observer)
	var active_keys: Array = wanted.keys()
	for record: Dictionary in records.values(): active_keys.append(Model.cell(descriptor, record.location).id)
	storage.pin(active_keys)
	for habitat: Dictionary in body().fauna_catalog.habitats:
		var id: String = Habitat.object_id(habitat)
		var encounter: Dictionary = saved_encounter(id)
		if not _reserved(id) and encounter.get("dead", false):
			var now: float = get_node("/root/GameState").campaign.data.elapsed_seconds
			if habitat.replacement_at == 0: habitat.replacement_at = now + Catalog.REPLACEMENT_SECONDS
			elif now >= habitat.replacement_at:
				habitat.generation += 1
				habitat.replacement_at = 0.0
				id = Habitat.object_id(habitat)
		if not storage.record(id).is_empty(): continue
		var species: Dictionary = Catalog.species_for(body().fauna_catalog, habitat.species_id)
		var identity := {"object_id": id, "species_id": species.id, "body_id": descriptor.id,
			"region_id": habitat.region_id, "habitat_cell": "d1:" + habitat.key + ":" + str(int(habitat.generation)), "species_seed": species.species_seed,
			"design_ref": {"design_id": species.blueprint.get("design_id", ""), "revision": 0}}
		var point: Dictionary = _place_value(habitat.get("spawn_position", habitat.position))
		storage.put({"id": id, "identity": identity, "location": point,
			"home": point.duplicate(true), "species_seed": species.species_seed, "individual_seed": int(id.sha256_text().left(7).hex_to_int()),
			"role": species.role, "blueprint": species.blueprint.duplicate(true), "catalog_species_id": species.id})
		var food_id: String = id + ":food"
		storage.put({"id": food_id, "location": _place_value(habitat.food_position), "food_key": food_id}, true)
	stage_started = _record_tick_stage("pin_habitats", stage_started)
	var admission_pass: bool = _spawn_after_generation
	_stream_regions(wanted, observer)
	var generation_usec: int = Time.get_ticks_usec() - stage_started
	stage_started = _record_tick_stage("generation", stage_started)
	# After opening a cold page, yield *before* sorting or admitting actors.
	# Recompute the observer and ownership next frame, skipping generation
	# once so another new page cannot displace this admission pass.
	if generation_usec > GENERATION_FRAME_BUDGET_USEC and not admission_pass:
		last_spawn_attempts = 0
		_spawn_after_generation = true
		_timer = 0.0
		return
	for id in animals.keys():
		if not is_instance_valid(animals[id]): animals.erase(id); continue
		var distance: float = animals[id].global_position.distance_to(player.global_position)
		var lost_floor := _roaming and distance > 28.0 and not Space.ground_ready(self, animals[id].global_position)
		if distance > ACTIVE_DISTANCE + 12.0 or lost_floor or _reserved(id):
			_retire_animal(id)
	for id in plants.keys():
		if not is_instance_valid(plants[id]): plants.erase(id); continue
		if plants[id].global_position.distance_to(player.global_position) > ACTIVE_DISTANCE + 12.0: _remove(plants, id)
	stage_started = _record_tick_stage("retire", stage_started)
	var candidates: Array[Dictionary] = []
	var plant_candidates: Array[Dictionary] = []
	var distances: Dictionary = {}
	var full: bool = animals.size() >= MAX_ANIMALS
	var owned: Dictionary = body().get("domesticated_animals", {}).get("registry", {}).get("animals", {})
	for key in wanted:
		var region: Dictionary = storage.loaded_region(key)
		if region.is_empty(): continue
		for record: Dictionary in region.objects.values():
			if full and not _roaming and not record.has("catalog_species_id"): continue
			if animals.has(record.id) or owned.has(record.id): continue
			var distance: float = adapter.to_local(record.location).distance_squared_to(player.global_position)
			# Do not request a distant catalog animal just retired for an
			# approaching group. It stays visible with its frozen identity.
			if full and _roaming:
				var entry_distance := 33.0 if record.has("catalog_species_id") else 42.0
				if distance > entry_distance * entry_distance: continue
			if distance < ACTIVE_DISTANCE * ACTIVE_DISTANCE:
				candidates.append(record)
				distances[record.id] = distance
		for record: Dictionary in region.plants.values():
			if plants.has(record.id) or plants.size() >= MAX_PLANTS: continue
			var distance: float = adapter.to_local(record.location).distance_squared_to(player.global_position)
			if distance < ACTIVE_DISTANCE * ACTIVE_DISTANCE:
				plant_candidates.append(record)
				distances[record.id] = distance
	stage_started = _record_tick_stage("candidates", stage_started)
	_prioritize_catalog(candidates, distances)
	_exchange = ""
	if _roaming and animals.size() >= MAX_ANIMALS:
		_exchange = _approach_candidates(candidates, distances)
	stage_started = _record_tick_stage("prioritize", stage_started)
	plant_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return distances[a.id] < distances[b.id])
	_spawn_candidates(candidates, plant_candidates)
	stage_started = _record_tick_stage("spawn", stage_started)
	_nest_pass_due = last_spawn_attempts > 0 or stage_started - started >= GENERATION_FRAME_BUDGET_USEC
	if not _nest_pass_due:
		_sync_nests(wanted)
		_record_tick_stage("nests", stage_started)
	peak_animals = maxi(peak_animals, animals.size())

# Keep the full ring pinned, but only open one pending population page per
# update. On a return trip even a read-only probe can decode an entire family.
func _stream_regions(wanted: Dictionary, observer: Dictionary) -> void:
	if not _spawn_after_generation and not wanted.is_empty():
		if _resident != null:
			_receive_resident(wanted)
		else:
			_generate(_generation_cell(wanted, observer), true)
	if _resident != null: _timer = minf(_timer, 0.033 if _roaming else 0.06)
	_spawn_after_generation = false
	# Neither the actor nor the landmark pass may implicitly open the rest.
	for key: String in wanted.keys():
		if storage.region_loaded(key): continue
		wanted.erase(key)
		_timer = minf(_timer, 0.033 if _roaming else 0.06)


func _generation_cell(wanted: Dictionary, observer: Dictionary) -> Dictionary:
	# Keep the observer's own cell first, then fill the nearest missing cell.
	# A fixed 5x5 ring otherwise spends its first updates on distant corners
	# while adjacent nests and food still have no canonical records.
	var central: Dictionary = Model.cell(descriptor, observer)
	var pending: Array[Dictionary] = []
	for cell: Dictionary in wanted.values():
		if not storage.loaded_region(cell.id).get("generated", false):
			if cell.id == central.id: return cell
			pending.append(cell)
	if not pending.is_empty():
		return Model.nearest_cell(descriptor, _look_ahead(observer), pending)
	# Old generated regions can still need an additive colony upgrade. Retain
	# the bounded rotating maintenance path once new cells are complete.
	var keys: Array = wanted.keys()
	_generation_cursor %= keys.size()
	var cell: Dictionary = wanted[keys[_generation_cursor]]
	_generation_cursor += 1
	return cell

# Bias the next ungenerated cell toward the actual walk, including strafing.
# Project on the sphere before converting to local float coordinates.
func _look_ahead(observer: Dictionary) -> Dictionary:
	var up := Cube.vector(Cube.direction(observer.face, observer.u, observer.v))
	var motion := player.velocity.slide(up)
	if motion.length_squared() < 1.0: return observer
	var lead := (motion * 4.0).limit_length(36.0) if _roaming else (motion * 2.5).limit_length(18.0)
	var origin := Cube.cartesian(observer, descriptor.radius)
	return Cube.from_direction(descriptor.id, [origin[0] + lead.x, origin[1] + lead.y, origin[2] + lead.z])


# Protect interactions, nearby catalog actors and the scan radius. Leave a
# gap between promotion and retirement so a turn cannot churn two herds.
func _approach_candidates(candidates: Array[Dictionary], distances: Dictionary) -> String:
	if candidates.is_empty(): return ""
	var release := ""
	var far := maxf(25.0, player.inspection_radius + 4.0)
	for id: String in animals:
		var actor: Node3D = animals[id]
		var distance := actor.global_position.distance_to(player.global_position)
		if not actor.catalog_species.is_empty():
			if distance <= 46.0: continue
			distance -= 12.0
		if distance > far:
			release = id
			far = distance
	if release.is_empty(): return ""
	var limit := minf(42.0, far - 6.0)
	var eligible: Array[Dictionary] = []
	for record: Dictionary in candidates:
		if record.has("catalog_species_id") or record.get("encounter", {}).get("dead", false): continue
		if distances[record.id] < limit * limit: eligible.append(record)
	eligible.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return distances[a.id] < distances[b.id])
	candidates.assign(eligible)
	return release if not eligible.is_empty() else ""


func _spawn_candidates(candidates: Array[Dictionary], plant_candidates: Array[Dictionary]) -> void:
	last_spawn_attempts = 0
	var pending: Dictionary = {}
	for record: Dictionary in candidates: pending[record.id] = true
	for id: String in _spawn_offsets.keys():
		if not pending.has(id):
			_spawn_offsets.erase(id)
			_spawn_origins.erase(id)
	if animals.size() >= MAX_ANIMALS and _exchange.is_empty(): candidates = []
	if plants.size() >= MAX_PLANTS: plant_candidates = []
	var animal_attempts: int = 0
	var plant_attempts: int = 0
	while last_spawn_attempts < MAX_SPAWN_ATTEMPTS:
		var has_animal: bool = animal_attempts < candidates.size()
		var has_plant: bool = plant_attempts < plant_candidates.size()
		if not has_animal and not has_plant: break
		var choose_plant: bool = has_plant and (_prefer_plant or not has_animal)
		var started: int = Time.get_ticks_usec()
		var spawned: bool
		_awaiting_skin = false
		if choose_plant:
			_plant_cursor %= plant_candidates.size()
			spawned = _spawn_plant(plant_candidates[_plant_cursor])
			# A successful candidate disappears next tick: its successor now
			# occupies the same slot. Failed candidates advance to avoid stalls.
			if not spawned: _plant_cursor += 1
			plant_attempts += 1
		else:
			_animal_cursor %= candidates.size()
			spawned = _spawn_animal(candidates[_animal_cursor])
			# Sorting changes when a family gains a resident. Revisit its new
			# highest-priority sibling on the next update; rotate only failures.
			if spawned: _animal_cursor = 0
			elif not _awaiting_skin: _animal_cursor += 1
			animal_attempts += 1
		_prefer_plant = not choose_plant
		last_spawn_attempts += 1
		max_spawn_attempt_ms = maxf(max_spawn_attempt_ms, (Time.get_ticks_usec() - started) / 1000.0)
		# At most one actor/plant construction succeeds per update.
		if spawned or _awaiting_skin: break
	peak_spawn_attempts = maxi(peak_spawn_attempts, last_spawn_attempts)

func _prioritize_catalog(candidates: Array[Dictionary], distances: Dictionary = {}) -> void:
	var represented: Dictionary = {}
	var families: Dictionary = {}
	for actor: Node in animals.values():
		var species_id: String = str(actor.catalog_species.get("id", ""))
		if not species_id.is_empty(): represented[species_id] = int(represented.get(species_id, 0)) + 1
		var colony_id: String = str(actor.get("colony_id")) if actor.has_method("get_campaign_identity") else ""
		if not colony_id.is_empty(): families[colony_id] = int(families.get(colony_id, 0)) + 1
	var priority: Callable = func(record: Dictionary) -> int:
		var encounter: Dictionary = record.get("encounter", {})
		if encounter.get("dead", false) and float(encounter.get("carcass_food", 0.0)) <= 0.0: return 3
		if not record.has("catalog_species_id"): return 1
		return 2 if represented.has(record.catalog_species_id) else 0
	# Resolve each canonical place once per update, not for every comparison.
	# This cache dies with the tick, so movement and origin rebases stay fresh.
	var ranks: Dictionary = {}
	for record: Dictionary in candidates:
		ranks[record.id] = {"priority":priority.call(record),
			"family":int(families.get(str(record.get("colony_id", "")), 0)),
			"distance":distances[record.id] if distances.has(record.id) else Space.resolve(self, record.location).distance_squared_to(player.global_position)}
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left: Dictionary = ranks[a.id]
		var right: Dictionary = ranks[b.id]
		if left.priority != right.priority: return left.priority < right.priority
		if left.priority == 1:
			# Fill a visible family before spending the remaining bounded slots on
			# another nest. The missing catalog role still always comes first.
			if left.family != right.family: return left.family > right.family
		return left.distance < right.distance)
	if animals.size() < MAX_ANIMALS or candidates.is_empty() or ranks[candidates[0].id].priority != 0: return
	# A full old population must not starve the additive fourth role. Preserve
	# the sole nearby representative of each other role; unload one ordinary
	# animal or duplicate through the existing capture/streaming path.
	var released := _catalog_release_id(represented)
	if released.is_empty(): return
	_retire_animal(released)
	# A cursor from a previous region must not refill the slot with a duplicate.
	_animal_cursor = 0


func _catalog_release_id(represented: Dictionary) -> String:
	# The scanner excludes all actors outside its radius. Prefer the farthest
	# eligible one there without doing a full silhouette query while walking.
	var farthest := ""
	var spatial := player.is_inside_tree() and "inspection_radius" in player
	var limit: float = player.inspection_radius ** 2 if spatial else INF
	var eligible: Array[String] = []
	for id: String in animals:
		var actor: Node = animals[id]
		var species_id: String = str(actor.catalog_species.get("id", ""))
		if not species_id.is_empty() and int(represented.get(species_id, 0)) <= 1: continue
		eligible.append(id)
		# A catalog entry can participate without a world transform. Only a
		# live spatial pair proves that the actor is outside the scan radius.
		if not spatial or not actor is Node3D or not actor.is_inside_tree(): continue
		var distance := player.global_position.distance_squared_to(actor.global_position)
		if distance > limit:
			farthest = id
			limit = distance
	if not farthest.is_empty() or eligible.is_empty(): return farthest
	# Without a proven distant candidate preserve the current camera target.
	var focused: Node = player.get_scan_target() if player.has_method("get_scan_target") else null
	for id: String in eligible:
		if animals[id] != focused: return id
	return ""


func _place_value(point: Dictionary) -> Dictionary:
	var result: Dictionary = point.duplicate(true)
	result["radius"] = descriptor.radius
	return result

func _receive_resident(wanted: Dictionary) -> void:
	if not WorkerThreadPool.is_task_completed(_resident.task): return
	var plan: ResidentPlan = _resident
	_resident = null
	plan.join()
	# Crossing a border, loading a slot or upgrading the page can make
	# an otherwise valid design obsolete. Never re-open a retired page.
	if not wanted.has(plan.cell.id) or not storage.region_loaded(plan.cell.id): return
	var region: Dictionary = storage.region(plan.cell.id, false)
	if not region.is_empty() and not region.generated: _commit_resident(plan, region)


func _cancel_resident() -> void:
	if _resident != null: _resident.join()
	_resident = null
	_terrain_deferrals = 0


func _arrival_zone(point: Dictionary) -> bool:
	var current := body()
	var spawn: Dictionary = current.get("surface_context", {}).get("spawn", {})
	if spawn.is_empty(): return false
	var home: Dictionary = current.get("home_group", {}).get("anchor", spawn)
	var origin := Cube.cartesian(point, descriptor.radius)
	for anchor: Dictionary in [spawn, home]:
		if Cube.local_position(Cube.cartesian(anchor, descriptor.radius), origin).length_squared() < HOME_CLEARANCE * HOME_CLEARANCE:
			return true
	return false


func _generate(cell: Dictionary, background: bool = false) -> void:
	var region: Dictionary = storage.region(cell.id)
	if region.is_empty(): return
	if region.generated:
		# Upgrade only the original ordinary resident, even after it migrated.
		if not region.has("colony") and Colony.nest_site(cell, int(descriptor.seed)):
			var center: Dictionary = Cube.address(descriptor.id, cell.face, -1.0 + (cell.x + 0.5) * cell.step, -1.0 + (cell.y + 0.5) * cell.step)
			var original_id: String = Ids.scoped("object", Habitat.region_id(descriptor.id, center), cell.id + ":resident")
			Colony.ensure(self, region, storage.record(original_id))
		return
	var point: Dictionary = Cube.address(descriptor.id, cell.face, -1.0 + (cell.x + 0.5) * cell.step, -1.0 + (cell.y + 0.5) * cell.step)
	point.height = adapter.sample(point).height
	if not Planner.dry(adapter.terrain.surface, point):
		region.generated = true
		return
	if Colony.site(cell, int(descriptor.seed)) == Colony.Site.OPEN:
		region.generated = true
		_place_forage(point, cell)
		return
	var seed_value: int = maxi(1, int((cell.id + ":species:" + str(descriptor.seed)).sha256_text().left(7).hex_to_int()))
	var role: String = "grazer" if posmod(seed_value, 4) != 0 else "predator"
	# Only newly generated regions receive this minority role. Existing records,
	# frozen bodies and species identities remain the authoritative population.
	if posmod(seed_value, 16) == 1: role = "scavenger"
	# Decide before freezing the design. Existing residents, friendships
	# and colony addresses stay intact, including in pre-update saves.
	var plan := ResidentPlan.new()
	# A grazing herd on the move has no nest. Keep the designated family
	# sites around the landing settled, even if all local rolls favour herds.
	plan.settled = _roaming and _arrival_zone(point)
	if plan.settled and role == "predator": role = "grazer"
	plan.cell = cell.duplicate()
	plan.point = _place_value(point)
	plan.seed_value = seed_value
	plan.role = role
	if background:
		plan.task = WorkerThreadPool.add_task(plan.build, false, "Wildlife resident design")
		if plan.task >= 0:
			_resident = plan
			return
	plan.build()
	_commit_resident(plan, region)


func _commit_resident(plan: ResidentPlan, region: Dictionary) -> void:
	var cell := plan.cell
	var point := plan.point
	var seed_value := plan.seed_value
	var blueprint := plan.blueprint
	var individual: int = int((cell.id + ":animal").sha256_text().left(7).hex_to_int())
	# Roll the appearance of a new resident once. A move of the home
	# group must never turn a known animal into a giant or back again.
	if plan.settled and posmod(individual, BEAST_INTERVAL) == 0: individual += 1
	region.generated = true
	var region_id: String = Habitat.region_id(descriptor.id, point)
	var id: String = Ids.scoped("object", region_id, cell.id + ":resident")
	var identity := {"object_id": id, "species_id": Ids.scoped("species", descriptor.id, str(seed_value)), "body_id": descriptor.id,
		"region_id": region_id, "habitat_cell": cell.id.sha256_text().left(32), "species_seed": seed_value,
		"design_ref": {"design_id": blueprint.get("design_id", ""), "revision": 0}}
	storage.put({"id": id, "identity": identity, "location": point, "home": point.duplicate(true),
		"species_seed": seed_value, "individual_seed": individual, "role": plan.role, "blueprint": blueprint})
	if Colony.nest_site(cell, int(descriptor.seed)):
		var founder: Dictionary = storage.record(id)
		if not founder.is_empty() and not plan.settled and Colony.migratory(seed_value, plan.role):
			founder["herd_route"] = Route.initial()
		Colony.ensure(self, region, founder)
	_place_forage(point, cell)


func _place_forage(point: Dictionary, cell: Dictionary) -> void:
	var region_id: String = Habitat.region_id(descriptor.id, point)
	var id: String = Ids.scoped("object", region_id, cell.id + ":resident")
	var food: Dictionary = adapter.offset(point, adapter.frame_at(point).x * 5.0)
	if Planner.dry(adapter.terrain.surface, food):
		var food_id: String = id + ":food"
		storage.put({"id": food_id, "location": _place_value(food), "food_key": food_id}, true)

func _reserved(id: String) -> bool:
	return preload("res://world/domestication/campaign_animal_state.gd").reserves_habitat(get_node("/root/GameState"), id)

# A family always has adult carers. A dominant alpha is exceptional.
# These independent rolls are stable across save, streaming and migration.
# Giants are a subset of the previous 1-in-4 draw, never new threats on
# top of ordinary old singletons.
const ALPHA_INTERVAL := 7
const BEAST_INTERVAL := 40

static func wild_rank(record: Dictionary) -> String:
	if record.has("catalog_species_id"): return ""
	var family := str(record.get("colony_id", ""))
	if not family.is_empty():
		if record.id == Ids.scoped("object", family, "1") and posmod(int(record.get("individual_seed", 0)), ALPHA_INTERVAL) == 0:
			return "alpha"
		# This is an existing sibling, even if its family moved between pages.
		if record.get("role") == "grazer" and record.id == Ids.scoped("object",family,"2"): return "young"
		return ""
	if record.get("encounter", {}).get("relation") == "ally": return ""
	return "beast" if posmod(int(record.individual_seed), BEAST_INTERVAL) == 0 else ""


# Query the original habitat, never the moving herd, player or weather.
# Only plain values cross into the skin worker. No additions to the save.
func wild_origin(record: Dictionary) -> Dictionary:
	if record.has("catalog_species_id"): return {}
	# Cartesian saves have no birth coordinates on the sphere. Preserve
	# their existing design instead of assigning the current planet.
	var home: Variant = record.get("home")
	if not home is Dictionary or not home.has_all(["face", "u", "v", "height"]): return {}
	if not descriptor.has_all(["id", "seed"]): return {}
	var biome := "grassland"
	if adapter is SurfaceAdapter:
		var surface: RefCounted = adapter.terrain.surface
		if surface.has_method("fields"):
			var field: Dictionary = surface.fields(Cube.direction(home.face, home.u, home.v), home.height)
			biome = field.biome
	var key := "%s/%d/fauna1" % [descriptor.id, int(descriptor.seed)]
	return {"world": key.sha256_text().left(8).hex_to_int(), "biome": biome,
		"climate": descriptor.get("weather_climate", {}).get("profile_id", "earth_temperate"),
		"gravity": float(descriptor.get("gravity", 9.81))}


func _spawn_animal(record: Dictionary) -> bool:
	var stage_started: int = Time.get_ticks_usec()
	var encounter: Dictionary = record.get("encounter", {})
	if encounter.get("dead", false) and float(encounter.get("carcass_food", 0.0)) <= 0: return false
	var species: Dictionary = Catalog.species_for(body().fauna_catalog, str(record.get("catalog_species_id", "")))
	var rank := wild_rank(record)
	var footprint: Dictionary = species if rank.is_empty() else {"visual_scale": Wildlife.RANKS[rank].size_factor}
	var walker: Node3D = distant.views.get(record.id) if not encounter.get("dead", false) else null
	var reuse: bool = walker != null and walker.rank == rank and (species.is_empty() or Evidence.approved(species))
	var point: Vector3
	if walker != null:
		point = _restore_position(record, footprint, walker)
		if not point.is_finite(): return false
	var frozen: Dictionary = Encoding.decode(record.blueprint)
	var origin := wild_origin(record)
	if not reuse and _skin_job != null and not _skin_job.request(Wildlife.visual_design(frozen, rank, origin)):
		_awaiting_skin = true
		return false
	if walker == null:
		point = _restore_position(record, footprint) if not encounter.get("dead", false) else _spawn_position(Space.resolve(self, record.location), footprint)
	_record_spawn_stage("position", stage_started)
	if not point.is_finite(): return false
	# Keep the distant actor until the incoming ordinary animal has a skin,
	# a free capsule and a live ground hit. Never transiently exceed the cap.
	if animals.size() >= MAX_ANIMALS:
		if not animals.has(_exchange) or not species.is_empty(): return false
		_retire_animal(_exchange)
		_exchange = ""
	stage_started = Time.get_ticks_usec()
	var actor: CharacterBody3D = preload("res://creatures/wildlife/procedural_wildlife_v7.tscn").instantiate()
	actor.configure(int(record.species_seed), int(record.individual_seed), Vector2i.ZERO, record.role, record.identity.get("habitat_cell", ""), species)
	actor.wild_rank = rank
	actor.wild_origin = origin
	actor.supplied_identity = record.identity.duplicate(true)
	actor.frozen_blueprint = frozen
	if reuse: actor._visual_root = walker.visual
	_record_spawn_stage("configure", stage_started)
	stage_started = Time.get_ticks_usec()
	actor.colony_id = str(record.get("colony_id", ""))
	actor.position = point
	actor.collision_mask = 1 | 2
	get_parent().add_child(actor)
	_record_spawn_stage("actor_ready", stage_started)
	stage_started = Time.get_ticks_usec()
	Space.track(actor, record.id)
	_prepare_scan(actor)
	if not species.is_empty():
		for entry: Dictionary in body().fauna_catalog.species:
			if entry.id != species.id: continue
			if not entry.has("body_evidence"):
				var before: Transform3D = actor._preview.transform
				actor._preview.transform = Transform3D.IDENTITY
				Evidence.confirm(entry, self, actor._preview)
				actor._preview.transform = before
			if not Evidence.approved(entry):
				Space.untrack(actor)
				actor.queue_free()
				return false
	if record.has("herd_route"):
		# A migrating group's safety point travels with the active animals. The
		# original home field stays available for old identity and history data.
		var shared: RefCounted
		for peer: Node in animals.values():
			if is_instance_valid(peer) and peer.colony_id == actor.colony_id and peer.route != null:
				shared = peer.route
				break
		if shared == null: shared = Route.new()
		shared.join(actor, record.herd_route)
		actor._anchor = point
	else:
		actor._anchor = Space.resolve(self, record.get("home", record.location))
	actor._anchor_ready = true
	if not species.is_empty(): actor.territory_radius = 6.0
	actor._progress_position = point
	records[record.id] = record
	distant.remove(record.id)
	animals[record.id] = actor
	_record_spawn_stage("post_ready", stage_started)
	return true

func _restore_position(record: Dictionary, species: Dictionary, walker: Node3D = null) -> Vector3:
	# Scenery or a building may now occupy a saved animal's exact position.
	# Retry within four metres without changing its identity, body or home.
	# Never scan the whole neighborhood in a single quarter-second update.
	# A changed canonical location invalidates the previous search. Retrying
	# an old offset can skip the now-clear exact point and hit another obstacle.
	# Store canonical coordinates so an origin rebase does not reset progress.
	var same_origin: bool = _spawn_origins.get(record.id) == record.location
	var attempt: int = int(_spawn_offsets.get(record.id, 0)) if same_origin else 0
	var candidate: Vector3 = Space.resolve(self, record.location)
	if attempt > 0:
		var angle: float = float((attempt - 1) % 8) * TAU / 8.0
		var distance: float = 2.0 if attempt <= 8 else 4.0
		candidate = Space.offset(self, candidate, Vector3(cos(angle), 0, sin(angle)) * distance)
	# A visible walker can walk out of an occupied footprint. An off-screen
	# walker is frozen, so after the first failure try the same bounded rings
	# as for an unrepresented animal. Still only one ground/capsule query.
	if walker != null and (attempt == 0 or not distant.can_restore_nearby(walker, candidate)):
		candidate = walker.global_position
	var point: Vector3 = _spawn_position(candidate, species, {}, walker != null or attempt > 0)
	if point.is_finite():
		_spawn_offsets.erase(record.id)
		_spawn_origins.erase(record.id)
	else:
		_spawn_offsets[record.id] = (attempt + 1) % RESTORE_POINTS
		if not same_origin: _spawn_origins[record.id] = record.location.duplicate(true)
	return point

func _spawn_position(saved: Vector3, species: Dictionary = {}, diagnostic: Dictionary = {}, relocated: bool = false) -> Vector3:
	var inspect: bool = not diagnostic.is_empty()
	var ready: bool = Space.ground_ready(self, saved)
	if inspect: diagnostic.ground_ready = ready
	if not ready: return Vector3.INF
	var hit: Dictionary = Space.floor_hit(player, saved)
	if inspect: diagnostic.floor_found = not hit.is_empty()
	if hit.is_empty(): return Vector3.INF
	var up: Vector3 = Space.up(self, hit.position)
	var floor_point: Vector3 = hit.position + up * 0.03
	if relocated and (not Space.dry(self, floor_point) or hit.normal.dot(up) < 0.94): return Vector3.INF
	var geometry: Dictionary = Wildlife.collision_geometry(species)
	var shape := CapsuleShape3D.new()
	shape.radius = geometry.radius
	shape.height = geometry.height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1 | 2 | 4 | 8 | 16 # Keep spawn sites clear even of passable food.
	query.transform = Transform3D(Space.frame(self, floor_point), floor_point + up * float(geometry.center))
	var collisions: Array[Dictionary] = player.get_world_3d().direct_space_state.intersect_shape(query, 4 if inspect else 1)
	if inspect: diagnostic.obstacles = collisions.map(func(value: Dictionary) -> String: return str(value.collider.get_path()))
	return floor_point if collisions.is_empty() else Vector3.INF

func _spawn_plant(record: Dictionary) -> bool:
	var point: Vector3 = Space.resolve(self, record.location)
	if not Space.ground_ready(self, point): return false
	var bush: Node3D = preload("res://world/resources/plants/berry_bush.tscn").instantiate()
	bush.snap_to_terrain = false
	bush.persistent_food_key = record.food_key
	bush.visual_profile = adapter.terrain.surface.terrain
	bush.visual_biome = str(adapter.terrain.surface.sample(record.location).biome)
	bush.position = point
	get_parent().add_child(bush)
	Space.track(bush, record.id)
	plants[record.id] = bush
	preload("res://world/surface/resonant_site.gd").place(bush, record.food_key, player, _site_songs)

	preload("res://world/surface/herd_clearing.gd").place(bush, record.food_key)
	return true

func _retire_animal(id: String) -> void:
	_capture_one(id)
	if _roaming and records.has(id):
		distant.retire(self, records[id], animals[id])
	_remove(animals, id)


func _capture_one(id: String) -> void:
	if not is_instance_valid(animals.get(id)) or not records.has(id): return
	if animals[id].route != null:
		records[id].herd_route = animals[id].route.snapshot()
	storage.move(records[id], Space.encode(self, animals[id].global_position))

func capture(_path: String = "") -> void:
	for id in animals: _capture_one(id)
	var saves := get_node("/root/SaveGameService")
	if saves.stage_population_checkpoint(storage, body()):
		_checkpoint_frame = Engine.get_process_frames()
		return
	if not storage.checkpoint(): _storage_failed()

func _remove(collection: Dictionary, id: String) -> void:
	var node: Node3D = collection[id]
	Space.untrack(node)
	node.get_parent().remove_child(node)
	node.queue_free()
	collection.erase(id)
	records.erase(id)

func _loaded(_path: String) -> void:
	_site_songs.clear()
	_arrival_steps = 0
	_arrival_settled = 0
	_exchange = ""
	distant.clear()
	_cancel_resident()
	if _skin_job != null: _skin_job.close()
	if _nest_job != null: _nest_job.close()
	_awaiting_skin = false
	_checkpoint_frame = -1
	_spawn_after_generation = false
	_nest_pass_due = false
	_animal_cursor = 0
	_spawn_offsets.clear()
	_spawn_origins.clear()
	_plant_cursor = 0
	_prefer_plant = true
	last_spawn_attempts = 0
	for id in animals.keys(): _remove(animals, id)
	for id in plants.keys(): _remove(plants, id)
	nests.clear()
	for id in nest_views.keys(): _remove(nest_views, id)
	records.clear()
	storage = preload("res://world/surface/campaign_region_storage.gd").new()
	storage_error = ""
	if not storage.open(self, descriptor): _storage_failed(); return
	if not _upgrade_catalog(): return
	planner = null
	if body().get("fauna_catalog", {}).get("habitat_status") == "pending":
		planner = Planner.new()
		planner.begin(adapter.terrain.surface, body().fauna_catalog)

func _upgrade_catalog() -> bool:
	var record: Dictionary = body()
	var catalog: Dictionary = record.get("fauna_catalog", {})
	if catalog.get("schema") == Catalog.ROLE_SCHEMA: return true
	var used: Dictionary = {}
	for entry: Dictionary in get_node("/root/ProgressionService").discovered_species.values():
		if entry.get("body_id") == descriptor.id: used[int(entry.get("species_seed", 0))] = true
	var upgraded: Dictionary = Catalog.upgrade_surface(catalog, descriptor, used)
	if upgraded.is_empty():
		storage.store._fail("Pflichtarten konnten nicht verlustfrei ergänzt werden.")
		_storage_failed()
		return false
	record.fauna_catalog = upgraded
	get_node("/root/SaveGameService").schedule_autosave()
	return true

func _exit_tree() -> void:
	distant.clear()
	_cancel_resident()
	if _skin_job != null: _skin_job.close()
	if _nest_job != null: _nest_job.close()
	# The scene owns these siblings and is already removing them. Only detach
	# their origin bindings here; normal eviction removes physical nodes earlier.
	for collection in [animals, plants, nest_views]:
		for actor in collection.values():
			if is_instance_valid(actor): Space.untrack(actor)
	animals.clear()
	plants.clear()
	nest_views.clear()
	nests.clear()
	records.clear()

func _storage_failed() -> void:
	storage_error = storage.store.last_error
	if storage_error.is_empty(): storage_error = "Regionsdaten konnten nicht übernommen werden."
	get_node("/root/SaveGameService")._write_blocked = true
	get_node("/root/SessionFlow").call_deferred("_fail_loading", storage_error)

func needs(id: String, kind: String, initial: float) -> Dictionary:
	var record: Dictionary = storage.record(id, kind == "food")
	if record.is_empty(): return {}
	if not record.has(kind):
		record[kind] = {"remaining": initial, "regrow_at": 0.0} if kind == "food" else {"satiety" if kind == "foraging" else "hydration": initial, "seeking": initial < 45.0}
	return record[kind]

func saved_encounter(id: String) -> Dictionary:
	return storage.record(id).get("encounter", {}).duplicate(true)

func store_encounter(id: String, entry: Dictionary) -> bool:
	var record: Dictionary = storage.record(id)
	if record.is_empty(): return false
	if entry.is_empty(): record.erase("encounter")
	else: record.encounter = entry.duplicate(true)
	return true

func _prepare_scan(actor: Node3D) -> void:
	if not _roaming: return
	var scanner := player.get_node_or_null("CreatureScanner")
	if scanner != null: scanner.prepare_actor(actor)


func _sync_nests(wanted: Dictionary) -> void:
	_sync_landmarks(wanted, false)


func _sync_landmarks(wanted: Dictionary, arriving: bool) -> void:
	var nearby: Array[Dictionary] = []
	var retained := {}
	var eye := player.global_position
	for key: String in wanted:
		var colony: Dictionary = storage.loaded_region(key).get("colony", {})
		if colony.is_empty() or colony.get("wandering", false): continue
		var point: Vector3 = adapter.to_local(colony.anchor)
		var distance: float = point.distance_squared_to(eye)
		if distance > NEST_VIEW_DISTANCE * NEST_VIEW_DISTANCE: continue
		nearby.append({"colony": colony, "point": point, "distance": distance})
		retained[colony.id] = true
	_retire_nest_views(retained)
	nearby.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.distance < b.distance)
	_stream_nest_views(nearby)
	if not arriving: _update_nest_scans(nearby)
	if _roaming: distant.sync(self, wanted, body().get("domesticated_animals", {}).get("registry", {}).get("animals", {}), arriving)


func _retire_nest_views(retained: Dictionary) -> void:
	# Leave the previous row visible on a turn. In a dense legacy world
	# reserve enough slots for every current site before retaining old ones.
	var trailing: Array[String] = []
	var eye := player.global_position
	for id: String in nest_views.keys():
		if retained.has(id): continue
		var nest: Node3D = nest_views[id]
		if nest.global_position.distance_squared_to(eye) > NEST_RETIRE_DISTANCE * NEST_RETIRE_DISTANCE:
			nests.erase(id)
			_remove(nest_views, id)
		else:
			trailing.append(id)
	if trailing.size() + retained.size() <= MAX_NEST_VIEWS: return
	trailing.sort_custom(func(a: String, b: String) -> bool:
		return nest_views[a].global_position.distance_squared_to(eye) > nest_views[b].global_position.distance_squared_to(eye))
	for index in trailing.size() + retained.size() - MAX_NEST_VIEWS:
		var id := trailing[index]
		nests.erase(id)
		_remove(nest_views, id)


func _stream_nest_views(nearby: Array[Dictionary]) -> void:
	for entry: Dictionary in nearby:
		var colony: Dictionary = entry.colony
		if nest_views.has(colony.id) or not _nest_job.accepts(colony.id): continue
		var biome: String = str(adapter.sample(colony.anchor).biome)
		var geometry: ArrayMesh = _nest_job.request(colony.id, int(colony.seed), adapter.terrain.surface.terrain, biome)
		if geometry == null: break
		var nest := WildNest.new()
		get_parent().add_child(nest)
		nest.global_position = entry.point + adapter.up_at(colony.anchor) * 0.03
		Space.orient(nest)
		nest.show_landmark(colony.duplicate(), geometry)
		Space.track(nest, colony.id)
		nest_views[colony.id] = nest
		_prepare_scan(nest)
		# The single worker can now prepare the next missing landmark.
	_nest_job.discard_unused()


func _update_nest_scans(nearby: Array[Dictionary]) -> void:
	var grounded := {}
	for entry: Dictionary in nearby:
		if grounded.size() >= MAX_NESTS or entry.distance > ACTIVE_DISTANCE * ACTIVE_DISTANCE: break
		var colony: Dictionary = entry.colony
		var nest: Node3D = nest_views.get(colony.id)
		if nest == null: continue
		var hit := Space.floor_hit(player, entry.point)
		if hit.is_empty(): continue
		grounded[colony.id] = hit.position + adapter.up_at(colony.anchor) * 0.03
	# Release old query slots first so the six closest valid sites can take
	# them this tick, even if the previous six are still visible behind us.
	for id: String in nests.keys():
		if grounded.has(id): continue
		nests[id].set_scannable(false)
		nests.erase(id)
	for id: String in grounded:
		var nest: Node3D = nest_views[id]
		nest.global_position = grounded[id]
		if not nests.has(id):
			nest.colony.name = Colony.display_name(self, nest.colony)
			nest.set_scannable(true)
			nests[id] = nest
		nest.refresh(player, Colony.living_members(self, nest.colony))
