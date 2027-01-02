shader_type spatial;
render_mode world_vertex_coords, cull_back;

// Tire rubber. Where a tire presses on the ground its underside goes flat and
// its sides bulge, more so the less air is in it. The wheel mesh keeps turning
// through that shape, so it's worked out here from where the ground is rather
// than built into the mesh.

uniform vec3 albedo : source_color = vec3(0.11);
uniform float roughness = 0.95;
uniform float radius = 0.42;
uniform vec4 mud : source_color = vec4(0.2, 0.13, 0.08, 0.0);    // Alpha is how much (see CarDirt).
uniform vec4 dust : source_color = vec4(0.45, 0.35, 0.25, 0.0);
uniform float bulge = 0.75;   // How far the sides push out for every metre pressed in.
// Which way the ground is from the axle (world space), and how far the tire is
// pressed in there (m).
instance uniform vec4 contact = vec4(0.0, -1.0, 0.0, 0.0);
// How much of a blur it is, turning this fast, 0..1. Only shows on a dirty tire: pale blocks
// with dark gaps between them would flicker.
instance uniform float blur = 0.0;
// The spare has dust (x) and mud (y) of its own. -1: as much as the tires that are driven on.
instance uniform vec2 stored = vec2(-1.0);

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
	spot = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz; // turns with the wheel
	if (contact.w > 0.0005) {
		vec3 axle = normalize(MODEL_MATRIX[0].xyz);
		vec3 down = contact.xyz;
		vec3 p = VERTEX - NODE_POSITION_WORLD;
		float across = dot(p, axle);
		float from_axle = length(p - axle * across);
		float depth = dot(p, down);
		// How close to straight down this point is.
		float low = smoothstep(0.72, 1.0, depth / max(from_axle, 0.001));
		float side = clamp((from_axle - 0.272) / 0.053, 0.0, 1.0) * (1.0 - 0.75 * smoothstep(0.37, 0.415, from_axle));
		p += axle * sign(across) * side * low * contact.w * bulge;
		p -= down * max(depth - (radius - contact.w), 0.0);
		VERTEX = NODE_POSITION_WORLD + p;
	}
}

void fragment() {
	ALBEDO = albedo;
	float dusty = stored.x < 0.0 ? dust.a : stored.x;
	float muddy = stored.x < 0.0 ? mud.a : stored.y;
	if (muddy + dusty > 0.01) {
		float lumps = mix(noise(spot * 13.0) * 0.6 + noise(spot * 41.0) * 0.4, 0.5, blur);
		ALBEDO = mix(ALBEDO, dust.rgb, dusty * (0.45 + 0.4 * lumps));
		ALBEDO = mix(ALBEDO, mud.rgb * (0.75 + 0.5 * lumps), smoothstep(0.0, 0.14, lumps - 0.95 + muddy));
	}
	float smear = blur * smoothstep(0.0, 0.3, muddy + dusty) * 0.75;
	if (smear > 0.0) {
		// Shaded like a smooth tire: round where the tread is, flat on the sides.
		float from_axle = length(spot.yz);
		vec3 side = vec3(sign(spot.x), 0.0, 0.0);
		vec3 tread = vec3(0.0, spot.yz / max(from_axle, 0.001));
		vec3 even = normalize(mix(side, tread, smoothstep(0.36, 0.4, from_axle)));
		NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(even, 0.0)).xyz), smear));
	}
	ROUGHNESS = roughness;
	SPECULAR = 0.4;
}
