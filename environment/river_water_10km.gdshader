shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Generalized zero-FBO mobile flowing water shader for the 10 km river, Neel Tal Lake & irrigation canals.
// Matches environment/river_water.gdshader seamlessly without SCREEN_TEXTURE or DEPTH_TEXTURE.
// UV.x = inward depth distance from shoreline in metres (0 at bank, >=14 in deep water).
// UV.y = flow speed scale (1.0 for river, 0.35 for canals, 0.12 for lake).
uniform vec3 shallow_color : source_color = vec3(0.14, 0.39, 0.35);
uniform vec3 deep_color : source_color = vec3(0.022, 0.11, 0.145);
uniform vec3 sky_horizon : source_color = vec3(0.62, 0.80, 0.92);
uniform vec3 sky_zenith : source_color = vec3(0.24, 0.52, 0.82);

varying vec2 world_xz;
varying float v_depth_m;
varying float v_flow;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = w.xz;
	v_depth_m = UV.x;
	v_flow = UV.y;
}

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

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
	float bank = 1.0 - smoothstep(0.0, 12.0, v_depth_m);
	float deep_t = smoothstep(2.0, 14.0, v_depth_m);
	float travel = TIME * (0.25 + 0.95 * v_flow);

	vec2 wx = mod(world_xz, 2048.0);
	vec2 p_main = vec2(wx.x - travel * mix(1.0, 0.6, bank), wx.y);
	vec2 p_cross = vec2(wx.x - travel * 0.65, wx.y + travel * 0.22);
	vec3 swell = ripple(p_main * vec2(0.38, 0.62));
	vec3 waves = ripple((p_main + vec2(swell.x * 0.35, -swell.x * 0.25)) * vec2(1.25, 2.1));
	vec3 chop = ripple((p_cross + vec2(waves.x * 0.2, swell.x * 0.2)) * vec2(2.8, 4.4));

	float wave_phase = wx.x * 0.72 - travel * 2.2 + swell.x * 2.6 + wx.y * 0.14;
	float wave_crest = sin(wave_phase) * 0.5 + 0.5;
	vec2 slope = swell.yz * 0.065 + waves.yz * 0.11 + chop.yz * 0.05;
	slope.x += cos(wave_phase) * 0.055 * (1.0 - 0.5 * bank);

	vec3 world_n = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 view_n = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	NORMAL = view_n;

	vec3 water_col = mix(shallow_color, deep_color, deep_t);
	water_col *= 0.88 + 0.16 * swell.x + 0.09 * wave_crest;

	float ndotv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float fresnel = 0.025 + 0.62 * pow(1.0 - ndotv, 4.0);
	vec3 sky_refl = mix(sky_zenith, sky_horizon, pow(1.0 - ndotv, 2.0));
	water_col = mix(water_col, sky_refl, fresnel * 0.46);

	float shore_zone = smoothstep(0.0, 2.2, v_depth_m) * (1.0 - smoothstep(2.4, 5.2, v_depth_m));
	float shore_wave = smoothstep(0.30, 0.74, chop.x * 0.55 + waves.x * 0.45 + 0.20 * sin(TIME * 2.4 - v_depth_m * 2.0));
	float crest_foam = smoothstep(0.84, 0.98, wave_crest * 0.65 + waves.x * 0.35) * (1.0 - bank) * 0.18;
	float foam = clamp(shore_zone * shore_wave * 0.72 + crest_foam, 0.0, 0.88);

	ALBEDO = mix(water_col, vec3(0.88, 0.93, 0.92), foam);
	float base_alpha = mix(0.42, 0.95, smoothstep(1.0, 11.5, v_depth_m));
	float edge_fade = smoothstep(-0.6, 1.2, v_depth_m);
	ALPHA = clamp((base_alpha + fresnel * 0.28 + foam * 0.45) * edge_fade, 0.0, 0.98);
	ROUGHNESS = mix(0.07 + 0.06 * bank, 0.55, foam);
	SPECULAR = mix(0.65, 0.15, foam);
	METALLIC = 0.0;
}
