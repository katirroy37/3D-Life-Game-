shader_type spatial;
render_mode cull_back, specular_disabled;
// Ultra-lightweight 2-fetch macro shader for 20 km India LOD1 / LOD2 distant terrain proxies (>350 m).
// Matches soil_10km.gdshader biomes, Thar dunes, Kutch salt flats, Himalayan snow & golden beaches.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;

varying vec3 world;
varying vec3 slope_normal;
varying vec4 v_biome;
varying vec2 v_coast_extra;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope_normal = NORMAL;
	v_biome = COLOR;
	v_coast_extra = UV2;
}

void fragment() {
	vec2 p = world.xz;
	float y = world.y;
	vec4 land = texture(detail, p * (1.0 / 467.0));
	vec4 patch = texture(detail, p * (1.0 / 77.0));
	float broken = patch.g - 0.5;
	float dry = smoothstep(0.36, 0.75, land.r * 0.72 + patch.r * 0.28 + 0.18 * broken);
	float bare = smoothstep(0.57, 0.79, 0.52 * land.g + 0.48 * patch.g);

	vec3 green = mix(vec3(0.139, 0.219, 0.114), vec3(0.293, 0.39, 0.181), smoothstep(0.22, 0.75, land.g * 0.4 + patch.r * 0.6));
	vec3 straw = mix(vec3(0.311, 0.311, 0.166), vec3(0.451, 0.384, 0.222), smoothstep(0.29, 0.69, patch.g));
	vec3 soil = mix(vec3(0.239, 0.163, 0.107), vec3(0.43, 0.318, 0.201), patch.r);

	green = mix(green, vec3(0.095, 0.215, 0.105), v_biome.r * 0.62);
	green = mix(green, vec3(0.22, 0.37, 0.12), v_biome.g * 0.45);
	straw = mix(straw, vec3(0.55, 0.42, 0.23), v_biome.b * 0.52);
	green = mix(green, vec3(0.125, 0.225, 0.118), v_biome.a * 0.45);

	vec3 turf = mix(green, straw, dry * (1.0 - v_biome.g * 0.35));
	vec3 field = mix(turf, soil, bare * 0.75);

	float extra = v_coast_extra.y;
	if (extra > 0.01) {
		vec3 thar_sand = mix(vec3(0.68, 0.53, 0.31), vec3(0.80, 0.66, 0.42), patch.r);
		field = mix(field, thar_sand, smoothstep(0.05, 0.62, extra));
		field = mix(field, vec3(0.82, 0.80, 0.74), smoothstep(0.76, 0.96, extra));
	}

	float verge = 1.0 - smoothstep(3.2, 6.5, UV.x + broken * 1.8);
	vec3 dust = mix(vec3(0.308, 0.225, 0.153), vec3(0.508, 0.42, 0.307), patch.a);
	field = mix(field, dust, verge * 0.85);

	vec3 n = normalize(slope_normal);
	float steep = 1.0 - max(0.0, n.y);
	float hill = smoothstep(10.0, 44.0, y);
	float rocky = smoothstep(0.065, 0.30, steep + hill * (0.065 + v_biome.r * 0.085 + v_biome.a * 0.06 + 0.16 * broken));
	vec3 stone = mix(vec3(0.221, 0.205, 0.188), vec3(0.41, 0.365, 0.305), smoothstep(0.31, 0.66, land.r + 0.2 * broken));
	stone = mix(stone, vec3(0.28, 0.29, 0.31), v_biome.r * 0.52);
	field = mix(field, stone, rocky);

	float snow_mask = clamp(-extra, 0.0, 1.0);
	if (snow_mask > 0.01) {
		float flat_enough = 1.0 - smoothstep(0.22, 0.54, steep);
		float snow_t = clamp(smoothstep(0.08, 0.72, snow_mask + broken * 0.22) * (0.28 + 0.72 * flat_enough), 0.0, 1.0);
		field = mix(field, vec3(0.88, 0.92, 0.96), snow_t);
	}

	float coast = 1.0 - smoothstep(45.0, 95.0, v_coast_extra.x);
	float shore = (1.0 - smoothstep(-1.5, mix(6.5, 36.0, coast), UV.y + broken * 5.0)) * (1.0 - smoothstep(0.95, 4.0, y));
	field = mix(field, mix(vec3(0.46, 0.39, 0.29), vec3(0.68, 0.58, 0.42), coast), shore);

	ALBEDO = field * (0.89 + 0.19 * land.r + 0.078 * broken);
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}
