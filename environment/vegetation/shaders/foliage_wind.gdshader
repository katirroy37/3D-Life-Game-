shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform float sway_amp = 0.095;
uniform float flutter_amp = 0.032;
uniform float sway_speed = 1.35;
uniform float hue_shift_amt = 0.12;
uniform float roughness_val : hint_range(0.5, 1.0) = 0.86;
uniform vec3 warm_tint : source_color = vec3(1.03, 1.00, 0.88);
uniform vec3 cool_tint : source_color = vec3(0.84, 0.93, 0.86);

varying vec3 v_color;
varying vec3 v_world;

float hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	vec3 world_base = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float weight = clamp(COLOR.a, 0.0, 1.0);

	float h1 = hash2(floor(inst_pos.xz * 0.35 + vec2(3.1, 7.7)));
	float phase = inst_pos.x * 0.29 + inst_pos.z * 0.23 + h1 * 6.283;

	// Traveling world-space gusts + gentle continuous breeze
	float gust_wave = sin(dot(inst_pos.xz, vec2(0.034, 0.024)) - TIME * 0.92);
	float gust = 0.55 + 0.45 * smoothstep(-0.3, 0.9, gust_wave);

	// Cluster-scale sway + leaf-tip flutter
	float main_sway = sin(TIME * sway_speed + phase) * 0.65 + sin(TIME * sway_speed * 0.47 + phase * 1.3) * 0.35;
	float flutter = sin(TIME * 3.4 + world_base.x * 2.1 + world_base.z * 1.7 + phase) * flutter_amp;

	vec2 wind_dir = normalize(vec2(0.84, 0.54));
	vec2 perp_dir = vec2(-wind_dir.y, wind_dir.x);
	float dx = (main_sway * sway_amp * gust + 0.035 * sway_amp * gust) * weight;
	float dz_cross = flutter * weight;

	vec3 world_disp = vec3(
		wind_dir.x * dx + perp_dir.x * dz_cross,
		(-0.22 * abs(dx) + 0.35 * flutter) * weight,
		wind_dir.y * dx + perp_dir.y * dz_cross
	);

	float sx = max(length(MODEL_MATRIX[0].xyz), 0.001);
	float sy = max(length(MODEL_MATRIX[1].xyz), 0.001);
	float sz = max(length(MODEL_MATRIX[2].xyz), 0.001);
	VERTEX += vec3(
		dot(world_disp, MODEL_MATRIX[0].xyz) / (sx * sx),
		dot(world_disp, MODEL_MATRIX[1].xyz) / (sy * sy),
		dot(world_disp, MODEL_MATRIX[2].xyz) / (sz * sz)
	);

	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Subtle per-tree olive / emerald / sun-kissed variation
	float tint_mix = hash2(floor(inst_pos.xz * 0.25 + vec2(11.3, 5.9)));
	vec3 inst_tint = mix(cool_tint, warm_tint, tint_mix);
	float lum_var = mix(1.0 - hue_shift_amt * 0.5, 1.0 + hue_shift_amt * 0.5, h1);
	v_color = COLOR.rgb * mix(vec3(1.0), inst_tint * lum_var, 0.72);
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	NORMAL = normalize(mix(n, up, 0.08));
	float micro = 0.95 + 0.07 * sin(v_world.x * 2.4 + v_world.z * 1.9 + v_world.y * 1.3);
	ALBEDO = clamp(v_color * micro, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.92;
	SPECULAR = 0.04;
}
