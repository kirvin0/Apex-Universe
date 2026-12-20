uniform vec4 hub;
uniform vec3 axle=vec3(1.,0.,0.);
uniform float radius=.33;
uniform float half_width=.125;
uniform float spin_rate=0.;
vec3 contact_shape(vec3 v,mat4 pose,out float bulge){
	if(hub.w<.00001){bulge=0.;return v;}
	vec3 p=(pose*vec4(v,1.)).xyz-hub.xyz;
	float r=max(.1,radius);
	float width=dot(p,axle);
	float reach=length(p-width*axle);
	float ground=p.y+r;
	float skin=smoothstep(r*.79,r*.968,reach);
	float touch=skin*(1.-smoothstep(.0,.076,ground));
	float delta=hub.w*touch;
	float face=smoothstep(.45,1.,abs(width)/half_width);
	// Nearly flat footprint with a shallow continuous shoulder. Never
	// deform the hub, disk, lettering on the rim, or a suspended tyre.
	vec3 bend=vec3(0.,clamp(delta-ground*.90,0.,delta+.010)*skin,0.);
	bend+=axle*sign(width)*face*delta*.62;
	bulge=delta;
	return v+inverse(mat3(pose))*bend;
}
