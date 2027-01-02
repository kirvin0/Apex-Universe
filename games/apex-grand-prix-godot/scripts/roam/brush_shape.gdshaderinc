uniform vec3 grid_uv;
uniform vec2 focus;
uniform float end_m;
uniform vec4 lod_edges;
uniform vec3 lod_fade;
uniform bool bark=false;
uniform sampler2D sprays : filter_linear_mipmap,repeat_disable;
uniform sampler2D canes : filter_nearest,repeat_disable;
#include "res://scripts/roam/anchoring.gdshaderinc"
#include "res://scripts/roam/sway.gdshaderinc"
#include "res://scripts/roam/bend.gdshaderinc"

varying vec3 world_p;
varying vec3 world_n;
varying vec4 tint;
varying vec4 shoot;
varying vec3 local_state;

// Lower and upper rings are evaluated at the undisturbed axis. Interpolate
// across both the vertical transition and the wrapped final azimuth.
vec2 pressure(vec2 arm,float height,float slot) {
	float sector=fract(atan(arm.y,arm.x)*.15915494)*8.;
	int i=int(sector);
	int row=int(floor(slot*128.));
	ivec2 u=ivec2(i,row);
	ivec2 v=ivec2((i+1)%8,row);
	vec2 bottom=mix(texelFetch(canes,u,0).rg,texelFetch(canes,v,0).rg,fract(sector));
	u.x+=8;
	v.x+=8;
	vec2 top=mix(texelFetch(canes,u,0).rg,texelFetch(canes,v,0).rg,fract(sector));
	return mix(bottom,top,smoothstep(.285,.78,height));
}

void vertex(){
	vec3 root=MODEL_MATRIX[3].xyz;
	vec3 rest=mat3(MODEL_MATRIX)*VERTEX;
	float stature=length(MODEL_MATRIX[1].xyz);
	float h=clamp(VERTEX.y,0.,1.);
	float d=length(focus-root.xz);
	float tag=floor(UV2.x);
	float species=mod(tag,8.);
	float layer=floor(UV2.y);
	float phase=fract(UV2.y);
	float age=INSTANCE_CUSTOM.x;
	float wet=INSTANCE_CUSTOM.y;
	float dust=INSTANCE_CUSTOM.z;
	// Each primitive shares a phase and pigment. The two geometric
	// resolutions use the very same tags for each leaf. Distant sprays
	// pack the atlas column into the phase, so unpack it before ranking.
	// Keep the decision glued to the plant in every view and shadow pass.
	bool show=d<end_m;
	if(stature>=lod_fade.x && d<46.){
		float branch=(layer>1.5 && tag<8.)?fract(phase*5.)/.9:phase;
		float rank=fract(branch*7.13+fract(UV2.x)*5.31+age);
		vec2 edge=lod_edges.xz+lod_edges.yw*stature-lod_fade.yz*rank;
		show=layer<.5?d<edge.x:(layer<1.5?d>=edge.x && d<edge.y:d>=edge.y);
	}
	// All vertices of a leaf, twig or spray agree. Collapse rejected
	// primitives before sampling habitat, wind, pressure and terrain.
	if(!show){
		POSITION=vec4(2.,2.,2.,1.);
	}else{
		float time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
		float sway=species==3.?1.41:(species==4.?.56:.95);
		float lag=.19+age*.22;
		vec3 normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
		vec2 wind=vec2(0.);
		float shelter=openness(root);
		if(d<45.)wind=stem_air(root,d,.4+age,shelter,time);
		if(d>39.){
			vec2 q=root.xz-breeze_frame.xy*time;
			float wave=.94+.23*sin(dot(q,vec2(.033,.056))-time*.28);
			vec2 distant=elastic(breeze_frame.xy)*(breeze_frame.w>.5?1.:wave)*shelter;
			wind=d>=45.?distant:mix(wind,distant,smoothstep(39.,45.,d));
		}
		// The same low-frequency motion in all tiers. Slow branches,
		// independent terminal oscillation, no movement at zero flow.
		vec2 lean=wind*(.036+.022*h)*sway*h;
		if(d<33.) {
			vec2 trail=elastic(breeze_at(root,lag,time));
			lean+=trail*(.019*sin(phase*6.28+time*2.15+h))*h*sway*(1.-smoothstep(17.,33.,d));
		}
		if(INSTANCE_CUSTOM.a>.001 && d<15. && h>.006){
			vec2 push=pressure(rest.xz+vec2(.00003),h,INSTANCE_CUSTOM.a);
			lean+=push*(1.-smoothstep(10.,14.,d))*(.81+.47*h);
			// Wheel path comes only from the actual loaded tyre contacts. Its
			// longer release time remains visible after a reversing body clears.
			vec2 q=(root.xz+.37*rest.xz-press_rect.xy)*press_rect.z;
			if(stature<1.38 && min(q.x,q.y)>.01 && max(q.x,q.y)<.99){
				vec4 bed=textureLod(press_field,q,0.);
				float since=breeze_frame.z-bed.b/max(bed.a,.0001);
				float weight=bed.a*(1.-smoothstep(.72,19.,since))*(1.-smoothstep(.48,1.38,stature));
				lean=mix(lean,bed.rg/max(length(bed.rg),.0001)*1.48,weight);
			}
		}
		// Rotate about the rooted axis instead of lengthening tip chords.
		float amount=min(1.48,length(lean))*smoothstep(.0,.24,h);
		vec3 dir=vec3(lean.x,0.,lean.y)/max(length(lean),.00001);
		float sn=sin(amount),cc=cos(amount)-1.;
		float side=dot(dir,rest);
		vec3 offset=dir*(sn*rest.y+cc*side);
		offset.y=cc*rest.y-sn*side;
		offset.y=max(offset.y,-rest.y*.91);
		float nx=dot(dir,normal);
		vec3 correction=dir*(sn*normal.y+cc*nx);
		correction.y=cc*normal.y-sn*nx;
		world_n=normalize(normal+correction);
		if(!bark && tag<8. && d<19.) {
			float flutter=.097*sin(time*6.2+phase*18.+dot(rest,vec3(13.,6.,.4)))*min(1.8,length(wind));
			flutter*=UV.y*(1.-smoothstep(8.,19.,d));
			offset+=world_n*flutter*.057;
			world_n=normalize(world_n+vec3(flutter,.0,flutter*.68));
		}
		world_p=root+rest+offset;
		if(layer>1.5 && d>span*.72)world_p.y+=root_drop(root,false);
		float end_fade=smoothstep(end_m*.77,end_m-1.,d);
		world_p.y-=stature*1.14*end_fade;
		// Never project a whole plant into the cabin or clear a whole clump
		// when the chase camera briefly passes through an outer branch.
		tint=vec4(tag,age,wet,dust);
		shoot=vec4(fract(UV2.x),h,layer,phase);
		local_state=vec3(d,stature,clamp(length(rest.xz)/stature,.0,.95));
		VERTEX=(VIEW_MATRIX*vec4(world_p,1.)).xyz;
		POSITION=PROJECTION_MATRIX*vec4(VERTEX,1.);
	}
}

void fragment(){
	float d=local_state.x;
	if(d<12. && into_cabin(world_p))discard;
	if(length(world_p-CAMERA_POSITION_WORLD)<.215)discard;
	float sp=round(tint.x);
	float wet=tint.z;
	float dusty=tint.w*(1.-smoothstep(.03,.61,shoot.y));
	// Centroid extrapolation on sub-pixel silhouettes must stay in
	// physical range before the sRGB transfer, even at grazing angles.
	float h=clamp(shoot.y,.0,1.);
	float depth=clamp(h*.77+local_state.z*.61,.0,1.);
	float aa=1.;
	vec3 n=normalize(world_n);
	vec3 c=vec3(.32,.23,.15);
	float shine=.88;
	float trans=.0;
	if(bark || sp>=8.){
		float grain=sin(UV.x*38.+sin(UV.y*24.)*2.);
		float streaks=sin(UV.x*95.+cos(UV.y*71.)*.78);
		c=mix(vec3(.26,.177,.104),vec3(.466,.365,.249),.49+.15*grain+.11*streaks);
		c*=.77+.28*depth;
	} else {
		// Pigment and water, independent of the current sun or exposure.
		c=vec3(.352,.495,.163);
		if(sp==1.)c=vec3(.34,.472,.163);
		if(sp==2.)c=vec3(.424,.518,.15);
		if(sp==3.)c=vec3(.392,.534,.293);
		if(sp==4.)c=vec3(.362,.427,.207);
		if(sp==5.)c=vec3(.543,.487,.265);
		c=mix(c,vec3(.565,.376,.167),smoothstep(.86,.918,shoot.x));
		c*=mix(vec3(.78,.89,.82),vec3(1.235,1.096,.956),tint.y);
		c*=.64+clamp(shoot.x,.0,1.)*.61+h*.192;
		float veins=.0;
		if(shoot.z>1.5){
			vec2 tile=vec2(min(3.,floor(shoot.w*5.)),sp);
			vec2 factor=vec2(.25,.125);
			vec2 atlas=(clamp(UV,vec2(.017),vec2(.983))+tile)*factor;
			// Differentiate inside the tile. The clamped edge and adjacent
			// species must not affect the footprint of a grazing spray.
			vec2 dx=dFdx(UV);
			vec2 dy=dFdy(UV);
			float scale=min(1.,.125*inversesqrt(max(1.e-10,max(dot(dx,dx),dot(dy,dy)))));
			vec4 a=textureGrad(sprays,atlas,dx*factor*scale,dy*factor*scale);
			aa=a.a;
#ifndef BRUSH_COVERAGE
			if(aa<.432)discard;
#endif
			c*=.58+a.r*.72;
			c=mix(c,vec3(.345,.273,.178),smoothstep(.27,.65,a.g));
		} else if(d<14.) {
			vec2 st=clamp(UV,vec2(0.),vec2(1.));
			float side=abs(st.x-.5)*2.;
			float line=abs(fract(st.y*8.-side*(1.53-.47*side))-.5);
			float ridge=sin(39.*st.x+sin(54.*st.y)*.86)*sin(37.*st.y+side*7.);
			float detail=1.-smoothstep(.035,.113,max(fwidth(UV.x),fwidth(UV.y)));
			c*=1.025+.055*ridge*detail;
			c*=mix(vec3(1.,.98,.97),vec3(1.124,1.051,.845),st.y);
			float soft=max(.008,fwidth(UV.x));
			veins=(1.-smoothstep(.0,.043+min(.04,soft),side))*.74+(1.-smoothstep(.0,.089,line))*.279;
			veins*=(1.-smoothstep(4.,13.,d))*detail;
			c=mix(c,c*vec3(1.49,1.33,1.28),veins);
			c*=1.02-.085*side;
		}
		vec3 eye=normalize(CAMERA_POSITION_WORLD-world_p);
		float back=1.-smoothstep(-.16,.16,dot(n,eye));
		c=mix(c,c*vec3(1.12,1.08,1.32),back*(sp==3.?1.:.54));
		n=normalize(n*(1.-2.*back)+eye*(4.*back*(1.-back)));
		shine=.64+.11*back+.08*veins;
		trans=(.20+.41*depth)*(1.-.46*veins);
	}
	c=mix(c,vec3(.497,.393,.272),dusty*.32);
	c*=1.-wet*.154;
	c=clamp(c,vec3(.008),vec3(.94));
	if(!OUTPUT_IS_SRGB)c=pow(c,vec3(2.18));
	ALBEDO=c*(.48+.52*depth);
	AO=.58+.42*depth;
	ROUGHNESS=shine-wet*.247;
	SPECULAR=.158+wet*.196;
	BACKLIGHT=ALBEDO*trans;
	NORMAL=normalize(mat3(VIEW_MATRIX)*n);
#ifdef BRUSH_COVERAGE
	ALPHA=aa;
	ALPHA_SCISSOR_THRESHOLD=.42;
	ALPHA_ANTIALIASING_EDGE=.295;
	ALPHA_TEXTURE_COORDINATE=UV*256.;
#endif
}
