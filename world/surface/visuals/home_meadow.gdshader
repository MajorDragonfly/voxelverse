shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

#include "res://world/visuals/voxel/pixel_relief.gdshaderinc"
uniform vec3 walker = vec3(0.0, -10000.0, 0.0);
uniform float wind_strength = 0.0;
uniform float wind_speed = 0.0;
uniform float motion_time = 0.0;
uniform vec2 wind_direction = vec2(1.0, 0.0);

varying vec3 blade_position;
varying vec3 pigment;
void vertex() {
	blade_position = VERTEX;
	// Authored roots stay fixed. All petals on one stalk use the same bend.
	float phase = INSTANCE_CUSTOM.g * 6.2831853;
	float wave = sin(phase + motion_time * wind_speed * 1.65);
	float sway = wave + 0.25 * sin(phase * 2.0 + motion_time * wind_speed * 3.2);
	VERTEX.xz += wind_direction * wind_strength * sway * clamp(VERTEX.y * 3.8, 0.0, 1.0);
	vec3 delta = MODEL_MATRIX[3].xyz - walker;
	float push = 1.0 - smoothstep(0.32, 1.07, length(delta));
	vec3 bend = delta * mat3(MODEL_MATRIX);
	VERTEX.xz += bend.xz * smoothstep(0.0, 0.39, VERTEX.y) * push * 0.63;
	VERTEX.y *= 1.0 - 0.66 * push;
	pigment = COLOR.rgb;
	if (pigment.g > max(pigment.r, pigment.b)) {
		pigment *= mix(vec3(0.83,0.87,1.08), vec3(1.0,0.98,0.95), INSTANCE_CUSTOM.g);
	}
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(pigment / 12.92, pow((pigment + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), pigment));
	}
}

void fragment() {
	float relief = voxel_pixel_relief(blade_position * 64.0);
	// The two faces of a blade share one upward-facing canopy normal.
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Attach to the unbent blade. Suppress subpixel detail before discard.
	ALBEDO = pigment * (1.0 + relief * (OUTPUT_IS_SRGB ? 0.055 : 0.11));
	ROUGHNESS = 0.94;
	SPECULAR = 0.08;
}
