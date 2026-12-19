shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/roam/bore.gdshaderinc"
#include "res://scripts/roam/contact_shadow.gdshaderinc"
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D colour_map : filter_linear_mipmap,repeat_disable,source_color;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform vec3 grid_uv;
uniform int grade;
#include "res://scripts/roam/cladding.gdshaderinc"
varying vec3 point;
varying vec4 enamel;
varying float contact;
void vertex() {
	enamel=vec4(floor(UV2/256.),mod(UV2,256.))/255.;
	point=VERTEX;
	contact=point.y-textureLod(relief_map,point.xz*grid_uv.z+grid_uv.xy,0.).x;
}
void fragment() {
	vec3 colour=enamel.rgb;
	int slot=int(enamel.w*255.+.5);
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec2 xz=abs(wn.y)>.62?point.xz:vec2(abs(wn.x)>.72?point.z:point.x,point.y);
	if(slot==18)xz=UV.yx;
	if(slot==14)xz=vec2(dot(point.xz,vec2(.631,.761)),point.y+point.z*.49);
	SurfaceFrame wall=projection(VERTEX,normalize(NORMAL),xz);
	vec4 bed=texture(folds,xz*.244);
	vec4 grain=texture(grains,xz*.629);
	vec4 veil=texture(folds,xz*vec2(.054,.011));
	float rough=.79;
	float metal=0.;
	float ao=.69+.31*smoothstep(-.4,.85,contact);
	float bloom=0.;
	if(slot==8 && mod(xz.y+xz.x*.58+xz.y*.41,1.37)<.688)colour=vec3(.113,.097,.083);
	if(slot==10){
		rough=.78;
		ao=1.;
		colour*=contact_shadow(point);
		colour*=.70+grain.g*.51-bed.a*.56;
	} else if(slot==11 || slot==15) {
		float joint=abs(fract(xz.x*.246)-.5);
		float seam=(1.-smoothstep(.0,.006+fwidth(joint),joint))*.21;
		float face=abs(fract(xz.y*.73)-.5);
		float form=1.-smoothstep(.0,.009+fwidth(face),face);
		float acid=smoothstep(.02,.377,veil.r)*.219;
		colour*=.54+.34*bed.r+grain.g*.24+acid-seam-form*.095;
		if (slot==15) colour*=.60+.4*pow(.5+.5*cos(UV.y*.631),8.);
	} else if(slot==12) {
		rough=.378+.19*grain.g;
		metal=.49;
		colour*=.837+.29*veil.g;
	} else if(slot==13) {
		bloom=1.48;
		rough=.26;
	} else if(slot==14) {
		// Blend flutes at two real scales into the adjacent scree. Use
		// triplanar projection to retain vertical detail in a steep cut.
		vec3 weight=pow(abs(wn)+vec3(.001),vec3(3.));
		weight/=dot(weight,vec3(1.));
		vec3 local=point/13.71;
		local.y+=local.x*.17-local.z*.057;
		vec3 tone=texture(pigment,vec3(local.zy,7.)).rgb*weight.x;
		tone+=texture(pigment,vec3(local.xz,7.)).rgb*weight.y;
		tone+=texture(pigment,vec3(local.xy,7.)).rgb*weight.z;
		vec3 drift=texture(folds,point.xz*.000811).rgb;
		vec3 macro=texture(folds,point.xz*.002117+vec2(.00033,-.00059)*point.y).rgb;
		vec3 p=local*.051+1.17*(drift.zxy-.5)+.22*(macro.gbr-.5);
		p.xy=mat2(vec2(.803,.596),vec2(-.596,.803))*p.xy;
		p.z+=p.x*.56;
		vec3 face=texture(pigment,vec3(p.zy,7.)).rgb*weight.x;
		face+=texture(pigment,vec3(p.xz,7.)).rgb*weight.y;
		face+=texture(pigment,vec3(p.xy,7.)).rgb*weight.z;
		vec3 reference=vec3(.5176,.4157,.3216);
		colour*=clamp(display_albedo(tone,OUTPUT_IS_SRGB)/reference,vec3(.19),vec3(1.57));
		colour*=clamp(display_albedo(face,OUTPUT_IS_SRGB)/reference,vec3(.59),vec3(1.36));
		colour*=vec3(.66,.673,.711)*(.74+.324*macro.r+.16*veil.g);
		float range=distance(CAMERA_POSITION_WORLD,point);
		float shelf=smoothstep(.36,.92,wn.y);
		float trickle=smoothstep(.46,.79,veil.r*.67+bed.r*.33+(1.-ao)*.23)*(1.-shelf);
		float moss=smoothstep(.51,.68,.41*veil.g+.28*bed.b+.17*grain.r+.2*macro.g+.11*shelf-.13*ao);
		colour*=mix(vec3(1.),vec3(.746,.858,.512),moss);
		colour*=1.-trickle*.26;
		colour+=vec3(.046,.036,.022)*shelf*grain.b;
		rough=.84;
		if (range<123.) {
			// Project each tangent gradient back into the same world frame
			// before blending. Texture V runs downwards in the source scans.
			vec3 pbr=point/5.25;
			vec2 sx=texture(micron,vec3(pbr.zy,7.)).rg*2.-1.;
			vec2 sy=texture(micron,vec3(pbr.xz,7.)).rg*2.-1.;
			vec2 sz=texture(micron,vec3(pbr.xy,7.)).rg*2.-1.;
			vec3 g=weight.x*vec3(0.,-sx.y,sx.x)+weight.y*vec3(sy.x,0.,-sy.y)+weight.z*vec3(sz.x,-sz.y,0.);
			float fade=1.-smoothstep(43.,123.,range);
			NORMAL=normalize(mat3(VIEW_MATRIX)*(wn+(g-wn*dot(wn,g))*.89*fade));
			vec3 rough_map=vec3(texture(occlusion,vec3(pbr.zy,7.)).g,texture(occlusion,vec3(pbr.xz,7.)).g,texture(occlusion,vec3(pbr.xy,7.)).g);
			rough=mix(rough,clamp(.3+.59*dot(weight,rough_map)+.11*moss-.24*trickle,.43,.98),fade);
		}
	}
	float distance_m=distance(CAMERA_POSITION_WORLD,point);
	if ((slot==11||slot==15||slot==12) && distance_m<128.) {
		float local=1.-smoothstep(48.,128.,distance_m);
		bool steel=slot==12;
		Coating m=sample_coat(wall,xz,steel?16.:14.,steel?vec2(.396,-.38):vec2(.312,-.379),vec2(.0));
		vec3 patina=display_albedo(m.albedo,OUTPUT_IS_SRGB);
		float lightness=dot(patina,vec3(.29,.571,.139));
		float develop=local*(steel?.287:.896);
		float detail=clamp(lightness/(steel?.299:.406),.37,1.53);
		colour*=mix(1.,detail*m.ambient,develop);
		colour=mix(colour,colour*mix(vec3(.64,.487,.34),vec3(1.),ao),develop*.329);
		rough=mix(rough,m.gloss_loss,develop*.69);
		NORMAL=normalize(wall.n+develop*.85*m.normal);
	}
	if(slot==19) {
		colour*=.67+.27*grain.g+.13*bed.r+.082*sin(109.*UV.x+bed.g*8.);
		rough=.93;
	}
	if(slot==18) {
		Coating m=sample_coat(wall,xz,8.,vec2(1.34,.83),vec2(.0));
		vec3 bark=display_albedo(m.albedo,OUTPUT_IS_SRGB);
		float crown=smoothstep(-.006,.052,contact+.013*(grain.g-.4));
		colour*=mix(vec3(.39,.425,.432),vec3(.895,.843,.793),crown);
		colour*=clamp(bark/.327,vec3(.34),vec3(1.84))*m.ambient;
		vec3 soil=display_albedo(texture(colour_map,point.xz*grid_uv.z+grid_uv.xy).rgb,OUTPUT_IS_SRGB);
		float buried=1.-smoothstep(.0,.68,crown+.3*(bed.r-.5)+.39*(grain.g-.4));
		colour=mix(colour*(.79+.31*bed.b),soil*(.47+.41*grain.r+.32*bed.r),.794*buried);
		rough=mix(.59,m.gloss_loss,.47+.47*crown);
		NORMAL=normalize(wall.n+.95*m.normal);
		colour*=contact_shadow(point);
	}
	colour*=ao;
	float range_m=distance(CAMERA_POSITION_WORLD,point);
	Bore bay=line_at(point);
	if(slot!=13)colour*=liner_light(bay,range_m);
	float portal=1.-smoothstep(0.,24.,min(bay.ends.x,bay.ends.y));
	IRRADIANCE=valley_fill(point,wn,irradiance_cell(point,range_m),bay.depth,portal);
	float peak=max(colour.r,max(colour.g,colour.b));
	float over=max(peak-.63,0.);
	if(bloom<.001)colour*=1.-over*(1.-1./(1.+1.7*over))/max(.63,peak);
	ALBEDO=OUTPUT_IS_SRGB?colour:pow(colour,vec3(2.2));
	EMISSION=ALBEDO*bloom;
	ROUGHNESS=rough;
	METALLIC=metal;
}
