// Inverse of the Godot 4.7 Filmic response for images which have already
// passed through a display transform. The main viewport applies it once.
// display_gain = (exposure, filmic response of the selected white point).
uniform vec2 display_gain=vec2(1.,0.);
vec3 recover_display(vec3 colour) {
	if(display_gain.y<=0.)return colour;
	vec3 rgb=OUTPUT_IS_SRGB?mix(colour/12.92,pow((colour+.055)/1.055,vec3(2.4)),step(vec3(.04045),colour)):colour;
	vec3 y=clamp(rgb*display_gain.y,vec3(0.),vec3(.96))+1./30.;
	vec3 a=.88*(1.-y);
	vec3 b=.06-.6*y;
	vec3 c=.002-.06*y;
	vec3 linear_value=max(vec3(.0),(sqrt(max(vec3(.0),b*b-4.*a*c))-b)/(2.*a))/display_gain.x;
	return OUTPUT_IS_SRGB?mix(linear_value*12.92,1.055*pow(linear_value,vec3(1./2.4))-.055,step(vec3(.0031308),linear_value)):linear_value;
}
