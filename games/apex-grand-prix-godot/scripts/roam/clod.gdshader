shader_type spatial;
render_mode cull_back, specular_schlick_ggx, skip_vertex_transform;
uniform float sim_clock = 1.;
uniform sampler3D eddies : filter_linear, repeat_enable;
varying vec3 skin_pos;
varying flat vec3 mineral;
varying flat float soaked;

void vertex() {
	float t=max(.0,sim_clock-MODEL_MATRIX[0].x);
	float life=max(.025,MODEL_MATRIX[1].y);
	float width=MODEL_MATRIX[2].z;
	vec3 centre=MODEL_MATRIX[3].xyz;
	vec3 v=INSTANCE_CUSTOM.xyz;
	float grade=INSTANCE_CUSTOM.w;
	float piece=UV.x;
	float seed=fract(float(INSTANCE_ID)*.618034+.149*MODEL_MATRIX[0].x);
	float second=fract(seed*7.31+piece*.417);
	float soft=clamp(COLOR.a,.0,1.);
	float fracture=step(.5,piece);
	// A lump of sticky soil is torn at the contact patch. The freshly
	// exposed interior breaks into chips and quickly loses its momentum.
	float separate=fracture*smoothstep(.03,.31,t);
	vec3 eject=vec3(sin(29.33*second),second*.91-.34,cos(29.33*second));
	v+=eject*separate*(.78+.98*seed);
	float drag=.55+.82*fracture+.396*second;
	float distance_m=(1.-exp(-drag*t))/drag;
	float height=.467*width+v.y*t-4.905*t*t;
	centre.xz+=v.xz*distance_m;
	centre.y+=grade*distance_m+max(-width,height);
	if(MODEL_MATRIX[1].z>.0) {
		float dt=clamp(sim_clock-MODEL_MATRIX[1].z,.0,.064);
		vec3 ballistic=vec3(MODEL_MATRIX[0].yz,MODEL_MATRIX[1].x);
		centre=MODEL_MATRIX[3].xyz+ballistic*dt+eject*separate*.031;
		centre.y=max(centre.y,MODEL_MATRIX[2].x+.45*width);
		height=.02;
	}
	float alive=1.-smoothstep(.85,1.,t/life);
	alive*=smoothstep(-1.3*width,.21*width,height);
	float size=.51*width*mix(1.,.165+.226*second,fracture);
	alive*=smoothstep(.16,.83,distance(centre,CAMERA_POSITION_WORLD));
	// Non-axisymmetric breakup is attached to the rotating clump.
	vec3 p=VERTEX;
	float edge=sin(5.*p.y+17.*second)*cos(3.*p.x+4.*p.z-13.*second);
	float crust=textureLod(eddies,p*.391+second*6.71,.0).r-.5;
	p*=vec3(1.15+.48*second,.64+.48*seed,.77+.38*second)*(.947+.162*edge+.463*crust);
	p.x+=.37*p.y*p.z-.32*p.y;
	p.z+=.28*p.y*p.y;
	skin_pos=p*.321+vec3(3.819,1.94,.415)*second;
	float spin=27.*second+t*(15.+33.*second);
	float pitch=spin*(.358+.47*seed);
	vec2 a=vec2(cos(spin),sin(spin));
	vec2 b=vec2(cos(pitch),sin(pitch));
	p.xy=mat2(a,vec2(-a.y,a.x))*p.xy;
	p.xz=mat2(b,vec2(-b.y,b.x))*p.xz;
	p.yz=mat2(a,vec2(-a.y,a.x))*p.yz;
	VERTEX=(VIEW_MATRIX*vec4(centre+p*size*alive,1.)).xyz;
	NORMAL=mat3(VIEW_MATRIX)*normalize(p+vec3(.0001));
	mineral=COLOR.rgb;
	soaked=soft;
}

void fragment() {
	vec3 crust=vec3(texture(eddies,skin_pos*1.643).r,texture(eddies,skin_pos*.66-.73).r,
		texture(eddies,skin_pos*2.381+.874).r);
	vec3 face=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(face,NORMAL)<.0)face=-face;
	NORMAL=normalize(mix(face,NORMAL,.754)+.286*(crust-.5));
	ALBEDO=mineral*(.57+.674*crust.x+.32*crust.y)*(1.-.41*soaked);
	ROUGHNESS=mix(.836,.439,soaked)+.296*(crust.y-.5);
	SPECULAR=.136+.109*soaked;
}
