shader_type spatial;
render_mode cull_back, specular_disabled;

// Lightweight macro terrain shader for distant TerrainFar_* tiles (>270m).
// Uses only 2 non-dependent texture fetches (no dFdx/dFdy/fwidth/grit/rut).
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
varying vec3 world;
varying vec3 slope_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope_normal = NORMAL;
}

void fragment() {
	vec2 p = world.xz;
	float y = world.y;
	vec4 land = texture(detail, p / 467.0);
	vec4 patch = texture(detail, p / 77.0);
	float broken = patch.g - 0.5;
	float soft = land.r * 0.72 + patch.r * 0.28;
	float dry = smoothstep(0.36, 0.75, soft + 0.18 * broken);
	float bare = smoothstep(0.57, 0.79, 0.52 * land.g + 0.48 * patch.g);
	float bank = abs(p.y + 186.0 - 7.0 * sin(p.x * 0.014) - 3.0 * sin(p.x * 0.031));
	float wetness = 1.0 - smoothstep(24.0, 61.0, bank + broken * 8.0);

	vec3 green = mix(vec3(0.139, 0.219, 0.114), vec3(0.293, 0.39, 0.181), smoothstep(0.22, 0.75, land.g * 0.4 + patch.r * 0.6));
	vec3 straw = mix(vec3(0.311, 0.311, 0.166), vec3(0.451, 0.384, 0.222), smoothstep(0.29, 0.69, patch.g));
	vec3 soil = mix(vec3(0.239, 0.163, 0.107), vec3(0.43, 0.318, 0.201), patch.r);
	vec3 turf = mix(green, straw, dry * (1.0 - wetness * 0.69));
	vec3 field = mix(turf, soil, bare * 0.79);

	float verge = 1.0 - smoothstep(3.1, 5.65, UV.x + broken * 2.0);
	vec3 dust = mix(vec3(0.308, 0.225, 0.153), vec3(0.508, 0.42, 0.307), patch.a);
	field = mix(field, dust * (1.0 + 0.23 * broken), verge * 0.9);

	vec3 n = normalize(slope_normal);
	float steep = 1.0 - max(0.0, n.y);
	float hill = smoothstep(4.0, 21.0, y);
	float rocky = smoothstep(0.058, 0.31, steep + hill * (0.072 + 0.18 * broken));
	vec3 stone = mix(vec3(0.221, 0.205, 0.188), vec3(0.396, 0.36, 0.309), smoothstep(0.31, 0.66, land.r + 0.2 * broken));
	stone *= 1.0 + 0.26 * broken;
	field = mix(field, stone, rocky);

	float shore = 1.0 - smoothstep(27.7, 33.2, bank + broken * 6.0);
	shore *= 1.0 - smoothstep(0.98, 2.75, y);
	vec3 beach = mix(vec3(0.54, 0.457, 0.34), vec3(0.233, 0.185, 0.135), 1.0 - smoothstep(0.085, 0.49, y + 0.15 * broken));
	field = mix(field, beach, shore);

	ALBEDO = field * (0.89 + 0.19 * land.r + 0.078 * broken);
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}
