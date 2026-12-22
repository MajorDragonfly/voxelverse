shader_type sky;
uniform float air : hint_range(0.0,1.0);
uniform vec3 dusk : source_color;
uniform vec3 accent : source_color;
uniform float binary;
uniform mat3 sun_frame;
uniform vec3 zenith = vec3(0.0,1.0,0.0);

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	v += dot(v,v.yzx + 33.33);
	return fract((v.x+v.y)*v.z);
}
// Wrap both neighbours across the seam of the spherical sky.
float noise(vec2 uv, float k) {
	vec2 p=uv*k;
	vec2 i=floor(p);
	vec2 j=vec2(mod(i.x+1.0,2.0*k),i.y);
	vec2 r=fract(p);
	r=r*r*(3.0-2.0*r);
	return mix(mix(hash(i),hash(j),r.x),mix(hash(i+vec2(0,1)),hash(j+vec2(0,1)),r.x),r.y);
}
float stars(vec2 p, float lim) {
	vec2 g=floor(p);
	float a=hash(g);
	vec2 dr=fract(p)-0.25-0.5*vec2(hash(g+3.1),hash(g+2.7));
	return step(lim,a)*max(0.0,1.0-6.8*length(dr))*a;
}
void sky() {
	vec3 d=EYEDIR;
	vec2 p=SKY_COORDS*vec2(2.,1.);
	float nebula=0.56*noise(p,10.0)+0.29*noise(p,29.0)+0.15*noise(p,94.0);
	float plane=d.y + 0.29*d.x - 0.2*d.z + nebula*0.37-0.35;
	float band = exp(-abs(plane)*5.0);
	vec3 col = mix(vec3(0.008,0.017,0.054), vec3(0.054,0.14,0.25),band*nebula);
	col += accent * band * smoothstep(0.34,0.91,nebula) * 0.58;
	float dots = stars(p*296.0,0.94)*0.78+stars(p*140.0,0.965)+stars(p*68.0,0.98);
	col += dots * mix(vec3(0.64,0.92,1.0),vec3(1.,0.79,0.55),hash(floor(p*96.0)));
	float elevation=dot(d,zenith);
	float fog=clamp(air*1.1,0.,1.);
	vec3 atmosphere=mix(dusk, vec3(0.04,0.30,0.55),smoothstep(-0.035,0.62,elevation));
	atmosphere+=vec3(.11,.34,.49)*exp(-abs(elevation+.045)*7.)*(1.-air);
	col=mix(col,atmosphere,fog*(0.99-0.43*max(elevation,0.0)));
	vec3 local_dir = mix(d,transpose(sun_frame)*d, fog);
	float s=length(local_dir-normalize(vec3(0.64,0.34,-1.0)));
	col+=vec3(1.,0.65,0.25)*(0.75*exp(-s*12.)+1.98*(1.0-smoothstep(0.059,0.061,s)));
	float b=length(local_dir-normalize(vec3(0.46,0.43,-1.0)));
	col+=vec3(0.56,0.87,1.)*binary*(0.56*exp(-b*22.)+1.9*(1.0-smoothstep(0.033,0.035,b)));
	COLOR=col;
}
