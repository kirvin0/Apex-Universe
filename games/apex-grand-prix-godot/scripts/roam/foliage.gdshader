shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2DArray pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray micron : filter_linear_mipmap,repeat_enable;
uniform sampler2D needles : filter_linear_mipmap, repeat_disable;
uniform sampler2D history_map : filter_linear_mipmap, repeat_disable;
uniform vec3 grid_uv;
uniform vec2 focus;
uniform sampler2D tracks : filter_linear,repeat_enable;
uniform float rut_width;
uniform vec4 limits;  // full trees, skyline, herbs, cut faces
uniform int grade;
varying vec3 world_p;
varying vec3 world_n;
varying vec4 light_field;

#include "res://scripts/roam/canopy.gdshaderinc"
#include "res://scripts/roam/anchoring.gdshaderinc"
#include "res://scripts/roam/sway.gdshaderinc"
#include "res://scripts/roam/bend.gdshaderinc"
void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	float slot=floor(UV2.x+.0002);
	float socket=(UV2.x-slot)*64.;
	UV2.x=slot;
	vec3 pivot=MODEL_MATRIX[3].xyz;
	float d=distance(pivot.xz,focus);
	float seed=fract(dot(pivot.xz,vec2(.1271,.3173)));
	float swap_range=limits.x*(.85+.15*seed);
	float blade=step(3.5,slot)*(1.-step(4.5,slot))+step(5.5,slot)*(1.-step(6.5,slot));
	bool stone=slot>2.5 && slot<3.5;
	float show=1.;
	if(stone)show=step(d,limits.w*(.82+.18*seed));
	else if(blade>.5)show=1.-smoothstep(limits.z*.68,limits.z,d);
	else {
		// The second layer only carries the fine, internal branches.
		show=(COLOR.a<.5?1.:1.-step(1.,branch_mix(d,seed)))*(1.-step(swap_range*1.072,d));
	}
	if(show<.0001) {
		VERTEX=vec3(0.);
		world_p=pivot;
		world_n=vec3(0.,1.,0.);
		light_field=vec4(0.);
	} else {
		VERTEX.y*=show;
		world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
		world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
		float h=max(0.,world_p.y-pivot.y);
		if(!stone && blade>.5) {
			vec2 sweep=stem_air(pivot,d,h,openness(pivot),breeze_time);
			vec2 bend=sweep*min(.24*h,.26)*h;
			world_p.xz+=bend;
			world_p.y-=min(.44*h,dot(bend,bend)/max(.08,2.*h));
			world_n.xz+=bend*.41;
		} else if(!stone && d<305.) {
			vec2 shift=bole_offset(pivot,h,seed,d,breeze_time);
			// Branch-root extension is zero at the stem; the tips have
			// an additional lag and flutter only when the wind blows.
			if(d<68. && socket>.03){
				if (COLOR.a > .125 && COLOR.a < .875) {
					// Road clearance must taper out before the local wind cutoff.
					float cut = (1.0 - smoothstep(3.2, 5.3, h)) * (1.0 - smoothstep(44., 68., d));
					world_p.xz = mix(world_p.xz, pivot.xz, .82 * cut);
				}
				vec3 lever=VERTEX-vec3(0.,socket,0.);
				float span_m=length(lever);
				float phase=seed*17.+socket*1.67;
				vec2 force=elastic(breeze_at(pivot,.18+.21*seed,breeze_time));
				float spring=(.014+.007*sin(phase+breeze_time*2.7))*min(3.,span_m);
				float tip=slot<.5?smoothstep(.22,1.,1.-fract(UV.y*4.))*.009:0.;
				float turn=tip*sin(phase+span_m*1.72+breeze_time*6.4);
				vec2 deflect=force*(spring+turn)*(1.-smoothstep(25.,68.,d));
				shift+=deflect;
				world_p.y-=dot(deflect,world_p.xz-pivot.xz)*.11;
				world_n.xz+=deflect*1.15;
			}
			world_p.xz+=shift;
		}
		if(blade>.5 && d<15.) world_p=bend_at(world_p,pivot,.0);
		else if(slot<.5 && d<9. && world_p.y<bonnet.z+2.32 && bend_count>0){
			float low=1.-smoothstep(bonnet.z+1.6,bonnet.z+2.32,world_p.y);
			vec3 bud=vec3(world_p.x,bonnet.z,world_p.z);
			world_p=mix(world_p,bend_at(world_p,bud,1.),low);
		}
		if(stone && UV2.y<.6667) {
			// Handfuls of gravel follow the changing bed, including the
			// shoulders. Bury loose chips farther under a loaded tyre.
			if(d<31.) {
				vec4 relief=textureLod(tracks,(world_p.xz+.05)/rut_width,0.);
				vec2 delta=abs(world_p.xz-focus);
				relief*=1.-smoothstep(.325,.42,max(delta.x,delta.y)/rut_width);
				float local_y=world_p.y-pivot.y;
				world_p.y=ground_height(world_p.xz)+relief.r+local_y-.032*relief.g-.019*relief.b;
			}
		} else if(stone)world_p.y+=root_drop(pivot,(uint(CAMERA_VISIBLE_LAYERS)&131072u)==0u);
		vec2 sun=textureLod(history_map,pivot.xz*grid_uv.z+grid_uv.xy,0.).rg;
		float height=clamp(h*(blade>.5?.47:.092),0.,1.);
		light_field=vec4((1.-sun.g*.214*(1.-height))*(1.-sun.x*.237*(1.-height)),height,d,seed);
	}
	// VERTEX already carries the transform. Explicit clip output also makes
	// the depth-only shadow pass follow the same wind as the colour pass.
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(world_p,1.);
}

void fragment() {
	float slot=round(UV2.x);
	vec3 base=COLOR.rgb;
	float h=light_field.y;
	float d=light_field.z;
	float shine=.88;
	vec3 n=world_n;
	float transmission=0.;
	bool tree=slot<2.5 || slot>6.5;
	float presence=1.;
	if(tree){
		float distant=crown_mix(d,limits.x,light_field.w);
		presence=1.-distant;
		if(COLOR.a>.5)presence*=1.-branch_mix(d,light_field.w);
	}
	if(slot>2.5 && slot<3.5) {
		float edge=limits.w*(.82+.18*light_field.w);
		if(needle_rank(FRAGCOORD.xy)<smoothstep(.88*edge,edge,d))discard;
		vec3 facing=abs(n);
		vec2 uv=(facing.y>max(facing.x,facing.z) ? world_p.xz : (facing.x>facing.z?world_p.zy:world_p.xy))*.347;
		vec3 stone=texture(pigment,vec3(uv,7.)).rgb;
		vec2 detail=texture(micron,vec3(uv,7.)).rg*2.-1.;
		n+=.39*vec3(detail.x,detail.y,detail.x*.73);
		vec3 hue=OUTPUT_IS_SRGB?base:pow(base,vec3(2.2));
		base=mix(stone,stone.bgr,.17)*hue*1.47;
		base=mix(base,base*vec3(.69,.86,.54),smoothstep(.59,.83,n.y+detail.y*.32)*.46);
		if(UV2.y<.6667) {
			float tone=dot(base,vec3(.236,.632,.132));
			base=mix(base,tone*vec3(1.,.876,.717),.65)*1.376;
		}
		shine=.75;
	} else if((slot>.5 && slot<2.5) || slot>6.5) {
		// Hold the solid trunk until the matching profile has filled in.
		// Stagger the final handoff along the grain, never cut a tree at once.
		if(presence<.52 && needle_rank(UV*vec2(19.,33.))>presence/.52)discard;
		base=texture(pigment,vec3(UV,8.)).rgb;
		if(slot>1.5 && slot<2.5)base=mix(base,vec3(.72,.708,.64),smoothstep(.12,.49,base.r)*.88);
		if(slot>6.5)base=mix(base,base.grr,.5)*1.24;
		vec2 bark=texture(micron,vec3(UV,8.)).rg*2.-1.;
		n+=vec3(bark.x,bark.y,bark.x*.57)*.37;
	} else {
		if(d<9. && into_cabin(world_p))discard;
		vec4 stamp=canopy_sample(needles,UV,OUTPUT_IS_SRGB?-.15:.14);
		float limit=mix(.444,.247,smoothstep(8.,77.,d));
		if(canopy_cover(stamp,limit,presence,UV*vec2(768.,512.))<.0)discard;
		stamp.rgb/=max(.1,stamp.a);
		float wood=stamp.g;
		float scatter=stamp.b;
		float bright=stamp.r*1.54;
		if(slot>5.5) {
			base=mix(base,vec3(.886,.817,.684),smoothstep(.41,.89,wood));
		} else base=mix(base,vec3(.35,.25,.164),wood*.87);
		if(tree)base=canopy_hue(base,light_field.w,wood);
		base*=clamp(bright,.282,1.39);
		// Lower crowns are occluded; sparse leaf tips carry transmitted sunlight.
		if(!OUTPUT_IS_SRGB)base=pow(base,vec3(2.18));
		transmission=scatter;
	}
	base*=light_field.x*max(.34,UV2.y);
	ALBEDO=base;
	BACKLIGHT=leaf_bounce(base,transmission);
	ROUGHNESS=shine;
	SPECULAR=.107;
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
}
