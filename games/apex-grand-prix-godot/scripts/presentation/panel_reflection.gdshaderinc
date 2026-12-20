// Transparent resolve on the player's painted facets only. No extra
// camera, frame history, full-screen colour copy on lower quality, or
// effect on garage materials. The opaque lobe is the fallback on a miss.
#include "res://scripts/presentation/display_transfer.gdshaderinc"
#include "res://scripts/presentation/clear_layer.gdshaderinc"
uniform sampler2D opaque_scene : hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D depth_map : hint_depth_texture,filter_nearest,repeat_disable;
uniform vec4 ground_plane;
uniform vec4 finish_profile;
uniform vec4 paint_color : source_color;
uniform int ray_steps=14;
uniform float local_detail=1.;
varying vec3 world_position;
varying float panel;

void vertex(){
	vec4 point=MODEL_MATRIX*vec4(VERTEX,1.);
	world_position=point.xyz;
	panel=dot(point,ground_plane)/max(.1,finish_profile.w);
}

float surface_z(vec2 uv,vec4 inv){
	float v=textureLod(depth_map,uv,0.).x*(1.-CLIP_SPACE_FAR)+CLIP_SPACE_FAR;
	return (inv.x*v+inv.y)/max(1.e-7,inv.z*v+inv.w);
}

// Follow only a ray travelling behind the visible panel. Look for an
// actual front-to-back crossing, then reject discontinuities. A roof
// rack, bonnet or HUD in the foreground cannot reflect the rear bumper.
vec4 first_hit(vec3 origin,vec3 ray,vec2 projection,vec2 origin_uv,vec4 inv){
	float t=.18;
	float low=0.;
	float gap=0.;
	for(int i=0;i<21;i++){
		if(i>=ray_steps||t>47.)break;
		vec3 sample_p=origin+t*ray;
		vec2 uv=origin_uv-projection*sample_p.xy/sample_p.z;
		vec2 span=min(uv,vec2(1.)-uv);
		if(min(span.x,span.y)<.006)break;
		float delta=surface_z(uv,inv)-sample_p.z;
		if(delta>.0){
			if(gap>.025 && delta<.32+(t-low)*1.21) {
				// The refined distance stays inside [low,t]. The blend is
				// zero throughout either excluded interval, even at the edge.
				if(t<=.41 || low>=46.)return vec4(0.);
				float high=t;
				float hit_z=0.;
				for(int j=0;j<4;j++){
					float m=(low+high)*.5;
					vec3 witness=origin+ray*m;
					uv=origin_uv-projection*witness.xy/witness.z;
					hit_z=surface_z(uv,inv);
					delta=hit_z-witness.z;
					if(delta>.0)high=m;
					else low=m;
				}
				float weight=smoothstep(.011,.096,min(span.x,span.y));
				weight*=smoothstep(.41,1.56,low)*(1.-smoothstep(24.,46.,low));
				weight*=1.-smoothstep(.035+.019*low,.18+.064*low,abs(delta));
				weight*=smoothstep(.16,.82,origin.z-hit_z);
				return vec4(uv,low,weight);
			}
			// A foreground silhouette is not a valid hit. Allow the ray
			// to escape the car before testing nearby scenery.
			if(gap>.025)break;
		}
		gap=-delta;
		low=t;
		t=t*(ray_steps>14?1.27:1.41)+.096;
	}
	return vec4(0.);
}

void fragment(){
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<.0)n=-n;
	vec3 up=mat3(VIEW_MATRIX)*ground_plane.xyz;
	n=panel_normal(n,up,smoothstep(.52,1.08,panel),1.-smoothstep(.14,.59,panel),finish_profile.z);
	vec3 r=reflect(-VIEW,n);
	float facing=clamp(dot(n,VIEW),.0,1.);
	float edge=1.-facing;
	float fresnel=.042+.958*edge*edge*edge*edge*edge;
	float variance=length(fwidth(n));
	float visibility=(1.-smoothstep(.10,.43,variance))*smoothstep(.025,.15,facing);
	visibility*=smoothstep(.055,.61,-r.z)*(1.-smoothstep(14.,25.,-VERTEX.z));
	// Owner layer is excluded by the three mirror cameras.
	if(visibility<.008||local_detail<.001||(uint(CAMERA_VISIBLE_LAYERS)&524288u)==0u)discard;
	vec4 inv=vec4(INV_PROJECTION_MATRIX[2].z,INV_PROJECTION_MATRIX[3].z,INV_PROJECTION_MATRIX[2].w,INV_PROJECTION_MATRIX[3].w);
	if(abs(VERTEX.z-surface_z(SCREEN_UV,inv))>.034+.004*abs(VERTEX.z))discard;
	vec4 h=first_hit(VERTEX+n*.024,r,.5*vec2(PROJECTION_MATRIX[0].x,PROJECTION_MATRIX[1].y),vec2(.5)-.5*PROJECTION_MATRIX[2].xy,inv);
	if(h.w<.006)discard;
	// Correct just the indirect specular contribution in scene space.
	// Keep the diffuse substrate, clearcoat sun glint and brake lighting.
	vec2 pixel=vec2(1.,.51)*clamp(.42+h.z*.057,.55,2.)/VIEWPORT_SIZE;
	vec3 c=textureLod(opaque_scene,h.xy,0.).rgb*.5;
	c+=.25*(textureLod(opaque_scene,h.xy+pixel,0.).rgb+textureLod(opaque_scene,h.xy-pixel,0.).rgb);
	vec3 pixel_light=textureLod(opaque_scene,SCREEN_UV,0.).rgb;
	vec3 hit=OUTPUT_IS_SRGB?to_scene(recover_display(c)):c;
	vec3 current=OUTPUT_IS_SRGB?to_scene(recover_display(pixel_light)):pixel_light;
	vec3 world_ray=normalize(mat3(INV_VIEW_MATRIX)*r);
	float blur=mix(.51,1.32,smoothstep(.14,.29,finish_profile.y));
	vec3 distant=reflected_venue(world_ray,world_position,blur);
	float pale=smoothstep(.36,.84,dot(to_scene(paint_color.rgb),vec3(.2126,.7152,.0722)));
	vec3 old_lobe=coating_light(capture_light(distant),dot(n,up),pale);
	vec3 new_lobe=coating_light(from_scene(hit),dot(n,up),pale);
	vec3 tint=base_pigment(paint_color.rgb,fresnel);
	vec3 strength=mix(vec3(.036),tint,finish_profile.x*.79);
	strength=mix(strength,vec3(.87),pow(edge,5.));
	vec3 change=clamp((new_lobe-old_lobe)*strength,-.53*current,.22+.38*current);
	ALBEDO=from_scene(current+change);
	ALPHA=.84*visibility*h.w*local_detail;
}
