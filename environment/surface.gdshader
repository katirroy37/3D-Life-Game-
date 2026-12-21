shader_type spatial;
render_mode cull_disabled;
uniform vec4 base_color : source_color = vec4(0.25, 0.3, 0.17, 1.0);
uniform float texture_scale = 1.0;
uniform float variation = 0.18;
uniform float material_roughness = 0.9;
uniform bool grass_wind = false;
varying vec3 world_position;

float hash(vec2 p) {
    vec3 p3=fract(vec3(p.x,p.y,p.x)*.1031);
    p3+=dot(p3,p3.yzx+33.33);
    return fract((p3.x+p3.y)*p3.z);
}
float noise2(vec2 p) {
    vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i), hash(i+vec2(1.0,0.0)), f.x), mix(hash(i+vec2(0.0,1.0)), hash(i+vec2(1.0)), f.x), f.y);
}
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
    if (grass_wind) {
        // Gentle stationary micro-shimmer without drifting hillside roots
        float amount = clamp(fract(abs(VERTEX.y) * 3.0), 0.0, 0.25);
        VERTEX.x += sin(TIME * 1.4 + world_position.x * 1.7 + world_position.z * 0.8) * amount * 0.03;
    }
}
void fragment() {
    vec2 p=world_position.xz*texture_scale;
    float n=noise2(p)*.7+noise2(p*3.3)*.3;
    ALBEDO=base_color.rgb*(1.0+(n-.5)*variation*2.0);
    ROUGHNESS=material_roughness;
}
