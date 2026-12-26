// A few raised flecks per voxel. One cell contains a light lip paired
// with its own darker pixel. Project onto the flat face, never the screen.
// p is the rest position in pixels. All terrain scales divide the 128 m
// origin period. Derivatives are taken before quantization and wrapping.
float voxel_pixel_relief(vec3 p) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	float width = max(dot(dx, dx), dot(dy, dy));
	if (width >= 0.64) { return 0.0; }
	vec3 axis = abs(cross(dx, dy));
	// 2048 pixels repeat exactly every 128 m at 16 pixels per metre.
	vec3 block = p * 0.5 + vec3(0.001);
	vec3 cell = mod(floor(block), vec3(1024.0));
	vec3 h = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yxz + 33.33);
	float seed = fract((h.x + h.y) * h.z);
	// Leave most of the broad pigment untouched. Flip the relief on some
	// cells to suggest a chip rather than a repeating raised dot.
	vec3 inset = floor(fract(block) * 2.0);
	vec2 face = axis.y >= max(axis.x, axis.z) ? inset.xz : (axis.x > axis.z ? inset.zy : inset.xy);
	float edge = (face.y * 2.0 - 1.0) * (seed < 0.22 ? -1.0 : 1.0);
	float mark = seed < 0.48 && face.x == step(0.5, fract(seed * 11.0)) ? edge : 0.0;
	return mark * (1.0 - smoothstep(0.04, 0.64, width));
}
