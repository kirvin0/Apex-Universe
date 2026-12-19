shader_type spatial;
// Sky and sun are integrated once along the particle chord. The clustered
// pass adds only nearby positional lights at the midpoint of the visible gas.
render_mode cull_disabled, depth_draw_never, ambient_light_disabled, specular_disabled, skip_vertex_transform;
#define SOFT_DEPTH
#define LOCAL_BEAMS
#include "res://scripts/presentation/tyre_plume.gdshaderinc"
