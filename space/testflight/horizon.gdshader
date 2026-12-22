shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;
uniform vec3 focus;
uniform float near_limit;
uniform vec3 mist : source_color;
varying float distance_m;
varying float shade;
void vertex(){
	vec3 p=MODEL_MATRIX[3].xyz;
	distance_m=distance(p,focus);
	shade=.78+.36*fract(dot(floor(p*.45),vec3(.75487,.5972,.32885)));
	float fade=1.-smoothstep(325.,510.,distance_m);
	if (near_limit>1.) fade*=smoothstep(near_limit-12.,near_limit+13.,distance_m);
	VERTEX*=fade;
}
void fragment(){
	float fog=smoothstep(130.,915.,length(VERTEX));
	ALBEDO=mix(COLOR.rgb*.9*shade,mist,fog*.31);
	EMISSION=mist*fog*.05;
}
