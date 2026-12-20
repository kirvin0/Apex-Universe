shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Linear authored data. R is short range visibility. G/B are independent
// cosine-weighted daylight responses biased toward the left and right windows.
uniform sampler2D baked_light : filter_linear_mipmap, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 boot_axis = vec4(0.0);
uniform vec3 boot_offset = vec3(0.0);
uniform bool veloce = false;
uniform bool nord = false;
uniform bool tempest = false;
uniform bool kerbside = false;
uniform bool cinder = false;
uniform bool volt = false;
uniform bool pinnacle = false;
uniform bool stratos = false;
uniform bool gtr = false;
uniform bool studio = false;
uniform bool fine = true;
uniform int hardware = 0;
uniform mat4 rest_to_car;
// Flat per triangle, just like the authored finish ID. The pigment and
// surface response remain interpolated (including the Kerbside cage).
varying flat vec4 finish;
varying vec3 baked;
varying vec3 position_in_car;
varying vec3 car_normal;
varying vec3 car_view;
varying vec3 pigment;
varying vec4 surface;

void vertex() {
	int id = hardware > 0 ? hardware : int(round(COLOR.a*255.0));
	baked = hardware > 0 ? vec3(.91,.34,.24) : COLOR.rgb;
	position_in_car = (rest_to_car * vec4(VERTEX,1.)).xyz;
	car_normal = mat3(rest_to_car) * NORMAL;
	car_view = mat3(rest_to_car) * (transpose(mat3(MODELVIEW_MATRIX)) * -(MODELVIEW_MATRIX * vec4(VERTEX,1.)).xyz);
	VERTEX += boot_offset * smoothstep(0.0, 1.0, dot(vec4(VERTEX, 1.), boot_axis));
	// sRGB pigment, metal fraction / roughness / grain amplitude / cloth sheen.
	vec3 tint = vec3(.178,.174,.18);
	surface = vec4(.0,.56,.47,.12);
	switch (id) {
		case 2: tint=vec3(.195,.19,.196); surface=vec4(.0,.88,.53,.74); break;
		case 3: tint=vec3(.99,.401,.071); surface=vec4(.0,.62,.56,.43); break;
		case 4: tint=vec3(.099,.106,.12); surface=vec4(.035,.43,.20,.02); break;
		case 5: tint=vec3(.286,.534,.72); surface=vec4(.34,.31,.11,.015); break;
		case 6: tint=vec3(.936,.926,.893); surface=vec4(.17,.37,.09,.0); break;
		case 7: tint=vec3(.68,.675,.67); surface=vec4(.68,.34,.08,.0); break;
		case 8: tint=vec3(.78,.765,.75); surface=vec4(.87,.175,.038,.0); break;
		case 9: tint=vec3(.06,.063,.071); surface=vec4(.0,.8,.42,.02); break;
		case 10: tint=vec3(.248,.25,.27); surface=vec4(.55,.38,.16,.0); break;
		case 11: tint=vec3(.859,.106,.06); surface=vec4(.11,.24,.048,.0); break;
		case 12: tint=vec3(.29,.585,.818); surface=vec4(.0,.76,.14,.38); break;
		case 13: tint=vec3(.71,.7,.664); surface=vec4(.0,.75,.19,.48); break;
		case 14: tint=vec3(.141,.136,.14); surface=vec4(.0,.54,.56,.25); break;
		case 15: tint=vec3(.16,.16,.178); surface=vec4(.14,.46,.32,.01); break;
		case 16: tint=vec3(.61,.20,.04); surface=vec4(.0,.71,.3,.22); break;
		case 17: tint=vec3(.117,.112,.127); surface=vec4(.0,.95,.77,.24); break;
		case 18: tint=vec3(.914,.326,.029); surface=vec4(.0,.67,.53,.47); break;
		case 19: tint=vec3(.017,.018,.024); surface=vec4(.0,.5,.0,.0); break;
		case 20: tint=vec3(.986,.97,.94); surface=vec4(.06,.47,.08,.0); break;
	}
	if (veloce) {
		if (id == 3 || id == 18) tint=vec3(.066,.335,.73);
		if (id == 5) { tint=vec3(.057,.234,.518); surface=vec4(.49,.26,.09,.015); }
		if (id == 12) tint=vec3(.18,.49,.876);
		if (id == 2) tint=vec3(.201,.207,.227);
	}
	if (nord) {
		if (id == 3 || id == 18) tint=vec3(.966,.999,.042);
		if (id == 5) { tint=vec3(.223,.227,.25); surface=vec4(.47,.35,.13,.012); }
		if (id == 6) tint=vec3(.92,.983,.024);
		if (id == 12) tint=vec3(.592,.601,.615);
		if (id == 2) tint=vec3(.175,.176,.198);
	}
	if (volt) {
		// 08/B: black nappa, matte microsuede, woven door inserts and
		// perforated graphite seats. Keep belts distinct from light pipes.
		if (id==1) { tint=vec3(.112,.124,.144); surface=vec4(.0,.57,.28,.09); }
		if (id==2) { tint=vec3(.142,.153,.177); surface=vec4(.0,.82,.39,.34); }
		if (id==3 || id==18) { tint=vec3(.023,.53,.515); surface=vec4(.0,.68,.26,.12); }
		if (id==5) { tint=vec3(.099,.116,.135); surface=vec4(.32,.33,.09,.014); }
		if (id==7) { tint=vec3(.53,.56,.59); surface=vec4(.78,.32,.046,0.); }
		if (id==12) { tint=vec3(.045,.65,.63); surface=vec4(.09,.31,.06,.0); }
		if (id==13) { tint=vec3(.154,.17,.19); surface=vec4(.36,.48,.12,.02); }
		if (id==15) { tint=vec3(.152,.163,.182); surface=vec4(.03,.78,.22,.21); }
		if (id==16) { tint=vec3(.094,.099,.115); surface=vec4(.0,.56,.27,.12); }
		if (id==17) { tint=vec3(.211,.224,.247); surface=vec4(.0,.67,.23,.17); }
		if (id==19) surface=vec4(.03,.30,.015,.0);
	}
	if (cinder) {
		if (id==3 || id==18) tint=vec3(1.,.392,.044);
		if (id==5) { tint=vec3(.185,.182,.198); surface=vec4(.34,.34,.15,.028); }
		if (id==12) tint=vec3(.98,.388,.092);
		if (id==2) tint=vec3(.152,.154,.161);
	}
	if (kerbside) {
		vec3 p=position_in_car;
		if (id==1) { tint=vec3(.117,.139,.161); surface=vec4(.06,.61,.41,.035); }
		if (id==2) { tint=vec3(.187,.202,.215); surface=vec4(.0,.83,.62,.47); }
		if (id==3 || id==18) {
			tint=vec3(.61,.837,.156);
			// Powder-coated cage, foam above the windscreen, fabric belts.
			if (p.y>1.41 || abs(p.x)>.50 || p.z<-.65) {
				tint=vec3(.29,.397,.141);
				surface=vec4(.43,.34,.10,.01);
				if (p.y>1.43 && p.z>0.) {
					tint=vec3(.089,.104,.116);
					surface=vec4(.0,.8,.41,.06);
				}
			}
		}
		if (id==4) tint=vec3(.072,.086,.102);
		if (id==5) { tint=vec3(.223,.26,.285); surface=vec4(.51,.33,.13,.012); }
		if (id==7) tint=vec3(.48,.52,.57);
		if (id==12) tint=vec3(.60,.79,.19);
		if (id==17) tint=vec3(.119,.14,.15);
	}
	if (pinnacle) {
		if (id==3 || id==18) { tint=vec3(.015,.63,.604); surface=vec4(.015,.67,.34,.19); }
		if (id==5) { tint=vec3(.105,.113,.132); surface=vec4(.34,.36,.10,.018); }
		if (id==12) tint=vec3(.028,.705,.695);
		if (id==2) { tint=vec3(.119,.122,.136); surface=vec4(.0,.84,.38,.49); }
		if (id==1) { tint=vec3(.146,.15,.166); surface=vec4(.0,.68,.26,.12); }
		if (id==7) { tint=vec3(.565,.578,.602); surface=vec4(.74,.32,.055,.0); }
		if (id==8) { tint=vec3(.78,.789,.806); surface=vec4(.94,.157,.025,.0); }
	}
	if (gtr) {
		if (id==3 || id==18) tint=vec3(.817,.867,.008);
		if (id==12) tint=vec3(.74,.799,.051);
		if (id==16) tint=vec3(.97,.38,.008);
		if (id==11) tint=vec3(.78,.011,.003);
	}
	if (stratos) {
		if (id==3 || id==18) tint=vec3(.554,.249,.812);
		if (id==12) tint=vec3(.745,.508,.92);
	}
	if (tempest) {
		if (id == 3 || id == 18) tint=vec3(.984,.691,.079);
		if (id == 16) tint=vec3(.744,.42,.04);
		if (id == 12) tint=vec3(.967,.664,.082);
		if (id == 5) { tint=vec3(.14,.15,.167); surface=vec4(.30,.39,.2,.04); }
	}
	// Pick the grain/nap weights once for this material. The actual
	// anisotropic texture, normal and lighting still run at full resolution.
	bool strap = id==3 || id==18;
	bool woven = id==2 || id==17 || strap;
	vec2 weights = surface.x>.52 ? vec2(.044,.111) : vec2(.29,.19);
	if (woven) weights = strap ? vec2(.23,.27) : vec2(.214,.47);
	finish = vec4(float(id),weights,float(woven));
	pigment = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));
}

// Broad angular reflections of the glazing and the bright upper roof trim.
// Use car-space directions, so specular bands follow the eye on inspection.
vec3 glazing(vec3 p, vec3 r, float rough) {
	float spread = .061 + rough*.33;
	vec2 side_hit = p.yz + r.yz * (.9 - p.x*sign(r.x))/max(.001,abs(r.x));
	float side = 1.0-smoothstep(.195-spread,.195+spread,abs(side_hit.x-1.144));
	side *= 1.0-smoothstep(.837-spread,.837+spread,abs(side_hit.y+.29));
	float divider = 1.0-smoothstep(.018,.019+spread,abs(side_hit.y+.675));
	float lip = 1.0-smoothstep(.0,.024+spread,abs(side_hit.x-1.30));
	side *= 1.0-.76*divider;
	vec2 q = p.xy + r.xy*(.781-p.z)/max(.001,r.z);
	float windshield = (1.0-smoothstep(.205-spread,.205+spread,abs(q.y-1.158))) *
		(1.0-smoothstep(.705-spread,.705+spread,abs(q.x)))*step(.0,r.z);
	float roof = smoothstep(.5,.91,r.y);
	float ground = max(.0, -r.y);
	vec3 sky = vec3(.81,.914,1.)*side*1.04 + vec3(1.,.945,.84)*windshield*.77;
	// The cabin also returns some light through the hatch, especially on
	// polished metal. Keep the brightest band on the rolled edges.
	float hatch = smoothstep(.44,.96,-r.z)*(1.-smoothstep(.06,.32+rough,abs(r.y-.24)));
	vec3 bounce = vec3(.101,.106,.12) + .32*roof + .061*ground + vec3(.52,.56,.63)*hatch;
	return sky + bounce + vec3(1.,.94,.83)*lip*side*(1.0-rough);
}

void fragment() {
	vec3 light = baked;
	if (UV2.x > .00001 && hardware==0) {
		light = texture(baked_light, UV2).rgb;
	}
	float occlusion = clamp(light.x,0.,1.);
	float radiance = dot(light.yz, studio ? vec2(.87,.55) : vec2(.73,.55));
	float visibility = .19 + .81*occlusion;
	vec3 incoming = vec3(1.04,.995,.95)*light.g + vec3(.78,.92,1.14)*light.b;
	float edge_cos = 1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float rim = edge_cos*edge_cos*edge_cos;
	int id = int(finish.x+.5);
	bool strap = id==3 || id==18;
	bool metal = surface.x>.52;
	float rough = surface.y;
	vec2 uv = UV;
	if (hardware>0) uv=vec2(position_in_car.x + position_in_car.z,position_in_car.y)*7.94;
	if (metal) uv *= vec2(.27,2.1);
	vec4 pattern = texture(detail,uv)*2.-1.;
	float nap = pattern.a;
	float thread = pattern.b;
	float grain = dot(pattern.rg,vec2(.71,.47));
	bool woven = finish.w>.5;
	float tone = (woven ? thread : grain)*finish.y + nap*finish.z;
	if (id==5 || id==6 || id==20) tone *= .39;
	vec3 base = pigment*(1.0+tone);
	if ((tempest || kerbside || cinder || volt) && fine && id==5) {
		vec2 weave = vec2(uv.x+uv.y,uv.x-uv.y)*34.;
		float gain=1.-smoothstep(.16,.56,length(fwidth(weave)));
		base *= 1.+.23*gain*sin(6.283*weave.x)*sin(3.142*weave.y);
	}
	// Directional two-over-two twill. Fade to the resin tint before
	// the bundle width drops below a pixel, including oblique angles.
	if (pinnacle && fine && id==5) {
		vec2 bundles=vec2(uv.x+uv.y,uv.x-uv.y)*21.0;
		float fade=1.-smoothstep(.42,1.65,length(fwidth(bundles)));
		vec2 fiber=fract(bundles);
		float warp=step(2.,mod(floor(bundles.x)-floor(bundles.y),4.));
		float strand=mix(fiber.x,fiber.y,warp);
		float lobe=sin(strand*3.141593);
		float twill=(warp-.5)*.49+(lobe-.64)*.42;
		base *= 1.+fade*twill;
		rough-=fade*twill*.15;
	}
	if (pinnacle && strap && fine) {
		float band=sin(uv.x*201.1)*sin(uv.y*402.1);
		base*=1.+.17*band*(1.-smoothstep(.004,.016,length(fwidth(uv))));
	}
	if (strap && studio) base *= vec3(.91,.855,.83);
	vec2 bump = pattern.rg;
	if (woven) bump = pattern.ba;
	if (metal) bump = vec2(grain*.21,nap);
	// One staggered acoustic pattern at two physical pitches. Remove the
	// dimple normal before the holes drop below a pixel, preserving mean tone.
	if ((volt || kerbside) && (id==17 || id==16 || id==13) && fine) {
		vec2 cell=uv*(id==17 ? 24.0 : 32.0);
		float footprint=length(fwidth(cell));
		float fade=1.-smoothstep(.26,.87,footprint);
		cell.x+=.5*mod(floor(cell.y),2.);
		vec2 offset=fract(cell)-.5;
		float radius=id==13 ? .31 : .166;
		float dist=length(offset);
		float bevel=max(.036,.4*footprint);
		float hole=1.-smoothstep(radius-bevel,radius+bevel,dist);
		base*=1.-.84*mix(3.14159*radius*radius,hole,fade);
		bump+=offset*8.*fade*(1.-smoothstep(.01,.085,abs(dist-radius)));
	}
	if (volt && id==15 && fine) {
		vec2 plies=vec2(uv.x+uv.y,uv.x-uv.y)*31.;
		float gain=1.-smoothstep(.22,.91,length(fwidth(plies)));
		base*=1.+.21*gain*sin(6.283*plies.x)*cos(3.142*plies.y);
	}
	vec3 n = normalize(car_normal);
	vec3 v = normalize(car_view);
	vec3 reflected = reflect(-v,n);
	if (metal) reflected.y += (grain*.013+nap*.008);
	vec3 reflectance = glazing(position_in_car,reflected,rough);
	if (fine) {
		NORMAL_MAP = vec3(.5+.5*bump,1.);
		NORMAL_MAP_DEPTH = surface.z;
	}
	ROUGHNESS = clamp(rough-.093*grain-.047*nap,.14,.97);
	METALLIC = surface.x;
	SPECULAR = mix(.29,.46,surface.x)*visibility;
	ALBEDO = base*visibility*(.48+.45*radiance);
	float edge = .20+.80*rim;
	vec3 diffuse = base*(vec3(.094)+incoming*.26);
	vec3 soft = vec3(.34,.38,.45)*surface.w*(rim+.22)*(.48+nap*.37);
	vec3 glints = reflectance * (surface.x*.47 + edge*(1.-rough)*.36);
	vec3 bounce = ((1.-surface.x)*diffuse + soft + glints)*visibility;
	if (studio) {
		// In the garage, broad softboxes reach the sides of the tunnel
		// and the front of the metal pedal pads via the open windows.
		float fill = max(dot(n,vec3(.39,.73,-.56)),0.);
		float rake = pow(max(dot(n,vec3(-.84,.46,-.28)),0.),3.);
		bounce += visibility * (base * (.14 + .26*fill + .23*rake)
			+ vec3(.048,.056,.069) * (rake+rim) * (1.-rough*.5));
	}
	if (id==5 || id==6) {
		CLEARCOAT = .31;
		CLEARCOAT_ROUGHNESS = .25;
	}
	if (pinnacle) {
		if (id==5) bounce *= .57;
		if (id==7) bounce *= vec3(.64,.665,.69);
		if (id==8) bounce *= .86;
		if (id==12) bounce+=(gtr?vec3(.076,.077,.003):stratos?vec3(.062,.014,.108):vec3(.003,.128,.116))*visibility;
		if (strap) bounce*=.69;
	}
	if (studio && metal) bounce *= .88;
	if (kerbside) {
		if (metal) bounce*=vec3(.65,.71,.76);
		if (strap) bounce*=.48;
		if (id==3 && position_in_car.y>1.43 && position_in_car.z>0.) bounce*=.4;
		if (id==2) bounce+=vec3(.017,.023,.029)*rim*visibility;
	}
	if (id==20) bounce += vec3(.16);
	if (volt) {
		if (id==12) bounce+=vec3(.006,.278,.27)*visibility;
		if (id==19 || id==13) bounce*=.48;
		if (strap) bounce*=.62;
	}
	if (volt || kerbside || (pinnacle && !stratos && !gtr)) {
		// Brushed faces catch a narrow streak across the satin finish.
		if (id==7) {
			float line=1.-smoothstep(.0,.23,abs(reflected.y-.17));
			bounce=bounce*vec3(.73,.765,.8)+line*.083*visibility;
		}
		if (id==5) {
			CLEARCOAT=.44;
			CLEARCOAT_ROUGHNESS=.19;
			bounce+=reflectance*rim*.081*visibility;
		}
	}
	EMISSION = OUTPUT_IS_SRGB ? bounce : bounce*bounce;
}
