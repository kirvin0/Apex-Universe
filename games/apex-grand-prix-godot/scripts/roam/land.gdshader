shader_type spatial;
render_mode world_vertex_coords, cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://scripts/roam/irradiance.gdshaderinc"
#include "res://scripts/roam/grid.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
#include "res://scripts/roam/volume_atlas.gdshaderinc"
#include "res://scripts/roam/skyline.gdshaderinc"
#include "res://scripts/roam/sunlight.gdshaderinc"
uniform float wet_lobe=0.;
uniform float bed_response=0.;
#endif

#include "res://scripts/roam/facies.gdshaderinc"
uniform sampler2D tread_uv : filter_linear,repeat_enable;
#include "res://scripts/roam/passage.gdshaderinc"
#include "res://scripts/roam/bore.gdshaderinc"
uniform sampler2D arete : filter_linear_mipmap,repeat_disable;
#include "res://scripts/roam/contact_shadow.gdshaderinc"

uniform sampler2D habitat : filter_linear,repeat_disable;
uniform sampler2D yard_clearings : hint_default_black,filter_linear,repeat_disable;
varying float cleared;
varying vec4 ecosystem;
void vertex() {
	float cell=MODEL_MATRIX[0][0];
	vec2 p=clip_grid((VERTEX.xz-focus)/cell,cell,(uint(CAMERA_VISIBLE_LAYERS)&131072u)==0u);
	float h=displaced(p);
	VERTEX=vec3(p.x,h,p.y);
	place=VERTEX;
	cleared=textureLod(yard_clearings,(p+2048.)/4096.,0.).r;
	ecosystem=textureLod(habitat,(p+2050.)/4096.,0.)*(1.-foothills(p));
	// Match the normal scale at a snapped edge. On the two contact
	// rings a finer derivative preserves the shape of the displaced lip.
	vec2 delta=abs(focus-p);
	float join=smoothstep(.72,.958,max(delta.x,delta.y)/(cell*max(1.,radius)));
	float dr=clamp(cell*mix(.83,1.66,join),.045,3.+31.*foothills(p));
	vec2 s=vec2(dr,0.);
	NORMAL=normalize(vec3(displaced(p-s.xy)-displaced(p+s.xy),dr*2.,displaced(p-s.yx)-displaced(p+s.yx)));
	TANGENT=normalize(cross(NORMAL,vec3(0.,0.,1.)));
	BINORMAL=normalize(cross(NORMAL,TANGENT));
}

void fragment() {
	vec2 xz=place.xz;
	vec2 uv=data_uv(xz);
	vec4 soil=texture(colour_map,uv);
	vec4 mask=texture(cover_map,uv);
	float rim=foothills(xz);
	mask*=1.-rim;
	float d=distance(CAMERA_POSITION_WORLD,place);
	float near_mix=1.-smoothstep(20.,103.,d);
	vec4 relief=furrow(xz);
	float street=mask.r;
	float sand=mask.g;
	float clay=mask.b;
	float country=max(0.,1.-street-sand-clay);
	vec4 detail=texture(folds,xz*.116);
	float landscape=1.-smoothstep(48.,156.,d);
	vec3 world_n=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	vec4 alpine_face=vec4(.5,.5,.5,1.);
	if (rim>.001) {
		alpine_face=texture(arete,ridge_uv(xz),-.32);
		vec2 up=alpine_face.rg*2.-1.;
		vec3 rock_n=vec3(up.x,sqrt(max(.002,1.-dot(up,up))),up.y);
		world_n=normalize(mix(world_n,rock_n,rim*.92));
		NORMAL=normalize(mat3(VIEW_MATRIX)*world_n);
	}
	float breakup=texture(folds,xz*.278).r;
	// Reuse the verge cut on meadow only. Leave water, road paint, ruts
	// and all ground contact maps untouched. Soften worn edges with grain.
	float wear=smoothstep(.22,.96,cleared+.28*(breakup-.5))*country*(1.-rim);
	float luma=dot(soil.rgb,vec3(.25,.62,.13));
	soil.rgb=mix(soil.rgb,vec3(1.09,.98,.79)*luma*(.94+.28*detail.r),wear*.84);
	vec2 subsoil=texture(sediment,uv).rg;
	Micro m=surface_detail(place,subsoil,d,world_n,breakup);
	float low=texture(folds,xz*.017).r;
	vec4 grain=texture(grains,xz*.34);
	float peel=texture(grains,xz*.077).b;
	float gravel=detail.b*country;
	// Ripples build up only on exposed, cold sand. Heading changes across
	// the lee of each dune and the wave fans break at wet shorelines.
	vec2 wind=texture(folds,xz*.011).rg-.5;
	// Preserve derivatives across mixed wheel patches, but don't fetch
	// three anisotropic dune layers in the asphalt and forest interior.
	vec2 bed_uv=xz*.072+wind*.16;
	vec2 gust_uv=xz*.097+vec2(.356*wind.y,.306*wind.x);
	vec2 eddy_uv=mat2(vec2(.945,-.327),vec2(.327,.945))*gust_uv*1.41;
	vec2 bx=dFdx(bed_uv),by=dFdy(bed_uv);
	vec2 gx=dFdx(gust_uv),gy=dFdy(gust_uv);
	vec2 ex=dFdx(eddy_uv),ey=dFdy(eddy_uv);
	float ripple=.5;
	float strata=0.;
	if(sand>0.){
		float bed_front=textureGrad(folds,bed_uv,bx,by).r;
		float loose=textureGrad(folds,gust_uv,gx,gy).g;
		float eddy=textureGrad(folds,eddy_uv,ex,ey).g;
		ripple=mix(loose,eddy,smoothstep(.43,.64,bed_front));
		float lee=.16+.72*smoothstep(.089,.72,bed_front+.327*wind.y);
		strata=(.576+(ripple-.51)*lee*.61)*sand;
	}
	float silt=grain.b*clay;
	float cover=country+sand+clay;
	vec4 macro=texture(folds,xz*.002117+vec2(.00033,-.00059)*place.y);
	vec4 distant=texture(folds,xz*.014);
	float crag=1.-smoothstep(.67,.965,world_n.y);
	// A coarser scale remains resolvable on the opposite wall of the quarry.
	float rockface=crag*smoothstep(16.,71.,d);
	vec3 blend_axis=pow(abs(world_n)+vec3(.002),vec3(3.));
	blend_axis/=dot(blend_axis,vec3(1.));
	vec3 mountains=vec3(1.);
	if (rockface>.028 || rim>.13) {
		vec3 local=place/13.71;
		local.y+=local.x*.17-local.z*.057;
		vec3 strata_x=texture(pigment,vec3(local.zy,7.)).rgb;
		vec3 strata_z=texture(pigment,vec3(local.xy,7.)).rgb;
		vec3 strata_y=texture(pigment,vec3(local.xz,7.)).rgb;
		vec3 ref=OUTPUT_IS_SRGB?BEDS[7].rgb:pow(BEDS[7].rgb,vec3(2.2));
		mountains=clamp((strata_x*blend_axis.x+strata_y*blend_axis.y+strata_z*blend_axis.z)/ref,vec3(.19),vec3(1.86));
		if(d>127.) {
			vec3 drift=texture(folds,xz*.000811).rgb;
			vec3 p=local*.051+1.17*(drift.zxy-.5)+.22*(macro.gbr-.5);
			p.xy=mat2(vec2(.803,.596),vec2(-.596,.803))*p.xy;
			p.z+=p.x*.56;
			vec3 face=texture(pigment,vec3(p.zy,7.)).rgb*blend_axis.x;
			face+=texture(pigment,vec3(p.xz,7.)).rgb*blend_axis.y;
			face+=texture(pigment,vec3(p.xy,7.)).rgb*blend_axis.z;
			mountains*=mix(vec3(1.),clamp(face/ref,vec3(.35),vec3(1.7)),.61*smoothstep(127.,831.,d));
		}
	}
	if (rim>0.) {
		vec2 range=textureLod(massif,ridge_uv(xz),0.).ba;
		vec3 rock_p=place*.00243;
		vec2 grain_uv=vec2(dot(rock_p.xz,vec2(.833,-.553)),rock_p.y+dot(rock_p.xz,vec2(.131,.072)));
		vec3 joint=texture(folds,grain_uv*1.72+macro.rb*.082).rgb;
		vec3 split=texture(folds,grain_uv*3.17+distant.rg*.062).rgb;
		float grain_break=.56*joint.x+.27*split.x+.17*macro.x;
		// Tree line follows aspect. Beneath the trees use the local
		// sunward ridge and green forest floor instead of bright bare scree.
		float aspect=dot(world_n.xz,vec2(.731,.682));
		float glass=1.-clamp(alpine_face.a,.0,1.);
		float alpine=smoothstep(491.,961.,place.y+range.x*109.+macro.r*176.+82.*aspect);
		float moraine=smoothstep(.262,.891,macro.r+.26*distant.b-.18*range.x+.19*crag);
		vec3 shale=mix(vec3(.103,.109,.123),vec3(.292,.266,.24),moraine);
		float schist=smoothstep(.22,.74,.58*joint.r+.42*split.b-.16*glass);
		shale*=.735+.254*schist+.42*(grain_break-.47);
		float lichen=smoothstep(.13,.73,.61*macro.g+.411*distant.b+.17*range.x-.087*glass);
		float woods=(1.-alpine)*(1.-.84*crag);
		vec3 floor_tint=mix(vec3(.051,.092,.057),vec3(.171,.222,.102),lichen);
		vec3 rock=mix(shale,floor_tint,woods);
		float glaze=smoothstep(.32,.79,range.y+.44*(macro.b-.54)+.33*(distant.r-.5)-.227*crag+.39*(grain_break-.5)-.13*aspect);
		glaze*=smoothstep(.24,.69,world_n.y+.13*(split.g-.51))*smoothstep(588.,1040.,place.y-93.*aspect);
		vec3 base=rock*(.54+.78*range.x);
		base=mix(base,vec3(.592,.647,.704)*(.74+.291*range.x),glaze);
		base*=1.+.27*(macro.r-.49)+.23*(distant.b-.53)+.158*(distant.r-.51);
		base*=clamp((.36+1.36*alpine_face.b)*(.64+.36*alpine_face.a),.24,1.39);
		vec3 chip=texture(folds,(xz+place.y*vec2(.72,-.41))*.031).rgb;
		float canopy=(.5*(distant.g+chip.r)-.42)*woods;
		base*=clamp(.99+1.33*canopy,.65,1.36);
		base*=mix(vec3(.71,.828,1.138),vec3(1.,.992,1.),alpine_face.a);
		if (!OUTPUT_IS_SRGB) {base=pow(base,vec3(2.2));}
		float fringe=smoothstep(2043.,2129.,max(abs(xz.x),abs(xz.y))+22.*(low-.48));
		soil=mix(soil,vec4(base,.18),fringe);
		mountains=mix(mountains,vec3(1.),rim*(.13+.48*glaze));
		vec3 rough_face=vec3(joint.r-split.b,grain_break-.48,split.r-joint.b);
		world_n=normalize(world_n+(.75-.39*glaze)*rim*rough_face);
		NORMAL=normalize(mat3(VIEW_MATRIX)*world_n);
	}
	soil.rgb*=mix(vec3(1.),mountains,max(.77*rockface,.63*rim));
	float heightgrain=(macro.r-.47)*.34+(macro.b-.47)*.11+(distant.r-.47)*.26+(distant.b-.46)*.143;
	soil.rgb*=1.+heightgrain*(cover*(.45+.53*crag)+street*.09);
	soil.rgb*=1.-.086*crag;
	soil.rgb*=1.-.233*ecosystem.b*crag*smoothstep(.28,.68,.76*distant.r+.24*detail.r);
	float damp=smoothstep(.06,.94,soil.a+relief.a*.43+clay*(detail.r-.5)*.49);
	float pool=smoothstep(.003,.018,mask.a);
	vec4 swash=basin_state(xz);
	float wet=max(max(pool,damp),swash.a*(.78+.22*world_n.y));
	vec3 road=pressure_band(uv,(.081*(grain.r-.5)+.193*(detail.r-.5)+.21*(low-.5)));
	float remaining=road.x*(1.-street)*(1.-.67*pool);
	float path=remaining*road.y;
	float ridge=remaining*(1.-smoothstep(.07,.24,abs(road.z-.47)));
	float streak=smoothstep(.15,.55,road.z)*(1.-smoothstep(.55,.89,road.z));
	float damp_line=path*(.64+.256*low-.119*peel);
	wet=clamp(wet+damp_line*.193-ridge*.071,0.,1.);
	float rut=max(0.,-relief.r);
	float meniscus=smoothstep(.31,.77,relief.a)*smoothstep(.0,.053,rut)*clay;
	float skin=smoothstep(.013,.072,rut)*clay;
	wet=max(wet,meniscus);
	float lip=max(0.,relief.r);
	float track=clamp(relief.g+rut*5.,0.,1.);
	float prints=smoothstep(.15,.83,relief.g);
	// The tread fades to exactly zero at 16 m. Only occupied tyre prints
	// need the phase unwrap and the procedural cross-grooves.
	float gate=0.;
	float grooves=0.;
	if (d<16.) {
		vec4 tread=textureLod(tread_uv,(xz+.05)/rut_width,0.);
		float axis=abs(tread.r-.5);
		gate=tread.a*(1.-smoothstep(.31,.44,axis))*(1.-smoothstep(8.,16.,d));
		if(gate>0.){
			vec2 phase=tread.gb*2.-1.;
			float rotation=atan(phase.y+.00001,phase.x+.00001)/6.2831853;
			float repeat=abs(fract(rotation*12.+.73*axis+sin(axis*24.)*.06)-.5);
			grooves=(1.-smoothstep(.03,.15,repeat))*smoothstep(.06,.18,axis);
			grooves+=1.-smoothstep(.009,.049,abs(axis-.12));
			grooves+=1.-smoothstep(.02,.047,abs(axis-.27));
			grooves=clamp(grooves,0.,1.)*gate;
		}
	}
	vec4 weather=texture(history_map,uv);
	int bed=int(round(subsoil.r*255.));
	int front=bed%16,second=bed/16;
	float shingle=mix(float(front==8),float(second==8),subsoil.g);
	float forest_edge=clamp(.17+.85*weather.a+.53*weather.r+.32*weather.g,0.,1.);
	float flakes=(.57*breakup+.302*detail.r+.128*grain.r);
	float duff=country*smoothstep(.16,.76,.76*ecosystem.g+.39*forest_edge+.18*(low-.4))*(1.-pool);
	float autumn=max(duff*smoothstep(.19,.58,flakes),country*smoothstep(.28,.65,flakes)*smoothstep(.19,.62,forest_edge+.146*low));
	float foreshore=shingle*smoothstep(.266,.574,.54*detail.r+.46*low+.164*wet);
	float drift_amount=max(foreshore,autumn)*(1.-.88*path)*(1.-.91*track)*(1.-.9*rim);
	m=litter(m,xz,foreshore>autumn?9:8,drift_amount*(1.-smoothstep(18.,54.,d)));
	float mileage=(weather.b-128./255.)*2.;
	vec2 skid_uv=(xz-vec2(-334.,1073.))*(2.53/4096.)+vec2(.5+.5/4096.);
	float laid=texture(passage,vec3(skid_uv,0.)).r;
	float rubber_load=min(.56,laid*.76+max(-mileage,0.)*.341)*street;
	float patch=smoothstep(.215,.32,mileage+(grain.b-.47)*.163+(detail.r-.48)*.28);
	float edge=smoothstep(.09,.24,mileage)*(1.-patch);
	float fissure=detail.a*(.89-.62*patch)*street;
	float slab=step(1.5,mod(round(subsoil.r*255.),16.))*street;
	vec2 joint=abs(fract(xz/vec2(4.5,5.25)+.005*(grain.r-.5))-.5);
	float seam=min(joint.x,joint.y)*4.65;
	float gap_size=min(.05,fwidth(seam));
	float joint_wear=(1.-smoothstep(.004,.023+gap_size,seam))*slab*(1.-smoothstep(20.,72.,d));
	fissure+=joint_wear*.55;
	float surface=street*(grain.g-.51)*.65+cover*(grain.r-.5)*.33;
	surface+=gravel*.57+strata*.79+silt*.77-.38*cover;
	float palette=1.+(.10+.21*cover)*(low-.5)*landscape+.15*cover*(detail.r-.5)*landscape;
	vec3 colour=soil.rgb*(palette+surface*mix(.0,.56,near_mix));
	colour*=mix(vec3(1.),m.ratio,(.25+.376*near_mix)*landscape);
	colour*=mix(1.,.51+.50*m.pbr.r,near_mix);
	colour*=mix(.78,.93,street);
	colour*=1.-street*(patch*.197+edge*.143+fissure*.89);
	colour*=1.-rubber_load*(.59+.24*grain.a);
	colour*=1.-.057*cover*max(-mileage,0.);
	colour*=1.-damp_line*(.312+.17*clay+.17*detail.r)+remaining*streak*.073;
	colour+=remaining*streak*(grain.x-.45)*.059;
	colour*=1.-remaining*(.12-.19*low);
	float occlusion_weight=(1.-smoothstep(1942.,2031.,max(abs(xz.x),abs(xz.y))));
	float baked_distance=grade==0?1.:smoothstep(grade==3?77.:grade==2?53.:32.,grade==3?146.:grade==2?103.:64.,d);
	vec4 cell_light=irradiance_cell(place,d);
	// The static cast only replaces the fading dynamic splits. Contact
	// attenuation belongs in the indirect term, not in every sunlit texel.
	float horizon=cell_light.b*local_fill*smoothstep(56.,134.,d);
	float cast_field=max(weather.g*baked_distance,horizon);
	float moss=duff*smoothstep(.31,.73,.41*ecosystem.r+.59*low+detail.r*.26-.18*peel)*(1.-track);
	colour*=mix(vec3(1.),vec3(.844,1.076,.69),moss);
	colour*=mix(vec3(1.),vec3(.735,.607,.524),track*duff);
	colour*=1.-.32*cast_field*occlusion_weight;
	AO=1.-weather.r*occlusion_weight*mix(.5,.32,local_fill);
	AO_LIGHT_AFFECT=0.;
	float build=smoothstep(.0,.025,lip);
	float broken=clamp(.65*detail.r+.83*grain.b-.21,0.,1.);
	colour*=1.-track*mix(.31,.17,sand)-min(rut*.75,.147)+.59*lip;
	colour*=1.+build*cover*(broken-.36)*.376;
	colour*=1.-.137*meniscus;
	colour=mix(colour,colour*vec3(.69,.66,.63),relief.b*.66);
	float cracked=clay*smoothstep(.003,.052,rut+relief.b*.032)*(1.-.63*pool);
	float tear=smoothstep(.38,.72,detail.b*.52+grain.r*.48);
	float clod=relief.b*smoothstep(.0008,.019,lip)*tear;
	float plunge=smoothstep(.005,.052,rut)*(1.-smoothstep(.037,.129,1.-world_n.y));
	float exposed=sand*(1.-wet)*(1.-track);
	colour*=mix(vec3(1.),vec3(.65,.53,.44),cracked*(.43+.57*tear));
	colour+=vec3(.076,.056,.031)*clod;
	colour*=1.-wet*.16-.088*plunge+.16*(ripple-.5)*exposed;
	colour*=1.-swash.a*(1.-pool)*(.11+.12*sand);
	colour*=1.-.31*gate+.42*grooves;
	float imprint=contact_shadow(place);
	colour*=imprint;
	colour*=1.-sand*.124;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Palette, grain and tread weights were authored at display contrast.
	// Pigment already uses hardware sRGB decoding, masks stay data.
	float dry_sand=sand*(1.-wet);
	colour*=1.-.26*dry_sand;
	colour*=1.-.10*country*(1.-wet)*near_mix;
	colour*=mix(1.,imprint,.35);
	colour*=1.+dry_sand*near_mix*((ripple-.5)*.24+(grain.r-.5)*.168);
	colour*=1.-.13*prints*(1.-pool)*near_mix;
	// Sand colour is decoded as sRGB. Detail and occlusion are scalar data.
	// Shape the dry response around neutral, leaving pools, wet seams,
	// existing tracks and the horizon outside the extra modulation.
	float free_bed=(1.-track)*(1.-rim)*near_mix*bed_response;
	float grain_response=clamp((palette+.56*surface)*(.51+.50*m.pbr.r),.56,1.3);
	float dry_bed=country*(1.-wet)*(1.-.75*duff)*free_bed;
	colour*=mix(vec3(1.),grain_response*vec3(1.034,.945,.846),dry_bed);
	float face=clamp(.84+1.24*(grain_response-.97)+.23*(ripple-.5)+.086*(grain.r-.5),.44,1.20);
	colour*=mix(vec3(1.),vec3(1.02,.977,.922)*face,dry_sand*free_bed);
#endif
	// Use a screen-derivative surface gradient for real, scale-correct
	// highlights, including under grazing light along the sides of a rut.
	float rough_layer=(detail.b-.5)*country*.0081+(grain.g-.5)*street*.0014-fissure*.003;
	float relief_m=rough_layer+(peel-.5)*cover*.0056+strata*.021+silt*.0048+grooves*.006;
	relief_m+=street*(.005*patch-.006*edge+.001*rubber_load);
	relief_m+=landscape*(m.pbr.z-.5)*mix(.007,.0019,street);
	relief_m+=ridge*.014-damp_line*.026-path*grain.g*.003;
	relief_m+=relief.r*.143+relief.b*(grain.a-.5)*.014;
	relief_m+=build*(.0028*(grain.g-.46)+.0125*(peel-.48));
	vec3 dx=dFdx(VERTEX);
	vec3 dy=dFdy(VERTEX);
	vec3 n=normalize(NORMAL);
	vec3 a=cross(dy,n);
	vec3 b=cross(n,dx);
	float det=dot(dx,a);
	vec3 slope=(dFdx(relief_m)*a+dFdy(relief_m)*b)*sign(det)/max(abs(det),.0000001);
	vec3 bump=(TANGENT*m.dn.x+BINORMAL*m.dn.y)*(.43+.146*near_mix)*landscape;
	bump+=cover*(1.-near_mix)*(.36+.957*crag)*(TANGENT*(macro.r-distant.g)+BINORMAL*(distant.r-macro.b));
	// Catch the light on fault lines away from the contact pass. Keep the
	// same tangent space at neighbouring levels of the clipmap.
	bump+=cover*(1.-near_mix)*(.26+rockface*.72)*vec3(
		(mountains.r-.96)*TANGENT+(distant.b-.51)*BINORMAL);
	// A sub-pixel grain should broaden the specular peak, not blacken
	// alternating two-pixel blocks on grazing gravel. Saturate by length,
	// keeping the slope in the tangent plane even as the camera rotates.
	float width_m=max(length(dx),length(dy));
	float retention=1.-.53*smoothstep(.004,.045,width_m);
	float fine_slope=mix(.342,.54,track)*mix(.91,1.,wet);
	slope*=retention*inversesqrt(1.+dot(slope,slope)/(fine_slope*fine_slope));
	vec3 perturb=bump-slope;
	perturb+=(TANGENT*(grain.r-.5)+BINORMAL*(grain.b-.5))*near_mix*(.63*clod+.35*cracked+.18*exposed);
	perturb*=1.-.45*plunge*wet;
	float sharp=dot(perturb,perturb);
	perturb*=inversesqrt(1.+sharp*mix(3.2,1.14,track));
	NORMAL=normalize(n+perturb*(.21+.706*near_mix)*(1.-.75*pool)*(1.-.445*meniscus));
	float tube=0.;
	float mouth=0.;
	if(street>.01) {
		Bore bay=line_at(place);
		tube=bay.depth;
		mouth=1.-smoothstep(0.,24.,min(bay.ends.x,bay.ends.y));
		colour*=liner_light(bay,d);
	}
	IRRADIANCE=valley_fill(place,world_n,cell_light,tube,mouth);
	ALBEDO=max(colour,vec3(.001));
	ROUGHNESS=clamp(mix(.85-.06*street-.13*prints+.38*(m.pbr.g-.60),.23+.14*grain.b+.27*m.pbr.g,wet)-.09*pool-.083*damp_line-.16*rubber_load-.077*patch*street,.18,1.);
	ROUGHNESS=clamp(ROUGHNESS-.052*skin-.119*meniscus+.256*clod-.114*wet*plunge-.074*swash.a,.163,1.);
	float porous=clamp(duff+.46*country+.38*clay,0.,1.)*(1.-pool)*(1.-max(track,meniscus))*(1.-swash.a);
	ROUGHNESS=mix(ROUGHNESS,clamp(.77+.24*(m.pbr.g-.4)+.11*moss,.69,.97),porous);
	SPECULAR=(1.-.69*porous)*imprint*(.36+.31*wet+.066*meniscus)*(1.-rim*.933);
	ROUGHNESS=mix(min(1.,ROUGHNESS+.073*min(1.,sharp)*(1.-pool)),.93,rim);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// A film and a free water surface are mutually exclusive. Replace only
	// the indirect lobe. The BRDF keeps one Fresnel and one sun highlight.
	RADIANCE=vec4(0.);
	// Asphalt sealant and compacted tracks pick out the low sun. Avoid
	// a second water layer, including at the boundary of the open lake.
	float sealed=street*(.31+.46*patch+.46*rubber_load);
	float burnish=clamp(sealed+track*(.48+.38*wet),0.,1.)*(1.-pool)*near_mix;
	float gleam=burnish*smoothstep(.23,.77,.48*grain.g+.52*detail.r);
	ROUGHNESS=max(.163,ROUGHNESS-.135*burnish-.116*gleam);
	SPECULAR=mix(SPECULAR,.54,burnish);
	ALBEDO*=1.-.135*burnish;
	// In the dry part of the valley modulate the broad sky reflection by
	// canopy visibility. Clear film below replaces this near the water.
	float shelter=clamp(1.-cell_light.a,0.,1.);
	float sealed_path=clamp(street+.57*track,0.,1.)*(1.-pool);
	ROUGHNESS=max(.163,ROUGHNESS-.092*sealed_path*near_mix);
	SPECULAR*=1.-.38*shelter*(1.-wet);
	ALBEDO*=mix(vec3(1.),vec3(.92,.948,.97),sealed_path);
	float film=wet_lobe*smoothstep(.24,.81,wet)*(1.-pool)*near_mix*(1.-clod);
	if(film>.003){
		float coating=clamp(.39+.64*street+.38*track+.23*meniscus,0.,1.);
		float coverage=film*coating;
		vec3 wet_n=normalize(mix(NORMAL,n,.58*coverage));
		NORMAL=wet_n;
		ROUGHNESS=mix(ROUGHNESS,clamp(.204+.127*m.pbr.g+.084*grain.b,.24,.397),coverage);
		vec3 r=normalize(mat3(INV_VIEW_MATRIX)*reflect(-VIEW,wet_n));
		float spread=1.6+4.4*ROUGHNESS;
		vec3 ibl=min(day_radiance(r,spread),vec3(2.42));
		vec3 far_colour=distant_land(place,r,.5,pow(ibl,vec3(1./2.2)));
		vec3 lit=mix(pow(far_colour,vec3(2.2)),vec3(.061,.067,.079),tube);
		vec3 venue=box_environment(place,r,spread,lit,tube);
		RADIANCE=vec4(venue*imprint,coverage);
	}
#endif
}