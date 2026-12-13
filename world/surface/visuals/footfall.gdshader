shader_type spatial;
render_mode cull_disabled, unshaded, blend_mix, depth_draw_never;

varying vec4 stamp;

void vertex() {
	stamp = INSTANCE_CUSTOM;
	bool water = stamp.g > 0.82;
	if (UV.x < 1.5) {
		VERTEX.xz *= water ? mix(0.3,1.66,stamp.r) : 0.31;
	} else {
		float t = stamp.b;
		float angle = UV.x * 2.4 + stamp.a * TAU;
		float size = 1.0 - smoothstep(0.58,1.0,t);
		VERTEX *= size;
		VERTEX.xz += vec2(sin(angle),cos(angle)) * (0.06 + t * 0.21);
		VERTEX.z += t * (water ? 0.0 : 0.17);
		VERTEX.y += t * (1.0 - t) * (water ? 0.81 : 0.46);
	}
}

float pad(vec2 p, vec2 center, vec2 size) {
	float d = length((p - center) / size);
	return 1.0 - smoothstep(0.72, 1.11, d);
}

void fragment() {
	vec3 color = vec3(0.13,0.22,0.11);
	if (stamp.g > 0.15) { color = vec3(0.43,0.27,0.14); }
	if (stamp.g > 0.51) { color = vec3(0.41,0.57,0.68); }
	bool water = stamp.g > 0.82;
	float opacity = 0.0;
	if (UV.x > 1.5) {
		color = water ? vec3(0.78,0.96,1.0) : mix(color,vec3(0.91,0.87,0.54),0.57);
		opacity = 0.9 * (1.0 - smoothstep(0.4,1.0,stamp.b));
	} else if (water) {
		color = vec3(0.76,0.94,0.96);
		float r = length(UV - 0.5);
		float rim = abs(r - 0.435);
		float wake = abs(r - 0.312);
		opacity = (0.64 * (1.0 - smoothstep(0.012,0.04,rim)) + 0.33 * (1.0 - smoothstep(0.012,0.033,wake))) * (1.0 - stamp.r);
	} else {
		vec2 p = UV - 0.5;
		float print_shape = pad(p,vec2(0.0,0.111),vec2(0.27,0.20));
		print_shape += pad(p,vec2(0.0,-0.233),vec2(0.084,0.122));
		print_shape += pad(abs(p),vec2(0.217,0.153),vec2(0.084,0.10)) * step(p.y,0.0);
		opacity = min(1.0,print_shape) * (0.49 - 0.11 * stamp.g) * (1.0 - smoothstep(0.19,1.0,stamp.r));
	}
	if (!OUTPUT_IS_SRGB) { color = pow(color,vec3(2.2)); }
	ALBEDO = color;
	ALPHA = opacity;
}
