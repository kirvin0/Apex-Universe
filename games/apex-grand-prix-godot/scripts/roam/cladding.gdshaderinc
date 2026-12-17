// The same physical projection and PBR maps on a Blender instance and a
// terrain-aligned span. All wavelengths are in metres. Take derivatives in
// uniform flow so thin ribs and bevels cannot select a random mip.
uniform sampler2DArray pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray micron : filter_linear_mipmap,repeat_enable;
uniform sampler2DArray occlusion : filter_linear_mipmap,repeat_enable;
struct SurfaceFrame {
	vec3 ds;
	vec3 dt;
	vec3 n;
	vec2 du;
	vec2 dv;
	float sign_v;
};
struct Coating {
	vec3 albedo;
	vec3 normal;
	float ambient;
	float gloss_loss;
	float relief;
};
SurfaceFrame projection(vec3 p,vec3 n,vec2 coord){
	SurfaceFrame f;
	vec3 a=dFdx(p);
	vec3 b=dFdy(p);
	f.du=dFdx(coord);
	f.dv=dFdy(coord);
	f.ds=cross(b,n);
	f.dt=cross(n,a);
	f.n=n;
	f.sign_v=sign(dot(a,f.ds));
	return f;
}

Coating sample_coat(SurfaceFrame f,vec2 coord,float layer,vec2 scale,vec2 salt){
	Coating m;
	vec2 d=f.du*scale;
	vec2 e=f.dv*scale;
	vec3 slot=vec3(coord*scale+salt,layer);
	m.albedo=textureGrad(pigment,slot,d,e).rgb;
	vec3 mask=textureGrad(occlusion,slot,d,e).rgb;
	vec2 profile=textureGrad(micron,slot,d,e).rg*2.-1.;
	vec3 s=f.ds*d.x+f.dt*e.x;
	vec3 t=f.ds*d.y+f.dt*e.y;
	float inv=f.sign_v*inversesqrt(max(1.e-19,max(dot(s,s),dot(t,t))));
	m.normal=(s*profile.x-t*profile.y)*inv;
	m.ambient=clamp(.19+.81*mask.r,.28,1.);
	m.gloss_loss=mask.g;
	m.relief=mask.b;
	return m;
}
// Compare to the mean albedo of the scan in sRGB for patina masks, so
// the authored paint on adjacent parts matches on GL and Metal.
vec3 display_albedo(vec3 c,bool gamma){
	return gamma?c:pow(max(vec3(.0),c),vec3(.4545));
}
