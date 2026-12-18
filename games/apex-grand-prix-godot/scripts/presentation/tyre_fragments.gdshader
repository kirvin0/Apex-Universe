shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform float sim_clock = 1.;
uniform vec3 sun_vector = vec3(.6,.7,.35);
varying flat vec4 tint;
varying flat vec3 kind;

void vertex() {
	float t = max(0.,sim_clock-MODEL_MATRIX[0].x);
	float a = min(1.,t/max(.01,MODEL_MATRIX[1].y));
	float width = MODEL_MATRIX[2].z;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 velocity = INSTANCE_CUSTOM.xyz;
	float grade = INSTANCE_CUSTOM.w;
	float seed = fract(float(INSTANCE_ID)*.618034);
	float hot = step(.87,COLOR.a);
	float blade = 1.-step(.32,COLOR.a);
	float rock = step(.53,COLOR.a)*(1.-hot);
	kind = vec3(hot,blade,a);
	// Stones skip twice, soil crumbles and vegetation flutters in the wake.
	float g = mix(9.81,6.65,blade);
	float height = width*.57+hot*.24;
	float impact = sqrt(velocity.y*velocity.y+2.*g*height);
	float hit = (velocity.y+impact)/g;
	float restitution = .12+.27*rock+.17*hot+.077*seed;
	float up = impact*restitution;
	float rebound = max(t-hit,0.);
	float skip = max(rebound-2.*up/g,0.);
	float drag = .48 + 3.65*blade+.9*hot;
	float travel = min(t,hit)+.60*(rebound-skip)+.24*skip;
	float dist = (1.-exp(-drag*travel))/drag;
	float arc = height+velocity.y*t-.5*g*t*t;
	float dy = t<hit ? arc : rebound*(up-.5*g*rebound);
	if (skip>0.) dy = skip*(up*restitution-.5*g*skip);
	center.xz += velocity.xz*dist;
	center.y += grade*dist+max(0.,dy);
	if (MODEL_MATRIX[1].z>.0) {
		float dt=clamp(sim_clock-MODEL_MATRIX[1].z,.0,.064);
		vec3 v=vec3(MODEL_MATRIX[0].yz,MODEL_MATRIX[1].x);
		center=MODEL_MATRIX[3].xyz+dt*v;
		center.y=max(center.y,MODEL_MATRIX[2].x+.45*width);
		dy=.02;
		travel=min(t,.63);
	}
	float spin = seed*31.4+travel*(13.+seed*25.);
	vec2 axis = vec2(cos(spin),sin(spin));
	center.xz += blade*.105*axis*min(1.,t*5.);
	vec3 eye = (VIEW_MATRIX*vec4(center,1.)).xyz;
	float clear = smoothstep(.44,1.58,-eye.z);
	float alive = (1.-smoothstep(.59,1.,a))*smoothstep(-.037,.003,dy)*clear;
	tint = vec4(COLOR.rgb,alive);
	vec3 corner;
	if (hot>.5) {
		velocity.y = t<hit ? velocity.y-g*t : up-g*rebound;
		velocity.xz *= exp(-drag*travel)*mix(1.,.52,step(hit,t));
		vec2 trail = (mat3(VIEW_MATRIX)*velocity).xy;
		axis = normalize(trail+vec2(.0001));
		float len = clamp(length(trail)*(.017+seed*.023),width*1.6,.47);
		// The incandescent tip leads the fading tail, with a soft halo.
		corner = vec3(mat2(axis,vec2(-axis.y,axis.x))*vec2((UV.x-.81)*len,(UV.y-.5)*width*2.85),0.);
	} else {
		vec3 piece = VERTEX*vec3(.88+seed*.55,.74+seed*.43,.71);
		if (COLOR.a>.34 && COLOR.a<.5) {
			float lump=1.+.20*sin(14.*VERTEX.y+31.*seed)*cos(VERTEX.x*9.+VERTEX.z*6.);
			piece*=lump*vec3(1.+.38*seed,.93,.97);
		}
		if (blade>.5) {
			piece.x *= 2.85+1.23*seed;
			piece.y *= .55;
			piece.z = .13*piece.z + .16*piece.x*piece.x;
		}
		float pitch = spin*(.37+seed*.44);
		vec2 edge = vec2(cos(pitch),sin(pitch));
		piece.yz = mat2(edge,vec2(-edge.y,edge.x))*piece.yz;
		piece.xy = mat2(axis,vec2(-axis.y,axis.x))*piece.xy;
		piece.xz = mat2(edge,vec2(-edge.y,edge.x))*piece.xz;
		corner = mat3(VIEW_MATRIX)*piece*width;
	}
	VERTEX = eye+corner*step(.0001,alive);
}

void fragment() {
	if (kind.x>.5) {
		vec2 uv = UV*vec2(1.,2.)-vec2(0.,1.);
		float tip = 1.-smoothstep(.79,1.,uv.x);
		float edge = abs(uv.y);
		float halo = pow(max(0.,1.-edge),2.)*smoothstep(.0,.8,uv.x);
		float core = (1.-smoothstep(.08,.42,edge))*smoothstep(.05,.76,uv.x);
		float heat = core*(1.-.74*kind.z);
		ALBEDO = mix(vec3(1.,.19,.015),vec3(1.,.94,.72),heat);
		EMISSION = heat*vec3(1.,.52,.11);
		ALPHA = tint.a*tip*min(1.,core+halo*.58);
	} else {
		vec3 normal = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
		float sun = max(0.,dot(normal,mat3(VIEW_MATRIX)*sun_vector));
		ALBEDO = tint.rgb*(.54+.71*sun+kind.y*.12);
		ALPHA = tint.a;
	}
}
