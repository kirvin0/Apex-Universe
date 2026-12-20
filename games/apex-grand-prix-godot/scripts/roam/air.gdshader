shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// A pre-transparency pass. Preserve native glass, dust, water and the HUD;
// draw only on the main camera, in both GL Compatibility and mobile Metal.
uniform sampler2D opaque_depth : hint_depth_texture, filter_nearest,repeat_disable;
uniform sampler2D solar : filter_linear,repeat_disable;
uniform int grade;
uniform float local_shadows=1.;
uniform float scatter_strength=1.;
uniform vec3 solar_axis=vec3(.690841,.328207,.644220);

void vertex() {
	POSITION=vec4(VERTEX.xy,1.,1.);
}

float sample_depth(vec2 uv,vec4 transform_z) {
	float z=textureLod(opaque_depth,uv,0.).x*(1.-CLIP_SPACE_FAR)+CLIP_SPACE_FAR;
	return (transform_z.x*z+transform_z.y)/max(1.e-7,transform_z.z*z+transform_z.w);
}

float ambient_contact(vec3 p,vec3 n,vec2 uv,vec2 fov,vec2 pixel,vec4 undo,int count) {
	float radius=clamp(-p.z*.162,.183,2.16);
	vec2 view_dir=vec2(.913,.408);
	mat2 golden=mat2(vec2(-.73737,.67549),vec2(-.67549,-.73737));
	vec2 sample_area=radius/(-p.z*2.*fov);
	float occlusion=0.;
	float bias=max(.0031,-p.z*.00093);
	vec2 axis=-p.xy/(p.z*fov);
#if CURRENT_RENDERER == RENDERER_MOBILE
	for(int i=0;i<count;i++){
#else
	for(int i=0;i<16;i++){
		if(i>=count)break;
#endif
		float frac=(float(i)+1.)/float(count);
		vec2 detour=sample_area*(frac*.15+frac*frac*.84)*view_dir;
		view_dir=golden*view_dir;
		detour=round(detour/pixel)*pixel;
		float qz=sample_depth(uv+detour,undo);
		vec3 sample_p=vec3(-(axis+2.*detour)*fov*qz,qz);
		vec3 cut=sample_p-p;
		float r2=dot(cut,cut);
		float hemi=max(.0,(dot(n,cut)-bias)*inversesqrt(max(.0000001,r2))-.041);
		occlusion+=hemi*(1.-smoothstep(.032,1.,r2/(radius*radius)));
	}
	vec2 edge=min(uv,vec2(1.)-uv);
	return min(.54,occlusion*(1.79/float(count)))*smoothstep(.0,.052,min(edge.x,edge.y));
}

// Integrate lit length along the actual sight line. The sun-height field
// was scanned in the same direction as the directional light, including
// the upper silhouettes of the mountains, surveyed buildings and trees.
// The last component carries local haze near wetland and working benches.
vec2 shafts(vec3 camera,vec3 ray,float distance_m,float jitter,int count){
	float length_m=min(172.,distance_m);
	vec2 total=vec2(0.);
	float t0=0.;
	float step_inv=1./float(count);
	for(int i=0;i<24;i++) {
		if(i>=count)break;
		// Stratify toward the vehicle. Stateless jitter has no history to
		// drag through a mirror or a camera cut. Weight by segment length.
		float x=(float(i)+1.)*step_inv;
		float t1=length_m*x*(.57+.43*x);
		float mid=mix(t0,t1,.20+.60*jitter);
		vec3 pos=camera+ray*mid;
		vec4 atlas=textureLod(solar,pos.xz*(1./4096.)+vec2(.5+.5/2048.),0.);
		float ceiling=dot(atlas.rg,vec2(255./32.,65280./32.))-64.;
		float clearance=pos.y-ceiling;
		float hit=smoothstep(-.78,.53,clearance);
		float agl=max(.0,clearance+atlas.b*atlas.b*244.);
		float aerosol=smoothstep(.215,.71,atlas.a);
		float density=(.17+1.58*aerosol)*exp2(-agl*.056);
		float span=(t1-t0)*(1.-smoothstep(122.,172.,mid));
		total+=vec2(hit*density,aerosol*exp2(-agl*.119))*span;
		t0=t1;
	}
	return total;
}

void fragment() {
	vec4 undo=vec4(INV_PROJECTION_MATRIX[2].z,INV_PROJECTION_MATRIX[3].z,INV_PROJECTION_MATRIX[2].w,INV_PROJECTION_MATRIX[3].w);
	vec2 fov=vec2(INV_PROJECTION_MATRIX[0].x,INV_PROJECTION_MATRIX[1].y);
	float vz=sample_depth(SCREEN_UV,undo);
	vec3 p=vec3(-(SCREEN_UV*2.-1.+PROJECTION_MATRIX[2].xy)*fov*vz,vz);
	float d=length(p);
	vec3 ray=mat3(INV_VIEW_MATRIX)*(p/max(.01,d));
	vec3 n=cross(dFdx(p),dFdy(p));
	n*=sign(dot(n,-p))*inversesqrt(max(1.e-16,dot(n,n)));
	float cosine=clamp(dot(ray,solar_axis),-1.,1.);
	float far_weight=smoothstep(23.,148.,d);
	float ao=.0;
	if(d<148. && grade>=2 && local_shadows>.01){
#if CURRENT_RENDERER == RENDERER_MOBILE
		// Choose once per draw. Each fixed count lets Metal fold the
		// golden-angle recurrence and sample fractions at compile time.
		if (grade>=3) {
			ao=ambient_contact(p,n,SCREEN_UV,fov,1./VIEWPORT_SIZE,undo,16);
		} else {
			ao=ambient_contact(p,n,SCREEN_UV,fov,1./VIEWPORT_SIZE,undo,9);
		}
#else
		ao=ambient_contact(p,n,SCREEN_UV,fov,1./VIEWPORT_SIZE,undo,grade>=3?16:9);
#endif
		ao*=local_shadows*(1.-.86*far_weight)*smoothstep(.13,.75,d);
	}
#if CURRENT_RENDERER == RENDERER_MOBILE
	// Circuits bind no scattering volume. With zero incident light both
	// lobes vanish, leaving the same black contact layer and extinction.
	if (scatter_strength<=.01) {
		ALBEDO=vec3(0.);
		ALPHA=1.-exp(-ao*.56);
	} else {
#endif
	float grain=fract(52.982*.9993*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
	vec2 air=vec2(.0);
	if(d>1.3 && scatter_strength>.01) {
		air=shafts(CAMERA_POSITION_WORLD,ray,d,grain,grade>3?24:(grade==3?16:9));
		air*=scatter_strength*smoothstep(1.3,5.,d);
	}
	// Warm in-scatter around the disc, cool diffuse fill in the tree line.
	// Normalised Henyey-Greenstein lobe plus a broad Mie shoulder.
	float g=.69;
	float u=inversesqrt(1.+g*g-2.*g*cosine);
	float phase=.148+.61*(1.-g*g)*u*u*u;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// This blend happens in linear HDR, before Filmic. Integrate the two
	// sources separately: raising a pre-mixed display colour to 2.2 also
	// changes the extinction with every nearby contact shadow.
	float beam=air.x*.00265*phase;
	float mist=air.y*.00043;
	// Soft roll-off keeps the forest visible when looking along the sun.
	// Keep the low, cool wetland veil independent of the solar phase.
	// Bias warm in-scatter toward the forward cone. Keep the floor
	// of shaded air cool between distinct sunlit parts of the ray.
	float light=(.22+.29*smoothstep(.22,.96,cosine))*beam/(1.+3.45*beam);
	float veil=.36*mist/(1.+8.*mist);
	float depth=light+veil+ao*1.15;
	vec3 inscatter=vec3(1.28,.84,.426)*light+vec3(.27,.46,.74)*veil;
	ALBEDO=inscatter/max(.00001,depth);
	ALPHA=1.-exp(-depth);
#else
	// GL filmic has already been applied to the opaque target. Only
	// integrate added light here. Sampling and replacing the target would
	// tone map it twice, crushing shadow detail and clipping highlights.
	float light=min(.62,air.x*.00265*phase);
	float veil=min(.092,air.y*.00043);
	float shade=ao*.56;
	float extinction=1.-exp(-light-veil-shade);
	vec3 sky=vec3(.475,.65,.867);
	vec3 direct=vec3(1.36,1.067,.758);
	vec3 radiance=(direct*light+sky*veil)/(light+veil+shade+.00001);
	ALBEDO=OUTPUT_IS_SRGB?radiance:pow(radiance,vec3(2.2));
	ALPHA=extinction;
#endif
#if CURRENT_RENDERER == RENDERER_MOBILE
	}
#endif
}
