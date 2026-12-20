// The terrain is splatted by contact IDs. Each scanned material carries
// its real scale, median reflectance and independent PBR response.
uniform sampler2D sediment : filter_nearest, repeat_disable;
uniform sampler2DArray pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray micron : filter_linear_mipmap,repeat_enable;
uniform sampler2DArray occlusion : filter_linear_mipmap,repeat_enable;

const vec4 BEDS[10]=vec4[10](
	vec4(.1373,.1216,.1137,2.52),vec4(.2078,.1922,.1804,3.54),
	vec4(.5804,.5176,.4118,3.09),vec4(.4196,.3569,.2706,3.08),
	vec4(.4353,.3843,.2471,2.52),vec4(.4275,.3804,.3137,2.3),
	vec4(.3098,.2745,.2235,1.94),vec4(.5176,.4157,.3216,5.25),
	vec4(.5608,.4471,.2353,3.001),vec4(.5765,.4392,.302,2.48)
);
const int BINDINGS[13]=int[13](0,0,1,2,3,3,4,4,5,5,6,6,5);

struct Micro {
	vec3 ratio;
	vec2 dn;
	vec3 pbr;
};
Micro quarry(int ix,vec2 uv,vec2 dx,vec2 dy) {
	vec4 bed=BEDS[ix];
	vec3 p=vec3(uv/bed.w,float(ix<8?ix:ix+11));
	vec2 x=dx/bed.w;
	vec2 y=dy/bed.w;
	vec3 rough=textureGrad(occlusion,p,x,y).rgb;
	vec3 albedo=textureGrad(pigment,p,x,y).rgb;
	vec3 reference=OUTPUT_IS_SRGB ? bed.rgb : pow(bed.rgb,vec3(2.16));
	vec3 ratio=clamp(albedo/reference,vec3(.11),vec3(2.35));
	vec2 n=textureGrad(micron,p,x,y).rg*2.-1.;
	Micro m;
	m.dn=n;
	m.pbr=rough;
	m.ratio=ratio;
	return m;
}
// Fine deposits on top of the underlying bed are lost from wheel paths.
Micro litter(Micro base,vec2 xz,int id,float amount) {
	vec2 x=dFdx(xz),y=dFdy(xz);
	if(amount<.003)return base;
	Micro layer=quarry(id,xz,x,y);
	float cut=layer.pbr.b-base.pbr.b;
	float w=smoothstep(.04,.94,amount+cut*.71*smoothstep(.0,.17,amount));
	// Keep the autumnal hue of dead needles in the source scan.
	vec3 tint=id==8?vec3(1.156,.98,.723):vec3(.976,.953,.927);
	layer.ratio*=OUTPUT_IS_SRGB?tint:pow(tint,vec3(2.16));
	base.ratio=mix(base.ratio,layer.ratio,w);
	base.dn=mix(base.dn,layer.dn,w);
	base.pbr=mix(base.pbr,layer.pbr,w);
	return base;
}
Micro surface_detail(vec3 p,vec2 id,float d,vec3 n,float breakup) {
	int code=int(id.r*255.+.5);
	int a=BINDINGS[min(12,code%16)];
	int b=BINDINGS[min(12,code/16)];
	float blend=smoothstep(.02,.98,id.g+(breakup-.5)*.51);
	vec2 at=p.xz;
	float incline=abs(n.y);
	if (incline<.84 && a==2) {
		at=vec2(dot(p.xz,vec2(.773,.624)),p.y+.26*dot(p.xz,vec2(-.624,.773)));
		a=7;
	}
	// A second orientation is sampled only nearby. The rotation is undone
	// on its normal. Low spatial frequencies are baked in survey space.
	vec2 dx=dFdx(at),dy=dFdy(at);
	// Keep roughness all the way to the horizon. Pigment and normal are
	// fully replaced by the surveyed layers beyond the landscape blend.
	bool paired=b!=a && blend>.001;
	if (d>=156.) {
		Micro far_bed;
		far_bed.ratio=vec3(1.);
		far_bed.dn=vec2(0.);
		float s=BEDS[a].w;
		far_bed.pbr=textureGrad(occlusion,vec3(at/s,float(a)),dx/s,dy/s).rgb;
		if(paired){
			s=BEDS[b].w;
			vec3 other=textureGrad(occlusion,vec3(at/s,float(b)),dx/s,dy/s).rgb;
			far_bed.pbr=mix(far_bed.pbr,other,blend);
		}
		return far_bed;
	}
	if(paired && blend>=1.)return quarry(b,at,dx,dy);
	Micro m=quarry(a,at,dx,dy);
	if (paired) {
		Micro next=quarry(b,at,dx,dy);
		m.ratio=mix(m.ratio,next.ratio,blend);
		m.dn=mix(m.dn,next.dn,blend);
		m.pbr=mix(m.pbr,next.pbr,blend);
	} else if (grade>=2 && d<89. && breakup>.19) {
		mat2 spin=mat2(vec2(.686,-.7276),vec2(.7276,.686));
		Micro other=quarry(a,spin*at*1.314,spin*dx*1.314,spin*dy*1.314);
		float w=(1.-smoothstep(47.,89.,d))*smoothstep(.19,.81,breakup)*.77;
		m.ratio=mix(m.ratio,other.ratio,w);
		m.dn=mix(m.dn,transpose(spin)*other.dn,w);
		m.pbr=mix(m.pbr,other.pbr,w);
	}
	return m;
}
