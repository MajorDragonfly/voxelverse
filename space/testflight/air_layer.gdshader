shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color;
uniform float layer;
uniform float opacity;
varying vec3 place;

void vertex(){
	place=VERTEX;
}
float hash3(vec3 p){
	p=fract(p*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}
float noise3(vec3 p){
	vec3 i=floor(p);
	vec3 u=fract(p);
	u=u*u*(3.0-2.0*u);
	vec2 a=vec2(1.,0.);
	return mix(mix(mix(hash3(i),hash3(i+a.xyy),u.x),mix(hash3(i+a.yxy),hash3(i+a.xxy),u.x),u.y),
		mix(mix(hash3(i+a.yyx),hash3(i+a.xyx),u.x),mix(hash3(i+a.yxx),hash3(i+a.xxx),u.x),u.y),u.z);
}
void fragment(){
	// Body-fixed cloud banks, sampled continuously over all six cube faces.
	vec3 q=place+vec3(TIME*2.9,0.,TIME*1.6);
	float dist=length(VERTEX);
	float v=noise3(q*.00185)*.60+noise3(q*.0058)*.26+noise3(floor(q*.084)*.205)*.14;
	float bank=smoothstep(.43+layer*.048,.72,v);
	float density=mix(.16,.57,layer);
	vec3 cloud=mix(tint,vec3(1.,.98,.91),.55+bank*.44);
	ALBEDO=cloud;
	ALPHA=bank*density*opacity*smoothstep(0.,94.,dist)*(1.-smoothstep(1480.,6800.,dist));
}
