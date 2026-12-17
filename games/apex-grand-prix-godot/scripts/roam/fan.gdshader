shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform float sim_clock = 1.;
uniform vec3 sun_vector = vec3(.6,.7,.35);
uniform sampler3D eddies : filter_linear,repeat_enable;
varying vec3 local;

varying flat vec3 mineral;
varying flat vec4 air;
varying float free_water;
void vertex() {
	float t=max(.0,sim_clock-MODEL_MATRIX[0].x);
	float life=max(.025,MODEL_MATRIX[1].y);
	float u=UV.x*2.-1.;
	float v=UV.y;
	float a=t/life;
	float width=MODEL_MATRIX[2].z;
	vec3 centre=MODEL_MATRIX[3].xyz;
	vec3 velocity=INSTANCE_CUSTOM.xyz;
	float seed=fract(float(INSTANCE_ID)*.356942+floor(MODEL_MATRIX[0].x)*.31);
	float speed=length(velocity);
	float grain=1.-step(.32,COLOR.a);
	float wet=step(.73,COLOR.a);
	float angle=INSTANCE_CUSTOM.w;
	vec2 radial=vec2(cos(angle),sin(angle));
	vec2 tangent=vec2(radial.y,-radial.x);
	float drag=1.28+seed*1.33+.94*grain;
	float travel=(1.-exp(-drag*t))/drag;
	float lace=sin(u*5.36+seed*21.43)*.090+sin(9.45*u+4.4*seed)*.088;
	float curl=1.-.52*smoothstep(.57,1.3,a+v*.345);
	float power=v*(1.-.57*u*u)*(1.+v*lace);
	vec3 point=centre;
	vec2 outward=velocity.xz*travel;
	point.xz+=outward*(.46+.62*power*curl+.148*lace);
	float breadth=width*(.63+.52*v)+speed*travel*(.243+.05*seed);
	point.xz+=tangent*u*breadth+radial*(.1-.08*u*u);
	float h=velocity.y*travel*power-4.905*t*t;
	point.y+=h+.024;
	free_water=h;
	float life_scale=smoothstep(.0,.018,t+.004)*(1.-smoothstep(.59,1.,a));
	vec3 camera=(VIEW_MATRIX*vec4(point,1.)).xyz;
	air=vec4(life_scale,grain,wet,a);
	vec3 sheet=(VIEW_MATRIX*vec4(centre,1.)).xyz;
	local=vec3(u*(.767+.39*v),v*.867-.329*a,seed*24.8+a*.166);
	mineral=COLOR.rgb;
	VERTEX=mix(sheet,camera,step(.003,life_scale));
}
void fragment() {
	float t=air.w;
	float grain=air.y;
	float wet=air.z;
	float band=UV.x*(1.-UV.x)*4.;
	float liquid=air.x*smoothstep(-.011,.036,free_water+.018)*smoothstep(.51,1.08,-VERTEX.z);
	if(liquid<.005)discard;
	float large=texture(eddies,local*.463).r;
	float fine=texture(eddies,local*1.528).r;
	float beads=texture(eddies,local*4.85).r;
	float noise=large*.52+fine*.33+beads*.15;
	// Feather before the tessellated lip. Break the thinning wall into
	// ligaments, then droplets. No persistent polygonal silhouette.
	float wet_height=UV.y+(.52-noise)*.53+(.48-beads)*.36;
	float eroded=1.-smoothstep(.42,.93,wet_height+.19*t);
	float tear=smoothstep(.22,.80,noise+(beads-.5)*1.02+(fine-.5)*.49);
	float edge=1.-smoothstep(.72,1.,UV.y);
	float opacity=mix(tear,.74+.21*noise,.62*grain+.21*(1.-t))*liquid*band*edge*eroded;
	if(opacity<.003)discard;
	vec3 normal=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	vec3 view=normalize(-VERTEX);
	vec3 light=mat3(VIEW_MATRIX)*sun_vector;
	vec3 spray_normal=normalize(normal+vec3(fine-.49,beads-.52,noise-.53)*2.5);
	float glint=pow(abs(dot(spray_normal,normalize(view+light))),12.)*wet;
	float rim=clamp(1.-abs(dot(view,normal)),.0,1.);
	float foam=smoothstep(.41,.69,fine+.72*(beads-.5)+.113*UV.y);
	float sky=.63+.12*abs(dot(spray_normal,light))+.39*noise+.12*rim;
	ALBEDO=mineral*(sky+.286*foam*wet)+vec3(.817,.839,.888)*(.37*glint+.113*foam*wet);
	ALPHA=opacity*(.84-.278*grain-.037*wet);
}