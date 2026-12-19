// Colour swatches originally chosen against the Compatibility viewport.
// Only for display-referred art constants and painted vertex palettes.
// Excludes sRGB samplers and uniforms (decoded by the renderer), linear
// glTF lighting, high intensity emitters and scalar material data.
vec3 art_to_scene(vec3 paint_srgb) {
	if (OUTPUT_IS_SRGB) return paint_srgb;
	vec3 code=max(paint_srgb,vec3(0.));
	return mix(code/12.92,pow((code+.055)/1.055,vec3(2.4)),step(vec3(.04045),code));
}
