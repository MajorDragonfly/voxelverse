#include "res://world/visuals/voxel/pixel_relief.gdshaderinc"
// Shared by the near asset and the distant scenery handoff. The atlas keeps
// the authored hue; only the darkest painted faces are brought closer to the
// base tone so a face is not darkened twice by paint and real lighting.
uniform sampler2D planet_palette : source_color, filter_nearest, repeat_disable;
uniform float foliage_pigment_strength : hint_range(0.0, 1.0) = 1.0;

vec3 planet_slot(float index, float row) {
	return texture(planet_palette, vec2((index + 0.5) / 32.0, row)).rgb;
}

float planet_detail_weight(float phase) {
	// Filter the actual sinusoidal phase, including its orientation/scale.
	// A world-unit cutoff alone allowed the highest frequency to alias.
	float footprint = max(abs(dFdx(phase)), abs(dFdy(phase)));
	return 1.0 - smoothstep(0.65, 2.0, footprint);
}

float planet_cell_hash(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float planet_cell_grain(vec3 position, vec3 scale) {
	vec3 p = position * scale;
	vec3 footprint = max(abs(dFdx(p)), abs(dFdy(p)));
	float width = max(footprint.x, max(footprint.y, footprint.z));
	// Filter each material's actual frequency. A narrow, smooth transition
	// between authored cells retains a voxel mosaic without hard crawling edges.
	vec3 cell = floor(p);
	vec3 blend = smoothstep(vec3(0.20), vec3(0.80), fract(p));
	float lower = mix(mix(planet_cell_hash(cell), planet_cell_hash(cell + vec3(1, 0, 0)), blend.x),
		mix(planet_cell_hash(cell + vec3(0, 1, 0)), planet_cell_hash(cell + vec3(1, 1, 0)), blend.x), blend.y);
	float upper = mix(mix(planet_cell_hash(cell + vec3(0, 0, 1)), planet_cell_hash(cell + vec3(1, 0, 1)), blend.x),
		mix(planet_cell_hash(cell + vec3(0, 1, 1)), planet_cell_hash(cell + vec3(1, 1, 1)), blend.x), blend.y);
	return (mix(lower, upper, blend.z) - 0.5) * 2.0 * (1.0 - smoothstep(0.45, 1.0, width));
}

// Shared palette response for instanced assets and merged far clusters. The
// latter retain slots/species rows but have no authored-space grain coordinates.
vec3 planet_palette_color(vec2 atlas_uv) {
	float slot = floor(atlas_uv.x * 32.0);
	vec3 color = texture(planet_palette, atlas_uv).rgb;
	if (slot == 0.0) {
		color = mix(color, planet_slot(1.0, atlas_uv.y), 0.20);
	} else if (slot == 21.0) {
		color = mix(color, planet_slot(20.0, atlas_uv.y), 0.15);
	} else if (slot == 2.0 || slot == 3.0) {
		color = mix(color, planet_slot(1.0, atlas_uv.y), slot == 3.0 ? 0.40 : 0.28);
	} else if (slot == 6.0) {
		color = mix(color, planet_slot(5.0, atlas_uv.y), 0.28);
	} else if (slot == 14.0) {
		color = mix(color, planet_slot(13.0, atlas_uv.y), 0.25);
	} else if (slot == 22.0) {
		color = mix(color, planet_slot(20.0, atlas_uv.y), 0.22);
	}
	if ((slot >= 0.0 && slot <= 3.0) || (slot >= 20.0 && slot <= 22.0)) {
		// Keep each planet's hue and painted face variation while tempering
		// the bright atlas preview into a quieter, denser crown pigment.
		float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
		vec3 pigment = mix(vec3(luminance), color, 0.94) * 0.73;
		// Deeper evergreen shadows even on sun-facing voxel tops. Keep this
		// tint in the shared palette so the merged horizon agrees with it.
		float leaf = smoothstep(0.008, 0.085, pigment.g - max(pigment.r, pigment.b));
		pigment *= mix(vec3(1.0), vec3(0.73, 0.81, 0.95), leaf);
		color = mix(color, pigment, foliage_pigment_strength);
	}
	return color;
}

// Keep the warm hue of sun-facing tips even after individual leaves
// merge into a single far mesh. Only the local grain needs coordinates.
vec3 planet_leaf_tint(vec3 color, float slot, float spray, float fleck) {
	float tip = (slot == 0.0 || slot == 21.0) ? 0.87 : (slot == 1.0 || slot == 20.0) ? 0.48 : 0.12;
	float green = smoothstep(0.008, 0.085, color.g - max(color.r, color.b));
	float warmth = clamp(tip + spray * 0.42 + fleck * 0.16, 0.0, 1.0) * green * foliage_pigment_strength;
	color += vec3(color.g * 0.17, color.g * 0.04, -color.b * 0.29) * warmth;
	return color;
}

vec3 planet_surface_color(vec2 atlas_uv, vec3 surface_position) {
	float slot = floor(atlas_uv.x * 32.0);
	vec3 color = planet_palette_color(atlas_uv);
	// Asset-space grain crosses adjacent voxel faces without swimming during
	// origin shifts. Each frequency fades before it becomes subpixel detail.
	float grain = 0.0;
	if (slot >= 4.0 && slot <= 6.0) {
		// Longitudinal bark instead of horizontal zebra rings. All sampling is
		// in authored space, shared by settled flora and the scenery handoff.
		grain = planet_cell_grain(surface_position, vec3(8.0, 1.6, 8.0)) * 0.24;
		grain += planet_cell_grain(surface_position, vec3(19.0, 4.0, 19.0)) * 0.105;
	} else if ((slot >= 0.0 && slot <= 3.0) || (slot >= 20.0 && slot <= 22.0)) {
		// Treat neighbouring leaf voxels as a spray. Warmer tips break up
		// the outline, while inner leaves keep their deep species colour.
		// Both LOD shaders use the same local coordinates before bending.
		float spray = planet_cell_grain(surface_position, vec3(1.8, 2.4, 1.8));
		float fleck = planet_cell_grain(surface_position, vec3(8.0));
		color = planet_leaf_tint(color, slot, spray, fleck);
		grain = (spray * 0.29 + fleck * 0.16) * foliage_pigment_strength;
	} else if (slot >= 12.0 && slot <= 14.0) {
		// Strata follow the stone through its ledges. Break the seam into
		// short runs and fade its frequency before it reaches the horizon.
		float seam = planet_cell_grain(surface_position, vec3(2.1, 4.0, 2.1));
		float chip = planet_cell_grain(surface_position, vec3(13.0));
		float phase = dot(surface_position, vec3(2.6, 21.0, -0.75)) + seam * 1.4;
		float layer = smoothstep(0.42, 0.99, sin(phase)) * planet_detail_weight(phase);
		grain = seam * 0.21 + chip * 0.13 - layer * (0.13 + seam * 0.09);
		float moss = (1.0 - smoothstep(0.01, 0.52, surface_position.y + seam * 0.39))
			* smoothstep(-0.3, 0.55, chip - seam);
		color = mix(color, planet_slot(2.0, atlas_uv.y), moss * 0.44 * foliage_pigment_strength);
	}
	// Shared by moving foliage and the complementary scenery handoff.
	// Keep the coarse species grain. The finer cells only read up close.
	bool bark = slot >= 4.0 && slot <= 6.0;
	bool stone = slot >= 12.0 && slot <= 14.0;
	float contrast = bark ? 0.19 : (stone ? 0.22 : 0.145 * foliage_pigment_strength);
	vec3 pitch = bark ? vec3(32.0, 16.0, 32.0) : vec3(32.0);
	grain += voxel_pixel_relief(surface_position * pitch) * contrast * (OUTPUT_IS_SRGB ? 0.5 : 1.0);
	return color * (1.0 + grain);
}
