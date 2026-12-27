extends SceneTree
## Exercise the same frozen inputs, primitive planning and animated roots as
## the population streamer. Archival parts stay available for scans and stats.
const Factory = preload("res://creatures/wildlife/species_assembly_factory_v7.gd")
const Preview = preload("res://creatures/runtime/creature_runtime_preview.gd")
const Encoding = preload("res://world/fauna/domestication/domestication_contract.gd")
const Start = preload("res://assembly/exchange/creature_start_templates.gd")
const Looks = preload("res://creatures/wildlife/species_appearance.gd")
const Blueprint = preload("res://creatures/editor/creature_blueprint.gd")
const Surface = preload("res://creatures/editor/creature_sculpt_surface.gd")
const Wildlife = preload("res://creatures/wildlife/procedural_wildlife_v7.gd")
const LEGS := {"grazer": 4, "predator": 4, "forager": 4, "climber": 2, "scavenger": 2, "swimmer": 0}
var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var saves := root.get_node("SaveGameService")
	saves.autosave_enabled = false
	saves._loaded_once = true
	root.get_node("GameState").start_world_with_seed(15838)
	await process_frame
	for role: String in Factory.ECOLOGICAL_ROLES:
		var coats := {}
		var forms := {}
		for code in range(24):
			var source := Factory.create_species(code, Vector2i(1, -2), role)
			var original := var_to_str(source)
			var design := Looks.model(source)
			_check(design.get("_wild_coat") == role, "No phenotype for " + role)
			if not design.has("_wild_coat"): continue
			coats[design.appearance.base_color] = true
			forms[design._wild_variant] = true
			var loaded: Dictionary = Encoding.decode(JSON.parse_string(JSON.stringify(Encoding.encode(source))))
			var other := Looks.model(loaded)
			_check(design.body.spine == other.body.spine and design.appearance == other.appearance,
				"Reload changed the silhouette or palette of " + role)
			_check(Surface.capture_skin(source) == Surface.capture_skin(design), "Prepared skin differs from live model")
			_check(original == var_to_str(source), "Appearance mutated archived design")
		var count: int = Looks.Land.KINDS.get(role, [0,1,2]).size()
		_check(coats.size() >= count and forms.size() == count, "Missing colour or shape variants of " + role)
		_live_model(Factory.create_species(88147949, Vector2i.ZERO, role), role)
	_field_shapes()
	_planets()
	_young()
	_authored()
	print(JSON.stringify({"test": "species_appearance", "checks": checks, "failures": failures, "passed": failures.is_empty()}))
	await preload("res://core/runtime_shutdown.gd").finish(self, 0 if failures.is_empty() else 1)


func _preview(design: Dictionary, young := false) -> Node3D:
	var model := Preview.new()
	model.build_part_pickers = false
	model.juvenile = young
	model.blueprint = design
	root.add_child(model)
	return model


func _live_model(source: Dictionary, role: String) -> void:
	var before := var_to_str(source)
	var stats := Blueprint.calculate_stats(source)
	var p := _preview(source)
	var mesh: ArrayMesh = p.get_node("BodyV4/SculptedSkin").mesh
	_check(Preview.cached_skin(source) == mesh, "Cache not keyed by original body")
	_check(p.body_attachment_errors.is_empty(), "Missing body sockets " + role)
	p.set_motion("walk")
	p.set_process(false)
	var rig = p._motion
	var kind: int = p._render_design._wild_variant
	var expected: int = 4 if kind == Looks.Kind.BURROWER else LEGS[role]
	_check(rig._legs.size() == expected, "Missing articulated limbs " + role)
	_check(rig._eyes._eyes.size() == 2, "Expected two independent eyes " + role)
	var markers := {}
	for part: Dictionary in rig._parts:
		var node: Node3D = part.node
		var category: String = node.get_meta("creature_part_category")
		markers[category] = true
		if category == "eyes":
			var eye: Dictionary = node.get_meta("eye_expression_sockets")[0]
			_check(eye.white.size.x > eye.white.size.y and eye.white.size.y < 0.19, "Oversized eye " + role)
			_check(node.position.x * node.basis.z.x < 0.0, "Iris faces into the skull")
		if category == "legs":
			_check(node.get_meta("sculpt_limb_rig").upper.has_node("Haunch"), "Upper leg lacks moving muscle")
	for leg: Dictionary in rig._legs:
		_check(absf(p.to_local(leg.foot.global_position).y - float(p.get_meta("ground_y"))) < 0.002, "Uneven stance " + role)
	_check(markers.has("mouth") and markers.has("tail"), "Missing nose or tail")
	_check(markers.has("fins") == (role == "swimmer"), "Unexpected fin placement")
	_check(markers.has("arms") == (role == "climber" or kind == Looks.Kind.RAPTOR), "Unexpected forelimb placement")
	for tick in 12:
		p.set_expression_pose({"eye_open": 0.0, "neck_turn": 0.18})
		p._process(1.0 / 30.0)
	for eye: Dictionary in rig._eyes._eyes:
		_check(not eye.parts[0].node.visible, "Blink lost " + role)
	_check(before == var_to_str(source) and Blueprint.calculate_stats(source) == stats, "Pose changed the species")
	p.free()


func _field_shapes() -> void:
	var silhouettes := {}
	for role: String in Looks.Land.KINDS:
		var viable := {}
		for code in range(12000, 18000):
			var diet := "predator" if code % 4 == 0 else ("scavenger" if code % 16 == 1 else "grazer")
			if diet != role: continue
			var kind := Looks.Land.select_kind(role, code)
			if not viable.has(kind): viable[kind] = code
			if viable.size() == Looks.Land.KINDS[role].size(): break
		_check(viable.size() == Looks.Land.KINDS[role].size(), "Some forms unreachable for diet " + role)
		for kind: int in viable:
			var source := Factory.create_species(viable[kind],Vector2i.ZERO,role)
			_live_model(source, role)
			var original := var_to_str(source)
			var form := Looks.model(source)
			silhouettes[var_to_str(form.body.spine)] = true
			var elite := Wildlife.visual_design(source,"alpha")
			_check(Looks.model(elite).body.spine != form.body.spine, "Alpha has no withers")
			var giant := Wildlife.visual_design(source,"beast")
			var body := Looks.model(giant)
			_check(body._wild_variant == (Looks.Kind.CROWN if role == "grazer" else Looks.Kind.CINDER), "Generic giant")
			_check(Surface.capture_skin(giant) == Surface.capture_skin(body), "Far and near giant differ")
			_check(original == var_to_str(source) and not source.has("_wild_rank"), "Rank leaked into save")
		for rank in ["alpha", "beast"]:
			var source := Factory.create_species(viable.values()[0],Vector2i.ZERO,role)
			var display := Wildlife.visual_design(source,rank)
			var preview := _preview(display)
			var skin := Preview.cached_skin(display)
			_check(skin != null and skin != Preview.cached_skin(source), "Rank cache collision")
			_check(preview.body_attachment_errors.is_empty(), "Invalid attachment on " + role + " " + rank)
			preview.set_motion("walk")
			preview.set_process(false)
			for i in 12: preview._process(1.0/30.0)
			for leg: Dictionary in preview._motion._legs:
				_check(leg.foot.global_position.is_finite(), "Invalid foot on " + rank)
			preview.free()
	_check(silhouettes.size() == 13, "Duplicate land silhouette")


func _planets() -> void:
	var habitats := [
		{"world": 6130233, "biome": "savanna", "climate": "arid", "gravity": 8.6},
		{"world": 3046182531, "biome": "snow", "climate": "frozen", "gravity": 11.6},
		{"world": 3210097918, "biome": "dense_forest", "climate": "earth_temperate", "gravity": 9.81}
	]
	var tested := {}
	var giants := {}
	var shared := {}
	for origin: Dictionary in habitats:
		var types := {}
		for role: String in Looks.Land.KINDS:
			for i in 28:
				# Keep the blueprint constant across planets. Compare only
				# discrete anatomy, not paint, IDs, scale or continuous jitter.
				var source := Factory.create_species(265288868 if i == 2 else 370901+i,Vector2i.ZERO,role)
				var original := var_to_str(source)
				var rank := "beast" if i == 0 else ("alpha" if i == 1 else "")
				var display := Wildlife.visual_design(source,rank,origin)
				var model := Looks.model(display)
				var loaded: Dictionary = Encoding.decode(JSON.parse_string(JSON.stringify(Encoding.encode(source))))
				var again := Looks.model(Wildlife.visual_design(loaded,rank,origin))
				_check(again._lineage == model._lineage and again._mantle == model._mantle and
					again.appearance == model.appearance and again.body.spine == model.body.spine,
					"Appearance changed after decoding a stored species")
				_check(Surface.capture_skin(display) == Surface.capture_skin(model), "Worker changed planetary skin")
				var signature: Array = [model._wild_variant,model._mantle.ridge]
				var legs := 0
				for p: Dictionary in model.parts:
					signature.append(p.part_id)
					if p.category == "legs": legs += 2
				_check(legs == model._lineage.pairs*2 and legs in [2,4,6,8], "Unsupported limb plan")
				var key := str(signature)
				if rank == "beast":
					giants[key] = true
				else: types[key] = true
				if rank == "beast" or not tested.has(legs):
					_planet_rig(display,legs)
					tested[legs] = true
				_check(var_to_str(source) == original, "Planet or rank entered the frozen design")
		_check(types.size() >= 18, "Too many copies of one build")
		if origin == habitats[0]: shared = types
		else:
			for key: String in shared.keys():
				if not types.has(key): shared.erase(key)
	_check(shared.size() < 5 and giants.size() >= 5, "Planets recycle too many silhouettes")
	_check(tested.size() == 4, "Missing leg count in planetary walk test")
	var base := Factory.create_species(27861,Vector2i.ZERO,"grazer")
	var local: Dictionary = habitats[0].duplicate()
	var a := Looks.model(Wildlife.visual_design(base,"",local))
	local.gravity = 16.0
	var b := Looks.model(Wildlife.visual_design(base,"",local))
	_check(a._lineage.leg > b._lineage.leg and b.body.shape.x > a.body.shape.x, "Gravity has no effect")
	local.climate = "frozen"
	var c := Looks.model(Wildlife.visual_design(base,"",local))
	_check(c.appearance != b.appearance and c.body.shape.x > b.body.shape.x, "Frozen phenotype missing")
	local.biome = "coast"
	var shore := Looks.model(Wildlife.visual_design(base,"",local))
	for p: Dictionary in shore.parts:
		if p.category == "legs": _check(p.end_part_id == "feet_webbed", "Shore feet missing")


func _planet_rig(design: Dictionary, legs: int) -> void:
	var p := _preview(design)
	p.set_motion("walk")
	p.set_process(false)
	_check(p.body_attachment_errors.is_empty(), "Invalid planetary sockets")
	_check(p._motion._legs.size() == legs and p._motion._eyes._eyes.size() == 2, "Lost rig parts")
	var far := preload("res://world/surface/distant_wildlife.gd").Assembly.new()
	far.begin(design,false)
	_check(far.assemble(Time.get_ticks_usec() + 30000000), "Distant body incomplete")
	_check(far.get_node("BodyV4/SculptedSkin").mesh == p.get_node("BodyV4/SculptedSkin").mesh and
		far._render_design._lineage == p._render_design._lineage, "Distant body changed at admission")
	for i in 18:
		p._motion.sample("walk",float(i)/18.0)
		for limb: Dictionary in p._motion._legs:
			_check(limb.foot.global_position.is_finite(), "Invalid planetary stride")
	far.free()
	p.free()


func _young() -> void:
	var source := Factory.create_species(88147949, Vector2i.ZERO, "grazer")
	var grown := _preview(source)
	var calf := _preview(source, true)
	_check(grown.get_node("BodyV4/SculptedSkin").mesh == calf.get_node("BodyV4/SculptedSkin").mesh, "Age split the skin cache")
	for part: Node in grown.get_children():
		var category: String = part.get_meta("creature_part_category", "")
		if category not in ["horns", "eyes", "legs"]: continue
		var child: Node3D = calf.get_node(NodePath(part.name))
		if category == "horns": _check(child.scale.x < part.scale.x * 0.4, "Calf has adult antlers")
		if category == "eyes": _check(child.scale.x > part.scale.x, "Missing juvenile eye proportions")
		if category == "legs": _check(child.transform == part.transform, "Age moved the foot socket")
	grown.free()
	calf.free()


func _authored() -> void:
	var design := Factory.create_species(411, Vector2i.ZERO, "predator")
	design.appearance.base_color = "112233"
	_check(is_same(Looks.model(design), design), "Wild colours replaced a user dye")
	design.appearance.erase("base_color")
	design.assembly.revision += 1
	_check(is_same(Looks.model(design), design), "Edited assembly lost its own parts")
	for package: Dictionary in Start.packages():
		var entry := Start.prepare(package, Start.standard_form())
		_check(entry.ok, "Cannot load a starter")
		if not entry.ok: continue
		var b: Dictionary = entry.blueprint
		_check(is_same(Looks.model(b), b) and b.body.spine[1].width_scale > b.body.spine[2].width_scale,
			"Starter lacks editable head and neck")
		var p := _preview(b)
		_check(p.body_attachment_errors.is_empty(), "Detached starter sockets")
		p.free()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message)
