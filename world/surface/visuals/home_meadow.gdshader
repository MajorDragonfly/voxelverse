shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

uniform float wind_strength = 0.0;
uniform float wind_speed = 0.0;
uniform float motion_time = 0.0;
uniform vec2 wind_direction = vec2(1.0, 0.0);

varying vec3 pigment;
void vertex() {
	// Authored roots stay fixed. All petals on one stalk use the same bend.
	float phase = INSTANCE_CUSTOM.g * 6.2831853;
	float wave = sin(phase + motion_time * wind_speed * 1.65);
	float sway = wave + 0.25 * sin(phase * 2.0 + motion_time * wind_speed * 3.2);
	VERTEX.xz += wind_direction * wind_strength * sway * clamp(VERTEX.y * 3.8, 0.0, 1.0);
	pigment = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
	}
}

void fragment() {
	// The two faces of a blade share one upward-facing canopy normal.
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = pigment;
	ROUGHNESS = 0.94;
	SPECULAR = 0.08;
}
