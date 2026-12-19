shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode unshaded, cull_disabled;
#include "res://scripts/presentation/vehicle_reflection.gdshaderinc"

uniform bool convex;
uniform bool close_view = false;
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
	vec3 reflected = mix(room, art_to_scene(wall) + .18 * room, rear);
	if (close_view) {
		// Blend the pit lights into the grazing reflection of the dark roof.
		float wash = smoothstep(-.30,.42,ray.y);
		float softbox = 1.-smoothstep(.028,.18,abs(.63*uv.x-.24*uv.y+.12+ray.x*.28));
		float shoulder = smoothstep(.16,.29,uv.x-.26*uv.y+ray.x*.27);
		vec3 light = mix(vec3(.15,.16,.18),vec3(.39,.43,.48),wash) + vec3(.051)*softbox;
		light *= 1. - shoulder*(convex ? .14 : .51);
		reflected = mix(reflected, art_to_scene(light), convex ? .53 : .68);
	}
	float silver = 1.0 - .28 * smoothstep(.415,.5,max(abs(uv.x),abs(uv.y)));
	ALBEDO = reflected * vec3(.90,.96,1.0) * silver;
}
