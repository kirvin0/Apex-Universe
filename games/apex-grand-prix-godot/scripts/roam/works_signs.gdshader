shader_type spatial;
render_mode cull_back, world_vertex_coords;
#include "res://scripts/roam/irradiance.gdshaderinc"
uniform sampler2D enamel : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D folds : filter_linear_mipmap,repeat_enable;
varying vec3 p;
void vertex() {p=VERTEX;}
void fragment() {
	vec3 dye=texture(enamel,UV).rgb;
	vec3 wn=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	float fade=texture(folds,vec2(p.x+p.z,p.y)*.159).g;
	IRRADIANCE=valley_fill(p,wn,irradiance_cell(p,length(VERTEX)),0.,0.);
	ALBEDO=dye*(.82+.19*fade);
	ROUGHNESS=.53;
	METALLIC=.14;
	EMISSION=ALBEDO*.052;
}
