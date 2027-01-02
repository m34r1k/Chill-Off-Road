shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Cracks in a pane that's still in its frame: lines running out from wherever something
// hit it, joined up by rings (see CarMarks). Drawn on top of the glass, seen from both sides.

uniform vec4 hits[8];           // Where (in the model's space) and how far they reach (m).
uniform int count = 0;
uniform vec3 across = vec3(1.0, 0.0, 0.0);   // The two directions along the pane.
uniform vec3 up = vec3(0.0, 1.0, 0.0);
uniform float thin = 0.0016;    // How wide a crack is (m).
uniform float closer = 1.0;     // See CarDents.ON_TOP.

#include "touching.gdshaderinc"

varying vec3 spot;

float rand(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void vertex() {
	spot = VERTEX;
	Z_CLIP_SCALE = closer * touching(MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
}

// How much crack there is at p, out from the middle of one blow.
float web(vec2 p, float reach, float seed, float soft) {
	float r = length(p);
	if (r > reach) {
		return 0.0;
	}
	const float SECTORS = 13.0;
	float width = thin + soft;
	float faint = thin / width;     // Finer than a pixel: paler instead of thinner.
	float turn = atan(p.y, p.x) / TAU + 0.5;
	// A little crooked, by the same few millimeters all the way out.
	turn += (0.0007 * sin(r * 41.0 + seed) + 0.0005 * sin(r * 97.0 + seed * 3.0)) / max(r, 0.03);
	float s = floor(turn * SECTORS);
	float line = 0.0;
	float around = TAU * max(r, 0.001);
	vec2 edges;
	for (int i = 0; i < 2; i++) {
		float k = s + float(i);
		float own = mod(k, SECTORS) + seed;
		float at = (k + (rand(own) - 0.5) * 0.55) / SECTORS;
		edges[i] = at;
		// They don't all run as far.
		float ends = reach * mix(0.35, 1.0, rand(own + 40.0));
		float d = abs(turn - at) * around;
		line = max(line, (1.0 - smoothstep(width * 0.5, width, d)) * (1.0 - smoothstep(ends * 0.75, ends, r)));
	}
	// Rings, straight from one line to the next, closer together near the middle.
	float between = s + (turn < edges.x ? -1.0 : (turn > edges.y ? 1.0 : 0.0));
	for (int k = 0; k < 5; k++) {
		float at = reach * 0.07 * pow(1.75, float(k)) * (0.8 + 0.4 * rand(mod(between, SECTORS) + seed + float(k) * 17.0));
		float there = step(float(k) * 0.16, rand(mod(between, SECTORS) * 3.1 + seed + float(k) * 5.0) + 0.1);
		line = max(line, (1.0 - smoothstep(width * 0.5, width, abs(r - at))) * there * (1.0 - at / reach * 0.6));
	}
	// Crushed white where it was hit.
	float middle = 1.0 - smoothstep(reach * 0.03, reach * 0.09, r);
	return max(line * mix(0.85, 0.4, r / reach) * faint, middle * 0.55);
}

void fragment() {
	vec2 p = vec2(dot(spot, across), dot(spot, up));
	float soft = length(vec2(length(dFdx(p)), length(dFdy(p)))) * 0.7;
	float crack = 0.0;
	for (int i = 0; i < count; i++) {
		vec2 middle = vec2(dot(hits[i].xyz, across), dot(hits[i].xyz, up));
		crack = max(crack, web(p - middle, hits[i].w, float(i) * 7.3 + floor(hits[i].x * 31.0), soft));
	}
	if (crack < 0.01) {
		discard;
	}
	ALBEDO = vec3(0.78, 0.84, 0.84);
	ROUGHNESS = 0.3;
	ALPHA = crack;
}
