shader_type spatial;
render_mode unshaded, fog_disabled;
// The glass of a mirror: a small picture of what's behind the car, the other way round
// (see CarInterior). From outside the car the whole picture only covers a few pixels, so
// every pixel takes the average of its share of it. One point each would sparkle.

uniform sampler2D picture : source_color, filter_linear, repeat_disable;

uniform vec2 size = vec2(0.15, 0.092);          // Of the glass (m).

const int ACROSS = 6;
const float LIP = 0.008;                        // The dark edge round the glass (m).

// From a few meters off the lip is thinner than a pixel, and a thin black line blinks as the
// car moves. So there the picture grows over it, and comes forward past it.
void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = smoothstep(4.0, 6.5, length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz));
	VERTEX.xy *= 1.0 + 2.0 * LIP * far / size;
	Z_CLIP_SCALE = 1.0 - 0.02 * far * 0.05 / max(dot(at, at), 0.01); // 2 cm, see CarDents
}

// The picture has been through the camera's tone curve (ACES, see main.tscn) and is about to
// go through it again. This takes the first one off, or it would be far too bright.
vec3 untoned(vec3 shown) {
	const mat3 FROM_SCREEN = mat3(vec3(0.64304, 0.05927, 0.00596), vec3(0.31119, 0.93144, 0.06393), vec3(0.04578, 0.00929, 0.93012));
	const mat3 TO_SCENE = mat3(vec3(0.98041, -0.08168, -0.02019), vec3(-0.37543, 0.64458, -0.09024), vec3(-0.04942, -0.00735, 0.66599));
	vec3 t = clamp(FROM_SCREEN * (shown * 0.78107), 0.0, 0.98);
	vec3 a = 1.0 - 0.983729 * t;
	vec3 b = 0.0245786 - 0.432951 * t;
	vec3 c = -(0.000090537 + 0.238081 * t);
	return max(TO_SCENE * ((-b + sqrt(b * b - 4.0 * a * c)) / (2.0 * a)), 0.0);
}

void fragment() {
	vec2 at = vec2(1.0 - UV.x, UV.y);
	vec2 right = dFdx(at);
	vec2 down = dFdy(at);
	vec3 sum = vec3(0.0);
	for (int y = 0; y < ACROSS; y++) {
		for (int x = 0; x < ACROSS; x++) {
			vec2 step_to = (vec2(float(x), float(y)) + 0.5) / float(ACROSS) - 0.5;
			sum += textureLod(picture, clamp(at + right * step_to.x + down * step_to.y, 0.0, 1.0), 0.0).rgb;
		}
	}
	ALBEDO = untoned(sum / float(ACROSS * ACROSS));
}
