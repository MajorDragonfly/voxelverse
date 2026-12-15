shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, diffuse_lambert;
#include "res://world/surface/visuals/surface_detail.gdshaderinc"
uniform vec3 deep_color : source_color = vec3(0.035, 0.22, 0.31);
uniform vec3 shallow_color : source_color = vec3(0.16, 0.52, 0.53);
uniform vec3 foam_color : source_color = vec3(0.72, 0.84, 0.80);
uniform float current_strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	if (!covered(FRAGCOORD.xy)) { discard; }
	vec3 up = normalize(surface_up);
	// The surface owns depth, so underwater geometry and its screen-space
	// shadows cannot be composited over it. Terrain still occludes dry banks.
	// Signed procedural depth rejects dry/coincident water on both sides.
	if (UV.x < 0.025) { discard; }
	float detail = 1.0 - smoothstep(60.0, 160.0, camera_distance);
	// Depth comes from the same terrain samples as the mesh, not screen depth.
	// It remains valid below water, across a cube edge and in Compatibility.
	float depth = max(UV.x, 0.0);
	float deep = 1.0 - exp(-depth / 3.8);
	// Thin water picks up the lit river bed. Let the planet palette
	// dominate outside the shallow shelf, including alien oceans.
	float shelf = 1.0 - smoothstep(0.35, 3.6, depth);
	float blue = smoothstep(0.0, 0.065, shallow_color.b - shallow_color.r);
	vec3 shoal = shallow_color * mix(vec3(1.0), vec3(0.55, 1.04, 0.81), blue);
	vec3 pigment = mix(mix(shallow_color, shoal, shelf), deep_color * 0.79, deep);
	// On the last few handspans of water, colour comes through from the
	// gravel shelf. In a sheltered basin the shallows are cooler and quieter.
	float lake = clamp(UV.y, 0.0, 1.0);
	float thin = 1.0 - smoothstep(0.04, 1.08, depth);
	vec3 gravel = mix(shallow_color, foam_color * vec3(0.75,0.72,0.55), 0.68);
	pigment = mix(pigment, gravel, thin * detail * 0.82);
	pigment *= mix(vec3(1.0), vec3(0.79,0.83,0.80), lake * blue);
	vec3 phase = surface_position * (6.28318530718 / 8.0);
	vec3 ripple = vec3(cos(phase.y + phase.z + surface_time * 0.62),
		sin(phase.z - phase.x + surface_time * 0.47), cos(phase.x + phase.y - surface_time * 0.53));
	vec3 tangent = ripple - up * dot(ripple, up);
	vec3 water_normal = normalize(up + tangent * 0.025 * detail);
	float footprint = max(length(dFdx(surface_position)), length(dFdy(surface_position)));
	float resolved = detail * (1.0 - smoothstep(0.045, 0.15, footprint));
	float cell = voxel_hash(surface_position + vec3(0.0001), 2.0);
	float bed = voxel_hash(surface_position + vec3(0.0001), 8.0) - 0.5;
	float patch = (cell - 0.5) * (0.055 + shelf * 0.10) * detail;
	patch += (bed * (0.12 + thin * 0.29) + smoothstep(0.24, 0.49, bed) * 0.06) * resolved * shelf;
	float surge = sin(surface_time * 0.8 + dot(phase, vec3(1.0, 1.0, 1.0))) * 0.12;
	float edge = abs(depth - 0.18 - surge * 0.55 - (cell - 0.5) * 0.18);
	float wash = 1.0 - smoothstep(0.035, 0.145, edge);
	float foam = wash * smoothstep(0.10, 0.59, cell + bed * 0.28) * resolved * (1.0 - 0.85 * lake);
	// Eight- and sixteen-metre periods remain identical when origin_phase
	// wraps at 128 m. The moving highlights suggest flow without moving the
	// water mesh or changing the physical lake/sea level.
	float cross_phase = dot(surface_position, vec3(0.0, 1.0, -1.0)) * (6.28318530718 / 16.0);
	float flow_phase = dot(surface_position, vec3(1.0, 0.0, -1.0)) * (6.28318530718 / 8.0)
		- surface_time * 0.85 + sin(cross_phase) * 0.32;
	float streak = smoothstep(0.48, 0.94, sin(flow_phase));
	// Broken glints on the ridges use the campaign clock and stop on pause.
	patch += smoothstep(0.25, 0.47, bed) * smoothstep(0.76, 0.99, sin(phase.x + phase.y + phase.z + cell * 1.4 + surface_time * 0.6)) * (0.34 - lake * 0.13) * resolved;
	float sea_current = (1.0 - lake) * current_strength * detail;
	float current_glint = streak * sea_current * smoothstep(0.12, 1.2, depth)
		* (1.0 - smoothstep(3.0, 7.0, depth));
	foam += streak * sea_current * (1.0 - smoothstep(0.12, 0.8, depth)) * 0.23;
	float facing = abs(dot(normalize(VIEW), normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz)));
	pigment = mix(pigment * (1.0 + patch), shallow_color, pow(1.0 - facing, 4.0) * 0.18);
	if (!FRONT_FACING) {
		water_normal = -water_normal;
		foam = 0.0;
		current_glint = 0.0;
		pigment = mix(deep_color, shallow_color, 0.3);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(water_normal, 0.0)).xyz);
	ALBEDO = mix(pigment + shallow_color * current_glint * 0.13, foam_color, min(foam, 1.0) * 0.74);
	ROUGHNESS = 0.72;
	SPECULAR = FRONT_FACING ? 0.12 : 0.0;
}
