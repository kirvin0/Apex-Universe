shader_type spatial;
render_mode cull_disabled, world_vertex_coords, depth_draw_never, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/sunlight.gdshaderinc"
#include "res://scripts/roam/skyline.gdshaderinc"
#include "res://scripts/roam/volume_atlas.gdshaderinc"
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D earth_tint : filter_linear_mipmap,repeat_disable;
uniform int grade;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform vec3 grid_uv;
varying vec3 world_p;
varying vec3 tint;
void vertex() {
	tint=vec3(floor(UV2/256.),mod(UV2.x,256.))/255.;
	world_p=VERTEX;
}
void fragment() {
	vec3 v=normalize(VIEW);
	vec3 n=normalize(NORMAL);
	float grazing=1.-abs(dot(v,n));
	float f=.10+.78*pow(grazing,3.);
	vec2 coord=vec2(dot(world_p.xz,vec2(.831,.613)),world_p.y);
	vec3 film=texture(folds,coord*vec2(.52,.037)).rgb;
	float rough=texture(grains,coord*.79).b;
	vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-v,n);
	vec3 sky=pow(min(day_radiance(ray,2.77),vec3(3.43)),vec3(.4545));
	vec3 env=distant_land(world_p,ray,film.r,sky);
	if(ray.y<-.01){
		float h=world_p.y-textureLod(relief_map,world_p.xz*grid_uv.z+grid_uv.xy,0.).x;
		vec2 p=world_p.xz+ray.xz*clamp(h/(-ray.y),0.,69.);
		env=mix(env,textureLod(earth_tint,grid_uv.xy+p*grid_uv.z,2.).rgb*.72,smoothstep(.03,.24,-ray.y));
	}
	if(!OUTPUT_IS_SRGB)env=pow(max(env,vec3(0.)),vec3(2.2));
	if(grade>=2)env=box_environment(world_p,ray,1.74,env,0.);
	float streak=.18*smoothstep(.48,.78,film.g);
	vec3 pigment=OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.2));
	ALBEDO=pigment*(.26+streak);
	EMISSION=min(env,vec3(1.34))*(.36+.57*f);
	ROUGHNESS=.115+.108*rough+streak;
	METALLIC=.37;
	ALPHA=clamp(.27+streak+f*.79,.28,.97);
}
