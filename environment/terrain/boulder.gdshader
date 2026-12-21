shader_type spatial;
render_mode cull_disabled;
varying vec3 world;
void vertex() { world=VERTEX; }
void fragment() {
	float s=(world.y+.08*world.x+.12*world.z)*12.;
	float grain=1.+.031*sin(s+.74*sin(world.x*2.)+.75*cos(world.z*1.6))+.018*cos(s*2.4);
	ALBEDO=COLOR.rgb*grain;
	ROUGHNESS=.93;
	SPECULAR=.12;
}

