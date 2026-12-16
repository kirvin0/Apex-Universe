shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform float sim_clock = 1.;
varying vec4 tint;
varying float hot;

void vertex() {
	float t = max(0.,sim_clock-MODEL_MATRIX[0].x);
	float a = min(1.,t/max(.01,MODEL_MATRIX[1].y));
	float width = MODEL_MATRIX[2].z;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 velocity = INSTANCE_CUSTOM.xyz;
	float grade = INSTANCE_CUSTOM.w;
	float seed = fract(float(INSTANCE_ID)*.618034);
	hot = step(.87,COLOR.a);
	float blade = 1.-step(.32,COLOR.a);
	// The initial throw and the short rebound share a local tangent plane.
	// Leaves slow more quickly than angular gravel. Sparks start above grade.
	float g = mix(9.81,6.7,blade);
	float height = .02 + hot*.24;
	float hit = (velocity.y+sqrt(velocity.y*velocity.y+2.*g*height))/g;
	float bounce = max(t-hit,0.);
	float drag = .37 + 2.8*blade;
	float dist = (1.-exp(-drag*(min(t,hit)+.54*bounce)))/drag;
	float arc = height + velocity.y*t-.5*g*t*t;
	float rebound = bounce*(.32*(g*hit-velocity.y)-.5*g*bounce);
	float dy = t < hit ? arc : rebound;
	center.xz += velocity.xz*dist;
	center.y += grade*dist + max(0.,dy);
	vec3 eye = (VIEW_MATRIX*vec4(center,1.)).xyz;
	float clear = smoothstep(.5,1.9,-eye.z);
	float alive = (1.-smoothstep(.59,1.,a))*smoothstep(-.04,.01,dy)*clear;
	float spin = seed*31.4+t*(10.+seed*21.);
	vec2 axis = vec2(cos(spin),sin(spin));
	float ratio = 1.15 + 1.92*blade;
	if (hot>.5) {
		velocity.y = t<hit ? velocity.y-g*t : .32*(g*hit-velocity.y)-g*bounce;
		vec2 trail = (mat3(VIEW_MATRIX)*velocity).xy;
		axis = normalize(trail+vec2(.0001));
		ratio = clamp(length(trail)*.018/width,2.,18.);
	}
	tint.rgb = COLOR.rgb*(.82+.18*cos(spin*.76)) + hot*vec3(1.,.51,.07)*(1.-a);
	tint.a = alive;
	vec2 bill = mat2(axis, vec2(-axis.y,axis.x))*vec2(VERTEX.x*ratio,VERTEX.y);
	VERTEX = eye + vec3(bill*width*step(.0001,alive),0.);
}

void fragment() {
	vec2 p = abs(UV*2.-1.);
	float edge = max(max(p.x,p.y),(p.x+p.y)*.71);
	float coverage = 1.-smoothstep(.67,1.,edge);
	ALBEDO = tint.rgb;
	ALPHA = coverage*tint.a*mix(1.,1.-UV.x*.7,hot);
}
