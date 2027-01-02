shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_front;
// And seen from the seats, or through another window. This goes on first: the far side of the
// car is behind the near side, and see-through things don't sort themselves out.

#define PANE
#define INSIDE true
#include "car_wear.gdshaderinc"
