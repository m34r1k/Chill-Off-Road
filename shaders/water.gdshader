shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert, shadows_disabled;

// Ponds and lakes: broad facets that rock a little and mirror the sky, clear in
// the shallows and dark where it's deep.
// UV: meters from the middle of the lake. UV2.x: how deep it is here (m, less than
// 0 on the shore). The sheet has the same triangles as the ground below it, so it
// meets the shore exactly where the two cross. Shadows fall on the ground below, not on
// the water itself.

uniform vec3 shallow : source_color = vec3(0.2, 0.33, 0.31);
uniform vec3 deep : source_color = vec3(0.025, 0.1, 0.125);
uniform vec3 foam : source_color = vec3(0.78, 0.82, 0.8);
uniform float storm = 0.0;                 // How hard it rains, 0..1.

// The car: no water is drawn inside its cabin, and a little foam gathers round it.
uniform mat4 to_car = mat4(1.0);
uniform vec3 cabin_from = vec3(0.0);
uniform vec3 cabin_to = vec3(0.0);
uniform vec2 hull = vec2(-1.95, 1.95);     // Nose and tail.
uniform float churn = 0.0;                 // How fast it pushes through, 0..1.

varying vec2 place;
varying float ground;
varying flat vec2 lean;                    // Of the whole facet.

// In whole numbers, so that neighbors agree on it to the last digit.
float scatter(ivec2 p) {
	uint h = uint(p.x) * 1597334677u ^ uint(p.y) * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	return float((h ^ (h >> 13u)) & 65535u) / 65535.0;
}

// Smooth bumps of random height, -1..1, about one to a unit.
float bumps(vec2 p) {
	ivec2 cell = ivec2(floor(p));
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(scatter(cell), scatter(cell + ivec2(1, 0)), f.x),
			mix(scatter(cell + ivec2(0, 1)), scatter(cell + ivec2(1, 1)), f.x), f.y) * 2.0 - 1.0;
}

// Two sets of bumps drifting across each other never repeat.
float wave(vec2 p, float t) {
	return bumps(p * 0.43 + vec2(t * 0.42, t * 0.17)) * 0.6 + bumps(p * 0.31 - vec2(t * 0.13, t * 0.36) + 57.0) * 0.6;
}

float ripple(vec2 p, float t) {
	return bumps(p * 1.3 + vec2(t * 0.9, -t * 0.5)) + 0.5 * bumps(p * 2.9 - vec2(t * 0.8, t * 1.3) + 19.0);
}

void vertex() {
	place = UV;
	ground = UV2.x;
	// The bed of a small pond is near, so it can't rock as far.
	float rocks = 0.05 * smoothstep(0.0, 0.8, ground) * (1.0 + storm);
	float here = wave(UV, TIME);
	VERTEX.y += here * rocks;
	lean = (here - vec2(wave(UV + vec2(1.0, 0.0), TIME), wave(UV + vec2(0.0, 1.0), TIME))) * rocks;
}

void fragment() {
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 local = (to_car * vec4(at, 1.0)).xyz;
	if (all(greaterThan(local, cabin_from)) && all(lessThan(local, cabin_to))) {
		discard;
	}
	// Each facet faces its own way, more than it really leans, with finer ripples on it.
	float far = length(VERTEX);
	float fine = 1.0 - smoothstep(15.0, 90.0, far);
	vec2 tilt = lean;
	if (fine > 0.0) {
		float here = ripple(place, TIME);
		tilt += fine * (0.035 + 0.06 * storm) * vec2(ripple(place + vec2(0.12, 0.0), TIME) - here, ripple(place + vec2(0.0, 0.12), TIME) - here) / 0.12 * 0.4;
	}
	vec3 normal = normalize(vec3(tilt.x, 1.0, tilt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);

	float depth = max(ground, 0.0);
	float murk = 1.0 - exp(-depth * 1.5);
	vec3 color = mix(shallow, deep, murk);
	float cover = mix(0.3, 0.94, 1.0 - exp(-depth * 1.9));
	// The flatter you look at it, the more it hides what's below.
	float grazing = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 4.0);
	cover = mix(cover, 1.0, grazing * 0.9);

	// A thin line lapping at the shore, and round the car.
	vec2 slope = vec2(dFdx(ground), dFdy(ground)) / max(vec2(length(dFdx(at)), length(dFdy(at))), vec2(0.0001));
	float from_shore = depth / max(length(slope), 0.03);
	float lap = 0.28 + 0.14 * sin(TIME * 0.9 + place.x * 0.7 + place.y * 0.9);
	float line = (1.0 - smoothstep(lap * 0.3, lap, from_shore)) * (1.0 - smoothstep(0.06, 0.15, depth)) * 0.4;
	vec2 middle = vec2(0.0, (hull.x + hull.y) * 0.5);
	vec2 past = abs(local.xz - middle) - vec2(0.84, (hull.y - hull.x) * 0.5);
	float away = length(max(past, 0.0)) + min(max(past.x, past.y), 0.0);
	float ragged = 0.5 + 0.5 * sin(place.x * 9.0 + TIME * 5.0) * sin(place.y * 8.0 - TIME * 4.0);
	line = max(line, (1.0 - smoothstep(0.05, 0.12 + 0.55 * churn * ragged, abs(away))) * min(churn * 4.0, 0.25 + 0.55 * churn) * step(abs(local.y), 1.2));
	color = mix(color, foam, line);
	cover = mix(cover, 0.95, line);

	ALBEDO = color;
	ALPHA = cover * smoothstep(-0.02, 0.015, ground);
	ROUGHNESS = mix(0.07, 0.5, line);
	SPECULAR = 0.55;
}
