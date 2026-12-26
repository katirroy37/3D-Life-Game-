shader_type spatial;
render_mode cull_back;
#include "res://environment/ocean/sagar_waves.gdshaderinc"
// Seamless 20 km India near/mid terrain shader matching Bihar Village soil_mobile.gdshader.
// Uses only 3 non-dependent texture fetches (same terrain_detail_tex.res) + vertex biome weights.
// UV.x = distance to nearest road (m), UV.y = distance to nearest water shore (m).
// UV2.x = ocean signed distance (m), UV2.y = special regional mask (-1..0 Himalayan snow, 0..0.72 Thar dunes, 0.76..1 Kutch salt).
// COLOR = vec4(himalayas, lush_plains_ne_kerala, arid_rajasthan_deccan, rocky_ghats_central) biome weights.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;

varying vec3 world;
varying vec3 slope_normal;
varying vec4 v_biome;
varying vec2 v_coast_extra;
varying vec2 beach_water;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope_normal = NORMAL;
	v_biome = COLOR;
	v_coast_extra = UV2;
	beach_water = vec2(0.0);
	if (UV2.x < 16.0 && UV2.x > -42.0) {
		// Recent high water marks fade behind the retreating sheet.
		float h = shore_height(world.xz,-UV2.x,sea.x);
		float recent = max(shore_height(world.xz,-UV2.x,sea.x-0.9)-0.025,
			shore_height(world.xz,-UV2.x,sea.x-1.8)-0.065);
		beach_water = sea.y * vec2(h,max(h,recent));
	}
}

void fragment() {
	vec2 p = world.xz;
	float y = world.y;
	vec4 land = texture(detail, p * (1.0 / 467.0));
	vec4 patch = texture(detail, p * (1.0 / 77.0));
	vec4 tuft = texture(detail, p * (1.0 / 5.5));
	float broken = patch.g - 0.5;
	float fleck = tuft.b - 0.5;
	float grit = tuft.a - 0.5;

	float soft = land.r * 0.72 + patch.r * 0.28;
	float dry = smoothstep(0.36, 0.75, soft + 0.18 * broken + 0.14 * (tuft.r - 0.5) + 0.05 * fleck);
	float bare = smoothstep(0.57, 0.79, 0.52 * land.g + 0.48 * patch.g + 0.23 * (tuft.g - 0.5) + 0.08 * grit);
	float shore_dist = UV.y;
	float wetness = 1.0 - smoothstep(0.0, 32.0, shore_dist + broken * 8.0);

	// Base village-matched palette (blends identically with Bihar Village perimeter when v_biome == 0)
	vec3 green = mix(vec3(0.139, 0.219, 0.114), vec3(0.293, 0.39, 0.181), smoothstep(0.22, 0.75, land.g * 0.4 + patch.r * 0.6));
	vec3 straw = mix(vec3(0.311, 0.311, 0.166), vec3(0.451, 0.384, 0.222), smoothstep(0.29, 0.69, patch.g));
	vec3 soil = mix(vec3(0.239, 0.163, 0.107), vec3(0.43, 0.318, 0.201), tuft.r);

	// Regional Indian palette modulation
	float him_w = v_biome.r;
	float lush_w = v_biome.g;
	float arid_w = v_biome.b;
	float wood_w = v_biome.a;

	// Himalayas: deeper alpine conifer green & cool slate earth
	green = mix(green, vec3(0.095, 0.215, 0.105), him_w * 0.62);
	soil = mix(soil, vec3(0.25, 0.24, 0.22), him_w * 0.45);

	// Indo-Gangetic / Bengal Delta / Northeast / Kerala: lush green + checkered farmland plots
	vec2 plot_id = floor(p * (1.0 / 95.0));
	float plot_hash = fract(sin(dot(plot_id, vec2(127.1, 311.7))) * 43758.5453);
	vec3 crop_tint = mix(vec3(0.16, 0.35, 0.11), vec3(0.41, 0.40, 0.14), step(0.64, plot_hash));
	green = mix(green, crop_tint, lush_w * 0.50);

	// Rajasthan / Gujarat / Deccan warm arid plains: ochre savanna grass & terracotta dust
	straw = mix(straw, vec3(0.55, 0.42, 0.23), arid_w * 0.55);
	soil = mix(soil, vec3(0.50, 0.33, 0.19), arid_w * 0.52);

	// Western Ghats & Central Highlands: mossy olive woodland & rich basalt/sandstone soil
	green = mix(green, vec3(0.125, 0.225, 0.118), wood_w * 0.48);
	soil = mix(soil, vec3(0.26, 0.21, 0.16), wood_w * 0.40);

	vec3 turf = mix(green, straw, dry * (1.0 - wetness * 0.69) * (1.0 - lush_w * 0.36));
	turf *= 1.0 + 0.52 * fleck + 0.28 * (tuft.g - 0.5) + 0.18 * grit;
	vec3 field = mix(turf, soil * (1.0 + 0.48 * grit), bare * (0.79 - lush_w * 0.26 + arid_w * 0.15));

	// Rajasthan Thar Desert golden wind-rippled sand dunes & Rann of Kutch salt flats (UV2.y > 0)
	float extra = v_coast_extra.y;
	if (extra > 0.01) {
		float dune_ripple = 0.5 + 0.5 * sin(p.x * 0.085 + p.y * 0.042 + land.r * 5.2);
		vec3 thar_sand = mix(vec3(0.68, 0.53, 0.31), vec3(0.80, 0.66, 0.42), dune_ripple * 0.55 + patch.r * 0.45);
		thar_sand *= 1.0 + 0.20 * (tuft.g - 0.5) + 0.22 * grit;
		float thar_t = smoothstep(0.05, 0.62, extra);
		field = mix(field, thar_sand, thar_t * (1.0 - wetness * 0.7));

		// Rann of Kutch pale white-ivory salt crust (encoded above 0.76)
		float kutch_t = smoothstep(0.76, 0.96, extra);
		vec3 salt_col = mix(vec3(0.76, 0.73, 0.67), vec3(0.87, 0.85, 0.80), patch.r * 0.6 + tuft.a * 0.4);
		field = mix(field, salt_col, kutch_t);
	}

	// Road verge gravel margin (UV.x = distance to road in metres)
	float verge = 1.0 - smoothstep(3.2, 6.2, UV.x + broken * 1.8 + fleck * 0.38);
	vec3 dust = mix(vec3(0.308, 0.225, 0.153), vec3(0.508, 0.42, 0.307), tuft.a);
	field = mix(field, dust * (1.0 + 0.44 * grit + 0.21 * broken), verge * 0.88);

	// Slope-based sandstone, basalt & Himalayan alpine granite rock
	vec3 n = normalize(slope_normal);
	float steep = 1.0 - max(0.0, n.y);
	float hill = smoothstep(10.0, 44.0, y);
	float rock_bias = 0.060 + him_w * 0.085 + wood_w * 0.065;
	float rocky = smoothstep(0.065, 0.30, steep + hill * (rock_bias + 0.16 * broken) + 0.05 * (tuft.r - 0.5));
	float strata = smoothstep(0.31, 0.66, land.r + 0.22 * broken + 0.14 * (tuft.g - 0.5));
	vec3 stone = mix(vec3(0.221, 0.205, 0.188), vec3(0.41, 0.365, 0.305), strata);
	stone = mix(stone, vec3(0.28, 0.29, 0.31), him_w * 0.52);
	stone *= 1.0 + 0.24 * broken + 0.18 * (tuft.g - 0.5) + 0.14 * grit;
	field = mix(field, stone, rocky * (1.0 - verge * 0.85));

	// Himalayan snow & alpine glaciers on high peaks (UV2.y < 0)
	float snow_mask = clamp(-extra, 0.0, 1.0);
	float snow_t = 0.0;
	if (snow_mask > 0.01) {
		float flat_enough = 1.0 - smoothstep(0.22, 0.54, steep);
		snow_t = clamp(smoothstep(0.08, 0.72, snow_mask + broken * 0.22) * (0.28 + 0.72 * flat_enough) * (1.0 - verge * 0.85), 0.0, 1.0);
		vec3 snow_col = mix(vec3(0.80, 0.85, 0.91), vec3(0.94, 0.96, 0.99), 0.5 + 0.35 * land.r + 0.15 * tuft.r);
		field = mix(field, snow_col, snow_t);
	}

	// River, lake, canal & coastal ocean golden sandy beach + reflective wet surf edge
	float is_coast = 1.0 - smoothstep(45.0, 95.0, v_coast_extra.x);
	float beach_w = mix(6.5, 36.0, is_coast);
	float beach_h = mix(2.75, 4.4, is_coast);
	float shore = (1.0 - smoothstep(-2.0, beach_w, shore_dist + broken * 6.0 + (tuft.r - 0.5) * 2.0)) * (1.0 - smoothstep(1.2, beach_h, y));
	float wet = 1.0 - smoothstep(0.10, 0.76, y + fleck * 0.1 + 0.16 * broken);
	float caustic = 0.0;
	if (v_coast_extra.x < 10.0 && v_coast_extra.x > -36.0) {
		float damp = smoothstep(-0.07,0.03,beach_water.y-y + fleck*0.035);
		wet = mix(wet,0.34 + 0.66*damp,smoothstep(-2.0,0.0,v_coast_extra.x));
		float depth = beach_water.x-y;
		float light = smoothstep(0.015,0.18,depth)*(1.0-smoothstep(0.55,1.6,depth));
		vec2 drift = vec2(sea.x*0.038,sea.x*0.017);
		float net = texture(surf_detail,p*0.118 + drift + tuft.rg*0.019).a;
		float net2 = texture(surf_detail,p.yx*0.141 - drift).a;
		caustic = light * sea.w * (net*0.44 + net2*0.26 + net*net2*0.6);
	}
	vec3 dry_sand = mix(vec3(0.54, 0.457, 0.34), vec3(0.75, 0.65, 0.46), is_coast * 0.72);
	vec3 beach = mix(dry_sand, vec3(0.24, 0.19, 0.135), wet);
	beach *= 1.0 + 0.28 * (tuft.g - 0.5) + 0.30 * grit + 0.15 * broken;
	field = mix(field, beach, shore);
	field += vec3(0.44,0.66,0.61)*caustic;

	ALBEDO = field * (0.89 + 0.19 * land.r + 0.078 * broken);
	ROUGHNESS = clamp(0.96 - 0.44 * wet * shore - 0.28 * snow_t, 0.35, 0.98);
	SPECULAR = 0.11 + 0.32 * wet * shore + 0.14 * snow_t;
}
