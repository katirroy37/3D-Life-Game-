shader_type spatial;
render_mode cull_disabled;

uniform float current_speed : hint_range(0.0, 3.0) = 1.05;
varying vec2 world;

float river_z(float x) {
	return -186.0 + 7.0*sin(x*.014) + 3.0*sin(x*.031);
}

void vertex() {
	// Extend the original 24.5 m half-width under the banks to meet the sloping bed.
	VERTEX.z += sign(VERTEX.z-river_z(VERTEX.x))*4.5;
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}

float hash(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}

// Cubic value noise and its spatial gradient, for smooth moving surface normals.
vec3 ripple(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	vec2 u=f*f*(3.-2.*f);
	float a=hash(i), b=hash(i+vec2(1,0)), c=hash(i+vec2(0,1)), d=hash(i+1.);
	float k=a-b-c+d;
	return vec3(a+(b-a)*u.x+(c-a)*u.y+k*u.x*u.y,
		6.*f*(1.-f)*(vec2(b-a,c-a)+k*u.yx));
}

void fragment() {
	float across=world.y-river_z(world.x);
	float bank=smoothstep(17.,27.,abs(across));
	float travel=TIME*current_speed;
	// Two currents use fixed speeds so their ripples never stretch over long play sessions.
	vec2 mid=vec2(world.x-travel,across);
	vec2 slow=vec2(world.x-.55*travel,across);
	float pixel=max(length(dFdx(world)),length(dFdy(world)));
	vec3 swell=ripple(mid*vec2(.66,1.3));
	vec3 waves=ripple((mid+vec2(.19*swell.x,.24*swell.x))*vec2(2.1,3.5));
	vec3 small=ripple(slow*vec2(3.6,6.7)+swell.x);
	vec3 detail=ripple(mid*vec2(6.7,11.5)+waves.x*.36);
	vec2 slope=swell.yz*.043 + mix(waves.yz,small.yz,.24+.68*bank)*.088*(1.-smoothstep(.11,.68,pixel));
	slope+=(small.yz*.042+detail.yz*.034)*(1.-smoothstep(.035,.22,pixel));

	// Each crossing has four pairs of piers, at +/-7.5 and +/-22 m.
	float bridge=world.x > -45. ? 140. : -230.;
	float dx=world.x-bridge;
	float dz=abs(world.y-river_z(bridge));
	float pier=min(abs(dz-7.5),abs(dz-22.));
	float downstream=dx-2.;
	float wake=smoothstep(-1.,.8,downstream)*(1.-smoothstep(.5,13.,downstream));
	wake*=1.-smoothstep(.1,.85,abs(pier-.75-.14*downstream+.36*(swell.x-.5)));
	float contact=1.-smoothstep(.0,.47,length(max(vec2(abs(abs(dx)-2.)-.62,pier-.85),vec2(0.))));
	float churn=clamp(wake+contact,0.,1.);
	slope+=churn*small.yz*.14;
	float foam=(churn*.78+smoothstep(25.,27.2,abs(across))*.32)*smoothstep(.39,.82,small.x*.55+waves.x*.45);
	vec3 n=normalize(vec3(slope.x,1.,slope.y));
	NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
	float grazing=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.);
	vec3 water=mix(vec3(.048,.235,.246),vec3(.215,.348,.288),bank);
	water*=.92+.16*swell.x+.065*(waves.x-.5);
	ALBEDO=mix(water,vec3(.78,.85,.81),foam);
	EMISSION=vec3(.045,.091,.117)*(.5+grazing);
	ROUGHNESS=.215+.12*bank+.34*foam+.13*smoothstep(.1,.8,pixel);
	SPECULAR=.32;
	METALLIC=0.;
}
