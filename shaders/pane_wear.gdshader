shader_type spatial;
render_mode blend_mix, depth_draw_never;
// The same for the windows, seen from outside. They're wiped by the wipers.

#define PANE
#define INSIDE false
#include "car_wear.gdshaderinc"
