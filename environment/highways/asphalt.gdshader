shader_type spatial;
render_mode cull_back, specular_disabled;
// UV = signed lateral distance and continuous chainage (m). UV2 = pavement half-width and paint mask.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
varying vec2 ground;
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}
void fragment() {
	float x = abs(UV.x);
	float s = UV.y;
	float edge = UV2.x;
	float pixel = max(fwidth(UV.x),0.002);
	float pitch = max(fwidth(s),0.005);
	vec4 fine = texture(detail,ground*0.67);
	vec4 coarse = texture(detail,ground*0.041);
	float grit = fine.a-0.5;
	float patchiness = coarse.g-0.5;
	float wear = 1.0-smoothstep(0.09,0.43,abs(abs(x-edge*0.48)-0.78+0.035*patchiness));
	vec3 tar = vec3(0.245,0.258,0.271)*(1.0+0.27*grit+0.11*patchiness-0.092*wear);
	vec3 gravel = vec3(0.49,0.421,0.326)*(1.0+0.5*grit+0.31*patchiness);
	float shoulder = smoothstep(-0.06,0.11,x-edge+grit*0.11);
	vec3 base = mix(tar,gravel,shoulder);
	float fog_line = 1.0-smoothstep(0.06-pixel*0.5,0.085+pixel*0.5,abs(x-edge+0.32));
	float dashes = 1.0-smoothstep(1.46-pitch*0.5,1.54+pitch*0.5,abs(mod(s,9.0)-4.5));
	float centre = (1.0-smoothstep(0.052-pixel*0.5,0.077+pixel*0.5,x))*dashes;
	float paint = max(fog_line,centre)*smoothstep(0.1,0.9,UV2.y)*(1.0-smoothstep(0.13,0.54,pixel));
	ALBEDO = mix(base,vec3(0.87,0.855,0.78),paint*(0.88+0.19*grit));
	ROUGHNESS = 0.94;
}
