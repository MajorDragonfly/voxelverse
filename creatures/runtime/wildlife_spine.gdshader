shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

// The same two transforms are applied to the authored attachment points on
// the CPU. Shared voxel meshes, UV projection and skin colours stay at rest.
uniform mat4 chest;
uniform mat4 neck;
uniform float span = 1.0;
uniform sampler2D coat : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform float tiling = 0.0;
varying vec3 rest_position;
varying vec3 rest_normal;
varying vec3 pigment;

void vertex() {
	rest_position = VERTEX;
	rest_normal = NORMAL;
	pigment = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(pigment / 12.92, pow((pigment + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), pigment));
	}
	float w = smoothstep(0.0, 0.32 * span, -VERTEX.z);
	vec4 rib = chest * vec4(VERTEX, 1.0);
	VERTEX = mix(rib.xyz, (neck * rib).xyz, w);
	// The axial faces of the cubes remain crisp as the neck turns.
	vec3 n = (chest * vec4(NORMAL, 0.0)).xyz;
	NORMAL = normalize(mix(n, (neck * vec4(n, 0.0)).xyz, w));
}

void fragment() {
	ALBEDO = pigment;
	if (tiling > 0.0) {
		vec3 p = rest_position * tiling;
		vec3 axis = abs(rest_normal);
		vec2 uv = axis.x > 0.5 ? p.zy : (axis.y > 0.5 ? p.xz : p.xy);
		ALBEDO *= texture(coat, uv).rgb;
	}
	ROUGHNESS = 1.0;
}
