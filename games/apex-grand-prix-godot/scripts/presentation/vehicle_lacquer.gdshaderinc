#include "res://scripts/presentation/clear_layer.gdshaderinc"
#ifndef LOCAL_BORE
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
#include "res://scripts/presentation/circuit_irradiance.gdshaderinc"
#endif
#endif
uniform vec4 paint_color : source_color = vec4(1.0);
uniform sampler2D base_map : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_base_map = false;
uniform bool film_removed = false;
uniform bool detailed = true;
// Pattern, scale, inverse half-width and inverse half-length of this model.
uniform vec4 vinyl_layout = vec4(0.,1.,1.,1.);
uniform vec4 vinyl_color : source_color = vec4(1.);
uniform float satin = 0.;
#include "res://scripts/presentation/film.gdshaderinc"

float vinyl_band(float coordinate, float radius, float aa) {
	return 1. - smoothstep(radius-aa, radius+aa, abs(coordinate));
}

float vinyl_mask(vec3 local, float belt, float footprint) {
	float x=local.x*vinyl_layout.z;
	float z=local.z*vinyl_layout.w;
	float size_factor=vinyl_layout.y;
	float aa=clamp(footprint*.7,.001,.075);
	float side=smoothstep(.64,.83,abs(x));
	float mask=0.;
	if (vinyl_layout.x<1.5) {
		// Twin centre stripes with separate fine coachlines.
		float lane=abs(x)/size_factor;
		mask=max(vinyl_band(lane-.146,.115,aa),vinyl_band(lane-.306,.015,aa));
	} else if (vinyl_layout.x<2.5) {
		float offset=(x+.39)/size_factor;
		mask=max(vinyl_band(offset,.13,aa),vinyl_band(offset-.206,.031,aa));
	} else if (vinyl_layout.x<3.5) {
		float slash=z-.38*abs(x)+.27*(belt-1.)+.24;
		float taper=size_factor*smoothstep(-.85,.88,belt-.48*abs(x));
		mask=max(vinyl_band(slash,.078*taper,aa),max(vinyl_band(slash-.207,.055*taper,aa),vinyl_band(slash+.207,.043*taper,aa)));
	} else if (vinyl_layout.x<4.5) {
		float h=(belt-.66)*.79;
		vec2 uv=vec2(local.z,h)/(.145*size_factor);
		vec2 cell=abs(fract(uv*.5)-.5)-.25;
		float tile=smoothstep(-aa,aa,cell.x)*2.-1.;
		mask=side*vinyl_band(h,.287*size_factor,aa)*(.5+tile*(smoothstep(-aa,aa,cell.y)-.5));
	} else if (vinyl_layout.x<5.5) {
		float h=(belt-.58-.16*smoothstep(.05,.7,z))/size_factor;
		mask=side*max(1.-smoothstep(.0,.0+aa*2.,h),vinyl_band(h-.089,.025,aa));
	} else if (vinyl_layout.x<6.5) {
		float y=abs(x)/size_factor;
		mask=max(vinyl_band(y,.207,aa),vinyl_band(y-.274,.019,aa))*smoothstep(-.7,-.15,z);
	} else if (vinyl_layout.x<7.5) {
		float ray=z+.32*belt-.13*abs(x);
		mask=side*vinyl_band(ray-.08,.49,aa)*vinyl_band(fract(ray*5.)-.5,.28*size_factor,aa*5.);
	} else if (vinyl_layout.x<8.5) {
		float crease=abs(abs(x)-.54-.25*abs(z+.18))-.14*size_factor;
		mask=max(1.-smoothstep(-aa,aa,crease),vinyl_band(crease-.058,.014,aa));
	} else if (vinyl_layout.x<9.5) {
		float delta=belt-.66-.47*max(0.,1.-abs(z+.09)*6.)+.24*max(0.,1.-abs(z+.185)*12.);
		mask=side*vinyl_band(delta,.036*size_factor,aa);
	} else if (vinyl_layout.x<10.5) {
		float lane=abs(x)-.60+.14*z;
		mask=max(vinyl_band(lane,.104*size_factor,aa),vinyl_band(lane+.169,.023,aa));
	} else if (vinyl_layout.x<11.5) {
		float ridge=belt-.39-max(.0,max(.52-1.42*abs(z+.31),.35-1.48*abs(z-.05)));
		mask=side*max(1.-smoothstep(-aa,aa,ridge),vinyl_band(ridge-.067,.018*size_factor,aa));
	} else if (vinyl_layout.x<12.5) {
		float v=(abs(x)-.33)/size_factor;
		mask=vinyl_band(v,.108,aa)*vinyl_band(fract((z-v*.25)*7.)-.5,.315,aa*7.);
	} else {
		float tip=clamp(.65-z*.62,.0,1.);
		float line=belt-.66+.13*z-.42*z*z;
		mask=side*max(vinyl_band(line,.147*size_factor*tip,aa),vinyl_band(line+.24*tip,.019,aa));
	}
	return mask*(1.-smoothstep(.045,.15,footprint));
}
uniform float local_specular = 1.0;
// Metallic base, clear coat roughness, shoulder curvature, belt height (m).
uniform vec4 finish_profile = vec4(.48, .21, .14, .75);
uniform vec4 ground_plane = vec4(0.0,1.0,0.0,0.0);
varying vec3 world_position;
varying float panel;
varying vec3 panel_metres;
uniform mat4 body_from_world;
#include "res://scripts/presentation/pressed_metal.gdshaderinc"
uniform bool sheet=false;
varying float joint;
uniform int mark_count=0;
uniform vec4 strike[6];
uniform vec4 mark_span[6];

float metal_noise(vec3 p){
	p=fract(p*vec3(.1031,.1030,.0973));
	p+=dot(p,p.yzx+33.33);
	return fract((p.x+p.y)*p.z);
}

void vertex() {
	// The three short PV12 door flashes share the deformable Jade sheet.
	// Collapse just their two authored rows, keeping the
	// original contact mesh, vertex colours and shadow LOD intact.
	if (film_layout.w>.5 && abs(abs(VERTEX.x)-.78)<.011 &&
			VERTEX.z>-.209 && VERTEX.z<.026 &&
			min(abs(VERTEX.y-.307),abs(VERTEX.y-.384))<.0005) {
		VERTEX=vec3(sign(VERTEX.x)*.75,.34,-.10);
	}
	vec4 point = MODEL_MATRIX * vec4(VERTEX, 1.0);
	world_position = point.xyz;
	panel_metres=(body_from_world*point).xyz;
	joint = sheet ? COLOR.g - COLOR.b : 1.;
	if (press_count>0 && sheet) {
		press_sheet(mat3(body_from_world*MODEL_MATRIX),panel_metres,COLOR.r,VERTEX,NORMAL);
		world_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	}
	panel = dot(point, ground_plane) / finish_profile.w;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (dot(n, VIEW) < 0.0) { n = -n; }
	vec3 up = mat3(VIEW_MATRIX) * ground_plane.xyz;
	float flank = 1.0 - abs(dot(n,up));
	// Carry a soft roll from the rocker to the shoulder across separate
	// painted panels. Follow body pitch/bank and preserve hard crease normals.
	float shoulder = smoothstep(.52, 1.08, panel);
	float rocker = 1.0 - smoothstep(.14, .59, panel);
	if (detailed) {
		if(studio)n=normalize(n + up * (shoulder - rocker * .77 - .25) * flank * finish_profile.z);
		else n=panel_normal(n,up,shoulder,rocker,finish_profile.z);
	}
	NORMAL = n;
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float coat = .103 + .66 * edge * edge * edge;
	// Green also pins old factory lettering in the deformation mesh. Do not
	// shade its silhouette onto exposed paint. Negative joints are real hems.
	float panel_light=film_removed ? 1./.83 : mix(1.,1./.83,smoothstep(.0,.56,joint));
	vec3 base = paint_color.rgb * mix(.12,.83,smoothstep(-1.,0.,joint))*panel_light;
	if (has_base_map) { base *= texture(base_map, UV).rgb; }
	// Sub-millimetre aluminium flakes are integrated to their mean beyond
	// the pixel footprint. Noise is locked to the panel, including in mirrors.
	float footprint=max(length(dFdx(panel_metres)),length(dFdy(panel_metres)));
	if (vinyl_layout.x>.5) {
		float coverage=vinyl_mask(panel_metres,panel,footprint);
		base=mix(base,vinyl_color.rgb*mix(.17,1.,smoothstep(-1.,.32,joint)),coverage);
	}
	base=film_paint(base,panel_metres);
	float coat_mask=0.;
	float primer=0.;
	vec2 ripple=vec2(0.);
	if (detailed && footprint<.00145){
		float visible=1.-smoothstep(.00045,.00145,footprint);
		float grain=metal_noise(floor(panel_metres*980.))-.5;
		base*=1.+grain*visible*finish_profile.x*.13;
	}
	for(int i=0;i<mark_count;++i){
		vec3 rel=panel_metres-strike[i].xyz;
		vec2 uv=vec2(dot(rel.xz,mark_span[i].xy),rel.y);
		float gap=abs(dot(rel.xz,vec2(-mark_span[i].y,mark_span[i].x)));
		vec2 q=uv/mark_span[i].zw;
		// Outside the mark the blend is exactly zero. Even the lowest
		// possible streak (-.575) cannot pull a radius squared of 1.16
		// back below 1. Avoid evaluating the two sine waves and noise.
		float r2=dot(q,q);
		if(gap>=.39 || r2>=1.16)continue;
		float fill=1.-smoothstep(.185,.39,gap);
		float trail=(uv.y+.0018*sin(25.*uv.x)+.0009*sin(51.*uv.x+q.y*2.))*169.;
		float seed=floor(trail);
		float streak=metal_noise(vec3(seed,floor(uv.x*6.+.5),float(i)));
		float cut=1.-smoothstep(.04,.23,abs(fract(trail)-.45));
		streak=mix(streak*(.49+.66*cut),.32,smoothstep(.001,.006,footprint));
		float mask=fill*(1.-smoothstep(.27,1.,r2+.26*streak));
		float m=mask*strike[i].w;
		coat_mask=max(coat_mask,m*(.48+.85*streak));
		primer=max(primer,smoothstep(.28,.65,m*streak));
		ripple+=m*vec2(q.x*.072,q.y*.145);
	}
	if (coat_mask>.001){
		vec3 tangent=normalize(cross(n,up)+vec3(.00001));
		n=normalize(n+tangent*ripple.x+up*ripple.y);
		NORMAL=n;
		edge=1.-clamp(dot(n,VIEW),0.,1.);
		base=mix(base,from_scene(vec3(.051,.049,.048)),clamp(coat_mask*.74,0.,1.));
		base=mix(base,from_scene(vec3(.42,.41,.38)),primer*.92);
	}
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	float blur=studio?.58:mix(.51,1.32,smoothstep(.14,.29,finish_profile.y));
	vec3 radiance=reflected_venue(ray,world_position,detailed?blur+satin*1.6:2.8);
	// The underside receives less sky light. Keep broad coloured metallic
	// reflections separate from the sharp, colourless dielectric finish.
	float occlusion = 1.0 - .44 * rocker - .16 * (1.0 - shoulder) * flank;
	if (studio) {
		ALBEDO = base * (1.0 - coat) * occlusion;
		METALLIC = finish_profile.x;
		ROUGHNESS = detailed ? finish_profile.y : .32;
		SPECULAR = .46;
		EMISSION = radiance * (coat + base * (.14 + .14 * shoulder)) * occlusion * (1.-.84*satin);
		CLEARCOAT=detailed?.48:.12;
		CLEARCOAT_ROUGHNESS=sqrt(.021+min(.12,.27*dot(fwidth(n),fwidth(n))));
	} else {
		// Supply incident energy to the renderer's split-sum GGX evaluation.
		// The dielectric topcoat shares its Fresnel between base and reflection.
		float fresnel=.042+.958*edge*edge*edge*edge*edge;
		float variance = min(.085,.29*dot(fwidth(n),fwidth(n)));
		float width = detailed ? finish_profile.y : .32;
		float clarity=clamp(1.-variance*5.2,.37,1.);
		float pale=smoothstep(.36,.84,dot(to_scene(base),vec3(.2126,.7152,.0722)));
		vec3 incident=coating_light(capture_light(radiance),dot(n,up),pale);
		RADIANCE=vec4(incident,local_specular*.965);
		ALBEDO=from_scene(base_pigment(base,fresnel));
		METALLIC=finish_profile.x*.79;
		ROUGHNESS=sqrt(width*width+variance);
		SPECULAR=.47;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		// Darken the flake layer under the sill without painting a dark
		// stripe into the coat. The latter follows the sky and local hits.
		float glint=smoothstep(.0,.83,shoulder)*flank;
		ALBEDO*=mix(.70,1.06,shoulder)*mix(1.,.72,rocker*flank);
		METALLIC=finish_profile.x*(.84+.07*glint);
		ROUGHNESS=sqrt(width*width*(1.12-.32*glint)+variance);
		CLEARCOAT=(.75+.16*glint)*clarity;
		CLEARCOAT_ROUGHNESS=sqrt(.018+variance*1.19);
#else
		CLEARCOAT=.66*clarity;
		CLEARCOAT_ROUGHNESS=sqrt(.038+variance);
#endif
		float worn=clamp(coat_mask,0.,1.);
		CLEARCOAT*=1.-worn;
		ROUGHNESS=mix(ROUGHNESS,.77,worn);
		METALLIC=mix(METALLIC,.14,worn);
		AO=occlusion;
#ifdef LOCAL_BORE
		vec4 cell=irradiance_cell(world_position,length(VERTEX));
		Bore bay=line_at(world_position);
		float opening=1.-smoothstep(.0,22.,min(bay.ends.x,bay.ends.y));
		IRRADIANCE=valley_fill(world_position,mat3(INV_VIEW_MATRIX)*n,cell,bay.depth,opening);
#else
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		if (use_venue_light && sector_position >= 0.) {
			IRRADIANCE=window_light(mat3(INV_VIEW_MATRIX)*n,sector_position);
		}
#endif
#endif
	}
	ROUGHNESS=max(ROUGHNESS,satin*.73);
	CLEARCOAT*=1.-satin*.96;
	METALLIC*=1.-satin*.77;
}
