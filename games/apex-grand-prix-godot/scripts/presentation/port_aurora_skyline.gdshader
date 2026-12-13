shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 world;
varying vec3 side;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// Both the industrial blocks and the distant town use world-scale bays.
	// Average out the window grid when it drops below two screen pixels.
	vec2 bay = vec2(abs(side.x) > abs(side.z) ? world.z : world.x, world.y) / vec2(3.2, 3.8);
	vec2 aa = max(fwidth(bay), vec2(.001));
	vec2 frame = smoothstep(vec2(.27,.20) - aa * .45, vec2(.41,.34) + aa * .45, abs(fract(bay) - .5));
	float mask = (1.0 - frame.x) * (1.0 - frame.y);
	float resolve = 1.0 - smoothstep(.34,.91,max(aa.x,aa.y));
	float pane = mix(.36, mask, resolve) * (1.0 - abs(side.y));
	float h = smoothstep(0.0, 94.0, world.y);
	float key = max(0.0, dot(side,normalize(vec3(-.78,.29,.56))));
	float room = fract(52.982 * fract(dot(floor(bay), vec2(.06711, .00584))));
	vec3 facade = mix(vec3(.101,.151,.208), vec3(.38,.334,.295), key);
	vec3 glazing = mix(vec3(.031,.07,.106),vec3(.19,.36,.48),h);
	glazing += vec3(.66,.36,.134) * smoothstep(.826,.97,room) * resolve;
	vec3 tower = mix(facade, glazing, pane);
	// The sea haze is densest near the waterline.
	ALBEDO = mix(tower, vec3(.53,.46,.39), .38 * (1.0 - h));
}
