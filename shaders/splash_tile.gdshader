shader_type canvas_item;
render_mode blend_mix;

// ---------------------------------------------------------------------------
//  Splash-paint battle tile.
//
//  Semi-realistic dark-fantasy oil impasto:
//    * directional bristle strokes driven by a height field, lit from the
//      upper left so the paint reads as raised ridges rather than a flat colour
//    * flung pigment blotches and fine droplets bleeding out of the square
//    * a ragged, torn-paint silhouette instead of a clean rounded edge
//    * a smeared hero-colour accent and a thin gilded seam
//  Alternating squares swap between aged bone pigment and charcoal slate.
// ---------------------------------------------------------------------------

uniform vec4 paint_light  : source_color = vec4(0.796, 0.737, 0.612, 1.0);
uniform vec4 paint_dark   : source_color = vec4(0.176, 0.192, 0.200, 1.0);
uniform vec4 accent_color : source_color = vec4(0.478, 0.157, 0.125, 1.0);
uniform vec4 ink_color    : source_color = vec4(0.055, 0.050, 0.042, 1.0);
uniform vec4 gold_color   : source_color = vec4(0.760, 0.610, 0.320, 1.0);
uniform float is_dark : hint_range(0.0, 1.0) = 0.0;
uniform float tile_seed = 0.0;
// 0 = full impasto + splatter, 1 = calm, clean painted face.
uniform float clean_amount : hint_range(0.0, 1.0) = 0.0;

uniform float hover_amount : hint_range(0.0, 1.0) = 0.0;
uniform float selected_amount : hint_range(0.0, 1.0) = 0.0;
uniform float press_flash : hint_range(0.0, 1.0) = 0.0;

// Kept in the shared uniform block so board code can drive every tile style.
uniform float wash_enabled : hint_range(0.0, 1.0) = 0.0;
uniform vec2 board_origin = vec2(0.0, 0.0);
uniform float board_extent = 0.125;
uniform float wash_gain : hint_range(0.0, 1.0) = 1.0;
uniform float wash_flip : hint_range(0.0, 1.0) = 0.0;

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
    for (int i = 0; i < 3; i++) {
        value += amplitude * vnoise(p);
        p = vec2(p.x * 1.63 - p.y * 1.17, p.x * 1.17 + p.y * 1.63);
        p += vec2(2.7, 5.1);
        amplitude *= 0.5;
    }
    return value;
}

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

vec2 rot(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

// Bristle relief: a warped swirl broken by two sets of long brush strokes.
float paint_height(vec2 uv, float seed) {
    vec2 warp = vec2(
        fbm(uv * 2.5 + vec2(seed, 1.7)),
        fbm(uv * 2.5 + vec2(7.3, seed))
    ) - 0.5;
    vec2 q = uv + warp * 0.17;

    vec2 d1 = rot(q, 0.55);
    float s1 = fbm(vec2(d1.x * 5.0, d1.y * 14.0) + seed * 11.0);

    vec2 d2 = rot(q, -0.85);
    float s2 = fbm(vec2(d2.x * 11.0, d2.y * 26.0) + seed * 4.0 + 19.0);

    float dab = fbm(q * 9.0 + seed * 2.0);

    return s1 * 0.50 + s2 * 0.30 + dab * 0.20;
}

void fragment() {
    vec2 uv = UV;
    vec2 p = uv - 0.5;
    float clean = clean_amount;

    // ---- torn-paint silhouette --------------------------------------------
    float edge_n = fbm(uv * 12.0 + vec2(tile_seed * 9.0, tile_seed * 3.0));
    float edge_fine = vnoise(uv * 46.0 + tile_seed * 21.0);
    float d = sd_round_box(p, vec2(0.5), 0.045);
    d += (edge_n - 0.5) * 0.058 * (1.0 - clean * 0.72)
       + (edge_fine - 0.5) * 0.014 * (1.0 - clean * 0.90);
    float aa = max(fwidth(d), 0.0006);
    float inside = 1.0 - smoothstep(-aa, aa, d);
    if (inside < 0.003) {
        discard;
    }
    float depth = -d;

    // ---- base pigment ------------------------------------------------------
    vec3 base = mix(paint_light.rgb, paint_dark.rgb, is_dark);

    // ---- impasto relief + directional light --------------------------------
    float seed = tile_seed * 3.0;
    float e = 0.004;
    float h = paint_height(uv, seed);
    float hx = paint_height(uv + vec2(e, 0.0), seed);
    float hy = paint_height(uv + vec2(0.0, e), seed);
    float relief = 0.08 * (1.0 - clean * 0.42);
    vec3 n = normalize(vec3((h - hx) / e * relief, (h - hy) / e * relief, 1.0));
    vec3 L = normalize(vec3(-0.55, -0.75, 0.55));
    float diff = clamp(dot(n, L), 0.0, 1.0);
    float spec = pow(clamp(dot(n, normalize(L + vec3(0.0, 0.0, 1.2))), 0.0, 1.0), 22.0);
    spec *= mix(1.0, 0.45, clean);

    float mottle = fbm(uv * 4.5 + tile_seed * 5.0);
    base *= 0.80 + mottle * mix(0.34, 0.16, clean);
    base = mix(base, base * vec3(1.06, 0.98, 0.90), smoothstep(0.35, 0.72, h) * (1.0 - clean * 0.5));

    // smeared hero-colour pigment
    float smear = smoothstep(0.55, 0.85, fbm(vec2(uv.x * 4.0, uv.y * 9.0) + tile_seed * 13.0));
    float smear2 = smoothstep(0.62, 0.90, fbm(uv * 7.0 + vec2(3.1, 8.4) + tile_seed * 5.0));
    base = mix(base, accent_color.rgb,
        (smear * 0.44 + smear2 * 0.26) * (1.0 - clean * 0.55));

    base *= 0.62 + diff * 0.72;
    base += vec3(1.0, 0.93, 0.78) * spec * 0.22;

    // broad key light from upper left, shadow pooling lower right
    float key = clamp(0.62 - p.y * 1.3 - p.x * 0.55, 0.0, 1.0);
    base += vec3(0.16, 0.14, 0.10) * key * 0.55;
    base *= 1.0 - clamp(p.y * 0.7 + p.x * 0.35, 0.0, 1.0) * 0.14;

    // ---- splattered pigment ------------------------------------------------
    float splat_gain = 1.0 - clean * 0.90;
    float blot = smoothstep(0.60, 0.74, fbm(uv * 5.0 + tile_seed * 19.0));
    base = mix(base, ink_color.rgb, blot * 0.55 * splat_gain);

    vec2 g = uv * 22.0;
    vec2 gi = floor(g);
    vec2 gf = fract(g) - 0.5;
    float rnd = hash21(gi + tile_seed * 37.0);
    float drop = step(0.74, rnd) * (1.0 - smoothstep(0.05, 0.24, length(gf)));
    base = mix(base, ink_color.rgb, drop * 0.68 * splat_gain);

    vec2 g2 = uv * 38.0 + 4.0;
    vec2 gi2 = floor(g2);
    vec2 gf2 = fract(g2) - 0.5;
    float rnd2 = hash21(gi2 + tile_seed * 11.0 + 50.0);
    float fleck = step(0.88, rnd2) * (1.0 - smoothstep(0.04, 0.15, length(gf2)));
    base = mix(base, gold_color.rgb, fleck * 0.60 * min(1.0, spec + 0.3) * (1.0 - clean * 0.85));

    // light flung paint that catches on the dark squares
    float splat_light = step(0.90, hash21(gi2 + tile_seed * 5.0 + 23.0));
    base = mix(base, mix(paint_light.rgb, gold_color.rgb, 0.35),
        splat_light * is_dark * (1.0 - smoothstep(0.04, 0.13, length(gf2))) * 0.55 * (1.0 - clean));

    // ---- ink border + gilded seam -----------------------------------------
    float border = 1.0 - smoothstep(0.0, 0.028, depth);
    base = mix(base, ink_color.rgb, border * 0.48);
    float gold_line = 1.0 - smoothstep(0.0035, 0.0105, abs(depth - 0.030));
    base = mix(base, gold_color.rgb, gold_line * 0.72);
    float inner_dark = 1.0 - smoothstep(0.008, 0.020, abs(depth - 0.044));
    base = mix(base, ink_color.rgb, inner_dark * 0.18);

    base *= 1.0 - smoothstep(0.14, 0.55, length(p)) * mix(0.30, 0.20, clean);

    // ---- interaction -------------------------------------------------------
    base += vec3(0.10, 0.075, 0.03) * hover_amount * 0.22;

    float sel_band = 1.0 - smoothstep(0.002, 0.006, abs(depth - 0.086));
    base = mix(base, vec3(1.0, 0.86, 0.52), sel_band * selected_amount * 0.62);
    float sel_rim = 1.0 - smoothstep(0.0015, 0.004, abs(depth - 0.030));
    base = mix(base, vec3(1.0, 0.90, 0.60),
        sel_rim * (selected_amount * 0.72 + hover_amount * 0.34));

    float flash = clamp(0.35 + (1.0 - length(p) * 1.3) * 0.65, 0.0, 1.0);
    base = mix(base, vec3(1.0, 0.95, 0.84), press_flash * flash * 0.55);

    COLOR = vec4(base, inside);
}
