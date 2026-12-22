shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
#include "res://space/testflight/relief.gdshaderinc"
varying vec3 p;

float hash(vec3 v) {
	v=fract(v*0.1031);
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float stones(vec3 q) {
	vec3 i=floor(q);
	vec3 u=fract(q);
	u=u*u*(3.0-2.0*u);
	vec2 a=vec2(1.,0.);
	return mix(mix(mix(hash(i),hash(i+a.xyy),u.x),mix(hash(i+a.yxy),hash(i+a.xxy),u.x),u.y),
		mix(mix(hash(i+a.yyx),hash(i+a.xyx),u.x),mix(hash(i+a.yxx),hash(i+a.xxx),u.x),u.y),u.z);
}
void vertex() {
	p=VERTEX;
}
void fragment() {
	float dist=length(VERTEX);
	vec3 radial=normalize(p);
	float day=0.21+0.81*smoothstep(-0.15,0.88,dot(radial,normalize(vec3(0.65,0.84,-0.46))));
	float close_up=1.0-smoothstep(42.,135.,dist);
	float near_field=1.0-smoothstep(300.,1360.,dist);
	float grain=hash(floor(p*2.7))-0.5;
	float soil_noise=stones(p*.037)-0.5;
	float moss=stones(p*.16)-0.5;
	float v=elevation(COLOR.r,COLOR.b);
	// A narrow irregular surf line follows the same sea level as the helm.
	float h=v+(soil_noise*.011+moss*.003)*near_field;
	float tide=smoothstep(.4847,.4873,h);
	float land=max(dry,tide);
	vec3 soil=palette(max(.488,h)+(COLOR.g-.5)*.021*near_field);
	if (dry>.5) soil=palette(h);
	float forest=smoothstep(.518,.563,h)*(1.-smoothstep(.648,.744,h));
	soil=mix(soil,hills,forest*near_field*smoothstep(.27,.98,COLOR.g+soil_noise*.47)*.65);
	soil*=1.+near_field*(.22*soil_noise+.10*moss)+close_up*.18*grain;
	vec3 ground=soil;
	if (dry<.5 && h<.502) {
		// Swells follow the shore. Advect short crests through a slower
		// noise field rather than crossing two regular planes of waves.
		float swell=stones(p*.066+vec3(TIME*.116,0.,TIME*.064));
		float wind=stones(p*vec3(.21,.13,.48)+vec3(3.2,-4.8,TIME*.57)+swell);
		float light=smoothstep(.355,.489,h+soil_noise*.025*near_field);
		vec3 water=mix(deep,shallows,light);
		float ripple=(swell-.5)*.37+(wind-.5)*.2;
		float detail=1.-smoothstep(124.,530.,dist);
		water*=.94+detail*ripple+near_field*soil_noise*.22;
		water+=vec3(.23,.48,.53)*smoothstep(.76,.91,wind+soil_noise*.18)*detail;
		ground=mix(water,soil,land);
		float wash=.00095*sin(TIME*1.4+5.*swell)+.0023*(wind-.5);
		float surf=1.-smoothstep(.00035,.00375,abs(h-.486+wash));
		float breaker=1.-smoothstep(.0002,.0014,abs(h-.479+wash*.9));
		ground=mix(ground,vec3(.77,.94,.96),near_field*(surf*.72+breaker*.37*smoothstep(.31,.67,swell)));
	}
	NORMAL=normalize(mix(mat3(VIEW_MATRIX)*radial,NORMAL,land));
	float fog=smoothstep(68.,1770.,dist)*(0.91-0.73*dry)*(1.-overhead);
	float orbit=max(overhead*overhead,1.-near_field);
	vec3 far_color=mix(palette(v)*day,airlight(day),fog);
	ALBEDO=ground*.73*(1.-orbit)*(1.-fog);
	EMISSION=airlight(day)*fog*(1.-orbit)+far_color*orbit;
}
