shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/roam/cladding.gdshaderinc"
#include "res://scripts/roam/contact_shadow.gdshaderinc"
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform vec3 grid_uv;
uniform sampler2D tracks : filter_linear,repeat_enable;
uniform float rut_width;
uniform int grade;
varying vec3 point;
varying vec4 enamel;
void vertex(){
	enamel=vec4(floor(UV2/256.),mod(UV2,256.));
	// The relative stack keeps paint over concrete and rubber over paint.
	// The old 2–7 cm bias is useful on the coarse rings, but can bury a
	// tyre or intersect a low nose when the driver reaches the gate.
	float span=length(VERTEX.xz-shadow_centre.xy);
	VERTEX.y*=mix(.179,1.,smoothstep(8.,51.,span));
	VERTEX.y+=textureLod(relief_map,VERTEX.xz*grid_uv.z+grid_uv.xy,0.).x;
	point=VERTEX;
}
void fragment(){
	int id=int(enamel.w+.5);
	vec3 dye=enamel.rgb/255.;
	float detail=1.-smoothstep(41.,99.,length(VERTEX));
	vec3 shift=texture(folds,point.xz*.205).rgb;
	vec3 crumb=texture(grains,point.xz*.789).rgb;
	float dirt=texture(folds,point.xz*.041).g;
	// Reveal the actual deformed ground and the tread texture underneath
	// the gravel, oil and paint in the working window. The same transform
	// and taper as grid.gdshaderinc prevent repeating a cut across town.
	vec2 away=abs(point.xz-shadow_centre.xy);
	float edge_of_ruts=max(away.x,away.y);
	if(edge_of_ruts<.42*rut_width){
		vec4 relief=textureLod(tracks,(point.xz+.05)/rut_width,0.);
		float nearby=1.-smoothstep(.325,.42,edge_of_ruts/rut_width);
		if(nearby*abs(relief.r)>.001+.0025*crumb.r)discard;
	}
	float ao=contact_shadow(point);
	float rough=.83;
	vec3 n=vec3(0.,1.,0.);
	vec3 ground_n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(ground_n,NORMAL)<0.)ground_n=-ground_n;
	SurfaceFrame f=projection(VERTEX,ground_n,UV);
	vec2 dr=abs(f.du)+abs(f.dv);
	if(id==16 || id==21) {
		vec2 tile=id==16?vec2(3.0,5.9):vec2(4.,4.);
		vec2 m=abs(fract(UV/tile+.5)-.5)*tile;
		float dist=min(m.x,m.y);
		float edge=1.-smoothstep(.007,.018+.54*max(dr.x,dr.y),dist);
		float life=(1.-smoothstep(.031,.158,max(dr.x,dr.y)));
		if(id==21)edge=0.;
		Coating scan=sample_coat(f,UV,id==21?4.:15.,vec2(.396,-.396),vec2(.239,.81));
		vec3 rock=display_albedo(scan.albedo,OUTPUT_IS_SRGB);
		dye*=.64+.26*dirt+.17*shift.r+.18*crumb.g;
		dye*=mix(1.,clamp(.19+dot(rock,vec3(.67,.64,.59)),.48,1.38),.85);
		dye*=1.-edge*life*.47;
		ao*=scan.ambient;
		rough=mix(.85,scan.gloss_loss,.52);
		NORMAL=normalize(ground_n+.85*scan.normal*detail);
	}
	if(id==17){
		float dust=.24*shift.g+.38*crumb.g+.38*dirt;
		dye*=.56+.52*dust+.096*crumb.b;
		dye=mix(dye,vec3(.47,.43,.37),smoothstep(.57,.74,dust));
	}else if(id==18 || id==19 || id==20){
		// Irregular, narrowed contact ribbons. Screen-door wear avoids the
		// parent-wide transparency sort of a single blended asphalt decal.
		float rate=id==18?.285:id==19?.82:.61;
		float depth=abs(UV.x/rate-.5);
		float angle=abs(fract(UV.x*27.)-.5);
		float groove=(1.-smoothstep(.023,.081,dr.x))*(1.-smoothstep(.09,.27,angle));
		if(depth>.34+.21*(shift.b-.27)+.12*(crumb.g-.5))discard;
		if(id==20){
			// Wind-blown fragments of dry shoulder, not continuous stripes.
			float broken=.52*shift.g+.34*crumb.r+.14*dirt;
			if(broken<.44+.27*depth)discard;
			dye*=.68+.54*broken;
		}
		dye*=.86+.21*shift.r+.19*crumb.b;
		if(id==18)dye*=.93+.18*groove+.42*depth+.098*sin(1.37*UV.y+shift.b);
		rough=id==19?.44:.81;
	}else if(id==24){
		float scatter=.27*shift.g+.26*crumb.r+.47*crumb.b;
		if(scatter<.416+.22*abs(UV.x-.55))discard;
		dye*=.767+.39*scatter;
		rough=.88;
	}else if(id==22){
		rough=.18;
		dye*=.83+.28*shift.r;
	}else if(id==23){
		float stripe=fract(UV.y*.93);
		dye*=.61+.84*stripe+.28*shift.g;
	}
	IRRADIANCE=valley_fill(point,n,irradiance_cell(point,length(VERTEX)),0.,0.);
	ALBEDO=(OUTPUT_IS_SRGB?dye:pow(max(vec3(.001),dye),vec3(2.2)))*ao;
	ROUGHNESS=rough;
}
