#include "res://scripts/presentation/gust.gdshaderinc"
#include "res://scripts/presentation/authored_colour.gdshaderinc"
uniform sampler2D leaf_map : filter_linear_mipmap, repeat_enable;
uniform bool canopy = false;
varying vec3 branch;
uniform float amplitude = .16;
uniform float rooted_height = .85;
uniform float flexible_height = 5.2;
uniform float wave_speed = 1.28;
uniform vec3 bounce : source_color = vec3(.015,.024,.016);

void vertex() {
	float breeze_time=breeze_stamp(INV_VIEW_MATRIX[3].xyz);
	vec3 root = MODEL_MATRIX[3].xyz;
	float height = VERTEX.y - root.y;
	if (canopy) {
		float variety = fract(dot(root.xz,vec2(.073,.131)));
		COLOR.rgb *= mix(vec3(.71,.91,1.08),vec3(1.12,1.01,.74),variety);
	}
	branch = vec3(VERTEX.xz, height);
	float flex = smoothstep(rooted_height, flexible_height, height);
	// A broad travelling gust couples nearby plants. The second wave gives
	// each crown its own response while the roots stay fixed.
	float flutter=sin(breeze_time*wave_speed*1.87+height*.32+root.z*.021);
	vec2 wind=elastic(breeze_at(root,canopy?.51:.09,breeze_time));
	VERTEX.xz+=wind*(amplitude*flex*(.48+.15*flutter));
}

void fragment() {
	// The leaf atlas mixes exported linear vegetation with older painted
	// bands. Bring the high sun-facing values back to the same range.
	vec3 leaves=mix(COLOR.rgb,art_to_scene(COLOR.rgb),canopy?.887:.51);
	ALBEDO = leaves;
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
		vec3 tint = mix(vec3(.57,.69,.74),vec3(1.18,1.11,.94),sunlit);
		// Use the existing coarse clusters to separate spruce shadows and new growth.
		tint *= mix(vec3(.81,.96,1.10), vec3(1.12,1.04,.85), smoothstep(.27,.75,clump));
		ALBEDO = leaves * tint * (.66 + .29 * crown);
		EMISSION += leaves * (.016 + .052 * crown) * sunlit;
	}
}
