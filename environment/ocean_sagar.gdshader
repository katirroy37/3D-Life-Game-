shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
#include "res://environment/ocean/sagar_waves.gdshaderinc"

// UV.x is metres offshore. Terrain depth testing cuts the moving sheet against the beach.
// Two scrolling lookups from a single packed map, no framebuffer copies or reflection camera.
varying vec2 world_xz;
varying float swell;
varying float near_weight;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_xz = w.xz;
	near_weight = 1.0 - smoothstep(140.0,265.0,distance(w.xz,CAMERA_POSITION_WORLD.xz));
	swell = near_weight > 0.0 ? sea_height(w.xz,UV.x) * near_weight : 0.0;
	VERTEX.y += swell;
}

void fragment() {
	float off = UV.x;
	// Match the generated 4.3% beach shelf. Interpolated height follows the actual triangles.
	float depth = max(0.0,swell + off*(0.043 + 0.016*smoothstep(0.0,120.0,off)));
	vec2 wind = mix(vec2(0.82,0.54), vec2(-0.33,0.94), sea.z);
	vec4 long_wave = texture(surf_detail, world_xz*0.048 + wind*(sea.x*0.042));
	vec4 fine = texture(surf_detail, world_xz.yx*0.185 + vec2(0.029,-0.061)*sea.x);
	vec2 slopes = ((long_wave.rg-0.5)*0.35 + (fine.gr-0.5)*0.24) * sea.y;
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	vec3 up_view = VIEW_MATRIX[1].xyz;
	n *= sign(dot(n,up_view));
	vec3 ripple = mat3(VIEW_MATRIX)*vec3(slopes.x,0.0,slopes.y);
	NORMAL = normalize(mix(up_view,n,0.62) + ripple);
	float grazing = 1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0);
	float fresnel = grazing*grazing*grazing*grazing;
	float silt = smoothstep(0.05,1.45,depth);
	vec3 water = mix(vec3(0.055,0.54,0.53),vec3(0.012,0.32,0.38),silt);
	water = mix(water,vec3(0.009,0.085,0.19),smoothstep(1.1,5.4,depth));
	water *= (0.82 + 0.29*long_wave.b + 0.15*swell);
	vec3 sky = mix(vec3(0.15,0.37,0.56),vec3(0.55,0.73,0.82),grazing);
	water = mix(water,sky,0.06 + 0.54*fresnel);
	water *= mix(vec3(0.35,0.55,0.65), vec3(1.0), sea.w);

	float froth = fine.b*0.55 + long_wave.b*0.45;
	float swash = depth + (froth-0.5)*0.093;
	float edge = 1.0 - smoothstep(0.02,0.11,swash);
	float lip = 1.0 - smoothstep(0.008,0.035,abs(swash-0.028));
	float breaker = smoothstep(0.07,0.27,swell/sea.y + (froth-0.5)*0.37)
		* smoothstep(0.0,6.0,off) * (1.0 - smoothstep(18.0,35.0,off));
	float lace = clamp(0.45*fine.a + 0.20*long_wave.a + smoothstep(0.27,0.7,froth),0.0,1.0);
	float foam = clamp((edge*(0.08 + 0.62*lace) + lip*0.63 + breaker*lace) * near_weight,0.0,1.0);
	foam += (1.0-foam)*smoothstep(0.34,0.57,swell)*lace*0.55;
	ALBEDO = mix(water,vec3(0.78,0.88,0.9)*(0.75+0.25*sea.w),foam);
	EMISSION = vec3(0.14,0.16,0.17) * foam;
	float opacity = 0.23 + 0.75*smoothstep(0.0,1.85,depth);
	float fringe = smoothstep(-0.006,0.019,swash);
	ALPHA = mix(mix(opacity,0.98,fresnel),0.96,foam) * mix(1.0,fringe,near_weight);
	ROUGHNESS = mix(0.19,0.64,foam);
	SPECULAR = mix(0.32,0.065,foam);
}
