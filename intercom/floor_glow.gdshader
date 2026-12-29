shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Paired Gaussian taps at three radii. The RGB channels carry the
// projected contribution of low, middle and high passages respectively.
// All three kernels share each lookup. Only the cached alpha is used in VR.
const float OFFSETS[5] = {0.0, 1.37, 3.38, 5.38, 7.38};
const vec3 WEIGHTS[5] = {
	vec3(1.0),
	vec3(0.956, 1.605, 1.842),
	vec3(0.048, 0.705, 1.359),
	vec3(0.0002, 0.161, 0.795),
	vec3(0.0, 0.019, 0.370)
};

void fragment() {
	vec3 light = vec3(0.0);
	for (int y = -4; y <= 4; y++) {
		for (int x = -4; x <= 4; x++) {
			vec2 step_uv = vec2(OFFSETS[abs(x)], OFFSETS[abs(y)]) * sign(vec2(float(x), float(y)));
			vec3 sample_light = textureLod(TEXTURE, UV + step_uv * SCREEN_PIXEL_SIZE, 0.0).rgb;
			light += WEIGHTS[abs(x)] * WEIGHTS[abs(y)] * sample_light;
		}
	}
	// Normalize for the larger kernel areas and attenuate higher sheets.
	float glow = dot(light, vec3(0.11, 0.021, 0.0055));
	COLOR = vec4(vec3(0.0), glow / (glow + 0.045));
}
