shader_type canvas_item;
render_mode blend_mix;

// ---------------------------------------------------------------------------
//  Result veil: a translucent ink wash laid over the finished match.
//
//  Layers: dark ink base, edge-biased fbm blooms with drying rims, a faint
//  vermilion sun, paper-fibre grain and a soft vignette.  The centre stays
//  lighter so the hanging scroll can sit on top without losing contrast.
// ---------------------------------------------------------------------------

uniform vec4 ink_color : source_color = vec4(0.026, 0.036, 0.030, 1.0);
uniform vec4 warm_ink : source_color = vec4(0.105, 0.125, 0.098, 1.0);
uniform vec4 seal_color : source_color = vec4(0.600, 0.200, 0.140, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.92;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		value += amplitude * vnoise(p);
		p = vec2(p.x * 1.62 - p.y * 1.18, p.x * 1.18 + p.y * 1.62);
		p += vec2(2.3, 4.7);
		amplitude *= 0.5;
	}
	return value;
}

void fragment() {
	vec2 uv = UV;
	vec2 c = uv - 0.5;

	// Keep the middle calmer; let the ink gather around the edges.
	float edge = smoothstep(0.16, 0.72, length(c * vec2(0.88, 0.74)));

	float cloud_a = fbm(uv * 2.2 + vec2(1.7, 5.3));
	float cloud_b = fbm(uv * 5.4 + vec2(7.1, 2.9));
	float bloom = smoothstep(0.44, 0.84, cloud_a);
	float rim = smoothstep(0.42, 0.56, cloud_b) - smoothstep(0.56, 0.72, cloud_b);

	float fibre = vnoise(vec2(uv.x * 180.0, uv.y * 46.0)) * 0.5
		+ vnoise(vec2(uv.x * 52.0, uv.y * 160.0)) * 0.5;

	float alpha = 0.42 + edge * 0.30 + bloom * 0.18 * edge + rim * 0.05 * edge;
	alpha *= 0.92 + fibre * 0.08;

	vec3 col = mix(ink_color.rgb, warm_ink.rgb, bloom * 0.35);

	// A muted vermilion sun, half hidden at the upper left.
	float sun_d = length((uv - vec2(0.16, 0.22)) * vec2(1.0, 0.92));
	float sun = 1.0 - smoothstep(0.06, 0.15, sun_d);
	col = mix(col, seal_color.rgb, sun * 0.22);
	alpha = max(alpha, sun * 0.12);

	// Sparse dry specks and a final vignette.
	vec2 g = uv * vec2(52.0, 46.0);
	vec2 gf = fract(g) - 0.5;
	float speck = step(0.986, hash21(floor(g)))
		* (1.0 - smoothstep(0.04, 0.48, length(gf)));
	alpha += speck * 0.10;
	alpha += smoothstep(0.54, 1.0, length(c * vec2(1.0, 0.86))) * 0.10;

	COLOR = vec4(col, clamp(alpha * strength, 0.0, 0.88));
}
