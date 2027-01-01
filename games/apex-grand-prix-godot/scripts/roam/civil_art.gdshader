shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/civil_light.gdshaderinc"

uniform sampler2D typography : source_color, repeat_disable, filter_linear_mipmap;
varying flat int material_id;
varying vec3 local;
varying flat vec3 glow;
varying flat float grime;
varying flat vec3 base_tint;
varying flat vec2 gloss;

void vertex() {
	int part=int(UV.x+.5);
	int plate=int(finish.w);
	int bits=int(motion.z);
	float d=length(MODEL_MATRIX[3].xyz-CAMERA_POSITION_WORLD);
	float dust=fract(float(plate%923)*.168);
	grime=dust*dust;
	local=VERTEX;
	material_id=part;
	glow=vec3(0.);
	base_tint=COLOR.rgb;
	gloss=vec2(.58,.035);
	if (UV.y>.01) {
		vec3 axle=vec3(UV2.x,UV.y,UV2.y);
		VERTEX-=axle;
		VERTEX.yz=rotate_pair(VERTEX.yz,-motion.x);
		NORMAL.yz=rotate_pair(NORMAL.yz,-motion.x);
		if (axle.z<0.) {
			VERTEX.xz=rotate_pair(VERTEX.xz,motion.y);
			NORMAL.xz=rotate_pair(NORMAL.xz,motion.y);
		}
		VERTEX+=axle;
	} else {
		suspension(VERTEX,NORMAL,spring.xy);
		if (part==RACK && plate%3==0) VERTEX=vec3(0.,.78,0.);
		// Localised creases stay fixed on the same side after the impact.
		if (motion.w>.001 && part==PAINT) {
			float side=plate%2==0?1.:-1.;
			float dent=smoothstep(.35,.8,side*local.x)*(1.-smoothstep(.72,1.4,local.y));
			VERTEX.x-=side*motion.w*dent*(.046+.036*sin(local.z*13.+local.y*6.));
		}
	}
	if (part==PAINT) {
		base_tint*=finish.rgb;
		gloss=vec2(.225+.16*grime,.371);
	} else if (part==ALLOY || part==METAL || part==RACK) {
		if (part==ALLOY) base_tint*=plate%4==0?.22:plate%4==1?.56:1.;
		gloss=vec2(.285,.7);
	} else if (part==RUBBER) {
		gloss=vec2(.76,.025);
	} else if (part==SCREEN) {
		gloss=vec2(.168,.364);
	} else if (part==CLOTH) {
		base_tint=plate%3==0?vec3(.39,.182,.101):plate%3==1?vec3(.153,.32,.38):COLOR.rgb;
	} else if (part==BELT) {
		base_tint=plate%4==0?vec3(.082,.22,.314):plate%4==1?vec3(.92,.208,.073):
			plate%4==2?vec3(.046,.204,.128):vec3(.512,.13,.048);
	} else if ((part>=HEAD && part<=MARKER) || part==RUNNING || part==HIGH_STOP) {
		bool light=(bits&8)!=0;
		bool brake=(bits&1)!=0;
		gloss=vec2(.225,.216);
		if (part==TURN || part==MARKER) {
			bool lit=(bits & (local.x<0.?2:4))!=0;
			base_tint=vec3(.48,.119,.012);
			if (lit || part==MARKER) glow=vec3(1.,.276,.006)*(lit?5.8:light?1.19:.41);
		} else if (part==HEAD || part==REVERSE || (part==RUNNING && local.z<0.)) {
			bool lit=part==REVERSE?(bits&16)!=0:light;
			base_tint=vec3(.54,.629,.65);
			glow=vec3(1.,.939,.802)*(lit?3.9:part==RUNNING?.43:.026);
		} else {
			base_tint=vec3(.468,.008,.005);
			glow=vec3(1.,.015,.007)*(part==RUNNING?(light?.7:.115):
				brake?4.85:part==HIGH_STOP?.023:light?.633:.16);
		}
		// Lenses retain energy on the low-resolution mirror viewports.
		// Enlarge the active luminous area only; never cull by LOD or view.
		if (max(glow.r,glow.g)>1.5 && abs(NORMAL.z)>.78) {
			float support=smoothstep(18.,138.,d)*.164;
			VERTEX.y+=(UV2.y-.5)*-support;
			VERTEX.x+=sign(local.z)*(UV2.x-.5)*support*.53;
			VERTEX.z+=sign(local.z)*support*(part==TURN?.082:.04);
		}
	}
}
vec3 registration(vec2 xy,int number) {
	float strip=xy.x*8.;
	int column=min(int(strip),7);
	int digit=column<2?10+column:number/int(round(pow(10.,float(7-column))))%10;
	vec2 glyph=vec2((float(digit)+fract(strip))*.0625,.8+.075*xy.y);
	vec3 ink=textureLod(typography,glyph,0.).rgb;
	if (column<2) ink=mix(vec3(.84,.9,.98),vec3(.023,.096,.27),ink.r);
	float fade=smoothstep(.018,.089,fwidth(xy.x));
	return mix(ink,vec3(.54,.55,.48),fade);
}
uniform float presence = 1.;
void fragment() {
	if (presence<1. && fract(52.982 * fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))))>presence) discard;
	int part=material_id;
	vec3 tint=base_tint;
	float film=0.;
	if (part==PLATE) {
		tint=registration(UV2,int(finish.w));
	} else if (part==BADGE) {
		vec2 chart=vec2(.006+.988*UV2.x,(float(int(finish.w)%4)+.04+.92*UV2.y)*.2);
		tint=texture(typography,chart).rgb;
	} else if (part==PAINT || part==RUBBER) {
		vec2 p=local.zy+local.xy*.73;
		float road=.54+.29*sin(26.*p.x+sin(45.*p.y))+.16*cos(81.*p.y+23.*p.x);
		film=grime*(1.-smoothstep(.14,.89,local.y))*clamp(road,0.,1.);
		tint=mix(tint,vec3(.292,.219,.156),film*.581);
	}
	ALBEDO=OUTPUT_IS_SRGB?tint:pow(max(tint,vec3(0.)),vec3(2.2));
	ROUGHNESS=mix(gloss.x,.76,film);
	METALLIC=gloss.y;
	EMISSION=glow;
}
