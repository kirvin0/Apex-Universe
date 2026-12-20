shader_type spatial;
#include "res://scripts/presentation/authored_colour.gdshaderinc"
// Finite deposit over the existing BRDF. Clear areas retain the original
// material, including carbon, metal flakes, liveries and probe reflections.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
uniform sampler2D spatters : filter_linear_mipmap,repeat_enable;
#include "res://scripts/roam/deposit.gdshaderinc"
#include "res://scripts/presentation/pressed_metal.gdshaderinc"
uniform vec3 wheelbase;
uniform vec4 mud;
uniform vec4 damp;
uniform vec4 sand;
uniform vec4 rearward;
uniform vec4 collar;
uniform int casing = -1;
varying vec3 local;
varying vec3 local_n;
void vertex() {
	local=deposit_frame(VERTEX,1.);
	if (press_count>0) {
		mat3 axes=transpose(mat3(deposit_x.xyz,deposit_y.xyz,deposit_z.xyz));
		press_sheet(axes,local,COLOR.r,VERTEX,NORMAL);
	}
	local_n=normalize(deposit_frame(NORMAL,0.));
	// A submillimetre offset prevents equal-Z rejection on packed wheels.
	VERTEX+=NORMAL*.00029;
}


// Bake no sun into the deposit. Resolve a continuous surface gradient on
// the dominant projection, at a constant physical scale when close and at
// least a pixel wide when distant. Differentiating a sharp alpha test on
// screen instead makes a 2 by 2 specular grid on the rotating wheel.
vec3 sediment_normal(vec3 v,vec3 n,vec2 uv,float crust,float film,float drop) {
	vec2 x=dFdx(uv), y=dFdy(uv);
	float footprint=max(length(x),length(y));
	float r=clamp(max(.00112,footprint*.71),.00112,.018);
	vec2 step_uv=vec2(r,0.);
	float lod=clamp(log2(935.*footprint+.15),.17,5.);
	vec4 x_span=textureLod(spatters,uv+step_uv.xy,lod)-textureLod(spatters,uv-step_uv.xy,lod);
	vec4 y_span=textureLod(spatters,uv+step_uv.yx,lod)-textureLod(spatters,uv-step_uv.yx,lod);
	vec4 shape=vec4(.00159*max(crust,film*.38),.00156*crust,.00046*crust,.00059*drop);
	vec2 gradient=vec2(dot(x_span,shape),dot(y_span,shape))/(2.*r);
	vec3 u=dFdx(v), w=dFdy(v);
	vec3 a=cross(w,n), b=cross(n,u);
	float det=dot(a,u);
	vec3 slope=(a*dot(x,gradient)+b*dot(y,gradient))*(sign(det)/max(1e-10,abs(det)));
	slope*=smoothstep(.06,.36,abs(dot(n,normalize(v))))*(1.-smoothstep(.01,.06,footprint));
	return normalize(n-slope*inversesqrt(1.+dot(slope,slope)*1.41));
}

void fragment() {
	vec3 p=local;
	vec4 share;
	float catchment;
	float exposure;
	vec4 clay;
	vec4 grains;
	vec4 varnish;
	vec4 tide;
	vec2 uv;
	if (casing>=0) {
		share=vec4(0.);
		share[casing]=1.;
		float radial=length(p.yz)/wheelbase.z;
		vec2 layer=p.yz+p.x*vec2(.55,.41);
		// Blend tangent projections over the shoulder. There is no seam
		// through either the rotating tread or the alloy.
		vec3 n=abs(local_n);
		float crown=1.-smoothstep(.19,.86,n.x);
		float belt=smoothstep(.22,.78,n.y);
		float offset=float(casing)*.203;
		clay=mix(texture(spatters,layer*1.41+offset),
			mix(texture(spatters,p.xy*1.46-offset),texture(spatters,p.xz*1.41+offset),belt),crown);
		grains=texture(spatters,layer.yx*3.926+offset);
		varnish=texture(spatters,layer*.773-offset);
		uv=mix(layer*1.41+offset,belt>.5?p.xz*1.41+offset:p.xy*1.46-offset,step(.5,crown));
		tide=grains;
		catchment=.35+.44*smoothstep(.17,.95,radial);
		exposure=.56;
	} else {
		// Corner order FL FR RL RR. Drive carries the front spray towards
		// the sills. Reverse sends the rear jet along the doors instead.
		float side=smoothstep(-.40,.40,p.x);
		float sidewall=abs(local_n.x);
		float edge=abs(p.x)/wheelbase.x;
		float r=p.z+wheelbase.y;
		float f=p.z-wheelbase.y;
		float direction=mix(mix(rearward.w,rearward.z,side),mix(rearward.y,rearward.x,side),smoothstep(-.40,.40,p.z));
		float front=smoothstep(-.67,.67,p.z+(direction-.50)*1.13);
		share=vec4(side*front,(1.-side)*front,side*(1.-front),(1.-side)*(1.-front));
		float rise=dot(collar,share);
		float rim=1.-smoothstep(.30,.89,min(abs(f),abs(r)));
		float tail=smoothstep(.9,1.56,abs(p.z))*mix(1.-direction,direction,1.-smoothstep(-.54,.54,p.z));
		float aim=mix(r,f,front)*(1.-2.*direction);
		float enclosed=(1.-smoothstep(.73,.97,edge))*(1.-smoothstep(.47,.79,abs(p.z)/wheelbase.y));
		enclosed*=smoothstep(.038,.19,p.y);
		float exposed=smoothstep(.24,.89,edge);
		float height=(.46+.33*rim+.17*sidewall)*(.51+rise*.83)+.207*tail;
		float jet=exp(-abs(p.y-.076-.33*aim)*5.7)*smoothstep(-.33,.46,aim);
		catchment=(1.-smoothstep(.047,height+.28,p.y))*(.33+.291*exposed+.24*rim+.18*tail+.22*jet);
		exposure=(1.-enclosed)*(1.-smoothstep(.11,.91+rise*.49,p.y-.27*tail));
		catchment*=1.-enclosed;
		// An anchored, overlapping spray pattern. Its texture cannot swim
		// when the suspension pitches or a different wheel starts digging.
		vec2 flank=vec2(-p.z,p.y+.277*p.z+.11*(p.z-wheelbase.y)*p.y);
		vec2 end=vec2(p.x,p.y-.19*abs(p.x));
		vec2 s=vec2(side*.492,side*.138);
		vec3 w=pow(abs(local_n),vec3(3.));
		w/=max(.001,w.x+w.y+w.z);
		// Only low spatial frequencies bend the fans. In particular
		// the projected offset must also vary in Y along door skins.
		vec2 bend=vec2(p.z*.41+p.x*.374,p.y*.65+p.x*.206);
		vec2 swell=textureLod(spatters,bend+s,4.42).gb-.5;
		vec2 flank_uv=flank*vec2(.913,1.22)+s+swell*vec2(.078,.16);
		vec2 panel_uv=end.yx*vec2(.938,1.15)-swell.yx*.067;
		vec2 top_uv=p.zx*1.157+s;
		vec4 jets=texture(spatters,flank_uv);
		vec4 rear=texture(spatters,panel_uv);
		vec4 top=texture(spatters,top_uv);
		uv=w.x>max(w.z,w.y)?flank_uv:(w.z>w.y?panel_uv:top_uv);
		clay=jets*w.x+rear*w.z+top*w.y;
		grains=texture(spatters,vec2(p.z*.719-p.x*.69,p.y+.39*p.x+.16*p.z)*3.736+s);
		varnish=texture(spatters,vec2(p.z+p.x,-p.y+.104*p.z)*vec2(.637,.834)-s);
		tide=texture(spatters,vec2(p.z-p.x+.035*p.y,p.y)*vec2(1.13,1.36)+s);
	}
	float film=dot(mud,share);
	float wet=dot(damp,share);
	float powder=dot(sand,share);
	float drying=smoothstep(.08,.58,1.-wet);
	float spread=clamp(.19+.71*varnish.g+.42*clay.g+.16*clay.b,.13,1.41);
	float amount=film*exposure;
	float thick=film*catchment;
	float stripe=thick*(.72+spread*.456)+.644*pow(max(.0,clay.r),1.12)*sqrt(amount);
	float base=clamp(thick*(spread+.15),0.,1.);
	float pebble=clamp(.84*clay.r+.54*grains.r+.44*varnish.r,0.,1.);
	float runoff=smoothstep(.68,.94,tide.b)*(.64*tide.g+.321);
	float fissure=grains.g*.4+clay.g*.38+varnish.g*.22;
	float edge=stripe*1.14+.448*(fissure-.48)+.12*grains.r-.21*drying*(1.-pebble);
	float crust=smoothstep(.19,.527,edge)*smoothstep(.008,.165,amount);
	float lint=amount*smoothstep(.2,.82,pebble);
	float sticky=clamp(.154*base+.68*crust+.76*lint+.246*runoff*amount+.147*stripe,0.,.97);
	float bead=wet*exposure*(.58*tide.a+.301*grains.a);
	NORMAL=sediment_normal(VERTEX,normalize(NORMAL),uv,crust,amount,wet*exposure);
	vec3 soil=mix(vec3(.258,.185,.105),vec3(.091,.059,.044),wet);
	soil=mix(soil,vec3(.429,.342,.231)*(.98-.54*wet),powder);
	float dried=mix(.92,1.13,drying);
	float collar_edge=4.*crust*(1.-crust);
	vec3 diffuse=soil*(.37+.66*fissure+.42*grains.b+.15*clay.b+.115*collar_edge)*dried;
	ALBEDO=mix(vec3(.136,.172,.194),diffuse,smoothstep(.0,.19,sticky));
	float dry_line=.17*collar_edge*(1.-wet);
	ROUGHNESS=clamp(mix(.89,.456,wet*(1.-.49*powder))+.12*(grains.b-.51)-.109*clay.r-.24*bead+dry_line,.242,.934);
	SPECULAR=.17+.301*wet;
	// Loose grit forms a thin dusty veil, concentrated near the footprint.
	// Keep the clean livery visible through it. The hard splat silhouette
	// appears only where water binds the grains or clay reached the panel.
	float dry_grit=smoothstep(.22,.91,powder)*(1.-smoothstep(.16,.53,wet));
	float powder_layer=pow(max(.0,thick),.79)*(.62+.52*fissure+.148*grains.r+.17*clay.r);
	powder_layer=min(.716,powder_layer);
	ALBEDO=mix(ALBEDO,vec3(.405,.325,.203)*(.62+.61*fissure+.227*grains.b),dry_grit);
	ALBEDO=art_to_scene(ALBEDO);
	ROUGHNESS=mix(ROUGHNESS,.92,dry_grit);
	SPECULAR=mix(SPECULAR,.09,dry_grit);
	ALPHA=max(mix(sticky,powder_layer,dry_grit),bead*.49);
	if(ALPHA<.009) discard;
}
