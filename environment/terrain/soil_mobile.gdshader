shader_type spatial;
render_mode cull_back;
// Lighter mobile soil shader for Low-End Mobile preset.
// Keeps crisp close-up detail, paths, road verge, field variation, slope rock,
// and river shore while cutting dependent texture fetches (6 -> 4 non-dependent)
// and removing per-pixel dFdx/dFdy/fwidth/sin math.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform sampler2D paths : repeat_disable, filter_linear_mipmap;
varying vec3 world;
varying vec3 slope_normal;
varying float v_bank;
varying float v_dist;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope_normal = NORMAL;
	v_bank = abs(world.z + 186.0 - 7.0 * sin(world.x * 0.014) - 3.0 * sin(world.x * 0.031));
	v_dist = length(CAMERA_POSITION_WORLD - world);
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
	float wetness = 1.0 - smoothstep(24.0, 61.0, v_bank + broken * 8.0);

	vec3 green = mix(vec3(0.139, 0.219, 0.114), vec3(0.293, 0.39, 0.181), smoothstep(0.22, 0.75, land.g * 0.4 + patch.r * 0.6));
	vec3 straw = mix(vec3(0.311, 0.311, 0.166), vec3(0.451, 0.384, 0.222), smoothstep(0.29, 0.69, patch.g));
	vec3 soil = mix(vec3(0.239, 0.163, 0.107), vec3(0.43, 0.318, 0.201), tuft.r);
	vec3 turf = mix(green, straw, dry * (1.0 - wetness * 0.69));
	turf *= 1.0 + 0.59 * fleck + 0.31 * (tuft.g - 0.5) + 0.21 * grit;
	vec3 field = mix(turf, soil * (1.0 + 0.52 * grit), bare * 0.79);

	// Road verge gravel margin (UV.x = distance to road in metres)
	float verge = 1.0 - smoothstep(3.1, 5.65, UV.x + broken * 2.0 + fleck * 0.41);
	vec3 dust = mix(vec3(0.308, 0.225, 0.153), vec3(0.508, 0.42, 0.307), tuft.a);
	field = mix(field, dust * (1.0 + 0.48 * grit + 0.23 * broken), verge * 0.9);

	// Winding double-track paths
	vec2 mask_uv = (p - vec2(-192.0, -384.0)) * vec2(1.0 / 384.0, 1.0 / 480.0);
	vec2 track = texture(paths, mask_uv).rg;
	float d = track.x * 4.0 + 0.12 * (tuft.g - 0.5) + 0.05 * grit;
	float width = 1.36 + 0.42 * broken + 0.15 * fleck;
	float path = (1.0 - smoothstep(width - 0.34, width + 0.25, d)) * (1.0 - smoothstep(200.0, 440.0, v_dist));
	float rut = 1.0 - smoothstep(0.062, 0.24, abs(d - 0.61));
	vec3 clay = mix(vec3(0.392, 0.283, 0.182), vec3(0.536, 0.414, 0.277), tuft.g);
	clay *= 1.0 + 0.38 * grit + 0.21 * broken - rut * 0.26;
	float median = (1.0 - smoothstep(0.05, 0.5, d)) * smoothstep(0.32, 0.7, patch.g + 0.19 * fleck);
	field = mix(field, mix(clay, turf, 0.74 * median), path);

	// Slope-based rock
	vec3 n = normalize(slope_normal);
	float steep = 1.0 - max(0.0, n.y);
	float hill = smoothstep(4.0, 21.0, y);
	float rocky = smoothstep(0.058, 0.31, steep + hill * (0.072 + 0.18 * broken) + 0.057 * (tuft.r - 0.5) + 0.025 * fleck);
	float strata = smoothstep(0.31, 0.66, land.r + 0.22 * broken + 0.14 * (tuft.g - 0.5));
	vec3 stone = mix(vec3(0.221, 0.205, 0.188), vec3(0.396, 0.36, 0.309), strata);
	stone *= 1.0 + 0.26 * broken + 0.20 * (tuft.g - 0.5) + 0.15 * grit;
	field = mix(field, stone, rocky * (1.0 - path * 0.86));

	// River shore and wet sand
	float shore = (1.0 - smoothstep(27.7, 33.2, v_bank + broken * 6.0 + (tuft.r - 0.5) * 2.1)) * (1.0 - smoothstep(0.98, 2.75, y));
	float wet = 1.0 - smoothstep(0.085, 0.49, y + fleck * 0.1 + 0.15 * broken);
	vec3 beach = mix(vec3(0.54, 0.457, 0.34), vec3(0.233, 0.185, 0.135), wet);
	beach *= 1.0 + 0.30 * (tuft.g - 0.5) + 0.33 * grit + 0.16 * broken;
	field = mix(field, beach, shore);

	ALBEDO = field * (0.89 + 0.19 * land.r + 0.078 * broken);
	ROUGHNESS = 0.96 - 0.44 * wet * shore;
	SPECULAR = 0.11 + 0.31 * wet * shore;
}
