extends RefCounted
## One continuous field shared by orbit, landing, terrain tiles and boots.
const Surface = preload("res://world/space/planet_surface.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const Expedition = preload("res://space/testflight/expedition.gd")
var sites: Array[Dictionary] = []
const SEA := 0.486
var radius: float
var station: float
var dry: bool
var seed: int
var surface: RefCounted
var hills := FastNoiseLite.new()
var detail := FastNoiseLite.new()

func _init(body: Dictionary) -> void:
	radius = body.radius
	dry = body.kind == "moon"
	seed = int(body.seed)
	surface = Surface.new({"radius":radius,"seed":seed,"terrain_revision":1})
	hills.seed = seed + 319
	hills.fractal_octaves = 3
	hills.frequency = 0.004
	detail.seed = seed + 525
	detail.fractal_octaves = 2
	detail.frequency = 0.024
	station = maxf(2.7,(value(Vector3.UP)-(0.22 if dry else SEA))*radius*0.061+7)

	sites = Expedition.populate(self,body)

func reserved(d: Vector3) -> bool:
	for item: Dictionary in sites:
		if d.distance_to(item.up)*radius<26: return true
	# Keep the short trail out of the outpost clear for new pilots.
	if d.y>0.999 and d.z<=0 and d.z*radius> -42.0:
		return absf((d.x-0.466*d.z)*radius-4.25)<4.8
	return false

func value(d: Vector3) -> float:
	var macro: float = surface.height_at(d)/80.0
	var regional: float = surface.continents.get_noise_3dv(d*3.65)
	var headlands: float = surface.detail.get_noise_3dv(d*4.85)
	var bays: float = surface.detail.get_noise_3dv(d*10.7)
	var v := 0.485+macro*0.233+regional*0.168+headlands*0.084+bays*0.039
	# Keep the north station dry without imposing a circular coastline.
	var gap := d.distance_to(Vector3.UP)
	var local := 0.626+0.072*regional+0.093*headlands+0.042*bays
	var mix_in := smoothstep(0.008,0.275,gap*(1.0+0.34*headlands+0.23*regional))
	return clampf(lerpf(maxf(local,0.551),v,mix_in),0.08,0.96)

func height(d: Vector3, v: float = -1.0) -> float:
	if v < 0: v = value(d)
	if not dry and v < SEA: return 0
	var gap := d.distance_to(Vector3.UP)*radius
	var fade := smoothstep(13.0,78.0,gap)
	var p := d*radius
	var ridge := hills.get_noise_3dv(p)*21.0 + detail.get_noise_3dv(p)*1.72
	var raw := (v-(0.22 if dry else SEA))*radius*0.061
	if not dry: ridge *= smoothstep(SEA,0.54,v)
	var ground := maxf(0.0,raw+ridge)
	var base := station + (1.0/maxf(0.9,d.y)-1.0)*radius
	return lerpf(lerpf(base,base+ridge*0.38,fade),ground,smoothstep(42,0.042*radius,gap))

func water(d: Vector3) -> bool:
	return not dry and value(d) < SEA

func point(d: Vector3, extra := 0.0) -> Vector3:
	return d*(radius+height(d)+extra)

func floor_frame(d: Vector3, front: Vector3) -> Basis:
	var tangent := Cube.frame(d,front)
	var a := point((d+tangent.x*(1.2/radius)).normalized())-point((d-tangent.x*(1.2/radius)).normalized())
	var b := point((d+tangent.z*(1.2/radius)).normalized())-point((d-tangent.z*(1.2/radius)).normalized())
	return Cube.frame(b.cross(a).normalized(),front)

func zone(d: Vector3) -> String:
	var v := value(d)
	if dry: return "LAND_MOON"
	if v < SEA: return "LAND_WATER"
	if v < SEA+0.036: return "LAND_BEACH"
	if v > 0.72: return "LAND_PEAKS"
	return "LAND_PLAIN"

static func coordinates(d: Vector3) -> String:
	return "%+.3f°   %+.3f°" % [rad_to_deg(asin(clampf(d.y,-1.0,1.0))), rad_to_deg(atan2(d.x, -d.z)) if absf(d.y)<1.0 else 0.0]

# Find the front-most crossing of the displaced globe. March conservatively
# near the silhouette and refine the hit in metres, not latitude/longitude.
func pick(eye: Vector3, ray: Vector3) -> Vector3:
	var t := -eye.dot(ray)
	var margin := radius*1.065
	var disc := margin*margin - (eye+ray*t).length_squared()
	if disc < 0 or t < 0: return Vector3.ZERO
	var near := maxf(0,t-sqrt(disc))
	for i in 96:
		var p := eye+ray*near
		var distance := p.length()-radius-height(p.normalized())
		if distance <= 0.025: return p.normalized()
		if near>=t: break
		near = minf(t,near+maxf(0.07,distance*0.73))
	return Vector3.ZERO
