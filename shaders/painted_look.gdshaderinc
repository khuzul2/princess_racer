// Shared by the painted landscape: a painted colour arrives on the screen as it was painted.
#include "res://shaders/film_curve.gdshaderinc"

uniform vec3 mood_sun = vec3(1.0); // how the light mood colours paint in the sun; a clear day changes nothing
uniform vec3 mood_shade = vec3(1.0); // the same for paint in the shade
