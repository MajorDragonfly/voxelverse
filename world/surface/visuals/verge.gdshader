shader_type spatial;
render_mode cull_disabled, diffuse_lambert;

#include "res://world/visuals/voxel/pixel_relief.gdshaderinc"
uniform vec3 walker;
uniform vec3 wake;
uniform vec3 home;
uniform float home_clearance = 4.0;
uniform float wind_strength = 0.0;
uniform float wind_speed = 0.0;
uniform float motion_time = 0.0;
uniform vec2 wind_direction = vec2(1.0, 0.0);
uniform float dusk = 0.0;
uniform float flight = 0.0;
uniform bool insects = false;
uniform float growth[64];
varying flat float coverage;
uniform vec4 clearings[8];

varying vec3 blade_position;
varying vec3 pigment;
varying float light;

vec3 palette(vec3 color) {
	if (OUTPUT_IS_SRGB) { return color; }
	return mix(color / 12.92, pow((color + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), color));
}

void vertex() {
	blade_position = VERTEX;
	vec3 root = MODEL_MATRIX[3].xyz;
	float distance_to_view = distance(root, CAMERA_POSITION_WORLD);
	// Full-height silhouettes. Thin the stand one clump at a time
	// across the outer band, instead of scaling blades out of the soil.
	float edge = 44.0 + 16.0 * INSTANCE_CUSTOM.x;
	coverage = (1.0 - smoothstep(edge, edge + 8.0, distance_to_view))
		* growth[clamp(int(INSTANCE_CUSTOM.w * 64.0 + 0.5), 0, 63)];
	// The outer band and unpublished pages already discard every pixel
	// at zero coverage. Collapse the complete clump before wind and motion.
	if (coverage <= 0.0) {
		VERTEX = vec3(0.0);
		pigment = vec3(0.0);
		light = 0.0;
	} else {
		float cover = 1.0;
		float phase = INSTANCE_CUSTOM.x * TAU;
		float mix_color = INSTANCE_CUSTOM.y;
		vec3 tint = COLOR.rgb;
		light = 0.0;
		vec3 delta = root - walker;
		// Keep the low corridor of the existing home meadow open. Close to
		// inhabited bowls the detailed rim owns the silhouette.
		float home_dist = distance(root, home);
		cover *= smoothstep(home_clearance, 15.0, home_dist);
		for (int i = 0; i < 8; i++) {
			if (clearings[i].w <= 0.0) { break; }
			float d = distance(root, clearings[i].xyz);
			cover *= smoothstep(clearings[i].w, clearings[i].w + 0.65, d);
		}
		if (insects) {
			// Shared phase keeps both wing roots locked to the body, even when
			// approaching a flower or taking off in response to a passing player.
			float t = motion_time * (0.78 + INSTANCE_CUSTOM.z * 0.45) + phase;
			float visit = smoothstep(0.04, 0.56, 0.5 + 0.5 * sin(t * 0.86));
			float startle = 1.0 - smoothstep(0.75, 2.85, length(delta));
			float air = max(startle, visit);
			float flutter = 0.48 + sin(34.0 * t) * (0.2 + 0.68 * air);
			if (UV.x > 0.5) {
				VERTEX.y += abs(VERTEX.x) * sin(flutter);
				VERTEX.x *= cos(flutter);
			}
			if (UV.x > 1.5) {
				tint = mix(vec3(1.0,0.55,0.12),vec3(0.30,0.89,1.0),step(0.52,mix_color));
			}
			// A quiet interval separates butterflies and the small glow of
			// evening insects. Bad weather suppresses both.
			float day_size = 1.0 - smoothstep(0.06, 0.45, dusk);
			float night_size = smoothstep(0.58, 0.97, dusk);
			float pulse = pow(0.5 + sin(t * 2.45) * 0.5, 2.0);
			light = night_size * (0.45 + pulse * 1.29);
			if (dusk > 0.50) {
				// Stay legible when edge-on and lift the night flight above
				// the heads of grass. No additional light nodes per insect.
				vec3 side = normalize(INV_VIEW_MATRIX[0].xyz * mat3(MODEL_MATRIX));
				vec3 vertical = normalize(INV_VIEW_MATRIX[1].xyz * mat3(MODEL_MATRIX));
				VERTEX = (side * VERTEX.x - vertical * VERTEX.z) * 0.36;
				air = max(air, 0.74);
				tint = vec3(1.0, 0.93, 0.38);
			}
			float yaw = t * 1.35;
			if (dusk <= 0.50) {
				VERTEX.xz = mat2(vec2(cos(yaw), sin(yaw)), vec2(-sin(yaw), cos(yaw))) * VERTEX.xz;
			}
			VERTEX *= (day_size + night_size * (0.74 + pulse)) * flight * cover;
			VERTEX += vec3(-0.069, 0.565, 0.15) + vec3(sin(yaw) * 0.66,
				0.54 + 0.28 * sin(t * 3.2), cos(yaw) * sin(t) * 0.85) * air;
			VERTEX.y += startle * 0.66;
		} else if (UV.y > 0.5) {
			// Stones and fallen branches stay at rest in wind and underfoot.
			VERTEX *= cover;
			tint *= mix(vec3(0.73, 0.78, 0.84), vec3(1.02, 0.98, 0.89), mix_color);
		} else {
			float stem = smoothstep(0.0, 0.49, VERTEX.y);
			float gust = sin(phase + motion_time * wind_speed * 1.65) + 0.25 * sin(phase * 2.0 + motion_time * wind_speed * 3.2);
			VERTEX.xz += wind_direction * wind_strength * gust * stem;
			vec3 tail = root - wake;
			float push = 1.0 - smoothstep(0.32, 1.07, length(delta));
			float behind = (1.0 - smoothstep(0.20, 1.16, length(tail))) * 0.72;
			vec3 bend = (delta * push + tail * behind) * mat3(MODEL_MATRIX);
			VERTEX.xz += bend.xz * stem * 0.63;
			VERTEX.y *= 1.0 - 0.66 * max(push, behind);
			VERTEX *= cover;
			if (UV.x > 0.9) {
				tint = mix(vec3(0.53,0.43,0.94), vec3(0.99,0.96,0.81), smoothstep(0.28, 0.36, mix_color));
				tint = mix(tint, vec3(1.0,0.39,0.23), smoothstep(0.71,0.82,mix_color));
			} else if (tint.g > tint.r) {
				tint = mix(tint,tint * vec3(1.34,1.03,0.87),INSTANCE_CUSTOM.z);
				tint *= vec3(0.83,0.91,1.08) + vec3(0.20,0.12,-0.09) * mix_color;
			}
			tint *= 0.89 + 0.16 * INSTANCE_CUSTOM.x;
		}
		pigment = palette(tint);
	}
}

void fragment() {
	float relief = insects ? 0.0 : voxel_pixel_relief(blade_position * 64.0);
	if (coverage < 1.0) {
		ivec2 pixel = ivec2(FRAGCOORD.xy) % 4;
		const float bayer[16] = float[16](0.0,8.0,2.0,10.0,12.0,4.0,14.0,6.0,3.0,11.0,1.0,9.0,15.0,7.0,13.0,5.0);
		if (coverage * 16.0 <= bayer[pixel.y * 4 + pixel.x] + 0.5) { discard; }
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Attach to the unbent blade. Suppress subpixel detail before discard.
	ALBEDO = pigment * (1.0 + relief * (OUTPUT_IS_SRGB ? 0.055 : 0.11));
	EMISSION = pigment * light;
	ROUGHNESS = 0.94;
	SPECULAR = 0.08;
}
