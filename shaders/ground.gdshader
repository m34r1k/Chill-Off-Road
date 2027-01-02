shader_type spatial;

// The land. The corners of the ground (see ChunkGround) say what it's made of: the
// colour of its soil, the colour it has where it's steep, and how much snow lies there.
// Which of those shows is worked out per pixel, so edges stay clean between corners.

uniform vec3 strata[3] : source_color;
uniform vec3 granite[2] : source_color;
// Fine unevenness, 0..1. Repeats exactly once per chunk or more, so it has no seams.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float chunk = 64.0;

varying vec3 place;
varying vec3 up;
varying vec3 rock;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	place = VERTEX;
	up = NORMAL;
	rock = CUSTOM0.rgb;
}

// Looked at from above on gentle ground, and from the side on cliffs.
float grain_at(float repeats, vec3 facing) {
	vec3 at = place / chunk * repeats;
	return texture(grain, at.xz).r * facing.y + texture(grain, at.zy).r * facing.x + texture(grain, at.xy).r * facing.z;
}

void fragment() {
	vec3 n = normalize(up);
	vec3 facing = pow(abs(n), vec3(4.0));
	facing /= facing.x + facing.y + facing.z;
	float broad = grain_at(4.0, facing) - 0.5;
	float fine = grain_at(19.0, facing) - 0.5;
	float rough = broad + fine * 0.5;

	float flatness = n.y + rough * 0.09;
	vec3 cliff = srgb_to_linear(rock);
	float steep = 1.0 - smoothstep(0.58, 0.8, flatness);
	if (steep > 0.0) {
		// Layers of rock in the desert and the mountains.
		float band = UV2.x / 2.3 + rough * 0.1;
		int i = int(mod(floor(band), 3.0));
		cliff = mix(cliff, mix(strata[(i + 2) % 3], strata[i], smoothstep(0.0, 0.14, fract(band))), UV.x * steep * 0.85);
		band = UV2.x / 3.5 + rough * 0.3;
		i = int(mod(floor(band), 2.0));
		cliff = mix(cliff, mix(granite[1 - i], granite[i], smoothstep(0.0, 0.3, fract(band))), UV.y * steep * 0.6);
	}
	vec3 color = mix(cliff, srgb_to_linear(COLOR.rgb), smoothstep(0.62, 0.9, flatness));
	float snow = smoothstep(0.35, 0.65, COLOR.a + rough * 0.5) * smoothstep(0.64, 0.74, flatness);
	color = mix(color, vec3(0.76, 0.805, 0.88), snow);
	// Snow is the smoothest, bare rock the least.
	color *= 1.0 + (broad * 0.16 + fine * 0.2) * (1.0 - snow * 0.75);
	ALBEDO = color;
	ROUGHNESS = 1.0;
}
