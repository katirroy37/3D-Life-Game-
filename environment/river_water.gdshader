shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

// Zero-FBO-overhead realistic flowing river water for mobile TBDR (Adreno) & desktop.
// Avoids SCREEN_TEXTURE / DEPTH_TEXTURE fullscreen copies while preserving:
// - Analytic shallow-to-deep river depth & transparency (sand/legs visible near bank, deep dark teal mid-river)
// - Multi-layer flowing downstream wave trains (lahren) & cross-ripples
// - Animated shoreline lapping foam, bridge pier wakes & subtle wave-crest froth
// - Fresnel sky reflection & crisp morning sun glints
uniform float current_speed : hint_range(0.0, 3.0) = 1.15;
uniform vec3 shallow_color : source_color = vec3(0.14, 0.39, 0.35);
uniform vec3 deep_color : source_color = vec3(0.022, 0.11, 0.145);
uniform vec3 sky_horizon : source_color = vec3(0.62, 0.80, 0.92);
uniform vec3 sky_zenith : source_color = vec3(0.24, 0.52, 0.82);

varying vec2 world_xz;
varying float v_across;

float river_z(float x) {
	return -186.0 + 7.0 * sin(x * 0.014) + 3.0 * sin(x * 0.031);
}

void vertex() {
	// Extend the original 24.5 m half-width under the banks to meet the sloping bed seamlessly.
	VERTEX.z += sign(VERTEX.z - river_z(VERTEX.x)) * 4.5;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = w.xz;
	v_across = w.z - river_z(w.x);
}

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

// Smooth value noise + analytic gradient for crisp flowing river waves.
vec3 ripple(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(
		a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
		6.0 * f * (1.0 - f) * (vec2(b - a, c - a) + k * u.yx)
	);
}

void fragment() {
	float abs_across = abs(v_across);
	// Analytic bank proximity (0 = deep mid-channel, 1 = shallow sandy shoreline)
	float bank = smoothstep(15.0, 27.5, abs_across);
	float deep_t = 1.0 - smoothstep(11.0, 26.5, abs_across);
	float travel = TIME * current_speed;

	// Flowing multi-layer river waves (faster mid-channel, slower near banks)
	float flow_rate = mix(1.0, 0.62, bank);
	vec2 p_main = vec2(world_xz.x - travel * flow_rate, v_across);
	vec2 p_cross = vec2(world_xz.x - travel * 0.72 * flow_rate, v_across + travel * 0.18 * sign(v_across));

	vec3 swell = ripple(p_main * vec2(0.42, 0.85));
	vec3 waves = ripple((p_main + vec2(swell.x * 0.35, -swell.x * 0.25)) * vec2(1.35, 2.45));
	vec3 chop = ripple((p_cross + vec2(waves.x * 0.22, swell.x * 0.22)) * vec2(3.1, 5.2));

	// Directional wave trains moving downstream (+X) for clear visible lahren
	float wave_phase = world_xz.x * 0.85 - travel * 2.4 + swell.x * 2.8 + v_across * 0.15;
	float wave_crest = sin(wave_phase) * 0.5 + 0.5;
	float wave_slope_x = cos(wave_phase) * 0.06 * (1.0 - 0.5 * bank);

	vec2 slope = swell.yz * 0.065 + waves.yz * 0.115 + chop.yz * 0.055;
	slope.x += wave_slope_x;

	// Bridge pier wakes (East bridge at x=140, West bridge at x=-230)
	float bridge = world_xz.x > -45.0 ? 140.0 : -230.0;
	float dx = world_xz.x - bridge;
	float dz = abs(world_xz.y - river_z(bridge));
	float pier = min(abs(dz - 7.5), abs(dz - 22.0));
	float downstream = dx - 2.0;
	float wake = smoothstep(-1.0, 0.8, downstream) * (1.0 - smoothstep(0.5, 14.0, downstream));
	wake *= 1.0 - smoothstep(0.1, 0.9, abs(pier - 0.75 - 0.14 * downstream + 0.36 * (swell.x - 0.5)));
	float contact = 1.0 - smoothstep(0.0, 0.5, length(max(vec2(abs(abs(dx) - 2.0) - 0.62, pier - 0.85), vec2(0.0))));
	float churn = clamp(wake + contact, 0.0, 1.0);
	slope += churn * chop.yz * 0.18;

	// View-space surface normal
	vec3 world_n = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = view_n;

	// Depth-based color: warm-jade shallow bank -> rich dark blue-teal deep center
	vec3 water_col = mix(shallow_color, deep_color, deep_t);
	water_col *= 0.88 + 0.16 * swell.x + 0.09 * wave_crest;

	// Subtle sunlit caustics shimmer in shallow water
	float caustic = pow(clamp(waves.x * 0.55 + chop.x * 0.45, 0.0, 1.0), 3.0);
	water_col += vec3(0.14, 0.22, 0.18) * caustic * bank * 0.45;

	// Fresnel sky reflection
	float ndotv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float fresnel = 0.025 + 0.62 * pow(1.0 - ndotv, 4.0);
	vec3 sky_refl = mix(sky_zenith, sky_horizon, pow(1.0 - ndotv, 2.0));
	water_col = mix(water_col, sky_refl, fresnel * 0.46);

	// Animated shoreline lapping foam + bridge pier wakes + gentle mid-river crest froth
	float shore_zone = smoothstep(22.5, 25.8, abs_across) * (1.0 - smoothstep(26.8, 28.8, abs_across));
	float shore_wave = smoothstep(0.30, 0.74, chop.x * 0.55 + waves.x * 0.45 + 0.20 * sin(TIME * 2.4 - abs_across * 2.2));
	float crest_foam = smoothstep(0.84, 0.98, wave_crest * 0.65 + waves.x * 0.35) * (1.0 - bank) * 0.20;
	float foam = clamp(shore_zone * shore_wave * 0.72 + churn * smoothstep(0.35, 0.80, chop.x * 0.55 + waves.x * 0.45) * 0.85 + crest_foam, 0.0, 0.90);

	ALBEDO = mix(water_col, vec3(0.88, 0.93, 0.92), foam);
	// True shallow transparency (feet & sandy bed show clearly at edge, deep water becomes opaque)
	float base_alpha = mix(0.95, 0.42, smoothstep(16.0, 26.8, abs_across));
	float edge_fade = 1.0 - smoothstep(27.0, 29.0, abs_across);
	ALPHA = clamp((base_alpha + fresnel * 0.28 + foam * 0.45) * edge_fade, 0.0, 0.98);
	ROUGHNESS = mix(0.07 + 0.06 * bank, 0.55, foam);
	SPECULAR = mix(0.65, 0.15, foam);
	METALLIC = 0.0;
}
