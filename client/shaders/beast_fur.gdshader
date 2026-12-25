shader_type spatial;
render_mode specular_disabled, cull_disabled, alpha_to_coverage;
// The coat of a creature: locks of hair grown over its skin (tools/art/beasts.py), lit as the rest of it is.
#define FUR
#include "res://client/shaders/creature.gdshaderinc"
