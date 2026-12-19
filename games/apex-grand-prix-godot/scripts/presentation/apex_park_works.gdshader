shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Blackstone works.glb stores the finish index in UV.x and paint in COLOR.
varying vec3 local;
varying vec3 face;
varying float weather;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	weather = fract(dot(MODEL_MATRIX[3].xz,vec2(.079,.193)));
}

void fragment() {
	int slot = int(round(UV.x*32.));
	vec3 hue = OUTPUT_IS_SRGB ? pow(COLOR.rgb,vec3(.487)) : COLOR.rgb;
	vec2 st = abs(face.y)>.69 ? local.xz : vec2(abs(face.x)>.70 ? local.z : local.x,local.y);
	float rough = .78;
	float metal = .035;
	if (slot == 3) {
		float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
		hue = mix(hue,vec3(.24,.38,.48),.17+.36*rim);
		rough = .14;
		metal = .51;
	} else if (slot == 2 || slot == 7) {
		rough = .37;
		metal = .48;
	} else if (slot == 5 || slot == 9 || slot == 8) {
		float coord = (slot == 5 ? st.x : st.y)*(slot == 8 ? 4.44 : 6.);
		float seam = abs(fract(coord)-.5);
		hue *= 1.-.24*(1.-smoothstep(.012,.065+fwidth(coord),seam))*(1.-smoothstep(.15,.83,fwidth(coord)));
		if (slot == 8) {
			hue *= .94+.06*sin(floor(coord)*27.+sin(st.x*.68));
			float grain = dot(hue,vec3(.3,.55,.15));
			hue = mix(hue,grain*vec3(.55,.83,.88),smoothstep(.2,.8,weather));
		}
		else { rough = .53; metal = .25; }
	}
	ALBEDO = hue*mix(.64,1.,smoothstep(.0,1.3,local.y));
	ROUGHNESS = rough;
	METALLIC = metal;
	if (slot == 4) EMISSION = hue*.35;
}
