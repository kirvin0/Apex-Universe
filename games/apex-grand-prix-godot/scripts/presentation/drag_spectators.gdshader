shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The mesh stores fabric / skin / denim weights and ambient occlusion.
// INSTANCE_CUSTOM is a linear team colour and a separate complexion seed.
// UV.x identifies rigid pieces: 0 legs, 1 torso, 2 head, +/-3 upper
// arm, +/-4 forearm and hand. All joint offsets are in model metres.
// Each group shares the same moving wave, independent of render pass.
uniform vec4 fans[16];
uniform vec4 rows;
uniform float clock = 0.;
uniform float reach = 126.;
uniform float amount = 1.;

vec2 rotate_pair(vec2 p, vec2 cs) {
	return vec2(p.x*cs.x-p.y*cs.y, p.x*cs.y+p.y*cs.x);
}
vec2 turn(float a) { return vec2(cos(a),sin(a)); }

void animate(inout vec3 p, inout vec3 n, vec2 tag, vec2 hinge, float seed, mat4 model, vec3 eye) {
	float kind = abs(tag.x);
	vec2 origin = model[3].xz;
	float d = distance(origin,eye.xz);
	if (kind < .5 || d >= reach) { return; }
	float gain = amount*(1.-smoothstep(.48*reach,reach,d));
	float cell = clamp((dot(origin,rows.xy)+rows.z)*rows.w,0.,14.999);
	int i = int(cell);
	vec3 wave = mix(fans[i].xyz,fans[i+1].xyz,fract(cell));
	float following = wave.x*dot(model[0].xz,rows.xy);
	float phase = seed*48.3;
	float mood = fract(17.37*seed);
	float cheer = smoothstep(.02+.14*mood,.62+.24*mood,wave.y);
	float impulse = wave.z;
	float idle = sin(clock*(1.72+mood)+phase);
	float beat = sin(clock*(9.6+6.6*mood)+phase*1.7);
	float burst = smoothstep(.44,.94,sin(clock*(1.1+mood)+phase*2.7));
	float energy = gain*(.09+.91*max(cheer,burst*.44));
	float rest = gain*(1.-cheer)*smoothstep(.06,.68,fract(seed*23.5))*(1.-.66*burst);
	float lean = hinge.y;
	float side = sign(tag.x);
	int pose = int(tag.y+.5);
	p.y -= hinge.x;
	if (kind > 3.5) {
		// Elbow rotations, shared with the hands. The clap closes about
		// the centre line rather than letting the palms pass each other.
		vec3 elbow = vec3(.239*side,.176,lean+.101);
		if (pose==1) { elbow += vec3(0.,-.058,.09); }
		if (pose==4 && side>0.) { elbow = vec3(.359,.660,lean+.057); }
		if (pose==5) { elbow = vec3(.301*side,.678,lean+.064); }
		if (pose==2) {
			vec2 swing = turn(-side*(.29-.35*beat)*energy);
			p.xz = elbow.xz+rotate_pair(p.xz-elbow.xz,swing);
			n.xz = rotate_pair(n.xz,swing);
		} else if (pose==5 || (pose==4 && side>0.)) {
			float angle = pose==5 ? side*(.41*beat-.045) : .74*sin(phase+clock*(6.3+2.7*mood));
			vec2 bend = turn(.89*rest);
			p.yz = elbow.yz+rotate_pair(p.yz-elbow.yz,bend);
			n.yz = rotate_pair(n.yz,bend);
			vec2 swing = turn(angle*energy);
			p.xy = elbow.xy+rotate_pair(p.xy-elbow.xy,swing);
			n.xy = rotate_pair(n.xy,swing);
		} else if (pose==0 || pose==1) {
			float lift = pose==1 ? .23 : (side>0. ? 1.37 : .49);
			vec2 pump = turn(-lift*energy*(.78+.22*beat));
			p.yz = elbow.yz+rotate_pair(p.yz-elbow.yz,pump);
			n.yz = rotate_pair(n.yz,pump);
		}
	}
	if (kind>2.5 && pose!=3) {
		vec3 shoulder = vec3(.189*side,.446,lean);
		float lift = pose==0 && side>0. ? .62 : (pose==1 ? .16 : .10);
		bool raised = pose==5 || (pose==4 && side>0.);
		if (pose==4 && side>0.) { lift = .22+.18*idle; }
		vec2 up = turn(-lift*energy-(raised ? 1.83*rest : 0.));
		p.yz = shoulder.yz+rotate_pair(p.yz-shoulder.yz,up);
		n.yz = rotate_pair(n.yz,up);
	}
	if (kind>1.5 && kind<2.5) {
		vec3 neck = vec3(0.,.565,lean+.04);
		vec2 look = turn(-gain*(.74*following+.18*sin(phase+.88*clock)));
		p.xz = neck.xz+rotate_pair(p.xz-neck.xz,look);
		n.xz = rotate_pair(n.xz,look);
		vec2 nod = turn(gain*(.066*idle+.104*impulse)+.052*energy*beat);
		p.yz = neck.yz+rotate_pair(p.yz-neck.yz,nod);
		n.yz = rotate_pair(n.yz,nod);
	}
	// The camera phone follows the body with both hands attached.
	vec2 twist = turn(-gain*((pose==3 ? .49 : .24)*following+.043*idle));
	p.xz = rotate_pair(p.xz,twist);
	n.xz = rotate_pair(n.xz,twist);
	float bend = pose==1 ? -.22 : .103;
	vec2 rock = turn(gain*(.035*idle+.066*impulse)+energy*(bend+.034*beat));
	p.yz = rotate_pair(p.yz,rock);
	n.yz = rotate_pair(n.yz,rock);
	p.y += hinge.x;
}

void vertex() {
	animate(VERTEX,NORMAL,UV,UV2,INSTANCE_CUSTOM.a,MODEL_MATRIX,CAMERA_POSITION_WORLD);
	vec3 shirt = INSTANCE_CUSTOM.rgb;
	float seed = INSTANCE_CUSTOM.a;
	vec3 skin = mix(vec3(.155,.058,.032),vec3(.88,.53,.315),seed);
	vec3 denim = mix(vec3(.014,.019,.032),vec3(.102,.15,.208),fract(seed*6.37));
	vec3 hair = mix(vec3(.019,.011,.008),vec3(.24,.119,.052),pow(fract(seed*4.82),4.));
	vec3 part = COLOR.rgb;
	vec3 cloth = shirt*part.r + skin*part.g + denim*part.b;
	cloth += hair * max(0.,1.0-dot(part,vec3(1.)));
	vec3 result = cloth * COLOR.a;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	result = pow(result,vec3(.4545));
#endif
	COLOR = vec4(result,1.);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .92;
}
