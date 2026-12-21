shader_type sky;

// ---------------------------------------------------------------------------
// Village sky: blue gradient, warm horizon scattering, crisp sun disc + halo.
// The sun is driven by the scene's DirectionalLight3D (LIGHT0_*).
// ---------------------------------------------------------------------------

group_uniforms sky_gradient;
uniform vec3 zenith_color : source_color = vec3(0.075, 0.26, 0.62);
uniform vec3 mid_color : source_color = vec3(0.20, 0.47, 0.86);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.84, 0.97);
uniform float mid_height : hint_range(0.02, 0.8) = 0.20;
uniform float zenith_height : hint_range(0.1, 1.0) = 0.72;

group_uniforms sun;
uniform vec3 sun_core_color : source_color = vec3(1.0, 0.97, 0.88);
uniform vec3 sun_color : source_color = vec3(1.0, 0.84, 0.58);
uniform float sun_radius : hint_range(0.2, 8.0) = 1.9;
uniform float sun_softness : hint_range(0.05, 3.0) = 0.55;
uniform float sun_energy : hint_range(0.0, 16.0) = 5.0;
uniform float halo_inner_radius : hint_range(0.1, 12.0) = 1.6;
uniform float halo_outer_radius : hint_range(1.0, 60.0) = 13.0;
uniform float halo_energy : hint_range(0.0, 4.0) = 0.85;
uniform float horizon_glow_energy : hint_range(0.0, 3.0) = 0.6;
uniform float glow_azimuth_power : hint_range(0.5, 8.0) = 2.5;

group_uniforms ground;
uniform vec3 ground_color : source_color = vec3(0.38, 0.44, 0.36);
uniform vec3 ground_horizon_color : source_color = vec3(0.70, 0.80, 0.80);

group_uniforms clouds;
uniform sampler2D cloud_noise : repeat_enable, filter_linear;
uniform float cloud_threshold : hint_range(0.35,0.85) = 0.625;
uniform vec2 wind = vec2(0.0045, 0.0012);
uniform float cloud_start : hint_range(0.05,0.5) = 0.15;

float noise_at(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(cloud_noise, (i + f + 0.5) * (1.0 / 256.0), 0.0).r;
}

float cloud_density(vec2 p) {
	mat2 turn = mat2(vec2(1.65, 1.3), vec2(-1.3, 1.65));
	float field = 0.0;
	float weight = 0.51;
	for (int i = 0; i < 5; i++) {
		field += noise_at(p) * weight;
		p = turn * p + vec2(14.3, 3.7);
		weight *= 0.5;
	}
	return field;
}

float cloud_density_fast(vec2 p) {
	mat2 turn = mat2(vec2(1.65, 1.3), vec2(-1.3, 1.65));
	float field = 0.0;
	float weight = 0.51;
	for (int i = 0; i < 3; i++) {
		field += noise_at(p) * weight;
		p = turn * p + vec2(14.3, 3.7);
		weight *= 0.5;
	}
	return field;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = dir.y;

	// Vertical gradient: horizon -> mid -> zenith.
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, mid_height, h));
	col = mix(col, zenith_color, smoothstep(mid_height * 0.6, zenith_height, h));

	// Below the horizon (mostly hidden by terrain): muted ground gradient.
	if (h < 0.0) {
		vec3 g = mix(ground_horizon_color, ground_color, smoothstep(0.0, 0.35, -h));
		g = mix(horizon_color, g, smoothstep(0.0, 0.06, -h));
		col = g;
	}

	// Sun direction comes from the first DirectionalLight3D.
	float has_sun = step(0.0001, dot(LIGHT0_DIRECTION, LIGHT0_DIRECTION));
	vec3 sun_dir = normalize(mix(vec3(0.0, 1.0, 0.0), LIGHT0_DIRECTION, has_sun));
	float cos_a = clamp(dot(dir, sun_dir), -1.0, 1.0);
	float ang = degrees(acos(cos_a));

	// Warm scattering band along the horizon around the sun's azimuth.
	vec2 dh = normalize(dir.xz + vec2(0.00001));
	vec2 sh = normalize(sun_dir.xz + vec2(0.00001));
	float az = clamp(dot(dh, sh) * 0.5 + 0.5, 0.0, 1.0);
	float horizon_band = exp(-max(h, 0.0) * 5.5) * smoothstep(-0.08, 0.02, h);
	float warm = pow(az, glow_azimuth_power * 2.0) * horizon_band * has_sun;
	col = mix(col, sun_color * 1.15, warm * 0.55);
	col += sun_color * warm * horizon_glow_energy * 0.35;

	// Soft double halo around the sun.
	float inner = exp(-ang / halo_inner_radius);
	float outer = exp(-ang / halo_outer_radius);
	col += sun_color * (inner * halo_energy + outer * halo_energy * 0.30) * has_sun;

	// Crisp sun disc with a slightly softer limb.
	float disc = 1.0 - smoothstep(sun_radius - sun_softness, sun_radius, ang);
	col = mix(col, sun_core_color * sun_energy, disc * has_sun);

	// Keep the horizon clear. Project the wind onto a distant sky layer.
	if (!AT_CUBEMAP_PASS && h > cloud_start) {
		vec2 p = dir.xz / (h + .08) * 1.38 + vec2(3.6, 6.7) - wind * TIME;
		// Small variations break up the edges without changing the large shapes.
		vec2 curl = vec2(noise_at(p * 5.1), noise_at(p * 5.1 + 19.3)) - .5;
		p += curl * .068;
		float density = cloud_density(p);
		float cover = smoothstep(cloud_threshold - .055, cloud_threshold + .115, density);
		if (cover > .001) {
			float facing = cloud_density_fast(p + sun_dir.xz * .105);
			float lit = clamp(.73 + 2.3 * (density - facing) - 1.15 * (density - cloud_threshold), 0., 1.);
			vec3 tint = mix(vec3(.57,.65,.76), vec3(1.,.986,.96), lit);
			tint += sun_color * .17 * pow(max(0., cos_a), 12.);
			float altitude = smoothstep(cloud_start, cloud_start + .22, h);
			col = mix(col, tint, cover * .93 * altitude);
		}
	}
	COLOR = col;
}

