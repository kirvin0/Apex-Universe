// Shape and paint share the undeformed body coordinates. The red channel is
// the offline constraint field on this specific metal surface. Loads never
// displace the separate window, suspension, trim, decals or lamp meshes.
uniform int press_count = 0;
uniform vec4 impressions[6];

void press_sheet(mat3 body, vec3 point, float flex, inout vec3 position, inout vec3 normal) {
	if (flex > .001) {
		vec3 move = vec3(0.);
		vec3 tilt = vec3(0.);
		for (int i=0; i<press_count; ++i) {
			vec4 mark = impressions[i];
			vec3 diff = point-mark.xyz;
			float depth = abs(mark.w);
			bool side = mark.w > 0.;
			vec3 across = side ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
			vec3 outwards = side ? vec3(sign(mark.x),0.,0.) : vec3(0.,0.,sign(mark.z));
			float falloff = 1.-smoothstep(.096,.31,abs(dot(diff,outwards)));
			float scale = depth * flex * falloff;
			vec2 radius = vec2(.15,.115)+depth*vec2(8.5,4.7);
			vec2 q = vec2(dot(diff,across),diff.y)/radius;
			float t = max(0.,1.-dot(q,q));
			// Both displacement and its gradient vanish at this boundary.
			if (t==0. || scale==0.) continue;
			// A smooth draw-in with zero slope at the edge, plus a subtle
			// asymmetric fold through the deepest part of the depression.
			float f = q.y+.23*q.x;
			float ridge = exp(-24.*f*f);
			float bowl = t*t*(.83+.17*ridge);
			vec2 gradient = (-4.*t*q*(.83+.17*ridge)-8.16*t*t*f*ridge*vec2(.23,1.))/radius;
			move -= outwards * (bowl*scale);
			tilt += (across*gradient.x + vec3(0.,gradient.y,0.)) * scale;
		}
		float limit = min(1.,.032/max(length(move),.00001));
		position += inverse(body)*(move*limit);
		normal = normalize(normal + transpose(body)*tilt*limit);
	}
}
