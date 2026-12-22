// Identical material bands on the local mesh and the orbital shell.
// The blue channel zooms the height field around sea level before quantization.
uniform vec3 deep : source_color;
uniform vec3 shallows : source_color;
uniform vec3 coast : source_color;
uniform vec3 plains : source_color;
uniform vec3 hills : source_color;
uniform vec3 peak : source_color;
uniform vec3 haze : source_color;
uniform float dry;
uniform float overhead;

float elevation(float v, float shore) {
	return mix(v,0.486+(shore-0.5)*0.2,smoothstep(0.0,0.14,min(shore,1.0-shore)));
}

vec3 palette(float h) {
	vec3 shelf = mix(deep,shallows,smoothstep(0.337,0.486,h));
	vec3 soil = mix(coast,plains,smoothstep(0.499,0.535,h));
	soil = mix(soil,hills,smoothstep(0.55,0.675,h));
	soil = mix(soil,peak,smoothstep(0.693,0.792,h));
	if (dry>0.5) return mix(mix(shallows,hills,smoothstep(0.18,0.78,h)),peak,smoothstep(0.70,0.88,h));
	return mix(shelf,soil,smoothstep(0.4847,0.4873,h));
}

vec3 airlight(float day) {
	return mix(vec3(0.53,0.69,0.76),haze,0.32)*(0.55+0.38*day);
}
