extends RefCounted
## Interactive resources use the same V9 planet/biome palette as the ecosystem.
## Geometry is instance-seeded; a harvest only changes the separate fruit mesh.
const Voxels = preload("res://world/visuals/scenery/resource_voxel_mesh.gd")
const Flora = preload("res://world/visuals/scenery/flora_species_factory_v9.gd")
const FORMS: Array[String] = ["bramble", "upright", "tiered", "fan", "arch", "cushion"]

static func species(profile: Dictionary, biome: String, seed_value: int) -> Dictionary:
	return Flora.create_species_variant(profile, biome, "dense_bush_v2", posmod(seed_value, 6))

static func forage(seed_value: int, span: float, tall: float, count: int, voxel: float,
	gap: float, profile: Dictionary, biome: String) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var style: Dictionary = species(profile, biome, seed_value)
	var palette: Dictionary = style.palette
	var form: int = posmod(seed_value, FORMS.size())
	var cell: Vector3 = Vector3.ONE * voxel * 0.36
	var crowns: Array = []
	var yaw: Basis = Basis(Vector3.UP, random.randf() * TAU)
	var stretch := Vector3(random.randf_range(0.85, 1.05), 1.0, random.randf_range(0.85, 1.05))
	match form:
		0: # Broad, low branching bramble.
			for i in range(5):
				var angle: float = i * TAU / 5.0
				crowns.append([Vector3(cos(angle)*0.42, 0.40, sin(angle)*0.42), Vector3(0.37,0.30,0.37)])
		1: # Narrow vertical crowns with exposed stems.
			for i in range(3):
				var angle: float = i * TAU / 3.0
				crowns.append([Vector3(cos(angle)*0.35, 0.58, sin(angle)*0.35), Vector3(0.23,0.40,0.23)])
		2: # Stepped whorls, reducing toward the tip.
			for layer in range(3):
				for i in range(3):
					var angle: float = i * TAU / 3.0 + layer * 0.7
					var width: float = 0.43 - layer * 0.12
					crowns.append([Vector3(cos(angle)*width, 0.28+layer*0.28, sin(angle)*width), Vector3(width,0.16,width)])
		3: # A flat fan, visibly different from a circular shrub.
			for i in range(5):
				crowns.append([Vector3((i-2)*0.28, 0.72-absf(i-2)*0.12, 0), Vector3(0.26,0.25,0.22)])
		4: # Two rising branches with an open arch below the crown.
			for i in range(7):
				var angle: float = float(i) * PI / 6.0
				crowns.append([Vector3(cos(angle)*0.56, 0.32+sin(angle)*0.48, 0), Vector3(0.26,0.20,0.32)])
		5: # Ground-hugging cushion, several offset pads.
			for i in range(3):
				var angle: float = i * TAU / 3.0
				crowns.append([Vector3(cos(angle)*0.27, 0.25, sin(angle)*0.27), Vector3(0.50,0.22,0.50)])
	var cells: Dictionary = {}
	var leaves: Dictionary = {}
	var low: Color = palette.get("foliage_shadow", Color("294c36"))
	var high: Color = palette.get("foliage_highlight", Color("8daa62"))
	var bark: Color = palette.get("bark_base", Color("705037"))
	for crown: Array in crowns:
		var center: Vector3 = yaw * (crown[0] * Vector3(span,tall,span) * stretch)
		center.y *= random.randf_range(0.91, 1.06)
		var radii: Vector3 = crown[1] * Vector3(span,tall,span) * random.randf_range(0.88, 1.06)
		var root: Vector3 = Vector3(signf(crown[0].x)*span*0.45, cell.y*0.5, 0) if form == 4 else Vector3(0,cell.y*0.5,0)
		Voxels.line(cells, yaw * root, center, cell, bark)
		var reach := Vector3i((radii / cell).ceil())
		var origin := Vector3i((center / cell).round())
		for x in range(-reach.x, reach.x+1):
			for y in range(-reach.y, reach.y+1):
				for z in range(-reach.z, reach.z+1):
					var key: Vector3i = origin + Vector3i(x,y,z)
					var point: Vector3 = Vector3(key) * cell
					var distance: float = ((point-center)/radii).length_squared()
					if point.y < cell.y*1.5 or distance > 1.0: continue
					if distance > 0.70 and random.randf() < gap: continue
					leaves[key] = low.lerp(high, clampf(point.y/tall*0.8+random.randf_range(-0.06,0.12), 0.0, 1.0))
	cells.merge(leaves, true)
	# Pick an exposed rim for each cluster, alternating shoulder and crown.
	# A high-contrast fruit, a sunlit tip and a small calyx read at walk zoom.
	var fruit: Dictionary = {}
	var clusters := PackedVector3Array()
	var fruit_cell: Vector3 = cell * 0.94
	var fruit_palette: Array[Color] = [Color("ed384d"), Color("ff972f"), Color("7384ed"), Color("fa5530"), Color("d64aab")]
	var fruit_color: Color = fruit_palette[posmod(int(style.species_seed / 7), fruit_palette.size())]
	var phase := random.randf() * TAU
	var occupied: Array[Vector3] = []
	for i in range(maxi(count, 7)):
		var angle := phase + float(i) * 2.399963
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var direction := outward + Vector3.UP * (0.32 if i % 2 == 0 else 1.15)
		var best := -INF
		var tip := Vector3.ZERO
		for key: Vector3i in leaves:
			var point := Vector3(key) * cell
			var score := direction.dot(point)
			if score <= best or point.y < cell.y * 1.6: continue
			var free := true
			for previous in occupied:
				if point.distance_squared_to(previous) < 5.0 * cell.x * cell.x:
					free = false
					break
			if free:
				best = score
				tip = point
		if best == -INF: continue
		occupied.append(tip)
		var center := Vector3i(((tip + outward * cell.x * 1.05 + Vector3.UP * cell.y * 0.65) / fruit_cell).round())
		var side := Vector3i.RIGHT if absf(outward.z) > absf(outward.x) else Vector3i.BACK
		clusters.append(Vector3(center) * fruit_cell)
		fruit[center] = fruit_color.lightened(0.26)
		fruit[center + side] = fruit_color
		fruit[center + Vector3i.DOWN] = fruit_color.darkened(0.16)
		fruit[center + Vector3i.UP] = high.lightened(0.22)
	var fruit_mesh := Voxels.build(fruit, fruit_cell)
	# Keep local cluster centres with the mesh even when harvest hides it.
	fruit_mesh.set_meta("fruit_centers", clusters)
	fruit_mesh.set_meta("fruit_color", fruit_color)
	return {"foliage": Voxels.build(cells, cell), "fruit": fruit_mesh,
		"form": FORMS[form], "species_id": style.species_id, "occupied_cells": cells.size()}

static func nest(seed_value: int, radius: float, voxel: float, strands: int, layers: int,
	gap: float, profile: Dictionary, biome: String) -> ArrayMesh:
	var palette: Dictionary = species(profile, biome, seed_value).palette
	return Voxels.materialize(nest_data(seed_value, radius, voxel, strands, layers, gap, palette))


# No shared renderer state is touched during seeding or face generation.
static func nest_data(seed_value: int, radius: float, voxel: float, strands: int, layers: int,
	gap: float, palette: Dictionary) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var bark: Color = palette.get("bark_base", Color("795740"))
	var moss: Color = palette.get("foliage_base", Color("58714a"))
	var straw: Color = Color("e5ad5c").lerp(bark.lightened(0.36), 0.22)
	# Keep the stems warm at grazing angles. The three accents mix the
	# planet's own pigments with the material brought back to the bowl.
	var style := posmod(seed_value, 3)
	var accent: Color = [Color("ffb446"), Color("72d9bd"), Color("ff8866")][style]
	var leaf := moss.lerp(Color("73ad49"), 0.45)
	bark = bark.lerp(Color("924925"), 0.33)
	var cell := Vector3(voxel*0.26, voxel*0.18, voxel*0.26)
	var cells: Dictionary = {}
	var ellipse := Vector3(random.randf_range(0.91,1.06), 1, random.randf_range(0.91,1.06))
	var yaw: Basis = Basis(Vector3.UP, random.randf()*TAU)
	# A shallow cupped bed, with flecks and short interwoven fibers.
	# Rasterize the rotated ellipse in reverse. Rounding already rotated
	# grid coordinates used to leave small holes in the bedding.
	var reach: int = ceili(radius * 1.06 / cell.x)
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			var local := (Vector3(x, 0, z) * yaw) / ellipse
			var distance := local.length() * cell.x / radius
			if distance > 0.95: continue
			var height := 1 + floori(pow(distance, 3.0) * 3.0)
			var shade := 0.12 + 0.08 * sin(distance * 24.0 + local.z * 0.16)
			cells[Vector3i(x, height, z)] = straw.darkened(shade + random.randf_range(0.01, 0.09))
	for i in range(strands*3):
		var angle: float = random.randf()*TAU
		var center := Vector3(cos(angle),0,sin(angle))*random.randf_range(0.1,0.78)*radius
		center.y = cell.y*(2.2+pow(center.length()/radius,3)*3)
		var direction: Vector3 = Vector3(cos(angle+1.4),0,sin(angle+1.4))*random.randf_range(0.07,0.20)*radius
		if random.randf() >= gap:
			Voxels.line(cells, yaw*((center-direction)*ellipse), yaw*((center+direction)*ellipse), cell, straw.lightened(random.randf_range(-0.1,0.16)))
	# Staggered tangential branch segments form a woven rim, with a low entrance.
	for layer in range(layers+2):
		for i in range(strands):
			var angle: float = (i+layer*0.45)*TAU/strands
			if layer > 0 and sin(angle) > 0.88: continue
			var r: float = radius * (0.945 + 0.045 * sin(angle * 5 + layer * PI) + random.randf_range(-0.02,0.02))
			var center := Vector3(cos(angle)*r, (layer+1.0)*voxel*0.42, sin(angle)*r)
			var tangent := Vector3(-sin(angle),random.randf_range(-0.14,0.14),cos(angle))
			var half_length: float = radius*random.randf_range(0.17,0.29)
			for thickness in range(2):
				var lift := Vector3.UP*thickness*cell.y
				Voxels.line(cells, yaw*((center-tangent*half_length+lift)*ellipse), yaw*((center+tangent*half_length+lift)*ellipse), cell, bark.lightened(random.randf_range(0.02,0.12) + 0.12 * (layer % 2)))
	# Local leaves caught in the lower rim tie it to the planet's vegetation.
	for i in range(strands/2):
		var angle: float = random.randf()*TAU
		var center: Vector3 = yaw*(Vector3(cos(angle)*radius,cell.y*2,sin(angle)*radius)*ellipse)
		for x in range(-1,2):
			for z in range(-1,2):
				cells[Vector3i((center/cell).round())+Vector3i(x,0,z)] = moss.lightened(random.randf_range(-0.08,0.12))
	# Leave the lowered front entirely free. A handful of bound rushes
	# and leaf fans break up the far rim without suggesting a collectible.
	_rim_details(cells, cell, yaw, ellipse, radius, layers, style, bark, leaf, straw, accent)
	return Voxels.surface_data(cells, cell)


static func _rim_details(cells: Dictionary, cell: Vector3, yaw: Basis, ellipse: Vector3,
		radius: float, layers: int, style: int, bark: Color, leaf: Color, straw: Color, accent: Color) -> void:
	var rim := cell.y * (layers + 2.0) * 2.33
	for tuft in range(5):
		var angle := -2.95 + tuft * 0.69 + style * 0.09
		var out := yaw * Vector3(cos(angle), 0, sin(angle))
		var across := out.cross(Vector3.UP)
		var base := yaw * (Vector3(cos(angle), 0, sin(angle)) * ellipse) * radius * 0.94
		# Wicker ties wrap over the upper twigs.
		var knot := base + Vector3.UP * rim
		for band: int in [-1, 1]:
			var end := knot + across * band * cell.x
			Voxels.line(cells, end - out * cell.x, end + out * cell.x, cell, straw)
			Voxels.line(cells, end + out * cell.x, end + out * cell.x * 2.0 - Vector3.UP * rim * 0.52, cell, straw.darkened(0.15))
		var root := base + out * cell.x * 1.65 + Vector3.UP * rim * 0.52
		for arm in range(-1, 2):
			var tip := root + out * (0.108 + 0.045 * style) + across * (arm * 0.18)
			tip.y += 0.13 if arm else 0.22
			Voxels.line(cells, root, tip, cell, leaf.lightened(0.09 * (arm + 1)))
			Voxels.line(cells, root, tip.lerp(root, 0.22) + across * cell.x, cell, leaf.darkened(0.1))
		if tuft % 2 != 0: continue
		var fan_size := 1.0 if radius > 1.5 else 0.48
		var tie := knot + out * cell.x
		for arm in range(-1, 2):
			var height := fan_size * (0.34 - 0.075 * absf(arm) + 0.046 * style)
			var tip := tie + Vector3.UP * height + out * 0.11 + across * 0.19 * arm
			Voxels.line(cells, root, tip, cell, bark)
			var plume := tip.lerp(tie, 0.42)
			Voxels.line(cells, plume, tip, cell, accent)
			Voxels.line(cells, plume - across * cell.x, tip, cell, accent.lightened(0.25))
			cells[Vector3i((tip / cell).round())] = straw.lightened(0.57)
