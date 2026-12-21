shader_type spatial;
render_mode cull_back, specular_disabled;

uniform float grain_scale = 5.5;
uniform float grain_strength = 0.14;
uniform float roughness_val : hint_range(0.4, 1.0) = 0.92;
uniform float tip_sway = 0.0;
uniform float sway_start_y = 2.0;
uniform float sway_top_y = 11.0;

varying vec3 v_world;
varying vec3 v_color;
varying float v_local_y;

float hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
		mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	v_local_y = VERTEX.y;
	v_color = COLOR.rgb;

	if (tip_sway > 0.0001) {
		float w = smoothstep(sway_start_y, sway_top_y, VERTEX.y);
		w = w * w;
		float phase = inst_pos.x * 0.37 + inst_pos.z * 0.29;
		float gust = 0.5 + 0.5 * sin(dot(inst_pos.xz, vec2(0.032, 0.024)) - TIME * 0.85);
		float sway = sin(TIME * 1.15 + phase) * 0.55 + sin(TIME * 0.52 + phase * 0.7) * 0.45;
		float amp = tip_sway * w * (0.65 + 0.70 * gust);
		vec3 world_disp = vec3(0.84 * amp * (0.35 + sway), -0.15 * amp * w, 0.54 * amp * (0.35 + sway));
		float sx = max(length(MODEL_MATRIX[0].xyz), 0.001);
		float sy = max(length(MODEL_MATRIX[1].xyz), 0.001);
		float sz = max(length(MODEL_MATRIX[2].xyz), 0.001);
		VERTEX += vec3(
			dot(world_disp, MODEL_MATRIX[0].xyz) / (sx * sx),
			dot(world_disp, MODEL_MATRIX[1].xyz) / (sy * sy),
			dot(world_disp, MODEL_MATRIX[2].xyz) / (sz * sz)
		);
	}
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float bark_n = noise2(vec2(v_world.x * 3.1 + v_world.z * 2.7, v_world.y * grain_scale));
	float fine_n = noise2(vec2(v_world.x * 11.0 - v_world.z * 9.0, v_world.y * grain_scale * 2.6));
	float grain = 1.0 + (bark_n - 0.5) * grain_strength * 2.0 + (fine_n - 0.5) * grain_strength;
	float root_damp = 1.0 - 0.14 * (1.0 - smoothstep(-0.1, 0.85, v_local_y));
	ALBEDO = v_color * grain * root_damp;
	ROUGHNESS = roughness_val;
	SPECULAR = 0.06;
}
