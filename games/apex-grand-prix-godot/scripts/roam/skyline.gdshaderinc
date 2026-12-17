uniform sampler2D vista : repeat_enable,filter_linear;
vec4 skyline_at(vec2 cell, float t) {
	cell=clamp(cell,vec2(0.),vec2(63.));
	return textureLod(vista,vec2(t+.5/256.,(cell.x+64.*cell.y+.5)/4096.),.0);
}
vec3 distant_land(vec3 origin, vec3 ray, float grain, vec3 sky){
	vec2 cell=origin.xz/64.+31.5;
	vec2 frac=fract(cell);
	vec2 at=floor(cell);
	float t=atan(ray.x+.00001,ray.z)/TAU;
	vec4 nw=skyline_at(at,t);
	vec4 sw=skyline_at(at+vec2(0.,1.),t);
	vec4 ne=skyline_at(at+vec2(1.,0.),t);
	vec4 se=skyline_at(at+vec2(1.,1.),t);
	vec4 field=mix(mix(nw,ne,frac.x),mix(sw,se,frac.x),frac.y);
	float a=asin(clamp(ray.y,-1.,1.));
	vec3 crag=mix(vec3(.103,.158,.186),vec3(.561,.614,.694),field.g);
	vec3 bank=mix(vec3(.036,.054,.047),vec3(.352,.319,.195),field.a);
	vec3 land=mix(bank,crag,smoothstep(field.b-.03,field.b+.014,a+(grain-.5)*.032));
	return mix(land,sky,smoothstep(field.r-.018,field.r+.03,a));
}
