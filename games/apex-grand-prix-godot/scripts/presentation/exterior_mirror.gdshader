shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://scripts/presentation/vehicle_reflection.gdshaderinc"
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Outside the driver's seat the mirror follows the viewer and the car.
	// Use the local panorama; no extra rear cameras run for garage or rivals.
	vec2 bend = (UV - .5) * vec2(.18,.08);
	vec3 normal = normalize(NORMAL + bend.x * TANGENT + bend.y * BINORMAL);
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normal));
	vec3 scene = reflected_venue(ray, world_position, .45);
	vec2 edge = abs(UV * 2.0 - 1.0);
	float silver = 1.0 - .24 * smoothstep(.87, 1.0, max(edge.x,edge.y));
	ALBEDO = scene * vec3(.90,.96,1.0) * silver;
}
