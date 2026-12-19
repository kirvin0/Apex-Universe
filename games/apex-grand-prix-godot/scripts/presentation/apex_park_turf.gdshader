shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
render_mode cull_disabled, specular_disabled;

#include "res://scripts/presentation/apex_park_landscape.gdshaderinc"

uniform sampler2D turf_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D terrain_cover : filter_linear_mipmap, repeat_disable;
uniform sampler2D biome_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D district_ground : filter_linear_mipmap, repeat_disable;
uniform sampler2D canopy_shade : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D service_floor : source_color, filter_linear_mipmap, repeat_enable;
uniform float shade_span = 1536.;
// Swatches and spatial variation share one display-referred palette.
// Decode once after compositing, just as on the adjacent verge.
uniform vec3 low_ground = vec3(0.207, 0.286, 0.129);
uniform vec3 grass = vec3(0.286, 0.383, 0.171);
varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 field = world_position.xz;
	float aggregate = texture(turf_detail, field / 5.2).r;
	float mottles = texture(turf_detail, vec2(field.x + field.y * 0.43, field.y - field.x * 0.28) / 61.0).r;
	float swept = sin(field.x * 0.017 + field.y * 0.073 + sin(field.x * 0.04));
	vec3 cover = texture(terrain_cover, field / 3592.0 + 0.5).rgb;
	vec3 biome = texture(biome_map, field / 3592.0 + 0.5).rgb;
	// Read the pasture macro-pattern from existing channels, one fewer texture fetch.
	float pasture = mix(mottles, 1.0-cover.b, .22);
	vec3 ground_normal = normalize(world_normal);
	float slope = smoothstep(.09,.43,1.0-ground_normal.y);
	float moisture = smoothstep(.55,.88,pasture * .62 + cover.b * .19 + mottles * .38);
	float gully = smoothstep(.67,.89,mottles + slope*.20) * slope;
	float sunlight = smoothstep(0.82, 0.99, ground_normal.y);
	float crown = smoothstep(-17.0, 36.0, world_position.y);
	vec3 palette = mix(low_ground, grass, crown);
	palette *= mix(vec3(0.79, 0.87, 1.02), vec3(1.07, 1.03, 0.93), smoothstep(0.72, 0.95, pasture));
	float mowing = 1.0 - smoothstep(-0.09, 0.09, sin(field.x * 0.47 + field.y * 0.21 + sin(field.y * 0.071) * 0.64));
	palette = mix(palette, palette * vec3(1.05, 1.08, 0.93) * (0.92 + mowing*0.13), cover.r * 0.64);
	float weathering = smoothstep(0.11, 0.64, cover.g * (0.69 + mottles*0.47));
	palette = mix(palette, vec3(0.35, 0.29, 0.16), weathering * 0.72);
	palette = mix(palette, vec3(0.36, 0.37, 0.30), cover.b * (0.31 + mottles*0.42));
	// Broad forest, pasture and stone zones are legible even when the
	// individual MultiMesh trees merge into the distant panorama.
	palette = mix(palette, vec3(0.075, 0.195, 0.104), biome.r * 0.81);
	palette = mix(palette, vec3(.204,.315,.142), biome.g * .49);
	palette = mix(palette, vec3(0.40, 0.405, 0.38), biome.b * 0.69);
	// Readable, softly blended districts share the existing landscape and
	// texture budget: east meadow, rocky south-facing slopes, shaded west.
	vec3 districts = park_landscape_weights(field);
	float open_ground = 1.0 - biome.r * .72;
	palette = mix(palette, palette * vec3(1.09, 1.04, .92), districts.x * open_ground * (.68 + sunlight * .28));
	float rock_streaks = smoothstep(.50, .79, mottles * .66 + (1.0 - sunlight) * .37);
	palette = mix(palette, vec3(.44, .40, .31), districts.y * rock_streaks * open_ground * .67);
	palette = mix(palette, palette * vec3(.63, .82, .93), districts.z * .79);
	float alpine = smoothstep(93.0, 147.0, world_position.y) * smoothstep(660.0, 1380.0, length(field));
	palette = mix(palette, vec3(0.64, 0.69, 0.67), alpine * (0.28 + biome.b * 0.60));
	palette = mix(palette, vec3(0.83, 0.86, 0.85), smoothstep(92.0, 118.0, world_position.y) * alpine * 0.86);
	float variation = (aggregate - 0.85) * 0.55 + (mottles - 0.83) * 0.49 + swept * 0.024 + sunlight * 0.040;
	float distance_fade = smoothstep(365.0, 1610.0, length(VERTEX));
	float upland = smoothstep(31.0, 135.0, world_position.y);
	palette = mix(palette, vec3(0.135, 0.217, 0.239), distance_fade * (0.54 + upland * 0.16));
	// Second visual pass: keep the warm meadow but avoid chartreuse in sun.
	float scree_pockets = smoothstep(.82,.93,mottles) * smoothstep(.23,.66,biome.b);
	float exposed_slope = smoothstep(.08,.38,1.0-ground_normal.y);
	float wooded = smoothstep(.14,.66,biome.r);
	float leaf_litter = smoothstep(.68,.92,mottles);
	float root_floor = wooded * smoothstep(.64,.92,pasture);
	palette = mix(palette,vec3(.31,.285,.212),scree_pockets*(.42+.38*exposed_slope));
	palette = mix(palette,vec3(.119,.121,.083),root_floor*.66);
	palette = mix(palette,vec3(.245,.196,.112),wooded*leaf_litter*(.26+.41*exposed_slope));
	// Bake-only footpaths and service aprons: physically the same terrain.
	vec2 grounds_uv = (field+vec2(800.0,620.0))/vec2(1600.0,1080.0);
	vec3 grounds = texture(district_ground, grounds_uv).rgb;
	palette = mix(palette, vec3(.275,.244,.159), grounds.b*.48);
	vec3 gravel = mix(vec3(.29,.260,.202),vec3(.48,.428,.341),smoothstep(.59,.96,aggregate));
	palette = mix(palette, gravel, grounds.r*.93);
	palette = mix(palette, vec3(.175,.186,.181)*(1.0+(aggregate-.82)*.20), grounds.g*.95);
	float natural_ground = 1.0 - max(grounds.r, grounds.g);
	float distance_detail = 1.0 - smoothstep(130.0, 490.0, length(VERTEX));
	float scattered_dry = smoothstep(.49,.83,mottles * .81 + (1.0-aggregate) * .21);
	palette = mix(palette * vec3(.88,.96,.96), palette * vec3(.83,.96,.91), moisture * natural_ground);
	palette = mix(palette, vec3(.285,.306,.214), scattered_dry * .33 * natural_ground * (1.0-wooded));
	palette = mix(palette, vec3(.26,.253,.207), gully * .58 * natural_ground);
	variation += distance_detail * (aggregate - .80) * .29;
	float meadow = natural_ground * (1.0 - wooded) * (1.0 - exposed_slope);
	// Broad bands of drier grass on exposed banks, cooler forest margins.
	float clearing = smoothstep(.70,.94,mottles + swept*.068 - moisture*.07);
	palette *= mix(vec3(1.0), mix(vec3(.79,.91,1.04), vec3(1.14,1.07,.89), clearing), meadow);
	palette *= 1.0 - wooded * natural_ground * .14;
	palette = mix(palette, vec3(.25,.34,.39), distance_fade*.34);
	// Compact gravel forecourt connecting the wheel steps to the pit service lane.
	if (field.x > 175.0 && field.x < 251.0 && field.y > 270.0 && field.y < 337.0) {
		vec2 local = field - vec2(225.57,313.58);
		vec2 deck = abs(vec2(dot(local,vec2(.606,-.796)),dot(local,vec2(.796,.606))));
		float apron = max(deck.x-18.7,deck.y-10.0);
		vec2 path = field - vec2(237.0,298.0);
		vec2 segment = vec2(-52.0,-17.0);
		float trail = length(path-segment*clamp(dot(path,segment)/dot(segment,segment),0.0,1.0))-1.75;
		float fill = 1.0-smoothstep(-.26,.42,min(apron,trail)+(mottles-.8)*.72);
		palette = mix(palette,gravel*.91,fill);
		palette *= .49+.51*smoothstep(-4.4,.46,apron);
	}
	vec2 grounds_detail = texture(canopy_shade,(field+.5)/shade_span+.5).rg;
	float paved = smoothstep(.34,.72,grounds_detail.g+(aggregate-.83)*.19);
	vec3 floor_tint = texture(service_floor,field*.18).rgb;
	palette = mix(palette,vec3(.085,.102,.114)+floor_tint*.48,paved);
	palette *= mix(vec3(1.),vec3(.43,.58,.54),grounds_detail.r);
	ALBEDO = art_to_scene(palette * (1.0 + variation) * vec3(.90,.91,.94));
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
