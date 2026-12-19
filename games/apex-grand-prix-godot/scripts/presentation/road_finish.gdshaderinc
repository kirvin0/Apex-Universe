// Graded aggregate in track metres, shared by the four dry surfaces. The
// shoulder dust and polished rubber are material wear, below paint/live marks.
uniform sampler2D road_grain : filter_linear_mipmap, repeat_enable;
uniform bool use_bump = true;

#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
#include "res://scripts/presentation/circuit_irradiance.gdshaderinc"
// Origin, spacing and wrap policy match the vehicle survey. Interpolate
// incident diffuse light on the actual road grid, not the camera sector.
uniform vec3 road_survey=vec3(0.,1.,0.);
uniform sampler2D road_environment : source_color,filter_linear_mipmap,repeat_disable;
uniform bool reflect_binder=false;
varying vec4 verge_light;

float road_station(float metres){
	float t=(metres-road_survey.x)/road_survey.y;
	return road_survey.z>.5?clamp(t,0.,15.):mod(t,16.);
}

void vertex(){
	verge_light=vec4(0.);
	if(use_venue_light && use_bump){
		verge_light=window_light(normalize(MODEL_NORMAL_MATRIX*NORMAL),road_station(UV.y*6.));
	}
}

// A dry aggregate has a broad lobe. Read only the low frequency portion
// of the two panoramas and stay inside their mip footprints at the seam.
vec3 road_lobe(float sector,vec2 uv,float lod){
	vec2 guard=2.*exp2(ceil(lod))/vec2(textureSize(road_environment,0));
	vec2 tile=vec2(mod(sector,4.),floor(sector*.25));
	vec2 coord=(tile+clamp(uv,guard,vec2(1.)-guard))*.25;
	return textureLod(road_environment,coord,lod).rgb;
}

vec4 binder_response(float station,vec2 datum,float distance_to_line,vec3 surface_n,vec3 eye,mat3 cam_to_world,
		inout vec3 base,inout float micro,inout float spec) {
	vec4 light=vec4(0.);
	if (use_bump) {
		// Polished bitumen reflects the sky in long, broken streaks.
		// Gate by wheel path, braking zone and aggregate to keep dry
		// shoulders matte. Leave the line paint out of the lobe.
		float path_wear=1.-smoothstep(.28,2.52,abs(distance_to_line));
		float worn=path_wear*(.55+.45*datum.g);
		float binder=smoothstep(.53,.95,1.-dot(base,vec3(.98,1.93,.36)));
		float skim=(.29+.71*worn)*(.43+.57*binder);
		micro=max(.42,micro-.23*skim);
		spec=mix(spec,.52,skim);
		base*=1.-.105*skim;
		if(reflect_binder){
			vec3 normal=normalize(surface_n);
			float skim_angle=1.-clamp(dot(normal,eye),0.,1.);
			vec3 ray=cam_to_world*reflect(-eye,normal);
			vec2 uv=vec2(.5+atan(ray.z,ray.x+.000001)/TAU,.5-asin(clamp(ray.y,-1.,1.))/PI);
			float sector=road_station(station);
			float lod=3.45+1.79*micro;
			vec3 a=road_lobe(floor(sector),uv,lod);
			vec3 b=road_lobe(mod(floor(sector)+1.,16.),uv,lod);
			vec3 panorama=mix(a,b,smoothstep(.0,1.,fract(sector)));
			// Remove the capture shoulder gently at these coarse mips.
			vec3 incident=panorama*(.69+.66*panorama);
			light=vec4(incident,skim_angle*(.41+.47*skim));
		}
	}
	return light;
}
#endif

void road_finish(vec2 road, float half_width, float offset, float braking,
		float grazing, bool strip, inout vec3 albedo, inout float roughness,
		inout float specular) {
	// No hard paired skid lines on circuits. Rubber builds up over a broad
	// band around the driving line. Launch lanes have distinct contact paths.
	vec2 streak_uv = road * vec2(.93, .052);
	float grain = texture(road_grain, streak_uv).r;
	float fines = texture(road_grain, road * .37).r;
	float shoulder = smoothstep(half_width - 1.65, half_width, abs(road.x));
	float lane = 1.0 - smoothstep(.44, 2.45, abs(offset) + (grain - .48) * 1.35);
	float worn = lane * mix(.46, 1.0, braking);
	if (strip) {
		float launch = abs(abs(road.x) - 2.6);
		float wheel = 1.0 - smoothstep(.09, .54, abs(launch - .80) + (grain - .48) * .52);
		worn = .27 * (1.0 - smoothstep(.94, 1.63, launch)) + wheel * .69;
	}
	float aggregate = clamp((fines - .5) * 1.55 + (grain - .5) * .95, -.34, .33);
	float polish = clamp(worn * (1.08 - aggregate * 1.5), 0.0, 1.0);
	vec3 dust = mix(vec3(1.0), vec3(1.24, 1.13, .99), shoulder);
	albedo *= dust * (1.0 + aggregate - .34 * polish);
	// A soft, broken reflection at a shallow angle, never a wet mirror.
	roughness = clamp(roughness - .20 * polish + .13 * aggregate, .55, .97);
	specular = mix(specular, .41, polish * grazing);
}
