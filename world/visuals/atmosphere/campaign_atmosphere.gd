extends Node3D
## Presentation-only owner. Reads the campaign clock and canonical radial frame;
## never writes terrain, saves, camera overrides or simulation state.
const GraphicsPreferences = preload("res://core/graphics_preferences.gd")
const Cube = preload("res://world/space/cube_sphere.gd")
const SKY_SHADER = preload("res://world/visuals/atmosphere/campaign_sky.gdshader")
const DAY_SECONDS: float = 1440.0
const CLOCK_START: float = 0.625 # The starting home view is afternoon daylight.
var environment: Environment
var sun: DirectionalLight3D
var night_fill: DirectionalLight3D
var sky_material: ShaderMaterial
var quality: int = 1
var graphics_values: Dictionary = GraphicsPreferences.preset(1)
var source: Callable
var _profile: Dictionary = {}
var _seed: int = 0
var _elapsed: float = 0.0
var _moisture: float = 0.5
var _sun_direction := Vector3(0, 0.6, 0.8).normalized()
var _base_sun_direction := Vector3(0, 0.6, 0.8).normalized()
var _day_axis := Vector3.RIGHT
var _tick: float = 0.0
var _configured: bool = false
var _forward_plus: bool = false
var _weather: Node
var _previous_weather_clouds: bool = true

func _ready() -> void:
	name = "CampaignAtmosphere"
	add_to_group(&"campaign_atmosphere")
	process_priority = 90 # Before the camera-owned underwater override.
	environment = Environment.new()
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = environment
	add_child(world)
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	# Sky COLOR is sRGB in Compatibility and linear in Forward+. Color-hinted
	# uniforms translate the same existing linear night values for both paths.
	sky_material.set_shader_parameter("night_horizon_color", Color(0.017, 0.025, 0.055).linear_to_srgb())
	sky_material.set_shader_parameter("night_zenith_color", Color(0.003, 0.007, 0.023).linear_to_srgb())
	sky_material.set_shader_parameter("night_cloud_color", Color(0.025, 0.036, 0.065).linear_to_srgb())
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_height_density = 0.0 # A global Y-height fog is wrong on a sphere.
	environment.fog_sky_affect = 0.0
	environment.fog_depth_curve = 1.25
	environment.fog_sun_scatter = 0.18
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 0.9
	environment.ssao_power = 1.15
	environment.ssao_light_affect = 0.03
	environment.glow_intensity = 0.16
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.15
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.volumetric_fog_length = 160.0
	environment.volumetric_fog_detail_spread = 1.4
	environment.volumetric_fog_anisotropy = 0.65
	environment.volumetric_fog_sky_affect = 0.0
	environment.volumetric_fog_ambient_inject = 0.25
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_fade_start = 0.8
	sun.shadow_bias = 0.035
	sun.light_angular_distance = 0.6
	add_child(sun)
	# Cool skylight grazes upper faces at night. No new shadow maps, sky
	# discs, fog injection or changes to the saved exposure preference.
	night_fill = DirectionalLight3D.new()
	night_fill.name = "NightSkyFill"
	night_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	night_fill.light_color = Color("98bdfa")
	night_fill.light_specular = 0.12
	night_fill.light_volumetric_fog_energy = 0.0
	night_fill.light_energy = 0.0
	night_fill.shadow_enabled = false
	night_fill.visible = false
	add_child(night_fill)
	var settings := get_node_or_null("/root/DisplaySettings")
	if settings != null:
		apply_graphics(settings.graphics_values, settings.atmosphere_quality)
	else:
		set_quality(1)

func configure(profile: Dictionary, seed_value: int, anchor_up: Vector3, sampler: Callable) -> void:
	_profile = profile.get("atmosphere", {}).duplicate(true)
	_seed = seed_value
	source = sampler
	var weather := get_parent().get_node_or_null("Weather")
	if weather != _weather and weather != null and weather.has_method("snapshot"):
		_weather = weather
		_previous_weather_clouds = weather.clouds_enabled
		weather.clouds_enabled = false # One sky owner; weather retains precipitation.
	var frame: Basis = Cube.frame(anchor_up.normalized())
	# The saved spawn fixes the body's solar frame; camera travel changes local
	# elevation. Rotation below reads the existing persisted campaign clock.
	_sun_direction = (frame.y * 0.57 + frame.z * 0.74 + frame.x * 0.35).normalized()
	_base_sun_direction = _sun_direction
	_day_axis = frame.x
	sun.basis = Basis.looking_at(-_sun_direction, _day_axis)
	sky_material.set_shader_parameter("sun_direction", _sun_direction)
	sky_material.set_shader_parameter("star_seed", float(posmod(seed_value, 10000)))
	_configured = true
	update_view(0.0, true)

func _exit_tree() -> void:
	if is_instance_valid(_weather):
		_weather.clouds_enabled = _previous_weather_clouds

func set_quality(value: int) -> void:
	apply_graphics(GraphicsPreferences.preset(clampi(value, 0, 2)), clampi(value, 0, 2))

func apply_graphics(values: Dictionary, preset_index: int = GraphicsPreferences.CUSTOM) -> void:
	graphics_values = GraphicsPreferences.normalize(values)
	quality = clampi(preset_index, 0, GraphicsPreferences.CUSTOM)
	if environment == null: return
	_forward_plus = RenderingServer.get_current_rendering_method() == "forward_plus"
	environment.ssao_enabled = graphics_values.ssao_enabled and _forward_plus
	environment.ssao_intensity = graphics_values.ssao_strength
	environment.glow_enabled = graphics_values.bloom_enabled and _forward_plus
	environment.glow_intensity = graphics_values.bloom_strength
	environment.volumetric_fog_enabled = graphics_values.fog_enabled and _forward_plus
	environment.fog_enabled = float(graphics_values.haze_strength) > 0.0
	sun.shadow_enabled = graphics_values.shadows_enabled
	sun.light_angular_distance = graphics_values.shadow_softness
	sun.directional_shadow_max_distance = graphics_values.shadow_distance
	sky_material.set_shader_parameter("clouds_enabled", graphics_values.clouds_enabled)
	sky_material.set_shader_parameter("cloud_octaves", [2, 4, 5][int(graphics_values.cloud_quality)])
	GraphicsPreferences.apply_image(environment, graphics_values)
	if _configured: update_view(0.0, true) # Settings also take effect while paused.

func _process(delta: float) -> void:
	if not _configured: return
	_tick += delta
	if _tick < 0.1: return
	var step: float = _tick
	_tick = 0.0
	update_view(step)

func update_view(delta: float, immediate: bool = false) -> void:
	if not source.is_valid(): return
	var sample: Dictionary = source.call()
	if sample.is_empty(): return
	var up: Vector3 = sample.get("up", Vector3.UP)
	if not up.is_finite() or up.length_squared() < 0.5: return
	up = up.normalized()
	_elapsed = float(sample.get("seconds", _elapsed))
	# One campaign clock drives both the visible day and the weather forecast.
	# A fixed body-space axis keeps the star stable when the camera travels.
	_sun_direction = _base_sun_direction.rotated(_day_axis, TAU * fposmod(_elapsed, DAY_SECONDS) / DAY_SECONDS)
	sun.basis = Basis.looking_at(-_sun_direction, _day_axis)
	sky_material.set_shader_parameter("sun_direction", _sun_direction)
	var wet: float = clampf(float(sample.get("moisture", 0.5)), 0.0, 1.0)
	var weather: Dictionary = sample.get("weather", {})
	var atmosphere_present: bool = bool(weather.get("atmosphere_present", true))
	# Weather owns the persisted climate. Apply its vacuum flag to this sky owner,
	# including when settings change while paused or after returning from space.
	environment.fog_enabled = atmosphere_present and float(graphics_values.haze_strength) > 0.0
	environment.volumetric_fog_enabled = atmosphere_present and graphics_values.fog_enabled and _forward_plus
	sky_material.set_shader_parameter("atmosphere_present", atmosphere_present)
	sky_material.set_shader_parameter("clouds_enabled", atmosphere_present and graphics_values.clouds_enabled)
	var precipitation: float = clampf(float(weather.get("precipitation", 0.0)), 0.0, 1.0)
	_moisture = wet if immediate else lerpf(_moisture, wet, 1.0-exp(-maxf(delta,0.0)*0.5))
	var altitude: float = float(sample.get("height", 0.0))
	var air: float = exp(-maxf(altitude, 0.0)/6000.0) if atmosphere_present else 0.0
	var elevation: float = up.dot(_sun_direction)
	var daylight: float = smoothstep(-0.16, 0.12, elevation)
	# Filmic's default white point (1.0) clips sunlit pale materials. Give
	# daylight highlights headroom without changing the saved exposure control
	# or the existing night-side visibility. This uses the same tonemap pass.
	environment.tonemap_white = lerpf(1.0, 2.0, daylight)
	var sunset: float = (1.0-smoothstep(0.05,0.55,absf(elevation))) * daylight
	var top: Color = _profile.get("sky_top", Color("418ac1"))
	top = top.lerp(Color("115eb4"), 0.75)
	var horizon: Color = _profile.get("sky_horizon", Color("b4d6e6"))
	horizon = horizon.lerp(Color("ffe7c0"), 0.48)
	# Separate warm direct light from cool sky fill rather than applying a
	# global colour grade. Cloudy weather retains a softer, more neutral sun.
	var cloud_cover: float = clampf(float(weather.get("cloud_cover", clampf(float(_profile.get("cloud_density",0.5))*0.75+_moisture*0.22,0.15,0.78))),0.0,1.0)
	if not atmosphere_present: cloud_cover = 0.0
	var overcast: float = smoothstep(0.4, 1.0, cloud_cover)
	# "Klares Tageslicht": the same solar altitude, air and weather that
	# drive the sky also modulate the sun, sky fill and depth haze. No extra
	# light or full-screen filter. Dawn, rain, vacuum and night remain intact.
	var clear_day := air * smoothstep(0.10, 0.44, elevation) * (1.0 - smoothstep(0.40, 0.85, cloud_cover))
	clear_day *= 1.0 - smoothstep(0.0, 0.28, precipitation)
	top = top.lerp(Color("1679da"), 0.70 * clear_day)
	horizon = horizon.lerp(Color("c3e3ff"), 0.84 * clear_day)
	sky_material.set_shader_parameter("clear_day", clear_day)
	var warm: Color = _profile.get("sun_color", Color("fff0da"))
	warm = warm.lerp(Color("ffb76d"), sunset * 0.65 * (1.0 - overcast))
	warm = warm.lerp(Color("ffdbab"), 0.36 * daylight * air * (1.0 - overcast))
	warm = warm.lerp(Color("fff3db"), 0.64 * clear_day)
	sky_material.set_shader_parameter("radial_up", up)
	sky_material.set_shader_parameter("zenith_color", top.lerp(Color("050c20"),1.0-air))
	sky_material.set_shader_parameter("horizon_color", horizon.lerp(Color("1c2942"),1.0-air))
	sky_material.set_shader_parameter("sunlight_color", warm)
	sky_material.set_shader_parameter("daylight", daylight)
	sky_material.set_shader_parameter("sunset", sunset)
	sky_material.set_shader_parameter("cloud_cover", cloud_cover*air)
	# Smooth bounded loop; explicit campaign time freezes with pause/loading.
	var phase: float = fposmod(_elapsed, 7200.0) / 7200.0 * TAU
	var seed_phase: float = float(posmod(_seed, 4096)) * 0.013
	sky_material.set_shader_parameter("cloud_offset", Vector3(cos(phase)*1.8+seed_phase, sin(phase)*1.8, seed_phase*0.7))
	sun.light_color = warm
	sun.light_energy = lerpf(0.0, 1.1 if _forward_plus else 0.72, smoothstep(-0.035,0.3,elevation)) * float(_profile.get("sun_energy_scale",1.0))
	sun.light_energy *= lerpf(1.0, 0.6, overcast)
	sun.light_energy *= 1.0 + (0.29 if _forward_plus else 0.12) * clear_day
	var fill := (1.0 - smoothstep(-0.15, 0.11, elevation)) * air * lerpf(1.0, 0.58, overcast)
	night_fill.visible = fill > 0.001
	night_fill.light_energy = fill * (0.057 if _forward_plus else 0.155)
	if night_fill.visible:
		var from_sky := (up * 1.18 - _sun_direction).normalized()
		var reference := Vector3.RIGHT if absf(from_sky.x) < 0.9 else Vector3.FORWARD
		night_fill.basis = Basis.looking_at(-from_sky, reference)
	# Keep the planet's sky pigment, but avoid filling every shaded face with
	# the bright horizon colour. Clear-day relief reads against a cooler fill;
	# under overcast skies that fill broadens as the direct light softens.
	var sky_fill: Color = top.lerp(Color("b1c9ee"), 0.76)
	sky_fill = sky_fill.lerp(Color("bddbff"), clear_day * 0.67)
	environment.ambient_light_color = Color("6582b0").lerp(sky_fill,daylight)
	environment.ambient_light_energy = lerpf(0.12,lerpf(0.36 + 0.035 * clear_day,0.42,overcast),daylight) * float(_profile.get("ambient_scale",1.0))
	var haze_color: Color = horizon.lerp(top.lerp(Color("a7c7ec"),0.78),0.69)
	haze_color = haze_color.lerp(Color("88bfed"), clear_day * 0.72)
	environment.fog_light_color = Color("17253d").lerp(haze_color,daylight)
	environment.fog_light_energy = lerpf(0.4,0.9,daylight)
	# Use the existing depth-fog pass to separate middle/far silhouettes. The
	# foreground stays clear; night density/range and radial altitude falloff
	# retain their previous values. No global-Y fog or extra volume is added.
	environment.fog_depth_curve = lerpf(1.25,0.68,daylight)
	environment.fog_density = lerpf(lerpf(0.14,0.30,_moisture),lerpf(0.42,0.68,_moisture),daylight) * float(_profile.get("fog_density_scale",1.0)) * air
	environment.fog_depth_begin = lerpf(lerpf(220.0,90.0,_moisture),lerpf(56.0,42.0,_moisture),daylight)
	environment.fog_depth_end = lerpf(lerpf(6200.0,3400.0,_moisture),lerpf(395.0,240.0,_moisture),daylight)
	# Hold the contrast on approaching creatures, then soften the ridges.
	environment.fog_depth_begin += 12.0 * clear_day
	environment.fog_depth_end *= 1.0 + 0.23 * clear_day
	environment.fog_density *= 1.0 - 0.24 * clear_day
	environment.fog_depth_curve += 0.13 * clear_day
	if not weather.is_empty():
		environment.fog_depth_end = minf(environment.fog_depth_end, maxf(float(weather.get("visibility_m",18000.0)),500.0))
		environment.fog_depth_end *= lerpf(1.0,0.65,precipitation)
		environment.fog_density *= lerpf(1.0,1.3,precipitation)
	environment.fog_density *= float(graphics_values.haze_strength)
	environment.volumetric_fog_density = lerpf(0.00012,0.0007,_moisture)*air*float(graphics_values.fog_strength)
	environment.volumetric_fog_albedo = horizon

static func day_progress(seconds: float) -> float:
	return fposmod(maxf(seconds, 0.0) / DAY_SECONDS + CLOCK_START, 1.0)

func campaign_sample() -> Dictionary:
	var campaign := get_parent()
	if not is_instance_valid(campaign.player) or campaign.terrain == null: return {}
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null: return {}
	var location: Array = Cube.global_position(camera.global_position, campaign.terrain.origin)
	var up: Vector3 = Cube.vector(Cube.normalized(location))
	var address: Dictionary = Cube.from_cartesian(str(campaign.terrain.surface.body.id),location,campaign.terrain.surface.body.radius)
	var surface_sample: Dictionary = campaign.terrain.surface.sample(address)
	return {"up": up, "height": address.height, "moisture": surface_sample.get("moisture",0.5),
		"weather": _weather.snapshot() if is_instance_valid(_weather) else {},
		"seconds": get_node("/root/GameState").campaign.data.elapsed_seconds}
