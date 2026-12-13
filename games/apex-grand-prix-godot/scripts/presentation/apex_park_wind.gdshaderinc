uniform sampler2D leaf_map : filter_linear_mipmap, repeat_enable;
uniform bool canopy = false;
varying vec3 branch;
uniform float amplitude = .16;
uniform float rooted_height = .85;
uniform float flexible_height = 5.2;
uniform float wave_speed = 1.28;
uniform vec3 bounce : source_color = vec3(.015,.024,.016);

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float height = VERTEX.y - root.y;
	branch = vec3(VERTEX.xz, height);
	float flex = smoothstep(rooted_height, flexible_height, height);
	// A broad travelling gust couples nearby plants. The second wave gives
	// each crown its own response while the roots stay fixed.
	float front = TIME * wave_speed + dot(root.xz, vec2(.036, -.023));
	float gust = sin(front);
	float flutter = sin(front * 1.87 + height * .32 + root.z * .021);
	float bend = amplitude * flex;
	VERTEX.xz += bend * vec2(.73*gust + .23*flutter, -.43*gust + .18*flutter);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .88;
	SPECULAR = .18;
	EMISSION = bounce;
	if (canopy) {
		// Sample in the rest pose so gusts move the detail with the leaves.
		vec2 uv = branch.xy + vec2(.33, .77) * branch.z;
		float clump = texture(leaf_map, uv * .126).r;
		float leaf = texture(leaf_map, uv * .68).r;
		float sunlit = smoothstep(.22, .82, clump * .56 + leaf * .44);
		float crown = smoothstep(.75, 7.8, branch.z);
		vec3 tint = mix(vec3(.33,.51,.49),vec3(1.08,1.04,.83),sunlit);
		ALBEDO = COLOR.rgb * tint * (.57 + .44 * crown);
		EMISSION += COLOR.rgb * (.016 + .052 * crown) * sunlit;
	}
}
