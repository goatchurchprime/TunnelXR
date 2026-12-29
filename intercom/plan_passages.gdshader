shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_draw_never;

uniform float floor_y;

void fragment() {
	// Only the floor projection looks exclusively at the passage layer.
	// Blend between narrow, medium and wide light sources in one pass.
	if (CAMERA_VISIBLE_LAYERS == (1u << 17u)) {
		float height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - floor_y;
		float band = clamp((height - 24.0) / 170.0, 0.0, 2.0);
		EMISSION = max(vec3(0.0), 1.0 - abs(vec3(0.0, 1.0, 2.0) - band));
		ALBEDO = vec3(0.0);
		ALPHA = 0.6;
	} else {
		// A translucent wash leaves the editor's underlying survey ink readable.
		ALBEDO = vec3(0.43, 0.58, 0.63);
		ALPHA = 0.32;
	}
}

void light() {
	float gain = LIGHT_IS_DIRECTIONAL ? 2.5 : 1.3;
	DIFFUSE_LIGHT += abs(dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR * gain / PI;
}
