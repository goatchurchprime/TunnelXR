shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform bool by_depth = true;
uniform float low;
uniform float span;
varying float level;

void vertex() {
	level = span > 0.0 ? (VERTEX.y - low) / span : 0.5;
}

void fragment() {
	vec3 tint = by_depth ? texture(ramp, vec2(clamp(level, 0.0, 1.0), 0.5)).rgb : COLOR.rgb;
	// Retain the altitude hue with enough headroom for the beam.
	ALBEDO = mix(vec3(0.32), tint, 0.45) * 0.55;
}

void light() {
	DIFFUSE_LIGHT += abs(dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR / PI;
}
