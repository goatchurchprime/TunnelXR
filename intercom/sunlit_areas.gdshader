shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform bool by_depth = true;
uniform float low;
uniform float span;
uniform float pitch_phase = -1.0;
varying float level;
varying float elevation;
varying flat float curtain;

void vertex() {
	// Use survey metres before any player scale or world translation.
	elevation = VERTEX.y + pitch_phase;
	curtain = float(pitch_phase >= 0.0 && abs(NORMAL.y) < 0.0001);
	level = span > 0.0 ? (VERTEX.y - low) / span : 0.5;
	// TunnelX stores sRGB subset colours in the mesh. Only the ramp gets
	// automatic source_color conversion when sampled.
	if (!by_depth && !OUTPUT_IS_SRGB) {
		vec3 c = COLOR.rgb;
		COLOR.rgb = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThanEqual(c, vec3(0.04045)));
	}
}

void fragment() {
	vec3 tint = by_depth ? texture(ramp, vec2(clamp(level, 0.0, 1.0), 0.5)).rgb : COLOR.rgb;
	// Leave headroom for the torch without mixing grey into the survey ink.
	// Match TunnelX passage.gdshader's filtered two-metre curtain marks.
	float pixel = max(fwidth(elevation), 0.0001);
	float distance_m = abs(mod(elevation + 1.0, 2.0) - 1.0);
	float stripe = 1.0 - smoothstep(0.07 - pixel * 0.5, 0.07 + pixel * 0.5, distance_m);
	float band = 1.0 - curtain * 0.54 * stripe * (1.0 - smoothstep(0.2, 0.8, pixel));
	ALBEDO = tint * 0.5 * band;
}

void light() {
	DIFFUSE_LIGHT += abs(dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR / PI;
}
