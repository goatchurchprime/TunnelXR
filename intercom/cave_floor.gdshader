shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never;

uniform sampler2D footprint : filter_linear, repeat_disable;
uniform vec2 centre;
uniform float span;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Filter the joints across each pixel and lose the courses before the horizon.
	vec2 p = world.xz / vec2(12.0, 6.0);
	vec2 w = max(fwidth(p), vec2(0.0001));
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 d = 0.5 - abs(fract(p) - 0.5);
	vec2 edge = smoothstep(vec2(0.0), w + vec2(0.023, 0.046), d);
	float detail = 1.0 - smoothstep(0.12, 0.65, max(w.x, w.y));
	float grain = fract(52.982 * fract(dot(floor(p), vec2(0.06711, 0.00584))));
	float stone = mix(0.86, mix(0.40, 0.90 + 0.20 * grain, edge.x * edge.y), detail);

	// A soft pool of light follows the projected passage sheets.
	vec2 uv = (world.xz - centre) / span + 0.5;
	float pool = texture(footprint, uv).a;
	vec3 sight = CAMERA_POSITION_WORLD - world;
	float dist = length(sight);
	float fade = smoothstep(0.012, 0.15, sight.y / max(dist, 0.001));
	fade *= 1.0 - smoothstep(1300.0, 2400.0, dist);
	ALBEDO = stone * (vec3(0.007, 0.010, 0.016) + vec3(0.083, 0.116, 0.143) * pool);
	ALPHA = fade;
}
