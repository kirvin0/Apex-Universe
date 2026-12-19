uniform bool moving_window = false;
uniform vec3 track_offset = vec3(0.0);
uniform vec4 cassette_plane = vec4(0.0,1.0,0.0,0.0);
#include "res://scripts/roam/windshield.gdshaderinc"
varying vec3 glass_world;
varying vec3 grime_point;
varying vec3 grime_normal;

void vertex() {
	// Film rides with the actual pane, even while the side glass slides.
	grime_point=deposit_frame(VERTEX,1.);
	grime_normal=normalize(deposit_frame(NORMAL,0.));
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
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
			// A clear dielectric seen at a grazing angle reflects a wider
			// range of brightness. Intervening dirt is applied below.
			float sky=dot(linear_scene,vec3(.2126,.7152,.0722));
			float energy=mix(1.05,1.8,smoothstep(.08,.84,sky));
			RADIANCE=vec4(linear_scene*energy/(1.+.18*sky),1.);
#else
			RADIANCE=vec4(linear_scene*1.35,1.);
#endif
			METALLIC=.82;
			ALBEDO=glass_tint*.73;
			ROUGHNESS=.09+min(.19,.13*length(fwidth(normal)));
		}
	}
	ALPHA = cabin_view ? .014 + .055 * fresnel : tint_strength + .17 + .53 * edge * edge;
	if (!studio) ALPHA=cabin_view?.011+.032*fresnel:clamp(tint_strength+.19+.61*fresnel+.088*edge,0.,.94);
	if (valley_film) {
		vec2 deposition=film_on(grime_point,normalize(grime_normal));
		NORMAL=layer_normal(VERTEX,normal,.00083*deposition.y+.00042*deposition.x);
		float catchlight=pow(clamp(1.-dot(NORMAL,view),0.,1.),2.);
		ALBEDO=mix(ALBEDO,vec3(.174,.119,.067),deposition.x);
		ROUGHNESS+=deposition.x*.71;
		METALLIC*=1.-deposition.x;
		EMISSION=EMISSION*(1.-deposition.x)+vec3(.24,.28,.32)*deposition.y*(.67+2.49*catchlight);
		ALPHA=clamp(ALPHA+deposition.x+deposition.y*.59,0.,1.);
	}
}
