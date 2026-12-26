// x = wave clock, y = strength, z = wind blend, w = daylight after cloud cover.
uniform vec4 sea = vec4(0.0, 1.0, 0.5, 1.0);
uniform sampler2D surf_detail : repeat_enable, filter_linear_mipmap;

float surf_phase(vec2 p, float off, float t) {
	return 1.14*t + 0.225*max(0.0,off) + 0.62*sin(dot(p,vec2(0.081,0.058)) + 0.27*t)
		+ 0.24*sin(dot(p,vec2(-0.21,0.16)) - 0.43*t);
}

// Phase-warped trochoidal profile keeps vertices fixed in XZ for terrain contact.
float shore_height(vec2 p, float off, float t) {
	float angle = surf_phase(p,off,t);
	float crest = sin(angle + 0.32*cos(angle));
	float set_amp = 0.88 + 0.12*sin(0.32*t + dot(p,vec2(0.013,0.017)));
	float wash = 0.021*sin(dot(p,vec2(0.64,-0.76)) + 1.53*t)*(1.0-smoothstep(0.0,7.0,off));
	return 0.038 + wash + (0.17 + 0.26*smoothstep(2.0,13.0,off))*crest*set_amp;
}

float sea_height(vec2 p, float off) {
	float edge = 1.0 - smoothstep(24920.0,25000.0,max(abs(p.x),abs(p.y)));
	float a = dot(p,vec2(0.074,0.049)) + 0.93*sea.x;
	float b = dot(p,vec2(-0.037,0.106)) + 1.06*sea.x;
	float deep = mix(0.39,0.18,sea.z)*sin(a + 0.22*cos(a)) + mix(0.12,0.32,sea.z)*sin(b + 0.16*cos(b));
	float surf = off < 60.0 ? shore_height(p,off,sea.x) : 0.0;
	return mix(surf,deep,smoothstep(16.0,60.0,off))*sea.y*edge;
}
