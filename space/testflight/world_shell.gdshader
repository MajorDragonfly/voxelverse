shader_type spatial;
render_mode unshaded, cull_back;
#include "res://space/testflight/relief.gdshaderinc"
uniform float clouds = 1.0;
uniform float chart = 0.0;
uniform float detailed = 0.0;
uniform vec3 focus;
varying vec3 radial;

void vertex() {
	radial = normalize(VERTEX);
	float gap = length(radial * length(focus)-focus);
	// Recess the complete coarse cell under the flying camera. The outer
	// patch skirt overlaps this belt even on the smallest moon.
	VERTEX -= detailed*radial*245.0*(1.0-smoothstep(1210.0,1670.0,gap));
}
void fragment() {
	vec3 n=normalize(radial);
	float dist=length(VERTEX);
	float v=elevation(COLOR.r,COLOR.b);
	vec3 ink=palette(v);
	float day=0.21+0.81*smoothstep(-0.15,0.88,dot(n,normalize(vec3(.65,.84,-.46))));
	float cloud=smoothstep(.59,.744,COLOR.g)*clouds*(1.-chart)*smoothstep(1900.,4600.,dist);
	ink=mix(ink,vec3(.97,.998,1.),cloud*.69);
	float edge=1.-clamp(dot(normalize(mat3(VIEW_MATRIX)*n),VIEW),0.,1.);
	vec3 rgb=ink*day+vec3(.009,.016,.045)*(1.-day);
	float low=detailed*(1.-overhead)*(1.-chart);
	rgb=mix(rgb,airlight(day),smoothstep(68.,1770.,dist)*low*(.91-.73*dry));
	rgb=mix(rgb,haze*(.45+.53*day),pow(edge,3.8)*.58*(1.-low));
	ALBEDO=mix(rgb,ink*(.78+.22*day)+haze*pow(edge,4.)*.18,chart);
}
