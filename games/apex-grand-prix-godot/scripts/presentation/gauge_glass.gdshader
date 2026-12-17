shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
#include "res://scripts/presentation/display_transfer.gdshaderinc"
uniform sampler2D readout : source_color,filter_linear,repeat_disable;
uniform bool invert_v=false;
void fragment() {
	vec2 st=vec2(UV.x,invert_v?1.-UV.y:UV.y);
	ALBEDO=recover_display(texture(readout,st).rgb*.965);
}