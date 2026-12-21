shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 root_color : source_color = vec3(0.095, 0.155, 0.058);
uniform vec3 top_color : source_color = vec3(0.320, 0.390, 0.150);
uniform float length_scale = 2.0;
uniform bool use_vertex_color = false;
uniform float wind_amp = 0.085;
uniform float wind_speed = 1.65;
uniform float gust_strength = 0.75;
uniform float anchor_min = 0.02;
uniform float anchor_max = 0.55;
uniform float dry_mix = 0.22;
uniform float desat_white = 0.18;

varying vec3 v_tint;

float hash2(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec3 center = MODEL_MATRIX[3].xyz;
	float h_bend = smoothstep(anchor_min, anchor_max, VERTEX.y);
	float bend_curve = h_bend * h_bend;

	// World-space breeze + traveling gusts + asynchronous per-plant phase
	float phase = center.x * 0.71 + center.z * 0.53 + VERTEX.x * 2.4 + VERTEX.z * 2.1;
	float gust_band = sin(dot(center.xz, vec2(0.048, 0.036)) - TIME * 1.12);
	float gust2 = sin(dot(center.xz, vec2(-0.029, 0.041)) - TIME * 0.73);
	float gust = 0.55 + gust_strength * smoothstep(-0.2, 0.95, 0.65 * gust_band + 0.35 * gust2);

	float wave = sin(TIME * wind_speed + phase) * 0.62
		+ sin(TIME * wind_speed * 1.85 + phase * 1.43) * 0.28
		+ sin(TIME * 0.68 + center.x * 0.19 - center.z * 0.14) * 0.20;

	vec2 wind_dir = normalize(vec2(0.84, 0.54));
	vec2 cross_dir = vec2(-wind_dir.y, wind_dir.x);
	float forward = wind_amp * bend_curve * gust * (0.28 + wave);
	float lateral = wind_amp * 0.24 * bend_curve * sin(TIME * (wind_speed * 1.3) + phase * 1.7);
	float y_arc = -0.32 * (forward * forward + lateral * lateral) / max(anchor_max, 0.15);

	vec3 world_disp = vec3(
		wind_dir.x * forward + cross_dir.x * lateral,
		y_arc,
		wind_dir.y * forward + cross_dir.y * lateral
	);

	float sx = max(length(MODEL_MATRIX[0].xyz), 0.001);
	float sy = max(length(MODEL_MATRIX[1].xyz), 0.001);
	float sz = max(length(MODEL_MATRIX[2].xyz), 0.001);
	VERTEX += vec3(
		dot(world_disp, MODEL_MATRIX[0].xyz) / (sx * sx),
		dot(world_disp, MODEL_MATRIX[1].xyz) / (sy * sy),
		dot(world_disp, MODEL_MATRIX[2].xyz) / (sz * sz)
	);

	// Natural terrain-matched colour variation across Bihar soil/sunlight patches
	float h_col = smoothstep(0.0, 1.0, VERTEX.y * length_scale);
	float patch_n = 0.5 + 0.31 * sin(center.x * 0.418 + center.z * 0.173) + 0.19 * cos(center.x * 0.66 - center.z * 0.371);
	float macro_dry = smoothstep(0.25, 0.85, 0.5 + 0.5 * sin(center.x * 0.043 + center.z * 0.031));

	if (use_vertex_color) {
		vec3 col = COLOR.rgb;
		// Tone down overly bright pure-white petals into warm rural cream
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		float sat_diff = max(max(col.r, col.g), col.b) - min(min(col.r, col.g), col.b);
		if (lum > 0.72 && sat_diff < 0.18) {
			col = mix(col, vec3(0.76, 0.71, 0.58), desat_white * 2.2);
		}
		float root_ao = mix(0.68, 1.05, smoothstep(0.0, 0.32, VERTEX.y * length_scale * 0.5));
		col *= root_ao * (0.88 + 0.22 * patch_n);
		col = mix(col, col * vec3(1.06, 0.98, 0.78), macro_dry * dry_mix * 0.45);
		v_tint = col;
	} else {
		vec3 base_top = mix(top_color, top_color * vec3(1.12, 0.96, 0.74), macro_dry * dry_mix);
		v_tint = mix(root_color, base_top, h_col * 0.82 + 0.14 * patch_n);
		v_tint *= 0.84 + 0.22 * patch_n;
		v_tint += vec3(0.032, 0.014, 0.003) * patch_n;
	}
}

void fragment() {
	vec3 norm = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	NORMAL = normalize(up + 0.32 * norm);
	ALBEDO = clamp(v_tint, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
	SPECULAR = 0.02;
}
