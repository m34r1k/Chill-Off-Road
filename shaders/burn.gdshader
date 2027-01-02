shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled;
// Lies over every part of a burning car and blackens it outward from the flames (see
// CarBurn). The edge is ragged and glows a little where the paint is still burning.

uniform mat4 to_car;            // From the world to the car's own space.
uniform vec3 source;            // Where it burns, in the car's space.
uniform float reach = 0.0;      // How far it has burnt (m).
uniform float ember = 1.0;      // How much the edge glows.
uniform float closer = 1.0;     // Brings it in front of the decals and trim on the body.

varying vec3 spot;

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

void vertex() {
	spot = (to_car * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	Z_CLIP_SCALE = closer;
}

void fragment() {
	float ragged = noise(spot * 2.3) * 0.6 + noise(spot * 7.0) * 0.28 + noise(spot * 19.0) * 0.12;
	// How far behind the edge this spot is: it browns first, then goes black.
	float burnt = reach - distance(spot, source) + (ragged - 0.5) * 0.9 - 0.2;
	float ash = noise(spot * 4.1 + 11.0);
	ALBEDO = mix(vec3(0.055, 0.032, 0.02), mix(vec3(0.013), vec3(0.04, 0.038, 0.036), ash * ash), smoothstep(0.0, 0.35, burnt));
	ALPHA = smoothstep(-0.3, 0.14, burnt);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	float edge = smoothstep(-0.02, 0.05, burnt) * (1.0 - smoothstep(0.06, 0.22, burnt));
	float flicker = 0.6 + 0.4 * sin(TIME * 7.0 + ragged * 40.0);
	EMISSION = vec3(1.0, 0.27, 0.04) * edge * flicker * ember * smoothstep(0.45, 0.7, ragged) * 1.1;
}
