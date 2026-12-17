// A particle is an advected ellipsoid. Render its projected silhouette and
// integrate the chord seen by this eye, including reflections in the mirrors.
uniform float sim_clock = 1.;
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

void vertex() {
	float t = max(0.,sim_clock-MODEL_MATRIX[0].x);
	float a = min(1.,t/max(.01,MODEL_MATRIX[1].y));
	float size = MODEL_MATRIX[2].z;
	vec3 velocity = INSTANCE_CUSTOM.xyz;
	float seed = fract(INSTANCE_CUSTOM.w);
	float dust = step(2.,INSTANCE_CUSTOM.w);
	float skim = mod(floor(INSTANCE_CUSTOM.w),2.);
	vec3 center = MODEL_MATRIX[3].xyz;
	float drift = (1.-exp(-3.9*t))*.2564;
	vec2 path = normalize(velocity.xz+vec2(.0001,0.));
	mat3 frame = mat3(vec3(path.y,0.,-path.x), vec3(0.,1.,0.), vec3(path.x,0.,path.y));
	float wave = dot(center.xz,vec2(.62,.27))+seed*1.6;
	float billow = sin(wave+t*4.4);
	center.xz += velocity.xz*drift + (vec2(.57,-.29) + frame[0].xz*.78*billow)*(t-drift);
	float rise = t*(.55-.33*dust) + drift*(.69+.38*dust);
	float settling = step(4.,INSTANCE_CUSTOM.w);
	float height = .064 + velocity.y*rise*(1.+.21*billow);
	height -= settling*t*t*(.18+.13*seed);
	center.y += height;
	float grow = 1.-exp(-4.1*t);
	float w = size*(.181+.55*grow+.49*a);
	vec3 radius = vec3(w*(1.+.13*billow), w*(.76-.12*dust-.27*skim), w+.07*length(velocity.xz)*exp(-3.*t));
	vec3 origin = INV_VIEW_MATRIX[3].xyz-center;
	eye = (transpose(frame)*origin)/radius;
	float range = max(1.001,length(eye));
	vec3 view = eye/range;
	vec3 across = normalize(cross(abs(view.y)<.98 ? vec3(0.,1.,0.) : vec3(0.,0.,1.),view));
	vec3 screen = across*VERTEX.x+cross(view,across)*VERTEX.y;
	// In unit sphere space, the tangent cone meets the front plane at
	// sqrt((D-1)/(D+1)). No corners of the proxy contribute opacity.
#ifdef SOFT_DEPTH
	cap = view + screen*sqrt((range-1.)/(range+1.));
#else
	cap = view/range + screen*sqrt(1.-1./(range*range));
#endif
	float fade = smoothstep(1.04,1.76,range)*smoothstep(.58,1.46,length(origin));
	float life = smoothstep(0.,.047,t+.013)*(1.-smoothstep(.09,1.,a));
	tint = vec4(COLOR.rgb*mix(vec3(1.),sun_tint,.29),COLOR.a*fade*life);
	float rot = (seed-.5)*5.7+t*(seed-.5)*2.5;
	turn = vec4(cos(rot),sin(rot),height/radius.y,1.-smoothstep(19.,69.,length(origin)));
	flow = vec4(seed,a,dust,skim);
	sun.xyz = normalize((transpose(frame)*sun_vector)/radius);
	sun.w = pow(max(0.,dot(-normalize(origin),sun_vector)),4.);
	VERTEX = (VIEW_MATRIX*vec4(center+frame*(radius*cap)*step(.0001,tint.a),1.)).xyz;
}

void fragment() {
	vec3 ray = cap-eye;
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
	end = min(h,along+length(ray)*(opaque/max(.001,-VERTEX.z)-1.));
	if (end<=-h) discard;
#endif
	float depth = .5*(end+h);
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
	vec3 light = sun.xyz;
	light.xy = roll*light.xy;
	float facing = textureLod(eddies,uv + light*.066,0.).r-.51;
	// A second, wind-advected field is shared between neighbouring volumes.
	// Its coordinates are in track space, continuous even where trails cross.
	vec3 world = INV_VIEW_MATRIX[3].xyz + mat3(INV_VIEW_MATRIX)*VERTEX*(1.+(end-depth-along)/length(ray));
	world -= vec3(.55,.53,-.30)*sim_clock;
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
	float fibres=textureLod(eddies,q*vec3(.947,.747,1.31)+vec3(fine,large,curl)*.571+vec3(age*.133,.19*age,-.097*age),0.).r-.51;
	float wake=large*1.52+fine*.731*turn.w+fibres*.389*turn.w;
	// The three lobes share a wind field, and maintain continuity
	// where one advected ellipsoid ends and the next begins.
	float plume=wake+.95*curl;
	float near_core=smoothstep(.188,1.261,h2+plume*1.351);
	vec2 margins=smoothstep(vec2(.234),vec2(1.075),vec2(.73*h2)+loops*1.62+vec2(fine*.31+curl*.754));
	float shell=dot(margins,vec2(.224,.164))+.612*near_core;
	float self_shade=exp(-max(.0,.303+facing*.97+large*.51)*depth*.664);
	float rayleigh=.133*dot(p,sun.xyz)+.086*p.y;
	float shine=pow(sun.w,1.42);
	float phase=.158+.54*shine+.48*pow(shine,5.);
	shade=clamp(.65+.253*curl+.179*(large-facing)+rayleigh+phase*self_shade+.18*shine*(1.-shell),.37,1.59);
	float mist_depth=depth*smoothstep(.0,.335,h2)*(.041+.959*shell);
	float tau=tint.a*mist_depth*1.134;
	float clearance=smoothstep(-.037,.18,p.y+turn.z);
	// Beer-Lambert falloff keeps thin strands transparent even in
	// successive smoke puffs, independent of the overlap count.
	vec3 daylight=mix(vec3(.807,.867,.945),vec3(1.106,1.072,1.021),.59+.41*sun.w);
	if(has_solar) {
		vec3 sample_world=world+vec3(.55,.53,-.30)*sim_clock;
		vec4 atlas=textureLod(solar,sample_world.xz*(1./4096.)+vec2(.5+.5/2048.),0.);
		float ceiling=dot(atlas.rg,vec2(255./32.,65280./32.))-64.;
		float beam=smoothstep(-1.3,.73,sample_world.y-ceiling);
		daylight=mix(vec3(.581,.697,.838),vec3(1.15,1.087,1.009),beam);
		shade*=mix(.66,1.,beam)+beam*.32*shine*(1.-shell);
	}
	ALBEDO=tint.rgb*daylight*shade*mix(vec3(1.),vec3(1.032,.985,.935),dust*max(0.,-p.y));
	ALPHA=(1.-exp(-tau))*clearance;
#else
	// Erode the fringe before the hull. The core stays optically continuous
	// when a wheel lays a long stream at motorway speeds.
	float core = smoothstep(.15,1.14,h2+field*1.4);
	float body = depth*smoothstep(0.,.34,h2)*(.054+core*.946);
	float clearance = smoothstep(-.02,.19,p.y+turn.z);
	float rim = .17*dot(p,sun.xyz)+.115*p.y+.17*sun.w;
	float scattering = .96+rim+shade-.107*body;
	ALBEDO = tint.rgb*scattering*mix(vec3(1.),vec3(1.035,.989,.94),dust*max(0.,-p.y));
	ALPHA = tint.a*body*clearance;
#endif
}
