shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 deep : source_color;
uniform vec3 shallows : source_color;
uniform vec3 coast : source_color;
uniform vec3 plains : source_color;
uniform vec3 hills : source_color;
uniform vec3 peak : source_color;
uniform vec3 haze : source_color;
uniform float clouds = 1.0;
uniform float chart = 0.0;
uniform float detailed = 0.0;
uniform vec3 focus;
varying vec3 local;
varying vec3 radial;
varying vec3 key_light;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x+p.y)*p.z);
}

void vertex() {
	local = VERTEX;
	radial = normalize(VERTEX);
	float gap = length(radial * length(focus)-focus);
	VERTEX -= detailed*radial*150.0*(1.0-smoothstep(610.0,1120.0,gap));
	key_light = normalize(vec3(0.65,0.84,-0.46));
}

void fragment() {
	float h = COLOR.r;
	float fine = hash(floor(local * 1.8)) - 0.5;
	float tile = hash(floor(local * 0.41)) - 0.5;
	float dist = length(VERTEX);
	float detail = 1.0 - smoothstep(25.0, 170.0, dist);
	float value = h + tile * (0.003+detail*0.014) + detail * fine * 0.012;
	vec3 ink = deep;
	if(value>0.38) {ink = mix(deep,shallows,0.36);}
	if(value>0.445) {ink = shallows;}
	if(value>0.486) {ink = coast;}
	if(value>0.514) {ink = plains;}
	if(value>0.595) {ink = mix(plains,hills,0.46);}
	if(value>0.65) {ink = hills;}
	if(value>0.724) {ink = mix(peak,hills,0.54);}
	if(value>0.77) {ink = peak;}
	ink *= 1.0 + detail * (fine * 0.117 + tile * 0.19);
	vec3 n = normalize(radial);
	float light = dot(n,key_light);
	float diffuse = 0.21 + 0.81 * smoothstep(-0.15, 0.88, light);
	vec3 true_n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	float slope = abs(dot(true_n,normalize(mat3(VIEW_MATRIX)*key_light)));
	ink *= mix(0.72+0.38*slope, 1.0, 1.0-smoothstep(0.5,0.56,h));
	float cloud = smoothstep(0.59,0.744,COLOR.g+tile*0.009+fine*0.003);
	cloud *= clouds*(1.-chart)*smoothstep(380.,2900.,dist);
	ink = mix(ink,vec3(0.97,0.998,1.0),cloud*0.73);
	float edge = 1.0 - max(0.0,dot(normalize(mat3(VIEW_MATRIX)*n),VIEW));
	vec3 rgb = ink * diffuse + vec3(0.009,0.016,0.045) * (1.0-diffuse);
	rgb += haze * (0.28 + 0.72 * diffuse) * pow(edge,3.8)*smoothstep(8.0,45.0,dist);
	ALBEDO=mix(rgb,ink*(0.78+0.28*diffuse)+haze*pow(edge,4.)*0.4,chart);
}
