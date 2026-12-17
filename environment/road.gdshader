shader_type spatial;
render_mode cull_disabled;
uniform bool gravel = false;

float grain(vec2 p) {
	vec3 v = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	v += dot(v,v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float noise_at(vec2 p) {
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p));
	vec2 i = floor(p);
	return mix(mix(grain(i),grain(i+vec2(1,0)),f.x),
		mix(grain(i+vec2(0,1)),grain(i+1.),f.x),f.y);
}

void fragment() {
	float x = abs(UV.x);
	float w = max(fwidth(UV.x),0.002);
	float footprint = max(w,fwidth(UV.y));
	float fine = (noise_at(UV*48.)-.5)*(1.-smoothstep(.01,.065,footprint));
	float grit = (noise_at(UV*12.)-.5)*(1.-smoothstep(.05,.25,footprint));
	float wear = noise_at(UV*vec2(2.1,.43))-.5;
	float patch = noise_at(UV*.32)-.5;
	float shade = 1.+fine*.29+grit*.16+wear*.09+patch*.11;
	if (gravel) {
		ALBEDO = vec3(.49,.431,.344)*(shade+grit*.22+patch*.15);
	} else {
		float track = 1.-smoothstep(.04,.35,abs(abs(x-1.27)-.64+wear*.08));
		vec3 tar = mix(vec3(.255,.267,.275),vec3(.38,.353,.30),smoothstep(2.13,2.65,x+grit*.12));
		tar *= shade-.075*track;
		float edge = 1.-smoothstep(.046-w*.5,.046+w*.5,abs(x-2.34));
		float dash = abs(mod(UV.y,8.)-4.);
		float along = max(fwidth(UV.y)*.5,.002);
		float middle = (1.-smoothstep(.057-w*.5,.057+w*.5,x))*(1.-smoothstep(1.28-along,1.28+along,dash));
		float paint = max(edge,middle)*(1.-smoothstep(.07,.32,w));
		ALBEDO = mix(tar,vec3(.80,.785,.70)*shade,paint*clamp(.82+wear*.24+grit*.6+fine*.5,0.,1.));
	}
	ROUGHNESS = .94;
	SPECULAR = .12;
}

