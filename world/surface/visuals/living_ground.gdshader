shader_type spatial;
render_mode cull_back, diffuse_lambert;
#include "res://world/surface/visuals/surface_detail.gdshaderinc"
#include "res://world/visuals/voxel/pixel_relief.gdshaderinc"
uniform vec3 soil_color : source_color = vec3(0.35, 0.27, 0.17);
uniform vec3 rock_color : source_color = vec3(0.39, 0.42, 0.41);
uniform vec3 grass_color : source_color = vec3(0.31, 0.45, 0.28);
uniform vec3 dry_color : source_color = vec3(0.55, 0.43, 0.27);
uniform vec3 coast_color : source_color = vec3(0.73, 0.64, 0.44);
uniform vec3 snow_color : source_color = vec3(0.83, 0.88, 0.86);

// The mesh already blends the planet's biome palette into vertex pigment.
// Recover soft material weights from those same colours, without another
// biome query, UV atlas or geometry pass. Squared distance avoids five roots.
float material_score(vec3 pigment, vec3 reference) {
	vec3 delta = pigment - reference;
	float score = 1.0 / (0.012 + dot(delta, delta));
	return score * score;
}

// Integral of the existing 35%-wide, half-metre rock stripe. Averaging over
// the fragment's altitude footprint preserves its width/mean, including the
// wrap at integer phases; distance fading alone cannot filter a hard edge.
float strata_integral(float phase) {
	return floor(phase) * 0.35 + max(fract(phase) - 0.65, 0.0);
}

float filtered_strata(float phase) {
	float width = max(fwidth(phase), 0.0001);
	float half_width = width * 0.5;
	// Keep the integration near zero to avoid cancellation at high altitude.
	float center = fract(phase);
	return clamp((strata_integral(center + half_width)
		- strata_integral(center - half_width)) / width, 0.0, 1.0);
}

// Four-corner tetrahedral value noise. Smooth coordinates give broad organic
// pigment islands using half the hashes of trilinear noise. The shared hash
// wraps every corner at 128 m, including the final cell before an origin shift.
float ground_patch(vec3 position) {
	vec3 p = mod(position, vec3(128.0)) * 0.125;
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec3 first;
	vec3 last;
	// Ties must choose one axis, not an entire face/edge.
	if (f.x >= f.y) {
		if (f.y >= f.z) { first = vec3(1,0,0); last = vec3(1,1,0); }
		else if (f.x >= f.z) { first = vec3(1,0,0); last = vec3(1,0,1); }
		else { first = vec3(0,0,1); last = vec3(1,0,1); }
	} else {
		if (f.x >= f.z) { first = vec3(0,1,0); last = vec3(1,1,0); }
		else if (f.y >= f.z) { first = vec3(0,1,0); last = vec3(0,1,1); }
		else { first = vec3(0,0,1); last = vec3(0,1,1); }
	}
	float high = max(f.x, max(f.y, f.z));
	float low = min(f.x, min(f.y, f.z));
	float middle = f.x + f.y + f.z - high - low;
	return voxel_hash(cell * 8.0, 0.125) * (1.0 - high)
		+ voxel_hash((cell + first) * 8.0, 0.125) * (high - middle)
		+ voxel_hash((cell + last) * 8.0, 0.125) * (middle - low)
		+ voxel_hash((cell + vec3(1.0)) * 8.0, 0.125) * low;
}

void fragment() {
	if (!covered(FRAGCOORD.xy)) { discard; }
	float top = smoothstep(0.35, 0.82, dot(normalize(surface_normal), normalize(surface_up)));
	float near_detail = 1.0 - smoothstep(20.0, 52.0, camera_distance);
	float mid_detail = 1.0 - smoothstep(45.0, 110.0, camera_distance);
	float macro_detail = 1.0 - smoothstep(80.0, 145.0, camera_distance);
	// Body-fixed cells preserve the same pattern across chunks and origin shifts.
	// Screen derivatives remove each frequency before it becomes subpixel noise.
	float footprint = max(length(dFdx(surface_position)), length(dFdy(surface_position)));
	near_detail *= 1.0 - smoothstep(0.05, 0.14, footprint);
	mid_detail *= 1.0 - smoothstep(0.20, 0.48, footprint);
	macro_detail *= 1.0 - smoothstep(0.65, 1.3, footprint);
	vec3 base = vertex_pigment(COLOR.rgb);
	float grass = material_score(base, grass_color);
	float dry = material_score(base, dry_color);
	float sand = material_score(base, coast_color);
	float rock = material_score(base, rock_color);
	float snow = material_score(base, snow_color);
	float total = grass + dry + sand + rock + snow;
	grass /= total;
	dry /= total;
	sand /= total;
	rock /= total;
	snow /= total;
	// Exposed risers use soil at low altitude and stratified rock up high.
	float side_rock = smoothstep(38.0, 95.0, surface_altitude);
	grass *= top;
	dry = dry * top + (1.0 - top) * (1.0 - side_rock);
	sand *= top;
	rock = rock * top + (1.0 - top) * side_rock;
	snow *= top;
	// Interpolation can round an exactly grid-aligned terrain face onto either
	// neighbouring hash cell after a rebase. A sub-millimetre bias keeps those
	// faces inside the same cell without changing the 128 m period.
	vec3 grain_position = surface_position + vec3(0.0001);
	float fine = (voxel_hash(grain_position, 8.0) - 0.5) * 2.0 * near_detail;
	float mid = (voxel_hash(grain_position, 2.0) - 0.5) * 2.0 * mid_detail;
	float islands = ground_patch(surface_position);
	float patch = (islands - 0.5) * 2.0 * macro_detail;
	// Grove shadows and sunlit meadow edges read at walking and planning
	// heights. Work in pigment space in both renderers, leaving dry, snowy
	// and rocky palettes and all vertical risers independent.
	float leafy = smoothstep(0.0, 0.13, COLOR.g - COLOR.r);
	float meadow = top * max(leafy, grass * 0.82) * (1.0 - snow);
	// Small, broken edges on the broad pools of colour. Restrict the
	// warm moss palette to green worlds, preserving violet, gold etc.
	float green = smoothstep(0.0, 0.085, COLOR.g - max(COLOR.r, COLOR.b));
	vec3 cool = COLOR.rgb * vec3(0.48, 0.72, 0.63) + vec3(0.0, 0.01, 0.015);
	vec3 light = COLOR.rgb * vec3(0.81, 0.89, 0.48) + vec3(0.021, 0.02, 0.0);
	float tint = smoothstep(0.16, 0.88, 0.50 + patch * 0.55 + mid * 0.10 + fine * 0.055);
	base = mix(base, vertex_pigment(mix(cool, light, tint)), max(meadow, green * top * (1.0 - snow)) * green);
	float grain = fine * (grass * 0.04 + dry * 0.055 + sand * 0.045 + rock * 0.07 + snow * 0.025);
	grain += mid * (grass * 0.035 + dry * 0.05 + sand * 0.035 + rock * 0.05 + snow * 0.025);
	grain += patch * (grass * 0.115 + dry * 0.09 + sand * 0.085 + rock * 0.085 + snow * 0.035);
	// Flecks of short grass between the raised tufts. The same 12.5 cm
	// cells pick out chips and recessed seams on the exposed banks.
	float fleck = smoothstep(0.44, 0.91, abs(fine)) * sign(fine);
	grain += (fleck * 0.105 + mid * 0.035) * meadow;
	grain += (fleck * 0.095 + mid * 0.07) * (1.0 - top);
	// Wind-shaped ripples on sand and pale drifts in snow. Integer wave
	// counts make all phases periodic at the same 128 m as the origin.
	// Use a low-frequency crosswind to bend the crests. The derivative
	// fades out each ridge before the projected width falls below a pixel.
	vec3 phase128 = surface_position * (TAU / 128.0);
	float crosswind = sin(dot(phase128, vec3(9.0, -13.0, 7.0)));
	float crest = dot(phase128, vec3(93.0, 32.0, -69.0)) + 1.7 * crosswind + islands * 7.0;
	float resolved = mid_detail * (1.0 - smoothstep(0.75, 2.4, fwidth(crest)));
	float sandbed = top * clamp(sand + 0.65 * dry, 0.0, 1.0);
	float ridge = sin(crest);
	float ripple = (ridge * (0.8 + 0.4 * ridge) - 0.2) * resolved;
	grain += ripple * (0.17 * sandbed + 0.07 * snow);
	// The same islands tint broad sun-baked flats, slate outcrops and
	// cool blue snow hollows even when the small ripples have faded.
	float basin = smoothstep(0.20, 0.74, 1.0 - islands) * macro_detail;
	base *= mix(vec3(1.0), vec3(1.09,0.93,0.77), sandbed * (0.32 * macro_detail + 0.68 * basin));
	base *= mix(vec3(1.0), vec3(0.79,0.89,1.015), snow * basin);
	base *= mix(vec3(1.0), vec3(0.81,0.94,1.08), rock * basin);
	vec3 side = mix(soil_color, rock_color, side_rock);
	float strata = (filtered_strata(surface_altitude * 2.0) - 0.3) * 0.09 * mid_detail * rock;
	// A ragged turf lip on the upper part of half-metre lowland risers.
	// Use a filtered periodic band so distant terraces don't sparkle.
	float wall = (1.0 - top) * (1.0 - side_rock);
	float turf = wall * leafy * smoothstep(0.7, 2.2, surface_altitude);
	float phase = surface_altitude * 2.0;
	float band = 0.28 + 0.10 * mid + 0.11 * fine;
	float width = max(0.0001, fwidth(phase));
	float half_width = 0.5 * width;
	float low = fract(phase) - half_width;
	float high = fract(phase) + half_width;
	float lip = ((floor(high) - floor(low)) * band +
		max(fract(high) - (1.0 - band), 0.0) - max(fract(low) - (1.0 - band), 0.0)) / width;
	lip = clamp(lip, 0.0, 1.0);
	vec3 rim = mix(base, grass_color, 0.52) * vec3(0.82, 0.94, 0.68);
	base = mix(mix(base, side, 0.68) * (1.0 + strata), base, top);
	base = mix(base, rim, turf * lip);
	// A bed crosses multiple half-metre risers and their flat shelves.
	// Use a low-frequency fold already fixed to the body, with angular
	// breaks in the same stone as the ledges. Fade joints before aliasing.
	float cliff = side_rock * (1.0 - snow) * macro_detail;
	float bedding = surface_altitude * 0.32 + islands * 1.27 + crosswind * 0.23;
	float joint = filtered_strata(bedding);
	float block = voxel_hash(grain_position, 0.5);
	float seam = smoothstep(0.65, 0.96, abs(mid)) * mid_detail;
	vec3 slate = mix(vec3(0.68,0.83,0.93), vec3(1.31,1.14,0.94), islands);
	slate *= 0.87 + block * 0.33 + joint * 0.21 - seam * 0.10;
	base = mix(base, mix(base, rock_color, 0.44) * slate, cliff);
	// A broken bank of light shingle above a dark, saturated waterline.
	// Fresh water can be many metres above sea level. The opaque land
	// colour carries its own local edge from the same wet grid as the lake.
	float fresh = 1.0 - smoothstep(0.14, 0.99, COLOR.a);
	float coast = 1.0 - smoothstep(0.6, 3.8, surface_altitude);
	float shingle = smoothstep(0.13, 0.76, islands + mid * 0.28 + fine * 0.17);
	float near_water = max(fresh, coast) * macro_detail;
	float stones = smoothstep(0.35, 0.72, abs(fine) + mid * 0.18);
	vec3 bank = mix(soil_color, rock_color, 0.34 + stones * 0.51);
	bank = mix(bank, coast_color, shingle * (1.0 - fresh * 0.62) * 0.55);
	base = mix(base, bank, near_water * (0.86 - shingle * 0.40));
	// Keep the shadowed soil readable while retaining a distinct step.
	vec3 up_view = mat3(VIEW_MATRIX) * normalize(surface_up);
	NORMAL = normalize(mix(NORMAL, up_view, wall * (0.25 + 0.21 * turf * lip)));
	float wet_line = surface_altitude + 0.34 * patch + 0.16 * mid + 0.12 * fine;
	float damp = max(fresh, 1.0 - smoothstep(0.0, 1.1, wet_line)) * (1.0 - smoothstep(500.0, 1200.0, camera_distance));
	base *= mix(vec3(1.0), vec3(0.55,0.66,0.70), damp);
	// Finer than the 12.5 cm pigment cells. Wrap the projected coordinate
	// before hashing, but after derivatives, to survive origin shifts.
	float relief = voxel_pixel_relief(surface_position * 16.0);
	grain += relief * (0.13 + rock * 0.08 - snow * 0.07) * (OUTPUT_IS_SRGB ? 0.5 : 1.0);
	ALBEDO = clamp(base * (1.0 + grain), vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(0.97 - rock * 0.04 - snow * 0.07 - damp * 0.14, 0.78, 0.98);
	SPECULAR = 0.06;
}
