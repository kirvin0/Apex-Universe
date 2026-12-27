shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, skip_vertex_transform;
#include "res://scripts/roam/passage.gdshaderinc"
uniform sampler2D needles : filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D clearings : filter_linear,repeat_disable;
uniform sampler2D sediment : filter_nearest,repeat_disable;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform sampler2D tracks : filter_linear,repeat_enable;
uniform sampler2D colour_map : filter_linear_mipmap,repeat_disable,source_color;
uniform sampler2D cover_map : filter_linear_mipmap,repeat_disable;
uniform sampler2D history_map : filter_linear_mipmap,repeat_disable;
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform vec3 grid_uv;
uniform vec2 focus;
uniform sampler2D brush_cover : repeat_disable,filter_linear;
uniform float rut_width;
uniform float pitch;
uniform int flank;
uniform bool tiled=false;
uniform vec2 origins[256];
uniform bool pebble;
varying vec3 tint;
varying vec3 leaf_n;
varying float height_mix;
varying float phase;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
#include "res://scripts/roam/sway.gdshaderinc"
#include "res://scripts/roam/bend.gdshaderinc"
vec3 hash(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.xxy+v.yzz)*v.zyx);
}
void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	// Integer cell identity is fixed in world space. Only the invisible
	// outer row relocates when the sliding grid passes the car.
	ivec2 cell;
	if(tiled){
		int block=INSTANCE_ID/144;
		int local_id=INSTANCE_ID-block*144;
		cell=ivec2(origins[block])+ivec2(local_id%12,local_id/12);
	}else{
		cell=ivec2(INSTANCE_ID%flank,INSTANCE_ID/flank);
	}
	vec2 at=floor(focus/pitch)+vec2(cell)-float(flank/2);
	vec3 r=hash(at);
	vec3 u=hash(at+1174.5);
	vec2 p=(at+r.xy)*pitch;
	float d=distance(p,focus);
	float view_range=float(flank)*pitch*.49;
	float scale=1.-smoothstep(.73,1.,d/view_range);
	vec2 key=grid_uv.xy+p*grid_uv.z;
	// Discard an entire clump before fetching its seven material maps or
	// evaluating wind. Test the actual displaced root's neighbourhood in
	// this view, never the main camera's frustum (mirrors and temporal AA).
	float ground=textureLod(relief_map,key,0.).r;
	vec4 centre=PROJECTION_MATRIX*(VIEW_MATRIX*vec4(p.x,ground,p.y,1.));
	// Includes reed height, slope, tyre displacement, wind and contact bend.
	float span=pebble?1.8:4.5;
	vec2 guard=span*(vec2(1.)+abs(vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1]))+abs(PROJECTION_MATRIX[2].xy));
	vec3 local_vertex=VERTEX;
	VERTEX=vec3(0.);
	POSITION=vec4(-2.,-2.,.0,1.);
	tint=vec3(.0);
	leaf_n=vec3(0.,1.,0.);
	height_mix=.0;
	phase=.0;
	if(cell.x<flank && cell.y<flank && scale>=.001 && all(lessThanEqual(abs(centre.xy),vec2(centre.w)+guard))) {
		vec2 raw=textureLod(sediment,key,0.).rg;
		int kind=int(round(raw.x*255.))%16;
		int back=int(round(raw.x*255.))/16;
		if(u.x<raw.g)kind=back;
		vec4 strand=textureLod(cover_map,key,0.);
		vec4 aging=textureLod(history_map,key,0.);
		float scatter=textureLod(folds,p*.048,1.).r;
		vec3 road=pressure_band(key,(scatter-.53)*.21);
		vec4 habitat_m=textureLod(habitat,(p+2050.)/4096.,0.);
		float sun=1.-aging.g*.091-aging.r*.082;
		float shade=habitat_m.g;
		float wet=habitat_m.r;
		float verge=smoothstep(.81,1.,habitat_m.a);
		float pressed=road.x*(.47+road.y*.87);
		float weed=smoothstep(.35,.68,scatter+u.x*.119);
		float factor=1.;
		float amount=.24+r.z*.16;
		vec2 atlas=vec2(0.);
		float submerged=strand.a*1.275;
		bool litter=pebble && shade>.12 && kind>=4 && kind<=7 && u.z<shade*.96;
		if(pebble) {
			factor=kind==3?.76:kind==4||kind==5?.112:kind==8?.09:kind==9?.031:kind==6?.02:0.;
			amount=(.012+.052*r.z*r.z)*(.49+.84*scatter);
			if(litter){
				factor=.24+.57*shade;
				amount=.04+.094*r.z;
			}
			factor*=max(.02,1.-pressed);
		} else {
			bool reed=(submerged>.027 || ((kind==10 || kind==11) && wet+scatter*.32>.79)) && submerged<.347 && ground>10.9;
			if(kind==6 || kind==7)factor=.94;
			else if(kind==5)factor=.191*weed;
			else if(kind==10 || kind==11)factor=.076*weed;
			else if(kind==4)factor=.057*weed;
			else factor=.0;
			if(reed) {
				factor=.062+smoothstep(.34,.693,scatter+.18*wet)*.57;
				amount=.73+.96*r.z;
				atlas=vec2(1.,1.);
			} else {
				factor*=smoothstep(.04,.77,scatter+.21);
				if(u.z<.48)atlas.x=1.;
				if(u.z>.981 && scatter>.63)atlas=vec2(.0,2.);
				amount*=.16+1.6*smoothstep(.15,.927,scatter+u.y*.18);
				float meadow=1.-.67*shade;
				amount*=(1.-.81*strand.r)*(1.-.55*verge)*(.94+.68*wet)*(.71+.51*meadow);
				factor*=meadow;
				if(ground>158.)amount*=.82;
				if(shade>.43 && u.z<.18)atlas=vec2(0.,1.);
				if(pitch>.9)amount*=1.24;
			}
			if(pitch<.22){
				amount*=.53+.44*u.z;
				factor=max(factor,(kind==6||kind==7)?.86-.3*shade:.0);
			}
			factor*=max(.0,1.-pressed*1.83);
			if(!reed)factor*=1.-.84*textureLod(brush_cover,key,0.).r;
			if(submerged>=.347 || (ground<10.9 && submerged>.014))factor=.0;
		}
		if(factor>=u.y && factor>=.001 && strand.r<=.54 && textureLod(clearings,(p+2048.)/4096.,0.).r<.36) {
			VERTEX=local_vertex;
			float base=ground;
			float ring=1.-smoothstep(.315,.41,d/rut_width);
			vec4 compact=textureLod(tracks,(p+.05)/rut_width,0.);
			base+=compact.r*ring;
			float crush=(.38*compact.g+.68*compact.b)*ring+pressed*.9;
			if(!pebble && d<11. && pitch>=.22){
				// A narrow tread may fall between the vertices of a wide
				// atlas fan. Its footprint also suppresses the crossed card.
				vec2 coord=(p-press_rect.xy)*press_rect.z;
				vec4 mark=textureLod(press_field,coord,0.);
				float age=breeze_frame.z-mark.b/max(.0001,mark.a);
				crush=max(crush,mark.a*(1.-smoothstep(.72,19.,age)));
			}
			float h=amount*scale*(1.-clamp(crush,0.,.97));
			float yaw=(r.x+u.x)*TAU;
			mat2 spin=mat2(vec2(cos(yaw),sin(yaw)),vec2(-sin(yaw),cos(yaw)));
			vec3 soil=textureLod(colour_map,key,.34).rgb;
			vec3 pos=vec3(p.x,base,p.y);
			if(pebble) {
				vec2 profile=litter?(u.x>.51?vec2(1.38,.074):u.x>.29?vec2(.52,.202):vec2(.47,.37)):vec2(1.);
				vec2 off=spin*(VERTEX.xz*profile)*h;
				if(litter)h*=u.x>.29?.256:.78;
				pos+=vec3(off.x,(VERTEX.y-.193)*h*(.41+.36*r.y),off.y);
				leaf_n=normalize(vec3(spin*NORMAL.xz,.76+abs(NORMAL.y)).xzy);
				tint=soil*(.59+u.x*.506);
				if(litter)tint*=mix(vec3(.82,.66,.47),vec3(1.42,1.08,.64),r.y);
				height_mix=VERTEX.y;
			} else {
				height_mix=1.-UV.y;
				vec2 wind=stem_air(vec3(p.x,base,p.y),d,amount,(1.-.59*shade)*(1.+.27*smoothstep(121.,441.,base)),breeze_time);
				float flutter=sin(dot(p,vec2(.554,.93))+breeze_time*4.76);
				float reach=mix(.13,1.,smoothstep(.0,.44,amount));
				vec2 off=spin*VERTEX.xz*(.62+u.x*.66)*min(pitch*1.35,.956)*reach;
				vec2 deflect=wind*(.135+.023*flutter)*height_mix*height_mix*h;
				// Tilt the foot with the bed so that the tips never grow
				// out of a vertical bank or hang in the air downhill.
				float slope=textureLod(relief_map,key+off*grid_uv.z,0.).r-ground;
				base+=clamp(slope,-.42,.42);
				pos=vec3(p.x+off.x,base+VERTEX.y*h-.014,p.y+off.y);
				// Hold each foot on its own patch, including when a single tyre
				// crosses only half of one fan.
				vec3 anchor=vec3(pos.x,base,pos.z);
				pos.xz+=deflect;
				pos.y-=dot(deflect,deflect)/max(.08,2.*h);
				if(d<13.)pos=bend_at(pos,anchor,.0);
				leaf_n=normalize(vec3(.26*spin*NORMAL.xz+deflect*.74,.893).xzy);
				vec3 leaf=mix(vec3(.24,.316,.172),vec3(.552,.47,.252),smoothstep(.344,.815,scatter+.18*u.x));
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
				// colour_map has already been decoded by the sampler. Only convert
				// the dry/wet palette. Squaring the mixture darkens the surveyed
				// soil twice and leaves the stems in the fragment stage uncorrected.
				tint=mix(soil,art_to_scene(leaf),kind==6?.66:.73);
				if(atlas.y>.1)tint=mix(tint,art_to_scene(vec3(.428,.387,.225)),.59);
				vec3 response=(.81+.43*u.x)*mix(vec3(1.),vec3(.78,1.07,.89),clamp(.65*shade+.59*wet,0.,1.));
				tint*=response*response;
#else
				tint=mix(soil,leaf,kind==6?.66:.73)*(.81+.43*u.x);
				if(atlas.y>.1)tint=mix(tint,vec3(.428,.387,.225),.59);
				tint*=mix(vec3(1.),vec3(.78,1.07,.89),clamp(.65*shade+.59*wet,0.,1.));
				if(!OUTPUT_IS_SRGB)tint*=tint;
#endif
				UV=(vec2(2048.,0.)+512.*atlas+vec2(3.)+UV*506.)/vec2(3072.,2048.);
			}
			tint*=clamp(sun+.066,.61,1.);
			if(!pebble && submerged>.013)tint*=.945;
			phase=d;
			VERTEX=(VIEW_MATRIX*vec4(pos,1.)).xyz;
			POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
		}
	}
}
void fragment() {
	vec3 base=tint;
	if(!pebble && pitch>.22) {
		if(phase<5. && into_cabin((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz))discard;
		vec4 data=texture(needles,UV,-.28);
		if(data.a<mix(.393,.186,smoothstep(5.,33.,phase)))discard;
		float shade=data.r*1.33/data.a;
		base=mix(base,art_to_scene(vec3(.533,.458,.297)),.49*smoothstep(.24,.91,data.g/max(.09,data.a)));
		if(UV.y>.51)base=mix(base,art_to_scene(vec3(.982,.859,.649)),smoothstep(.53,.87,data.g));
		base*=clamp(shade,.34,1.264);
	}
	ALBEDO=base*(.488+.722*height_mix);
	if(!pebble){
		float edge=clamp(dot(normalize(-VERTEX),mat3(VIEW_MATRIX)*vec3(.692,.333,.641)),0.,1.);
		BACKLIGHT=base*height_mix*(.26+.23*edge*edge);
	}
	NORMAL=normalize(mat3(VIEW_MATRIX)*leaf_n);
	ROUGHNESS=.88;
	SPECULAR=.13;
}