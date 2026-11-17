shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;
uniform vec4 glass_tint : source_color = vec4(.22,.32,.38,.25);
uniform float glass_roughness = .12;
uniform float glass_metallic = .05;
uniform vec3 track_offset = vec3(0.0);
uniform vec4 cassette_plane = vec4(0.0,1.0,0.0,0.0);
varying vec3 glass_world;
void vertex() {
    VERTEX += track_offset;
    glass_world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
    if (dot(cassette_plane,vec4(glass_world,1.0)) < 0.0) { discard; }
    ALBEDO = glass_tint.rgb;
    ALPHA = glass_tint.a;
    ROUGHNESS = glass_roughness;
    METALLIC = glass_metallic;
}
