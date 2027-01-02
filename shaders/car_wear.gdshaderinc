// Lies over the outside of a car that has been rolled, scraped or driven through mud, and
// shows what CarMarks and CarDirt have drawn: how deep it's scratched (red), how dusty
// it is (green) and how much mud sticks to it (blue).
//
// The picture only says how much mud there is. What it looks like comes from four kinds
// in textures/mud.png: spatter where there's little, caked where there's a lot, runs on
// upright panels here and there, and cracked plates once thick mud has dried.
//
// The drawing is a flat picture of the car from five sides. Every part of the car is
// modeled in the car's own space, dents included, so a point's place in the model says
// where to look.

uniform sampler2D marks : filter_linear, repeat_disable;
uniform vec3 under : source_color = vec3(0.6);      // What shows through a light scratch...
uniform vec3 bare : source_color = vec3(0.5);       // ...and a deep one.
uniform float metal = 0.75;                         // How much like metal that is.
uniform float scratchable = 1.0;                    // Glass and lamps break instead.
uniform vec3 dust_color : source_color = vec3(0.45, 0.35, 0.25);
uniform float cover = 0.86;                         // How much of a part the thickest dust hides.
uniform vec3 mud_color : source_color = vec3(0.2, 0.13, 0.08);
uniform sampler2D mud_kinds : filter_linear_mipmap, repeat_enable;
uniform float dry = 0.0;                            // 0: fresh and wet, 1: dried out.
uniform vec2 luck = vec2(0.0);                      // Different every time the car gets dirty.
// Not every part is in the picture. This is a part's own dust and mud: for the rims, which turn,
// and none for what's in the cabin. -1: as the picture says. -2: like the underside.
instance uniform vec2 all_over = vec2(-1.0);
instance uniform float blur = 0.0;                  // How much of a blur a turning part is (see tire.gdshader).
uniform vec2 belly = vec2(0.0);                     // Dust and mud on the underside.
uniform vec2 cabin = vec2(-0.6, 1.3);               // From and to, along the car.
uniform float back = 1.87;                          // Behind this it's open: the bed of a pickup.
uniform float see_through = 1.0;                    // Dirty windows, from the seats: 1 in Chill mode, 0 in Real.
uniform float closer = 1.0;                         // See CarDents.ON_TOP.

#include "touching.gdshaderinc"

// The same numbers as in CarMarks.
const vec2 SIZE = vec2(1024.0, 1368.0);
const float SCALE = 190.0;
const vec3 CORNER = vec3(0.9, 1.2, 2.05);

varying vec3 spot;
varying vec3 facing;

float hash(ivec3 c) {
	uvec3 q = uvec3(c + ivec3(4096)) * uvec3(1597334673u, 3812015801u, 2798796415u);
	return float((q.x ^ q.y ^ q.z) * 1597334673u) / 4294967295.0;
}

float noise(vec3 p) {
	ivec3 c = ivec3(floor(p));
	vec3 f = smoothstep(0.0, 1.0, fract(p));
	vec4 near = vec4(hash(c), hash(c + ivec3(1, 0, 0)), hash(c + ivec3(0, 1, 0)), hash(c + ivec3(1, 1, 0)));
	vec4 far = vec4(hash(c + ivec3(0, 0, 1)), hash(c + ivec3(1, 0, 1)), hash(c + ivec3(0, 1, 1)), hash(c + ivec3(1, 1, 1)));
	vec4 z = mix(near, far, f.z);
	return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}

// One side of the picture. Seen from far off, a pixel covers several of its own.
vec3 look(vec2 at, vec2 from, vec2 to, vec2 dx, vec2 dy) {
	at = clamp(at, from + 1.0, to - 1.0);
	vec3 sum = texture(marks, at / SIZE).rgb * 0.4;
	sum += texture(marks, clamp(at + dx * 0.33, from + 1.0, to - 1.0) / SIZE).rgb * 0.15;
	sum += texture(marks, clamp(at - dx * 0.33, from + 1.0, to - 1.0) / SIZE).rgb * 0.15;
	sum += texture(marks, clamp(at + dy * 0.33, from + 1.0, to - 1.0) / SIZE).rgb * 0.15;
	sum += texture(marks, clamp(at - dy * 0.33, from + 1.0, to - 1.0) / SIZE).rgb * 0.15;
	return sum;
}

// How high the mud stands at p (its own flat coordinates, in meters), 0..1. `thick` is how
// much there is, `high` how high up the car, `upright` whether it could run down.
float mud_height(vec2 p, float thick, float upright, vec3 at) {
	vec2 uv = p * 1.15 + luck;
	vec4 kinds = texture(mud_kinds, uv);
	vec4 finer = texture(mud_kinds, uv * 2.3 + 0.37);
	float cake = smoothstep(0.4, 0.7, thick + (noise(at * 3.1 + luck.xyx) - 0.5) * 0.3);
	float ran = smoothstep(0.52, 0.66, noise(at * vec3(2.3, 0.7, 2.3) + luck.yxy * 3.0)) * upright * (1.0 - cake * 0.7);
	float h = mix(kinds.r, mix(kinds.g, finer.g, 0.3), cake);
	h = mix(h, kinds.a, ran);
	return mix(h, kinds.b, cake * smoothstep(0.35, 0.8, dry) * 0.85);
}

#ifdef PANE
// How much the wipers have left of what was on the windshield at p, 0..1. The same on every
// car: two arms, each sweeping up from lying along the bottom.
float unwiped(vec3 p) {
	const vec2 PIVOTS[2] = vec2[2](vec2(-0.1, 0.43), vec2(0.47, 0.43));
	const float REACH[2] = float[2](0.56, 0.5);
	float left = 1.0;
	float ridge = 0.0;
	for (int i = 0; i < 2; i++) {
		// Flat on the glass, which leans back.
		vec2 arm = vec2(p.x - PIVOTS[i].x, (p.y - PIVOTS[i].y) / 0.8);
		float r = length(arm);
		float turn = atan(arm.y, -arm.x);       // 0: resting, out to the left.
		float over = max((turn - 1.95) * r, max(r - REACH[i], 0.1 - r)); // How far past its edge (m).
		left = min(left, smoothstep(-0.006, 0.01, over));
		ridge = max(ridge, 1.0 - smoothstep(0.0, 0.022, abs(over - 0.012)));
	}
	// Thin lines where the rubber is worn.
	float streaks = 0.1 + 0.1 * noise(vec3(length((p.xy - PIVOTS[p.x < -0.1 ? 0 : 1]) * vec2(1.0, 1.25)) * 90.0, 0.5, 0.5));
	return mix(streaks, 1.0 + 0.25 * ridge, left);
}
#endif

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
	Z_CLIP_SCALE = closer * touching(MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 weight = pow(abs(n), vec3(3.0));
	weight /= weight.x + weight.y + weight.z;
	// Only the outside: not the inner faces of the doors, nor what's under the roof.
	// Below the windows the doors are further out than anything in the cabin.
	bool low = spot.y > -0.1 && spot.y < 0.45 && spot.z > cabin.x + 0.1 && spot.z < back - 0.12;
	float shell = low ? 0.78 : 0.66;
	bool over_seats = abs(spot.x) < (low ? 0.79 : 0.7) && spot.z > cabin.x && spot.z < cabin.y;
	// The tops of the fenders and steps count as part of the side they're on.
	bool on_roof = spot.y > 1.003;
	bool ledge = n.y > 0.0 && spot.y < 0.22 && abs(spot.x) > 0.84;
	weight.x = ledge ? weight.x + weight.y : weight.x * (on_roof ? 1.0 : step(0.0, n.x * spot.x) * step(shell, abs(spot.x)));
	weight.y *= ledge ? 0.0 : step(0.0, n.y) * step(over_seats ? 0.85 : (spot.z < -1.7 || spot.z > cabin.y + 0.2 ? -0.4 : 0.0), spot.y);
	weight.z *= on_roof ? 1.0 : n.z < 0.0 ? max(step(spot.z, -1.2), step(0.4, spot.y) * step(spot.z, cabin.x + 0.45)) : step(cabin.y - 0.1, spot.z);

	// The mirrors stick out further than the picture does.
	vec2 reach = vec2(clamp(spot.x, -0.87, 0.87), spot.y);
	vec2 along = (spot.zy * vec2(1.0, -1.0) + CORNER.zy) * SCALE;
	vec2 above = vec2(spot.z + CORNER.z, reach.x + CORNER.x) * SCALE;
	vec2 ahead = (reach * vec2(1.0, -1.0) + CORNER.xy) * SCALE;
	float side = spot.x < 0.0 ? 0.0 : 342.0;
	float end = n.z < 0.0 ? 0.0 : 342.0;
	vec2 ax = dFdx(along), ay = dFdy(along), bx = dFdx(above), by = dFdy(above), cx = dFdx(ahead), cy = dFdy(ahead);
	vec3 wear = look(along + vec2(0.0, side), vec2(0.0, side), vec2(1024.0, side + 342.0), ax, ay) * weight.x;
	wear += look(above + vec2(0.0, 684.0), vec2(0.0, 684.0), vec2(1024.0, 1026.0), bx, by) * weight.y;
	wear += look(ahead + vec2(end, 1026.0), vec2(end, 1026.0), vec2(end + 342.0, 1368.0), cx, cy) * weight.z;

	// Parts that face none of the sides squarely still get all of their dirt.
	float seen = weight.x + weight.y + weight.z;
	vec2 dirt = seen > 0.05 ? wear.gb / seen : vec2(0.0);
	vec2 flat_on = abs(n.x) > max(abs(n.y), abs(n.z)) ? spot.zy : (abs(n.y) > abs(n.z) ? spot.zx : spot.xy);
	if (seen <= 0.05) {
		// Left over are edges and steps, like the back of the hood and the insides of the mirrors.
		// They're as dirty as what's around them, unless they're in the cabin or underneath.
		bool inside = abs(spot.x) < 0.8 && spot.z > cabin.x - 0.02 && spot.z < back && spot.y < 0.95;
		if (!inside && n.y > -0.5) {
			if (abs(spot.x) > 0.78) {
				dirt = look(along + vec2(0.0, side), vec2(0.0, side), vec2(1024.0, side + 342.0), ax, ay).gb;
			} else if (spot.y > 0.25 || spot.z > back || spot.z < -1.75) {
				dirt = look(above + vec2(0.0, 684.0), vec2(0.0, 684.0), vec2(1024.0, 1026.0), bx, by).gb;
			} else {
				dirt = belly;                  // the insides of the wheel arches
			}
		} else if (spot.y < 0.05) {
			dirt = belly;
		}
	}
	// Whatever faces the ground.
	dirt = mix(dirt, belly, smoothstep(0.25, 0.6, -n.y) * step(spot.y, 0.3));
	if (all_over.x >= 0.0) {
		dirt = all_over;
	} else if (all_over.x < -1.5) {
		dirt = belly;
	}
#ifdef PANE
	if (n.z < -0.5) {
		dirt *= unwiped(spot);
	}
#endif

	// Frayed edges, so the lines don't look drawn.
	// From far off the grains are finer than a pixel, and would flicker.
	float pixel = max(length(dFdx(spot)), length(dFdy(spot)));
	float grain = mix(noise(spot * 130.0), 0.5, smoothstep(0.25, 0.7, pixel * 130.0));
	float deep = wear.r * scratchable * (0.75 + 0.5 * grain);
	float scratch = smoothstep(0.05, 0.24, deep);
	float through = smoothstep(0.42, 0.72, deep);

	// Dust: a film, thicker in some places, that never quite hides the paint.
	float film = clamp(dirt.x * (0.75 + 0.5 * noise(spot * 7.0 + luck.xyx)) * (0.85 + 0.3 * grain), 0.0, 1.0);
	float dust = smoothstep(0.0, 1.0, film) * cover;

	// Mud covers what sticks out above 1 - thick.
	float thick = pow(clamp(dirt.y, 0.0, 1.0), 0.75); // a little goes a long way
	float mud = 0.0;
	float height = 0.0;
	if (thick > 0.02) {
		float upright = 1.0 - smoothstep(0.5, 0.85, abs(n.y));
		height = mud_height(flat_on, thick, upright, spot);
		float level = 1.0 - thick * 1.04;
		float soft = clamp(fwidth(height) * 0.8, 0.015, 0.25);
		mud = smoothstep(level - soft, level + soft, height) * smoothstep(0.02, 0.07, thick);
		height = clamp((height - level) / max(1.0 - level, 0.05), 0.0, 1.0) * mud;
	}

	float under_it = max(scratch * 0.85, dust);
	float alpha = max(under_it, mud);
	if (alpha < 0.01) {
		discard;
	}
	vec3 color = mix(mix(under, bare, through), dust_color * (0.92 + 0.16 * grain), under_it > 0.0 ? clamp(dust / under_it, 0.0, 1.0) * (1.0 - scratch * 0.5) : 0.0);
	vec3 wet_mud = mud_color * (0.62 + 0.3 * height);
	vec3 dried_mud = mix(mud_color, vec3(dot(mud_color, vec3(0.333))), 0.2) * (1.15 + 0.65 * height) + 0.01;
	color = mix(color, mix(wet_mud, dried_mud, dry), mud);
	ALBEDO = color;
	METALLIC = metal * through * (1.0 - dust) * (1.0 - mud);
	ROUGHNESS = mix(mix(0.9, 0.5, through * (1.0 - dust)), mix(0.6, 0.97, dry), mud);
	SPECULAR = mix(0.3, mix(0.28, 0.15, dry), mud);
	ALPHA = alpha;
#ifdef PANE
	if (INSIDE) {
		float patchy = 0.6 + 0.5 * noise(spot * 11.0 + luck.yxy) + 0.12 * noise(spot.zxy * 29.0) + 0.16 * (grain - 0.5);
		float film_inside = clamp(under_it * patchy * (n.z < -0.5 ? 0.8 : 0.68), 0.0, 0.85);
		// What can't be seen through from outside can't be from the seats either. The cabin is dark
		// and the world is bright, so it takes more to hide that. In Chill mode it shows through.
		float same = 1.0 - pow(1.0 - under_it, 1.0 + 1.9 * under_it);
		ALPHA = mix(mix(same, film_inside, see_through), 0.96, mud);
		ALBEDO = color * mix(mix(0.6, 0.72, see_through), 0.5, mud);
		SPECULAR = 0.0;
		NORMAL = -NORMAL; // the sun lights it from outside
	}
#endif

	if (blur > 0.0) {
		// Spokes going round: the nearer to the rim, the more they run together.
		vec3 axle = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
		axle *= dot(axle, VIEW) < 0.0 ? -1.0 : 1.0;
		NORMAL = normalize(mix(NORMAL, axle, blur * 0.8 * smoothstep(0.03, 0.15, length(spot.yz))));
	}

	// It stands off the panel: lit from one side, shaded on the other.
#ifdef PANE
	if (mud > 0.0 && !INSIDE) {
#else
	if (mud > 0.0) {
#endif
		vec3 dx = dFdx(VERTEX);
		vec3 dy = dFdy(VERTEX);
		vec3 r1 = cross(dy, NORMAL);
		vec3 r2 = cross(NORMAL, dx);
		float det = dot(dx, r1);
		float tall = 0.006 * (0.4 + thick) * (1.0 - smoothstep(0.006, 0.02, pixel));
		vec3 slope = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2) * tall;
		NORMAL = normalize(mix(NORMAL, normalize(max(abs(det), 1e-9) * NORMAL - slope), 0.8));
	}
}
