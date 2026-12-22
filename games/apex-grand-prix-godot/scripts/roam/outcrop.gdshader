shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Surveyed outcrops and talus. The scan's upward axis is its distance from
// the tangent bed. Conform that bed to each bend, including concave cuts.
uniform sampler2DArray pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray micron : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray occlusion : filter_linear_mipmap,repeat_enable;
uniform sampler2D history_map : filter_linear_mipmap,repeat_disable;
uniform vec3 grid_uv;
uniform vec2 focus;
uniform vec4 limits;
uniform int grade;
uniform vec4 bands;
#include "res://scripts/roam/canopy.gdshaderinc"
varying vec2 coverage;
#include "res://scripts/roam/anchoring.gdshaderinc"
varying vec3 pos;
varying vec3 gain;
varying float height;
varying float far_fade;
varying float layer;

void vertex() {
	layer=UV2.x;
	vec3 pivot=MODEL_MATRIX[3].xyz;
	bool mirror=(uint(CAMERA_VISIBLE_LAYERS)&131072u)==0u;
	float d=distance(pivot.xz,focus);
	float seed=fract(dot(pivot.xz,vec2(.1271,.3173)));
	// The same screen rank hands each opaque sample to exactly one scan.
	float first=smoothstep(bands.x,bands.y,d);
	float second=smoothstep(bands.z,bands.w,d);
	coverage=UV2.y<.5?vec2(first,1.):UV2.y<1.5?vec2(second,first):vec2(0.,second);
	mat3 frame_rock=mat3(MODEL_MATRIX);
	vec3 xyz_fit=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float fade=1.-smoothstep(limits.w*.72,limits.w*(.893+.104*seed),d);
	far_fade=smoothstep(grade==3 ? 77.:grade==2 ? 53.:32.,grade==3 ? 146.:grade==2 ? 103.:64.,d);
	if(layer<12.5) {
		float surface=ground_height(xyz_fit.xz);
		float lift=VERTEX.y*dot(frame_rock[1],frame_rock[1])/max(.001,frame_rock[1].y);
		height=lift;
		float pull=0.;
		// In the outer clip rings make the exposed section ride the coarse
		// triangle, avoiding detached slabs on the far face of a switchback.
		if(d>(mirror?32.:span)*.84)pull=root_drop(vec3(xyz_fit.x,surface,xyz_fit.z),mirror);
		xyz_fit.y=surface+pull+mix(-2.,lift,fade);
	} else {
		height=VERTEX.y+.42;
		xyz_fit.y+=root_drop(pivot,mirror)-(1.-fade)*length(frame_rock[1])*1.32;
	}
	pos=xyz_fit;
	// Correct normals for non-uniform scale. Normal maps are evaluated in
	// a cotangent frame after the terrain fit, preserving the UV islands.
	vec3 up=vec3(dot(frame_rock[0],frame_rock[0]),dot(frame_rock[1],frame_rock[1]),dot(frame_rock[2],frame_rock[2]));
	gain=COLOR.rgb*1.218;
	NORMAL=normalize(NORMAL/max(vec3(.0001),up));
	VERTEX+=transpose(frame_rock)*(xyz_fit-(MODEL_MATRIX*vec4(VERTEX,1.)).xyz)/max(vec3(.0001),up);
	if(fade<.0001 || coverage.y<=coverage.x)VERTEX=vec3(0.);
}

void fragment() {
	float rank=needle_rank(FRAGCOORD.xy);
	if(rank<coverage.x || rank>=coverage.y)discard;
	vec3 st=vec3(UV,layer);
	vec3 stone=texture(pigment,st).rgb;
	vec2 pbr=texture(occlusion,st).rg;
	vec3 graded=mix(stone,vec3(dot(stone,vec3(.27,.58,.15)))*vec3(1.078,1.,.94),.32);
	vec3 base=graded*(OUTPUT_IS_SRGB?gain:pow(gain,vec3(2.2)));
	vec4 weather=texture(history_map,data_uv(pos.xz));
	float patina=.61+.39*smoothstep(-.097,.42,height);
	float direct=1.-.39*weather.g*far_fade;
	float moss=smoothstep(.53,.87,weather.r*.42+weather.a*.22+.28*(mat3(INV_VIEW_MATRIX)*NORMAL).y+.34*pbr.r+.57*(stone.g-stone.b));
	ALBEDO=base*(.58+.42*pbr.r)*direct*patina*mix(vec3(1.),vec3(.707,.821,.498),moss);
	ROUGHNESS=clamp(.17+.75*pbr.g,.55,.985);
	SPECULAR=.26;
	vec3 dp1=dFdx(VERTEX);
	vec3 dp2=dFdy(VERTEX);
	vec2 d1=dFdx(UV);
	vec2 d2=dFdy(UV);
	vec3 raw=cross(dp1,dp2);
	vec3 n=normalize(NORMAL);
	vec3 face=raw*sign(dot(raw,n))*inversesqrt(max(1.e-16,dot(raw,raw)));
	n=normalize(mix(n,face,layer<12.5?.47:.19));
	vec3 s=cross(dp2,n);
	vec3 t=cross(n,dp1);
	vec3 u=s*d1.x+t*d2.x;
	vec3 v=s*d1.y+t*d2.y;
	float inv=sign(dot(raw,n))*inversesqrt(max(1.e-12,max(dot(u,u),dot(v,v))));
	vec2 bump=texture(micron,st).rg*2.-1.;
	float amount=.79-.32*far_fade;
	// Original scan uses +Y GL normal maps. glTF texture V grows downwards.
	NORMAL=normalize(n*sqrt(max(.055,1.-dot(bump,bump)))+(u*bump.x-v*bump.y)*inv*amount);
}
