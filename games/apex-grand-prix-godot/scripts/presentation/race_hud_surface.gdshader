shader_type canvas_item;
render_mode unshaded;

uniform vec2 extent = vec2(1.0);
uniform vec4 glass : source_color = vec4(0.07, 0.11, 0.16, 0.68);
uniform vec4 edge : source_color = vec4(0.77, 0.83, 0.87, 0.7);
uniform float shear = 34.0;
uniform float radius = 13.0;
uniform float flare = 0.5;
uniform bool arc = false;
uniform vec2 arc_center = vec2(435.0, 360.0);
uniform vec2 arc_radii = vec2(430.0, 333.0);

float rounded_box(vec2 point, vec2 half_size, float corner) {
	vec2 inset = abs(point) - half_size + corner;
	return length(max(inset, 0.0)) + min(max(inset.x, inset.y), 0.0) - corner;
}

void fragment() {
	vec2 point = UV * extent;
	if (arc) {
		vec2 axes = (point - arc_center) / arc_radii;
		float length_on_arc = length(vec2(axes.x, min(axes.y, 0.0)));
		float rim = (1.0 - smoothstep(0.001, 0.006, abs(length_on_arc - 1.0)));
		float face = (1.0 - smoothstep(0.996, 1.016, length_on_arc));
		float fade_x = smoothstep(0.0, 0.10, UV.x) * (1.0 - smoothstep(0.80, 1.0, UV.x));
		float fade_y = 1.0 - smoothstep(0.74, 1.0, UV.y);
		float opacity = face * glass.a * fade_x * fade_y;
		float distance_to_seam = abs(point.y - 215.0);
		float seam = exp(-distance_to_seam * 1.15) * fade_x;
		float spark_x = (point.x - 310.0) / 52.0;
		float spark = exp(-spark_x * spark_x - distance_to_seam * 0.53);
		vec3 base_color = mix(glass.rgb, edge.rgb, rim * edge.a);
		vec3 light_color = mix(vec3(0.66, 0.62, 0.54), vec3(1.0, 0.85, 0.62), spark);
		COLOR = vec4(mix(base_color, light_color, min(1.0, seam * 0.4 + spark * 0.95)),
			max(opacity, max(rim * 0.55 * fade_x * fade_y, seam * 0.3 + spark * 0.6)));
	} else {
		vec2 local = point - extent * 0.5;
		local.x += (UV.y - 0.5) * shear;
		vec2 half_size = max(vec2(radius), extent * 0.5 - vec2(abs(shear) * 0.5 + 2.5, 3.5));
		float distance = rounded_box(local, half_size, radius);
		float face = 1.0 - smoothstep(-0.5, 0.55, distance);
		float rim = smoothstep(-1.65, -0.35, distance) * face;
		float sheen = 0.86 + 0.16 * UV.x + 0.11 * UV.y;
		vec3 color = mix(glass.rgb * sheen, edge.rgb, rim * edge.a);
		float line_y = abs(extent.y - 3.5 - point.y);
		float line_x = abs(UV.x - flare);
		float warm = exp(-line_x * line_x * 355.0 - line_y * 0.38) * step(0.0, flare);
		float light = exp(-line_x * line_x * 970.0 - line_y * 1.08) * step(0.0, flare);
		COLOR = vec4(mix(color, vec3(1.0, 0.83, 0.60), min(1.0, 0.85 * warm + light)),
			max(face * glass.a, max(rim * edge.a, warm * 0.75 + light * 0.25)));
	}
}
