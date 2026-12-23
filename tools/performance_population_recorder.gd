extends RefCounted
## Route-only instrumentation. Poll physical publication each frame and pending
## regional records every 250 ms; never alter the game clock, budgets or actors.
const Space = preload("res://world/surface/gameplay_space.gd")
const Model = preload("res://world/surface/campaign_population_state.gd")
const LIMIT: int = 4096
var events: Array[Dictionary] = []
var generated: Dictionary = {}
var eligible: Dictionary = {}
var physical: Dictionary = {}
var started: int = 0
var next_scan: int = 0
var dropped: int = 0
var next_view: int = 0
var seen: Dictionary = {}

func sample(population: Node, now: int) -> void:
	if started == 0: started = now
	if now >= next_scan:
		next_scan = now + 250000
		for cell: Dictionary in Model.Cells.nearby(population.descriptor, population.player.location()).values():
			var region: Dictionary = population.storage.region(cell.id, false)
			if region.is_empty() or not region.generated: continue
			if not generated.has(cell.id):
				generated[cell.id] = true
				var center: Dictionary = Model.Cube.address(population.descriptor.id, cell.face,
					-1.0 + (cell.x + 0.5) * cell.step, -1.0 + (cell.y + 0.5) * cell.step)
				center.height = population.player.location().height
				_event({"kind":"region", "id":cell.id, "since_population_ms":(now-started)/1000.0,
					"distance_m":Space.resolve(population, center).distance_to(population.player.global_position)})
			for section: String in ["objects", "plants"]:
				for record: Dictionary in region[section].values():
					if Space.resolve(population, record.location).distance_to(population.player.global_position) < population.ACTIVE_DISTANCE:
						var key: String = section + ":" + str(record.id)
						if not eligible.has(key): eligible[key] = now
	var current: Dictionary = {}
	for kind: String in ["animals", "plants", "nests"]:
		for id: String in population.get(kind):
			var node: Node3D = population.get(kind)[id]
			if not is_instance_valid(node): continue
			var key: String = kind + ":" + id
			current[key] = true
			if physical.has(key): continue
			var entry: Dictionary = {"kind":kind, "id":id, "since_population_ms":(now-started)/1000.0,
				"distance_m":node.global_position.distance_to(population.player.global_position)}
			var pending_key: String = ("objects" if kind == "animals" else "plants") + ":" + id
			entry.eligible_wait_lower_bound_ms = (now-int(eligible[pending_key]))/1000.0 if eligible.has(pending_key) else null
			if kind == "animals":
				entry.role = node.ecological_role
				entry.colony_id = node.colony_id
			_event(entry)
	physical = current

func sample_camera(population: Node, stage: String, now: int) -> void:
	# The same animal ID crosses from a far view to a physical actor. Count
	# its first frustum entry once per direction, even across that transition.
	if now < next_view: return
	next_view = now + 100000
	var camera: Camera3D = population.player.get_viewport().get_camera_3d()
	if camera == null: return
	for category: String in ["animals", "nest_views", "distant"]:
		var actors: Dictionary = population.distant.views if category == "distant" else population.get(category)
		var kind: String = "nests" if category == "nest_views" else "animals"
		for id: String in actors:
			var key: String = stage + ":" + kind + ":" + id
			if seen.has(key): continue
			var actor: Node3D = actors[id]
			if not is_instance_valid(actor) or not actor.is_visible_in_tree(): continue
			if not camera.is_position_in_frustum(actor.global_position): continue
			seen[key] = true
			_event({"kind":"camera_entry", "entity":kind, "id":id, "stage":stage, "representation":category,
				"since_population_ms":(now-started)/1000.0,
				"distance_m":actor.global_position.distance_to(population.player.global_position)})


func _event(entry: Dictionary) -> void:
	if events.size() < LIMIT: events.append(entry)
	else: dropped += 1

func report() -> Dictionary:
	return {"events":events.duplicate(true), "dropped_events":dropped, "limit":LIMIT,
		"pending_poll_ms":250, "camera_note":"Object origin inside camera frustum, sampled every 100 ms. Occlusion and actual pixels require visual review.",
		"note":"Physical publication sampled per process frame; pending eligibility sampled every 250 ms, so waits are lower bounds. Distance at publication measures proximity pop-in, not camera visibility."}
