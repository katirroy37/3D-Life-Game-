shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
varying vec3 world;
void vertex() { world=VERTEX; }
void fragment() {
	// Each range recedes to a cooler value, even in the low-end renderer.
	float d=length(CAMERA_POSITION_WORLD.xz-world.xz);
	float mist=1.-exp(-.00052*d);
	vec3 haze=mix(vec3(.58,.716,.775),vec3(.83,.868,.86),smoothstep(1300.,2720.,d));
	mist=mix(mist,.78,(1.-smoothstep(0.,88.,world.y))*.66); ALBEDO=mix(COLOR.rgb,haze,mist);
}

