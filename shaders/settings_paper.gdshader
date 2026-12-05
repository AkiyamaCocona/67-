shader_type canvas_item;
render_mode blend_mix;

// ---------------------------------------------------------------------------
//  Rice-paper ground with real ink-wash diffusion for the settings dialog.
//
//  Layers, from bottom to top:
//    * warm paper base with fine crossed fibres and a gentle tone drift
//    * two scales of fbm "wet" blooms; each carries a darker drying rim, the
//      characteristic 水痕 left where a wash stops spreading
//    * a soft tea stain in the corners and a few sparse ink specks
//  Everything is kept low-contrast so black calligraphy stays legible on top.
// ---------------------------------------------------------------------------

uniform vec4 paper_color : source_color = vec4(0.953, 0.925, 0.843, 1.0);
uniform vec4 paper_shadow : source_color = vec4(0.878, 0.843, 0.741, 1.0);
uniform vec4 ink_color : source_color = vec4(0.145, 0.161, 0.141, 1.0);
uniform float wash_strength : hint_range(0.0, 1.0) = 0.85;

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

// A soft circular wash; the darker rim is added separately from the fbm band.
float stain(vec2 uv, vec2 centre, vec2 stretch, float radius) {
    float d = length((uv - centre) * stretch);
    return 1.0 - smoothstep(radius * 0.45, radius, d);
}

void fragment() {
    vec2 uv = UV;
    vec3 col = paper_color.rgb;

    // ---- paper fibres ------------------------------------------------------
    float fib_a = vnoise(vec2(uv.x * 165.0, uv.y * 44.0));
    float fib_b = vnoise(vec2(uv.x * 54.0, uv.y * 155.0));
    float fibre = fib_a * 0.6 + fib_b * 0.4;
    col *= 0.984 + fibre * 0.032;

    // gentle tone drift so the sheet is never a flat fill
    float tone = fbm(uv * 2.6 + vec2(3.1, 1.7));
    col = mix(col, paper_shadow.rgb, smoothstep(0.42, 0.88, tone) * 0.40);

    // washed areas sit toward the edges, keeping the centre clean for text
    vec2 c = uv - 0.5;
    float edge_bias = smoothstep(0.10, 0.60, length(c * vec2(0.82, 0.64)));

    // ---- ink wash: broad bloom --------------------------------------------
    float wa = fbm(uv * 2.1 + vec2(1.7, 5.3));
    float bloom_a = smoothstep(0.50, 0.82, wa);
    float rim_a = smoothstep(0.44, 0.58, wa) - smoothstep(0.58, 0.73, wa);

    col = mix(col, ink_color.rgb, bloom_a * 0.070 * wash_strength * (0.45 + edge_bias));
    col = mix(col, ink_color.rgb, rim_a * 0.105 * wash_strength * (0.50 + edge_bias));

    // ---- ink wash: fine diffusion -----------------------------------------
    float wb = fbm(uv * 4.4 + vec2(6.2, 2.9));
    float bloom_b = smoothstep(0.52, 0.84, wb);
    float rim_b = smoothstep(0.47, 0.60, wb) - smoothstep(0.60, 0.74, wb);

    col = mix(col, ink_color.rgb, bloom_b * 0.048 * wash_strength * (0.40 + edge_bias * 1.2));
    col = mix(col, ink_color.rgb, rim_b * 0.070 * wash_strength * (0.50 + edge_bias));

    // ---- irregular corner bloom -------------------------------------------
    float corner_d = length((uv - vec2(0.11, 0.90)) * vec2(0.85, 1.15));
    float corner_wash = (1.0 - smoothstep(0.05, 0.58, corner_d))
        * smoothstep(0.32, 0.80, fbm(uv * 5.2 + vec2(11.0, 4.0)));
    col = mix(col, ink_color.rgb, corner_wash * 0.090 * wash_strength);

    // ---- tea stains in the corners ----------------------------------------
    float stains = stain(uv, vec2(0.13, 0.16), vec2(1.0, 1.35), 0.20);
    stains += stain(uv, vec2(0.88, 0.74), vec2(1.0, 1.30), 0.15) * 0.8;
    stains += stain(uv, vec2(0.80, 0.16), vec2(1.0, 1.40), 0.11) * 0.6;
    col = mix(col, ink_color.rgb, stains * 0.045 * wash_strength);
    col = mix(col, paper_shadow.rgb * 0.86, stains * 0.050 * wash_strength);

    // ---- sparse ink specks -------------------------------------------------
    vec2 g = uv * vec2(46.0, 54.0);
    vec2 gi = floor(g);
    vec2 gf = fract(g) - 0.5;
    float rnd = hash21(gi);
    float speck = step(0.984, rnd) * (1.0 - smoothstep(0.05, 0.52, length(gf)));
    col = mix(col, ink_color.rgb, speck * 0.10 * wash_strength);

    // ---- soft edge vignette -----------------------------------------------
    col *= 1.0 - smoothstep(0.52, 0.98, length(c * vec2(0.92, 0.80))) * 0.060;

    COLOR = vec4(col, 1.0);
}
