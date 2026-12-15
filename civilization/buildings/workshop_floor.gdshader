shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 horizon : source_color = vec4(0.07843, 0.18431, 0.25098, 1.0);
varying vec2 tile;

void vertex() {
	tile = VERTEX.xz;
}

float line_at(vec2 p) {
	vec2 pixels = max(fwidth(p), vec2(0.0001));
	vec2 edge = abs(fract(p - 0.5) - 0.5) / pixels;
	return (1.0 - smoothstep(0.3, 1.15, min(edge.x, edge.y))) *
		(1.0 - smoothstep(0.1, 0.45, max(pixels.x, pixels.y)));
}

void fragment() {
	float radius = length(tile);
	float fade = 1.0 - smoothstep(4.0, 15.0, radius);
	float fine = line_at(tile * 4.0);
	float major = line_at(tile);
	vec3 slate = mix(vec3(0.095, 0.145, 0.174), vec3(0.16, 0.245, 0.257), fade);
	slate += vec3(0.04, 0.068, 0.077) * fade * (0.25 * fine + major);
	float axis = min(abs(tile.x), abs(tile.y));
	float half_width = max(fwidth(axis), 0.001);
	slate += vec3(0.13, 0.09, 0.047) * fade * (1.0 - smoothstep(0.0, half_width * 1.18, axis));
	float fog = smoothstep(5.5, 23.0, radius);
	ALBEDO = slate * (1.0 - fog);
	EMISSION = horizon.rgb * fog;
	ROUGHNESS = 1.0;
}
