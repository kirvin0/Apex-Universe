// Screen-independent, in metres in the *unpressed* car frame. Markings
// inherit the panel's light, clear coat, wear, mud and geometric deformation.
uniform sampler2D film_atlas : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform vec4 film_layout = vec4(0.,0.,.61,0.);
uniform vec4 film_number = vec4(0.,0.,.4,-2.);
uniform vec4 film_side = vec4(0.,0.,.4,0.);
uniform vec4 film_hood = vec4(0.,0.,.4,0.);
uniform vec4 film_side_color : source_color = vec4(1.);
uniform vec4 film_hood_color : source_color = vec4(1.);
uniform vec4 film_digit_color : source_color = vec4(1.);

float film_alpha(float tile, vec2 st, float footprint) {
	vec2 cell=vec2(mod(tile,8.),floor(tile/8.));
	vec2 uv=(cell+clamp(st+.5,vec2(.01),vec2(.99)))/vec2(8.,7.);
	float inside=step(max(abs(st.x),abs(st.y)),.5);
	return inside*textureLod(film_atlas,uv,clamp(log2(max(.01,footprint*230.)),0.,4.)).a;
}

vec3 film_paint(vec3 base, vec3 p) {
	if (film_number.w<0. && film_side.w<.5 && film_hood.w<.5) return base;
	float px=max(.0001,max(length(dFdx(p)),length(dFdy(p))));
	vec3 paper=vec3(OUTPUT_IS_SRGB?.97:.92);
	vec3 black=OUTPUT_IS_SRGB?vec3(.06,.069,.096):vec3(.005,.006,.009);
	if (film_hood.w>.5 && p.y>.32 && abs(p.x)<.65) {
		vec2 uv=vec2(p.x,p.z-film_hood.x)/film_hood.z;
		float hood_alpha=film_alpha(film_hood.w,uv,px/film_hood.z);
		base=mix(base,film_hood_color.rgb,hood_alpha);
	}
	if (abs(p.x)<film_layout.z || p.y<.10) return base;
	vec2 pos=vec2(-p.z*sign(p.x),-p.y);
	if (film_side.w>.5 && (film_layout.x<.5 || (film_layout.x<1.5 ? p.x>0. : p.x<0.))) {
		vec2 uv=(pos+vec2(film_side.x*sign(p.x),film_side.y))/film_side.z;
		base=mix(base,film_side_color.rgb,film_alpha(film_side.w,uv,px/film_side.z));
	}
	if (film_number.w>=0.) {
		vec2 q=(pos+vec2(film_number.x*sign(p.x),film_number.y))/film_number.z;
		float aa=clamp(px/film_number.z,.002,.2);
		if(max(abs(q.x),abs(q.y))<.61) {
			bool disc=film_layout.y>.5 && film_layout.y<1.5;
			q.x+=disc?0.:q.y*.105;
			float bound=disc?length(q)-.484:max(abs(q.x)-.475,abs(q.y)-.403);
			float plate=1.-smoothstep(-aa,aa,bound);
			vec3 digit_ink=disc?black:paper;
			vec3 card=disc?paper:black;
			vec3 frame=mix(card,digit_ink,smoothstep(-.029-aa,-.029+aa,bound));
			if(film_layout.y<1.5) base=mix(base,frame,plate);
			else digit_ink=film_digit_color.rgb;
			float digit=q.x<0.?floor(film_number.w*.1):mod(film_number.w,10.);
			vec2 glyph=(q-vec2(q.x<0.?-.184:.184,0.))/vec2(.421,.718);
			float number=film_alpha(40.+digit,glyph,aa*1.6);
			base=mix(base,digit_ink,number*(1.-smoothstep(.055,.185,aa)));
		}
	}
	return base;
}
