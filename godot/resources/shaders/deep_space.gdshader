shader_type sky;

#include "res://resources/shaders/wall_paint.gdshaderinc"

void sky() {
	COLOR = wall_paint(normalize(EYEDIR));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR = pow(COLOR, vec3(1.0 / 2.2));
#endif
}
