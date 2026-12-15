shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://scripts/presentation/vehicle_reflection.gdshaderinc"

uniform bool convex;
varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV - 0.5;
	vec3 normal = normalize(NORMAL + (convex ? 0.23 : 0.012) * (uv.x * TANGENT + uv.y * BINORMAL));
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normal));
	vec3 room = reflected_venue(ray, world_position, 0.7);
	// The garage capture ends at the orbit opening behind the car. Project
	// the service doors onto that wall, with parallax from the real eye.
	float distance_to_wall = (world_position.z + 6.8) / max(-ray.z, 0.02);
	vec2 p = world_position.xy + ray.xy * distance_to_wall;
	float seam = abs(fract((p.x + .21 - .14 * p.y) / 3.2) - .5) * 3.2;
	float bay = smoothstep(.1, 1.8, p.y) * (1.0 - smoothstep(2.4,4.0,p.y));
	vec3 wall = mix(vec3(.026,.034,.049), vec3(.24,.278,.325), bay);
	wall *= .47 + .53 * smoothstep(.03,1.12,seam);
	wall *= .37 + .63 * smoothstep(.043,.112,seam);
	float strip = abs(seam - .173);
	wall += vec3(.48,.62,.75) * (1.0 - smoothstep(.01,.055,strip) + .36 * exp(-strip * 8.0)) * bay;
	float rear = smoothstep(.26,.64,-ray.z) * smoothstep(-1.0,0.2,p.y);
	vec3 reflected = mix(room, wall + .18 * room, rear);
	float silver = 1.0 - .28 * smoothstep(.415,.5,max(abs(uv.x),abs(uv.y)));
	ALBEDO = reflected * vec3(.90,.96,1.0) * silver;
}
