class_name DrawOrder
## See-through things don't sort themselves out by distance when they're as big as a road or as
## close together as the two sides of a car. So they're drawn in this order (render_priority);
## whatever isn't listed, like dust in the air, rain and fire, is at 0.

const ROAD := -9
const CAR_DIRT := -8           ## On panels, which aren't see-through themselves.
const WATER := -7
const RIPPLES := -6
## Dirty windows, and the three numbers after it: dirt on the far side, dirt on the near
## side, the glass, cracks. Seen from the seats everything else is behind them.
const WINDOWS := -5
const WINDOWS_FROM_SEATS := 3
