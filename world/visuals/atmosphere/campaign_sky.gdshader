shader_type sky;
render_mode disable_fog;

// Body-fixed 3D cloud field: no world-Y horizon, cube seams or rebase jumps.
// The radiance pass deliberately excludes the expensive cloud field and sun disc.
uniform vec3 radial_up = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_direction = vec3(0.0, 0.6, 0.8);
uniform vec3 zenith_color : source_color = vec3(0.18, 0.42, 0.68);
uniform vec3 horizon_color : source_color = vec3(0.69, 0.81, 0.87);
uniform vec3 sunlight_color : source_color = vec3(1.0, 0.84, 0.64);
uniform vec3 night_horizon_color : source_color;
uniform vec3 night_zenith_color : source_color;
uniform vec3 night_cloud_color : source_color;
uniform float daylight = 1.0;
uniform float clear_day = 0.0;
uniform float sunset = 0.0;
uniform float cloud_cover = 0.5;
uniform vec3 cloud_offset = vec3(0.0);
uniform bool clouds_enabled = true;
uniform bool atmosphere_present = true;
uniform int cloud_octaves = 4;
uniform float star_seed = 0.0;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i), hash31(i + vec3(1,0,0)), f.x),
		mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x),
		mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float clouds(vec3 p) {
	float result = 0.0;
	float amplitude = 0.55;
	float total = 0.0;
	for (int i = 0; i < 5; i++) {
		if (i >= cloud_octaves) { break; }
		result += amplitude * noise3(p);
		total += amplitude;
		p = p * 2.07 + vec3(17.1, 9.2, 13.7);
		amplitude *= 0.48;
	}
	return result / total;
}
void sky() {
	vec3 ray = normalize(EYEDIR);
	float elevation = dot(ray, radial_up);
	float sun_dot = clamp(dot(ray, sun_direction), 0.0, 1.0);
	vec3 night = mix(night_horizon_color, night_zenith_color, max(elevation,0.0));
	// Keep a narrow, pale horizon with blue sky in the gameplay camera's
	// low field of view. Leave the existing sunset and storm gradient alone.
	float rise = smoothstep(0.0, mix(0.58, 0.40, clear_day), max(elevation, 0.0));
	vec3 day = mix(horizon_color, zenith_color, pow(rise, mix(0.34, 0.29, clear_day)));
	vec3 color = atmosphere_present ? mix(night, day, daylight) : vec3(0.0);
	float horizon_band = exp(-abs(elevation) * 5.5);
	// A warmer lower sky opposite the sunset as well. Ground haze, sky
	// and clouds share the same local horizon and cloud front.
	float evening = sunset * (1.0 - 0.74 * smoothstep(0.40, 0.96, cloud_cover));
	if (atmosphere_present) {
		vec3 afterglow = mix(vec3(0.93,0.42,0.34), sunlight_color, sun_dot * sun_dot);
		color = mix(color, afterglow, evening * horizon_band * (0.50 + 0.36 * sun_dot));
		color = mix(color, vec3(0.33,0.25,0.54), evening * (1.0 - horizon_band) * 0.43);
	}
	if (elevation < 0.0) { color = mix(color, color * 0.28, smoothstep(0.0,0.5,-elevation)); }
	if (!AT_CUBEMAP_PASS) {
		if (atmosphere_present) { color += sunlight_color * pow(sun_dot,48.0) * 0.18 * daylight; }
		float disc = smoothstep(cos(0.012), cos(0.009), sun_dot);
		color += sunlight_color * disc * 5.0 * smoothstep(-0.025,0.01,dot(sun_direction,radial_up));
		if (daylight < 1.0 || !atmosphere_present) {
			vec3 star_cell = ray * 232.0;
			float magnitude = hash31(floor(star_cell) + vec3(star_seed));
			float core = length(fract(star_cell) - 0.5);
			float star = smoothstep(0.993, 1.0, magnitude) * (1.0 - smoothstep(0.04, 0.48, core));
			vec3 hue = mix(vec3(0.64,0.82,1.0),vec3(1.0,0.87,0.61),step(0.998, magnitude));
			color += hue * star * (atmosphere_present ? 1.0-daylight : 1.0) * smoothstep(0.0,0.28,elevation);
		}
		if (atmosphere_present && clouds_enabled && elevation > 0.015) {
			// Flatten at the horizon in the body's frame. One field supplies
			// the silhouette, pale edge and softly shaded base of each cloud.
			vec3 p = ray * 6.3 + radial_up * (elevation * 10.5) + cloud_offset;
			float field = clouds(p);
			float threshold = mix(0.615, 0.355, cloud_cover) + 0.039 * clear_day;
			float fringe = field - threshold;
			float opacity = smoothstep(-0.011, 0.037, fringe) * smoothstep(0.015, 0.105, elevation);
			opacity *= smoothstep(0.0, 0.08, cloud_cover);
			vec3 shade = mix(night_cloud_color, mix(horizon_color, zenith_color, 0.28) * 0.87, daylight);
			shade = mix(shade, vec3(0.34,0.27,0.44), evening * 0.51);
			shade = mix(shade, mix(horizon_color, vec3(1.0), 0.38), clear_day * 0.64);
			vec3 lit = mix(shade, mix(vec3(1.04),sunlight_color * vec3(1.15,0.81,0.70),evening), daylight);
			// Broad, stepped cloud faces with a sunward rim. Use the same
			// density sample at every detail level, including low settings.
			float tone = fringe + elevation * 0.095 + sun_dot * 0.032;
			float sunlit = smoothstep(0.024, 0.096, tone) * 0.41
				+ smoothstep(0.088, 0.192, tone) * 0.59;
			float rim = 1.0 - smoothstep(0.0, 0.065, abs(fringe - 0.032));
			vec3 cloud_color = mix(shade, lit, max(sunlit, rim * (0.32 + sun_dot * 0.26)));
			cloud_color += sunlight_color * pow(sun_dot,16.0) * 0.22 * daylight;
			cloud_color += vec3(0.19,0.065,0.019) * evening * rim;
			color = mix(color,cloud_color,opacity * mix(0.68,0.96,smoothstep(0.02,0.28,elevation)));
		}
	}
	COLOR = color;
}
