shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Grain stays in the coordinate system of its own panel, including moving parts.
uniform vec3 dye : source_color;
uniform float grain;
uniform float shine;
uniform int style;
varying vec3 rest;
varying vec3 norm;

float hash(vec3 p) {
	p=fract(p*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

float noise3(vec3 p) {
	vec3 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	vec3 x=vec3(1.,0.,0.),y=x.zxy,z=x.yzx;
	return mix(mix(mix(hash(i),hash(i+x),f.x),mix(hash(i+y),hash(i+y+x),f.x),f.y),
		mix(mix(hash(i+z),hash(i+z+x),f.x),mix(hash(i+y+z),hash(i+x+y+z),f.x),f.y),f.z);
}

void vertex(){
	rest=VERTEX;
	norm=NORMAL;
}

void fragment(){
	vec3 p=rest*1000.;
	vec3 n=abs(norm);
	vec2 uv=(n.y>n.x&&n.y>n.z)?p.xz:((n.x>n.z)?p.zy:p.xy);
	float px=max(length(dFdx(p)),length(dFdy(p)));
	float micro=1.-smoothstep(.72,2.4,px);
	float cloud=noise3(p*.053)-.5;
	float f=0.;
	float tone=1.;
	float bump=.16;
	float rough=grain;
	float sheen=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	float cavity=1.;
	float metal=shine;
	CLEARCOAT=0.;
	CLEARCOAT_ROUGHNESS=.35;
	if(style==5 || style==8){
		// Drawn nickel and bead-blasted bronze. Filter individual tool marks at distance.
		float along=style==5?p.x+.07*p.z:p.y+.07*p.z;
		float line=noise3(vec3(along*1.72,p.z*.13,p.y*.182))-.5;
		f=line*micro*.62+cloud*.23;
		tone+=f*.38;
		bump=.064;
		rough+=f*.14;
	} else if(style==1){
		// Open-pore, green-stained wood. The cathedrals run across the fascia.
		float warp=4.2*sin(uv.x*.018+uv.y*.019)+1.4*cloud+2.*sin(uv.x*.006);
		float y=uv.y+warp;
		float coarse=noise3(vec3(uv.x*.007,y*.31,p.z*.012))-.5;
		float pores=noise3(vec3(uv.x*.031,y*1.52,0.))-.5;
		f=coarse+.39*pores*micro;
		tone+=.44*coarse+.19*pores*micro+.11*cloud;
		cavity*=1.-.52*smoothstep(.803,.844,rest.y);
		bump=.045;
		rough+=.09*f;
		CLEARCOAT=.30;
		CLEARCOAT_ROUGHNESS=.25;
	} else if(style==6){
		// Recessed anodised dial with the shadow of the bezel baked in local space.
		float r=length(p.xy);
		f=(noise3(p*.88)-.5)*micro;
		tone=.93+.15*f+.11*cloud;
		cavity=1.-.79*smoothstep(61.,85.,r);
		tone*=cavity;
		bump=.025;
	} else {
		float low=noise3(p*.47+cloud);
		float high=noise3(p*1.55);
		float valleys=smoothstep(.185,.36,low);
		f=((valleys-.74)*.58+(high-.5)*.62)*micro;
		tone+=.165*cloud+.40*f;
		if(style==2||style==4){
			float span=style==2?4.35:2.05;
			vec2 h=uv/span;
			h.x+=.5*mod(floor(h.y),2.);
			float fade=1.-smoothstep(.27,.72,px/span);
			float r=length(fract(h)-.5);
			float hole=(1.-smoothstep(.112,.182,r))*fade;
			f+=.20*fade*(1.-smoothstep(.18,.254,r))-.96*hole;
			cavity=1.-hole*.98;
			tone*=cavity;
			rough+=.21*hole;
		}
		if(style==3||style==4){
			// Suede and acoustic cloth retain soft grazing highlights.
			f=(high-.5)*micro;
			tone=.88+.48*cloud+.32*f+.40*sheen;
			tone*=cavity;
			bump=.075;
		}
		rough+=.08*cloud-.12*f;
	}
	vec2 gradient=vec2(dFdx(f),-dFdy(f));
	NORMAL=normalize(NORMAL+vec3(gradient,0.)*bump);
	ALBEDO=dye*max(.02,tone);
	float bounce=.035+.14*clamp(dot(NORMAL,normalize(vec3(.30,.75,.49))),0.,1.);
	EMISSION=ALBEDO*(vec3(1.,.839,.73)*(bounce+.062*metal)+.068*sheen);
	SPECULAR=style==6?.12:(style==3?.17:.31);
	AO=cavity;
	AO_LIGHT_AFFECT=.52;
	ROUGHNESS=clamp(rough,.12,.98);
	METALLIC=metal;
}
