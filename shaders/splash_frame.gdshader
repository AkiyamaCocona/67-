shader_type canvas_item;

// ---------------------------------------------------------------------------
//  Painted splash-paint board frame: an oil-impasto slab with ragged edges,
//  flung accent pigment, a double gold trim and a deep recessed playfield.
//  inner_pad must match the value used by board.gd for the grid rectangle.
// ---------------------------------------------------------------------------

uniform vec4 base_dark : source_color = vec4(0.086, 0.082, 0.074, 1.0);
uniform vec4 base_light : source_color = vec4(0.235, 0.206, 0.160, 1.0);
uniform vec4 gold_dark : source_color = vec4(0.300, 0.220, 0.100, 1.0);
uniform vec4 gold_light : source_color = vec4(0.900, 0.755, 0.445, 1.0);
uniform vec4 recess_color : source_color = vec4(0.038, 0.040, 0.038, 1.0);
uniform vec4 accent_color : source_color = vec4(0.420, 0.130, 0.100, 1.0);
uniform float inner_pad : hint_range(0.02, 0.20) = 0.0923;
uniform float clean_amount : hint_range(0.0, 1.0) = 0.0;
// 非方形控件按像素等比修正，避免上下边框被拉伸成厚黑边。
uniform float frame_aspect : hint_range(0.25, 4.0) = 1.0;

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
        p = vec2(p.x * 1.58 - p.y * 1.21, p.x * 1.21 + p.y * 1.58);
        p += vec2(2.1, 5.7);
        amplitude *= 0.5;
    }
    return value;
}

float sd_round_box(vec2 p, vec2 half_size, float radius) {
    vec2 q = abs(p) - half_size + radius;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void fragment() {
    vec2 p = UV - 0.5;
    vec2 shape_p = p * vec2(frame_aspect, 1.0);
    float clean = clean_amount;

    // ragged painted slab edge rather than a clean rounded panel
    float panel_d = sd_round_box(shape_p, vec2(0.486 * frame_aspect, 0.486), 0.026);
    panel_d += (fbm(UV * 9.0) - 0.5) * 0.020 * (1.0 - clean * 0.75);
    float aa = max(fwidth(panel_d), 0.0001);
    float inside = 1.0 - smoothstep(-aa, aa, panel_d);

    float shadow_d = sd_round_box(shape_p - vec2(0.0, 0.010), vec2(0.480 * frame_aspect, 0.480), 0.028);
    float shadow = (1.0 - smoothstep(-0.004, 0.045, shadow_d)) * (1.0 - inside);

    // ---- painted slab ------------------------------------------------------
    float grain = fbm(p * vec2(6.0, 14.0) + vec2(2.0, 1.0));
    float strokes = fbm(vec2(p.x * 8.0, p.y * 30.0) + vec2(7.0, 3.0));
    float vertical = clamp(0.5 - p.y, 0.0, 1.0);
    vec3 body = mix(base_dark.rgb, base_light.rgb, vertical * 0.30 + grain * mix(0.60, 0.28, clean));
    body *= 0.88 + strokes * mix(0.22, 0.09, clean);

    float smear = smoothstep(0.62, 0.86, fbm(p * 3.5 + vec2(1.3, 6.2)));
    body = mix(body, accent_color.rgb, smear * mix(0.20, 0.07, clean));

    // ---- gold trim ---------------------------------------------------------
    float gold_glint = smoothstep(0.30, 0.82, fbm(p * 2.6 + vec2(1.2, 8.0)) + vertical * 0.30);
    vec3 gold = mix(gold_dark.rgb, gold_light.rgb, gold_glint);

    float line_outer = 1.0 - smoothstep(0.0007, 0.0025, abs(panel_d + 0.0095));
    float line_inner = 1.0 - smoothstep(0.0004, 0.0015, abs(panel_d + 0.0165));
    float line_dark = 1.0 - smoothstep(0.0010, 0.0030, abs(panel_d + 0.0130));

    body = mix(body, gold_dark.rgb * 0.48, line_dark * 0.90);
    body = mix(body, gold, line_outer * 0.92);
    body = mix(body, gold * 0.72, line_inner * 0.65);

    // ---- recessed playfield ------------------------------------------------
    float inner_d = panel_d + inner_pad;
    float inner_inside = 1.0 - smoothstep(-aa, aa, inner_d);
    float inner_lip = 1.0 - smoothstep(0.0, 0.042, -inner_d);

    vec3 well = recess_color.rgb;
    well += vec3(0.020, 0.015, 0.010) * fbm(p * 6.2 + vec2(9.1, 0.4));
    well *= mix(1.0, 0.50, inner_lip);

    float rim = 1.0 - smoothstep(0.0005, 0.0019, abs(inner_d));
    float rim_soft = 1.0 - smoothstep(0.0020, 0.0055, abs(inner_d));
    well = mix(well, gold_dark.rgb * 0.60, rim_soft * 0.50);
    well = mix(well, gold, rim * 0.90);

    body = mix(body, well, inner_inside);

    // ---- outer sheen -------------------------------------------------------
    float edge_dist = -panel_d;
    body += gold_light.rgb * (1.0 - smoothstep(0.0, 0.0032, edge_dist)) * 0.08;

    float shadow_alpha = shadow * 0.60;
    vec3 out_color = mix(vec3(0.018, 0.020, 0.018), body, inside);
    float out_alpha = clamp(inside + shadow_alpha, 0.0, 1.0);

    COLOR = vec4(out_color, out_alpha);
}
