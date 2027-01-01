shader_type spatial;
render_mode cull_back;

// A frozen lake: smooth, pale ice in broad facets, cracked here and there, with
// snow blown on to it from the shore.
// UV: meters from the middle of the lake. UV2.x: how far inside the shore (m).
// COLOR.r: a shade of its own for each facet.

uniform vec3 ice : source_color = vec3(0.6, 0.72, 0.78);
uniform vec3 dark_ice : source_color = vec3(0.36, 0.5, 0.58);
uniform vec3 crack : source_color = vec3(0.86, 0.92, 0.95);
uniform vec3 snow : source_color = vec3(0.92, 0.94, 0.97);

vec2 scatter(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Distance to the nearest edge between cells of random size: a web of cracks.
float web(vec2 p) {
	vec2 cell = floor(p);
	vec2 in_cell = fract(p);
	vec2 nearest = vec2(0.0);
	vec2 to_nearest = vec2(0.0);
	float best = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + scatter(cell + g) - in_cell;
			float d = dot(r, r);
			if (d < best) {
				best = d;
				to_nearest = r;
				nearest = g;
			}
		}
	}
	best = 8.0;
	for (int j = -2; j <= 2; j++) {
		for (int i = -2; i <= 2; i++) {
			vec2 g = nearest + vec2(float(i), float(j));
			vec2 r = g + scatter(cell + g) - in_cell;
			if (dot(to_nearest - r, to_nearest - r) > 0.00001) {
				best = min(best, dot(0.5 * (to_nearest + r), normalize(r - to_nearest)));
			}
		}
	}
	return best;
}

float drift(vec2 p) {
	return sin(p.x * 0.21 + sin(p.y * 0.17) * 1.7) * 0.5 + sin(p.y * 0.33 + sin(p.x * 0.27) * 1.3) * 0.5;
}

void fragment() {
	float wide = length(fwidth(UV));
	vec3 color = mix(ice, dark_ice, smoothstep(2.0, 16.0, UV2.x) * 0.75);
	color *= 0.93 + 0.14 * COLOR.r;
	// Long cracks, and finer ones in some places. Too thin to draw far away, they fade.
	float big = web(UV * 0.13) / 0.13;
	float small = web(UV * 0.47 + 31.0) / 0.47;
	float lines = (1.0 - smoothstep(0.03, 0.05 + wide, big)) * clamp(0.1 / (wide + 0.05), 0.25, 1.0);
	lines = max(lines, (1.0 - smoothstep(0.008, 0.02 + wide, small)) * 0.55 * smoothstep(0.0, 0.5, drift(UV + 40.0)) * clamp(0.04 / (wide + 0.02), 0.0, 1.0));
	// The snow lies on it in streaks, and thickly along the shore.
	float edge = 1.0 - smoothstep(0.4, 3.2, UV2.x + drift(UV * 5.0) * 0.9);
	float streaks = smoothstep(0.5, 0.62, drift(UV * vec2(0.8, 2.1)) + 0.25 * drift(UV * 4.3)) * 0.75;
	float white = max(edge, streaks);
	color = mix(mix(color, crack, lines * 0.8), snow, white);
	ALBEDO = color;
	ROUGHNESS = mix(0.13, 0.9, max(white, lines * 0.5));
	SPECULAR = 0.5;
}
