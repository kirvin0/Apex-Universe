shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D grain_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool detailed = true;
uniform float span = 2708.0;
varying vec3 world_p;
void vertex(){ world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz; }
float line_at(float at,float value,float width){
	float footprint=max(.03,fwidth(value));
	return 1.0-smoothstep(width,width+footprint,abs(value-at));
}
void fragment(){
	float station=UV.y;
	float meters=UV.x;
	float dither=sin(world_p.x*.079)*sin(world_p.z*.072);
	float grain=detailed ? texture(grain_map,world_p.xz*.53).r : .28;
	float windward=smoothstep(290.0,620.0,station)*(1.0-smoothstep(750.0,880.0,station));
	float cargo=smoothstep(845.0,970.0,station)*(1.0-smoothstep(1338.0,1450.0,station));
	float fuel=smoothstep(1450.0,1540.0,station)*(1.0-smoothstep(1970.0,2110.0,station));
	vec3 concrete=mix(vec3(.246,.284,.279),vec3(.291,.307,.29),windward);
	concrete=mix(concrete,vec3(.273,.277,.243),cargo);
	concrete=mix(concrete,vec3(.224,.247,.245),fuel);
	float seam=max(line_at(5.0,mod(station,10.0),.035),line_at(4.0,mod(meters,8.0),.048));
	float bay_floor=smoothstep(7.0,7.3,meters)*(1.0-smoothstep(14.1,14.45,meters));
	float bay_side=(line_at(7.5,meters,.14)+line_at(13.9,meters,.14))*smoothstep(1.0,2.0,mod(station,13.5));
	float bay_end=line_at(11.9,mod(station,13.5),.11)*bay_floor;
	float aisle=line_at(2.4,meters,.095)*(1.0-smoothstep(2.65,3.0,mod(station,6.0)));
	float walkway=(line_at(5.5,meters,.075)+line_at(6.6,meters,.075))*windward;
	float hatch=line_at(2.0,mod(station+.94*meters,4.0),.24)
		*smoothstep(18.5,19.1,meters)*(1.0-smoothstep(22.8,23.2,meters))*fuel;
	float wear=.94+.085*dither+.57*(grain-.28);
	vec3 origin=concrete*wear*(1.0-seam*.16-bay_floor*cargo*.10);
	origin=mix(origin,vec3(.59,.51,.21)*wear,clamp((bay_side+bay_end)*.50*cargo+aisle*.49+hatch*.74,0.0,.62));
	origin=mix(origin,vec3(.62,.69,.65)*wear,walkway*.53);
	// Walkable brick and local salt stains establish a different surface from the freight apron.
	float public_strip=smoothstep(4.0,4.5,meters)*(1.0-smoothstep(11.9,12.4,meters))*windward;
	float stagger=step(.49,fract(meters/1.26))*.54;
	float brick_joints=max(line_at(.0,mod(meters,.63),.028),
		line_at(.54,mod(station+stagger,1.08),.035));
	float sea_salt=windward*smoothstep(25.0,36.0,meters)*(.76+.24*dither);
	origin=mix(origin,vec3(.39,.328,.258)*wear*(1.0-brick_joints*.25),public_strip*.83);
	origin=mix(origin,vec3(.42,.44,.36)*wear,sea_salt*.23);
	float edges=smoothstep(.04,1.2,meters)*(1.0-smoothstep(40.0,43.0,meters));
	ALBEDO=mix(concrete*.95,origin,edges);
	ROUGHNESS=.94;
	SPECULAR=.16;
}
