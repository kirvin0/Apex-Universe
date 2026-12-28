shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/roam/cladding.gdshaderinc"

uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
uniform sampler2D grains : filter_linear_mipmap,repeat_enable;
uniform sampler2D relief_map : filter_linear,repeat_disable;
uniform vec3 grid_uv;
uniform int grade;
varying vec3 world_p;
varying vec4 enamel;
varying float height;

void vertex() {
	enamel = vec4(floor(UV2/256.),mod(UV2,256.));
	world_p = VERTEX;
	height = world_p.y-textureLod(relief_map,world_p.xz*grid_uv.z+grid_uv.xy,0.).x;
}

void fragment() {
	vec3 colour=enamel.rgb/255.;
	int id=int(enamel.a+.5);
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float distance_m=length(VERTEX);
	vec2 uv=UV;
	// Physical chart coordinates on straight sheet, uninterrupted bond at piers.
	vec2 plan=vec2(world_p.x+.43*world_p.z,world_p.y);
	vec2 stain_uv=plan*vec2(.302,.046);
	vec3 rain=texture(folds,stain_uv).rgb;
	vec3 wear=texture(folds,(world_p.xz+vec2(-.64,.8)*world_p.y)*.081).rgb;
	vec3 grit=texture(grains,uv*.772+world_p.xz*.011).rgb;
	float local=1.-smoothstep(27.,grade<2?58.:119.,distance_m);
	float age=smoothstep(.43,.75,.49*rain.r+.42*wear.r+.09*grit.b);
	float wet=(1.-smoothstep(.0,.83+rain.b*.49,height))*(1.-abs(wn.y));
	float ao=1.-.41*(1.-smoothstep(.02,.43,height));
	float relief=(grit.g-.5)*.0019;
	float metal=.016, rough=.78, self_lit=0.;
	SurfaceFrame f=projection(VERTEX,normalize(NORMAL),uv);
	vec2 footprint=abs(f.du)+abs(f.dv);
	vec3 scanned=vec3(0.);
	vec3 rust=vec3(.44,.248,.15);

	if(id==11) {
		// 250 x 83 mm module. Filter both the mortar line and the brick-to-
		// brick value variation before either becomes a subpixel feature.
		vec2 repeat=vec2(4.,12.);
		vec2 st=uv*repeat;
		st.x+=.5*mod(floor(st.y),2.);
		vec2 k=floor(st);
		vec2 dist=(.5-abs(fract(st)-.5))/repeat;
		vec2 aa=clamp(footprint*.5,vec2(.0002),vec2(.014));
		vec2 seam=1.-smoothstep(vec2(.005)-aa,vec2(.005)+aa,dist);
		float show=1.-smoothstep(.31,1.12,max(footprint.x*4.,footprint.y*12.));
		float joint=mix(.139,max(seam.x,seam.y),show);
		float fired=fract(52.982*fract(dot(k,vec2(.06711,.005837))));
		colour*=.88+.20*wear.r+.13*grit.g+.34*(fired-.5)*show;
		colour=mix(colour,vec3(.56,.512,.438)*(.74+.38*rain.r),joint*.84);
		colour*=1.-.21*age-.13*wet;
		relief=relief*2.7-.007*joint+.0035*(fired-.5)*show;
		rough=.87;
	} else if(id==1) {
		colour*=.78+.22*wear.r+.16*rain.g+.08*grit.g-.095*age;
		rough=.86-.14*wet;
		relief*=1.6;
	} else if(id==5 || id==9) {
		float axis=id==5?uv.x:uv.y;
		float rate=id==5?4.7:8.6;
		float width=(id==5?footprint.x:footprint.y)*rate;
		float phase=abs(fract(axis*rate)-.5);
		float resolve=1.-smoothstep(.24,.91,width);
		float rib=1.-smoothstep(.097,.181,phase);
		float hem=1.-smoothstep(.003,.052,phase);
		colour*=.953+.14*grit.g-.083*age+(.081-.238*rib-.18*hem)*resolve;
		relief+=.0105*(rib-.54*hem)*resolve;
		metal=.28;
		rough=.39+.21*rain.r;
	} else if(id==7 || id==2 || id==10) {
		if(id==10){
			float t=(uv.y+uv.x*.82)*1.22;
			float band=1.-smoothstep(.04,.77,(footprint.y+footprint.x)*1.22);
			colour=mix(colour,vec3(.111,.129,.125),mix(.49,step(.49,fract(t)),band));
		}
		float chipped=smoothstep(.635,.736,grit.r*.49+rain.r*.22+wear.g*.29);
		float expose=clamp((.36+1.6*age+wet)*chipped*local,0.,1.);
		float zinc=id==2?1.:.0;
		metal=mix(.14+.69*expose,.72,zinc);
		colour=mix(colour,vec3(.41,.44,.44),.41*expose);
		colour=mix(colour,rust,expose*age*.75);
		colour*=.925+.131*grit.b-.059*age;
		rough=.29+.18*grit.r+.16*age+.19*expose;
	} else if(id==4) {
		rough=.23;
		self_lit=1.36;
		ao=1.;
	} else if(id==8) {
		rough=.89;
		colour*=.78+.33*rain.g+.13*grit.b;
		relief*=1.23;
	} else if(id==14) {
		// Exposed end grain. Distances are in metres from the cut centre.
		vec2 heart=uv+vec2(.014,-.017);
		float radius=length(heart)+.009*(rain.g-.5)+.003*grit.b;
		float grain=sin(radius*486.+sin(radius*238.)+.91*grit.r);
		float visible=1.-smoothstep(.002,.012,footprint.x+footprint.y);
		float sapwood=smoothstep(.153,.192,radius);
		colour*=.807+.155*sapwood+.143*grit.r+.139*visible*grain;
		relief+=.0006*visible*grain;
		rough=.8;
	} else if(id==12) {
		// Closed discharge into the header tank. No water added to the
		// map or the tyre simulation. Vertical fall, then the weir.
		vec2 flow=vec2(world_p.x*1.1+world_p.z*.7, world_p.y*1.7);
		if(abs(wn.y)>.6)flow=world_p.zx;
		vec2 wave=texture(folds,flow*.64+vec2(.0,TIME*1.18)).gr;
		colour*=.794+.388*wave.x+.162*wave.y;
		colour=mix(colour,vec3(.693,.744,.668),.6*smoothstep(.57,.823,wave.x));
		rough=.18;
		relief+=wave.y*.011;
	} else if(id==13) {
		// Wound rope or cable.
		float r=1.-smoothstep(.14,.86,max(footprint.x,footprint.y)*57.);
		float twine=sin((uv.y+.52*uv.x)*355.)*r;
		colour*=.82+.16*grit.g+twine*.11;
		relief+=twine*.001;
	} else {
		colour*=.765+.33*grit.g+.12*wear.r;
		rough=.87;
	}
	if(local>.0 && (id==1 || id==2 || id==5 || id==7 || id==8 || id==9)) {
		float slot=id==1?15.:(id==5?17.:(id==8?18.:16.));
		vec2 scale=id==1?vec2(.485,-.485):id==5?vec2(.456,-.53):vec2(.48,-.48);
		Coating m=sample_coat(f,uv,slot,scale,vec2(.079,.33));
		vec3 sample_rgb=display_albedo(m.albedo,OUTPUT_IS_SRGB);
		vec3 ref=id==1?vec3(.463,.420,.357):id==5?vec3(.420,.153,.094):id==8?vec3(.318,.271,.235):vec3(.337,.29,.247);
		float strength=local*(id==1?.91:id==5?.61:id==8?.85:.19);
		float intensity=clamp(dot(sample_rgb/ref,vec3(.45,.44,.11)),.39,1.61);
		colour*=mix(1.,intensity,strength);
		ao*=mix(1.,m.ambient,strength);
		rough=mix(rough,m.gloss_loss,strength*.54);
		scanned=m.normal*(strength*.84);
	}
	float det=dot(dFdx(VERTEX),f.ds);
	vec3 slope=(dFdx(relief)*f.ds+dFdy(relief)*f.dt)*sign(det)/max(abs(det),.0000001);
	NORMAL=normalize(f.n+scanned-clamp(slope,vec3(-.48),vec3(.48))*local);
	wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	IRRADIANCE=valley_fill(world_p,wn,irradiance_cell(world_p,distance_m),0.,0.);
	if(id!=4)colour*=1.-wet*(.067+.14*rain.r);
	colour=clamp(colour,vec3(.009),vec3(.989));
	ALBEDO=OUTPUT_IS_SRGB?colour:pow(colour,vec3(2.2));
	METALLIC=metal;
	ROUGHNESS=clamp(rough,.21,.97);
	AO=ao;
	AO_LIGHT_AFFECT=.16;
	EMISSION=ALBEDO*self_lit;
}
