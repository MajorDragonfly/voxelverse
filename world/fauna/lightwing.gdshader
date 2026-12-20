shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The flock supplies its own pausable wing beat. Connected faces always use
// the same displacement, including between the elbow and the outer feathers.
varying vec3 pigment;
varying float scale_light;

void vertex() {
	float phase = INSTANCE_CUSTOM.a;
	float reach = max(0.0, abs(VERTEX.x) - 0.186);
	if (reach > 0.0) {
		float beat = phase - 1.65 * reach - 0.63 * VERTEX.z;
		float angle = 0.38 + 0.84 * sin(beat);
		VERTEX.x = sign(VERTEX.x) * (0.186 + reach * cos(angle));
		VERTEX.y += reach * sin(angle);
		float tilt = sign(VERTEX.x) * (angle - 1.38 * reach * cos(beat));
		NORMAL.xy = mat2(vec2(cos(tilt),sin(tilt)), vec2(-sin(tilt),cos(tilt))) * NORMAL.xy;
	}
	float tail = max(0.0, VERTEX.z - 0.30);
	VERTEX.x += tail * sin(phase * 0.5 - 4.0 * tail) * 0.22;
	VERTEX.y += tail * (sin(phase - 5.0 * tail) * 0.24 - 0.28);
	bool dyed = COLOR.a > 0.25 && COLOR.a < 0.75;
	pigment = dyed ? INSTANCE_CUSTOM.rgb : COLOR.rgb;
	scale_light = COLOR.a < 0.25 ? 1.45 : (dyed ? 0.51 : 0.15);
	if (!OUTPUT_IS_SRGB) {
		pigment = mix(pigment / 12.92, pow((pigment + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), pigment));
	}
}

void fragment() {
	ALBEDO = pigment;
	EMISSION = pigment * scale_light;
	ROUGHNESS = 0.9;
}
