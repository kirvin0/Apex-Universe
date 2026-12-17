uniform bool moving_window = false;
uniform vec3 track_offset = vec3(0.0);
uniform vec4 cassette_plane = vec4(0.0,1.0,0.0,0.0);
#include "res://scripts/roam/windshield.gdshaderinc"
varying vec3 glass_world;

void vertex() {
	VERTEX += track_offset;
	glass_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (moving_window && dot(cassette_plane, vec4(glass_world, 1.0)) < 0.0) {
		discard;
	}
	vec3 normal = normalize(NORMAL);
	vec3 view = normalize(VIEW);
	if (dot(normal, view) < 0.0) {
		normal = -normal;
	}
	float edge = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	float fresnel = edge * edge * edge * edge * edge;
	// Let the environment and local probes supply the reflected image.
	NORMAL = normal;
	ALBEDO = glass_tint * .12;
	ROUGHNESS = studio ? .065 : .085;
	METALLIC = cabin_view ? .18 : .52;
	SPECULAR = .58;
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-view, normal));
	if (!cabin_view) {
		vec3 scene=reflected_venue(ray, glass_world, .46);
		if(studio) EMISSION=scene*(.69+.38*edge);
		else {
			vec3 linear_scene=OUTPUT_IS_SRGB?pow(max(scene,vec3(.0)),vec3(2.2)):scene;
			RADIANCE=vec4(linear_scene*1.35,1.);
			METALLIC=.82;
			ALBEDO=glass_tint*.73;
			ROUGHNESS=.09+min(.19,.13*length(fwidth(normal)));
		}
	}
	ALPHA = cabin_view ? .014 + .055 * fresnel : tint_strength + .17 + .53 * edge * edge;
	if (!studio) ALPHA=cabin_view?.011+.032*fresnel:clamp(tint_strength+.19+.61*fresnel+.088*edge,0.,.94);
	if (valley_film) {
		vec3 n=mat3(car_inverse)*mat3(INV_VIEW_MATRIX)*normal;
		vec3 p=(car_inverse*vec4(glass_world,1.)).xyz;
		vec2 deposition=film_on(p,n);
		NORMAL=layer_normal(VERTEX,normal,.00083*deposition.y+.00042*deposition.x);
		float catchlight=pow(clamp(1.-dot(NORMAL,view),0.,1.),2.);
		ALBEDO=mix(ALBEDO,vec3(.174,.119,.067),deposition.x);
		ROUGHNESS+=deposition.x*.71;
		METALLIC*=1.-deposition.x;
		EMISSION=EMISSION*(1.-deposition.x)+vec3(.24,.28,.32)*deposition.y*(.67+2.49*catchlight);
		ALPHA=clamp(ALPHA+deposition.x+deposition.y*.59,0.,1.);
	}
}
