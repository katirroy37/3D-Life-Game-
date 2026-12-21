shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color = vec3(0.32, 0.24, 0.16);
uniform vec3 accent_color : source_color = vec3(0.24, 0.29, 0.15);
uniform float roughness_val : hint_range(0.2, 1.0) = 0.94;
uniform float specular_val : hint_range(0.0, 0.6) = 0.08;
uniform bool is_water_channel = false;

varying vec3 v_world;
varying vec3 v_color;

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
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_color = COLOR.rgb;
}

void fragment() {
	if (is_water_channel) {
		float ripple = noise2(v_world.xz * 2.8 + vec2(TIME * 0.38, -TIME * 0.15));
		vec3 col = mix(vec3(0.11, 0.24, 0.21), vec3(0.22, 0.36, 0.28), ripple);
		ALBEDO = col;
		ROUGHNESS = 0.22;
		SPECULAR = 0.38;
	} else {
		float n1 = noise2(v_world.xz * 0.45);
		float n2 = noise2(v_world.xz * 3.8);
		vec3 col = mix(base_color, accent_color, smoothstep(0.38, 0.72, n1) * 0.45);
		col *= v_color;
		col *= 0.88 + 0.24 * n2;
		ALBEDO = col;
		ROUGHNESS = roughness_val;
		SPECULAR = specular_val;
	}
}
