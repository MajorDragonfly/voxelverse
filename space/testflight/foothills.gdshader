shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform vec3 deep : source_color;
uniform vec3 shallows : source_color;
uniform vec3 coast : source_color;
uniform vec3 plains : source_color;
uniform vec3 hills : source_color;
uniform vec3 peak : source_color;
uniform vec3 haze : source_color;
uniform float dry;
varying vec3 p;
varying vec3 radial;

float hash(vec3 v) {
	v=fract(v*0.1031);
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
void vertex() {
	p=VERTEX;
	radial=normalize(p);
}
void fragment() {
	float dist=length(VERTEX);
	float fine=hash(floor(p*4.0))-0.5;
	float grid=hash(floor(p*1.35))-0.5;
	float clump=hash(floor(p*0.31))-0.5;
	float detail=1.0-smoothstep(56.,170.,dist);
	float v=COLOR.r;
	float h=v+detail*(fine*0.012+grid*0.018+clump*0.021);
	vec3 ground=mix(plains,hills,clamp((COLOR.g-0.31)*1.6+grid*0.11,0.,0.78));
	if(h<0.525) ground=mix(ground,coast,0.84);
	if(h>0.67) ground=mix(hills,plains,0.32);
	if(h>0.723) ground=mix(ground,peak,0.5);
	if(h>0.79) ground=peak;
	if(dry>0.5) ground=mix(mix(shallows,hills,smoothstep(0.18,0.78,h)),coast,0.36*COLOR.g);
	ground*=1.0+(0.22*grid+fine*0.159+clump*0.24)*detail;
	if(COLOR.b>0.5 && dry<0.5){
		vec3 sample_p=floor(p*2.)*0.5;
		float wave=sin(dot(sample_p,vec3(1.,0.5,1.3))*1.6+TIME*1.52);
		float foam=wave*0.59+sin(dot(sample_p,vec3(-0.74,0.55,0.57))+TIME)*0.43;
		vec3 water=mix(deep,shallows,0.28+0.57*smoothstep(0.24,0.49,v));
		float shine=step(0.94,foam+grid*0.17);
		ground=water*(1.+foam*0.14)+vec3(0.52,0.88,1.)*shine*0.42*detail;
		ground+=vec3(0.26,0.39,0.39)*step(0.483,v)*step(-0.2,foam);
	}
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL=dot(n,mat3(VIEW_MATRIX)*radial)<0.?-n:n;
	float fog=smoothstep(58.,880.,dist);
	ALBEDO=mix(ground*0.84,haze,fog*(0.62-dry*0.42));
	EMISSION=haze*fog*(0.13-dry*0.1);
}
