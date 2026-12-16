shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

#define SOFT_DEPTH
#include "res://scripts/presentation/tyre_plume.gdshaderinc"
