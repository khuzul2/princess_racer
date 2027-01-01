shader_type spatial;
render_mode world_vertex_coords, cull_disabled, ambient_light_disabled, specular_disabled;

// Painted plants in the distance. Their hard edges let the engine draw them with the solid world, and only that gets
// the paint strokes of painted_distance.gdshader.
#include "res://shaders/painted_flora.gdshaderinc"
