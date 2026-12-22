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
	vec3 water=mix(deep,shallows,smoothstep(.345,.49,h+soil_noise*.025*near_field));
	float surf=1.-smoothstep(.0008,.0048,abs(h-.485));
	float wave=sin(dot(p,vec3(.69,.31,.89))+TIME*1.52+moss*2.3);
	float chop=sin(dot(p,vec3(-.72,.55,.49))+TIME+soil_noise*4.6);
	float ripple=(wave*.55+chop*.45)*(1.-smoothstep(80.,315.,dist));
	water*=.90+.10*ripple+near_field*soil_noise*.19;
	water+=vec3(.27,.43,.45)*smoothstep(.81,1.,ripple)*close_up;
	vec3 ground=mix(water,soil,land);
	ground=mix(ground,vec3(.72,.91,.93),surf*(.46+.21*ripple)*near_field*(1.-dry));
	NORMAL=normalize(mix(mat3(VIEW_MATRIX)*radial,NORMAL,land));
	float fog=smoothstep(68.,1770.,dist)*(0.91-0.73*dry)*(1.-overhead);
	float orbit=max(overhead*overhead,1.-near_field);
	vec3 far_color=mix(palette(v)*day,airlight(day),fog);
	ALBEDO=ground*.73*(1.-orbit)*(1.-fog);
	EMISSION=airlight(day)*fog*(1.-orbit)+far_color*orbit;
}
