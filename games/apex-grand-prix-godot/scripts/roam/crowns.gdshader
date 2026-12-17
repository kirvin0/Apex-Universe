// Compact crown profiles for the second tree tier and shadow pass.
// Capture bounds, pivot, rotation, wind and switch distance match the model.
// No view-facing billboards. The third profile covers elevated viewpoints.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D profile : filter_linear_mipmap,repeat_disable;
uniform vec2 extent[8];
uniform vec2 focus;
uniform vec4 limits;
uniform int grade;
uniform sampler2D history_map : filter_linear_mipmap, repeat_disable;
uniform vec3 grid_uv;
varying vec3 world_n;
varying vec4 light_field;

#include "res://scripts/roam/canopy.gdshaderinc"
#include "res://scripts/roam/anchoring.gdshaderinc"
void vertex(){
	vec3 pivot=MODEL_MATRIX[3].xyz;
	float d=distance(pivot.xz,focus);
	float seed=fract(dot(pivot.xz,vec2(.1271,.3173)));
	float swap_range=limits.x*(.78+.22*seed);
	float side=UV2.x;
	int species=clamp(int(round(COLOR.a*7.)),0,7);
	// Same visibility flag as Forest.FINE_LEAVES. Reflections shade a
	// much smaller aperture than the driver's viewport.
	bool mirror=(uint(CAMERA_VISIBLE_LAYERS)&131072u)==0u;
	bool visible_here=(mirror || d>=swap_range*.845) && d<limits.y*(.84+.16*seed);
	vec3 point=pivot;
	vec2 box=extent[species];
	bool overhead=side>1.5;
	bool remote=side<-.5;
	if(visible_here && (!overhead || abs(CAMERA_POSITION_WORLD.y-pivot.y-box.y*.48)>.132*d)){
		vec3 coord=VERTEX;
		if(remote){
			vec2 direction=normalize(CAMERA_POSITION_WORLD.xz-pivot.xz+vec2(.0001));
			side=abs(dot(direction,normalize(MODEL_MATRIX[0].xz)))>.707?1.:0.;
			coord.xz=vec2(1.-side,side)*coord.x*1.162;
			if(side>.5)coord.z=-coord.z;
		}
		coord.xz*=box.x;
		coord.y=overhead?coord.y*box.y:mix(-.77,box.y,coord.y);
		point=(MODEL_MATRIX*vec4(coord,1.)).xyz;
		float h=max(0.,point.y-pivot.y);
		if(grade>=1 && d<260.){
			float gust=sin(dot(pivot.xz,vec2(.036,.058))+TIME*1.68);
			float flutter=sin(h*2.7+TIME*4.54+seed*28.1);
			point.xz+=vec2(.6,.81)*(gust+.39*flutter+.72)*clamp(h*h*.0036,0.,1.4)*.036*(1.-smoothstep(74.,260.,d));
		}
		point.y+=root_drop(pivot,mirror);
		float k=float(species);
		vec2 base=overhead ? vec2(k*256.,1024.) : vec2(mod(k,4.)*512.+side*256.,floor(k*.25)*512.);
		UV=(base+vec2(4.)+UV*vec2(248.,overhead?248.:504.))*(1./2048.);
		world_n=remote?normalize(vec3(.43*seed,.853,seed-.42)):normalize(MODEL_NORMAL_MATRIX*NORMAL);
		float sun=d<475. ? textureLod(history_map,pivot.xz*grid_uv.z+grid_uv.xy,0.).g:.43;
		light_field=vec4((1.-sun*.326*(1.-clamp(h*.102,0.,1.)))*(.901+.12*seed),d,seed,mirror?0.:1.);
	} else {
		light_field=vec4(0.);
		world_n=vec3(0.,1.,0.);
	}
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(point,1.);
}

void fragment(){
	if(light_field.w>.5 && light_field.y<limits.x*1.073){
		float change=crown_mix(light_field.y,limits.x,light_field.z);
		if(needle_rank(FRAGCOORD.xy)>=change)discard;
	}
	vec4 ink=texture(profile,UV,-.45);
	float limit=mix(.433,.303,smoothstep(130.,713.,light_field.y))-.116*smoothstep(1064.,3049.,light_field.y);
	if(ink.a<limit)discard;
	ink.rgb/=max(.1,ink.a);
	float lightness=ink.r*1.54;
	vec3 tint=mix(COLOR.rgb,vec3(.35,.25,.164),ink.g*.87)*clamp(lightness,.217,1.43);
	tint=canopy_hue(tint,light_field.z,ink.g);
	float cavities=clamp(.19*(lightness-.9)+.17*ink.b,-.21,.29);
	vec3 n=normalize(world_n+vec3(cavities,.037,cavities*1.72));
	ALBEDO=(OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.18)))*light_field.x;
	EMISSION=leaf_bounce(ALBEDO,n,normalize(-INV_VIEW_MATRIX[2].xyz),ink.b,light_field.x);
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
}
