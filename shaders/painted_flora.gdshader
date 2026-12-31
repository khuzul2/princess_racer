shader_type spatial;
render_mode world_vertex_coords, cull_disabled, ambient_light_disabled, specular_disabled, alpha_to_coverage;

// Painted plants close to the camera, with soft edges on every leaf.
#define SOFT_EDGES
#include "res://shaders/painted_flora.gdshaderinc"
