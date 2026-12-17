shader_type spatial;
render_mode blend_mix, cull_disabled, shadows_disabled;

uniform vec3 glass_tint : source_color = vec3(.69, .79, .84);
uniform float tint_strength : hint_range(0.0, 0.35) = .09;
uniform bool cabin_view = false;
#include "res://scripts/presentation/vehicle_reflection.gdshaderinc"
#include "res://scripts/presentation/cockpit_window.gdshaderinc"
