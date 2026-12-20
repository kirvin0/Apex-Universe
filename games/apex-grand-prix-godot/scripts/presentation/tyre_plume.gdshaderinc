// A particle is an advected ellipsoid. Render its projected silhouette and
// integrate the chord seen by this eye, including reflections in the mirrors.
uniform float sim_clock = 1.;
uniform vec4 cabin = vec4(0.);
uniform vec3 nose = vec3(0.,0.,1.);
uniform bool direct_light=true;
#ifdef LOCAL_BEAMS
uniform float daylight_gain=1.;
#endif
uniform vec3 air_velocity = vec3(.783,.0,1.062);
varying flat vec2 clip_heights;
uniform vec3 sun_vector = vec3(.6,.7,.35);
uniform vec3 sun_tint : source_color = vec3(1.);
uniform sampler3D eddies : filter_linear, repeat_enable;
#ifdef SOFT_DEPTH
uniform bool has_solar=false;
uniform sampler2D solar : filter_linear,repeat_disable;
uniform sampler2D scene_z : hint_depth_texture, filter_nearest, repeat_disable;
#endif

varying vec3 cap;
varying flat vec3 eye;
varying flat vec4 tint;
varying flat vec4 flow;
varying flat vec4 sun;
varying flat vec4 turn;
// Both quantities are constant across an entire parcel, for this eye.
varying flat vec4 cabin_eye;
varying flat vec2 sun_phase;

void vertex() {
	float t = max(0.,sim_clock-MODEL_MATRIX[0].x);
	float a = min(1.,t/max(.01,MODEL_MATRIX[1].y));
	float size = MODEL_MATRIX[2].z;
	// Smoke stores the swept tyre path in metres. Dust still uses its
	// original ejection velocity. Neither is the parcel's current motion.
	vec3 span = INSTANCE_CUSTOM.xyz;
	float seed = fract(INSTANCE_CUSTOM.w);
	float dust = step(2.,INSTANCE_CUSTOM.w);
	float skim = mod(floor(INSTANCE_CUSTOM.w),2.);
	// Only predict to the next parcel update. No extra vehicle velocity.
	vec3 transport = vec3(MODEL_MATRIX[0].yz, MODEL_MATRIX[1].x);
	float prediction = clamp(sim_clock-MODEL_MATRIX[1].z,0.,.16);
	vec3 center = MODEL_MATRIX[3].xyz+transport*prediction;
	clip_heights=MODEL_MATRIX[2].xy;
	vec3 tangent = vec3(span.x,span.y*(1.-dust),span.z);
	vec3 axis = dot(tangent.xz,tangent.xz)>.000001 ? normalize(tangent) : vec3(0.,0.,1.);
	vec3 side = normalize(vec3(axis.z,0.,-axis.x));
	mat3 frame = mat3(side,cross(axis,side),axis);
	float wave=dot(center.xz-air_velocity.xz*sim_clock,vec2(.621,.269))+seed*4.;
	float billow=sin(wave+t*(1.34+.87*seed));
	float grow=1.-exp(-2.87*t);
	float w=size*(.108+.495*grow+.492*a);
	float flatten=1.-smoothstep(.0,.79,clip_heights.y-center.y);
	// Adjacent deposits overlap at the contact patch. Their longitudinal
	// stretch decays as entrainment broadens the plume into free billows.
	float stream = (1.-dust)*(1.-smoothstep(.15,.80,t));
	float sweep = length(span)*1.14*stream;
	float extent = sqrt(w*w+sweep*sweep)+dust*.055*length(span.xz)*exp(-4.2*t);
	vec3 radius=vec3(w*(1.+.117*billow+.38*flatten),w*(.78-.13*dust-mix(.095,.27,dust)*skim)*(1.-.56*flatten),extent);
	vec3 origin = INV_VIEW_MATRIX[3].xyz-center;
	eye = (transpose(frame)*origin)/radius;
	float range = max(1.001,length(eye));
	vec3 view = eye/range;
	// Conserve optical mass when a deposit is stretched. A side-on view
	// intersects more segments than a view down the length of the wake.
	float column = mix(1.,length(radius*view)/extent,stream);
	vec3 across = normalize(cross(abs(view.y)<.98 ? vec3(0.,1.,0.) : vec3(0.,0.,1.),view));
	vec3 screen = across*VERTEX.x+cross(view,across)*VERTEX.y;
	// In unit sphere space, the tangent cone meets the front plane at
	// sqrt((D-1)/(D+1)). No corners of the proxy contribute opacity.
#ifdef SOFT_DEPTH
	cap = view + screen*sqrt((range-1.)/(range+1.));
#else
	cap = view/range + screen*sqrt(1.-1./(range*range));
#endif
	float fade=smoothstep(.22,.91,length(origin));
	float growth_loss=1./(1.+1.28*grow*grow+1.62*a*a);
	float life=smoothstep(.0,.049,t+.021)*(1.-smoothstep(.49,1.,a));
	tint=vec4(COLOR.rgb*mix(vec3(1.),sun_tint,.29),COLOR.a*fade*life*growth_loss*1.72*column);
	float rot=(seed-.5)*5.7+(seed-.5)*.81*grow;
	turn = vec4(cos(rot),sin(rot),stream,1.-smoothstep(19.,69.,length(origin)));
	flow = vec4(seed,a,dust,skim);
	sun.xyz = normalize((transpose(frame)*sun_vector)/radius);
	sun.w = pow(max(0.,dot(-normalize(origin),sun_vector)),4.);
	cabin_eye=vec4(0.);
	if (cabin.w>0.) {
		vec3 rel=INV_VIEW_MATRIX[3].xyz-cabin.xyz;
		vec3 right=cross(nose,vec3(0.,1.,0.));
		vec3 local_eye=vec3(dot(rel,right),rel.y-.83,dot(rel,nose));
		if (all(lessThan(abs(local_eye),vec3(cabin.w,.812,1.41)))) {
			cabin_eye=vec4(local_eye,cabin.w);
		}
	}
	float shine=pow(sun.w,1.42);
	sun_phase=vec2(shine,.158+.54*shine+.48*pow(shine,5.));
	VERTEX = (VIEW_MATRIX*vec4(center+frame*(radius*cap)*step(.0001,tint.a),1.)).xyz;
}

void fragment() {
	vec3 ray = cap-eye;
	float ray_length=length(ray);
	vec3 dir = normalize(ray);
	float along = dot(cap,dir);
	vec3 closest = cap-dir*along;
	float h2 = 1.-dot(closest,closest);
	if (h2<=0.) discard;
	float h = sqrt(h2);
	float end = h;
#ifdef SOFT_DEPTH
	// Clip the integrated length against the actual road, tyre or bodywork.
	float z = mix(CLIP_SPACE_FAR,1.,textureLod(scene_z,SCREEN_UV,0.).x);
	vec4 at = INV_PROJECTION_MATRIX*vec4(0.,0.,z,1.);
	float opaque = -at.z/max(.000001,at.w);
	end = min(h,along+ray_length*(opaque/max(.001,-VERTEX.z)-1.));
	if (end<=-h) discard;
#endif
	vec3 world_ray=mat3(INV_VIEW_MATRIX)*VERTEX;
	float first=-h;
	if (cabin_eye.w>0.) {
		vec3 dir_w=normalize(world_ray);
		vec3 right=cross(nose,vec3(0.,1.,0.));
		vec3 wd=vec3(dot(dir_w,right),dir_w.y,dot(dir_w,nose));
		vec3 limits=(vec3(cabin_eye.w,.812,1.41)-sign(wd)*cabin_eye.xyz)/max(abs(wd),vec3(.00001));
		float exit_m=min(limits.x,min(limits.y,limits.z));
		first=max(first,along+ray_length*(exit_m/max(.0001,length(world_ray))-1.));
	}
	if(end<=first)discard;
	float depth=.5*(end-first);
	vec3 matter=INV_VIEW_MATRIX[3].xyz + world_ray*(1.+(end-depth-along)/ray_length);
	float boundary=smoothstep(-.032,.106,matter.y-clip_heights.x)*smoothstep(.0,.22,clip_heights.y-matter.y);
	// A zero boundary has zero opacity for both light models. Reject
	// before sampling the turbulence volume or tracing local lighting.
	if (boundary<=0.) discard;
	vec3 p = closest+dir*(end-depth);
	float seed = flow.x;
	float age = flow.y;
	float dust = flow.z;
	mat2 roll = mat2(turn.xy,vec2(-turn.y,turn.x));
	vec3 q = p;
	q.xy = roll*q.xy;
	// Shear the wake as it rises. The two sides of each lobe roll past
	// each other instead of spinning around a single rigid centre.
	q.x += q.y*q.y*(seed-.5)*1.6;
	q.y -= q.x*(.32*q.z+.17*age);
	q.z += q.y*(.44+.56*flow.w);
	vec3 offset = vec3(4.83,1.76,7.17)*seed + vec3(.076,-.155,.10)*age;
	vec3 uv = q*vec3(.238,.222,.29)+offset;
	float large = textureLod(eddies,uv,0.).r-.51;
	float fine = textureLod(eddies,q*.63-offset+vec3(large*.31,age*.18,large*.12),0.).r-.51;
	float field = large*1.62+fine*.86*turn.w;
	float shade = .0;
#ifdef SOFT_DEPTH
	vec3 illumination = sun.xyz;
	illumination.xy = roll*illumination.xy;
	float facing = textureLod(eddies,uv + illumination*.066,0.).r-.51;
	// A second, wind-advected field is shared between neighbouring volumes.
	// Its coordinates are in track space, continuous even where trails cross.
	vec3 world=matter-vec3(air_velocity.x,.44,air_velocity.z)*sim_clock;
	float curl = textureLod(eddies,world*vec3(.118,.17,.118),0.).r-.51;
	// Simpson-style chord integration. Forward and back fibres shift
	// along the sight line as the driver moves through the plume.
	vec3 along_p=dir*depth*.617;
	along_p.xy=roll*along_p.xy;
	along_p.x+=2.*q.y*along_p.y*(seed-.5)*1.6;
	along_p.y-=along_p.x*(.32*q.z+.17*age)+.32*q.x*along_p.z;
	along_p.z+=along_p.y*(.44+.56*flow.w);
	vec3 span=along_p*vec3(.238,.222,.29);
	vec2 loops=vec2(textureLod(eddies,uv-span,0.).r,textureLod(eddies,uv+span,0.).r)-.51;
	// Reuse the fibre lookup for a rolling, wind-carried density field
	// across adjoining smoke segments. A per-particle phase would cut the
	// stream into short independent puffs as the wheel travels.
	vec3 fibre_uv=q*vec3(.947,.747,1.31)+vec3(fine,large,curl)*.571+vec3(age*.133,.19*age,-.097*age);
	vec3 swirls=world*vec3(.29,.384,.29)+vec3(.23,.41,-.29)*curl;
	float fibres=textureLod(eddies,mix(swirls,fibre_uv,dust),0.).r-.51;
	float wake=large*1.52+fine*.731*turn.w+fibres*.389*turn.w;
	// The three lobes share a wind field, and maintain continuity
	// where one advected ellipsoid ends and the next begins.
	// The fresh core is shared along the wake. Let turbulence pull
	// strands off its edges first, then break up the older volume.
	float stream=turn.z;
	float plume=(wake+.16*(seed-.5))*(1.-.39*stream)+1.08*curl;
	float near_core=smoothstep(.188,1.261,h2+plume*1.351);
	vec2 margins=smoothstep(vec2(.234),vec2(1.075),vec2(.73*h2)+loops*1.62+vec2(fine*.31+curl*.754));
	float shell=dot(margins,vec2(.224,.164))+.612*near_core;
	float rolls=clamp(1.11*curl+fibres*.89*turn.w,-.62,.65);
	float veil=h2*max(.26,.87+rolls*(1.46-.61*h2)+.18*large);
	shell=mix(shell,veil,(1.-dust)*(.11+.42*stream));
	float self_shade=exp(-max(.0,.303+facing*.97+large*.51)*depth*.664);
	float rayleigh=.133*dot(p,sun.xyz)+.086*p.y;
	float shine=sun_phase.x;
	float phase=sun_phase.y;
	shade=clamp(.65+.253*curl+.179*(large-facing)+rayleigh+phase*self_shade+.18*shine*(1.-shell),.37,1.59);
	float mist_depth=depth*smoothstep(.0,.335,h2)*(.041+.959*shell);
	float tau=tint.a*mist_depth*1.37;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Linear HDR blending preserves much more of a sunlit suspended
	// particle over dark dirt. Calibrate extinction per medium, not its mass.
	tau*=mix(.88,.63,dust);
#endif
	// Beer-Lambert falloff keeps thin strands transparent even in
	// successive smoke puffs, independent of the overlap count.
	vec3 daylight=mix(vec3(.807,.867,.945),vec3(1.106,1.072,1.021),.59+.41*sun.w);
	if(has_solar && direct_light) {
		vec3 sample_world=matter;
		vec4 atlas=textureLod(solar,sample_world.xz*(1./4096.)+vec2(.5+.5/2048.),0.);
		float ceiling=dot(atlas.rg,vec2(255./32.,65280./32.))-64.;
		float beam=smoothstep(-1.3,.73,sample_world.y-ceiling);
		daylight=mix(vec3(.581,.697,.838),vec3(1.15,1.087,1.009),beam);
		shade*=mix(.66,1.,beam)+beam*.32*shine*(1.-shell);
	}
	float fringe=smoothstep(.12,.77,1.-shell)*(1.-smoothstep(.78,1.,1.-shell));
	shade+=.19*shine*fringe*self_shade;
	if(!direct_light){shade=.88;daylight=vec3(1.);}
	ALBEDO=tint.rgb*daylight*shade*mix(vec3(1.),vec3(1.032,.985,.935),dust*max(0.,-p.y));
#ifdef LOCAL_BEAMS
	// Density and occlusion are already in the integrated optical path.
	// Don't light the billboard plane or cast shadows from the hull.
	LIGHT_VERTEX=(VIEW_MATRIX*vec4(matter,1.)).xyz;
	EMISSION=ALBEDO*mix(.018,1.,daylight_gain);
	ALBEDO=direct_light ? tint.rgb*mix(.78,.58,dust) : vec3(0.);
#endif
	ALPHA=(1.-exp(-tau))*boundary;
#else
	// Erode the fringe before the hull. The core stays optically continuous
	// when a wheel lays a long stream at motorway speeds.
	float core = smoothstep(.15,1.14,h2+field*1.4);
	core=mix(core,h2*(.90+.59*large),(1.-dust)*(.11+.42*turn.z));
	float body = depth*smoothstep(0.,.34,h2)*(.054+core*.946);
	float rim = .17*dot(p,sun.xyz)+.115*p.y+.17*sun.w;
	float scattering = .96+rim+shade-.107*body;
	ALBEDO = tint.rgb*scattering*mix(vec3(1.),vec3(1.035,.989,.94),dust*max(0.,-p.y));
	ALPHA = (1.-exp(-1.04*tint.a*body))*boundary;
#endif
}
#ifdef LOCAL_BEAMS
void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		// Finite forward lobe, a weaker back lobe and smooth highlight rolloff.
		float phase=pow(max(0.,-dot(VIEW,LIGHT)),5.);
		vec3 radiance=LIGHT_COLOR*(ATTENUATION*(.052+.124*phase));
		DIFFUSE_LIGHT+=radiance/(vec3(1.)+radiance*1.35);
	}
}
#endif
