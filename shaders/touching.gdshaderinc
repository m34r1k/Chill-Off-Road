// Brings something drawn over a surface just in front of it, for Z_CLIP_SCALE: 1.5 mm at any
// distance. A fixed factor won't do: it would be centimeters from a few meters off, and
// things would show through whatever is in front of them. `at`: as seen from the camera.
float touching(vec4 at) {
	const float NEAR = 0.05;        // Of the cameras.
	// Much smaller steps than this get lost in rounding, far away.
	return 1.0 - max(0.0015 * NEAR / max(dot(at.xyz, at.xyz), 0.01), 0.00000024);
}
