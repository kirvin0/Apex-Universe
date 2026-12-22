// Compact crown profiles for the second tree tier and shadow pass.
// Capture bounds, pivot, rotation, wind and switch distance match the model.
// Crossed profiles at road distances. Reuse the aerial quad for the skyline.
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
varying vec3 light_field;
varying vec2 coverage;

#include "res://scripts/roam/canopy.gdshaderinc"
#include "res://scripts/roam/anchoring.gdshaderinc"
#include "res://scripts/roam/sway.gdshaderinc"
void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	vec3 pivot=MODEL_MATRIX[3].xyz;
	float d=distance(pivot.xz,focus);
	float seed=fract(dot(pivot.xz,vec2(.1271,.3173)));
	float change=crown_mix(d,limits.x,seed);
	float side=UV2.x;
	int species=clamp(int(round(COLOR.a*7.)),0,7);
	// Same visibility flag as Forest.FINE_LEAVES. Reflections shade a
	// much smaller aperture than the driver's viewport.
	bool mirror=(uint(CAMERA_VISIBLE_LAYERS)&131072u)==0u;
	float reach=limits.y*(.84+.16*seed);
	float start=mirror?1.:change;
	bool visible_here=start>0. && d<reach;
	vec3 point=pivot;
	vec2 box=extent[species];
	// Only show the horizontal view when the eye is ABOVE the crown.
	// Otherwise its flat underside reads as a rectangular shelf from the road.
	bool overhead=side>1.5 && d<680.;
	bool remote=side<-.5 || (side>1.5 && !overhead);
	float skyline=smoothstep(710.+seed*55.,935.,d);
	float cap=1.;
	if(overhead){
		float elevation=CAMERA_POSITION_WORLD.y-pivot.y-.65*box.y*MODEL_MATRIX[1].y;
		cap=smoothstep(.12,.40,elevation/max(d,.01))*(1.-smoothstep(530.,680.,d));
	}
	float outer=1.-smoothstep(.91*reach,reach,d);
	coverage=(remote?vec2(0.,skyline):vec2(skyline,cap))*start*outer;
	if(visible_here && coverage.y>coverage.x){
		if(remote){
			// Use a stable side per tree. No quarter-turn or 16% size step
			// when the camera crosses a diagonal or a plot changes mesh.
			side=step(.5,seed);
			vec2 sight=CAMERA_POSITION_WORLD.xz-pivot.xz;
			vec2 right=normalize(vec2(-sight.y,sight.x)+vec2(.0001));
			point+=MODEL_MATRIX[1].xyz*mix(-.77,box.y,UV.y);
			point.xz+=right*((2.*UV.x-1.)*box.x*length(MODEL_MATRIX[0].xz));
		} else {
			vec3 coord=VERTEX;
			// The two baked views share the same stem. The old .21 radius
			// bow shifted it sideways by up to 1.4 metres during the swap.
			if(!overhead)coord.xz*=side<.5?vec2(1.,.12):vec2(.12,1.);
			coord.xz*=box.x;
			coord.y=overhead?coord.y*box.y:mix(-.77,box.y,coord.y);
			point=(MODEL_MATRIX*vec4(coord,1.)).xyz;
		}
		float h=max(0.,point.y-pivot.y);
		point.xz+=bole_offset(pivot,h,seed,d,breeze_time);
		point.y+=root_drop(pivot,mirror);
		float k=float(species);
		vec2 base=overhead ? vec2(k*256.,1024.) : vec2(mod(k,4.)*512.+side*256.,floor(k*.25)*512.);
		UV=(base+vec2(4.)+UV*vec2(248.,overhead?248.:504.))*(1./2048.);
		world_n=remote?normalize(vec3(.43*seed,.853,seed-.42)):normalize(MODEL_NORMAL_MATRIX*NORMAL);
		float sun=d<475. ? mix(textureLod(history_map,pivot.xz*grid_uv.z+grid_uv.xy,0.).g,.43,smoothstep(360.,475.,d)):.43;
		light_field=vec3((1.-sun*.326*(1.-clamp(h*.102,0.,1.)))*(.901+.12*seed),d,seed);
	} else {
		light_field=vec3(0.);
		world_n=vec3(0.,1.,0.);
	}
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(point,1.);
}

void fragment(){
	vec4 ink=canopy_sample(profile,UV,OUTPUT_IS_SRGB?-.45:.04);
	float rank=needle_rank(FRAGCOORD.xy);
	if(rank<coverage.x || rank>=coverage.y)discard;
	float limit=mix(.433,.303,smoothstep(130.,713.,light_field.y))-.116*smoothstep(1064.,3049.,light_field.y);
	if(ink.a<limit)discard;
	ink.rgb/=max(.1,ink.a);
	// Captures already contain occlusion. Keep the fine branch response
	// at the seam instead of multiplying an already dark baked base twice.
	float lightness=mix(ink.r*1.54,1.,.22*(1.-smoothstep(80.,290.,light_field.y)));
	vec3 tint=mix(COLOR.rgb,vec3(.35,.25,.164),ink.g*.87)*clamp(lightness,.217,1.43);
	tint=canopy_hue(tint,light_field.z,ink.g);
	float cavities=clamp(.19*(lightness-.9)+.17*ink.b,-.21,.29);
	vec3 n=normalize(world_n+vec3(cavities,.037,cavities*1.72));
	ALBEDO=(OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.18)))*light_field.x;
	BACKLIGHT=leaf_bounce(ALBEDO,ink.b);
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
}
